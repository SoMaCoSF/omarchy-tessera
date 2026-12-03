<!-- SOM-DOC-10966-v1.0.0 -->
<!-- Ghost Catalog: SOM-DOC-10966 | Tessera perf DB: operation history, model/build compare, graph series | SoMaCoSF -->

# Perf DB — operation history for the Tessera harness

`bin/tessera-perf` keeps the history tesserax itself never keeps.
Tessera's surfaces are instantaneous: `GET /metrics` is a Prometheus
snapshot of right now, `GET /version` a moment, and the plugin's
`mem.jsonl` covers memory fit only. Nothing anywhere could answer
"is 0.4.15 faster to ready than 0.4.11, on this machine, for this
model" — until this ledger. Serves, asks, and metric samples land in
a plaintext SQLite DB (estate posture, SOM-DOC-10121: plaintext
SQLite default, UUIDs are keys) at:

```
~/.local/state/omarchy/tessera/perf.db
```

State dir, not the repo: the DB is the machine's own record, written
by the machine's own runs.

## Flow

```mermaid
flowchart LR
    subgraph record["record"]
        P[bin/tessera-probe] -->|sample| DB[(perf.db)]
        SRV[tesserax server] -->|GET /metrics + /version| DB
        S[tessera-serve hook] -->|record-serve| DB
        A[tessera-ask hook] -->|record-ask| DB
        SEED[seeded sessions] -->|record-* --source reported| DB
    end
    subgraph read["compare + graph"]
        DB --> C["tessera-perf compare<br/>build x model x machine"]
        DB --> G["tessera-perf series &lt;metric&gt;<br/>JSON time series"]
        G --> DASH[dashboard arm graphs]
    end
```

## Schema

Dimension tables are keyed by what they name; every event row
(`serves`, `asks`, `samples`) carries a UUID primary key and a
`source` grade. One deviation from the design sketch: the builds
column is `commit_sha`, not `commit` — COMMIT is an SQLite keyword
and the bare name does not parse as a column.

| table | columns | notes |
|---|---|---|
| builds | id (UUID PK), version, commit_sha, platform, features | unique on (version, commit_sha, platform); parsed from `tesserax --version` |
| machines | id (PK, hostname), hostname, note | id is the hostname: stable, human-legible, and the separator compare never crosses |
| models | id (PK), revision, path | id is the model identifier as the server reports it; `hf:id@rev` splits into id + revision; a local dir sets path |
| serves | id (UUID PK), ts, build_id, model_id, machine_id, backend, ready_s, source | one row per server start that reached ready |
| asks | id (UUID PK), ts, build_id, model_id, machine_id, latency_s, ok, prompt_chars, completion_tokens, source | ok=0 is a timeout/failure; its latency_s is the wait endured, never a generation latency |
| samples | id (UUID PK), ts, build_id, model_id, machine_id, server_up, metrics_json, source | one row per `sample` run; metrics_json is the parsed /metrics counters, NULL when the server was down or /metrics unreachable |
| traces | hash (chain hash PK), prev, trace_uuid, record, kind, surface, submitted_at, started_at, closed_at, input_hash, input_summary, input_chars, build_id, model_id, machine_id, outcome, failure_mode, wall_ms, tokens_in, tokens_out, monetary, currency, cost_grade | billing traces (SOM-DOC-10983): one row per record — a `commit` minted at submission and the `outcome` that closes it; mirrors the hash-chained `traces.jsonl` export beside the DB 1:1 |

`ts` is ISO 8601 UTC everywhere. Foreign keys are declared; SQLite
enforcement is left at its default (the writer is the only writer,
and it resolves dimensions before inserting events).

## CLI

```
tessera-perf init                 create the DB (every command auto-creates it)
tessera-perf sample               probe + /metrics snapshot -> one samples row
tessera-perf record-serve --model <id> --backend <b> --ready-s <n> --build <ver>
tessera-perf record-ask   --model <id> --latency-s <n> --ok|--timeout --build <ver>
                                  [--prompt-chars N] [--completion-tokens N]
tessera-perf compare [--model <id>]
tessera-perf series <metric>      ready_s | ask_latency_s | any /metrics counter name
tessera-perf trace-commit --kind <k> --payload-stdin|--payload-file F|--input-hash H
                                  [--surface tessera] [--mark-started] [--build <ver>] [--model <id>]
tessera-perf trace-close --uuid <id> --outcome ok|failed|timeout|refused --wall-ms <n>
                                  [--failure-mode <text>] [--tokens-in N] [--tokens-out N]
                                  [--monetary X --currency USD] [--cost-grade measured|reported]
tessera-perf trace-verify         chain + DB/JSONL parity for traces.jsonl
tessera-perf trace-list [--limit N]
```

`record-*` also accept `--commit_sha`, `--platform`, `--features`,
`--machine`, `--machine-note`, `--model-revision`, `--model-path`,
`--source exercised|reported`, and `--ts` (for entering a session
that already happened, at its real time). Defaults: this machine,
source `exercised`, now.

`sample` runs `bin/tessera-probe`, and when the probe says the
server is up, scrapes `GET /metrics` + `/version` on the probe's
port (port file `~/.local/state/omarchy/tessera/port`, fallback
8080). When the server is down it still writes the row, with
`server_up=0` and no metrics: a down row is uptime data, not noise.
Run it on the panel's refresh timer or a systemd user timer and the
samples table becomes the server's uptime + counter history.

`series` prints `[{ts, build, model, machine, value}]` as JSON —
the exact shape the dashboard arm graphs. `ready_s` reads the
serves table; `ask_latency_s` reads ok asks only; any other name is
looked up in samples' metrics_json, first by exact key (labels
included), then by bare metric name.

## Grading rule

- `source = exercised`: measured by this plugin, on the row's
  machine, at the row's ts. `source = reported`: carried in from
  another machine's session (a device run, a log the operator read
  out). A reported row is evidence about that machine's session,
  not a measurement this box can re-check.
- **Rows from different machines are never averaged together.**
  `compare` groups by build x model x machine and prints machine
  as a column; a ready_s from a throttled shared VM and one from a
  real desktop sit in different rows because they are different
  claims.
- **Every mean prints beside its n.** A mean of one is shown as
  one. Ask latency is averaged over ok asks only, with that n
  shown; timeouts are counted in their own column. A timeout's
  latency_s is the wait endured (the caller's cap), never a
  generation latency, and it never enters the latency mean.

## Seed register

The DB was seeded 2026-11-30 with the two data points then on
record, entered through `record-*` at their real session times:

| build | model | machine | event | value | source |
|---|---|---|---|---|---|
| 0.4.15 (f185ccbb) | Qwen/Qwen3-0.6B@c1899de (local dir) | htch-runtime (this VM) | serve, backend cpu(host) | ready_s 28.6 | exercised — the 2026-11-30 launch-check exercise; the serve log's own `ready: ... in 28.6 s` line |
| 0.4.15 (f185ccbb) | Qwen/Qwen3-0.6B@c1899de | htch-runtime | ask, "Say hello in one short sentence." (32 chars) | latency_s 180, ok=0 (caller's 180 s timeout) | exercised — same exercise; the server was up and ready, the reply never landed inside the window |
| 0.4.11 | qwen3-0.6b (recipe) | omen-02 | serve, backend cpu(host) | ready_s 2.5 | reported — the 2026-11-29 device session on Sam's Omarchy box |

Seed timestamps are the sessions' real windows (the VM exercise ran
10:07–10:13 PT 2026-11-30; the omen-02 session ~18:07 PT
2026-11-29), not the moment of data entry.

## Recommended lifecycle hooks (Prime's integration step)

`tessera-serve` and `tessera-ask` were deliberately not edited by
this arm (parallel work owns them). The hooks below follow the
scripts' existing `mem_record` pattern: best-effort, detached or
guarded, never blocking the operation, silent when `tessera-perf`
is absent.

### In bin/tessera-serve

Beside `mem_record()`, add:

```bash
# Best-effort perf record (bin/tessera-perf); never blocks serving.
perf_record() {
  local perf="$(dirname "$0")/tessera-perf"
  if [[ -x $perf ]]; then
    "$perf" "$@" >/dev/null 2>&1 || true
  fi
}
```

In the `start)` branch, before the launch (the log grows by append,
so mark the offset — a stale `ready:` line from a previous run must
never be recorded as this run's):

```bash
    log_mark=0
    [[ -f $log_file ]] && log_mark="$(wc -c < "$log_file")"
```

After `echo $! > "$pid_file"`, add the detached waiter (the start
command returns immediately; ready_s only exists when the log's
ready line lands, up to ~180 s later — past that, record nothing
rather than a wrong number):

```bash
    ( for _ in $(seq 1 90); do
        ready_line="$(tail -c "+$((log_mark + 1))" "$log_file" 2>/dev/null \
          | grep -m1 '^ready:' || true)"
        [[ -n $ready_line ]] && break
        alive_pid >/dev/null || break
        sleep 2
      done
      if [[ -n $ready_line ]]; then
        ready_s="$(printf '%s' "$ready_line" \
          | sed -n 's/.* in \([0-9][0-9.]*\) s.*/\1/p')"
        build="$(tesserax --version 2>/dev/null | head -n 1 \
          | sed -n 's/^tesserax \([^ ]*\).*/\1/p')"
        [[ -n $ready_s && -n $build ]] && perf_record record-serve \
          --model "$recipe" --backend "$backend" \
          --ready-s "$ready_s" --build "$build"
      fi ) >/dev/null 2>&1 &
```

Notes: `--model "$recipe"` records the recipe name; when the panel
starts a local model dir instead, pass that path. `--backend` is
the panel's requested knob (cpu is exact — it sets
TESSERA_BACKEND=host; auto means Tessera decided, and the row says
so).

### In bin/tessera-ask

Add the same `perf_record()` helper beside `mem_record()`. Time the
POST and read the build from the server itself:

```bash
# immediately before the completions POST:
t0="$(date +%s.%N)"
# ... the existing curl POST, unchanged ...
# immediately after it:
t1="$(date +%s.%N)"
latency="$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.3f", b - a }')"
build="$(curl -sf -m 2 "http://127.0.0.1:$port/version" 2>/dev/null \
  | jq -r '.version // ""' 2>/dev/null || echo '')"
```

On the HTTP 200 path, before printing the reply:

```bash
ct="$(printf '%s' "$payload" | jq -r '.usage.completion_tokens // empty' 2>/dev/null || echo '')"
if [[ -n $build ]]; then
  if [[ -n $ct ]]; then
    perf_record record-ask --model "$model" --latency-s "$latency" \
      --ok --prompt-chars "${#prompt}" --completion-tokens "$ct" \
      --build "$build"
  else
    perf_record record-ask --model "$model" --latency-s "$latency" \
      --ok --prompt-chars "${#prompt}" --build "$build"
  fi
fi
```

On a curl-level failure (empty or `000` status — the wait actually
endured, capped by ask's `-m 600`):

```bash
[[ -n $build ]] && perf_record record-ask --model "$model" \
  --latency-s "$latency" --timeout --prompt-chars "${#prompt}" \
  --build "$build"
```

A non-200 HTTP answer records nothing: that is a server error, not
a model latency, and the ledger does not grade it as either.
