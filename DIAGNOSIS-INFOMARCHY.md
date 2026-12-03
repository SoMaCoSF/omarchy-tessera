<!--
  SOM-DOC-11006-v1.0.0
  DIAGNOSIS-INFOMARCHY: why Infomarchy does not launch from the
  Tessera panel — graded findings and the fixes applied to the
  plugin's own install/launch code.
  Founder report: 2026-12-02 12:30 PT, device-side ("it's not
  launching infomarchy"). Scope: read-only diagnosis plus fixes to
  OUR code only, local working copy, no push, no device access.
  Grades: PROVEN = read in the named source in this session.
  REPORTED = consistent with the record, settled only on the box;
  each names the exact evidence that settles it.
  Sources: bin/infomarchy-install, Panel.qml, bin/tessera-probe,
  bin/tessomaco (this repo); studies/infomarchy-launch.md and
  studies/station-panels.md (plugin studies, source-cited there);
  harvest clone ~/workspace/harvest/infomarchy/repo (stock 13cc1f9
  + provider draft 809a2c2).
-->

# Diagnosis — Infomarchy does not launch from the Tessera panel

## The path as built

```mermaid
flowchart TD
  subgraph install["INSTALL — Panel.qml installInfomarchy() :350 / tessomaco infomarchy"]
    I1["bin/infomarchy-install"] --> I2{"plugin dir exists?<br/>infomarchy-install:41"}
    I2 -->|"yes (pre-fix: dir alone)"| IX["'already installed' — P3 partial-clone trap"]
    I2 -->|no| I3["omarchy plugin add github.com/nixfred/infomarchy<br/>--enable --yes · :61"]
    I3 --> I4{"exit 0 AND dir exists?<br/>:61-62"}
    I4 -->|yes| IY["'installed — open the desk'<br/>P4: enabled + bun never checked"]
    I4 -->|no| IZ["'install failed' + log path"]
  end
  subgraph launch["LAUNCH — Panel.qml openInfomarchy() :357 (pre-fix)"]
    L1["Quickshell.execDetached<br/>omarchy-shell shell toggle nixfred.infomarchy '{}'<br/>command itself CORRECT (study Q4)"] --> L2["??? — P1: no feedback,<br/>no liveness check"]
  end
  subgraph gates["DOWNSTREAM SILENT GATES — nothing in our panel could see these (P5)"]
    G1["not enabled in shell.json<br/>→ scope never loaded → toggle no-ops (P2)"]
    G2["dashboardVisible persisted false<br/>→ wallpaper renders, cards never appear (D1)"]
    G3["deskWorkspace persisted N<br/>→ cards on one workspace only (D2)"]
    G4["bun absent from shell PATH / collector error<br/>→ desk area alive, data never builds (D3)"]
    G5["Station holds the omarchy.background clone role<br/>→ Infomarchy service not the loaded background (D4)"]
  end
  IY -.-> L1
  L2 -.-> G1 & G2 & G3 & G4 & G5
```

Two paths only. Install: the panel button (Panel.qml:350-355) or
`tessomaco infomarchy` (bin/tessomaco:125-126), both exec
`bin/infomarchy-install`, a wrapper over one public shell act.
Launch: the "Open the desk" button (Panel.qml:1038-1044) →
`openInfomarchy()`. Service.qml has no Infomarchy reference at all.

**The unsent provider draft does not bear on launching.** Install
pulls the public repo (`infomarchy-install:24,61`); the draft
(809a2c2, harvest clone HEAD over stock 13cc1f9) is a collector
data-layer patch that exists only in the harvest clone and in
`docs/upstream-infomarchy-pr.md`. It changes what the desk can
*show* (a Tessera provider), never whether it opens.

## Findings — PROVEN from code (ours)

- **P1 · Launch was fire-and-forget.** Pre-fix Panel.qml:357-360:
  `execDetached` and nothing else — no notice set (contrast
  `openDashboard()`, which at least sets one), no result read back,
  no liveness check. Every downstream no-op presented identically:
  click, nothing, no reason. This is the defect that turned each
  gate below into a founder report instead of a panel message.
- **P2 · "Open the desk" was offered while not enabled.** The
  button renders whenever `probe.infomarchyInstalled`
  (Panel.qml:1038-1044) while the status text directly above it
  prints "(not enabled in shell.json)" when the probe's rule
  (bin/tessera-probe:160-170) says the plugin is disabled. Toggling
  a scope the shell never loaded is a silent no-op by construction.
- **P3 · "Already installed" accepted any directory.**
  Pre-fix infomarchy-install:41-46 (and the probe's installed flag,
  bin/tessera-probe:152-158): directory existence was the whole
  test. A partial clone left by an interrupted `omarchy plugin add`
  reads as installed forever, the Install button disappears (it is
  gated on `!probe.infomarchyInstalled`), and the desk can never
  load from the partial tree.
- **P4 · The install verdict ignored the gates it could check.**
  Pre-fix infomarchy-install:64: success printed "open the desk
  from this panel" unconditionally — never mind enabled state
  (locally checkable, the probe already implements the rule) or
  bun (without it the collector never runs and the desk stays
  empty; the script's own header says so).
- **P5 · The panel is blind to Infomarchy's own desk gates.**
  Zero references to `dashboardVisible`, `deskWorkspace`, or
  passthrough anywhere in Panel.qml or bin/ (grep, this session).
  Installed + enabled + toggled can still mean no cards, and
  nothing in our surface could see or say why.

## Findings — REPORTED-only (the box settles each)

- **D1 · `dashboardVisible` persisted false** — the launch
  study's best single explanation when installed+enabled: SUPER+I
  state persists in `~/.local/state/infomarchy/dashboard.json`;
  wallpaper renders, SUPER+D opens a plain photo, no cards ever.
  **Settles it:** `omarchy-shell infomarchy getDashboardVisible`.
- **D2 · `deskWorkspace` persisted non-zero** — same absence on
  every workspace but one. **Settles it:**
  `omarchy-shell infomarchy getDeskWorkspace`.
- **D3 · Collector never delivers** — bun resolved by bare name
  from the *shell process's* PATH (study Q2a), or collector.ts
  erroring. **Settles it:** the desk's own status line — bun hint
  vs `collector error · …` vs stuck `collecting…`.
- **D4 · Background-role contention with Station** — the shell
  keeps one active `omarchy.background` clone; if Station holds
  the role, Infomarchy's service is not the loaded background, and
  its namespace cover-detection restacks on Station's layer events
  (station-panels study: Station wallpaper ns `station-wallpaper`
  at Bottom sits above Infomarchy's Background-layer surface).
  **Settles it:** which plugin owns the background role on the
  box. Truce if Station owns wallpapers:
  `omarchy-shell infomarchy setWallpaperPassthrough true`.
- **D5 · Hot-load after `plugin add`** — our code assumes the
  toggle works immediately after install+enable; whether the
  shell exposes a third-party service scope without a restart is
  not in our records. **Settles it:** Open the desk right after
  install vs after `omarchy restart shell` — if only the latter
  works, this was the cause.

**Ruled out** (launch study, source-cited there): the summon
command (verbatim the author's own SUPER+D binding), settings
load failure (defaults still reach `ready`), RemapGuard (fails
soft), working-directory assumptions (paths absolute via
`Qt.resolvedUrl`), layer/namespace mismatch on Infomarchy's side
(its surface is the stock `omarchy-background` namespace at
Background layer — the mismatch risk is the Station contention in
D4, not Infomarchy's declaration).

## Fixes applied (working copy, uncommitted, no push)

Backups first, per file: `bin/infomarchy-install.bk-11006`,
`Panel.qml.bk-11006`. Every remedy below is a panel control or
the shell's own plugin-settings UI — no fix requires hand-editing
files on the box (panel-editing law).

1. **`bin/infomarchy-install` — integrity gate (fixes P3).** The
   already-installed path now requires a manifest that parses with
   `.id == "nixfred.infomarchy"`; a bare directory reports
   "a partial Infomarchy install is present … remove
   nixfred.infomarchy in the shell's plugin settings, then
   install again" instead of claiming an install.
2. **`bin/infomarchy-install` — truthful verdict (fixes P4).**
   Post-install, the script applies the probe's shell.json rule
   and a bun check, and its one line now says which world we are
   in: not-enabled (desk cannot open yet), bun-missing (desk
   stays empty), or enabled (open the desk).
3. **`bin/infomarchy-open` — NEW (fixes P1, P2; names P5's
   check).** Checks manifest integrity, then enabled state (same
   shell.json rule); fires the identical toggle; then polls
   `hyprctl layers` (~2 s) for the `infomarchy-overlay` namespace
   and prints one honest line: surface live, or not live with the
   exact `getDashboardVisible` check to run. Exits 0 always, one
   summary line on stdout — the plugin's standing honesty
   contract.
4. **`Panel.qml` — launch routed through the check.**
   `infomarchyOpenPath` property; `infomarchyOpenProcess`
   (StdioCollector → `root.notice`, the install process's own
   pattern); `openInfomarchy()` runs the wrapper and shows
   "opening the Infomarchy desk…" while it works. The bare
   execDetached toggle is gone.

**Exercised on this VM:** `bash -n` clean on both scripts; five
sandbox-HOME branches of the new/changed script paths each print
their intended line (not installed · partial dir · good manifest
· installed-not-enabled · enabled-but-unverifiable). Panel.qml
braces balanced (218/218) and wiring refs consistent; QML compile
UNVERIFIED (no qmllint on this VM) and device behaviour
REPORTED-only until run on the box.

**Residual R1 (not fixed, deliberately):** the probe's installed
flag is still directory-only, so with a partial clone the panel
shows "installed" and hides the Install button while the install
script refuses the tree. The coherent remedy is the shell
settings removal the new line names; tightening the probe is a
follow-up if Prime wants the panel to say "partial" itself.

## Device verification (panel-first, in order)

1. When the fix ships in a plugin update: open the panel →
   Infomarchy group. If not installed, Install and read the
   verdict line — it now names enabled / not-enabled /
   bun-missing outright.
2. Click **Open the desk**. The notice now reports one of: not
   installed · not enabled · "desk open: the infomarchy-overlay
   surface is live" · surface not live + the check to run.
3. If not live, the discriminating checks in order:
   `omarchy-shell infomarchy getDashboardVisible` (D1) → the
   desk's status-line text (D3) →
   `omarchy-shell infomarchy getDeskWorkspace` (D2) →
   passthrough truce if Station owns wallpapers (D4).
4. If the desk opens only after `omarchy restart shell`, report
   that back — it settles D5 and the install verdict gains a
   "restart the shell" line.
