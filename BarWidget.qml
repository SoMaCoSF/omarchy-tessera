import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// somacomarchy.tessera bar widget: one glanceable line of Tessera state.
//
//   serving  -> accent dot + the loaded model's id
//   stopped  -> "tessera" dimmed (binary present, no server answering)
//   missing  -> "tessera" dimmed with a slash (no tesserax on PATH)
//
// Left click summons/hides the panel through the shell's documented IPC
// (omarchy-shell shell toggle <id>). Right click re-probes immediately.
//
// The widget runs its own Probe rather than depending on a service
// lookup: the host contract lets a plugin control its own service, but
// the exact third-party accessor is not yet exercised on hardware, so
// the bridge is the probe script — the same pattern omarchy.agents
// uses with its external updater. See README "Honest seams".
BarWidget {
  id: root
  moduleName: "somacomarchy.tessera"

  readonly property string recipe: setting("recipe", "qwen3-0.6b")
  readonly property int refreshIntervalSec: Number(setting("refreshIntervalSec", 15))

  Probe {
    id: probe
    recipe: root.recipe
    intervalSec: Math.max(root.refreshIntervalSec, 20)
  }

  readonly property bool serving: probe.state === "serving"
  readonly property string label: {
    if (probe.state === "serving")
      return probe.modelLabel !== "" ? probe.modelLabel : "tessera"
    if (probe.state === "missing") return "tessera ✕"
    if (probe.state === "stopped") return "tessera ○"
    return "tessera …"
  }

  visible: true
  implicitWidth: row.implicitWidth + Style.space(14)
  implicitHeight: barSize

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.serving ? "●" : "○"
      color: root.serving ? Color.accent : Qt.darker(root.bar.barForeground, 1.6)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.caption
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.label
      color: root.serving ? root.bar.barForeground : Qt.darker(root.bar.barForeground, 1.45)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
    }
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function (mouse) {
      if (mouse.button === Qt.RightButton) {
        probe.refresh()
      } else {
        Quickshell.execDetached(["omarchy-shell", "shell", "toggle",
                                 "somacomarchy.tessera", "{}"])
      }
    }
  }
}
