// Ghost Catalog: SOM-DOC-11056 | somacomarchy.tessera | SoMaCoSF
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons

// somacomarchy.tessera as CONTAINER CONTENT (SOM-DOC-11054
// §3, SOM-DOC-11056): the component the panel container loads
// when a tessera instance is displayed. It owns no window and
// no header — the container's chrome carries those — and it
// renders this surface's standing from its own probe: the
// serve's phase, the loaded model, the machine it runs on,
// and the serve log's tail.
//
// The serve lifecycle is this surface's own (CT20: tessera
// keeps serve lifecycle ownership, F2), and the act below is
// the panel's own verb — bin/tessera-serve start/stop, the
// same call the standalone panel's buttons make, with the
// probe's recipe and the panel's default backend posture.
// Asking the model is NOT re-implemented here: in the
// container, asks ride the docked conversation box, bound to
// the conversation surface (which starts nothing, CT17).
//
// Declared keys (the registration's container.keys): the
// SOM-DOC-11058 panel map — Ctrl+Shift+S is bound here
// directly (the contained seat carries the serve toggle the
// map names). The rest of the map names acts whose seats
// stay in the standalone panel in v1 (ask, dashboard, log
// view, the update pair on the container's State seat).
//
// The container hands the instance context in through the
// `containerContext` property ({surface, panelId, instanceId,
// sessionUuid, pluginRoot, capabilities}) after loading.
//
// Every text element is a read-only TextEdit with
// selectByMouse (CT7). QML rendering is UNVERIFIED until the
// box, the fleet's standing grade.
Item {
  id: root

  property var containerContext: null

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    return url.replace(/^file:\/\//, "")
  }
  readonly property string servePath: pluginDir + "bin/tessera-serve"

  property bool serveBusy: false
  property string serveNotice: ""

  Probe {
    id: probe
    intervalSec: 15
  }

  // Opening the seat runs one talk check, so the verdict
  // below is fresh from the operator's own act (the check
  // is a real model generation; it never rides the probe's
  // poll timer).
  Component.onCompleted: probe.runLaneCheck()

  readonly property bool serving: probe.state === "serving"
  readonly property bool canStart: probe.state === "stopped"
    && !probe.starting

  Shortcut {
    sequence: "Ctrl+Shift+S"
    onActivated: root.toggleServe()
  }

  function toggleServe() {
    if (serveBusy) return
    serveBusy = true
    if (serving) {
      serveNotice = "stopping the serve…"
      serveProcess.command = [servePath, "stop"]
    } else {
      serveNotice = "starting the serve…"
      serveProcess.command = probe.recipe
        ? [servePath, "start", probe.recipe, "auto"]
        : [servePath, "start"]
    }
    serveProcess.running = true
  }

  Process {
    id: serveProcess
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        root.serveBusy = false
        root.serveNotice = "serve act returned — the standing "
          + "above re-reads from the probe."
        probe.refresh()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: function (text) {
        var line = String(text || "").trim().split("\n")[0]
        if (line)
          root.serveNotice = line
      }
    }
  }

  Flickable {
    anchors.fill: parent
    contentWidth: width
    contentHeight: col.implicitHeight
    clip: true
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    ColumnLayout {
      id: col
      width: parent.width
      spacing: Style.space(8)

      TextEdit {
        Layout.fillWidth: true
        text: "Tessera — the local model serve: whether the "
          + "server is up, what it is serving, and the machine "
          + "it runs on. The serve's lifecycle lives on this "
          + "surface; every other surface asks, this one hosts."
        readOnly: true
        selectByMouse: true
        color: Color.foreground
        font.pixelSize: Style.font.body
        wrapMode: TextEdit.Wrap
      }

      TextEdit {
        Layout.fillWidth: true
        visible: root.containerContext !== null
        text: root.containerContext
          ? "instance " + String(root.containerContext.instanceId)
            + " · session "
            + String(root.containerContext.sessionUuid)
            + " · panel " + String(root.containerContext.panelId)
          : ""
        readOnly: true
        selectByMouse: true
        color: Color.accent
        font.pixelSize: Style.font.caption
        wrapMode: TextEdit.Wrap
      }

      TextEdit {
        Layout.fillWidth: true
        text: probe.status
          ? "Serve — " + probe.state
            + (probe.starting ? " (a start is in flight)" : "")
            + (probe.modelLabel
               ? " · serving " + probe.modelLabel : "")
            + " · port " + String(probe.port)
            + (probe.deviceLabel
               ? " · " + probe.deviceLabel : "")
            + (probe.version
               ? " · tesserax " + probe.version : "")
          : "Serve — no probe reading yet."
        readOnly: true
        selectByMouse: true
        color: Color.foreground
        font.pixelSize: Style.font.body
        wrapMode: TextEdit.Wrap
      }

      // The talk verdict (forma 0.4.4's contract,
      // bin/tessera-lane): health answering is not the model
      // answering — this line is the exchange's own evidence,
      // with its age. "serving" is claimed only when a real
      // minimal exchange returned an answer.
      TextEdit {
        Layout.fillWidth: true
        text: "Talk — " + probe.laneState
          + (probe.laneState === "serving"
              ? " — a minimal exchange with "
                + (probe.laneModel || "the model") + " answered"
              : probe.laneReason
                ? " — " + probe.laneReason : "")
          + (probe.laneCheckedAt
              ? " · checked " + probe.laneCheckedAt : "")
        readOnly: true
        selectByMouse: true
        color: probe.laneState === "serving" ? "#C9A227"
          : Color.foreground
        font.pixelSize: Style.font.body
        wrapMode: TextEdit.Wrap
      }

      TextEdit {
        Layout.fillWidth: true
        visible: !!probe.hostLine || !!probe.gpuLine
          || !!probe.sizeLine
        text: [probe.hostLine, probe.gpuLine, probe.sizeLine]
          .filter(function (s) { return !!s }).join("\n")
        readOnly: true
        selectByMouse: true
        color: Color.foreground
        font.pixelSize: Style.font.caption
        wrapMode: TextEdit.Wrap
      }

      TextEdit {
        Layout.fillWidth: true
        visible: probe.error !== ""
        text: probe.error
        readOnly: true
        selectByMouse: true
        color: Color.accent
        font.pixelSize: Style.font.caption
        wrapMode: TextEdit.Wrap
      }

      RowLayout {
        spacing: Style.space(8)
        Button {
          text: root.serveBusy
            ? "Working…"
            : (serving ? "Stop serve" : "Start serve")
          enabled: !root.serveBusy
            && (serving || root.canStart)
          onClicked: root.toggleServe()
        }
        Button {
          text: probe.laneCheckRunning ? "Checking…" : "Talk check"
          enabled: !probe.laneCheckRunning
          onClicked: probe.runLaneCheck()
        }
        TextEdit {
          Layout.fillWidth: true
          text: root.serveNotice
          visible: root.serveNotice !== ""
          readOnly: true
          selectByMouse: true
          color: Color.accent
          font.pixelSize: Style.font.caption
          wrapMode: TextEdit.Wrap
        }
      }

      TextEdit {
        Layout.fillWidth: true
        visible: probe.logTailText !== ""
        text: "Serve log — the tail:\n" + probe.logTailText
        readOnly: true
        selectByMouse: true
        color: Color.foreground
        font.pixelSize: Style.font.caption
        wrapMode: TextEdit.Wrap
      }

      TextEdit {
        Layout.fillWidth: true
        text: "The full panel (install, machine checks, the "
          + "desk, the ask field) stays in the standalone "
          + "panel in v1; this seat is the serve's standing "
          + "plus its one lifecycle act. The serve log is "
          + "this surface's declared artifact — the "
          + "container's door below lists and opens it. The "
          + "memory log (mem.jsonl) is deliberately not "
          + "declared: it is the store's import source, and "
          + "its story belongs to the Memory surface."
        readOnly: true
        selectByMouse: true
        color: Color.foreground
        font.pixelSize: Style.font.caption
        wrapMode: TextEdit.Wrap
      }
    }
  }
}
