import QtQuick
import Quickshell.Io

// somacomarchy.tessera service: the headless owner of Tessera state.
//
// Mounted at startup (manifest keepLoaded: true). It keeps the probe
// warm so the bar widget and panel read fresh state, and it owns the
// start/stop lifecycle of the plugin-managed server instance via
// bin/tessera-serve. It starts nothing on its own: serving begins only
// from an explicit panel action, never at login.
//
// Settings arrive through the injected `settings` property (the bar
// widget's manifest defaults/schema carry the same keys).
Item {
  id: root
  visible: false

  property var settings: ({})

  readonly property string recipe: settings && settings.recipe
    ? String(settings.recipe) : "qwen3-0.6b"
  readonly property int refreshIntervalSec: settings && settings.refreshIntervalSec
    ? Number(settings.refreshIntervalSec) : 15

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    return url.replace(/^file:\/\//, "")
  }
  readonly property string servePath: pluginDir + "bin/tessera-serve"

  Probe {
    id: probe
    recipe: root.recipe
    intervalSec: root.refreshIntervalSec
  }

  // State mirrors, for anything the host lets look this service up.
  readonly property var status: probe.status
  readonly property string state: probe.state
  readonly property var models: probe.models
  readonly property int port: probe.port

  Process {
    id: lifecycleProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: probe.refresh()
    }
  }

  function startServer(recipe) {
    if (lifecycleProcess.running) return
    lifecycleProcess.command = [servePath, "start", recipe || root.recipe]
    lifecycleProcess.running = true
  }

  function stopServer() {
    if (lifecycleProcess.running) return
    lifecycleProcess.command = [servePath, "stop"]
    lifecycleProcess.running = true
  }

  function refresh() {
    probe.refresh()
  }
}
