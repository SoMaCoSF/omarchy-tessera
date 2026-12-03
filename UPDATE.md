<!-- SOM-DOC-11004-v1.0.0 | Ghost Catalog | tessera plugin update assessment + reinstall package, 2026-12-02 -->

# Tessera plugin — update assessment, 2026-12-02

Founder directive 2026-12-02 11:57 PT: assess what needs updating, and
prepare a reinstall for the Omarchy machine, because Qwen never answered
through the panel and that blocks the remove-your-data work. Founder
addition 12:00 PT: Check for updates always fails too; audit it as well.

State of the trees at audit time:

- `tessera-repo/` (git, SoMaCoSF/omarchy-tessera): master @ `8b5ca95`,
  **v0.11.0**, clean working tree. This is the pushed state.
- `tessera-panel/` (working copy, not a git checkout): manifest
  **v0.12.0** = the billing-trace tranche (SOM-DOC-10983) steps 1–2
  built 2026-12-01, uncommitted (there is no repo here to commit to;
  the changes exist only as this tree plus `.bk-*` backups). Steps 3–5
  not started. Trace tests pass on this VM: 15/15
  (`tests/test_traces.py`, run 2026-12-02).
- Upstream tesserax: plugin's exercised/graded baseline is **0.4.15**
  (FEATURE-MAP, SOM-DOC-10962). There is no version pin in the install
  path — `bin/tessera-install` runs the official installer, which
  installs the current release. Current upstream release is **v0.4.20**
  (GitHub API, 2026-12-02: releases 0.4.16–0.4.20 published
  2026-11-30 → 2026-12-02; v0.4.20 is the latest, nothing newer).
  Delta 0.4.15 → 0.4.20 per SOM-DOC-10981 and FEATURE-MAP seam 3:
  native Qwen3.5 vision (0.4.16+), the qwen3.8-27b catalog recipe,
  EXLR8 bit235 serving on Metal. A "pin bump" here means re-grading
  the plugin against the new binary (FEATURE-MAP refresh + exercise),
  not editing an install pin.

## The ask path, and where the failures sat

```mermaid
flowchart LR
    P["Panel.qml<br/>Conversation view"] -->|reads thread via| PR["bin/tessera-probe"]
    PR -->|reads| MEM[("state dir mem.jsonl<br/>~/.local/state/omarchy/tessera/")]
    P -->|ask| A["bin/tessera-ask"] -->|POST /v1/chat/completions| T["tesserax server<br/>127.0.0.1, port file"]
    T --> Q["Qwen (recipe qwen3-0.6b default)"]
    T -->|reply appended| MEM
    RYD["ryd-ask (remove-your-data)"] -->|same port-file contract| T
    X1["FAILURE 1: probe parsed mem.jsonl as ONE JSON stream —<br/>a single corrupt line blanked the whole thread"] -.-> PR
    X2["FAILURE 2: panel cleared the reply line on refresh —<br/>a good reply vanished"] -.-> P
```

## Bucket 1 — fixes the Qwen blocker

**Root cause (diagnosed 2026-11-30, recorded in the plugin README,
"the station round" v0.10.0).** The model was answering; Sam never saw
it. Two display-side defects:

1. `bin/tessera-probe` parsed `mem.jsonl` with a whole-stream `jq -s`;
   one corrupt line (an interrupted append) made the parse fail and
   the Conversation thread rendered empty while the records sat intact
   on disk.
2. Panel.qml cleared its reply line on refresh, so a good reply could
   vanish even when the thread read worked.

**Fix state: FIXED IN CODE, shipped in v0.10.0, present in v0.11.0.**
The probe now parses per line (`jq -R 'fromjson? // empty'`, tessera-probe
in both trees — the two copies are byte-identical), and the reply
persists across refresh. A Diagnose ask button / `tessomaco doctor`
ask-path check ships with it (memory validity count, timed
micro-completion, reply shape). **v0.12.0 contains no additional ask
fix** — its delta over v0.11.0 is only the billing-trace wiring in
tessera-ask / tessera-serve / tessera-perf.

**Why Sam's box still fails:** the record shows the plugin installed
on omen-02 on 2026-11-29 (memory log 2026-11-29), when the current
version was ~0.2.0 — before the fix existed. No device-side update
past that install is recorded. The reinstall package
(`dist/tessera-panel-reinstall.zip`, v0.11.0 @ 8b5ca95) plus the
state step in `dist/REINSTALL.md` (move
`~/.local/state/omarchy/tessera/mem.jsonl` aside, backup-first — state
lives outside the checkout, so a file reinstall alone keeps the
corrupt line in place; the fixed probe tolerates it, the move removes
it) closes the blocker. Device acceptance is Sam's run of the
REINSTALL.md verification step; nothing here is device-proven.

**The RYD block, mechanism (from the records):**
`removeyourdata-panel/bin/ryd-ask` (SOM-DOC-10974) is the local-agent
seat for the removal campaign — counts mode advises on queue counts,
`--drive` mode returns a concrete plan with exact `ryd.py` commands
and drafts. It talks to the same tesserax server through the same
port-file contract (`~/.local/state/omarchy/tessera/port`), per the
SOM-DOC-10981 ingest map (`ryd-ask (unchanged)` off the shared
contract). With the panel's ask path returning nothing visible, the
local model seat Sam's RYD intake runs through is dead. Recorded
nuance: the two diagnosed defects are panel-display defects; ryd-ask
prints the model's answer on stdout and does not read mem.jsonl, so
whether ryd-ask itself ever failed on the box is NOT pinned by the
record — what is pinned is that Sam's RYD work routes through this
machine's Tessera serving, which he experiences as broken.

## Bucket 1b — Check for updates always fails (founder addition)

**Code path** (`bin/tessera-update-check`, read-only, prints one JSON;
Panel.qml shows "check failed — no answer from the release sources"
when the JSON is null, or per-side "check failed" when `checked` is
false):

- Plugin side: primary = `curl` the raw manifest at
  `https://raw.githubusercontent.com/SoMaCoSF/omarchy-tessera/master/manifest.json`,
  jq-parse `.version`, string-compare against the local manifest.
  Fallback (v0.6.1+) = `git ls-remote` SHA comparison against the
  installed checkout's own remote — **only if the plugin dir contains
  `.git`**.
- Tessera side: primary = `api.github.com/repos/kindlingai/tessera/releases/latest`
  `tag_name`; fallback = the `releases.atom` feed. Both fallbacks were
  added at v0.6.1 after the documented omen-02 device finding
  (2026-11-29: the 0.6.0 check failed on the box while passing from
  the build VM; GitHub API rate limits were the named suspect).

**Endpoint state, checked 2026-12-02 from this VM:** the plugin repo
is public, default branch master, the raw manifest URL returns 200
and parses (version 0.11.0). The repo has **no GitHub releases** —
true, and irrelevant to the checker, which never reads plugin
releases. kindlingai/tessera releases exist (latest v0.4.20). The
checker run on this VM returns `checked: true` on both sides. So the
sources are live and parse today; no URL or format correction is
owed, and none was made.

**Grade: REPORTED-only for the current failure.** The code admits
four box-side failure modes the VM cannot reproduce: (a) the box's
egress to GitHub fails — all four sources are GitHub over HTTPS, so
the fallbacks diversify the source, not the network path; (b) the
install is not a git checkout (folder drop), silently disabling the
plugin-side fallback; (c) `jq` or `curl` missing — the final `jq -n`
is the output itself, so a missing jq yields no JSON and the panel
reads total failure; (d) the box still runs a pre-0.6.1 checker from
the 2026-11-29 install, which had no fallbacks at all. REINSTALL.md
step 6 captures the settling evidence on-device: the checker's own
JSON (which side says `checked: false`), `.git` presence in the
plugin dir, a hand `curl` of the raw manifest URL, and the durable
verdict lines the checker writes via `bin/tessera-log` to
`~/.local/state/omarchy/tessera/logs/`.

**Does the reinstall fix it?** If the cause is (d) — most consistent
with the install record — yes: v0.11.0 carries the fallback checker.
If the cause is (a), no reinstall fixes it; the evidence step names
it. REINSTALL.md therefore prefers the `omarchy plugin add` route
(real checkout, `.git` present, fallback armed) and flags the zip
route's fallback caveat.

Minor, noted not fixed: the version compare is string inequality
(`!=`), so a local build ahead of master also reports "update
available". Harmless at v0.11.0 == master; a semver compare is a
bucket-2 candidate, not a one-line correction. Also stale: the
`tessomaco doctor` memory message still says an invalid line "blanks
the panel's thread — the probe reads the log as one JSON stream",
which stopped being true at v0.10.0.

## Bucket 2 — should update

- **tesserax 0.4.15 → 0.4.20 re-grade** (FEATURE-MAP refresh against
  the new binary; the install itself is one official-installer run,
  REINSTALL.md step 5). Unlocks the 0.4.16+ surface: Qwen3.5 vision,
  the 27B catalog recipe. Exercise owed on the VM before any device
  claim, per the usual grading.
- **Billing-trace tranche state:** steps 1–2 built and tested locally
  (v0.12.0 tree); steps 3–5 not started (per BILLING-TRACES.md: the
  remaining surfaces and close-out). It should either be finished and
  pushed as a real version or explicitly parked — it currently lives
  only in an uncommitted working copy with `.bk` backups.
- Semver-aware update compare (above) and the stale doctor wording
  (above): small, ride along with the next version.

## Bucket 3 — gated on Sam

- **0x521 ruling.** The v0.12.0 trace lane mints PROVISIONAL
  identities under type `0x521`; two other claimants hold the same
  type (Says Mesh mesh-device lane; the RYD family deliberately
  skipped it). Installing v0.12.0 starts that minting on the device.
  Ruling first, then commit/push of the tranche.
- **FEATURE-MAP §8 model-source pick.** The panel's serve path passes
  only `--recipe`; a local model folder (an HF snapshot dir, the
  common case) cannot start through the panel — documented live
  failure: `--recipe` at a bare snapshot dies with
  `model/recipe.toml: No such file or directory`, while `--model`
  serves the same dir cleanly. The candidate surface is specified
  (Recipe / Local folder / HF reference); the pick is Sam's. Note
  this is a second, independent way to "never get a response" if a
  serve was ever pointed at a folder — the record does not say Sam
  hit it; it is named here so the reinstall verification distinguishes
  it (serve.log shows the recipe.toml error verbatim).
- **27B exercise** (SOM-DOC-10981): Qwen3.8-27B EXLR8 bit235 on a
  24 GB Mac — not this machine, not started.
- **Push:** nothing in this assessment pushes or publishes. The
  v0.12.0 tranche commit/push waits on the 0x521 ruling.

## Qwen weights license — the owed read, closed

Read 2026-12-02 at the source. The model the 27B work targets is
**Qwen/Qwen3.8-27B**; the quantized weights are
**bertholomus/Qwen3.8-27B-exlr8-bit235** and
**kindlingai/qwen3.8-27b-exlr8-bit235**.

- Qwen/Qwen3.8-27B model card declares `license: apache-2.0`, and the
  repo carries a `LICENSE` file whose text is the genuine Apache
  License, Version 2.0, January 2004 (full text, 201 lines, fetched
  and read).
- Both EXLR8 weight repos declare `license: apache-2.0` on their
  cards; bertholomus's repo README states: "Recipe scripts and
  documentation are licensed under Apache-2.0. Model weights remain
  subject to their upstream Qwen license."
- **Verdict: the Qwen3.8-27B weights are Apache-2.0.** Redistribution
  is permitted under Apache-2.0 terms (license + notice preservation).
  This corrects the SOM-DOC-10981 harvest note "the weights are not
  [Apache-2.0]" — that caution was written before the card was read;
  the read now closes it. The plugin's default model, Qwen/Qwen3-0.6B,
  is likewise Apache-2.0 (card + LICENSE link verified).

## Update-contract adoption — 2026-12-02 (SOM-DOC-11016)

The fleet UPDATE contract (~/workspace/omarchy-plugin/UPDATE-CONTRACT.md)
now governs this plugin's update path; Tessera is one of its two
reference implementations.

- `bin/tessera-update-check` emits the contract's typed states per
  component (plugin + tessera): `state` current|available|ahead|unknown,
  `reason` when unknown, graded `source` (manifest/api primary,
  ls-remote/atom fallback), and the contract `components` array
  alongside the legacy blocks. The string `!=` compare is gone:
  versions compare as versions on both paths, and the ls-remote
  fallback orders differing pins by git ancestry or reports
  `unknown` with the reason. Legacy `checked`/`updateAvailable` are
  computed from the state (`updateAvailable ⟺ available`).
- `bin/plugin-update` is the contract apply verb: a snapshot step
  copies the installed plugin into `~/.local/state/omarchy/tessera/backups/<ts>/`
  (outside the plugins dir — the duplicate-manifest lesson), then
  the existing fetch + remove/re-add carry-in, detached shell
  restart, and exactly one final `verdict: ...` line on every path.
  Also fixed: the `--full` path read `.tessera.installed` from the
  check JSON, a field that never existed; it reads `.tessera.current`.
- Panel Updates group: readout renders the typed states
  (ahead and unknown + reason included), Update controls enable
  only on `available`, and the apply verdict line is shown in the
  group after a run.
- Tests: `tests/test_update.py`, 11 cases (classification incl.
  the ahead regression and unorderable-pins unknown; apply dry
  paths against a fake `omarchy`: updated / already current /
  carry-in / failed-at-fetch, snapshot location asserted). Full
  suite on final bytes: 26/26 (15 traces + 11 update).
- Remainders: changes are uncommitted in this working copy (there
  is no repo here; the commit/push is the founder's tap, as with
  the v0.12.0 tranche). QML rendering UNVERIFIED — no QML runtime
  on this VM; the panel changes are pattern-built on the existing
  Updates group. The box still runs its older install until the
  founder reinstalls; nothing here touches the device.
