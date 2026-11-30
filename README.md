# somacomarchy.tessera — Tessera, seated in Omarchy

> **A bridge, not a container.** A local [Tessera](https://github.com/kindlingai/tessera)
> inference server gets a real desktop surface in the Omarchy shell —
> live state in the bar, a panel to start/stop the server and ask the
> loaded model — while Tessera itself stays a native process beside
> the shell. No model runs inside the shell.

![Architecture](infographic/tessera-bridge.svg)

- **Interactive version:** [`infographic/tessera-bridge.html`](infographic/tessera-bridge.html)
- **Motion (20 s):** [`infographic/tessera-bridge.mp4`](infographic/tessera-bridge.mp4) · [`infographic/tessera-bridge.gif`](infographic/tessera-bridge.gif)
- **Showcase page:** [`index.html`](index.html) — open it from disk, it stands alone.

## Status — read this first

**v0.2.1, 2026-11-29** (v0.1.0 was the initial build, same day;
0.2.0/0.2.1 are local builds until pushed). Honest state, in the open:

- **Proven on the build VM:** the bridge logic (probe / serve / ask)
  was exercised end-to-end against a local test double implementing
  Tessera's documented HTTP responses; the manifest parses and
  follows the upstream third-party plugin contract. v0.2.0 adds
  **Install / Update** in the panel (`bin/tessera-install`, the
  official installer re-run — Tessera has no self-update command),
  exercised end-to-end against a stub installer: fresh install,
  already-current, version-bump update, concurrency guard, and the
  HTTP-failure path.
- **Proven on real hardware (omen-02, founder-operated,
  2026-11-29):** the plugin installs via `omarchy plugin add`, and
  the bar widget renders in the real shell — dimmed, correctly
  reporting no `tesserax` on the box.
- **Panel summon FAILED on omen-02 as first built, root cause
  found:** the shell's panel Loader gives the panel Item no visual
  surface — a panel must own its own `FloatingWindow` (the
  first-party dev-gallery pattern). Fixed in 0.2.1 from the shell
  source; on-box confirmation of the fix is still owed.
- **UNVERIFIED:** `omarchy plugin validate`, an install through the
  panel, and a live `tesserax` end-to-end run are still owed.
  Nothing below upgrades that.
- **No Tessera code is copied.** The plugin invokes the external
  `tesserax` binary and its documented local API. Tessera is MIT,
  © 2026 Matt Mastracci — full attribution in [`NOTICE`](NOTICE).
  Tessera itself was exercised separately in our harvest record
  (75/75 tests passed; graph equality measured) at pinned commit
  `6169aa403baba348e8b41a57139134e75a06880c`.

Install, configuration, the full architecture, and the detailed
proven-vs-owed list are in the plugin README below.

---

# Tessera panel for Omarchy (somacomarchy.tessera)

A third-party Omarchy shell plugin that gives a local **Tessera**
inference server a real desktop surface. Tessera
([kindlingai/tessera](https://github.com/kindlingai/tessera), MIT,
© 2026 Matt Mastracci) is an engine that builds an optimized inference
engine for your model and your hardware (CUDA / ROCm / Metal / CPU) and
serves it over an OpenAI-shaped HTTP API via the `tesserax` binary.

This plugin is a **bridge, not a container** — the same seat shape as
the Imbue plugin-first pivot (SOM-DOC-10951). No model runs inside the
shell. The plugin drives the external `tesserax` binary and reads its
local HTTP API; the server stays a native process beside the shell.

## What it does

Three kinds in one manifest (`somacomarchy.tessera`):

- **service** (`Service.qml`, keepLoaded) — headless owner of Tessera
  state. Polls the probe on an interval and owns start/stop of the
  plugin-managed server instance. Starts nothing at login; serving
  begins only from an explicit panel action.
- **bar-widget** (`BarWidget.qml`, right section by default) — one
  glanceable line: accent dot + loaded model id when serving, dimmed
  `tessera ○` when stopped, `tessera ✕` when `tesserax` is not
  installed. Left click toggles the panel
  (`omarchy-shell shell toggle somacomarchy.tessera`), right click
  re-probes.
- **panel** (`Panel.qml`) — the working surface: server state, bound
  port, loaded models from `GET /v1/models`, the `tesserax size`
  memory report for the configured recipe, recipe picker + Start/Stop,
  and an **Ask** box that sends one prompt to the loaded model over
  `POST /v1/chat/completions` and shows the reply. When `tesserax` is
  missing, the panel offers **Install**; when it is present, **Update**
  — both run `bin/tessera-install` (see below).

## How the bridge works

```mermaid
flowchart LR
  SVC[Service.qml] --> PR[bin/tessera-probe]
  BAR[BarWidget.qml] --> PR
  PNL[Panel.qml] --> PR
  PNL --> SV[bin/tessera-serve]
  PNL --> ASK[bin/tessera-ask]
  PNL --> INS[bin/tessera-install]
  INS -->|"curl installer (install = update)"| DL[tessera.kindlingai.dev/install]
  PR -->|"--version / size"| TX[tesserax binary]
  PR -->|"GET /health /version /v1/models"| API[tessera serve HTTP :port]
  SV -->|"serve --host 127.0.0.1 --port 0 --port-file"| TX
  TX --> API
  ASK -->|"POST /v1/chat/completions"| API
```

All QML state comes from `bin/tessera-probe`, which prints one JSON
status object (the pattern `omarchy.agents` uses with its external
updater: the shell only reads records, it never invents them).
Server discovery: `bin/tessera-serve` starts the server exactly the
way Tessera's own MCP front end does — `--port 0` with `--port-file`
under `$XDG_STATE_HOME/omarchy/tessera/` (fallback
`~/.local/state/omarchy/tessera/`) — so the probe finds the bound port
again. A server started by hand is found on Tessera's default port
8080. Loopback only; the plugin never exposes the server on the
network and never starts one unasked.

Surfaces wired, all read from the Tessera source at pinned commit
`6169aa403baba348e8b41a57139134e75a06880c` (2026-11-29):

- CLI: `tesserax --version`, `tesserax --recipe <r> size` (JSON),
  `tesserax --recipe <r> serve --host 127.0.0.1 --port 0 --port-file <f>`
- HTTP: `GET /health`, `GET /version`, `GET /v1/models`,
  `POST /v1/chat/completions`

## Requirements

- Omarchy 4.5.0+ (Quattro shell, third-party plugin support)
- `tesserax` on PATH — or install it from the panel (below). By hand:
  `curl -LsSf https://tessera.kindlingai.dev/install | sh` or
  `npx @kindlingai/tessera`
- `curl` and `jq` on PATH (the probe/ask scripts fail soft to a JSON
  error field / plain sentence if `jq` is missing; they never hang
  the shell)

## Install

```bash
omarchy plugin add <this-repo-url> --enable
```

or by hand: drop this folder at `~/.config/omarchy/plugins/somacomarchy.tessera/`,
run `omarchy-shell shell rescanPlugins`, then
`omarchy plugin enable somacomarchy.tessera`. The bar widget lands in
the right section (`barWidget.defaultSection`); move it with
`omarchy bar move` if wanted.

## Configuration

Set on the bar widget entry in `~/.config/omarchy/shell.json`
(schema declared in `manifest.json`):

- `recipe` (string, default `qwen3-0.6b`) — the recipe the panel
  starts and the probe sizes. Any name from `tesserax models`, a local
  path, or a `git+<url>#<commit>` source.
- `refreshIntervalSec` (integer, default 15, min 5) — probe cadence.

The panel also accepts a summon payload: `{"recipe": "<name>"}`.

## Installing and updating tesserax from the panel

Tessera ships no self-update subcommand (checked at the pinned
commit); its documented install route is also its update route —
re-running the official installer installs the current release over
whatever is present. `bin/tessera-install` is the plugin's one
wrapper around that act:

- **Install** (panel, when no binary is on PATH) and **Update**
  (panel, when one is) both run it. The panel shows the script's
  one-line verdict: installed version, `old -> new` on an update,
  "already current" when nothing changed, or the failure with the
  log path.
- One run at a time (pidfile guard), a 600 s ceiling, full installer
  output kept in `$XDG_STATE_HOME/omarchy/tessera/install.log`, and
  the outcome journaled (`journalctl -t tessera-install`).
- Updating does not disturb a running server: the loaded process
  keeps its binary until you Stop/Start it, and the verdict line
  says so.

## Honest seams — what is proven and what is not

Proven on the build VM (no Omarchy shell exists here):

- `manifest.json` parses as strict JSON and follows the upstream
  contract as documented in the Somacomarchy fork's
  `shell/plugins/README.md` + `docs/omarchy-shell.md` (schemaVersion 1,
  namespaced non-`omarchy.*` id, multi-kind entryPoints, barWidget
  defaults/schema/defaultSection).
- The four `bin/` scripts pass `bash -n`; the probe (binary-missing
  and serving paths, model list, port-file discovery, server version)
  and `tessera-ask` were exercised end-to-end against a local test
  double implementing Tessera's documented HTTP responses, and the
  serve guard's no-binary path exits 0 with its journal sentence. The
  binary-present/server-stopped path needs a real `tesserax` (none on
  this VM). This proves the bridge logic, **not** Tessera itself.
- `bin/tessera-install` was exercised end-to-end against a stub
  `curl` serving a fake installer (no network touched): fresh install,
  already-current re-run, version-bump update (`9.9.9-test ->
  10.0.0-test`), the one-at-a-time pidfile guard, and the HTTP-failure
  path (stub exit 22, caught via pipefail) each produced the designed
  one-line verdict. The real installer download has never run through
  the panel here.
- The four QML files pass a delimiter-balance scan (strings, comments
  and regex literals handled). No `qmllint` exists on this VM, so QML
  is graded syntactically plausible, not lint-verified.
- The Tessera CLI/HTTP surface above was read from source at the pin,
  not from the README.

UNVERIFIED — needs the Omen box (OMEN-01-class acceptance), in order:

1. `omarchy plugin validate` / shell acceptance of the manifest.
2. QML loading under the real shell: `qs.Ui` BarWidget root, the
   `setting()` helper, and `qs.Commons` Color/Style tokens. The panel
   summon itself was exercised on omen-02 (2026-11-29) and FAILED as
   first built: the host Loader parents a panel Item to no visual
   surface, so a panel must own its own `FloatingWindow` (the
   first-party dev-gallery pattern, read from the shell source after
   the failure). Fixed in 0.2.1 — the panel now owns a FloatingWindow
   that `open()`/`close()` drive, with user-initiated closes reported
   back through the injected `shell` facade. On-box confirmation of
   the fix is still owed.
3. Script path derivation via `Qt.resolvedUrl(".")` under the
   third-party plugin loader (standard Quickshell; unexercised here).
4. A real `tesserax` end-to-end: recipe start, first token in the Ask
   box, `size` report shape against a live binary. (No `tesserax`
   binary exists on the build VM; the REA harvest crew owns exercising
   Tessera itself.)
5. Own-service lookup: the host contract lets a plugin control its
   own service, but the exact third-party QML accessor is unproven —
   the widget and panel therefore run their own probe instead of
   depending on it. If the accessor proves out, the duplicate probes
   collapse into the service.
6. A real install/update through the panel: the official installer
   downloading a real `tesserax` release on the box, and the panel's
   progress/verdict flow around a download that takes minutes rather
   than the stub's milliseconds.

Version 0.1.0 of this plugin is published at
[github.com/SoMaCoSF/omarchy-tessera](https://github.com/SoMaCoSF/omarchy-tessera);
0.2.0 (install/update) and 0.2.1 (panel FloatingWindow fix) are
local builds until their push is approved.

## License

Plugin code: MIT, © 2026 SoMaCoSF (see `LICENSE`).
Tessera: MIT, © 2026 Matt Mastracci — full attribution in `NOTICE`.
This version contains no copied Tessera code; it invokes the external
binary and its documented local API.
