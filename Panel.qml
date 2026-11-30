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
        root.reply = String(text || "").trim()
      }
    }
  }

  function startServer() {
    if (lifecycleProcess.running) return
    lifecycleProcess.command = [servePath, "start", root.recipe]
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
    askProcess.command = [askPath, String(probe.port), prompt]
    askProcess.running = true
  }

  FloatingWindow {
    id: window
    title: "Tessera"
    color: Color.popups.background
    implicitWidth: 560
    implicitHeight: 620
    visible: false

    onVisibleChanged: {
      if (!visible && !root.closingFromHost) root.requestClose()
    }

    Rectangle {
      anchors.fill: parent
      color: Color.popups.background
      radius: Style.cornerRadius

      ColumnLayout {
      anchors.fill: parent
      anchors.margins: Style.space(16)
      spacing: Style.space(10)

      RowLayout {
        Layout.fillWidth: true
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
            visible: !!probe.status && !!probe.status.size
            text: {
              if (!probe.status || !probe.status.size) return ""
              return "size report for " + root.recipe + ": "
                + JSON.stringify(probe.status.size)
            }
            color: Qt.darker(Color.foreground, 1.5)
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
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
        }
      }

      GroupBox {
        Layout.fillWidth: true
        Layout.fillHeight: true
        title: "Ask the model"
        visible: probe.state === "serving"

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.space(8)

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
              text: askProcess.running ? "…" : "Ask"
              enabled: !askProcess.running
              onClicked: root.ask()
            }
          }

          ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TextArea {
              text: root.reply
              readOnly: true
              wrapMode: TextArea.Wrap
              color: Color.foreground
              font.pixelSize: Style.font.body
              background: Rectangle { color: "transparent" }
            }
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
