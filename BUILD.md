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
