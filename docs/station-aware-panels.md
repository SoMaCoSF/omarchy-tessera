<!--
  Ghost Catalog
  SOM-DOC-10956-v1.0.0
  Station-aware panel management for Omarchy third-party panels:
  why FloatingWindow panels strand under Yakumy/Station, the
  binding + push model, per-station persisted state, and the
  cooperation asks. Evidence: studies/station-panels.md
  (SOM-DOC-10957), studies/infomarchy-launch.md,
  studies/imbue-panels.md (SOM-DOC-10955).
-->

# Station-aware panels

How a third-party panel should live on a desktop where
[Yakumy/Station](https://github.com/Yakumy/Station) owns the
workspace geometry — and what this plugin already does about it
(v0.10.0). Written from Station's source (v4.5.3, Apache-2.0,
© Yakumy), Infomarchy's source, and the Imbue panel studies.

## The verdict: panels are not broken, they are stationed

A Quickshell `FloatingWindow` panel is an ordinary toplevel window
living on exactly one workspace. Station never touches plugins —
it acts on workspaces and windows, and a panel is both:

1. **A station switch leaves the panel behind.** Switching
   stations batches a workspace focus for *every* output
   (StationController.qml). The panel's workspace deactivates; the
   panel stays open on the previous station, invisible.
2. **Follow-focus drags the desktop to a stranded panel.**
   Station polls focus (100 ms); if the focused output's workspace
   decodes to another station, *all* outputs switch to it.
   Focusing a panel left on station 3 teleports the desktop there.
3. **Migrations move the panel.** Mode changes, layout applies
   and monitor hotplugs journal a plan and move every eligible
   window by address (WorkspaceController.qml). Eligibility is
   just: not pinned, workspace in the map, numeric workspace name.
   A panel qualifies. The only existing exemption is a Hyprland
   pin.
4. **Workspace IDs are Station's, not Omarchy's.** Station pins
   its assignment with `hl.workspace_rule` (output *i* owns
   workspace `(s-1)·n + i + 1` for station *s*) and neuters
   Omarchy's workspace reconcile with a toggle-directory Lua file,
   so IDs do not mean what Omarchy-native tooling expects.

Separately: Station is a replacement bar. On it,
`bar.shell.serviceFor()` returns null (Station's own docs assign
that fix to Omarchy), so bar widgets that need their service show
but cannot act; panel-kind FloatingWindows are not hosted by the
bar at all.

## The Infomarchy fight is a layer fight

Infomarchy *is* the wallpaper (cloned from `omarchy.background`,
Background layer, namespace `omarchy-background`). Station claims
no background role and never writes the `current/background`
symlink — but it draws its own per-output wallpaper surfaces in
namespace `station-wallpaper` at the **Bottom layer, which sits
above Background**. So with Station in Span or Per-monitor mode,
or with any custom frame, the Infomarchy desk can be fully built
and simply painted over: a second, independent cause of "the desk
doesn't launch," indistinguishable from the chair from the
persisted `dashboardVisible: false` gate. Both also watch the same
theme symlink, so every theme change repaints both. Truces that
exist today: Infomarchy's `setWallpaperPassthrough true`, or
Station in Follow + Same with no custom frame.

```mermaid
flowchart TB
  subgraph outputs["Per output (monitor)"]
    WS["Workspace set<br/>(Station-pinned IDs)"]
    subgraph layers["Layer-shell stack"]
      BOT["Bottom layer<br/>station-wallpaper surfaces"]
      BG["Background layer<br/>Infomarchy desk + wallpaper"]
    end
    PANEL["Panel = ordinary toplevel<br/>on ONE workspace"]
  end
  ST["Station controller<br/>switch · follow-focus · migrations"]
  ST -->|focus every output| WS
  ST -->|move by address| PANEL
  WS --- PANEL
  BOT -->|paints over| BG
```

## The model: binding, push, per-station state

Modeled on Imbue's positional state and named desktops
(SOM-DOC-10955): there, a desktop is a saved layout and panels
remember where they were left. Here, **the station is the
desktop**: station + output *is* the positional state at this
scale, and window geometry stays shell-owned.

- **Binding.** A panel declares `follow` (summon onto the current
  station, always) or `fixed` (bound to a station + output, opens
  there). Follow is the right default for utility panels; fixed
  suits a panel that belongs to a workstation's purpose.
- **Push before show.** The load-bearing rule, from verdict (2):
  a panel is placed on its target station *before* it is shown,
  never summoned onto the wrong station and then dragged —
  follow-focus makes a stranded panel drag the whole desktop.
- **Push mechanics, today.** Station's IPC moves the *active*
  window: `omarchy-shell yakumy.station sendToStation N` (desktop
  follows) or `sendSilent N` (window relocates alone). A panel
  button click makes the panel the active window, which is what
  makes a panel-side push possible at all. There is no
  move-by-address verb and no event feed; Station's own bridge
  polls `status`.
- **Per-station state.** Panel choices (backend, expansion,
  machine-context) persist per station — the same discipline as
  Imbue's per-view state, with the corrupt-file rule (report +
  preserve, never silently wipe).

## What v0.10.0 ships

| Capability | State |
|---|---|
| Station discovery + decode (current station, mode, outputs) via `yakumy.station status` in the probe | shipped |
| Station line + KPI entry in the panel | shipped |
| Prev/Next station push (sendToStation, active-window semantics) | shipped, device check pending |
| Per-station persisted panel choices (`s<station>.` keys in ui-state) | shipped |
| Fixed binding (open on a bound station) | designed, not built — needs push-before-show on summon |
| Move-by-address, evacuation coverage for third-party panels, a placement lease (pinning is the only lever today, and it is a hack) | cooperation asks, upstream |

## Panel artifacts from Imbue, transferred

- **Positional state** → per-station ui-state (above).
- **Font size** → a persisted `textScale` choice is the shape;
  not built (the panel inherits shell typography today, which is
  the correct default until a panel owns long-form reading).
- **Screenshot / capture** → belongs to the harness, not the
  panel: `tessomaco` is the natural home for a capture verb
  (panel state + serve log + screenshot as one diagnostic bundle —
  the Diagnose ask output is the first piece).
- **Panel chrome** → the hex mark already carries live/busy in
  the header; gold only when serving, per the estate's colour law.

## Adjacent shelves, built in the same round

- **Secrets.** `bin/tessera-env`: values live only in
  `~/.local/state/omarchy/tessera/.env` (mode 600), set from a
  terminal with hidden input, never printed, never in the repo or
  the memory log; presence (name + SET/unset) is all the panel
  side can ever see. No consumer needs a secret yet — the shelf
  exists so the first one (a remote endpoint token, a hosted MCP
  credential) does not invent its own storage. This is Imbue's
  conducted-load KEYS discipline at harness scale.
- **Typed decisions.** The panel's Auto choices follow the Jev
  pattern (the estate's typed-choice work with jevie.ai):
  a decision is a typed question with a small fact set, answered
  by a replaceable backend, with the reason printed beside the
  control. Local deterministic rules are the System One backend —
  no model call for a question arithmetic answers; the interface
  is shaped so a learned classifier can take the seat later
  without the panel changing.
