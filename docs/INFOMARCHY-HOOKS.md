<!--
  SOM-DOC-10963-v1.0.0
  INFOMARCHY-HOOKS: the hook map between somacomarchy.tessera and
  nixfred.infomarchy, and the data path for the plugin-native
  Tessera performance dashboard.
  Grades: READ-IN-SOURCE means the claim was read in the named file
  during this study. UNVERIFIED means stated but not confirmed in
  source. Infomarchy source: github.com/nixfred/infomarchy, manifest
  version 1.5.2 (post-1.5.2 tree). Plugin source: this repo.
-->

# Infomarchy hooks and the Tessera dashboard data path

## 1. The short answer

Infomarchy has no third-party provider API. Its AI providers are a
fixed set of functions compiled into its collector, and no directory
scan, config declaration, socket, or state file lets an outside
plugin register a new one. That is the central fact this spec is
built on, and it changes the shape of the integration:

- What our plugin can publish today, with zero Infomarchy changes,
  is the discovery surface the drafted upstream provider reads: a
  port file plus Tessera's own loopback HTTP endpoints (section 3).
- The Tessera provider itself lands only through the upstream patch
  already drafted in this repo (docs/upstream-infomarchy-pr.md).
  Sending that patch is the founder's call, and it has not been sent.
- What our plugin can consume from Infomarchy today is real but
  conditional: the full collector snapshot Infomarchy writes to its
  state dir when Web Mode is listening (section 4). When Web Mode is
  off, that file is not written, and the plugin's own probe remains
  the only intel source.
- The performance dashboard needs no Infomarchy change at all. Its
  sources are Tessera's own endpoints and the plugin's own state
  (section 5).

```mermaid
flowchart LR
  subgraph plugin["somacomarchy.tessera plugin"]
    SERVE["bin/tessera-serve"] --> PORTFILE["state/omarchy/tessera/port"]
    SERVE --> SERVELOG["state/omarchy/tessera/serve.log"]
    MEM["bin/tessera-mem"] --> MEMLOG["state/omarchy/tessera/mem.jsonl"]
    PROBE["bin/tessera-probe"] --> SNAP["dashboard snapshot v1"]
  end
  subgraph tessera["tesserax server (loopback)"]
    EP["GET /health, /version, /v1/models, /metrics"]
  end
  subgraph infomarchy["nixfred.infomarchy"]
    COLL["collector.ts (bun, per poll)"] --> FRAME["framed snapshot on stdout"]
    FRAME --> DESK["QML desk and overlay"]
    COLL --> WEBJSON["state/infomarchy/web-snapshot.json<br/>(only when Web Mode listening)"]
    WEBJSON --> WEBSRV["web-server.ts (HTTPS, token path)"]
  end
  SERVE --> EP
  PORTFILE -.->|"discovery, via drafted<br/>upstream provider only"| COLL
  EP -.->|"drafted provider reads<br/>/health and /v1/models"| COLL
  EP --> PROBE
  SERVELOG --> PROBE
  MEMLOG --> PROBE
  WEBJSON -->|"consume: machine and<br/>provider intel"| SNAP
  SNAP --> LIVE["localhost live dashboard"]
  SNAP --> STATIC["static snapshot<br/>(Vercel push: founder tap, spec only)"]
```

## 2. How Infomarchy actually works (graded)

- The desk is a QML service (Infomarchy.qml, an omarchy.background
  clone) plus a SUPER+D overlay. A TypeScript collector
  (collector.ts, run under bun) is spawned fresh per poll, 4 s while
  visible and 16 s while hidden, and prints exactly one framed
  snapshot to stdout: chunked JSON lines of the form
  {v: 1, type: "chunk", data: ...} closed by {v: 1, type: "end"},
  with a 960 KB snapshot budget. The frame stream is private to the
  QML process; nothing else on the box can subscribe to it.
  READ-IN-SOURCE: collector.ts frameSnapshot() and
  MAX_SNAPSHOT_BYTES; CHANGELOG.md poll cadence entry.
- The snapshot's ai.providers object is a literal built in
  runCollector() from a fixed provider set: claude, codex, grok,
  grokBot, opencode, pi, omp, muse, hermes, kimi, cursor, ollama.
  Each provider is a function in collector.ts (ollamaState() is the
  local-server example: two read-only GETs against the server, any
  failure degrades to {present: false, up: false}).
  READ-IN-SOURCE: collector.ts runCollector() providers literal;
  collector.ts ollamaState().
- There is no provider registration mechanism: no scanned directory
  (the collector's only readdir use is its /proc style listing
  helper), no config file naming providers, no IPC verb for one.
  The phrase "ai.providers.*" names a location inside the snapshot
  JSON, not a declaration surface a third party can write to.
  READ-IN-SOURCE: collector.ts (full provider assembly and the
  single readdirSync helper).
- Settings live in $XDG_STATE_HOME/infomarchy/dashboard.json and are
  written through a strict allowlist patcher: unknown keys are
  refused outright, so a third party cannot park its own keys there.
  READ-IN-SOURCE: dashboard-state.ts validPatch().

### 2.1 Extension points that do exist

1. **Remote roster file.** Setting INFOMARCHY_REMOTE_ROSTER to a
   path makes the collector read that JSON file each poll and land
   it at ai.remoteRoster. The contract is exact: {v: 1, fetchedAt:
   ISO 8601 string, agents: [{id, status, attention?, name?,
   lastLine?}]}, status one of busy / idle / offline, attention one
   of blocked / waiting / done, at most 100 agents, needsYou capped
   at 4, data older than 300 s reads as stale. It is
   presentation-only and is never merged into local sessions.
   READ-IN-SOURCE: collector.ts parseRemoteRoster() and
   readRemoteRoster().
   Fit for Tessera: wrong shape. The roster describes remote agent
   fleets that may need the operator; a local model server is none
   of that. This was considered and rejected in
   docs/upstream-infomarchy-pr.md, and this study confirms the
   rejection: bending the roster would put a serving state into a
   counts-of-agents contract and show the desk a busy/idle fiction.
2. **Fleet hosts over SSH.** INFOMARCHY_FLEET_HOSTS names remote
   hosts; the collector probes each with one bounded ssh ps call
   every 30 s and identifies agents with a provider matcher compiled
   into the collector. Third parties cannot extend the matcher.
   READ-IN-SOURCE: fleet-remote.ts.
   Fit for Tessera: none. It answers "is an agent process running
   over there", not "what is the local model server doing".
3. **Web Mode snapshot file.** When Web Mode is listening (state
   file web.json in the Infomarchy state dir carries a token or
   listening flag), the collector writes the full snapshot to
   $XDG_STATE_HOME/infomarchy/web-snapshot.json on every run, and
   web-server.ts serves it at /t/<token>/snapshot.json over HTTPS
   only (Tailscale Serve or a pinned manual certificate), rendering
   the same data as HTML via web-page.ts. READ-IN-SOURCE:
   collector.ts runCollector() web write; web-server.ts header,
   publishSnapshot(), and the /t/<48 hex>/ route.
   Fit for Tessera: this is a consume source for us (section 4),
   not a publish surface. Nothing a third party writes into that
   file survives the next collector run.
4. **Shell IPC.** The desk answers omarchy-shell verbs (toggle,
   settings getters and setters such as getDashboardVisible and
   setWallpaperPassthrough). Our panel already uses the toggle verb
   to open the desk. READ-IN-SOURCE: studies/infomarchy-launch.md
   Q4, against Infomarchy.qml and README.md.
   Fit for Tessera: control only, no data.

## 3. Direction A: what the plugin publishes for Infomarchy

### 3.1 Published today (no Infomarchy change needed)

All under $XDG_STATE_HOME/omarchy/tessera/ unless noted.
READ-IN-SOURCE: bin/tessera-serve, bin/tessera-mem, bin/tessera-probe.

| Surface | Shape | Cadence |
|---|---|---|
| port | ASCII decimal port, one line. Written by tesserax itself via serve --port-file; removed on stop. | On server start and stop |
| serve.pid | ASCII decimal pid of the plugin-started server. | On start and stop |
| serve.log | Append-only tesserax stdout and stderr. | Continuous while serving |
| mem.jsonl | One JSON record per line: {id, idStatus: "PROVISIONAL", ts (ISO 8601), kind, summary (max 240 chars), body}. Kinds include serve-start, serve-stop, ask, install events. | Per event, append-only |
| ui-state.json | The operator's panel choices (backend, expansion), written by bin/tessera-ui-state. | Per change |

### 3.2 What the drafted Infomarchy provider consumes

The drafted upstream provider (docs/upstream-infomarchy-pr.md,
patch beside it) adds a tesseraState() beside ollamaState():

- Discovery: read the port file in 3.1; if absent or unparseable,
  fall back to Tessera's default port 8080.
- Reads: GET http://127.0.0.1:<port>/health and
  GET http://127.0.0.1:<port>/v1/models, read-only, any failure
  degrades to absent, matching the Ollama provider's posture.
- Lands at ai.providers.tessera in the Ollama provider's shape:
  {present: bool, up: bool, port: int, loaded: [{name}], models:
  [{name}], modelCount: int}. Tessera serves one recipe at a time,
  so loaded mirrors models.
- Cadence: the collector's own poll (4 s visible, 16 s hidden).

READ-IN-SOURCE: docs/upstream-infomarchy-tessera-provider.patch.
Status: drafted and tested against a stub server on 2026-11-29,
NOT submitted. Until it lands upstream, Infomarchy shows nothing
about Tessera, and the panel already says so on its face (the
"Honest seam" line in the Infomarchy group of Panel.qml).

### 3.3 Proposed addition: a plugin status file for any consumer

So the dashboard and any future consumer read one stable contract
instead of re-running the probe, the plugin should publish:

- Path: $XDG_STATE_HOME/omarchy/tessera/status.json
- Writer: a plugin-side writer run on the panel's existing probe
  cadence (default 15 s, manifest barWidget refreshIntervalSec) and
  immediately on serve start and stop events.
- Shape: the provider shape of 3.2 plus the plugin's own facts:
  {v: 1, ts, present, up, port, backend ("auto" | "gpu" | "cpu"),
  loaded: [{name}], models: [{name}], modelCount,
  binaryVersion: string | null, size: object | null}
  where size is the tesserax --recipe <r> size JSON passed through.
- Honesty note: Infomarchy does not read this file today. It is a
  seam for our own surfaces and a ready-made contract if upstream
  prefers file discovery later. It must never be described as an
  Infomarchy integration until Infomarchy reads it.

## 4. Direction B: what the plugin consumes from Infomarchy

### 4.1 Primary source: the Web Mode snapshot file

- Path: $XDG_STATE_HOME/infomarchy/web-snapshot.json
- Availability condition: written only while Web Mode is listening
  (see 2.1 item 3). Absence is normal and must degrade silently.
- Freshness rule: consume only when the file mtime is within 60 s
  AND the snapshot's own ts is within 90 s of now; otherwise treat
  as absent. The collector rewrites it every poll while listening,
  so a stale file means Web Mode stopped.
- Fields consumed (the "model hook intel" the desk already tracks):
  - ts: snapshot time.
  - machine.cpu {pct, load, cores}, machine.mem, machine.gpu,
    machine.temp: the desk's machine readings, preferred over a
    second local reading when fresh because the desk and the
    dashboard then agree.
  - ai.providers.ollama {present, up, loaded, models, modelCount}:
    the other local server, so the dashboard can show Tessera and
    Ollama side by side and the panel can warn when both hold a
    model in memory at once.
  - ai.counts and ai.sessions length: ambient agent load on the
    box, context for a slow generation.
  - ai.providers (all keys): which providers the desk sees as
    present, for the dashboard's machine context strip.
- READ-IN-SOURCE for the snapshot's field names: collector.ts
  runCollector() snapshot literal.

### 4.2 What is already consumed today

READ-IN-SOURCE: bin/tessera-probe, bin/infomarchy-install.

- Installed: the plugin directory
  $XDG_CONFIG_HOME/omarchy/plugins/nixfred.infomarchy exists.
- Version: that directory's manifest.json version field.
- Enabled: the id nixfred.infomarchy appears in
  $XDG_CONFIG_HOME/omarchy/shell.json plugins[] and not in
  disabledPlugins[].
- These already ship in the probe JSON under infomarchy
  {installed, version, enabled} and drive the panel's Infomarchy
  group (install button, open-desk button, honest seam line).

### 4.3 What cannot be consumed

- The framed stdout snapshot stream: private to the QML process,
  gone when the poll ends. Tapping it would mean patching
  Infomarchy, which is the upstream PR conversation, not a hook.
- dashboard.json: a settings file with an allowlist writer. It is
  readable (same user) and the plugin may read individual known
  keys (for example dashboardVisible) for display, but it carries
  no machine or model intel and must never be written by us.

## 5. The dashboard data path

### 5.1 Sources

All loopback or same-user state files. No source leaves the box.

1. GET http://127.0.0.1:<port>/metrics on the tesserax server.
   The route exists in the tesserax 0.4.15 binary.
   READ-IN-SOURCE: route strings in the pinned binary. The payload
   is expected to be Prometheus text exposition; the exact series
   names are UNVERIFIED until a live scrape is graded, so the
   contract below treats series generically and keeps unknown
   series rather than assuming names.
2. GET /health, /version, /v1/models: consumed through
   bin/tessera-probe, which already reads all three. The dashboard
   never duplicates these reads.
3. bin/tessera-probe JSON: one exec per snapshot build supplies
   binary, version, server {up, port, models, version, pid,
   pidAlive, phase, logTail}, size, host {cpu, diskFreeBytes, gpu},
   deps {bun, cudaToolkit, nvrtc}, infomarchy {installed, version,
   enabled}, memTail, memCount.
   READ-IN-SOURCE: bin/tessera-probe final jq assembly.
4. serve.log tail: the probe's bounded tail (10 lines, 200 chars
   each) for the live page; the static snapshot may carry up to 50
   lines under the redaction rule in 5.4.
5. mem.jsonl: history and recent events. Read as a bounded tail
   plus a total line count (the probe already returns memTail and
   memCount). Record bodies are excluded by the rule in 5.4.
6. Infomarchy web-snapshot.json: per section 4.1, optional and
   source-tagged wherever its fields are used.

### 5.2 Snapshot contract: tessera-dashboard v1

One JSON object. Types are exact; a field that cannot be sourced
is null or carries available: false, never invented.

| Field | Type | Source |
|---|---|---|
| v | int, 1 | constant |
| generatedAt | string, ISO 8601 | build time |
| host | string or null | snapshot host field or hostname |
| server.up | bool | probe server.up |
| server.port | int | probe server.port |
| server.pid | int or null | probe server.pid |
| server.pidAlive | bool | probe server.pidAlive |
| server.version | string or null | GET /version via probe |
| server.binaryVersion | string or null | tesserax --version via probe |
| server.backend | string: auto, gpu, cpu, or unknown | ui-state choice and serve-start mem record |
| server.phase | string or null | last non-empty serve.log line via probe |
| model.recipe | string | panel recipe setting |
| model.loaded | array of string | GET /v1/models ids via probe |
| model.size | object or null | tesserax size JSON via probe |
| metrics.available | bool | scrape success |
| metrics.fetchedAt | string or null, ISO 8601 | scrape time |
| metrics.samples | array of {name: string, labels: object of string, value: number} | /metrics parse, capped at 512 samples |
| metrics.seriesNames | array of string | distinct names in samples |
| machine.cpuModel | string or null | probe host.cpu.model |
| machine.cpuCores | int | probe host.cpu.cores |
| machine.diskFreeBytes | int | probe host.diskFreeBytes |
| machine.gpu | object or null: {name, driver, totalBytes, usedBytes, tempC, utilPct} | probe host.gpu |
| machine.desk | object or null: {cpuPct, memUsedBytes, gpuPct} plus source tag | Infomarchy snapshot when fresh, else null |
| deps | {bun: string or null, cudaToolkit: bool, nvrtc: bool} | probe deps |
| log.tail | array of string | probe logTail |
| history.memCount | int | probe memCount |
| history.recent | array of {id, ts, kind, summary} | probe memTail, max 6; display fields only |
| infomarchy | {installed: bool, version: string or null, enabled: bool, deskSnapshotFresh: bool, ollama: object or null} | probe plus section 4.1 |
| provenance | array of {name: string, ok: bool, detail: string} | one row per source in 5.1 |

Derived performance fields (tokens per second, request counts,
latency) are computed only from metrics.samples series that a
graded live scrape has confirmed; until then the dashboard shows
the raw series table and no derived number. This is the same
honesty rule the probe uses for GPU readings: an absent reading is
shown as absent, never estimated.

### 5.3 Cadence and the two publish shapes

- Snapshot build: /metrics scrape every 5 s while a dashboard
  consumer is active; probe-sourced fields refresh every 15 s (the
  panel's existing probe cadence); Infomarchy fields refresh when
  the web-snapshot file's mtime advances.
- Shape 1, localhost live page: a plugin-native local server (new
  bin/tessera-dashboard) binds 127.0.0.1 only, serves the page at /
  and the current snapshot at /snapshot.json. The page polls
  /snapshot.json every 5 s. Nothing is exposed off loopback; this
  matches the plugin's standing rule that the Tessera server
  itself is loopback only (bin/tessera-serve header).
- Shape 2, static snapshot: bin/tessera-dashboard snapshot writes
  one self-contained HTML file with one v1 snapshot inlined and no
  polling. This is the artifact a later Vercel push would carry.
  The push itself is a publication and stays founder-tapped; this
  spec defines the artifact only.

### 5.4 Redaction rule (both shapes, non-negotiable)

- mem.jsonl record bodies are never inlined: no prompt or reply
  text leaves mem.jsonl. Summaries and kinds only.
- The static shape additionally drops: host name, user name,
  absolute home paths, and the serve.log tail beyond phase lines.
  A publish profile flag produces this shape; the localhost shape
  is unredacted because it never leaves loopback.
- The Infomarchy snapshot is consumed field by field per 4.1;
  its session data (prompts, working directories, project names)
  is never copied into a dashboard snapshot of either shape.

## 6. Where the described plan and Infomarchy disagree

Stated plainly, for the record:

1. "Hook into Infomarchy's hooks" implies an extension API.
   Infomarchy 1.5.2 has none for providers. Its providers are
   compiled into collector.ts. The integration the founder
   described is achievable, but only as (a) the drafted upstream
   provider patch, which is a code contribution to Infomarchy and
   the founder's tap to send, plus (b) the consume path in
   section 4, which works today only while Web Mode is listening.
2. The one real third-party data-in contract, the remote roster
   file, does not fit a model server and was already rejected for
   this use in docs/upstream-infomarchy-pr.md. Using it anyway
   would show Tessera on the desk as a fleet of agents needing
   attention, which is false data in a true contract.
3. "Apply that tracking to Tessera models" is achievable in our
   own dashboard without Infomarchy: the tracking data (metrics,
   load state, fit, history) comes from Tessera and the plugin,
   per section 5. What Infomarchy adds, when Web Mode is on, is
   machine context and the Ollama comparison, not Tessera data.
4. Nothing in Infomarchy needs to change for the dashboard. The
   dashboard is plugin-native by construction; Infomarchy is an
   optional context source, never a dependency. If Web Mode is
   off and the upstream provider is never sent, the dashboard
   still works in full, and the desk simply never shows Tessera.

## 7. Least-invasive seams, ranked

1. Send the drafted provider patch upstream (founder's tap). One
   function beside ollamaState(), discovery via the port file the
   plugin already publishes. This is the only seam that puts
   Tessera on the desk itself.
2. Publish status.json (section 3.3) so our dashboard and any
   future consumer share one contract. No Infomarchy change.
3. Consume web-snapshot.json when present (section 4.1). No
   Infomarchy change; degrades honestly when Web Mode is off.
4. Do not use the remote roster for Tessera. Recorded here so the
   idea stays rejected with its reason attached.
