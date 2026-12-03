<!-- SOM-DOC-11073-v1.0.0 -->
<!-- Ghost Catalog: SOM-DOC-11073 | Tessera security posture audit — egress and system reach at the pin | SoMaCoSF -->
<!-- Founder questions, 2026-12-03 ~06:16 PT: "if we are running qwen locally — is it calling home? what restrictions does tessera have on the system?" -->

# Tessera security posture: egress and system reach

Premise: the fleet runs a local model on the founder's box and asks it
questions all day. This audit answers, from the pinned source, what
that serve can reach: what leaves the machine, what it can touch, and
what a prompt can make it do. Three subjects, kept separate
throughout: **(A)** the upstream serve, **(B)** the model artifact,
**(C)** our fleet wiring.

Ground truth, in order:

1. The upstream source at the pin the box runs: kindlingai/tessera
   tag **v0.4.20**, commit `d2b4fc54ebda1a1d0a1aba39376265ecfcbbf0f0`,
   read in full-sweep (method below). Every upstream claim cites a
   file at that commit.
2. The plugin source in this repository (bin/*, HEAD e823e16 plus the
   serve guard's current bytes).
3. The fleet ask paths in their own trees (forma, conversation, ryd).

Grades: **SOURCE-READ** (read at the pin, this pass), **NOT FOUND BY
\<method\>** (an absence with its search stated — never a bare
"none"), **EXERCISED** (run, output in hand — used only where a
prior pass earned it). Nothing here is graded from the box: live
connections on OMEN-02 are the founder's acceptance step, §6.

Sweep method for (A): the workspace `Cargo.lock` dependency
inventory (the only HTTP-client crates in the entire lockfile are
`ureq` and `rustls`; no reqwest, no hf-hub, no sentry/analytics
crates), then call-site greps over all `*.rs` for `ureq`,
`Command::new`, URL literals, and the words telemetry / analytics /
crash / update, with every non-test hit read in context.

```mermaid
flowchart LR
    subgraph box["OMEN-02 — the serve's whole world under fleet wiring"]
        serve["tesserax serve<br/>127.0.0.1 : kernel-assigned port<br/>runs as the operator"]
        cache["~/.cache/tessera/recipes<br/>weights snapshot (safetensors)"]
        fleet["fleet ask paths<br/>forma-chat · conversation-ask · ryd-chat<br/>loopback chat completions only"]
        serve --- cache
        fleet -->|"POST /v1/chat/completions"| serve
    end
    hf["huggingface.co<br/>weights fetch — cache miss only, pinned commit"]
    cat["tessera.kindlingai.dev/catalog.json<br/>GET — non-builtin recipe names only"]
    inst["tessera.kindlingai.dev/install<br/>operator-pressed install/update only"]
    serve -.->|"first fetch only"| hf
    serve -.->|"not on the fleet's default path"| cat
    box -.->|"bin/tessera-install (operator act)"| inst
```

## 1. Egress — the upstream serve (A)

Every outbound network act found at the pin, exhaustively:

| # | Endpoint | Trigger | Payload | Opt-out / gate |
|---|----------|---------|---------|----------------|
| E1 | `huggingface.co` — `GET /api/models/<repo>/revision/<rev>?blobs=true`, then file GETs with Range resume | A recipe's weights are fetched and the snapshot is **not already complete** in the local cache | The pinned repo/commit in the request path; file bytes down. `HF_TOKEN` sent as a credential **only if configured** (env `HF_TOKEN` or `~/.cache/huggingface/token`) | Cache hit is a hard short-circuit: `snapshot()` returns on the `.complete` marker with **no network at all** (frontend/recipe/src/hub.rs, `snapshot`) |
| E2 | `https://tessera.kindlingai.dev/catalog.json` | Resolving a recipe **family name that is not one of the four builtins**, or an explicit catalog pick (`Catalog::current()`, frontend/recipe/src/catalog.rs:9,71) | A bare GET, no body, no identifiers; failure silently falls back to the catalog embedded in the binary | Not an option flag — avoided by using a builtin name or a local path, which is what the fleet does (§4) |
| E3 | A URL the operator supplies | A checkpoint path given as a URL, or weight streaming (`File::remote`, frontend/checkpoint/src/file.rs:142,228; exlr8 manifest text fetch, exlr8/qheal.rs:249) | HTTP Range GETs of weight bytes | Off by default: `weight_streaming` defaults false (frontend/settings/src/lib.rs), the serve's `--allow-weight-streaming` is never passed by our wiring |
| E4 | `git` / `cargo` subprocesses to a recipe source's origin | A recipe given as a **path or git source** whose directory carries a `Cargo.toml`: the recipe is compiled with cargo, after a git fetch of the source (frontend/recipe/src/source.rs:70, build.rs:25, lib.rs:128) | Whatever cargo/git themselves do with that source | Only for operator-supplied recipe sources. Builtin and catalog recipes are data and never take this path (§3) |
| E5 | `ssh` / `scp` / `curl` in the `teleport` verb | The operator runs `tesserax teleport …` (frontend/command/src/teleport.rs:65,110,151) | Multi-host deployment traffic to hosts the operator names | A separate CLI verb; nothing in the serve or our wiring invokes it |

Absences, with their methods:

- **Telemetry / analytics / crash reporting: NOT FOUND BY** the
  lockfile inventory (no telemetry, analytics, or crash-reporting
  crate is a dependency of any workspace crate at the pin) **and**
  call-site grep (every "telemetry" hit in the tree is an internal
  profiling counter — engine/speculate/src/spec_len.rs:10,
  engine/plan/profile/src/lib.rs:49 — none opens a connection). The
  serve process has no phone-home channel to use: the serve crate's
  own dependency list contains **no HTTP client at all**
  (frontend/serve/Cargo.toml; Cargo.lock's tessera-serve block).
- **Update checks: NOT FOUND BY** the CLI dispatch read
  (frontend/command/src/lib.rs:72-88): the verbs are task / mcp /
  models / teleport / size / check-kernels / help. There is no
  self-update verb and nothing polls a release feed. (The plugin's
  own update contract is a fleet mechanism, §4 — not upstream's.)
- **NTP / anything else: NOT FOUND BY** the same sweeps; no other
  non-test URL literal exists in the tree's Rust sources.

**The direct answer to "is it calling home?":** while serving, the
serve makes **no outbound calls at all** — it is a listener. The
only network acts in the whole binary are fetch acts (E1-E5), each
tied to an operator-visible trigger, and on the fleet's default path
(§4) a warm start makes none of them.

## 2. Bind and system reach — the upstream serve (A)

- **Bind.** Default host `127.0.0.1`, default port 8080
  (frontend/serve/src/start.rs, `Options::default`). `--host` can
  override to any interface (start.rs:192) — loopback is the
  default, not a hard restriction of the binary; our wiring pins it
  (§4). An optional `--api-key` exists (start.rs:241); our wiring
  passes none, so the lane is unauthenticated **on loopback only**.
  CORS defaults to none (frontend/serve/src/http.rs:125).
- **Multi-rank peers.** A `--peers` mode binds peer addresses for
  distributed inference (frontend/serve/src/ranks.rs:192). Our
  wiring never passes it; a single rank binds only the HTTP
  listener.
- **HTTP surface** (frontend/serve/src/lib.rs:83-104,473-494):
  `/health`, `/version`, `/metrics`, `/v1/models`, `/v1/messages`,
  `/v1/chat/completions`, `/v1/completions`, `/v1/embeddings`,
  `/v1/images/generations`, `/v1/responses` (in-memory store by
  default, lib.rs:420), and `/tune/*` (schema / recipe / explain /
  apply / measure — in-process runtime tuning, task/tune/mod.rs:37).
  Everything on that surface is reachable only as far as the bind
  reaches: loopback, under our wiring.
- **Images are not fetched.** A chat request carrying an
  `image_url` with an http(s) URL is refused in the source:
  "remote image URLs are not fetched; pass a data URI"
  (frontend/tasks/src/vision/mod.rs:306-308). No request a client
  sends can make the serve fetch a URL.
- **Filesystem.** Reads: the model snapshot directory, the
  tokenizer files inside it, `TESSERA_*` environment, toolkit
  homes for CUDA. Writes, all under the user's own dirs
  (frontend/settings/src/lib.rs:262-265): `~/.cache/tessera/` —
  `recipes/` (the weights cache), `kernels/`, `kernel-pack/`,
  `costs/`, `check/` — plus the port file the launcher names.
  Nothing writes outside the user's home and the temp dir.
- **Execution.** The serve crate contains **no process spawn**
  (workspace `Command::new` sweep: no hit in frontend/serve). Two
  spawn sites exist elsewhere in the binary, both bounded:
  the engine's kernel-check path can invoke the locally installed
  CUDA toolkit's `ptxas` (engine/plan/run/src/check/ptxas/mod.rs:
  109,189 — a local binary, no network), and the recipe-code path
  of E4. The "attic" KV feature is local Unix sockets
  (`SPARK_ATTIC_SOCK`, `DISPRAM_SOCKET`), env-gated and unset in
  our wiring (frontend/settings/src/lib.rs:431-445).
- **User.** The binary runs as whoever launches it. Under our
  wiring that is the operator's own account via the panel guard —
  no sudo, no system unit, no setuid anywhere in the chain (§4).

## 3. The model artifact (B)

**Correction to the question's premise, at full size:** the served
Qwen3-0.6B in this stack is **not a GGUF**. The builtin recipe
(frontend/command/recipe/qwen3-0.6b.toml, the whole file is data:
name, about, one weights line) names an HF snapshot —
`Qwen/Qwen3-0.6B@c1899de289a04d12100db370d81485cdf75e47ca` — whose
weights file is `model.safetensors` (1,503,300,328 bytes, matching
the catalog pick's `needs.bytes`, frontend/recipe/catalog.json).
The recipe is one of four compiled-in builtins
(frontend/command/src/source.rs:57-63), which is why E2 never fires
for it: builtin resolution (source.rs:68-72,174) never consults the
fetched catalog.

- **Loader.** Weights load through tessera-checkpoint
  (frontend/checkpoint/src/lib.rs:1,48): safetensors is a data
  format — a JSON header plus tensor bytes — parsed as data.
  There is no code path in the format or the loader that admits
  executable content.
- **The other loaders in the same crate**, for completeness: a
  GGUF reader exists (frontend/checkpoint/src/gguf.rs:283) — the
  same shape, metadata and tensor accessors only. The PyTorch
  pickle reader is the one format whose species is dangerous in
  Python; this Rust reader's REDUCE accepts a **closed set of
  globals** (OrderedDict, Tensor rebuild, Parameter) and refuses
  everything else (frontend/checkpoint/src/pickle.rs:545-600).
  Neither loader is on the fleet's path: the served snapshot is
  safetensors.
- **Recipe-carried code.** A recipe *can* carry a wasm module of
  lowering rules (frontend/recipe/src/lib.rs:79), run by the
  `wasmi` interpreter (Cargo.lock), and a path/git recipe is
  compiled by cargo (E4). The builtin qwen3-0.6b recipe carries
  neither — its TOML above is the whole artifact. (The wasmi host
  surface itself was not line-audited this pass; it is unreachable
  from any recipe the fleet ships.)
- **Integrity of the weights fetch.** The repo is pinned by full
  commit in the recipe; the fetch resolves exactly that commit,
  accounts every file against the sizes the HF API reports for it,
  and resumes by verified byte ranges (hub.rs, `snapshot` /
  `get_range`). **No content-hash (sha256) verification of the
  downloaded files was found** — grep of frontend/recipe/src and
  frontend/checkpoint/src for sha256/digest finds only a local
  computation fingerprint (checkpoint/src/hessian.rs:322). The
  integrity posture is: pinned commit + TLS + size accounting.
  Stated plainly because it is the weakest link in this audit.

## 4. Our wiring (C)

- **Launch.** `bin/tessera-serve` starts the serve exactly as
  `setsid nohup tesserax --recipe qwen3-0.6b serve --host 127.0.0.1
  --port 0 --port-file $STATE/omarchy/tessera/port` — loopback,
  kernel-assigned port, the operator's user, output to the state
  dir's serve.log. Stop is a signal to that pid. No other verb in
  the plugin starts anything network-facing.
- **Install.** `bin/tessera-install` is the one fleet act that
  executes remote code: it runs the vendor's installer,
  `curl -LsSf https://tessera.kindlingai.dev/install | sh`, as the
  user, when the operator presses install/update. The wrapper adds
  a pidfile guard, a 600 s timeout, and before/after version reads;
  it performs **no checksum verification of its own** (the vendor
  publishes SHA256SUMS with the release; whether the installer
  script verifies against them was not audited here). Named
  plainly: this is a curl-pipe-sh trust posture, taken once per
  operator-pressed install — never automatic, never on serve start.
- **Ask paths.** Every fleet surface reaches the lane the same way:
  `POST /v1/chat/completions` (plus `/health` and `/v1/models`
  reads) to `127.0.0.1:<port>` — bin/tessera-lane:117-200,
  bin/tessera-ask (HEAD) lines 67-102, forma-chat (omarchy-forma)
  lines 967/1208, conversation-ask (omarchy-conversation)
  lines 740-742, ryd-chat (omarchy-remove-your-data) lines
  653-656. No ask path names any other host.
- **What a prompt can cause.** Text in, text out. The serve parses
  tool calls out of the model's reply and returns them **as data**
  (finish_reason `tool_calls`, frontend/serve/src/answer.rs:95,
  404-407); it executes none of them — it has no executor (§2).
  Execution exists only where an adapter chooses to act on that
  data, and the fleet's one executing adapter is the conversation
  surface's browser lane: a separate broker process
  (omarchy-conversation/bin/conversation-browser-broker:132-145)
  that **refuses a sensitive call without a one-shot approval
  token** from the operator. That gate is the adapter's, not the
  serve's — the serve cannot reach the browser, the filesystem, or
  any tool, no matter what a prompt says.
- **Model files under our wiring** come from exactly one place:
  tesserax's own E1 fetch into `~/.cache/tessera/recipes/hf/`, on
  the first serve start that finds the cache incomplete. The
  plugin never downloads weights itself.

## 5. The posture block (the fleet's copy of this audit)

`bin/tessera-probe` now carries a `posture` object in its JSON —
the machine-readable form of this document, so any surface (the
Infomarchy incorporation first) reads the standing from data, not
from prose:

- `posture.audit` / `posture.doc` — this file, SOM-DOC-11073.
- `posture.upstream` — repo + pin (v0.4.20, full commit).
- `posture.bind` — host (held equal to bin/tessera-serve's launch
  line by tests/test_posture.py), the discovered port, the
  loopback exposure statement.
- `posture.serveUser` — read live (`id -un`) at probe time.
- `posture.defaultModel` — the builtin recipe's provenance (§3).
- `posture.egress` — the three acts that can leave the box under
  fleet wiring (E1, E2, and the install act), each with its
  trigger and its fleet-default standing.
- `posture.telemetry`, `posture.toolExecution` — the §1 absence
  and the §4 line, in one string each.

## 6. Founder acceptance — see it on the box

This audit is source-graded; the box is the acceptance authority
for live behavior (H9). Two commands show the whole claim:

```bash
# The only listener tesserax holds should read 127.0.0.1:<port>:
ss -tlnp | grep tesserax

# Every established connection it holds should be loopback.
# Run during a warm serve start: expect no non-loopback peer, ever.
# (A cold start with an empty weights cache legitimately shows the
# one E1 fetch to huggingface.co, then never again.)
ss -tnp | grep tesserax
```

## Named seams

- Box-side live connections: UNVERIFIED by this audit (see §6).
- The vendor installer's internal checksum behavior: not audited
  (§4); the plugin wrapper's own posture is stated as found.
- The wasmi host-function surface: not line-audited; unreachable
  from the fleet's data-only recipes (§3).
- The serve guard's launch line is the bind's source of truth; the
  posture fixture fails if the two ever disagree.
