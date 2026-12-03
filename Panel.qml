import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons

// somacomarchy.tessera panel: the working surface of the bridge.
//
// Summoned via `omarchy-shell shell summon somacomarchy.tessera` (or a
// click on the bar widget, which toggles it). The shell contract, read
// from the shell source (shell.qml's panel Loader + the first-party
// dev-gallery panel): a panel entry point is an Item exposing
// open(payloadJson) and close(), and the Item must own its own
// FloatingWindow — the host Loader parents the Item to no visual
// surface, so a panel that only toggles its own `visible` renders
// nowhere. open() shows the window, close() hides it, and a
// user-initiated window close is reported back through the injected
// `shell` facade so the host's open-state stays consistent.
// The payload may carry {"recipe": "<name>"} to preselect the recipe.
//
// Everything shown is probe output (bin/tessera-probe). Actions run the
// plugin's own scripts: bin/tessera-serve start/stop for the server
// lifecycle, bin/tessera-ask for one question to the loaded model over
// POST /v1/chat/completions. Nothing here fakes a state: when tesserax
// is absent the panel says so and the buttons journal a no-op.
Item {
  id: root

  property var settings: ({})

  // Host-injected by the panel Loader (shell.pluginShellFor facade):
  // summon/hide/toggle scoped to this plugin. Null until injected.
  property var shell: null
  property bool closingFromHost: false

  readonly property bool opened: window.visible
  property string recipe: settings && settings.recipe
    ? String(settings.recipe) : "qwen3-0.6b"
  property string reply: ""
  property string notice: ""

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    return url.replace(/^file:\/\//, "")
  }
  readonly property string servePath: pluginDir + "bin/tessera-serve"
  readonly property string askPath: pluginDir + "bin/tessera-ask"
  readonly property string dashboardPath: pluginDir + "bin/tessera-dashboard"
  readonly property string installPath: pluginDir + "bin/tessera-install"
  readonly property string depsPath: pluginDir + "bin/tessera-deps"
  readonly property string infomarchyInstallPath: pluginDir + "bin/infomarchy-install"
  readonly property string infomarchyOpenPath: pluginDir + "bin/infomarchy-open"

  // Backend for the next Start: "auto" | "gpu" | "cpu". Passed to
  // tessera-serve, which maps cpu -> TESSERA_BACKEND=host (Tessera's
  // own settings knob). GPU and auto are the same path today.
  property string backend: "auto"

  readonly property string updateCheckPath: pluginDir + "bin/tessera-update-check"
  readonly property string pluginUpdatePath: pluginDir + "bin/plugin-update"
  readonly property string tessomacoPath: pluginDir + "bin/tessomaco"

  // Last update-check result (bin/tessera-update-check JSON) or null.
  // The check is contract-typed (SOM-DOC-11016): each component
  // carries state current|available|ahead|unknown plus a reason
  // when unknown; the readout and the Update controls key off it.
  property var updateInfo: null
  property bool updateChecked: false
  // The apply verb's verdict line ("verdict: ..."), shown verbatim
  // in the Updates group after an update runs.
  property string updateVerdict: ""

  // Ask option: prepend the panel's own machine readings to the
  // prompt, so the model answers about THIS box instead of inventing
  // one (the founder's first Ask was "evaluate the hardware you are
  // on", which a bare prompt cannot answer truthfully).
  property bool attachMachine: false

  // Expanded window (the Imbue lesson: a conversation surface must
  // be able to go big). Toggled from the header; the FloatingWindow
  // resizes around the same content.
  property bool expanded: false

  // Memory search query (Everything Search, at harness scale: the
  // records and the serve log, nothing else pretended).
  property string memQuery: ""
  property string memScope: "all"
  readonly property var memSearchResult: probe.search(root.memQuery, root.memScope)

  // Conversation fidelity (Imbue's agent chat pane): the question
  // lands in the thread the moment it is asked, with a pending slot
  // — never "asked, heard nothing" again.
  property var pendingAsk: null
  property int askElapsed: 0
  readonly property var threadModel: {
    var m = probe.convoEntries.slice()
    if (pendingAsk) m.push({ prompt: pendingAsk.prompt, reply: "",
                             pending: true, ts: "", model: "" })
    return m
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.pendingAsk !== null
    onTriggered: root.askElapsed = root.askElapsed + 1
  }

  // Persisted panel choices (probe ui block, written by
  // bin/tessera-ui-state): applied on the first status, and again
  // when the station changes — choices are remembered PER STATION
  // when Station is present (keys "s<station>.<name>"), globally
  // otherwise (docs/station-aware-panels.md, SOM-DOC-10956).
  property bool uiLoaded: false
  property int uiStationApplied: -1
  readonly property string uiStatePath: pluginDir + "bin/tessera-ui-state"

  // Serve settings (v0.13.0): the panel edits through
  // bin/tessera-settings — the plugin's own state route for
  // the serve's launch inputs (ui-state.json, global keys:
  // the serve is one per box, never station-prefixed).
  // settingsNotice carries the verb's verdict verbatim,
  // refusals included.
  readonly property string settingsPath: pluginDir + "bin/tessera-settings"
  property string settingsNotice: ""
  property bool pendingRestart: false
  property string lastLifecycleVerb: ""

  function settingsInGroup(g) {
    var out = []
    var list = probe.settingsList
    for (var i = 0; i < list.length; i++)
      if (list[i].group === g) out.push(list[i])
    return out
  }

  function setSetting(key, value) {
    if (settingsProcess.running) return
    root.settingsNotice = ""
    settingsProcess.command = [settingsPath, "set", key,
      String(value), "--recipe", root.recipe]
    settingsProcess.running = true
  }

  function unsetSetting(key) {
    if (settingsProcess.running) return
    root.settingsNotice = ""
    settingsProcess.command = [settingsPath, "unset", key]
    settingsProcess.running = true
  }

  // Restart-to-apply, through the existing lifecycle verbs
  // only: stop now, and the lifecycle finisher starts the
  // serve again (pendingRestart). No new lifecycle machinery.
  function restartServe() {
    if (lifecycleProcess.running) return
    root.pendingRestart = true
    root.stopServer()
  }

  function applyUiState() {
    if (!probe.status) return
    var cur = probe.stationInfo ? probe.stationCurrent : 0
    if (uiLoaded && uiStationApplied === cur) return
    uiLoaded = true
    uiStationApplied = cur
    var ui = probe.uiState
    var pre = cur > 0 ? "s" + cur + "." : ""
    function pick(k) { return ui[pre + k] !== undefined ? ui[pre + k] : ui[k] }
    var b = pick("backend")
    if (b) root.backend = String(b)
    var ex = pick("expanded")
    if (ex !== undefined) root.expanded = !!ex
    var am = pick("attachMachine")
    if (am !== undefined) root.attachMachine = !!am
  }

  function saveUi(key, value) {
    var k = key
    if (probe.stationInfo && probe.stationCurrent > 0)
      k = "s" + probe.stationCurrent + "." + key
    uiStateProcess.command = [uiStatePath, "set", k, String(value)]
    uiStateProcess.running = true
  }

  // Push this panel's window to another station, through Station's
  // own IPC: sendToStation moves the ACTIVE window and the desktop
  // follows. Clicking the button focuses this panel first, which
  // is what makes the panel the active window. Push-before-show is
  // the design rule (a panel stranded on another station drags the
  // whole desktop to it via Station's follow-focus).
  function pushPanel(n) {
    if (stationProcess.running) return
    root.notice = "pushing the panel to station " + n + "…"
    stationProcess.command = ["omarchy-shell", "yakumy.station",
                              "sendToStation", String(n)]
    stationProcess.running = true
  }

  Connections {
    target: probe
    function onStatusChanged() { root.applyUiState() }
  }

  function open(payloadJson) {
    if (payloadJson) {
      try {
        var payload = JSON.parse(String(payloadJson))
        if (payload && payload.recipe) root.recipe = String(payload.recipe)
      } catch (e) {
        // A bad payload never blocks the panel.
      }
    }
    window.visible = true
    probe.refresh()
    // Focus discipline (fork study): a declared target takes focus
    // on open, deferred a tick so the window is ready — the prompt
    // when serving, so summon-then-type just works.
    Qt.callLater(function () {
      if (probe.state === "serving") promptField.forceActiveFocus()
    })
  }

  // Host-initiated close (`shell hide`): flip visibility without
  // notifying the host back — it already knows.
  function close() {
    closingFromHost = true
    window.visible = false
    closingFromHost = false
  }

  // User-initiated close (window chrome / Esc): tell the shell so its
  // open-state map stays consistent and the next toggle summons again.
  function requestClose() {
    if (shell && typeof shell.hide === "function") shell.hide("somacomarchy.tessera")
    else window.visible = false
  }

  Probe {
    id: probe
    recipe: root.recipe
    intervalSec: 10
  }

  // Opening the panel runs one talk check, so the lane
  // verdict the header carries is fresh from the operator's
  // own act (the check is a real model generation; it never
  // rides the probe's poll timer).
  Component.onCompleted: probe.runLaneCheck()

  Process {
    id: lifecycleProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
        probe.refresh()
        // A serve start/stop changes what the lane can do:
        // re-run the talk check so the verdict follows the
        // lifecycle instead of predating it.
        probe.runLaneCheck()
        // The settings surface's restart offer lands here:
        // a stop asked for by Restart serve to apply chains
        // straight into a start with the stored settings.
        if (root.pendingRestart
            && root.lastLifecycleVerb === "stop") {
          root.pendingRestart = false
          root.startServer()
        }
      }
    }
  }

  Process {
    id: settingsProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        var out = null
        try { out = JSON.parse(String(text || "").trim()) }
        catch (e) {}
        if (out && out.ok) {
          root.settingsNotice = out.value === null
            || out.value === undefined
            ? "cleared — the serve's own default governs again; applies at the next serve start"
            : "saved — applies at the next serve start"
          probe.refresh()
        } else if (out && out.error) {
          // The verb's refusal, verbatim: the bound it names
          // is the lesson (the floor, the model's native max).
          root.settingsNotice = String(out.error)
        } else {
          root.settingsNotice = "the settings verb did not answer: "
            + String(text || "").trim()
        }
      }
    }
  }

  Process {
    id: installProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
        probe.refresh()
      }
    }
  }

  Process {
    id: askProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        var out = String(text || "").trim()
        root.pendingAsk = null
        if (out.indexOf("tessera-ask:") === 0) {
          // A verdict, not a reply: it belongs on the status line,
          // not in the thread.
          root.reply = out
        } else {
          // The reply stays on the status line AND threads into
          // the Conversation view via the memory log. Earlier the
          // line was cleared on refresh — if the log write or the
          // thread read hiccuped, a good reply vanished without a
          // trace. Belt and braces: it cannot disappear now.
          root.reply = out
          probe.refresh()
        }
      }
    }
  }

  Process {
    id: depsProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
        probe.refresh()
      }
    }
  }

  Process {
    id: updateCheckProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.updateChecked = true
        try { root.updateInfo = JSON.parse(String(text || "")) }
        catch (e) { root.updateInfo = null }
      }
    }
  }

  Process {
    id: pluginUpdateProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        var out = String(text || "").trim()
        root.notice = out
        // The contract verdict is the apply verb's last line
        // ("verdict: ..."); surface it in the Updates group.
        var lines = out.split("\n")
        for (var i = lines.length - 1; i >= 0; i--) {
          if (lines[i].indexOf("verdict:") === 0) {
            root.updateVerdict = lines[i]
            break
          }
        }
        root.updateChecked = false
        root.updateInfo = null
        probe.refresh()
      }
    }
  }

  Process {
    id: infomarchyInstallProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
        probe.refresh()
      }
    }
  }

  Process {
    id: infomarchyOpenProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
        probe.refresh()
      }
    }
  }

  Process {
    id: tessomacoProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
      }
    }
  }

  Process {
    id: uiStateProcess
    running: false
  }

  Process {
    id: doctorProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.reply = String(text || "").trim()
      }
    }
  }

  Process {
    id: stationProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        var out = String(text || "").trim()
        if (out !== "") root.notice = out
        probe.refresh()
      }
    }
  }

  function installCuda() {
    if (depsProcess.running) return
    root.notice = "opening a terminal for the CUDA toolkit install…"
    depsProcess.command = [depsPath, "cuda"]
    depsProcess.running = true
  }

  function installBun() {
    if (depsProcess.running) return
    root.notice = "opening a terminal for the bun install…"
    depsProcess.command = [depsPath, "bun"]
    depsProcess.running = true
  }

  function installInfomarchy() {
    if (infomarchyInstallProcess.running) return
    root.notice = "installing Infomarchy — cloning the plugin…"
    infomarchyInstallProcess.command = [infomarchyInstallPath]
    infomarchyInstallProcess.running = true
  }

  function openInfomarchy() {
    // Routed through bin/infomarchy-open (SOM-DOC-11006): the bare
    // execDetached toggle gave no feedback and no liveness check, so
    // every silent desk gate looked the same from the chair — nothing
    // happened, nothing said why. The wrapper checks installed /
    // enabled, fires the same toggle, verifies the overlay surface
    // mapped, and its one line lands in root.notice.
    if (infomarchyOpenProcess.running) return
    root.notice = "opening the Infomarchy desk…"
    infomarchyOpenProcess.command = [infomarchyOpenPath]
    infomarchyOpenProcess.running = true
  }

  function openDashboard() {
    // tessera-dashboard open starts its localhost server if needed
    // and hands the page to the browser; detached, never blocking.
    Quickshell.execDetached([dashboardPath, "open"])
    root.notice = "performance dashboard opening at http://127.0.0.1:8787/"
  }

  function startServer() {
    if (lifecycleProcess.running) return
    root.lastLifecycleVerb = "start"
    lifecycleProcess.command = [servePath, "start", root.recipe, root.backend]
    lifecycleProcess.running = true
  }

  function stopServer() {
    if (lifecycleProcess.running) return
    root.lastLifecycleVerb = "stop"
    lifecycleProcess.command = [servePath, "stop"]
    lifecycleProcess.running = true
  }

  function installOrUpdate() {
    if (installProcess.running) return
    root.notice = probe.state === "missing"
      ? "installing tesserax — this downloads the current release…"
      : "updating tesserax — re-running the official installer…"
    installProcess.command = [installPath]
    installProcess.running = true
  }

  function ask() {
    var prompt = promptField.text.trim()
    if (prompt === "" || askProcess.running) return
    // Optimistic entry: the question is in the thread now, with a
    // pending slot the reply (or the verdict) replaces.
    root.pendingAsk = { prompt: prompt }
    root.askElapsed = 0
    promptField.text = ""
    root.reply = "asking " + (probe.modelLabel || "the model") + " …"
    var effective = prompt
    if (root.attachMachine) {
      var bits = []
      if (probe.gpuLine !== "") bits.push(probe.gpuLine)
      if (probe.hostLine !== "") bits.push(probe.hostLine)
      if (probe.sizeLine !== "") bits.push(probe.sizeLine)
      if (bits.length > 0)
        effective = "Machine you are running on: " + bits.join(". ")
          + ".\n\n" + prompt
    }
    askProcess.command = [askPath, String(probe.port), effective]
    askProcess.running = true
  }

  function checkUpdates() {
    if (updateCheckProcess.running) return
    updateCheckProcess.command = [updateCheckPath]
    updateCheckProcess.running = true
  }

  function updatePlugin(full) {
    if (pluginUpdateProcess.running) return
    root.notice = full ? "updating tesserax + the plugin, then restarting the shell…"
                       : "updating the plugin, then restarting the shell…"
    pluginUpdateProcess.command = full ? [pluginUpdatePath, "--full"]
                                       : [pluginUpdatePath]
    pluginUpdateProcess.running = true
  }

  function diagnoseAsk() {
    if (doctorProcess.running) return
    root.reply = "diagnosing the ask path…"
    doctorProcess.command = [tessomacoPath, "doctor"]
    doctorProcess.running = true
  }

  function linkTessomaco() {
    if (tessomacoProcess.running) return
    tessomacoProcess.command = [tessomacoPath, "link"]
    tessomacoProcess.running = true
  }

  function copyMcpConfig() {
    var snippet = "{\n  \"mcpServers\": {\n    \"tessera\": {\n"
      + "      \"command\": \"" + probe.binaryPath + "\",\n"
      + "      \"args\": [\"mcp\"]\n    }\n  }\n}"
    Quickshell.execDetached(["wl-copy", snippet])
    root.notice = "MCP config copied (via wl-copy) — paste it into your MCP client's config."
  }

  // One serve-setting row (the Serve settings group below):
  // label + the launch name it drives, the control for its
  // kind, and its grading — unset reads "serve default", a
  // stored value the running serve did not launch with reads
  // "pending restart", a launched one "applied". The entry is
  // the settings verb's own object (via the probe); the row
  // renders it, it does not re-derive it.
  component SettingRow: ColumnLayout {
    id: srow
    property var entry: null
    Layout.fillWidth: true
    spacing: Style.space(2)

    readonly property bool isSet: entry !== null
      && entry.value !== null && entry.value !== undefined
    readonly property string stateNote: !isSet
      ? "serve default"
        + (entry && entry.default !== null
           && entry.default !== undefined
           ? " (" + String(entry.default) + ")" : "")
      : entry.state === "applied" ? "applied"
      : "pending restart"

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)

      Text {
        text: entry ? String(entry.label) : ""
        color: Color.foreground
        font.pixelSize: Style.font.body
      }
      Text {
        text: entry
          ? String(entry.env ? entry.env
                   : (entry.flag ? entry.flag : "raw flags"))
          : ""
        color: Qt.darker(Color.foreground, 1.5)
        font.family: "monospace"
        font.pixelSize: Style.font.caption
      }
      Text {
        Layout.fillWidth: true
        text: srow.stateNote
        color: srow.isSet && entry.state !== "applied"
          ? Color.accent : Qt.darker(Color.foreground, 1.5)
        font.pixelSize: Style.font.caption
        horizontalAlignment: Text.AlignRight
      }
    }

    // Value controls: a field + Set for int/float/text/raw,
    // checkable choice buttons for enum, On/Off for bool —
    // the panel's own idioms (the backend row's shape).
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)
      visible: entry !== null && entry.kind !== "enum"
        && entry.kind !== "bool"

      TextField {
        id: valueField
        Layout.fillWidth: true
        text: srow.isSet ? String(entry.value) : ""
        placeholderText: entry && entry.default !== null
          && entry.default !== undefined
          ? "serve default: " + String(entry.default)
          : "unset"
        onEditingFinished: root.setSetting(entry.key, text.trim())
      }
      Button {
        text: "Set"
        onClicked: root.setSetting(entry.key, valueField.text.trim())
      }
      Button {
        text: "Clear"
        visible: srow.isSet
        onClicked: root.unsetSetting(entry.key)
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)
      visible: entry !== null && entry.kind === "enum"

      Repeater {
        model: entry && entry.choices ? entry.choices : []
        Button {
          required property var modelData
          text: String(modelData)
          checkable: true
          checked: srow.isSet && String(entry.value) === String(modelData)
          onClicked: root.setSetting(entry.key, String(modelData))
        }
      }
      Button {
        text: "Clear"
        visible: srow.isSet
        onClicked: root.unsetSetting(entry.key)
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)
      visible: entry !== null && entry.kind === "bool"

      Button {
        text: "On"
        checkable: true
        checked: srow.isSet && entry.value === true
        onClicked: root.setSetting(entry.key, "true")
      }
      Button {
        text: "Off"
        checkable: true
        checked: !srow.isSet || entry.value === false
        onClicked: root.setSetting(entry.key, "false")
      }
      Button {
        text: "Clear"
        visible: srow.isSet
        onClicked: root.unsetSetting(entry.key)
      }
    }

    // The context window's facts, from the model's own
    // config (via the probe's modelFacts): the native max
    // and where it was read, the plugin's floor, and the
    // serve's built-in default — beside the control, never
    // a guess.
    Text {
      Layout.fillWidth: true
      visible: entry !== null && entry.key === "serveCtx"
      text: probe.nativeContext > 0
        ? "Model's native context: " + probe.nativeContext
          + " tokens (read from " + probe.nativeSource + "). "
          + "Floor: " + probe.ctxFloor + " tokens. Serve "
          + "default when unset: " + probe.serveDefaultCtx + "."
        : "The model's native context is not readable on "
          + "this box (no config.json found for this recipe), "
          + "so no ceiling is enforced here. Floor: "
          + probe.ctxFloor + " tokens. Serve default when "
          + "unset: " + probe.serveDefaultCtx + "."
      color: Qt.darker(Color.foreground, 1.5)
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Text {
      Layout.fillWidth: true
      text: entry ? String(entry.note) : ""
      color: Qt.darker(Color.foreground, 1.5)
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }
  }

  FloatingWindow {
    id: window
    title: "Tessera"
    color: Color.popups.background
    // Fitted sizing (fork study, first-party panels): the request is
    // clamped to the screen instead of trusting our fixed guesses —
    // Expand on a small screen used to be able to exceed it.
    implicitWidth: Math.min(root.expanded ? 900 : 560,
      Screen.width > 0 ? Screen.width - 40 : 560)
    implicitHeight: Math.min(root.expanded ? 900 : 620,
      Screen.height > 0 ? Screen.height - 60 : 620)
    visible: false

    onVisibleChanged: {
      if (!visible && !root.closingFromHost) root.requestClose()
    }

    Rectangle {
      anchors.fill: parent
      color: Color.popups.background
      radius: Style.cornerRadius
      focus: true
      // Esc closes through the same path as the window chrome, so
      // the shell's open-state stays consistent (fork study: panels
      // own a key path; ours had none).
      Keys.onEscapePressed: root.requestClose()

      // The whole panel scrolls (fork study, agents/clock panels):
      // eight groups in a fixed window clipped with no way to reach
      // the bottom. Flickable + the column's implicit height,
      // interactive only when content actually overflows.
      Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: Style.space(16)
        contentWidth: width
        contentHeight: panelCol.implicitHeight
        clip: true
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

      ColumnLayout {
      id: panelCol
      width: flick.width
      spacing: Style.space(10)

      RowLayout {
        Layout.fillWidth: true

        // The Imbue hex mark: a hexagon is an identity-bearing tile
        // in the estate's grammar, and gold means live — the same
        // sentence the bar widget's dot tells, in the panel.
        Canvas {
          id: hexMark
          width: 22
          height: 22
          property bool live: probe.state === "serving"
          // Busy spin (fork study's rotating-glyph idiom): while a
          // start is compiling or an ask is in flight, the mark
          // turns; it rests the moment the work does.
          property bool spinning: probe.starting || askProcess.running
          onLiveChanged: requestPaint()

          RotationAnimator on rotation {
            from: 0
            to: 360
            duration: 1400
            loops: Animation.Infinite
            running: hexMark.spinning
          }
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.beginPath()
            for (var i = 0; i < 6; i++) {
              var a = Math.PI / 3 * i + Math.PI / 6
              var x = width / 2 + (width / 2 - 2) * Math.cos(a)
              var y = height / 2 + (height / 2 - 2) * Math.sin(a)
              if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
            }
            ctx.closePath()
            ctx.lineWidth = 2
            ctx.strokeStyle = live ? "#C9A227"
              : String(Qt.darker(Color.foreground, 1.6))
            if (live) { ctx.fillStyle = "#C9A227"; ctx.fill() }
            ctx.stroke()
          }
        }

        Text {
          text: "TESSERA"
          color: Color.accent
          font.pixelSize: Style.font.title
          font.bold: true
        }
        Text {
          Layout.fillWidth: true
          text: probe.state === "serving" ? "serving on 127.0.0.1:" + probe.port
              + " · talk " + (probe.laneState === "serving"
                  ? "serving"
                  : probe.laneState === "unreachable-model"
                    ? "unreachable — the model does not answer"
                    : probe.laneState)
            : probe.state === "missing" ? "tesserax not installed"
            : probe.state === "stopped" ? "installed, server stopped"
            : "probing …"
          color: Color.foreground
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignRight
        }
        Button {
          text: root.expanded ? "Shrink" : "Expand"
          onClicked: {
            root.expanded = !root.expanded
            root.saveUi("expanded", root.expanded)
          }
        }
      }

      Text {
        Layout.fillWidth: true
        visible: probe.version !== ""
        text: probe.version
        color: Qt.darker(Color.foreground, 1.5)
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      // KPI strip (MUSE panel launch-check pattern): the facts in
      // one line, stale never reading as live.
      Text {
        Layout.fillWidth: true
        visible: probe.kpiLine !== ""
        text: probe.kpiLine
        color: Color.foreground
        font.family: "monospace"
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      Text {
        Layout.fillWidth: true
        visible: probe.state === "missing"
        text: "No tesserax binary on PATH. The Install button runs Tessera's official installer (curl -LsSf https://tessera.kindlingai.dev/install | sh) and reports the result here. Prefer a terminal? Run that command, or npx @kindlingai/tessera, yourself — same outcome."
        color: Color.foreground
        font.pixelSize: Style.font.body
        wrapMode: Text.Wrap
      }

      RowLayout {
        Layout.fillWidth: true
        visible: probe.state === "missing"
        spacing: Style.space(8)

        Button {
          text: installProcess.running ? "Installing…" : "Install tesserax"
          enabled: !installProcess.running
          onClicked: root.installOrUpdate()
        }

        Button {
          text: "Refresh"
          onClicked: probe.refresh()
        }
      }

      Text {
        Layout.fillWidth: true
        visible: probe.state === "missing" && root.notice !== ""
        text: root.notice
        color: Qt.darker(Color.foreground, 1.5)
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }

      Text {
        Layout.fillWidth: true
        visible: probe.error !== ""
        text: probe.error
        color: Color.urgent
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.Wrap
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Server"
        visible: probe.state !== "missing"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            text: probe.models.length > 0
              ? "models: " + probe.models.join(", ")
              : (probe.state === "serving" ? "server up, /v1/models returned no models"
                                            : "no server answering")
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          Text {
            Layout.fillWidth: true
            visible: probe.starting
            text: "starting — the log below is the progress: weights download, compile, then ready. First start takes minutes; this is normal, not stuck."
              + (probe.serverPhase !== "" ? "\nlast line: " + probe.serverPhase : "")
            color: Color.accent
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          // Selectable text (founder, 2026-11-29: "i cant select
          // text"): the reading surfaces are read-only TextEdits —
          // drag to select, Ctrl+C copies. Plain Text items do not
          // select.
          TextEdit {
            Layout.fillWidth: true
            visible: probe.logTailText !== ""
            text: probe.logTailText
            readOnly: true
            selectByMouse: true
            color: Qt.darker(Color.foreground, 1.5)
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: TextEdit.WrapAnywhere
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            TextField {
              id: recipeField
              Layout.fillWidth: true
              text: root.recipe
              placeholderText: "recipe (e.g. qwen3-0.6b)"
              onEditingFinished: root.recipe = text.trim()
            }

            Button {
              text: "Start"
              enabled: probe.state === "stopped" && !lifecycleProcess.running
              onClicked: {
                root.recipe = recipeField.text.trim() || root.recipe
                root.startServer()
              }
            }

            Button {
              text: "Stop"
              enabled: probe.state === "serving" && !lifecycleProcess.running
              onClicked: root.stopServer()
            }

            Button {
              text: "Refresh"
              onClicked: probe.refresh()
            }

            Button {
              text: "Dashboard"
              onClicked: root.openDashboard()
            }
          }

          // Blocker-with-reason (Imbue's Jev pane rule): a gated
          // action prints why, beside the button, in one sentence.
          Text {
            Layout.fillWidth: true
            visible: probe.state === "serving" || probe.starting
            text: probe.starting
              ? "Start is gated: a start is already in flight — the log above is its progress."
              : "Start is gated: the server is already serving — Stop first to change recipe or backend."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            Text {
              text: "Backend:"
              color: Color.foreground
              font.pixelSize: Style.font.body
            }

            Button {
              text: "Auto"
              checkable: true
              checked: root.backend === "auto"
              onClicked: { root.backend = "auto"; root.saveUi("backend", "auto") }
            }

            Button {
              text: "GPU"
              checkable: true
              checked: root.backend === "gpu"
              onClicked: { root.backend = "gpu"; root.saveUi("backend", "gpu") }
            }

            Button {
              text: "CPU"
              checkable: true
              checked: root.backend === "cpu"
              onClicked: { root.backend = "cpu"; root.saveUi("backend", "cpu") }
            }

            Text {
              Layout.fillWidth: true
              text: "Applies on the next Start. CPU needs no CUDA toolkit; GPU serving does (NVRTC)."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            Button {
              text: installProcess.running ? "Updating…" : "Update tesserax"
              enabled: !installProcess.running
              onClicked: root.installOrUpdate()
            }

            Text {
              Layout.fillWidth: true
              text: "Update re-runs the official installer and reports the version change. A running server keeps its loaded binary until restarted."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          Text {
            Layout.fillWidth: true
            visible: root.notice !== ""
            text: root.notice
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      // The serve settings surface (v0.13.0): every setting
      // the serve launch accepts, one control each, stored
      // through bin/tessera-settings (the plugin's own state
      // route) — no setting anywhere in this plugin requires
      // a hand-edited file. Every setting here is a launch
      // input, so every one is restart-to-apply; the restart
      // is offered below through the existing lifecycle verbs.
      GroupBox {
        Layout.fillWidth: true
        title: "Serve settings"
        visible: probe.state !== "missing"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            text: "Every setting the serve launch accepts, in one place. All apply at the next serve start — the restart is offered below when a change is pending."
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          Text {
            Layout.fillWidth: true
            visible: probe.serveSettings === null
            text: "The settings verb (bin/tessera-settings) did not answer — serve settings are unavailable on this build."
            color: Color.urgent
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          Text {
            Layout.fillWidth: true
            visible: probe.state === "serving" && probe.maxModelLen > 0
            text: "Serving now: context window " + probe.maxModelLen
              + " tokens — the model card's max_model_len, the number every fleet chat surface budgets against."
            color: Color.foreground
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          Text {
            text: "Core"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("core")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Generation"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("generation")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Memory and KV"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("memory")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Serving"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("serving")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Switches"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("switches")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Machine"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("machine")
            SettingRow { entry: modelData }
          }

          Text {
            text: "Advanced"
            color: Color.accent
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Repeater {
            model: root.settingsInGroup("advanced")
            SettingRow { entry: modelData }
          }

          Text {
            Layout.fillWidth: true
            visible: root.settingsNotice !== ""
            text: root.settingsNotice
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)
            visible: probe.settingsPending > 0
              && probe.state === "serving"

            Text {
              Layout.fillWidth: true
              text: probe.settingsPending + " setting"
                + (probe.settingsPending === 1 ? "" : "s")
                + " changed since this serve started — the running serve still holds the values it launched with."
              color: Color.foreground
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.Wrap
            }
            Button {
              text: "Restart serve to apply"
              enabled: !lifecycleProcess.running
              onClicked: root.restartServe()
            }
          }

          Text {
            Layout.fillWidth: true
            visible: probe.settingsPending > 0
              && probe.state !== "serving"
            text: probe.settingsPending + " setting"
              + (probe.settingsPending === 1 ? "" : "s")
              + " stored — they apply at the next Start."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Updates"
        visible: probe.state !== "missing"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            Button {
              text: updateCheckProcess.running ? "Checking…" : "Check for updates"
              enabled: !updateCheckProcess.running
              onClicked: root.checkUpdates()
            }

            Button {
              // Contract (SOM-DOC-11016): the Update control is
              // enabled only when the component state is "available"
              // — never on ahead, never on unknown.
              text: pluginUpdateProcess.running ? "Updating…" : "Update plugin"
              enabled: !pluginUpdateProcess.running
                       && !!(root.updateInfo && root.updateInfo.plugin
                             && root.updateInfo.plugin.state === "available")
              onClicked: root.updatePlugin(false)
            }

            Button {
              text: "Update everything"
              enabled: !pluginUpdateProcess.running
                       && !!((root.updateInfo && root.updateInfo.plugin
                              && root.updateInfo.plugin.state === "available")
                             || (root.updateInfo && root.updateInfo.tessera
                                 && root.updateInfo.tessera.state === "available"))
              onClicked: root.updatePlugin(true)
            }

            Text {
              Layout.fillWidth: true
              text: {
                if (!root.updateChecked) return "Checks this plugin and tesserax against their release sources. Nothing installs without the button."
                if (!root.updateInfo) return "Could not check — the check itself produced no answer."
                // Gloss-first readout of the contract states.
                function line(name, c) {
                  if (!c || !c.state) return name + ": could not check"
                  if (c.state === "available")
                    return name + ": update available — " + (c.current || "?") + " → " + (c.latest || "?")
                  if (c.state === "current")
                    return name + ": up to date (" + (c.current || "?") + ")"
                  if (c.state === "ahead")
                    return name + ": this build (" + (c.current || "?")
                      + ") is ahead of the published " + (c.latest || "?")
                      + " — nothing to install"
                  return name + ": could not check — " + (c.reason || "no answer from the release sources")
                }
                var lines = [line("plugin", root.updateInfo.plugin),
                             line("tesserax", root.updateInfo.tessera)]
                if (root.updateInfo.tessera && root.updateInfo.tessera.state === "available")
                  lines[1] += " (Update everything covers it)"
                return lines.join("\n")
              }
              color: Color.foreground
              font.pixelSize: Style.font.body
              wrapMode: Text.Wrap
            }
          }

          Text {
            Layout.fillWidth: true
            visible: root.updateVerdict !== ""
            text: root.updateVerdict
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          Text {
            Layout.fillWidth: true
            text: "The update buttons run the whole sequence: the update itself, a remove + re-add if the checkout is stuck, then a shell restart to load the new code. Nothing is left for a terminal."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Station"
        visible: probe.stationInfo !== null

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            text: probe.stationLine
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            Button {
              text: "← Prev station"
              enabled: probe.stationCurrent > 1 && !stationProcess.running
              onClicked: root.pushPanel(probe.stationCurrent - 1)
            }

            Button {
              text: "Next station →"
              enabled: probe.stationCurrent < 10 && !stationProcess.running
              onClicked: root.pushPanel(probe.stationCurrent + 1)
            }

            Text {
              Layout.fillWidth: true
              text: "Push moves this panel's window (it is the active window when you click) and the desktop follows. Backend, expansion and machine-context are remembered per station."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Machine"
        visible: probe.hostLine !== "" || probe.gpuLine !== "" || probe.sizeLine !== ""

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(4)

          Text {
            Layout.fillWidth: true
            visible: probe.gpuLine !== ""
            text: probe.gpuLine
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          Text {
            Layout.fillWidth: true
            visible: probe.gpuLine === ""
            text: "GPU: no nvidia-smi reading (no NVIDIA GPU, or the tool is absent)"
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          Text {
            Layout.fillWidth: true
            visible: probe.hostLine !== ""
            text: probe.hostLine
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          Text {
            Layout.fillWidth: true
            visible: probe.sizeLine !== ""
            text: (probe.deviceLabel !== "" ? probe.deviceLabel + " — " : "") + probe.sizeLine
            color: probe.sizeInfo && probe.sizeInfo.fits === false
              ? Color.urgent : Color.accent
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          RowLayout {
            Layout.fillWidth: true
            visible: probe.gpuInfo !== null && !probe.cudaToolkit
            spacing: Style.space(8)

            Text {
              Layout.fillWidth: true
              text: "CUDA toolkit: not found — GPU serving needs it (Tessera compiles kernels via NVRTC at load). CPU backend works without it."
              color: Color.urgent
              font.pixelSize: Style.font.body
              wrapMode: Text.Wrap
            }

            Button {
              text: "Install CUDA toolkit"
              enabled: !depsProcess.running
              onClicked: root.installCuda()
            }
          }
          Text {
            Layout.fillWidth: true
            visible: probe.gpuInfo !== null && probe.cudaToolkit
            text: "CUDA toolkit: present (NVRTC found) — GPU serving is unblocked."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Infomarchy"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            visible: !probe.infomarchyInstalled
            text: "Infomarchy is the live desk for AI sessions and machine telemetry on this desktop (wallpaper desk + SUPER+D overlay). It is not installed."
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            visible: !probe.infomarchyInstalled
            spacing: Style.space(8)

            Button {
              text: infomarchyInstallProcess.running ? "Installing…" : "Install Infomarchy"
              enabled: !infomarchyInstallProcess.running
              onClicked: root.installInfomarchy()
            }

            Button {
              text: "Install bun"
              visible: !probe.bunPresent
              enabled: !depsProcess.running
              onClicked: root.installBun()
            }

            Text {
              Layout.fillWidth: true
              visible: !probe.bunPresent
              text: "Its collector runs on bun, which is also missing — install bun too, or the desk stays empty."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          Text {
            Layout.fillWidth: true
            visible: probe.infomarchyInstalled
            text: "Infomarchy " + (probe.infomarchyVersion !== "" ? probe.infomarchyVersion : "")
              + " installed" + (probe.infomarchyEnabled ? ", enabled." : " (not enabled in shell.json).")
              + (probe.bunPresent ? "" : " bun is missing, so its collector cannot run — install bun below.")
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            visible: probe.infomarchyInstalled
            spacing: Style.space(8)

            Button {
              text: "Open the desk"
              onClicked: root.openInfomarchy()
            }

            Button {
              text: "Install bun"
              visible: !probe.bunPresent
              enabled: !depsProcess.running
              onClicked: root.installBun()
            }
          }

          Text {
            Layout.fillWidth: true
            visible: probe.infomarchyInstalled
            text: "Honest seam: Infomarchy 1.5.2 has no third-party provider slot — its providers (Claude, Codex, Ollama, …) are fixed in its collector, so Tessera does not appear on the desk yet. A small upstream contribution adding a Tessera provider is drafted in this plugin's repo (docs/upstream-infomarchy-pr.md); sending it is the founder's call."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }

          Text {
            Layout.fillWidth: true
            visible: root.notice !== "" && probe.state !== "missing"
            text: root.notice
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "MCP"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            text: "Tessera ships its own MCP front end — `tesserax mcp` serves its commands and tasks as MCP tools over stdio. This panel does not use it (the panel drives the CLI + HTTP API), but any MCP client can drive Tessera directly with this config:"
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          TextEdit {
            Layout.fillWidth: true
            text: "{\n  \"mcpServers\": {\n    \"tessera\": {\n      \"command\": \"" + probe.binaryPath + "\",\n      \"args\": [\"mcp\"]\n    }\n  }\n}"
            readOnly: true
            selectByMouse: true
            color: Qt.darker(Color.foreground, 1.5)
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: TextEdit.WrapAnywhere
          }

          Button {
            text: "Copy MCP config"
            onClicked: root.copyMcpConfig()
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Memory"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          TextEdit {
            Layout.fillWidth: true
            visible: probe.memTailText !== ""
            text: probe.memTailText
            readOnly: true
            selectByMouse: true
            color: Color.foreground
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: TextEdit.WrapAnywhere
          }

          Text {
            Layout.fillWidth: true
            visible: probe.memTailText === ""
            text: "No records yet — asks, starts, stops, installs and updates land here as they happen."
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          TextField {
            id: memSearchField
            Layout.fillWidth: true
            placeholderText: "search the records, the log, the conversation…"
            onTextChanged: memDebounce.restart()
          }

          Timer {
            id: memDebounce
            interval: 250
            onTriggered: root.memQuery = memSearchField.text
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(6)

            Button {
              text: "All"
              checkable: true
              checked: root.memScope === "all"
              onClicked: root.memScope = "all"
            }

            Button {
              text: "Records"
              checkable: true
              checked: root.memScope === "mem"
              onClicked: root.memScope = "mem"
            }

            Button {
              text: "Log"
              checkable: true
              checked: root.memScope === "log"
              onClicked: root.memScope = "log"
            }

            Button {
              text: "Convo"
              checkable: true
              checked: root.memScope === "convo"
              onClicked: root.memScope = "convo"
            }

            Text {
              Layout.fillWidth: true
              visible: root.memQuery.trim() !== ""
              text: root.memSearchResult.hits + " of "
                + root.memSearchResult.total + " lines"
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              horizontalAlignment: Text.AlignRight
            }
          }

          TextEdit {
            Layout.fillWidth: true
            visible: root.memQuery.trim() !== ""
            text: root.memSearchResult.text
            readOnly: true
            selectByMouse: true
            color: Color.foreground
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: TextEdit.WrapAnywhere
          }

          Text {
            Layout.fillWidth: true
            text: "An append-only local log keyed by provisional IMBUUIDs (bin/tessera-mem). Local only; the IDs key this log and claim no registry authority."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "About this bridge"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          Image {
            Layout.fillWidth: true
            Layout.preferredHeight: 300
            source: Qt.resolvedUrl("assets/plate.png")
            fillMode: Image.PreserveAspectFit
            smooth: true
          }

          Text {
            Layout.fillWidth: true
            text: "Architecture plate SOM-DOC-10954, drawn at v0.1.0: the seat law and the seam it draws are unchanged; its status footers predate the live proofs recorded in the README. Full interactive plate + motion live in the repo's infographic/ folder."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            Button {
              text: "Install tessomaco command"
              enabled: !tessomacoProcess.running
              onClicked: root.linkTessomaco()
            }

            Text {
              Layout.fillWidth: true
              text: "Symlinks `tessomaco` into ~/.local/bin — the whole panel as a terminal harness (status, start, ask, update, log, mem, doctor)."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }
        }
      }

      GroupBox {
        Layout.fillWidth: true
        title: "Conversation"
        visible: probe.state === "serving"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

          // The thread: exchanges from the memory log (probe
          // convoTail), so the conversation survives the panel —
          // Imbue's MUSE panel shape at harness scale. Each ask is
          // still a single-shot completion underneath; the thread
          // is the log's, honestly labelled in the caption below.
          ListView {
            id: convoView
            Layout.fillWidth: true
            // Fixed lane inside the scrolling panel: the panel
            // scrolls as a whole now, so the thread takes a sized
            // slice (bigger when the window is expanded).
            Layout.preferredHeight: root.expanded ? 340 : 200
            clip: true
            spacing: Style.space(10)
            model: root.threadModel
            onCountChanged: positionViewAtEnd()

            delegate: ColumnLayout {
              width: ListView.view.width
              spacing: Style.space(2)

              Text {
                Layout.fillWidth: true
                text: "you — " + String(modelData.prompt || "")
                color: modelData.pending ? "#C9A227" : Color.accent
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
              }

              Text {
                Layout.fillWidth: true
                visible: !modelData.pending && !!modelData.ts
                text: String(modelData.ts || "").substring(11, 16)
                  + (modelData.model ? "  ·  " + String(modelData.model) : "")
                color: Qt.darker(Color.foreground, 1.6)
                font.pixelSize: Style.font.caption
              }

              TextEdit {
                Layout.fillWidth: true
                text: modelData.pending
                  ? "asking… " + root.askElapsed + "s — generation is the slow part on CPU; the hex spins while it works"
                  : String(modelData.reply || "")
                readOnly: true
                selectByMouse: true
                color: modelData.pending
                  ? Qt.darker(Color.foreground, 1.4) : Color.foreground
                font.pixelSize: Style.font.body
                wrapMode: TextEdit.Wrap
              }
            }

            Text {
              anchors.centerIn: parent
              visible: convoView.count === 0
              text: "No exchanges yet — ask below."
              color: Qt.darker(Color.foreground, 1.5)
              font.pixelSize: Style.font.body
            }
          }

          TextEdit {
            Layout.fillWidth: true
            visible: root.reply !== ""
            text: root.reply
            readOnly: true
            selectByMouse: true
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: TextEdit.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            // Composer (agent chat pane pattern): Enter sends,
            // Shift+Enter makes a newline.
            TextArea {
              id: promptField
              Layout.fillWidth: true
              Layout.preferredHeight: 56
              placeholderText: "ask the loaded model… (Enter sends, Shift+Enter newline)"
              wrapMode: TextArea.Wrap
              color: Color.foreground
              font.pixelSize: Style.font.body
              background: Rectangle {
                color: Color.popups.background
                radius: Style.cornerRadius
                border.color: Qt.darker(Color.foreground, 1.8)
              }
              Keys.onPressed: function (event) {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    && !(event.modifiers & Qt.ShiftModifier)) {
                  event.accepted = true
                  root.ask()
                }
              }
            }

            Button {
              text: "Machine context"
              checkable: true
              checked: root.attachMachine
              onClicked: {
                root.attachMachine = checked
                root.saveUi("attachMachine", root.attachMachine)
              }
            }

            Button {
              text: doctorProcess.running ? "Diagnosing…" : "Diagnose ask"
              enabled: !doctorProcess.running
              onClicked: root.diagnoseAsk()
            }

            Button {
              text: askProcess.running ? "…" : "Ask"
              enabled: !askProcess.running
              onClicked: root.ask()
            }
          }

          Text {
            Layout.fillWidth: true
            text: (root.attachMachine
              ? "Machine context on: the panel's readings are prepended to your prompt. " : "")
              + "The thread is the memory log's last exchanges; each ask is one completion, the model does not see the thread."
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

        Text {
          Layout.fillWidth: true
          text: "Bridge only: this panel drives the external tesserax binary and its local HTTP API. Loopback only; the server is never exposed on the network."
          color: Qt.darker(Color.foreground, 1.6)
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
      }
      }
    }
  }
}
