# Upstream contribution draft: a Tessera provider for Infomarchy

Status: DRAFT — prepared 2026-11-29, NOT submitted. Sending it (as a
GitHub pull request to nixfred/infomarchy) is the founder's call.

## Why

Infomarchy's desk answers "what is AI doing on this machine", and its
LOCAL AI card covers Ollama. Tessera (kindlingai/tessera) is a second
local inference server an operator may run instead — it serves an
OpenAI-shaped API on loopback — and today the desk cannot see it:
Infomarchy 1.5.2's providers are a fixed set compiled into its
collector, with no third-party slot. This draft adds Tessera as a
provider in the same shape as Ollama's.

The alternative integration — publishing Tessera's status into the
remote-roster file the collector reads — was considered and rejected:
that contract describes remote agent fleets (busy / idle / offline
agents that need you), and a local model server is none of those.
Bending it would put wrong-shaped data on the desk.

## What the patch does (collector.ts + collector.test.ts only)

- `tesseraState()`, mirroring `ollamaState()`: two small read-only
  GETs (`/health`, `/v1/models`) against the loopback server, with
  the same degrade-to-absent behaviour on any failure.
- Discovery: a server started by the somacomarchy.tessera plugin
  writes its kernel-assigned port to
  `$XDG_STATE_HOME/omarchy/tessera/port`; that file wins. Otherwise
  Tessera's default port 8080 is probed.
- The provider lands at `ai.providers.tessera` in the snapshot:
  `{ present, up, port, loaded, models, modelCount }` — the Ollama
  provider's shape, so the LOCAL AI card's data idioms carry over.
  (Tessera serves one recipe at a time; what `/v1/models` lists is
  what is loaded, so `loaded` mirrors `models`.)
- Pure helpers `parseTesseraPort` / `parseTesseraModels` are exported
  and unit-tested in the repo's own bun:test idiom; the demo snapshot
  gains a matching `tessera` entry.

## Verification (on the draft branch, 2026-11-29)

- `bun test collector.test.ts`: 227 pass, 1 fail — the one failure
  ("observational git status does not run a repository fsmonitor
  helper") fails identically on the unmodified tree in this
  environment; it is pre-existing and unrelated.
- A live collector run against a stub Tessera server (port file
  pointing at it) produced a framed snapshot whose
  `ai.providers.tessera` read `{present: true, up: true, port: 45999,
  loaded: [{name: "qwen3-0.6b"}], modelCount: 1}` — the data layer
  works end to end.
- The patch: `upstream-infomarchy-tessera-provider.patch` beside this
  file (against infomarchy 13cc1f9, post-1.5.2).

## What the patch deliberately does not do

- No QML card. The LOCAL AI card is an interactive control surface
  in the maintainers' design language; a drive-by card written blind
  would be the weakest part of the PR. Suggested minimal card, for
  the maintainers to place: a read-only row in the LOCAL AI card's
  family showing, when `providers.tessera.present`, the loaded model
  names and `127.0.0.1:<port>`. If the maintainers prefer, we will
  write the card to their direction in the PR thread.
- No control actions (start/stop/load). The Tessera plugin's own
  panel owns lifecycle; the desk's job is to see, which matches how
  the desk treats every other provider except Ollama's own controls.

## Draft PR text

Title: Add a Tessera provider to the collector (LOCAL AI visibility)

Body: Infomarchy sees Ollama; this adds the other local inference
server an Omarchy operator is likely to run. Tessera
(github.com/kindlingai/tessera) serves an OpenAI-shaped API on
loopback. The collector gains a `tesseraState()` beside
`ollamaState()` — `/health` + `/v1/models`, read-only, degrading to
absent — discovering the port from the state file the Tessera
plugin writes (`$XDG_STATE_HOME/omarchy/tessera/port`), falling back
to Tessera's default 8080. Snapshot gains `ai.providers.tessera` in
the Ollama provider's shape. Data layer only, with tests; the card
is sketched in the PR discussion for your direction rather than
written blind. Prepared with the somacomarchy.tessera plugin
(github.com/SoMaCoSF/omarchy-tessera), MIT to MIT.
