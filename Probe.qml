import QtQuick
import Quickshell.Io

// Shared Tessera state probe for somacomarchy.tessera.
//
// Runs bin/tessera-probe (this plugin's own script) on an interval and
// parses its single JSON status object. All Tessera knowledge in the
// surfaces comes through here: binary presence/version, server up/down,
// bound port, loaded model ids, and the `tesserax size` memory report
// for the configured recipe. The QML never invents state — a field the
// probe could not read stays null and the surfaces say so.
//
// Path seam (UNVERIFIED in the real shell): the script path is derived
// from this file's own URL via Qt.resolvedUrl. That is standard
// Quickshell behavior, but the Omarchy plugin loader's base URL for
// third-party entry points has not been exercised on hardware yet.
Item {
  id: root
  visible: false

  property string recipe: ""
  property int intervalSec: 15

  // Parsed probe output; null until the first probe lands.
  property var status: null
  // "unknown" | "missing" | "stopped" | "serving"
  property string state: "unknown"
  property string error: ""

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    return url.replace(/^file:\/\//, "")
  }
  readonly property string probePath: pluginDir + "bin/tessera-probe"

  Process {
    id: probeProcess
    running: false
    command: root.recipe !== ""
      ? [root.probePath, root.recipe]
      : [root.probePath]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.apply(text)
    }
  }

  Timer {
    interval: Math.max(5, root.intervalSec) * 1000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Component.onCompleted: refresh()

  function refresh() {
    if (!probeProcess.running) probeProcess.running = true
  }

  function apply(output) {
    var parsed = null
    try {
      parsed = JSON.parse(String(output || ""))
    } catch (e) {
      parsed = null
    }
    if (!parsed || typeof parsed !== "object") {
      root.error = "probe returned no readable status"
      root.state = "unknown"
      return
    }
    root.status = parsed
    root.error = parsed.error || ""
    if (!parsed.binary) {
      root.state = "missing"
    } else if (parsed.server && parsed.server.up) {
      root.state = "serving"
    } else {
      root.state = "stopped"
    }
  }

  // Convenience views over the raw status, used by both surfaces.
  readonly property var server: status && status.server ? status.server : null
  readonly property var models: server && server.models ? server.models : []
  readonly property string modelLabel: models.length > 0 ? String(models[0]) : ""
  readonly property int port: server && server.port ? Number(server.port) : 8080
  readonly property string version: status && status.version ? String(status.version) : ""
}
