// Shared UI for both hosts. Imports only QtQuick, Quickshell and relative
// paths: inside omarchy-shell `qs.*` means Omarchy's tree, and the standalone
// host has no qs.Commons, so theme values come in as properties.
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
  id: root

  property bool standalone: false
  property bool shown: standalone
  property color background: "#1e1e2e"
  property color foreground: "#cdd6f4"
  property string fontFamily: "sans-serif"
  property string status: ""

  PanelWindow {
    visible: root.shown
    anchors.top: true
    anchors.right: true
    implicitWidth: 240
    implicitHeight: 48
    color: "transparent"
    WlrLayershell.namespace: "example-ui"
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
      anchors.fill: parent
      radius: 8
      color: root.background

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.status
        color: root.foreground
        font.family: root.fontFamily
      }
    }
  }
}
