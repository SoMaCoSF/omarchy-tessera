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
  readonly property string installPath: pluginDir + "bin/tessera-install"
  readonly property string depsPath: pluginDir + "bin/tessera-deps"
  readonly property string infomarchyInstallPath: pluginDir + "bin/infomarchy-install"

  // Backend for the next Start: "auto" | "gpu" | "cpu". Passed to
  // tessera-serve, which maps cpu -> TESSERA_BACKEND=host (Tessera's
  // own settings knob). GPU and auto are the same path today.
  property string backend: "auto"

  readonly property string updateCheckPath: pluginDir + "bin/tessera-update-check"
  readonly property string pluginUpdatePath: pluginDir + "bin/plugin-update"
  readonly property string tessomacoPath: pluginDir + "bin/tessomaco"

  // Last update-check result (bin/tessera-update-check JSON) or null.
  property var updateInfo: null
  property bool updateChecked: false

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

  Process {
    id: lifecycleProcess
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
        if (out.indexOf("tessera-ask:") === 0) {
          // A verdict, not a reply: it belongs on the status line,
          // not in the thread.
          root.reply = out
        } else {
          // The exchange is already in the memory log (tessera-ask
          // records it); refreshing the probe threads it into the
          // Conversation view.
          root.reply = ""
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
        root.notice = String(text || "").trim()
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
    id: tessomacoProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.notice = String(text || "").trim()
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
    Quickshell.execDetached(["omarchy-shell", "shell", "toggle",
      "nixfred.infomarchy", "{}"])
  }

  function startServer() {
    if (lifecycleProcess.running) return
    lifecycleProcess.command = [servePath, "start", root.recipe, root.backend]
    lifecycleProcess.running = true
  }

  function stopServer() {
    if (lifecycleProcess.running) return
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

  function updatePlugin() {
    if (pluginUpdateProcess.running) return
    root.notice = "updating the plugin…"
    pluginUpdateProcess.command = [pluginUpdatePath]
    pluginUpdateProcess.running = true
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
            : probe.state === "missing" ? "tesserax not installed"
            : probe.state === "stopped" ? "installed, server stopped"
            : "probing …"
          color: Color.foreground
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignRight
        }
        Button {
          text: root.expanded ? "Shrink" : "Expand"
          onClicked: root.expanded = !root.expanded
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

          Text {
            Layout.fillWidth: true
            visible: probe.logTailText !== ""
            text: probe.logTailText
            color: Qt.darker(Color.foreground, 1.5)
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: Text.WrapAnywhere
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
              onClicked: root.backend = "auto"
            }

            Button {
              text: "GPU"
              checkable: true
              checked: root.backend === "gpu"
              onClicked: root.backend = "gpu"
            }

            Button {
              text: "CPU"
              checkable: true
              checked: root.backend === "cpu"
              onClicked: root.backend = "cpu"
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
              text: pluginUpdateProcess.running ? "Updating…" : "Update plugin"
              visible: !!(root.updateInfo && root.updateInfo.plugin
                          && root.updateInfo.plugin.updateAvailable)
              enabled: !pluginUpdateProcess.running
              onClicked: root.updatePlugin()
            }

            Text {
              Layout.fillWidth: true
              text: {
                if (!root.updateChecked) return "Checks this plugin and tesserax against their release sources. Nothing installs without the button."
                if (!root.updateInfo) return "check failed — no answer from the release sources."
                var p = root.updateInfo.plugin || {}
                var t = root.updateInfo.tessera || {}
                var lines = []
                if (p.checked) lines.push(p.updateAvailable
                  ? "plugin: " + p.current + " -> " + p.latest + " available"
                  : "plugin: current (" + p.current + ")")
                else lines.push("plugin: check failed")
                if (t.checked) lines.push(t.updateAvailable
                  ? "tesserax: " + t.current + " -> " + t.latest + " available (Update tesserax, in Server above)"
                  : "tesserax: current (" + (t.current || "?") + ")")
                else lines.push("tesserax: check failed")
                return lines.join("\n")
              }
              color: Color.foreground
              font.pixelSize: Style.font.body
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

          Text {
            Layout.fillWidth: true
            text: "{\n  \"mcpServers\": {\n    \"tessera\": {\n      \"command\": \"" + probe.binaryPath + "\",\n      \"args\": [\"mcp\"]\n    }\n  }\n}"
            color: Qt.darker(Color.foreground, 1.5)
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: Text.WrapAnywhere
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

          Text {
            Layout.fillWidth: true
            visible: probe.memTailText !== ""
            text: probe.memTailText
            color: Color.foreground
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: Text.WrapAnywhere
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
            Layout.fillWidth: true
            placeholderText: "search the records and the serve log…"
            text: root.memQuery
            onTextChanged: root.memQuery = text
          }

          Text {
            Layout.fillWidth: true
            visible: root.memQuery.trim() !== ""
            text: probe.searchLines(root.memQuery)
            color: Color.foreground
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            wrapMode: Text.WrapAnywhere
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
            model: probe.convoEntries
            onCountChanged: positionViewAtEnd()

            delegate: ColumnLayout {
              width: ListView.view.width
              spacing: Style.space(2)

              Text {
                Layout.fillWidth: true
                text: "you — " + String(modelData.prompt || "")
                color: Color.accent
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
              }

              Text {
                Layout.fillWidth: true
                text: String(modelData.reply || "")
                color: Color.foreground
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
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

          Text {
            Layout.fillWidth: true
            visible: root.reply !== ""
            text: root.reply
            color: Color.foreground
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            TextField {
              id: promptField
              Layout.fillWidth: true
              placeholderText: "ask the loaded model…"
              onAccepted: root.ask()
            }

            Button {
              text: "Machine context"
              checkable: true
              checked: root.attachMachine
              onClicked: root.attachMachine = checked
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
