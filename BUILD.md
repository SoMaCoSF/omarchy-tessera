# Build record — tessera-repo

This record begins with the QML load-gate build, 2026-12-03; earlier build history lives in the repo's commit log and docs.

## QML load gate — v0.12.2 (2026-12-03)

- **The gate (fleet law).** Founder order, 2026-12-03
  ~04:28 PT: every panel ships with a load gate, after
  somacomarchy.forma's panel failed to launch on the
  founder's box for a type-mismatched QML initializer no
  structural test could see (forma 0.4.3 proved the
  pattern). `tests/qml_load_gate.py` loads Panel.qml, Service.qml and Content.qml
  under a real Qt6 runtime — the fleet qml-rig's venv,
  stubs and registered types, the surfaces' own processes
  running against a fixture HOME — captures every Qt
  warning, and fails on any invalid-assignment warning
  or any surface that errors or fails to create.
  `tests/test_tessera_qml_gate.py` drives it from the suite (stated
  skip when no rig is reachable, the fleet discipline).
- **Result.** First run on the v0.12.1 bytes: PASS —
  all three surfaces created, zero component errors,
  zero invalid assignments. Recorded warnings are the
  rig's own artifacts, not graded: the ColorStub
  non-bindable notices, and two `Unable to assign
  [undefined] to int` lines where the rig's Style stub
  carries no value for a `Style.font.*` size the panel
  reads (the shell's Style carries it). No defect found;
  no QML changed.
- **Grades, honestly.** Suite tally in the ship record.
  The gate proves the surfaces INSTANTIATE under a real
  Qt runtime; layout, look and feel on the device remain
  the founder's box grade, as every wave before.

## The lane talk verdict — v0.12.2 (2026-12-03)

Same ship as the gate above: the tessera-focus build
(founder order, 2026-12-03 ~04:28 PT) landed in this tree
while the gate crew's files stood untracked, and the two
ship together at v0.12.2 — the gate files byte-identical
to the gate crew's, their record above untouched.

- **bin/tessera-lane.** Forma 0.4.4's connection contract
  at the lane's source: health, the model named, then the
  TALK check (one bounded minimal exchange through the
  serve's own chat path) plus the serve-log read. Grades
  `serving` only when the exchange answers,
  `unreachable-model` when health answers but the model
  cannot be talked to, `down` with its reason — the same
  words forma and conversation grade it with. Cached in
  the tessera state dir (lane-state.json) with its age.
- **The probe carries the cache** (never the exchange —
  the 15s poll must not generate on the model). The panel
  header and the contained seat show the verdict; it
  refreshes on panel open, on the Talk check press, and
  after a serve start or stop (the lifecycle hook).
- **Grades, honestly.** The gate proves instantiation;
  the lane fixtures prove the contract against a stub
  serve. On-box talk against the real Qwen serve is the
  founder's box grade, unproven here.

- **Ship tally (combined v0.12.2).** Suite on the final
  bytes: 34 tests green in the tree (27 at v0.12.1 + 7 new
  lane tests; the gate ran, not skipped) and 34/34 from a
  fresh clone of the pushed head 9c22d1c, cloned beside the
  qml-rig so the gate binds. The fleet index row
  (somacomarchy-plugins) moves to 0.12.2 — WITNESS's act,
  not this build's.

## The serve settings surface — v0.13.0 (2026-12-03)

Founder widening (2026-12-03 ~06:12 PT): "we need to be
able to control all the tessera settings in a panel" — the
context-window ask (~06:11 PT) generalized to the whole
launch surface. Tree state at build time: this tranche
was built in a tree also carrying the Infomarchy phase-4
writer and the security-posture record (SOM-DOC-11073:
docs/SECURITY-POSTURE.md, tests/test_posture.py, the
probe's posture block) as uncommitted sibling work.
Landing, as it fell: phase 4 committed first as v0.12.3
(a2bd760), its commit also carrying this build's
manifest/README edits (the 0.13.0 version line and the
settings clauses rode with it — content as written, noted
here for attribution); the posture artifacts and this
settings build then land together as the v0.13.0 commit,
graded by the combined suite on the merged bytes.

- **Where the window was decided (as found).** Nowhere in
  the plugin: `bin/tessera-serve` passed no
  `--max-model-len`, and no recipe set one. The 4,096 was
  the upstream serve's built-in default
  (`frontend/serve/src/start.rs`, `Options::default()`),
  reported back on the model card as `max_model_len`
  (`frontend/serve/src/lib.rs`: `"max_model_len":
  m.info.context`, with `Info.context` taken from the
  option). The seam is therefore the launch flag the plugin
  already owns: pass `--max-model-len <n>` at start and the
  card — the consumers' capacity source — reports the new
  window after restart, no consumer change.
- **bin/tessera-settings (new).** The one schema for the
  serve's launch surface (48 serve flags in the artifact's
  checked-in `frontend/cli/cli.json`, defaults and value
  shapes from `start.rs`): 39 typed settings + the recipe /
  backend the panel already owned. Verbs: `list` (schema +
  stored values + per-setting grading unset / pending /
  applied against serve-launch.json + the model facts),
  `set` / `unset` (validated writes to ui-state.json with
  the tessera-ui-state discipline), `flags` (the guard's
  launch inputs; a stored value that no longer validates
  returns a named refusal instead of argv). Context guards:
  floor 2,048 (the plugin's, named as such); ceiling = the
  model's native context read from its own config.json
  (card root → local dir → hf: snapshot → HF-cache tail
  match), refused with the max and its source named; no
  readable config → no invented ceiling, stated.
- **bin/tessera-serve.** At start: flags + env from the
  verb, a settings refusal refuses the start in the guard's
  own honesty shape (says it, journals it, closes the trace
  refused, exit 0, nothing spawned), and serve-launch.json
  records {at, recipe, backend, pid, settings, flags, env}.
  Stop removes the record (nothing is applied when nothing
  runs). Every launch route (panel, contained seat, shell
  service) rides this guard, so every route applies the
  settings.
- **bin/tessera-probe / Probe.qml.** The card's
  `max_model_len` and `root` are surfaced (server.maxModelLen
  / modelRoot — before this build the probe kept only the
  card ids); the settings verb's `list` object is embedded
  verbatim as `settings`, its facts as `modelFacts`. The
  probe/verdict now reflects the applied values.
- **Panel.qml — the Serve settings group.** Premise line,
  the serving window read from the card, six sections
  (Core / Generation / Memory and KV / Serving / Switches /
  Machine / Advanced) of SettingRow controls in the panel's
  own idioms (field+Set, checkable choice buttons, On/Off),
  each labeled with its flag/env name, its artifact default,
  and its grading; the context row carries the native max
  with its source, the floor, and the serve default beside
  the control. The verb's refusals print verbatim. A pending
  change while serving offers **Restart serve to apply** —
  stop chained into start inside the existing lifecycle
  process's finisher; no new lifecycle machinery. Settings
  writes never ride the station-prefixed saveUi route (one
  serve per box).
- **Not exposed, named.** Sampling defaults: the serve
  accepts none (per-request only) — nothing to expose.
  `--api-key`: not a panel control (secrets law;
  bin/tessera-env is the shelf). `--host` / `--port` /
  `--port-file`: fixed by the plugin's loopback +
  port-file contract. The diagnostic TESSERA_ env family
  (PROFILE, DUMP_SITES, CHECK, COSTS, EMULATE, …): engine
  diagnostics, not serving settings. Recipe-level serve
  config in recipe.toml: superseded for panel purposes by
  the state route (the file route remains the artifact's
  own, untouched).
- **Fixtures (tests/test_settings.py, 13).** A stub
  tesserax records argv/env and serves a card whose
  max_model_len is the launched value: unset → no flag,
  card 4096, launch record {}; serveCtx 8192 → argv
  carries it, card 8192, probe maxModelLen 8192, setting
  graded applied, a later 16384 graded pending while the
  running card still reads 8192; env + raw-flag ordering;
  both refusals at the verb (floor named; ceiling named
  from a planted HF-cache config at 32,768, the at-max set
  accepted); no-config → no invented ceiling; enum/floor
  bounds; the extra-flags smuggle refusals; the guard
  backstop (hand-edited ui-state at 999,999 → start
  refused, stub never spawned, journal names it); probe
  facts from the planted config; panel/probe structure.
- **Grades, honestly.** Suite tally in the ship record.
  The QML gate proves the surfaces instantiate under a
  real Qt runtime; the settings group's look and feel on
  the device remain the founder's box grade. On-box: the
  first real restart at a new window (card read on OMEN)
  is the acceptance act, unproven here.
- **Ship tally (v0.13.0).** Suite on the final merged
  bytes (settings + the SOM-DOC-11073 posture artifacts,
  post-renumber): 60 tests green in the tree and 60/60
  from a fresh clone of the ship tree, cloned beside the
  qml-rig so the gate binds (13 new settings tests, 8
  posture tests, on the v0.12.3 base). The fleet index
  row (somacomarchy-plugins) moves to 0.13.0 — WITNESS's
  act, not this build's.

## Infomarchy record-first — v0.13.1 (2026-12-03)

Founder correction (2026-12-03 ~06:41 PT, enforced): the
record is kept BY MODEL at the Infomarchy level whether or
not the tracker plugin is seated — a record that only
exists when the desk is enabled is not a record.
`nixfred.infomarchy` is DISABLED on the founder's box, so
the v0.12.3 writer's presence gate meant asks there
recorded nothing at all: `record_infomarchy_usage` returned
`{written: false, reason: "tracker absent"}` before folding
the ledger, and those asks were lost entirely.

- **bin/tessera-ask.** The presence gate is deleted
  (`infomarchy_present` had no other caller): on every
  completed ask the writer ALWAYS folds into
  `usage-ledger.json` and ALWAYS rewrites
  `somacomarchy-tessera.json`, creating the state and
  agents-usage dirs if absent (the write path's existing
  `mkdir -p`). Seating now controls only readership — the
  collector reads the projection when the desk is enabled.
  Unchanged receipts: a lane that reported no usage still
  receipts `{written: false, reason}` without writing; a
  failed write receipts its reason and never fails the ask.
  By-model verified: `$model` still comes from
  `GET /v1/models` (`.data[0].id`) at ask time, and the jq
  fold keys `todayTokensByModel` / `modelUsage` by it. The
  totals-only seam (no WINDOW meter, no known window,
  SOM-DOC-11071 phase 4) is unchanged by this build.
- **Fixtures (tests/test_tessera_ask.py).** The old
  absent-tracker fixture is inverted: tracker absent now
  WRITES the projection with the ask's totals, receipt
  `written: true` on the mem record. New: two-model
  accumulation — two asks under two model ids (the fake
  serve's `/v1/models` id is fixture-swappable) yield both
  keys in `todayTokensByModel` / `modelUsage` with
  separated totals. Projection-written/accumulated,
  lane-no-usage, and the real pin-collector readback
  fixtures stay green.
- **Tree sweep (other POST /v1/chat/completions callers).**
  `bin/tessera-lane` — the TALK check: a probe/check (one
  bounded minimal exchange, "Reply with one word: ready",
  max_tokens 32), not a user ask; records no usage (its
  verdict caches to lane-state.json only). `bin/tessomaco`
  `doctor` — a probe/check (timed micro-completion, reply
  shape only), not a user ask; records no usage.
  `bin/tessomaco ask` delegates to `bin/tessera-ask`, so
  user asks through it record as above. `bin/tessera-probe`
  POSTs nothing (GET /health, /version, /v1/models only).
  No other caller in bin/ POSTs to the chat path.
- **Ship tally (v0.13.1).** Suite on the final bytes:
  61 tests green in the tree (60 at v0.13.0 + the new
  two-model fixture) and 61/61 from a fresh clone of the
  pushed head, cloned beside the qml-rig so the gate
  binds. The fleet index row (somacomarchy-plugins) moves
  to 0.13.1 — WITNESS's act, not this build's.

## Security posture audit — SOM-DOC-11073 (2026-12-03)

- **Stamp renumber.** This record shipped through the
  settings build below at the parent's direction. Its
  original stamp, SOM-DOC-11072, collided with the Forma
  Wire infographic's (the parallel race: both assigned in
  the same hour, each ledger-verified free in its own
  act); the infographic keeps 11072 and this doc is
  renumbered to SOM-DOC-11073 across every carrier (Ghost
  header, self-reference, the probe's posture block, the
  posture tests, this section), recorded in
  STAMP-LEDGER.md in the same act.
- **The audit (docs/SECURITY-POSTURE.md).** Founder questions
  2026-12-03 ~06:16 PT — is the local Qwen calling home, and what
  can Tessera reach on the system. REA at the pin the box runs
  (kindlingai/tessera v0.4.20, d2b4fc54), full-sweep method stated
  in the doc. Headline: while serving, the serve makes no outbound
  calls and its crate carries no HTTP client; every egress act in
  the binary is an operator-triggered fetch (HF weights on cache
  miss only; the vendor catalog GET never fires for the builtin
  qwen3-0.6b; the plugin's install act is a vendor curl|sh, named
  plainly). The served model is a safetensors HF snapshot, not a
  GGUF — the correction is printed at full size in the doc, with
  the weakest link beside it (no content-hash verification of
  downloaded weights found at the pin).
- **The posture block.** bin/tessera-probe's JSON gains a
  `posture` object — the audit as data (bind, serve user read
  live, upstream pin, default-model provenance, the three egress
  acts that can leave the box under fleet wiring, the telemetry
  and tool-execution verdicts). The Infomarchy incorporation
  reads it from there. tests/test_posture.py (8 tests) holds the
  block's bind host equal to bin/tessera-serve's launch line.
- **Ship state.** Suite 60/60 in this tree; clone proof on
  pristine HEAD + this build's three artifacts only: 42/42 (the
  baseline's one stated skip). No version bump here: the probe
  file also carries the settings build's in-flight work, so this
  build's files (docs/SECURITY-POSTURE.md, the probe block,
  tests/test_posture.py, this section) land with that build's
  pending ship rather than seizing its commit.
