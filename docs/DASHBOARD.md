<!--
===============================================================================
file_id: SOM-DOC-10964-v1.0.0
name: DASHBOARD.md
description: The somacomarchy.tessera plugin-native performance dashboard: data sources, modes, snapshot contract, and honest seams. Tessera ships no dashboard of its own; this page is rendered by the plugin from local surfaces only.
project_id: SOMACOMARCHY
category: doc
tags: [omarchy, tessera, plugin, dashboard, performance, metrics]
created: 2026-11-30
modified: 2026-11-30
version: 1.0.0
-->

# Tessera performance dashboard

Tessera itself ships no dashboard. It exposes `GET /metrics`
(Prometheus text), `/health`, and `/version` on its local server,
and that is all. This dashboard is native to the
`somacomarchy.tessera` plugin: `bin/tessera-dashboard` renders one
self-contained HTML page (no external assets) from the plugin's own
surfaces, served on localhost, with a static snapshot mode for a
later static push.

## Data flow

```mermaid
flowchart LR
    subgraph sources["Local surfaces (read only)"]
        PROBE["bin/tessera-probe<br/>binary, machine, size/fit, server"]
        HTTP["running server<br/>/health /version /metrics"]
        LOG["state dir serve.log"]
        MEM["bin/tessera-mem<br/>mem.jsonl"]
        PERF["bin/tessera-perf<br/>perf.db series + compare"]
        UPD["bin/tessera-update-check"]
    end
    COLLECT["tessera-dashboard<br/>collect (python3 stdlib)"]
    TPL["assets/dashboard.html<br/>template with slots"]
    PRINT["print<br/>HTML to stdout"]
    SERVE["serve<br/>127.0.0.1 HTTP, re-render on refresh"]
    SNAP["snapshot<br/>dashboard.html + dashboard.json"]
    PROBE --> COLLECT
    HTTP --> COLLECT
    LOG --> COLLECT
    MEM --> COLLECT
    PERF -. "when the CLI exists" .-> COLLECT
    UPD --> COLLECT
    COLLECT --> TPL
    TPL --> PRINT
    TPL --> SERVE
    TPL --> SNAP
```

Every render is a fresh collection. Nothing is cached between
renders except the update check inside `serve` mode (10 minute TTL,
because it reaches the network; the page does not claim otherwise).

## Modes

```bash
bin/tessera-dashboard print                  # HTML to stdout
bin/tessera-dashboard snapshot               # state dir dashboard/ folder
bin/tessera-dashboard snapshot --out DIR     # dashboard.html + dashboard.json in DIR
bin/tessera-dashboard snapshot --out page.html  # page.html + dashboard.json beside it
bin/tessera-dashboard serve                  # http://127.0.0.1:8787/
bin/tessera-dashboard serve --port 8791      # custom loopback port
```

`serve` binds loopback only and re-renders on every refresh.
`GET /dashboard.json` returns the same collection as JSON.

## Page sections

- **Server**: live or down state, port, models, backend, pid and
  pid liveness, server version, last serve log phase. Backend comes
  from the panel UI state, else the last `serve-start` memory
  record, and the page names which source it used.
- **Versions and updates**: plugin version, tesserax binary path
  and build string, and the update check for both the plugin and
  tesserax. Gold is used only for live state and an available
  update.
- **Performance**: the server's `/metrics`, parsed generically.
  Metric names, labels, and values are displayed exactly as the
  server returns them; the dashboard has no fixed metric list and
  invents none.
- **Performance history**: from `bin/tessera-perf` when it exists
  (see the seam below). Series for `ready_s` and `ask_latency_s`
  are grouped by build x model x machine and drawn as inline SVG
  trends with last, min, max, and count. Machine is always a group
  dimension; values are never averaged across machines.
  `tessera-perf compare` output is shown as returned.
- **Memory fit**: the probe's `tesserax size` reading, flattened
  as returned, beside the machine section (CPU, cores, disk free,
  GPU reading when nvidia-smi provides one, bun, CUDA toolkit,
  NVRTC).
- **Recent activity**: the last 25 serve log lines and the last 12
  harness memory records.

## Snapshot contract

`snapshot` writes two files:

- `dashboard.html`: the fully rendered page, static, no external
  assets, openable from disk or any static host.
- `dashboard.json`: the raw collection, schema
  `tessera-dashboard/1`, with keys `generatedAt`, `pluginVersion`,
  `probe`, `serverHttp` (health, version, parsed `metrics`,
  `metricsAvailable`), `serveLogTail`, `memTail`, `backend`,
  `updates`, `perf` (`available`, `series`, `compare`), and
  `missing` (the list of readings that were unavailable and why).

A snapshot is a publishing-ready artifact, not a publication.
Pushing one anywhere (Vercel included) is a separate founder-tapped
act; this tool never deploys.

## Honest seams

- **Server down is a first-class render.** When the server does not
  answer, the page shows the DOWN state, the last known probe and
  log data, and a named list of what is missing. Down-state data is
  labelled as last known, never presented as live.
- **No fabricated metrics.** If `/metrics` is unreachable, the
  performance section says so and shows nothing. If it answers, the
  parse is generic Prometheus text; unparseable lines are dropped,
  and the series count shown is the count parsed.
- **Perf history wiring.** `bin/tessera-perf` (Arm F) landed while
  this dashboard was being built, and the wiring is verified
  against the real CLI, not only its contract: the dashboard
  detects the executable at collect time on every render and calls
  `series <metric>` (returns `[{ts, build, model, machine,
  value}]`, rendered grouped by build x model x machine) and
  `compare`. The real `compare` returns a formatted text table,
  not JSON, so it is shown verbatim in a log block; JSON output
  would be flattened generically. On a machine where the CLI is
  absent, the history section prints that fact and history falls
  back to the serve log and memory sections below; nothing is
  backfilled. `TESSERA_PERF_BIN` overrides the CLI path, for
  testing. One cosmetic note: the `compare` table uses its own
  empty-cell character; it is quoted verbatim because it is the
  CLI's output, not dashboard copy.
- **features.json cross-check.** `docs/features.json` did not exist
  when this dashboard was built, so no cross-check was possible.
  The risk is low by design: the dashboard keeps no fixed metric
  list of its own, it renders whatever `/metrics` and
  `tessera-perf` return. If features.json later names metrics the
  server does not emit, the gap will be visible on the page itself
  as absence, not hidden by a placeholder.
- **Size/fit is probe-bound.** The fit section is only as fresh as
  `tesserax size`, which the probe runs only when the binary
  answers; on a box without `tesserax` the section reads
  unavailable, by design.
- **Update check reaches the network.** It is the one collector
  that leaves the box (GitHub), it can time out, and the page then
  says "not checked this render" instead of guessing.
- **Loopback only.** `serve` binds 127.0.0.1. The dashboard reads
  local state files (serve log, memory log) that are the operator's
  own record; a snapshot carries them, so where a snapshot goes is
  the operator's call.
