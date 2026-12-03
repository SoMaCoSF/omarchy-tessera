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

  // The lane's TALK verdict (forma 0.4.4's contract, cached
  // by bin/tessera-lane): "serving" only when a real minimal
  // exchange with the model returned an answer;
  // "unreachable-model" when health answers but the model
  // cannot be talked to; "down" with the reason; "unchecked"
  // until the first check runs. The probe's `state` above is
  // health-grade (the 15s poll); the lane verdict refreshes
  // on the operator's acts — panel open, the Talk check
  // press, a serve start — never on the poll timer, because
  // the check is a real model generation. Its age rides
  // along.
  readonly property var lane: status && status.lane ? status.lane : null
  readonly property string laneState: lane && lane.state
    ? String(lane.state) : "unchecked"
  readonly property string laneModel: lane && lane.model
    ? String(lane.model) : ""
  readonly property string laneReason: lane && lane.reason
    ? String(lane.reason) : ""
  readonly property string laneCheckedAt: lane && lane.checkedAt
    ? String(lane.checkedAt) : ""

  property bool laneCheckRunning: false
  readonly property string lanePath: pluginDir + "bin/tessera-lane"

  Process {
    id: laneProcess
    running: false
    command: [root.lanePath, "check"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.laneCheckRunning = false
        root.refresh()
      }
    }
    onRunningChanged: if (!running && root.laneCheckRunning) {
      root.laneCheckRunning = false
      root.refresh()
    }
  }

  // One talk check, on the operator's act. The verdict lands
  // in the lane cache; the refresh that follows shows it.
  function runLaneCheck() {
    if (!laneProcess.running) {
      laneCheckRunning = true
      laneProcess.running = true
    }
  }

  // Convenience views over the raw status, used by both surfaces.
  readonly property var server: status && status.server ? status.server : null
  // The served context window, read off the model card itself
  // (server.maxModelLen): the number every consumer budgets
  // against. 0 = not serving / the card carried none.
  readonly property int maxModelLen: server && server.maxModelLen
    ? Number(server.maxModelLen) : 0
  readonly property string modelRoot: server && server.modelRoot
    ? String(server.modelRoot) : ""
  // Serve settings (bin/tessera-settings via the probe): the
  // schema object with stored values and per-setting applied
  // grading, plus the model facts (native context + source).
  readonly property var serveSettings: status && status.settings
    ? status.settings : null
  readonly property var settingsList: serveSettings
    && serveSettings.settings ? serveSettings.settings : []
  readonly property int settingsPending: serveSettings
    && serveSettings.pendingCount !== undefined
    ? Number(serveSettings.pendingCount) : 0
  readonly property var modelFacts: status && status.modelFacts
    ? status.modelFacts : null
  readonly property int nativeContext: modelFacts
    && modelFacts.nativeContext ? Number(modelFacts.nativeContext) : 0
  readonly property string nativeSource: modelFacts
    && modelFacts.nativeSource ? String(modelFacts.nativeSource) : ""
  readonly property int serveDefaultCtx: modelFacts
    && modelFacts.serveDefaultCtx
    ? Number(modelFacts.serveDefaultCtx) : 4096
  readonly property int ctxFloor: modelFacts && modelFacts.ctxFloor
    ? Number(modelFacts.ctxFloor) : 2048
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

  // KPI strip (the MUSE panel's launch-check pattern): one dense
  // line of the facts the groups otherwise scatter — and a stale or
  // starting server never reads as live in it.
  readonly property string kpiLine: {
    if (!status) return ""
    var bits = []
    if (status.version) {
      var vtok = String(status.version).match(/[0-9]+\.[0-9]+\.[0-9]+/)
      bits.push("tesserax " + (vtok ? vtok[0] : "?"))
    } else bits.push("tesserax missing")
    if (starting) bits.push("server STARTING")
    else if (state === "serving") bits.push("server UP :" + port)
    else if (state === "missing") bits.push("server —")
    else bits.push("server DOWN")
    if (sizeLine !== "") bits.push(sizeLine.indexOf("fits") !== -1
      ? "fit ok" : "fit NO")
    bits.push("mem " + (status.memCount || 0) + " records")
    if (stationInfo) bits.push("st " + stationCurrent)
    return bits.join("  ·  ")
  }

  readonly property var uiState: status && status.ui ? status.ui : ({})

  // Station (Yakumy/Station) awareness: null when Station is not
  // installed or its status IPC did not answer.
  readonly property var stationInfo: status && status.station
    ? status.station : null
  readonly property int stationCurrent: stationInfo
    ? Number(stationInfo.current || 0) : 0
  readonly property string stationLine: {
    if (!stationInfo) return ""
    var outs = stationInfo.outputs || []
    return "station " + stationCurrent
      + (stationInfo.mode ? " · " + stationInfo.mode + " mode" : "")
      + (outs.length > 0 ? " · " + outs.join(", ") : "")
  }

  // Everything-Search-at-harness-scale, v2: case-insensitive line
  // match over the texts the probe carries, with scopes and counts
  // (the Everything panel's honesty: "showing X of Y", and "no
  // matches" is a different sentence from "empty source").
  // Returns {text, hits, total}.
  function search(query, scope) {
    var q = String(query || "").trim().toLowerCase()
    if (q === "") return { text: "", hits: 0, total: 0 }
    var pools = []
    if ((scope === "all" || scope === "mem") && memTailText !== "")
      pools.push(memTailText)
    if ((scope === "all" || scope === "log") && logTailText !== "")
      pools.push(logTailText)
    if (scope === "all" || scope === "convo") {
      var cl = []
      for (var e = 0; e < convoEntries.length; e++) {
        cl.push("you: " + String(convoEntries[e].prompt || ""))
        cl.push(String(convoEntries[e].reply || ""))
      }
      if (cl.length > 0) pools.push(cl.join("\n"))
    }
    var hits = []
    var total = 0
    for (var p = 0; p < pools.length; p++) {
      var lines = pools[p].split("\n")
      total += lines.length
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].toLowerCase().indexOf(q) !== -1) hits.push(lines[i])
      }
    }
    if (total === 0)
      return { text: "the searched sources are empty — nothing to match against",
               hits: 0, total: 0 }
    return { text: hits.length > 0 ? hits.join("\n")
             : "no matches for '" + query + "'",
             hits: hits.length, total: total }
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
