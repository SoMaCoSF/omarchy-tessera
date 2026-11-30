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

**v0.10.0, 2026-11-29** (v0.1.0 was the initial build, same day).
Honest state, in the open:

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
- **v0.4.0 (VM-verified, device check pending):** a **Backend**
  control in the panel (Auto / GPU / CPU for the next Start), a
  **CUDA toolkit** row with a terminal-mediated install offer
  (`bin/tessera-deps`), and an **Infomarchy** group — detect,
  install, and open the companion desk plugin, with bun offered when
  its collector needs it. Infomarchy has no third-party provider
  slot, so Tessera cannot appear on its desk yet; a tested upstream
  contribution adding one is drafted in `docs/`.
- **v0.5.0 (VM-verified, device check pending):** an **Updates**
  group — one check compares the plugin and tesserax against their
  release sources, and an **Update plugin** button applies the
  shell's own plugin update; the Server group shows the serve log
  tail and start phase while a start is in flight; the Ask box can
  attach the panel's machine readings to the prompt.
- **v0.6.0 (proven on device 2026-11-29 — panel screenshot from
  omen-02: serve-log tail, backend control, Machine group,
  Infomarchy installed branch, MCP group with the real binary
  path, and Memory group all render live; one defect found: the
  update check failed on the box while passing from the build VM):**
  the **Ask fix**
  (the first version could return nothing silently — Tessera parks
  reasoning in `message.reasoning_content` and can return null
  content; errors now print their real reason), the **tessomaco**
  terminal harness (the whole panel as one CLI), an **MCP** group
  (Tessera's own `tesserax mcp` front end, offered as client config
  — the panel itself drives CLI + HTTP), a **Memory** group (an
  append-only local log of the harness's acts under provisional
  IMBUUIDs), and the architecture plate displayed in the panel's
  About group.
- **v0.6.1 (VM-verified, device check pending):** the update check
  grows fallback sources — plugin latest falls back to a git
  SHA comparison against the installed checkout's own remote, and
  the Tessera latest falls back to the releases atom feed when the
  API refuses (the 0.6.0 device failure above). Both fallback paths
  exercised from the build VM with the primary sources forced dead.
- **v0.7.0 (VM-verified, device check pending):** Imbue elements
  land where apropos — the Ask box becomes a **Conversation**
  thread rendered from the memory log (MUSE panel shape; each ask
  still one completion, labelled on the group), an **Expand**
  toggle for the window, **Memory search** over the records and
  the serve log (Everything Search at harness scale), and the
  **hex mark** in the header, gold only when serving. File
  explorer and spiral menu deliberately stay with Imbue proper.
- **v0.8.0 (VM-verified, device check pending):** fork-study
  adoptions — the whole panel **scrolls** (eight groups clipped
  with no scroll container before this; the founder's screenshot
  showed it), **focus discipline** (prompt focused on open, Esc
  closes), **fitted sizing** clamped to the screen, and the hex
  mark **spins** while a start compiles or an ask is in flight.
  The 140ms fade is deferred on purpose: it touches the
  device-proven close contract.
- **v0.9.0 (VM-verified, device check pending):** Imbue-study
  adoptions — **blocker-with-reason** on the gated Start,
  **conversation fidelity** (questions land in the thread at once
  with a pending slot and elapsed counter; replies carry a time ·
  model meta line; Enter sends, Shift+Enter newlines), a **KPI
  strip** under the header, **persisted panel state** (backend,
  expansion, machine-context — corrupt file preserved aside,
  never wiped), and **search v2** (debounce, scope chips, hit
  counts). Collapsible groups deferred to their own round.
- **v0.10.0 (VM-verified, device check pending):** the station
  round — the Update button now runs **all of the CLI**
  (update → remove + re-add fallback for a stuck checkout →
  detached shell restart; "Update everything" adds tesserax);
  **text is selectable** on every reading surface; the **silent
  ask** is diagnosed (corrupt-line-tolerant memory reads, replies
  that cannot vanish, a Diagnose ask button reporting the reply's
  shape); the panel is **Station-aware** (station display,
  Prev/Next push, per-station persisted choices —
  `docs/station-aware-panels.md`, SOM-DOC-10956); and a
  **secrets shelf** (`tessomaco env`, values never printed).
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
  memory report for the configured recipe, recipe picker + Start/Stop
  with a **Backend** control (Auto / GPU / CPU for the next Start), a
  **Machine** group (system check + dependency offers, below), an
  **Infomarchy** group (companion desk, below), and an **Ask** box
  that sends one prompt to the loaded model over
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
  PNL --> DEP[bin/tessera-deps]
  PNL --> IIN[bin/infomarchy-install]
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

## Station round (v0.10.0)

Four founder reports, one round:

- **The Update button does all of the CLI.** plugin-update now
  runs the whole sequence: the update itself; if the checkout is
  stuck (the known cause: an interactive update quit mid-diff),
  an automatic remove + re-add carry-in (state lives outside the
  checkout — nothing is lost); then a detached shell restart so
  the new code loads. "Update everything" also updates tesserax
  first when one is waiting. No terminal steps remain.
- **Text is selectable.** The reading surfaces (conversation
  replies, serve log, memory records, search results, MCP config,
  the reply line) are read-only TextEdits: drag to select, Ctrl+C
  copies. Plain Text items never select — that was the whole bug.
- **The silent ask, diagnosed and closed.** Two real defects: the
  probe read the memory log as one JSON stream, so a single
  corrupt line blanked the whole thread (now per-line tolerant —
  one bad line can no longer hide good records), and a good reply
  could vanish when the panel cleared its reply line on refresh
  (the reply now stays visible as well as threading). A Diagnose
  ask button runs `tessomaco doctor`'s ask-path check: memory
  validity, a timed micro-completion, and the reply's shape
  (content vs reasoning chars, finish_reason).
- **Station-aware.** When Yakumy/Station is installed, the probe
  reads its status IPC: the panel shows its station, offers
  Prev/Next station push (Station's sendToStation, active-window
  semantics), and remembers backend / expansion / machine-context
  per station. The full model — why panels strand under Station,
  the push-before-show rule, the Infomarchy layer fight, the
  cooperation asks — is `docs/station-aware-panels.md`
  (SOM-DOC-10956), from the Station study (SOM-DOC-10957).
- **Secrets shelf.** `bin/tessera-env` (`tessomaco env`): the
  estate's KEYS discipline — values only in a mode-600 `.env` in
  the state dir, set from a terminal, never printed; presence is
  all the panel side sees. No consumer needs one yet; the shelf
  precedes the need.

## Imbue-study adoptions (v0.9.0)

A study of Imbue's own panels (`studies/imbue-panels.md` in the
build tree, SOM-DOC-10955) ranked five adoptions; v0.9.0 lands
four and a half:

- **Blocker-with-reason** (Jev pane rule): the gated Start prints
  its one-sentence reason beside the buttons — already serving, or
  a start in flight — derived from the same state that gates it.
- **Conversation fidelity** (agent chat pane): the question lands
  in the thread immediately with a pending slot and an elapsed
  counter (the "asked, heard nothing" failure, closed at its
  root); replies carry a meta line (time · model); the composer
  is a real text area — Enter sends, Shift+Enter newlines.
- **KPI strip** (MUSE panel launch check): one mono line under
  the header — tesserax version · server UP/STARTING/DOWN ·
  fit · memory count — stale never reading as live.
- **Persisted panel state** (positional-state law): backend,
  expansion, and the machine-context toggle survive summons via
  `bin/tessera-ui-state`, under Imbue's corrupt-file discipline
  (report + preserve the bytes aside, never silently wipe —
  exercised on the build VM).
- **Memory search v2** (Everything Search): 250 ms debounce,
  scope chips (All / Records / Log / Convo), and an honest
  "hits of total lines" count; "sources empty" and "no matches"
  are different sentences.

Deferred: collapsible groups (the study's #4 second half) — a
structural edit across eight groups that belongs in its own
round, not folded into this one.

## Fork-study adoptions (v0.8.0)

A study of the Somacomarchy fork's first-party panels
(`studies/fork-panels.md` in the build tree) ranked what our panel
lacked; v0.8.0 adopts four of the top five:

- **The whole panel scrolls.** Eight groups in a fixed window
  clipped with no way to reach the bottom — a present defect the
  founder's own screenshot showed. A Flickable now wraps the
  column (contentHeight from its implicit height, interactive only
  on overflow, ScrollBar as-needed), the agents/clock pattern.
- **Focus discipline.** open() force-focuses the prompt (when
  serving) via Qt.callLater, and Esc closes through the same path
  as the window chrome. The panel previously opened unfocused with
  no key path of its own.
- **Fitted sizing.** Window requests clamp to the screen
  (Screen − margins) instead of trusting fixed 560×620 / 900×900.
- **Busy hex.** The header mark rotates while a start is compiling
  or an ask is in flight (the fork's rotating-glyph idiom), resting
  when the work does.

Deferred, deliberately: the 140ms summon/hide fade. Its correct
form keeps input ownership on the logical open state, not
visibility — it touches the close contract this panel proved on
device, and an unattended build does not gamble a proven contract
for polish. Also open: whether third-party panels may import the
shell's `qs.Ui` kit directly (unverified); patterns are
re-implemented in our own QML until that is answered.

## Imbue elements, incorporated where apropos

This panel is a bridge surface, not Imbue itself — but the
founder's Imbue panel grammar starts landing here in v0.7.0, each
element at harness scale and honestly labelled:

- **MUSE panel → the Conversation group.** The single-shot Ask box
  is now a thread: exchanges render from the memory log (probe
  `convoTail`), so the conversation survives the panel. The seam
  is printed on the group: each ask is still one completion and
  the model does not see the thread.
- **MUSE full-screen lesson → Expand.** Imbue's standing note that
  a conversation window must be full-screen-able becomes a header
  Expand toggle (560×620 ↔ 900×900) on the same content.
- **Everything Search → Memory search.** One field over the two
  texts this harness actually owns — the memory records and the
  serve log tail — and the empty result says exactly that scope.
- **LCARS-HEX grammar → the header hex mark.** A hexagon outline,
  gold (#C9A227) only when the server is live, filled when serving
  — the estate's rule that gold means live/active, telling the
  same sentence as the bar widget's dot.

Deliberately not ported: the file explorer and the spiral menu.
They belong to Imbue proper (and its seat plugin); a single-engine
harness panel growing a file manager would be scope, not homage.

## The Ask fix: no more silent nothings

The first version of `bin/tessera-ask` used `curl -sf` and one jq
path (`choices[0].message.content`). On the founder's box an Ask
visibly returned nothing: Tessera's chat shape (read from
`frontend/serve/src/answer.rs` at the pin) parks the reasoning trace
in `message.reasoning_content` and can return `content: null`, and
`-sf` discarded any HTTP error body entirely. The rewrite captures
status and body separately, falls back content →
reasoning_content → completions `text`, sends a 2048-token budget,
and prints the real reason for every failure (HTTP code + the
server's error message, or the `finish_reason` when a reply comes
back empty). All four shapes are exercised against a stub server.

## tessomaco: the panel as a terminal harness

`bin/tessomaco` exposes the whole plugin on the command line —
status, doctor, start/stop, ask, log, mem, update-check, update,
install, deps, infomarchy, open, mcp-config, version — dispatching
to the same `bin/` scripts the panel drives, so terminal and panel
can never disagree about state. The panel's About group offers
**Install tessomaco command** (`tessomaco link`: a symlink in
`~/.local/bin`).

## MCP: Tessera's own front end, offered not used

Tessera ships an MCP front end — `tesserax mcp` serves its commands
and tasks as MCP tools over stdio (read from `frontend/cli/src/
mcp.rs` at the pin; our serve launch line mirrors the one its MCP
`start` uses). The panel does **not** drive Tessera through MCP —
the CLI + HTTP API is the narrower, inspectable surface — but the
panel's MCP group shows the client config
(`{"mcpServers": {"tessera": {"command": "…/tesserax", "args":
["mcp"]}}}`) with a copy button, so Claude Code or any other MCP
client can drive Tessera directly. `tessomaco mcp-config` prints
the same.

## Memory: IMBUUID-keyed, bolted on

`bin/tessera-mem` keeps an append-only JSONL log in the plugin's
state dir. Asks (with reply excerpts), server starts/stops,
installs and updates are recorded under locally minted
UUIDv8-shaped IDs, each record stamped `"idStatus": "PROVISIONAL"`
— they key this local log only and claim no registry authority.
The panel's Memory group shows the tail; `tessomaco mem` prints it
in the terminal. Nothing leaves the box.

## Visuals live in the panel, not behind a link

The About group displays the architecture plate (SOM-DOC-10954)
inside the panel — a PNG render of the infographic ships in
`assets/`. Sending the operator to a browser to understand the
panel they already have open would be backwards; the interactive
plate and motion stay in the repo for sharing.

## Updates: check first, install on the button

The panel's **Updates** group answers "is there anything newer"
before anything installs:

- **Check for updates** (`bin/tessera-update-check`, read-only)
  compares this plugin's manifest version against the showcase
  repo's master manifest, and the installed `tesserax --version`
  against the newest kindlingai/tessera GitHub release. Each side
  reports separately; a failed check says "check failed", never
  "current".
- **Update plugin** (appears when the check finds one) runs
  `bin/plugin-update`, a guarded wrapper over the shell's own
  `omarchy plugin update somacomarchy.tessera --yes`. The running
  shell keeps the old QML until restarted, and the verdict line
  says so — the restart is the operator's act.
- tesserax updates keep their existing route (the official
  installer re-run, in the Server group); the Updates group only
  reports that one exists.

## While a start is in flight, the log is in the panel

A first start downloads weights and compiles kernels while the
health endpoint says nothing — the exact spot where an operator
asks "is it stuck?". The probe now carries the serve log's tail and
its last line as the server's **phase**, and the Server group shows
both: a starting notice ("weights download, compile, then ready —
minutes is normal") plus the raw tail. The same tail stays visible
afterward, so a failed load (the `no NVRTC` night) reads in the
panel instead of a terminal.

The Ask box gains a **Machine context** toggle: when on, the
panel's own readings (GPU line, host line, fit verdict) are
prepended to the prompt, so "evaluate the hardware you are on" —
the founder's first real question — reaches a model that can answer
it about this box instead of inventing one.

## Backend: GPU needs the CUDA toolkit; CPU always works

Tessera picks its backend itself (GPU when usable, else host), and
its settings accept `TESSERA_BACKEND=host` to force the CPU backend —
read from the pinned source (`frontend/settings`). The panel's
Backend control passes the choice to `bin/tessera-serve`, which
exports the variable for the server process when CPU is picked. This
exists because the GPU path compiles kernels via NVRTC at load time:
a box with the NVIDIA driver but no CUDA toolkit cannot load a model
on the GPU (learned on omen-02, 2026-11-29 — the server bound and
listened, then the load failed with `no NVRTC`). The Machine group
therefore also reports toolkit presence and offers **Install CUDA
toolkit**: `bin/tessera-deps cuda` opens the system terminal running
`sudo pacman -S cuda` — a system package install needs a sudo prompt,
and a detached panel process has none, so the operator watches the
whole transaction in a terminal. Nothing is installed silently.

## Infomarchy: the companion desk

Infomarchy (`nixfred.infomarchy`, MIT, Fred Nix & Larry) is the live
wallpaper desk + overlay for AI sessions and machine telemetry on
Omarchy. The panel's Infomarchy group reads its state from the probe
(installed = plugin directory present, version from its manifest,
enabled per shell.json) and offers:

- **Install Infomarchy** (`bin/infomarchy-install`: a guarded
  wrapper over `omarchy plugin add https://github.com/nixfred/infomarchy
  --enable`) when it is missing;
- **Install bun** (`bin/tessera-deps bun`, same terminal pattern as
  the CUDA install) when bun is missing — Infomarchy's collector
  runs on bun, and without it the desk installs but stays empty;
- **Open the desk** (the shell's own toggle IPC) when installed.

The honest limit, printed in the panel itself: Infomarchy 1.5.2 has
**no third-party provider slot** — its providers (Claude, Codex,
Ollama, …) are a fixed set compiled into its collector — so Tessera
does not appear on the desk yet. The real wire is an upstream
contribution: `docs/upstream-infomarchy-pr.md` drafts it (a
`tesseraState()` in their collector mirroring `ollamaState()`,
verified with their own bun:test suite and a live collector run),
with the patch beside it. Sending it is the founder's call. The one
file contract Infomarchy does read (a remote-agent roster) was
considered and rejected for this: it describes remote agent fleets,
and a local model server is not one — bending it would put
wrong-shaped data on the desk.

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
- v0.4.0's scripts were exercised against stubs the same way:
  `bin/infomarchy-install` (fresh install + already-installed verdict
  against a stub `omarchy` CLI), `bin/tessera-deps cuda` (opens the
  terminal with the pacman command, captured by a stub
  `xdg-terminal-exec`; the already-present and no-terminal paths are
  the same helper), and the probe's new `deps` / `infomarchy` blocks
  against a fabricated config tree (installed + version read back,
  enabled computed from shell.json). The Backend control's plumbing
  is `bin/tessera-serve`'s third argument, unit-visible in its usage
  line; the env propagation was read from Tessera's settings source.
- The Infomarchy contribution draft (docs/) was exercised in
  Infomarchy's own tree: their `bun test collector.test.ts` passes
  with the new provider tests (227 pass; the one failure —
  fsmonitor — fails identically on their unmodified tree here), and
  a live collector run against a stub Tessera server produced
  `ai.providers.tessera` populated in the framed snapshot.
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
3. v0.4.0's panel additions on device: the Backend control starting
   a CPU run from the panel itself (tonight's CPU run was started
   from a terminal), the CUDA row + terminal install flow, and the
   Infomarchy group's states against the real shell (the founder's
   box already has Infomarchy installed, so the installed branch is
   the one that will render).
4. Own-service lookup: the host contract lets a plugin control its
   own service, but the exact third-party QML accessor is unproven —
   the widget and panel therefore run their own probe instead of
   depending on it. If the accessor proves out, the duplicate probes
   collapse into the service.
5. Update through the panel against a real newer release (the stub
   proved the flow; a real version bump has not happened yet).

Versions 0.1.0–0.6.0 of this plugin are published at
[github.com/SoMaCoSF/omarchy-tessera](https://github.com/SoMaCoSF/omarchy-tessera);
0.6.1 (update-check fallback sources), 0.7.0 (Imbue elements:
Conversation thread, Expand, Memory search, hex mark) and 0.8.0
(fork-study adoptions: panel scrolling, focus discipline, fitted
sizing, busy hex) and 0.9.0 (Imbue-study adoptions: blocker
reasons, conversation fidelity, KPI strip, persisted panel state,
search v2) — all published (0.8.0 and 0.9.0 pushed 2026-11-29 on
the founder's tap; 0.10.0, the station round — full-sequence
self-healing update, selectable text, ask diagnosis, station
awareness, env shelf — pushed the same day on his tap).
v0.5.0's update
check was verified against the live endpoints from the build VM:
plugin latest read 0.4.0 (the then-current push) and the newest
Tessera release read 0.4.11, matching the founder's box. The plugin
is QML + bash by design: it builds against no Tessera crates — the
harvested Tessera repo is the REA reference, and the bridge rides
Tessera's public surfaces (CLI, HTTP, MCP config) so an upstream
release cannot break it from inside.

## License

Plugin code: MIT, © 2026 SoMaCoSF (see `LICENSE`).
Tessera: MIT, © 2026 Matt Mastracci — full attribution in `NOTICE`.
This version contains no copied Tessera code; it invokes the external
binary and its documented local API.
