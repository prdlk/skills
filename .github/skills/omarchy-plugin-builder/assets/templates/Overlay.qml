// Overlay entry point (kind "overlay"; a "panel" or "menu" entry has the same
// contract). The shell loads it on summon and calls open(payloadJson); hide calls
// close(). Without keepLoaded the item is destroyed after hide.
import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  // Injected by omarchy-shell when declared.
  property var shell: null
  property var manifest: null
  property var service: null

  property bool opened: false
  property string mode: "default"

  function open(payloadJson) {
    var payload = {}
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = {} }
    root.mode = typeof payload.mode === "string" ? payload.mode : "default"
    root.opened = true
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  // Closing from inside: tell the shell, so its open state and Loader follow.
  function dismiss() {
    root.opened = false
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide(root.manifest ? root.manifest.id : "io.github.prdlk.example")
  }

  OverlayWindow {
    id: overlay
    shown: root.opened
    WlrLayershell.namespace: "io-github-prdlk-example"

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    Rectangle {
      id: card
      anchors.centerIn: parent
      width: Style.space(360)
      height: content.implicitHeight + Style.spacing.panelPadding * 2
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      border.width: 0

      MouseArea { anchors.fill: parent }

      PanelKeyCatcher {
        id: keyCatcher
        anchors.fill: parent
        onCloseRequested: root.dismiss()

        Column {
          id: content
          anchors.fill: parent
          anchors.margins: Style.spacing.panelPadding
          spacing: Style.space(8)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.service ? root.service.status : ""
            color: Commons.Color.menu.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            wrapMode: Text.WordWrap
          }
        }
      }
    }
  }
}
