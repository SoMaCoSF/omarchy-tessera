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

**Initial build (v0.1.0), 2026-11-29.** Honest state, in the open:

- **Proven on the build VM:** the bridge logic (probe / serve / ask)
  was exercised end-to-end against a local test double implementing
  Tessera's documented HTTP responses; the manifest parses and
  follows the upstream third-party plugin contract.
- **UNVERIFIED:** acceptance on a real Omarchy shell (OMEN-01-class
  hardware) is still pending — `omarchy plugin validate`, QML loading
  under the real shell, and a live `tesserax` end-to-end run are all
  still owed. Nothing below upgrades that.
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
  `POST /v1/chat/completions` and shows the reply.

## How the bridge works

```mermaid
flowchart LR
  SVC[Service.qml] --> PR[bin/tessera-probe]
  BAR[BarWidget.qml] --> PR
  PNL[Panel.qml] --> PR
  PNL --> SV[bin/tessera-serve]
  PNL --> ASK[bin/tessera-ask]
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
- `tesserax` on PATH — install via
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

## Honest seams — what is proven and what is not

Proven on the build VM (no Omarchy shell exists here):

- `manifest.json` parses as strict JSON and follows the upstream
  contract as documented in the Somacomarchy fork's
  `shell/plugins/README.md` + `docs/omarchy-shell.md` (schemaVersion 1,
  namespaced non-`omarchy.*` id, multi-kind entryPoints, barWidget
  defaults/schema/defaultSection).
- The three `bin/` scripts pass `bash -n`; the probe (binary-missing
  and serving paths, model list, port-file discovery, server version)
  and `tessera-ask` were exercised end-to-end against a local test
  double implementing Tessera's documented HTTP responses, and the
  serve guard's no-binary path exits 0 with its journal sentence. The
  binary-present/server-stopped path needs a real `tesserax` (none on
  this VM). This proves the bridge logic, **not** Tessera itself.
- The four QML files pass a delimiter-balance scan (strings, comments
  and regex literals handled). No `qmllint` exists on this VM, so QML
  is graded syntactically plausible, not lint-verified.
- The Tessera CLI/HTTP surface above was read from source at the pin,
  not from the README.

UNVERIFIED — needs the Omen box (OMEN-01-class acceptance), in order:

1. `omarchy plugin validate` / shell acceptance of the manifest.
2. QML loading under the real shell: `qs.Ui` BarWidget root, the
   `setting()` helper, `qs.Commons` Color/Style tokens, and the panel
   `open(payloadJson)` / `close()` summon contract as documented.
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

Nothing here is published, pushed, or submitted anywhere. Local
build only.

## License

Plugin code: MIT, © 2026 SoMaCoSF (see `LICENSE`).
Tessera: MIT, © 2026 Matt Mastracci — full attribution in `NOTICE`.
This version contains no copied Tessera code; it invokes the external
binary and its documented local API.
