<!-- SOM-DOC-10962-v1.0.0 -->
<!-- Ghost Catalog: SOM-DOC-10962 | Tessera feature map for the Omarchy plugin | SoMaCoSF -->
<!-- Arm A, 2026-11-30. Ground truth order: the 0.4.15 binary, then the source clone, then the plugin. -->
# Tessera feature map: what tesserax does, and where the plugin surfaces it

Premise: the plugin (somacomarchy.tessera, v0.10.0) is a bridge, not a
container. This map enumerates every user-facing capability of Tessera
0.4.15, grades the evidence for each, and names the plugin surface each
one maps to: bar widget, panel control, probe field, dashboard metric,
tessomaco verb, or not surfaced (with the reason).

Ground truth, in order:

1. The pinned binary: `tesserax 0.4.15 commit=f185ccbb5bd083338d9e7685a0a4f25df7001ee1 platform=x86_64-linux features=cuda,rocm`, exercised live on this VM on 2026-11-30 (CLI verbs, `machine`, `size`, and a full serve session against a local Qwen3-0.6B snapshot).
2. The source clone at main HEAD (commit 317d169, CHANGELOG top entry 0.4.16, dated 2026-11-30). HEAD is one release line ahead of the binary; where source and binary differ, the seam is printed in section 9.
3. The plugin source in this repository (Panel.qml, Probe.qml, Service.qml, BarWidget.qml, bin/*).

Evidence grades:

- EXERCISED: run against the 0.4.15 binary or a live 0.4.15 server during this pass, output in hand.
- READ-IN-SOURCE: read in the source clone (main HEAD; may be ahead of 0.4.15, see seam 3).
- REPORTED: stated by the binary help text, the plugin's own records, or upstream docs, not re-run in this pass.

```mermaid
flowchart LR
  subgraph plugin["Plugin surfaces"]
    BAR["Bar widget"]
    PANEL["Panel controls"]
    PROBE["Probe JSON"]
    DASH["Dashboard (Arm C)"]
    TCO["tessomaco (terminal)"]
  end
  subgraph tess["tesserax 0.4.15"]
    CLI["CLI verbs + tasks"]
    HTTP["Serve HTTP API"]
    MET["GET /metrics (Prometheus)"]
    ENV["Environment knobs"]
    LOG["serve.log phases"]
  end
  PANEL --> CLI
  PANEL --> HTTP
  PROBE --> CLI
  PROBE --> HTTP
  DASH --> MET
  DASH --> HTTP
  DASH --> LOG
  BAR --> PROBE
  TCO --> CLI
  ENV --> CLI
```

## 1. CLI verbs and tasks

All rows from `tesserax --help` and `tesserax --cli-json` on the pinned
binary (EXERCISED as text output). Global flags: `--recipe <dir | git+<url>#<commit>>`,
`--model <dir | hf:<owner>/<name>[@<revision>]>`, `--yes`, `--max-tokens <n>`,
`--version`, `--cli-json`. With neither model flag, the default model is
gemma-4-e4b from kindlingai/gemma-4-e4b-exlr8.

| Capability | What it is | Grade | Plugin surface |
| --- | --- | --- | --- |
| `serve` | Start the model as an OpenAI-compatible HTTP server (section 2, flags in section 5) | EXERCISED | Panel control (bin/tessera-serve start/stop, backend picker); Service.qml lifecycle |
| `fetch` | Download a model and print where it landed | READ-IN-SOURCE (help) | Not surfaced. Reason: the serve start already fetches on demand and the serve log shows the download phase; a standalone Fetch button is a candidate once the local-model-dir mode (section 8) lands |
| `machine` | One JSON line: os, arch, device, backend, device/host memory and free memory. Live output on this VM: backend "host", host_memory_gb 7.7, host_available_gb 5.5 | EXERCISED | Probe field candidate: probe currently re-derives host facts from /proc, df and nvidia-smi; `machine` is the engine's own reading and should be added beside them (it is the only source that knows the backend Tessera picked) |
| `models` | The supported recipes and architectures (section 6). `--readme <path>` rewrites a README's Supported Models section | EXERCISED | Panel control (partial): the recipe setting is free text validated by nothing; the panel should offer the five pinned recipes as a picker fed by this list |
| `mcp` | Serve all commands and tasks as MCP tools over stdio | READ-IN-SOURCE (help); plugin prints a client config | Panel: display only (the MCP config block in the panel's Tessera section). Not driven by the panel, by design: the panel drives CLI + HTTP |
| `size [--ctx] [--slots] [--boot]` | Memory arithmetic as JSON: weights, kv, scratch, need, fits, headroom, plus the machine's supply. `--boot` loads the model and runs one step to measure instead of estimating. Live run in section 6 notes | EXERCISED | Probe field (probe runs it per recipe and shows the fit verdict in the Machine section). `--boot` not surfaced: it loads the model, which is a serve-class act, not a probe act |
| `check-kernels [--arch] [--max-spills] [--file] [--json]` | Compile planned or standalone CUDA kernels offline with NVRTC and ptxas; the pre-flight for "will this box GPU-serve at all" | READ-IN-SOURCE (cli-json) | Not surfaced. Candidate: a Machine-section diagnostic next to the CUDA toolkit check, since the plugin already diagnoses the NVRTC gap that blocks GPU serving |
| `teleport [--from] [--root] <user@host \| local>...` | Copy this build to other machines over ssh | READ-IN-SOURCE (help) | Not surfaced. Reason: multi-machine fleet act, outside the single-desktop seat; also a network write, which this bridge does not do unasked |
| bare prompt (`tesserax [--yes] [--max-tokens] <prompt>...`) | One-shot answer with no server. With no model flag the default model may pick a command for the prompt; on a terminal it asks first, without one it refuses unless `--yes` | READ-IN-SOURCE (help) | Not surfaced. Reason: the panel's ask path is the server (shared state, memory log, conversation view); a one-shot CLI ask would fork that record |
| `task ask` | One prompt, from args or stdin, no server | READ-IN-SOURCE (help) | Not surfaced, same reason as bare prompt |
| `task chat` | Interactive line-at-a-time chat in the terminal | READ-IN-SOURCE (help) | Not surfaced. Candidate for tessomaco, whose shape is the panel as a terminal harness |
| `task image [--n] [--seed] [--image-size] [--clip] [-o]` | Generate PNG pictures from a prompt (flux2-klein recipe) | READ-IN-SOURCE (help) | Not surfaced. Reason: the serve stack already exposes image generation over HTTP (section 2); a panel image surface waits on a vision/image model being a chosen recipe |
| `task embed [--dimensions] [--image]` | Print an embedding vector for text or an image | READ-IN-SOURCE (help) | Not surfaced, same HTTP-first reason (POST /v1/embeddings) |
| `task tag` | Part-of-speech tags (spaCy pipeline folder as the model) | READ-IN-SOURCE (help) | Not surfaced. Reason: no panel consumer for POS tags exists; lowest priority row in this map |
| `--cli-json` | The full command/flag/env surface as JSON (6 global flags, 9 commands, 51 serve flags, 30 env names at 0.4.15) | EXERCISED | Not surfaced. Candidate: the update check could diff `--cli-json` across versions so a tesserax upgrade that changes the contract is seen by the plugin, not discovered by breakage |

## 2. Serve HTTP endpoints

Routing read in frontend/serve/src/lib.rs and start.rs (main HEAD), then
exercised live against a 0.4.15 server on this VM (Qwen3-0.6B snapshot,
host backend, loopback). Auth, when `--api-key` is set: `Authorization: Bearer <key>`
or the `x-api-key` header (start.rs, READ-IN-SOURCE).

| Endpoint | What it is | Grade | Plugin surface |
| --- | --- | --- | --- |
| GET /health (aliases /v1/health, /v1/health/ready, /ping) | 200 `{"status":"ok"}` when ready; 503 with a `progress` array of load steps while loading; 500 with the fault when load failed | EXERCISED (200 shape); READ-IN-SOURCE (503 progress, fault) | Probe field (up/down) and bar widget state. The 503 progress steps are not surfaced: the panel shows the serve log phase instead, which carries the same truth today. Dashboard candidate: load progress as a text series during starts |
| GET /version | `{"version":"0.4.15"}` (package version only; the binary's `--version` prints the full build string) | EXERCISED | Probe field (server.version) |
| GET /metrics | Every metric registry as Prometheus text, content type `text/plain; version=0.0.4`. 23 series at idle load (section 4) | EXERCISED | Dashboard metric source (primary). Not read by the probe today |
| GET /v1/models | Model cards. Live card fields: id, object, created, owned_by, root, max_model_len, resident, bytes, load_seconds, loads | EXERCISED | Probe field (ids only today). Dashboard: bytes, load_seconds, loads and resident are ready-made gauges the probe currently discards |
| GET /v1/models/<id> | One model card by id | READ-IN-SOURCE | Not surfaced separately; the list call covers the plugin's single-server seat |
| POST /v1/chat/completions | OpenAI chat shape, streaming or whole. Reply content, reasoning_content beside it, usage on request (section 3) | EXERCISED (route + generation counted in metrics; see seam 6 for this VM's latency) | Panel control: bin/tessera-ask (non-streaming, max_tokens 2048) and the Conversation view. Streaming not surfaced: the panel ask is one-shot by design |
| POST /v1/completions | OpenAI text completions | EXERCISED (route reached, counted; generation slow on this VM, seam 6) | Not surfaced. Reason: chat covers the panel's ask; completions is a client-API surface, listed for the dashboard's per-route counters |
| POST /v1/messages | Anthropic-shaped messages API, tools and reasoning effort included; errors come back in Anthropic error shape | EXERCISED (route reached; unknown model refused in shape) | Not surfaced. Reason: no Anthropic-shape client in the plugin; note for interop only. It was absent from the original enumeration and is recorded as seam 2 |
| POST /v1/embeddings | OpenAI embeddings. Refuses honestly on a generate-only model: live answer "the model does not embed text" (404 error shape) | EXERCISED (refusal shape) | Not surfaced. Candidate when an embedding recipe (embeddinggemma-2) is the served recipe: the panel would need a serve-task picker first (section 5, `--task`) |
| POST /v1/images/generations | OpenAI image generations. Refuses on a text model: live answer "the model does not paint pictures" | EXERCISED (refusal shape) | Not surfaced, same gating as embeddings |
| POST /v1/systemone | Tessera's own typed-decision endpoint (frontend/serve/src/decide.rs). Requires a `state` field: live probe with an empty body answered 422 "state: required" | EXERCISED (validation shape); READ-IN-SOURCE (semantics) | Not surfaced. Recorded as seam 2: a whole decision API the enumeration did not name. No plugin surface proposed until its request/response contract is read in full |
| POST /tokenize | `{prompt}` in, `{count, max_model_len, tokens}` out. Live: "hello world" gave count 2 | EXERCISED | Not surfaced. Dashboard candidate: prompt token count beside the ask box would price a prompt before sending it |
| POST /detokenize | `{tokens}` in, `{prompt}` out. Live round trip verified | EXERCISED | Not surfaced. Reason: debugger-class tool, no panel consumer |
| POST /stop | Does not exist. Live answer: 404. The string appears in the source only inside a checkpoint test fixture (a stand-in server), never in the serve router | EXERCISED (absence) | Not surfaced, and must not be: stopping stays the plugin's process control (bin/tessera-serve stop, pid file). Recorded as seam 1 |

## 3. Headers and response fields

| Capability | What it is | Grade | Plugin surface |
| --- | --- | --- | --- |
| Request header `x-tessera-profile: 1` | Asks the server to profile kernel launches while a completions or chat request runs (frontend/serve/src/answer.rs) | EXERCISED (gating) | Not surfaced. See next row |
| Profile gating | Without the server started under `TESSERA_PROFILE=dynamic`, the header is refused: live answer 400 "start the server with TESSERA_PROFILE=dynamic", param `x-tessera-profile`. Value must be 0 or 1 | EXERCISED | Not surfaced. Candidate: a diagnostics toggle in the serve guard that starts the server with TESSERA_PROFILE=dynamic, plus an ask-side profile switch; the natural feed for a dashboard latency panel |
| `usage` in completion responses | prompt, completion, reasoning and cached-prompt token counts; in streaming only when `stream_options.include_usage` is set | READ-IN-SOURCE (answer.rs) | Not surfaced. Dashboard candidate: per-ask token counts already exist in the reply the panel receives; tessera-ask discards them today |
| Auth headers (`Authorization: Bearer`, `x-api-key`) | The request side of `--api-key` (section 5) | READ-IN-SOURCE (start.rs) | Not surfaced; becomes real the day the plugin serves beyond a bare loopback default, and bin/tessera-env is the shelf built for that token |

## 4. The /metrics series (dashboard feed)

All 23 series below were read live from a 0.4.15 server in this pass.
Names are the wire names. Two keep a `vllm:` prefix (seam 8).

| Series | Type | Meaning (HELP text) |
| --- | --- | --- |
| tessera:chat_requests_total | counter | Requests to /v1/chat/completions |
| tessera:completion_requests_total | counter | Requests to /v1/completions |
| tessera:messages_requests_total | counter | Requests to /v1/messages |
| tessera:embedding_requests_total | counter | Requests to /v1/embeddings |
| tessera:image_requests_total | counter | Requests to /v1/images/generations |
| tessera:systemone_requests_total | counter | Requests to /v1/systemone |
| tessera:http_requests_total | counter | Requests read and routed |
| tessera:http_connections_open | gauge | Connections open now |
| tessera:http_refused_total | counter | Connections refused past the limit |
| tessera:http_malformed_total | counter | Requests refused before routing |
| tessera:http_client_errors_total | counter | Responses with a 4xx status |
| tessera:http_server_errors_total | counter | Responses with a 5xx status |
| tessera:requests_waiting | gauge | Answers waiting for a slot |
| tessera:requests_running | gauge | Answers that hold a slot |
| tessera:prompt_tokens_total | counter | Prompt tokens of admitted answers |
| tessera:generation_tokens_total | counter | Tokens the answers made |
| vllm:kv_cache_size_tokens | gauge | Rows in the kept-row pool |
| vllm:kv_active_tokens | gauge | Rows in pages live answers hold |
| tessera:kv_worst_tokens | gauge | Rows live answers may grow to |
| tessera:kv_live_runs | gauge | Answers that hold kept rows |
| tessera:kv_kept_runs | gauge | Finished answers whose rows stay |
| tessera:kv_hits_total | counter | Prompts that started on kept rows |
| tessera:kv_misses_total | counter | Prompts that started with no rows |

Plugin surface for the whole table: dashboard metric (Arm C consumes
docs/features.json). The probe does not poll /metrics today; the
dashboard arm should poll it on the probe's refresh cadence, not invent
a second one. Derived series worth computing in the dashboard, not the
server: generation tokens per second (from generation_tokens_total
deltas), KV hit ratio (hits / (hits + misses)), error ratio (4xx + 5xx
over http_requests_total).

## 5. Serve flags worth surfacing

51 serve flags at 0.4.15 (`--cli-json`, EXERCISED as text). The guard
today passes exactly four: `--host 127.0.0.1`, `--port 0`, `--port-file`,
and the recipe itself (bin/tessera-serve). Groups below are ordered by
how close they are to the panel.

**Update (v0.13.0, 2026-12-03): SHIPPED.** The panel-control
candidates in this section are controls now: the Serve
settings group on the panel carries every serve flag as a
typed setting (schema in bin/tessera-settings; the
distributed family rides its guarded raw-flags field),
applied by the guard at start and graded against
serve-launch.json. The per-row "Surface" notes below are
the pre-build record and stand as written; the shipped
dispositions are the README's Serve settings section. The
context window's bound is the model's own native context
(config.json), not the size verdict — the size verdict
grades fit (memory), the native context bounds length;
the two were never the same number.

### 5a. Serving shape (panel control candidates)

| Flag | What it does | Grade | Surface |
| --- | --- | --- | --- |
| `--max-model-len <tokens>` | Cap the context window | READ-IN-SOURCE (cli-json) | SHIPPED v0.13.0: the Serve settings group's first control (serveCtx), floored at 2,048 by the plugin and ceilinged by the model's native context from its config.json |
| `--slots <n>` | Concurrent answer slots | READ-IN-SOURCE (cli-json); size JSON carries slots | Panel control candidate with `--max-model-len`; the size probe already reasons in slots |
| `--max-batch-rows <n>` | Batch width for prefill/decode | READ-IN-SOURCE | Not surfaced: tuning knob, dashboard could show it read-only from the start line |
| `--task generate\|embed\|image` | Which task the server serves | READ-IN-SOURCE (cli-json) | Panel control candidate: the gate that makes /v1/embeddings and /v1/images/generations real (sections 2) |
| `--served-model-name <name>` | The name clients ask for | READ-IN-SOURCE | Not surfaced: the plugin reads names from /v1/models, never invents one |
| `--also <model and flags>...` | Serve additional models from one process; requests route by the body's `model` field | READ-IN-SOURCE (lib.rs pick()) | Not surfaced. Candidate, large: multi-model serving breaks the panel's one-model conversation shape; record, do not build yet |
| `--host`, `--port`, `--port-file` | Bind address, port, port file | EXERCISED (guard) | Panel control (already): loopback only, port 0 plus port file. `--host` must stay loopback in this plugin |

### 5b. Memory and KV cache

| Flag | What it does | Grade | Surface |
| --- | --- | --- | --- |
| `--kv-dtype f32\|bf16\|fp8` | KV cache element type | READ-IN-SOURCE | Panel control candidate in an advanced serve section; pairs with the size verdict |
| `--head-dtype <form>` | Attention head dtype (new in the 0.4.13 to 0.4.15 line) | READ-IN-SOURCE | Same advanced section |
| `--weight-dtype <form>`, `--dtype <spot>=<dtype>...` | Weight and per-spot dtype overrides | READ-IN-SOURCE | Not surfaced: expert overrides; the size verdict already reports the resulting need |
| `--kv-cache-tokens <tokens>` | Size of the kept-row pool (the vllm:kv_cache_size_tokens gauge) | READ-IN-SOURCE | Advanced section candidate |
| `--kv-store <spec>...`, `--kv-keep system\|sessions\|all`, `--kv-system-after <n>` | Where kept rows live and what is retained across answers | READ-IN-SOURCE | Not surfaced. Dashboard tie-in: kv_hits_total is the receipt that `--reuse-prefix` and the store are working |
| `--layers <n>` | Run only the first n layers (partial load) | READ-IN-SOURCE | Not surfaced as a serving control. Candidate as a fit tool: a machine that fails the size verdict could still serve a partial model, which is a founder-level product call, not a default |

### 5c. Decoding and speculation

| Flag | What it does | Grade | Surface |
| --- | --- | --- | --- |
| `--draft <dir>` | Draft model for speculative decoding | READ-IN-SOURCE | Advanced section candidate; dashboard tie-in: generation tokens per second is where the win would show |
| `--spec-len <k>`, `--spec-adaptive` | Speculation depth; adaptive depth | READ-IN-SOURCE | With `--draft` |
| `--mtp <k>` | Multi-token prediction heads | READ-IN-SOURCE | With `--draft` |
| `--guided` | Guided (grammar-constrained) decoding available to requests | READ-IN-SOURCE | Not surfaced: no panel consumer asks for constrained output yet |
| `--reuse-prefix` | Reuse kept KV rows for shared prompt prefixes | READ-IN-SOURCE | Advanced toggle candidate; its receipt is kv_hits_total on the dashboard |
| `--vision-path <path>` / TESSERA_VISION_PATH | Vision tower for multimodal models (Qwen3-VL, Qwen3.5 in source) | READ-IN-SOURCE | Not surfaced: waits on a vision recipe being chosen; see seam 3 |

### 5d. Access and operations

| Flag | What it does | Grade | Surface |
| --- | --- | --- | --- |
| `--api-key <key>` | Require Bearer or x-api-key on requests | READ-IN-SOURCE (start.rs auth) | Not surfaced. The plugin is loopback-only by law; if that ever changes, the key belongs in bin/tessera-env, never a panel field |
| `--cors-origin <origin>` | Access-Control-Allow-Origin for browser clients | READ-IN-SOURCE | Not surfaced. Directly relevant to the dashboard arm if a browser page ever talks to the server instead of to files the plugin writes |
| `--max-connections <n>` | Connection cap; refusals counted in http_refused_total | READ-IN-SOURCE | Not surfaced; dashboard shows the refusal counter |
| `--reject-unknown-fields`, `--require-favored`, `--require-fast-path`, `--trust-chat-template` | Strictness gates on requests and load | READ-IN-SOURCE | Not surfaced: load-time gates belong in the serve log story, not in controls |
| `--kernel-cache <dir\|off>`, `--priority <n>`, `--swap-quantum <x>`, `--attic`, `--allow-weight-streaming`, `--manifest <name>`, `--image-size <px>`, `--clip <dir>`, `--shape <kernel>:<knob>=<n>...` | Kernel cache, scheduling, weight streaming, image task knobs, per-kernel shape overrides | READ-IN-SOURCE | Not surfaced: engine-room knobs. The dashboard should print the effective start line (from serve.log) so whatever was used is visible |

### 5e. Distributed (record only)

`--rank`, `--peers`, `--parts`, `--verbs`, `--ring`, `--sums`, `--sum-wire`,
`--moe ep|tp|tp<n>`: multi-host and multi-GPU serving topologies.
READ-IN-SOURCE (cli-json). Not surfaced, deliberately: the plugin's seat
is one desktop and one loopback server. Recorded so a future fleet
surface starts from the real flag names.

### 5f. Diagnostics

| Flag | What it does | Grade | Surface |
| --- | --- | --- | --- |
| `--explain-lowering` | At load, print why the lowering fell off the fast path, per site. Without it the server still warns: the live `size` run printed "lowering fell off fast path (143 fallback sites, est 36% of rows=1 step), pass --explain-lowering for details" | EXERCISED (the warning); READ-IN-SOURCE (the flag's output path, generate.rs) | Panel control candidate: a "diagnose this start" toggle in the serve guard; its output lands in serve.log, which the panel already shows. Highest-value diagnostic in this map |

## 6. Models, recipes, architectures

`tesserax models` on the pinned binary (EXERCISED). Five pinned recipes:

| Recipe | Weights (pinned) | About |
| --- | --- | --- |
| embeddinggemma-2 | kindlingai/embeddinggemma-2-exlr8-k4@89e1767 | EmbeddingGemma 2: one vector per text, for search |
| flux2-klein | black-forest-labs/FLUX.2-klein-4B@e7b7dc2 | FLUX.2 klein 4B: pictures from a prompt |
| gemma-4-e4b | kindlingai/gemma-4-e4b-exlr8@0f1e200 | Gemma 4 E4B: chat and short writing (also the no-flag default) |
| qwen3-0.6b | Qwen/Qwen3-0.6B@c1899de | Qwen3 0.6B: small, fast chat. The plugin's default recipe |
| qwen3.8-27b | Qwen/Qwen3.8-27B@3756181 | Qwen3.8 27B in BF16: large chat |

Beyond recipes, `--model hf:<owner>/<name>` auto-loads any weights whose
config.json architecture is known. Architectures at 0.4.15 (from
`models`): eg2, flux2, gemma4, granite, granitemoe, hy4, inkling2, llama,
mla (DeepSeek-V3 config keys), qwen2, qwen3, qwen35, qwen3_moe, qwen3_vl,
qwen4_exp, vae, plus a spaCy pipeline folder for `task tag`.

Plugin surface: panel control (recipe picker fed by the pinned five,
free-text path kept for `--model` dirs and git sources, per the manifest
schema). Dashboard: the served card's root and bytes (section 2).

Live `size` evidence (this VM, local Qwen3-0.6B snapshot, `--model`):
ctx 4096, slots 4, weights 1,192,099,840 B, kv 3,758,096,384 B, scratch
134,250,496 B, need 5,084,446,720 B, fits true, headroom 3,235,155,968 B.
The dashboard arm can render exactly this shape; it is features.json's
size block.

## 7. Environment knobs

`--cli-json` lists 30 environment names (EXERCISED as text). The ones
with a plugin story:

| Name | Story | Surface |
| --- | --- | --- |
| TESSERA_BACKEND | host forces the CPU backend; unset picks GPU when usable. The serve guard's backend picker already maps cpu to host | Panel control (already, via bin/tessera-serve) |
| TESSERA_PROFILE | `dynamic` unlocks the `x-tessera-profile` request header (section 3) | Candidate: diagnostics toggle in the serve guard |
| TESSERA_RECIPES | Where recipe sources resolve | Not surfaced; relevant to the local-model-dir mode (section 8) |
| HF_HOME, HF_HUB_CACHE, HF_TOKEN | Weight cache location and Hub auth | Not surfaced; HF_TOKEN, if ever needed, belongs in bin/tessera-env |
| CUDA_HOME, CUDA_PATH, ROCM_PATH, TESSERA_NVRTC | Toolkit discovery; the probe already diagnoses the NVRTC gap from the filesystem side | Probe field (already, deps block) |
| TESSERA_KERNEL_CACHE / TESSERA_KERNELS | Kernel compile cache | Not surfaced; a cold-start dashboard series (load_seconds) is where its effect shows |
| TESSERA_DEVICE, TESSERA_MEMORY, TESSERA_EMULATE, TESSERA_CHECK, TESSERA_COSTS, TESSERA_DUMP_SITES, TESSERA_LANES, TESSERA_NAMES, TESSERA_READS, TESSERA_OWN_ROWS, TESSERA_SPLIT_ROWS, TESSERA_STAGE_WEIGHTS, TESSERA_VERBS, TESSERA_ATTIC (+ SPARK_ATTIC_*) | Engine internals: device pick, memory budget, emulation, kernel and cost dumps, attic weight store | Not surfaced: engine room. Listed so the count is honest |

## 8. The recipe / model seam, and the candidate local-model-dir mode

Verified three ways:

1. Binary help: `--recipe <dir | git+<url>#<commit>>` versus `--model <dir | hf:<owner>/<name>[@<revision>]>`. Two different nouns on purpose.
2. Source: frontend/recipe/src/lib.rs, Recipe::load reads `dir.join("recipe.toml")`. A recipe directory is a directory that contains a recipe.toml.
3. Live failure (parent exercise, 2026-11-30): pointing the serve guard's `--recipe` at a bare Hugging Face snapshot directory died with "model/recipe.toml: No such file or directory (os error 2)". The same directory served cleanly under `--model` in this pass: ready in 29.7 s.

The plugin today: bin/tessera-serve passes only `--recipe "$recipe"`,
and the manifest's recipe setting promises "any recipe from
`tesserax models`, or a path / git source". A path that is a model
directory (the common case: an HF snapshot in the local cache) cannot
start through the panel today.

Candidate new surface (for the integration pass, not built here):

- bin/tessera-serve learns a mode pick: recipe name or git source goes
  to `--recipe`; an existing directory containing config.json but no
  recipe.toml goes to `--model`; an `hf:` string goes to `--model`.
- The probe's size call follows the same pick (it already takes the
  recipe as an argument; `size` accepts `--model` the same way, as this
  pass exercised).
- Panel: one "Model source" field, three honest shapes, no new jargon:
  Recipe / Local folder / HF reference.

## 9. Seams and contradictions

1. /stop does not exist. The brief for this map listed it among the serve endpoints; the router has no such route and a live POST answered 404. Its only source appearance is a checkpoint test fixture. Any surface that stops the server must use process control, as bin/tessera-serve already does.
2. The endpoint list was incomplete. POST /v1/messages (Anthropic shape) and POST /v1/systemone (typed decisions, `state` required) are routed and counted in /metrics, and neither appeared in the enumeration this map was briefed from. GET /v1/models/<id> and the health aliases /v1/health, /v1/health/ready, /ping complete the router.
3. Source HEAD is ahead of the pinned binary. The clone's CHANGELOG tops at 0.4.16 (2026-11-30: native Qwen3.5 vision, FP8 verify attention, MTP fallback work); the binary is 0.4.15. Rows graded READ-IN-SOURCE may describe 0.4.16 behavior. The binary's `models` output shows no qwen3.5 recipe, while the architecture list already knows qwen35: recipe lag, not absence.
4. Two version shapes. GET /version returns the bare package version ("0.4.15"); `tesserax --version` returns version, commit, platform and features. The probe reads both and keeps them in separate fields, which is correct; a dashboard should label them "server version" and "binary build" or they will read as a contradiction.
5. Generation latency on small CPU hosts. On this VM (1.5 shared CPUs, host backend) chat and completions requests were admitted and generated (metrics: 16 prompt tokens, 20 generation tokens, one request still running at read time) but no reply landed inside a 120 s client window. The endpoint is proven; the box is slow. tessera-ask's 600 s ceiling is the right shape; a dashboard latency series would make this visible instead of anecdotal.
6. Metrics namespace mix. 21 of 23 series are `tessera:`; the KV pool and active series keep `vllm:` names (vllm:kv_cache_size_tokens, vllm:kv_active_tokens). A dashboard that prints raw names will look like it is monitoring a different engine. features.json carries a label hint for both.
7. The default model is silent. With neither `--recipe` nor `--model`, tesserax serves gemma-4-e4b. The panel always passes a recipe, but a hand-started server found on port 8080 may be the default model with no local record of why. The probe's models list is the only guard; it already reads it from the server, never from the setting.
8. tessera-ask discards the usage block. The reply JSON the panel already receives carries prompt, completion, reasoning and cached counts (answer.rs); the ask script extracts text only. The cheapest dashboard series in this map is already on the wire.
9. The serve guard's backend words. The guard maps cpu to TESSERA_BACKEND=host and leaves gpu as unset, with the honest comment that today's Tessera has no force-GPU value. The panel's Backend picker therefore promises three states (Auto / GPU / CPU) over a two-state knob. Not a defect, but the dashboard and panel copy should keep saying what the guard says.

## 10. Count

Mapped in this document: 15 CLI surfaces, 14 endpoint rows (13 real, 1
proven absent), 4 header/response rows, 23 metric series, 27 serve-flag
rows (51 flags, grouped), 5 pinned recipes, 16 architectures, 10 env
rows over 30 names. Already surfaced by the plugin today: serve
start/stop with backend pick, probe (version, health, models, size,
host, deps, log, memory, station, UI state), ask with conversation
view, install and update for both the binary and the plugin, CUDA and
bun dependency offers, MCP config display, Infomarchy install/open,
per-station UI memory. The largest unsurfaced cluster, by value:
metrics and model-card gauges for the dashboard (section 4), the
local-model-dir serve mode (section 8), `--explain-lowering` and the
profile path (sections 3 and 5f), and the usage block the ask already
receives (seam 8).
