// Omarchy host: the plugin's service entry mounts the shared UI inside
// omarchy-shell and feeds it Omarchy's theme. The repo root also holds
// manifest.json (entryPoints.service: "Service.qml") and the standalone shell.qml.
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "ui"

Item {
  id: root

  property var shell: null
  property var manifest: null

  ExampleUi {
    standalone: false
    background: Commons.Color.menu.background
    foreground: Commons.Color.menu.text
    fontFamily: Style.font.family
  }
}
