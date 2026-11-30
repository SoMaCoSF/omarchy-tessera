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

**v0.3.0, 2026-11-29** (v0.1.0 was the initial build, same day;
0.3.0 is a local build until pushed). Honest state, in the open:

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
  2026-11-29):** the plugin installs via `omarchy plugin add`; the
  bar widget renders in the real shell — dimmed, correctly
  reporting no `tesserax` on the box; the panel summons and renders
  (after the 0.2.1 FloatingWindow fix — as first built it silently
  rendered nowhere, because the shell's panel Loader gives a panel
  Item no visual surface and a panel must own its own window); and
  **Install tesserax** through the panel downloaded the real
  release and flipped the panel to the installed state. v0.3.0 adds
  the **Machine** group (nvidia-smi GPU, CPU/RAM/disk, tesserax's
  own fit verdict), proven against a stub `nvidia-smi` on the VM.
- **Live run PROVEN on omen-02 (2026-11-29):** qwen3-0.6b serving
  on loopback through the plugin's own serve script, the panel
  reporting `serving`, the loaded model listed, and the Ask box
  live. The GPU path is blocked on that box by a missing CUDA
  toolkit (Tessera compiles kernels via NVRTC at load; the driver
  alone is not enough), so the run used Tessera's CPU backend
  (`TESSERA_BACKEND=host`: 484 of 484 compiled, ready in 2.5 s).
- **UNVERIFIED:** `omarchy plugin validate` (the verb), an update
  through the panel against a real newer release, and a GPU-backed
  run (needs the CUDA toolkit on the box). Nothing below upgrades
  that.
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
  a **Machine** group (system check, below), and an **Ask** box that
  sends one prompt to the loaded model over
  `POST /v1/chat/completions` and shows the reply. When `tesserax` is
  missing, the panel offers **Install**; when it is present, **Update**
  — both run `bin/tessera-install` (see below). The panel owns its
  own `FloatingWindow`: the shell's panel Loader gives a panel Item
  no visual surface, so a panel without a window renders nowhere
  (learned on hardware, 2026-11-29; see the seams).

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
  path, or a `git+<url>#<commit>` source. `qwen3-0.6b` is Tessera's
  own default recipe (first in its built-in list, `source.rs` at the
  pin), not a choice this plugin invented.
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

## Machine check

The panel's **Machine** group answers "will this model fit here,
and what is this box" from readings, not guesses:

- **GPU** — `nvidia-smi` (name, VRAM used/total, driver, utilization,
  temperature), read by the probe on every poll. No NVIDIA GPU or no
  `nvidia-smi` → the panel says exactly that; nothing is inferred
  from other data.
- **CPU / RAM / disk** — CPU model and core count (`/proc/cpuinfo`,
  `nproc`), RAM free/total from `tesserax size`'s own host report,
  and free space on the home filesystem (`df`), where model weights
  land.
- **Fit verdict** — `tesserax --recipe <r> size` computes the model's
  need (weights + KV + scratch) against this machine's supply and
  returns `fits` and `headroom`; the panel shows tesserax's verdict
  verbatim ("model needs N GB — fits, H GB headroom", in urgent
  color when it does not fit). The check informs; it never blocks a
  Start — the operator decides.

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
- The probe's host block was exercised both ways: on this VM (no
  `nvidia-smi`) it reports `gpu: null` beside real CPU/disk readings;
  against a stub `nvidia-smi` it parses name/driver/VRAM (MiB →
  bytes), temperature, and utilization exactly.
- The four QML files pass a delimiter-balance scan (strings, comments
  and regex literals handled). No `qmllint` exists on this VM, so QML
  is graded syntactically plausible, not lint-verified.
- The Tessera CLI/HTTP surface above was read from source at the pin,
  not from the README.

Proven on device (omen-02, founder-operated, 2026-11-29):

- The plugin installs via `omarchy plugin add` and the bar widget
  renders in the real shell, dimmed with no `tesserax` present —
  `qs.Ui` root, `setting()`, and `qs.Commons` tokens all load.
- Script paths derived via `Qt.resolvedUrl(".")` resolve under the
  third-party loader: every state the panel showed was probe output.
- The panel summon FAILED as first built (0.1.0/0.2.0): the host
  Loader parents a panel Item to no visual surface, so the panel
  must own its own `FloatingWindow` (the first-party dev-gallery
  pattern, read from the shell source after the failure). Fixed in
  0.2.1; the panel now pops on click and on
  `omarchy-shell shell toggle somacomarchy.tessera`.
- Install through the panel: the founder pressed **Install
  tesserax**, the official installer downloaded the real release,
  and the panel flipped to the installed state offering Start. (The
  `omarchy plugin update` diff flow did not complete on the box;
  remove + reinstall carried 0.2.1 in. Recorded as observed.)

- A full live run: the founder started qwen3-0.6b through
  `bin/tessera-serve` on omen-02 (2026-11-29) and the panel
  reported `serving on 127.0.0.1` with the model listed and the Ask
  box live. The GPU path failed first with `no NVRTC` — Tessera
  compiles its CUDA kernels at load time and needs the CUDA
  toolkit, not just the driver — so the proven run used Tessera's
  own CPU backend (`TESSERA_BACKEND=host`, a settings knob read
  from its source): 484 of 484 compiled, ready in 2.5 s. The
  Machine group read the box's real RTX 3070 Laptop GPU throughout.

UNVERIFIED — needs the Omen box (OMEN-01-class acceptance), in order:

1. `omarchy plugin validate` (the verb itself; install acceptance
   above is the stronger evidence, but the verb has never run).
2. A GPU-backed run (install the CUDA toolkit on the box so the
   NVRTC path opens), and the first Ask reply read by the founder.
3. Own-service lookup: the host contract lets a plugin control its
   own service, but the exact third-party QML accessor is unproven —
   the widget and panel therefore run their own probe instead of
   depending on it. If the accessor proves out, the duplicate probes
   collapse into the service.
4. Update through the panel against a real newer release (the stub
   proved the flow; a real version bump has not happened yet).

Versions 0.1.0–0.2.1 of this plugin are published at
[github.com/SoMaCoSF/omarchy-tessera](https://github.com/SoMaCoSF/omarchy-tessera);
0.3.0 (machine check) is a local build until its push is approved.

## License

Plugin code: MIT, © 2026 SoMaCoSF (see `LICENSE`).
Tessera: MIT, © 2026 Matt Mastracci — full attribution in `NOTICE`.
This version contains no copied Tessera code; it invokes the external
binary and its documented local API.
