<!--
  SOM-DOC-10965-v1.0.0
  somacomarchy.tessera — plugin logging: convention and audit
  Category: DOC · Plugin: somacomarchy.tessera · Status: v1.0.0
-->

# Logging — somacomarchy.tessera

How this plugin records what it did, where those records live, and
the audit of every `bin/` script against the convention. The shared
helper is `bin/tessera-log`; the convention it implements is this
document.

## The convention

Three record layers, each with one job:

1. **Stdout is the contract.** The panel parses it (probe's JSON,
   update-check's JSON, ask's reply text, the one-line verdicts of
   the install/update guards). Logging never writes to a caller's
   stdout — durable lines go to files and the journal only.
2. **The journal is the live trace.** Lifecycle scripts speak
   through `say()`: one summary line to stdout (the panel shows it)
   and the same line to `systemd-cat` under a per-script tag
   (`tessera-serve`, `tessera-install`, `plugin-update`,
   `infomarchy-install`, `tessera-deps`). Unchanged by this pass.
3. **The file log is the durable record.** `bin/tessera-log`
   appends one ISO-timestamped line per lifecycle event to
   `~/.local/state/omarchy/tessera/logs/<tag>.log` and mirrors it
   to the journal under the single tag `omarchy-tessera`. Beside
   it, the older per-act logs keep their jobs: `serve.log` is the
   server process's own stdout/stderr, `install.log` /
   `plugin-update.log` / `infomarchy-install.log` hold the full
   output of the acts they name, and `mem.jsonl` (bin/tessera-mem)
   is the IMBUUID-keyed memory of asks and server starts/stops
   that the panel's Conversation and Memory views read.

What gets a durable line: an event that changes state or settles a
question — a server start (or a start skipped, and why), a stop,
an install/update start, finish or failure, an update-check
verdict, a plugin update applied, skipped or failed. What does
not: reads. The probe runs on the bar widget's refresh timer and
logs nothing; a log of reads would bury the events.

Rotation: a `logs/<tag>.log` that passes 1 MB rotates to `.1`,
`.2`, `.3` (three kept, oldest dropped) before the next line is
written. Rotation lives in `tessera-log` itself, so every caller
inherits it.

Secrets: nothing in this plugin logs a secret value, ever.
`bin/tessera-env` prints names and SET/unset only, and no log
line in any layer carries an env value (the estate's KEYS
discipline, at harness scale).

```mermaid
flowchart LR
  subgraph Scripts["bin/ lifecycle scripts"]
    SV[tessera-serve]
    IN[tessera-install]
    UC[tessera-update-check]
    PU[plugin-update]
    AS[tessera-ask]
  end
  SAY["say()<br/>per-script systemd-cat tag"]
  LOG[bin/tessera-log]
  FILES[("logs/&lt;tag&gt;.log<br/>rotate at 1 MB, keep .1/.2/.3")]
  JOURNAL[("journal<br/>tag: omarchy-tessera")]
  SERVELOG[("serve.log<br/>server stdout/stderr")]
  MEM[("mem.jsonl<br/>tessera-mem, IMBUUID-keyed")]
  PROBE[tessera-probe]
  PANEL[Panel / BarWidget]

  SV --> SAY
  IN --> SAY
  PU --> SAY
  SAY --> JOURNAL
  SV --> LOG
  IN --> LOG
  UC --> LOG
  PU --> LOG
  LOG --> FILES
  LOG --> JOURNAL
  SV -->|"tesserax stdout/stderr"| SERVELOG
  SV --> MEM
  AS --> MEM
  SERVELOG --> PROBE
  MEM --> PROBE
  PROBE -->|"one JSON object"| PANEL
```

## The helper

```
tessera-log <tag> <message...>
```

- Appends `YYYY-MM-DDTHH:MM:SS±hh:mm [<tag>] <message>` to
  `~/.local/state/omarchy/tessera/logs/<tag>.log`.
- Mirrors the line to the journal via `systemd-cat -t
  omarchy-tessera` when `systemd-cat` exists; silently skips the
  mirror when it does not.
- The tag is reduced to plain filename characters
  (`a-zA-Z0-9._-`) before it becomes a filename stem — a caller
  cannot aim a line outside `logs/`.
- Rotates at 1 MB, keeping `.1`/`.2`/`.3`.
- Best-effort by contract: every write is `|| true`; the only
  non-zero exit is a usage error (missing tag or message, exit 2).
  Callers invoke it through a `log_event()` shim that checks the
  helper exists and is executable, and discards its output, so a
  missing or broken helper changes nothing.
- Bash + coreutils only (`date`, `stat`, `mv`, `printf`, `tr`).

Wired call sites (tag → events):

| Script | Tag | Events logged |
|---|---|---|
| `tessera-serve` | `serve` | start (recipe, backend, pid); start skipped — already running (pid); start skipped — no tesserax on PATH; stop (pid) |
| `tessera-install` | `install` | start (version before, installer URL); finish — installed / updated / already current / binary still missing; fail (installer exit code) |
| `tessera-update-check` | `update-check` | one verdict line per check: plugin and tessera current/latest/checked/update, mirroring the JSON it prints |
| `plugin-update` | `plugin-update` | applied (change summary); skipped — no changes applied; fail — update and the remove + re-add fallback both failed |

## Audit — every bin/ script

State dir below is `~/.local/state/omarchy/tessera/`.

| Script | stdout contract | Journal (systemd-cat) | File records | stderr discipline | This pass |
|---|---|---|---|---|---|
| `tessera-probe` | One JSON object; the panel's only status source | none | reads `serve.log` tail + `mem.jsonl` into its JSON | All sub-probes silenced (`2>/dev/null`); failures are JSON fields, never silence | Header ref added. **Deliberately no logging** — see below |
| `tessera-serve` | One-line verdicts via `say()` | `say()` → tag `tessera-serve` | Server stdout/stderr → `serve.log`; records → `mem.jsonl` | Usage error only | Wired to `tessera-log` (tag `serve`) |
| `tessera-ask` | The reply text; every failure prints its real reason on stdout (the panel's reply area is the error surface) | none | Ask + reply (bounded) → `mem.jsonl` via `tessera-mem` | Nothing on stderr by design | Header ref added. **Deliberately no `tessera-log`** — see below |
| `tessera-install` | One-line verdicts via `say()` | `say()` → tag `tessera-install` | Full installer output → `install.log`, one header line per run | Usage error only | Wired to `tessera-log` (tag `install`) |
| `tessera-update-check` | One JSON object | none | none before this pass | All fetches silenced; failure degrades to nulls with `checked:false` | Wired to `tessera-log` (tag `update-check`); stdout untouched |
| `plugin-update` | One-line verdicts via `say()` | `say()` → tag `plugin-update` | Full update output → `plugin-update.log`, one header line per run | Usage error only | Wired to `tessera-log` (tag `plugin-update`) |
| `infomarchy-install` | One-line verdicts via `say()` | `say()` → tag `infomarchy-install` | Full `omarchy plugin add` output → `infomarchy-install.log` | Usage error only | Header ref added. **Left unwired** — see below |
| `tessera-deps` | One-line verdicts via `say()` | `say()` → tag `tessera-deps` | none — the install itself runs in a visible terminal the operator watches | Usage error only | Header ref added. **Left unwired** — see below |
| `tessera-mem` | Record text (`tail`), the store path (`path`) | none | **Is** a log: append-only `mem.jsonl`, PROVISIONAL-IMBUUID-keyed | Usage error only | Header ref added |
| `tessera-env` | Names + SET/unset only; values never printed by any verb | none | none — by design | Name-validation errors | Header ref added. **Never logs** — see below |
| `tessera-ui-state` | Silent on success | none | Writes `ui-state.json` (state, not a log) | Corrupt state file is reported on stderr and preserved aside, never wiped | Header ref added. **Left unwired** — see below |
| `tessomaco` | Subcommand output (dispatcher over the same `bin/` scripts) | inherits the subcommand's | inherits the subcommand's | Unknown-command and usage errors | Header ref added |
| `tessera-log` | Silent on success | Mirrors each line → tag `omarchy-tessera` | Appends to `logs/<tag>.log`, rotates at 1 MB | Usage error only | **New in this pass** |

### Deliberately left alone, and why

- **tessera-probe** — read-only and polled on the bar widget's
  refresh timer (15 s default). Logging every poll would flood
  any sink and bury the events; it also risks the one-JSON-object
  stdout contract the panel parses. Its failures are already
  fields in the JSON.
- **tessera-ask** — stdout is the panel's reply *and* error
  surface, and the durable record of an ask already exists:
  prompt, reply and model land in `mem.jsonl` via `tessera-mem`.
  A second line in `logs/` would duplicate it.
- **tessera-env** — the KEYS discipline: values live only in the
  mode-600 `.env` and are never printed by any verb. A logger
  call anywhere near this script is a liability with no upside;
  set/unset acts are visible in the terminal where they happen.
- **tessera-ui-state** — high-frequency tiny writes on every
  panel interaction; its one failure mode (a corrupt state file)
  is already reported on stderr and the file preserved. Nothing
  here is a lifecycle event.
- **infomarchy-install** — not a Tessera lifecycle act, and its
  outcome is already doubly recorded: `say()` journals it and
  the full output lands in `infomarchy-install.log`. Wiring it
  is a one-line follow-up if the founder wants companion acts in
  the same sink.
- **tessera-deps** — the act it starts runs in a terminal the
  operator watches, sudo prompt and all; `say()` already
  journals the hand-off. The install's own record is pacman's.

### Known gaps (observed, not fixed in this pass)

- `serve.log`, `install.log`, `plugin-update.log` and
  `infomarchy-install.log` are append-only with no rotation.
  They hold other programs' full output (the server's, the
  installer's), so rotation belongs to a different change than
  the event-log pass; `tessera-log`'s 1 MB discipline covers
  only `logs/<tag>.log`.
- `mem.jsonl` is append-only with no rotation — it is the
  panel's memory, and trimming it is a product decision, not a
  logging one.
- The journal side has two tag shapes by history: per-script
  tags from `say()` and the single `omarchy-tessera` tag from
  `tessera-log`. Both are deliberate; `journalctl -t
  omarchy-tessera` reads the durable event stream, the
  per-script tags read one guard's chatter.
