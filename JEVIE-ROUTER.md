<!-- SOM-DOC-11030-v1.0.0 | Ghost Catalog | Tessera × Jevie: the router layer (design) | SoMaCoSF -->

# Tessera × Jevie — the router layer (design)

DESIGN ONLY — no code in any tree. Founder direction,
2026-12-02 17:31 PT: "jevie could be used as a plugin router
decision/action for tessera itself — if we extend tessera with
jevie." This record specifies that extension: §9 of the chat
contract (SOM-DOC-11029) defined the decision seam per
surface; this is its **hub instance** — the classes that get
decided in the Tessera ask path itself, where every fleet
caller converges on one server, and the binding from a
decision to the action it executes.

## 0 · Placement, stated on the face

**The router lives in our caller layer** — inside the plugin
bins that already call the server (`bin/conversation-ask`,
`bin/tessera-ask`, `bin/ryd-chat`, `bin/forma-chat`) — **not
inside tesserax**. Three reasons, in order of weight:

1. Tesserax is an upstream binary we install but do not
   modify. The install path runs the official installer
   (UPDATE.md, SOM-DOC-11004); the plugin's whole posture is
   caller-side, and every upstream bump (0.4.15 → 0.4.20 at
   audit time) would silently carry or break an in-binary
   router.
2. A decision made inside the server is invisible to our
   threads. The fleet's audit lives in the §4 thread files
   and the imbuuid-mem pull; a router decision that cannot
   land there as a §9.2 receipt does not exist for the
   record.
3. The decisions are about OUR surfaces — which adapter,
   which thread, which host verb. The server knows none of
   those nouns.

The router is **not a process**: no new server, no daemon, no
queue. It is a call discipline inside turn assembly — before
an ask is posted, the registered hub classes are decided in
a fixed order; the decisions bind that ask's assembly, and
where a class maps to an action, the action executes through
the host's own bins (§3).

**A named seam this design does not use.** Tesserax exposes
`POST /v1/systemone`, its own typed-decision endpoint
(FEATURE-MAP §2: validation shape EXERCISED — an empty body
answers 422 "state: required"; semantics READ-IN-SOURCE
only; the map's own verdict: "no plugin surface proposed
until its request/response contract is read in full"). This
design does not build on it. If that contract is ever read
in full, `/v1/systemone` becomes a candidate `typed` decider
registered behind `bin/jevie-decide` — a backend
registration change under §9.3, not a router change. That
indifference is the plug-module ruling working as intended.

```mermaid
flowchart LR
  ASK["Ask arrives at a caller<br/>conversation-ask · tessera-ask · ryd-chat · forma-chat"] --> RT{"Router<br/>hub classes, fixed order"}
  RT -->|"serve-pick"| ASM["Turn assembly<br/>adapter block · context compose · history"]
  RT -->|"surface-route (§6a hub only)"| ASM
  ASM -->|"port file → GET /v1/models<br/>POST /v1/chat/completions"| SRV["tesserax server<br/>127.0.0.1 — upstream, unmodified"]
  SRV -->|"reply"| MAP{"Action map<br/>reply candidate → proposal kind"}
  MAP -->|"proposal (§3 shape)"| TAP["HUMAN TAP"]
  TAP -->|"host's own runVerb"| ACT["Bound action<br/>exit + verdict lines"]
  ACT --> NOTE["System note → thread"]
  RT -.->|"one receipt per decision"| REC["Decision record<br/>kind note · body.decision (+ body.action)"]
  MAP -.-> REC
  NOTE -.-> REC
```

## 1 · The hub, as the call paths stand today

Every fleet ask already converges on the §5 serving
contract: port file in the tessera state dir → model from
`GET /v1/models` (never invented) → `POST
/v1/chat/completions`. The callers, read at source
2026-12-02:

| Caller | Surface | What it assembles today |
|---|---|---|
| `bin/conversation-ask` | conversation (standalone panel) | mem-context block (budget owned by the mem panel's settings) + optional machine line + thread history (depth = panel setting) |
| `bin/tessera-ask` | tessera (control panel, one-shot) | prompt only; model from `/v1/models`; max_tokens 2048 hardcoded |
| `bin/ryd-chat` (+ `bin/ryd-chat-context`) | ryd | mode `ask`: system prompt + probe counts + the message, no history ever; mode `drive`: recap + thread; one typed engine-command proposal per drive reply, host-validated |
| `bin/forma-chat` | forma | closed-list adapter block (engine standing, current script, last 3 run receipts as verdict lines); fenced proposal blocks → pipe-script / run / geometry |

The hub is the assembly point inside each caller. The
router names the choices that point already makes
implicitly, and makes them typed, receipted, and — for two
of them — backend-decidable.

## 2 · The decision/action classes

Each class: closed option set, decider chain (§9.1.1
vocabulary), safeDefault, the bound action the choice
executes, the cost, and the failure a bad decision makes —
the failure the receipt exists to make auditable.

### 2.1 `surface-route` (hub form) — KEEP, dormant until §6a

§9.4 worked this class on the conversation panel. The hub
form is the same class with the fleet-wide option set: an
ask arriving at a shared entry is served under which
registered surface's adapter.

- **Options:** the registered surfaces discovered per §6a
  (`conversation` / `ryd` / `forma` / …, one gloss line
  each), plus the hub caller's own surface.
- **Chain:** rule (explicit address, persisted selector) →
  typed (`bin/jevie-decide` over the message digest; the
  message text is the scored item, so this class registers
  only on surfaces whose content is the operator's own
  chat, per §9.1.1) → human (selector pick/override).
- **safeDefault:** the hub caller's own surface.
- **Bound action:** assembly delegation — run the chosen
  surface's adapter verb, extract its proposals per its
  registered encoding, write the exchange into THAT
  surface's thread (§6a step 3). No other action.
- **Cost:** rule free; typed one Jev call, cached by the
  §9.2 key (a repeated message re-decides nothing).
- **Bad decision:** the ask is assembled under the wrong
  surface. The dangerous direction — general context
  riding into a restrictive surface — is impossible by
  construction: the chosen surface's adapter is the only
  context source (§2, §3 standing law 3). What remains is
  the recoverable direction (a restrictive adapter governs
  a general ask: less context, visibly), and the receipt —
  class, message digest, choice, backend — is what makes a
  misroute findable after the fact.
- **Standing:** at a surface's own embed (b) the surface is
  known by construction and this class does not exist. It
  lives only where one caller serves several surfaces, and
  is dormant until §6a conformance is built. Registering
  the class now costs nothing; wiring it is slice 4 (§5).

### 2.2 `serve-pick` — KEEP, narrowed to what exists

The brief's candidate was "which loaded model/task serves
a request." Graded against the call paths, the multi-model
form does not exist yet: the guard starts one process with
no `--task` (default generate); `--also` multi-model
serving is READ-IN-SOURCE in FEATURE-MAP §5a with the map's
own verdict "record, do not build yet." What exists today,
and fails today, is narrower: **can this endpoint serve
this request type at all.** `/v1/embeddings` on a
generate-only model refuses honestly ("the model does not
embed text", EXERCISED, FEATURE-MAP §2);
`/v1/images/generations` likewise ("the model does not
paint pictures", EXERCISED). A caller learns this only by
sending a doomed request.

- **Options:** per request type (chat / embed / image):
  `serve-here` / `refuse-with-route`.
- **Chain:** rule only — decided from the `/v1/models`
  card + the served recipe/task, both of which the probe
  already reads. No backend, no model: a typed call to
  decide a fact the probe holds would be System Two paying
  for a GET.
- **safeDefault:** `refuse-with-route` — the refusal names
  the route that fixes it (the Tessera panel's serve-task
  picker, when that panel control lands per FEATURE-MAP
  §5a), under §3 standing law 4's honest-error discipline.
- **Bound action:** proceed with the POST, or short-circuit
  before it with the refusal as the caller's error event.
- **Cost:** zero. A local read already made.
- **Bad decision:** a doomed request sent (today's failure:
  a wasted round trip and an error in the wrong voice), or
  a servable request refused (checkable from the receipt
  against the probe's models card, which is itself
  receipted state).
- **Future option set, named not designed:** when a second
  `--task embed` instance exists (the LEANN design,
  SOM-DOC-11021, recommends exactly that serve shape for
  the embed lane, if it ever lands) or `--also` is
  exercised, options become (port, model) pairs — all
  loopback, all from probe reads. Routing over an unread
  path is how routers lie; this class widens when the
  paths are exercised, not before.

### 2.3 `action-map` — KEEP; the router's sharpest class

A drive-mode reply contains candidate action text. Which
host verb class may it run under? Today each surface
hand-codes this: RYD takes the first command-shaped line
into `{kind: "engine-command", runVerb: "ryd-chat run",
runnable}` behind a validator (no shell metacharacters,
shlex-clean, python3 invoking the installed engine's
`ryd.py`, `--workspace` naming the plugin's workspace);
forma parses fenced blocks into its three kinds. The class
generalizes the classification step those extractors
perform, so it is decided — and receipted — once, in the
open.

- **Options:** the host's registered proposal kinds
  (§1 `proposalKinds`) + `none` (the text stays prose).
- **Chain:** rule (the host's declared extraction +
  kind→risk map — §9.1's `proposal-risk` rule step) → typed
  (candidates the extractor leaves unmapped only) →
  human (the tap is the final decider for anything
  runnable; a mapped proposal the person does not tap does
  not run).
- **safeDefault:** `none`. Unmapped text stays prose;
  prose is always safe.
- **Bound action:** NONE directly. The class produces a §3
  proposal; execution is the human tap on the host's own
  runVerb, exactly as today. Three construction rules:
  (1) `destructive` is never in the set a decision may map
  a candidate TO for execution — no instance declares a
  destructive kind today, and the map cannot invent one;
  (2) §9.1 monotonicity rides — a decider may raise a
  proposal's risk class, never lower it below the host's
  declared class; (3) the host validator gates runnability
  AFTER mapping, as `ryd-chat`'s does today. The map
  proposes, the validator disposes, the human taps.
- **Cost:** rule covers both built instances today (their
  extractors are deterministic); typed is one Jev call
  over candidate text + kind descriptions, only for
  unmapped candidates, cached. On RYD the typed step sees
  proposal text only — model output, never the person's
  messages — so RYD's adapter law is not crossed (§4).
- **Bad decision:** two directions, asymmetric. A command
  rendered as prose is a lost action — visible,
  recoverable, cheap. Prose rendered as a runnable
  proposal is the dangerous direction; it is contained by
  construction (validator + tap stand between the map and
  any effect), and the decision receipt + the proposal's
  own thread state (offered / applied / ran + exit, §3)
  make the pair auditable end to end.
- **Second instance, named:** the tessera surface itself
  (§7 of the contract: adapter = probe state + machine
  line; proposal kinds server start/stop (`act`), install
  refresh (`act`)). If the Tessera panel gains the chat
  call, action-map is the class that classifies its
  lifecycle proposals — the highest-stakes `act` in the
  fleet, because serve-stop kills the endpoint every other
  surface is talking through. The discipline is unchanged
  (map → tap → `bin/tessera-serve`), and a stop decided
  while threads are live is precisely the case the receipt
  pair exists to make auditable.

### 2.4 `context-compose` — KEEP (the brief's context budget)

Turn assembly stacks, in order: surface system prompt,
adapter block (§2), the mem-context block (conversation
surface; budget owned by the mem panel's settings —
contextBudget 4000 chars / contextTopK 5, SOM-DOC-11009),
the machine line, thread history (depth a panel setting,
default 8), the message. Each block's owner decided its
own size; nobody decides the total. When §6a lands, one
ask can carry claims from two surfaces at once. Today the
overflow decision is implicit truncation order inside each
bin. This class makes it a decision.

- **Options:** per candidate block: `include` / `exclude`
  (§9.1's `context-include`, hub form).
- **Chain:** rule (a precedence declared per surface: the
  routed surface's adapter block outranks the hub's
  mem-context block, which outranks history depth — history
  is the only elastic block and truncates first) → typed
  (ranking WITHIN the mem block only: which records make
  topK when more match than fit — retrieval ranking, bound
  by SOM-DOC-11021's law: ranking may reorder the governed
  set, never widen it) → human (the panel settings ARE the
  human decider: budgets and depth are panel controls,
  receipted when changed, per §9.1.1).
- **safeDefault:** adapter-only — the surface's own context
  always rides; everything else is garnish.
- **Bound action:** assembly itself — the blocks the POST
  carries. No verb runs.
- **Cost:** rule free; typed only when the mem block
  overflows its budget, and that step is gated on the
  LEANN lane's standing founder hold (SOM-DOC-11021) —
  until then overflow is rule-truncated and the truncation
  is receipted.
- **Bad decision:** the model answers without the
  surface's receipts, or a restrictive surface's block is
  crowded out by fleet memory. The second is prevented by
  precedence (a routed surface's adapter block is never
  the truncation victim). The first is answerable from the
  thread: conversation-ask already names included/absent
  context in its meta event, and this class's receipt
  names blocks in/out + the budget figures — "why didn't
  it know X" becomes a query, not an argument.

### 2.5 Found in the call paths, graded and cut

- **`serve-state` (is the server up) — CUT.** A fact, not
  a choice. The probe reads health/version/models;
  server-down behavior is already specified (§3 standing
  law 4: one honest error naming the Tessera panel).
  Deciding a fact with a backend is the spending
  discipline inverted. Recorded as cut so it is not
  re-proposed as a class.
- **`mode-pick` at the hub — NOT A HUB CLASS.** RYD's
  ask/drive is decided on the RYD surface, human-first
  (§9.1's `ryd-ask-drive` row), because drive widens
  context over the person's own data. The hub must not
  re-decide it downstream (§4, tightening 1). No new class;
  the hub inherits the surface's decision as a rule input.
- **`reply-route` (which thread a reply lands in) — CUT.**
  Determined by the surface-route choice + §4 persistence:
  the thread key is `body.surface` of the deciding
  surface. A separate class would double-decide one fact.
- **`token-budget` (max tokens per ask) — CUT.** Already a
  human decision under panel law (conversation panel
  setting, default 8192; tessera-ask's hardcoded 2048 is a
  known wart of the one-shot path, fixed by editing the
  bin, not by a decider). A typed decider picking
  generation budgets spends money to prevent no named
  failure.

## 3 · Decision → action binding

Decisions that bind actions do so through an **action
table**, registered per surface as an optional
`actionTable` field beside `decisionClasses` in
`chat-surface.json`:

```json
"actionTable": [
  { "class": "action-map", "choice": "engine-command",
    "action": { "verb": "ryd-chat run",
                "args": { "record": "<proposal record id>" } },
    "gate": "tap", "receipt": "required" },
  { "class": "serve-pick", "choice": "refuse-with-route",
    "action": { "verb": null },
    "gate": "none", "receipt": "required" }
]
```

Fields: `class` + `choice` (the row's key — a choice with
no row binds no action), `action.verb` (a bin of the HOST
plugin, or null for assembly-internal actions like
serve-pick's short-circuit), `action.args` (a template over
named values from the decision/proposal, never a string
smeared through a shell), `gate` (`none` / `tap` /
`panel-setting`), `receipt` (required for every row; the
field exists so a future row must say so out loud).

Binding rules:

1. **Actions execute only through the host's own bins.**
   The §3 runVerb discipline, generalized: an action row
   never names a shell, a path outside the host plugin, or
   another plugin's verb. Cross-plugin effects travel as
   §6a delegation — the target surface's own adapter and
   runVerb do the work on their side.
2. **The router executes nothing.** It returns
   `{choice, action?}` to the caller bin; host code runs
   its own verb. There is no process in this design with
   the power to run things on a decision's say-so.
3. **apply ≠ run.** Where an action both prepares and
   executes (forma: apply a pipe-script, then run eval), a
   decision may bind the apply; the run stays a second,
   deliberate tap. A proposal that already ran refuses a
   second run (the §3 state machine).
4. **The receipt pair.** One record per decision+action:
   §9.2's decision record, extended with `body.action`:

```json
"action": { "verb": "ryd-chat run",
            "argsDigest": "sha256:<digest of the resolved args>",
            "gate": "tap",
            "exit": null,
            "ranFor": "<proposal record id>" }
```

   `exit` is null while the action is gated on a tap that
   has not happened. The tap's completion appends the §4
   system note as it does today (kind note, exit + verdict
   lines), linked by `ranFor` — the audit chain is decision
   record → (tap) → note record, joinable by id, readable
   by the same provenance pull as §9.2's receipts
   (`kind = note ∧ body.decision present ∧ body.surface =
   X`), with `body.action` present on exactly the decisions
   that bound one.
5. **Failure is a fact, not a retry.** An action verb
   exiting non-zero lands in the note, verbatim in
   substance. The router does not re-decide on an action's
   failure, and a failed action never silently re-maps to
   another choice.

## 4 · Composition with §9

**Carries unchanged:**

- Closed world: an unregistered choice from a backend is
  a backend failure; the fallback law runs (§9.1.1).
- Next-decider fallback, never silently to the chat model;
  safeDefault on exhaustion; exactly one receipt per
  decision naming the decider that actually decided.
- The cache key: `sha256(class ‖ sorted option pairs ‖
  contextDigest ‖ backend id)`; a hit returns the
  receipted decision with no new call and no duplicate
  record.
- Adapter law caps what crosses to a backend. At the hub
  this bites concretely: an ask routed INTO ryd may not
  carry the operator's message text to a cloud typed
  backend for any downstream class — ryd's classes
  register local deciders (rule / model / human), and
  action-map's typed step on ryd sees proposal text only
  (§2.3). A restrictive surface's law is not diluted by
  passing through the hub.
- §9.5's three NOTs: not a merge (the router is a call
  discipline in our bins; Jevie stays a backend behind a
  verb); not a veto (decisions route and map; humans
  approve; destructive is unmappable by construction); not
  a second model in the prose path (backends return
  choices, never words for the reply).

**Tightens at the hub:**

1. **A hub decision binds downstream.** surface-route and
   serve-pick, once decided for an ask, are final for that
   ask. Downstream surfaces receive the choice as a rule
   input, not a fresh question — no surface re-runs
   surface-route over an ask that arrives already routed,
   and no caller re-picks a serve target the hub refused.
2. **A surface may narrow, never widen.** Inside a hub
   decision, a surface's own chain may add constraints
   (ryd's adapter law narrows context further; forma's
   validator refuses a mapped proposal) but may never
   override a hub choice into a wider one: a surface
   cannot un-route itself, cannot raise its context past
   the hub's compose decision, cannot lower a risk class
   the action map raised.
3. **One receipt, written by the decider.** The deciding
   caller writes the decision record into ITS surface's
   thread. Downstream surfaces reference it by id in their
   notes instead of writing duplicates — the pull stays
   exact, and "who decided this" has one answer.
4. **One deciding home per class per ask path.** Hub
   classes register in the hub caller's registration;
   a surface's registration lists only its local classes.
   Two registries, no overlap. A class found in both is a
   registration error, refused at read time, not resolved
   by precedence.

## 5 · Build order

Sized honestly; §9.6's piece sizes carry. The order is
dependency + risk: the class whose caller is built and
device-installed, and whose bad decisions have teeth, goes
first.

| Slice | Content | Size | Proves |
|---|---|---|---|
| 1 | `bin/jevie-decide` (§9.3 contract) + `action-map` wired into `bin/ryd-chat`: the existing extractor becomes the rule decider and receipts its mappings; candidates it leaves unmapped go to the typed step (proposal text only, §2.3); bound actions run through the existing `ryd-chat run` + validator unchanged | jevie-decide SMALL–MEDIUM (~150–250); ryd wiring SMALL (~100–150) + tests SMALL | the full loop on device: decide → receipt in the thread → proposal → tap → host verb → note, joinable by id. Needs no §6a, no new UI, no server change |
| 2 | `serve-pick` (rule step) in the shared serving path both ask bins use; refusal-with-route as the callers' error event | SMALL (~60–100 + tests) | the doomed-request failure dies fleet-wide; refusals receipted against the probe's models card |
| 3 | `context-compose` rule step at the conversation hub: declared precedence + receipted truncation. The typed ranking step stays gated on the LEANN founder hold (SOM-DOC-11021) | SMALL (~80–120 + tests) | "why didn't it know X" becomes a thread query |
| 4 | `surface-route` hub form, riding §6a conformance (MEDIUM, ~250–400, already sized in §6a); the decide wiring on top is SMALL per §9.6 | SMALL on a MEDIUM predecessor | one chat speaking into every surface, routed by typed decision with the selector as the human decider of record |

**What this does not need:** no tesserax change (placement,
§0); no new server or process; no Jevie internals (the wrap
behind `bin/jevie-decide` is the founder's build; the
contract is ours, §9.3); no `/v1/systemone` (unread
contract, §0); no panel UI beyond what exists — receipts
are thread notes, and whether they surface in a panel is
founder decision 4 (§6), carried from §9.6.

## 6 · Open founder decisions

1. **First class.** `action-map` in ryd-chat as slice 1
   names it, or `surface-route` first (pulls the §6a
   MEDIUM forward), or `serve-pick` first (smallest,
   rule-only — proves receipts and the refusal route, but
   no backend call).
2. **`model` in a hub chain** (§9.6 decision 3, now with
   hub stakes). §9.1.1 allows a class to register the
   local model as a decider. At the hub the stake is
   higher: a model-decided route binds every downstream
   surface for that ask (§4, tightening 1) — the one place
   a prose model would steer other surfaces' context. The
   founder may rule hub chains to rule + typed + human
   only. No class in §2 currently registers `model`; the
   question is whether any ever may at the hub.
3. **The wrap's home.** SoMaCoSF/omarchy-jevie (the
   per-plugin pattern, SOM-DOC-11024) vs the
   legacy-typesafe connector's tree (§9.6 decision 2,
   unchanged). The router is indifferent: `bin/jevie-decide`
   is found by registration either way; the connector keeps
   the credential either way.
4. **Receipt visibility** (§9.6 decision 4, carried). At
   the hub it matters more — a misrouted ask is only
   debuggable if the route receipt is findable — but
   log-only still suffices for v1, since the provenance
   pull reads the same records either way.

## 7 · Grades and honest remainders

- DESIGN ONLY. Nothing in §2 is built; the classes are
  graded against call paths read at source on 2026-12-02
  (`bin/conversation-ask`, `bin/tessera-ask`, `bin/ryd-chat`,
  `bin/forma-chat`) and FEATURE-MAP grades as cited.
- Grades inherited, not upgraded: `--also` and `--task`
  are READ-IN-SOURCE (FEATURE-MAP §5a); the embeddings /
  images refusal shapes are EXERCISED (§2 of the map);
  `/v1/systemone` is EXERCISED as a validation shape and
  READ-IN-SOURCE as semantics — named as a seam in §0 of
  this record, designed against nowhere.
- serve-pick's multi-model option set (§2.2) is a named
  future shape, not a mechanism. It widens when the paths
  are exercised.
- The tessera-surface instance of action-map (§2.3) waits
  on the tessera surface gaining the chat call at all
  (contract §7, SMALL–MEDIUM, not built). It is specified
  here so that when it is built, its lifecycle proposals
  are born under this discipline rather than retrofitted.
