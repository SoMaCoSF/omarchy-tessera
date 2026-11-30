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

  // Machine views: the `tesserax size` verdict (need vs supply, with
  // tesserax's own fits/headroom) and the probe's host block (CPU, free
  // disk, nvidia-smi GPU). Null/absent readings stay absent here too.
  readonly property var sizeInfo: status && status.size ? status.size : null
  readonly property var hostInfo: status && status.host ? status.host : null
  readonly property var gpuInfo: hostInfo && hostInfo.gpu ? hostInfo.gpu : null

  function gb(bytes) {
    if (bytes === null || bytes === undefined || isNaN(Number(bytes))) return ""
    return (Number(bytes) / 1073741824).toFixed(1)
  }

  readonly property string deviceLabel: {
    if (!sizeInfo || !sizeInfo.device) return ""
    var d = sizeInfo.device
    var name = d.name ? String(d.name) : "device"
    var backend = d.backend ? " (" + String(d.backend) + ")" : ""
    return name + backend
  }
  readonly property string sizeLine: {
    if (!sizeInfo || sizeInfo.need === undefined || sizeInfo.need === null) return ""
    var need = gb(sizeInfo.need)
    var fits = sizeInfo.fits === true
    var head = sizeInfo.headroom !== undefined && sizeInfo.headroom !== null
      ? gb(sizeInfo.headroom) : ""
    return "model needs " + need + " GB — "
      + (fits ? "fits" + (head !== "" ? ", " + head + " GB headroom" : "")
              : "does not fit this machine")
  }
  readonly property string hostLine: {
    if (!hostInfo) return ""
    var parts = []
    if (hostInfo.cpu && hostInfo.cpu.model)
      parts.push(String(hostInfo.cpu.model) + " · " + Number(hostInfo.cpu.cores || 0) + " cores")
    if (sizeInfo && sizeInfo.host)
      parts.push("RAM " + gb(sizeInfo.host.available) + " free of " + gb(sizeInfo.host.total) + " GB")
    if (hostInfo.diskFreeBytes !== undefined)
      parts.push("disk " + gb(hostInfo.diskFreeBytes) + " GB free")
    return parts.join("  ·  ")
  }
  readonly property string gpuLine: {
    if (!gpuInfo) return ""
    var parts = [String(gpuInfo.name || "NVIDIA GPU")]
    parts.push("VRAM " + gb(gpuInfo.usedBytes) + " used of " + gb(gpuInfo.totalBytes) + " GB")
    if (gpuInfo.driver) parts.push("driver " + String(gpuInfo.driver))
    if (gpuInfo.utilPct !== null && gpuInfo.utilPct !== undefined)
      parts.push(Number(gpuInfo.utilPct) + "% util")
    if (gpuInfo.tempC !== null && gpuInfo.tempC !== undefined)
      parts.push(Number(gpuInfo.tempC) + "°C")
    return parts.join("  ·  ")
  }

  // Start-phase + log views: while the server process is alive but
  // /health is silent, the serve log's last line is the phase
  // ("compile", "weights", "ready: ..."); the tail is shown verbatim.
  readonly property string serverPhase: status && status.server && status.server.phase
    ? String(status.server.phase) : ""
  readonly property bool starting: !!(status && status.server && status.server.pidAlive)
    && state === "stopped"
  readonly property string logTailText: {
    if (!status || !status.server || !Array.isArray(status.server.logTail)) return ""
    return status.server.logTail.join("\n")
  }

  // Memory view: the probe's memTail (IMBUUID-keyed records written
  // by bin/tessera-mem) as display lines, newest last.
  readonly property string memTailText: {
    if (!status || !Array.isArray(status.memTail)) return ""
    var lines = []
    for (var i = 0; i < status.memTail.length; i++) {
      var r = status.memTail[i]
      var when = String(r.ts || "").substring(11, 16)
      var shortId = String(r.id || "").substring(0, 8)
      lines.push(when + "  " + String(r.kind || "") + "  " + shortId
        + "…  " + String(r.summary || ""))
    }
    return lines.join("\n")
  }
  readonly property string binaryPath: status && status.binary
    ? String(status.binary) : "tesserax"

  // Conversation entries (probe convoTail): [{ts, prompt, reply}]
  // from the memory log's ask records — the thread persists across
  // panel opens because the log does.
  readonly property var convoEntries: status
    && Array.isArray(status.convoTail) ? status.convoTail : []

  // Everything-Search-at-harness-scale: case-insensitive line match
  // over the two texts the probe already carries — the memory tail
  // and the serve log tail. Nothing else is pretended searchable.
  function searchLines(query) {
    var q = String(query || "").trim().toLowerCase()
    if (q === "") return ""
    var pools = []
    if (memTailText !== "") pools.push(memTailText)
    if (logTailText !== "") pools.push(logTailText)
    var hits = []
    for (var p = 0; p < pools.length; p++) {
      var lines = pools[p].split("\n")
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].toLowerCase().indexOf(q) !== -1) hits.push(lines[i])
      }
    }
    return hits.length > 0 ? hits.join("\n")
      : "no lines match '" + query + "' in the memory tail or the serve log tail"
  }

  // Dependency + companion views (probe deps / infomarchy blocks).
  readonly property var depsInfo: status && status.deps ? status.deps : null
  readonly property bool bunPresent: !!(depsInfo && depsInfo.bun)
  readonly property bool cudaToolkit: !!(depsInfo && depsInfo.cudaToolkit)
  readonly property var infomarchyInfo: status && status.infomarchy ? status.infomarchy : null
  readonly property bool infomarchyInstalled: !!(infomarchyInfo && infomarchyInfo.installed)
  readonly property bool infomarchyEnabled: !!(infomarchyInfo && infomarchyInfo.enabled)
  readonly property string infomarchyVersion: infomarchyInfo && infomarchyInfo.version
    ? String(infomarchyInfo.version) : ""
}
