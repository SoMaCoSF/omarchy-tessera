<!-- SOM-DOC-10983-v1.0.0 | Ghost Catalog | billing traces as IMBUUID records -->

# Billing Traces: commit-to-execute records in the plugin substrate

Founder direction, 2026-11-30 22:06 PT: build billing traces into Tessera,
Infomarchy, and the Omarchy plugin substrate as the SoMaCo IMBUUID.

## The principle

Every execution the harness touches gets an identity-bearing trace, minted
at submission, before the work runs. That first record is the commit: it
fixes what was asked, when, by which surface, on which machine, against
which model and build, with the input hashed. The outcome is a second,
chained record appended when the run closes: success or failure, wall time,
tokens where the API reports them, and the detriment where one is recorded.
Records are append-only; a trace is never edited, only closed by its outcome
record. A failed run is therefore provable from the trace alone: submitted,
started, failed, cost what it cost.

This is the live form of the failed-run evidence register
(~/workspace/prior-art/failed-runs/): the register backfills history from
logs; traces make every future run self-recording at the moment it happens.

```mermaid
sequenceDiagram
    participant S as Surface (panel / ask bin)
    participant T as Trace ledger (hash-chained)
    participant E as Engine (tesserax / upstream tool)
    S->>T: COMMIT record (IMBUUID, submitted_at, input hash, model, build, machine)
    S->>E: execute
    E-->>S: result or failure (tokens, wall time)
    S->>T: OUTCOME record (chained to commit, outcome, cost fields)
    Note over T: append-only; verify chain offline
```

## Trace record shape

Lane: inline `trace` lane on the substrate codec (ryd-broker precedent),
PROVISIONAL until the founder's K1 minting rulings land. Fields:

- `uuid` — the trace identity (type = trace lane; ns = surface label fold:
  tessera / removeyourdata / imbueseat / infomarchy-observed)
- `kind` — serve | ask | install | update | probe | drive
- `submitted_at`, `started_at`, `closed_at` — from the harness clock at each
  transition; a missing transition is null, never estimated
- `input_hash` — sha256 of the exact submitted payload (prompt text, recipe,
  or command), plus `input_summary` (one line, no PII; the RYD privacy
  contract binds: counts and hashes, never identifiers)
- `machine`, `build`, `model` — the perf DB's own keys, so a trace joins to
  the performance record of the same run
- `outcome` — ok | failed | timeout | refused; `failure_mode` factual, from
  the error surface, never inferred
- `cost` — wall_ms always; tokens_in / tokens_out when the API reports them;
  monetary only where a real price exists in the record (a billed API run),
  otherwise null. Local runs carry time, not invented dollars.
- `prev_hash`, `hash` — the chain, same construction as the delivery ledger

## Where it lands, per surface

1. **Our plugins (buildable now, ours):** the Tessera panel's serve guard
   and ask path, the RYD panel's bins, and the seat plugin mint traces at
   their own layer. Storage: a `traces` table in the perf DB plus a
   hash-chained JSONL export beside it, so the chain verifies without the
   DB. This is the next plugin tranche (Tessera panel v0.12.0 line).
2. **Tessera the engine (upstream, not ours to edit):** the harness layer is
   the right layer anyway. The engine serves; the harness sees submission,
   outcome, and cost. tesserax /metrics feeds the cost fields where it
   reports them. A native version is a proposal to Kindling, in the same
   posture as the dashboard we already built for the gap their serve
   surface leaves.
3. **Infomarchy (Fred and Larry's, not ours):** two routes, in order of
   preference: (a) traces for what we observe — our dashboard consume path
   already reads its snapshot; observed events can carry traces minted by
   us, graded OBSERVED; (b) the native version rides the same upstream
   provider patch already drafted (SOM-DOC-10963), offered, never pushed
   in uninvited.

## Laws that bind this design

- Append-only; corrections are new records (estate doctrine).
- Privacy: hashes and counts, never content or identifiers (RYD contract).
- Grades ride the record: a cost the API reported is MEASURED; a cost we
  derived is REPORTED; a cost we do not have is null. The Witness Law
  applies to traces exactly as to claims.
- Minting stays PROVISIONAL: production mint authority waits on the
  founder's three K1 rulings, same as every other lane.

## Status

DESIGN, filed 2026-11-30. Backfill: the failed-run register (building).
Build order: (1) traces table + JSONL chain in the perf DB layer, (2) serve
guard + ask path minting in the Tessera panel, (3) RYD bins, (4) observed
traces for Infomarchy snapshots, (5) upstream proposals when the founder
taps them.

## As built — steps 1 and 2 (v0.12.0 line, 2026-12-01)

Steps 1 and 2 are BUILT in the Tessera panel tree; steps 3–5 are not
started.

**Step 1 — perf DB layer (`bin/tessera-perf`).** A `traces` table
(one row per record; the chain `hash` is the primary key, so the DB
and the export carry the same records 1:1) plus the hash-chained
JSONL export at `traces.jsonl` beside `perf.db` in the state dir.
New subcommands: `trace-commit`, `trace-close`, `trace-verify`
(chain + DB/JSONL parity), `trace-list`. The chain is the delivery
ledger's discipline (substrate seal/append): `prev` = sha256 of the
previous raw line or `GENESIS`, `hash` = sha256 of the canonical
record without `hash`. The spec names the link field `prev_hash`;
both fields are written with the same value so the export verifies
with the substrate's own `verify_chain_lines`.

Trace identity is minted on the substrate codec under an inline
`trace` lane defined in `tessera-perf` — the ryd-broker precedent
(its lane lives in the minting code, not in lanes.json). Lane:
type `0x521` (PROVISIONAL, unratified — an adjacent pick next to
ryd-broker's `0x520`, pending K1), ns = canonical fnv1a12 fold of
`trace:<surface>`, tail sha256-low42 over the commit content,
fractal domain nibble = kind code (serve 1, ask 2, install 3,
update 4, probe 5, drive 6). The substrate is imported when its
checkout is present (`TESSERA_SUBSTRATE_DIR`, default
`~/workspace/substrate`); otherwise a byte-identical local mirror
mints — the plugin also runs on machines with no substrate
checkout. `substrate.py` is never edited. Because the tail commits
to content, the commit content carries `seq` (the chain length at
mint time, itself recorded) so two identical submissions inside one
second still mint distinct traces.

Record shapes as implemented — commit:
`{record: "commit", uuid, lane: "trace", provisional: true, seq,
kind, surface, submitted_at, started_at (null unless execution
starts at submission), closed_at: null, input_hash, input_summary,
input_chars, machine, build, model, prev, prev_hash, hash}`.
Outcome (appended, never an edit; a trace closes exactly once):
`{record: "outcome", uuid (the trace it closes), lane, provisional,
kind, surface, submitted_at, started_at, closed_at, outcome,
failure_mode, wall_ms, tokens_in, tokens_out, monetary, currency,
cost_grade, prev, prev_hash, hash}`. `trace-close` enforces the
spec's honesty rules at the CLI: `wall_ms` is required; a non-ok
outcome requires a factual `--failure-mode`; `--monetary` requires
`--currency` and is otherwise null; `cost_grade` is `measured`
(the API reported it) or `reported`, else null.

**Step 2 — harness wiring.** `bin/tessera-serve start` mints at
submission (payload hashed = the start command spec; summary is
counts only). The already-running and no-binary exits close the
trace `refused` with the factual mode; the existing detached ready
waiter closes it `ok` when this run's ready line lands, `failed`
when the server exits first, or `timeout` when its 180 s cap
elapses with the server still loading. `bin/tessera-ask` mints
after the model is known and before the POST (the pre-submission
exits — empty prompt, no jq, no model answering — submit nothing
and mint nothing): HTTP 200 with a reply closes `ok` with
`tokens_in`/`tokens_out` from the usage block when reported
(grade `measured`); an empty reply closes `failed`; a non-200
closes `failed` with `server answered HTTP <code>`; a curl-level
failure closes `timeout`. All trace calls follow the scripts'
existing best-effort pattern: guarded, silent on failure, never
blocking the operation.

**Privacy:** payloads are hashed, never stored; summaries are one
line of counts; no prompt text, reply text, or identifiers appear
in any trace record (suite-tested).

**Tests:** `tests/test_traces.py` (stdlib unittest, run
`python3 -m unittest discover -s tests` from the panel dir) covers
commit minting + lane decode, outcome close + append-only,
chain verification (including tamper failure), failed-run
failure_mode, monetary/currency discipline, privacy, fallback-mint
parity with the substrate, and a perf-DB regression pass.
