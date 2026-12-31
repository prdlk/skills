// Bar widget entry point (kind "bar-widget"). One copy per monitor's bar.
// `bar` is a PluginBarApi facade for third-party plugins, not the host bar.
import QtQuick
import qs.Ui
import "Bridge.js" as Bridge

BarWidget {
  id: root
  moduleName: "io.github.prdlk.example"

  // Own service only: serviceFor() returns null for any other id.
  readonly property var service: (bar && bar.shell ? bar.shell.serviceFor(moduleName) : null) || Bridge.current()
  readonly property string status: service ? service.status : ""

  // Opt in to learn when a fullscreen window covers this bar; pause work then.
  readonly property bool acceptsUnderFullscreen: true

  // Per-entry settings from shell.json (bar widgets only), with defaults.
  readonly property bool compact: setting("compact", false) === true

  // Summon/hide for a bar-widget-only plugin need opened/open()/close().
  // This plugin also declares an overlay, so `omarchy-shell shell summon <id>`
  // opens the overlay instead; the widget toggles it through the shell facade.
  readonly property bool opened: bar && bar.shell ? bar.shell.isPluginOpen(moduleName) : false
  function open() { if (bar && bar.shell) bar.shell.summon(moduleName, "{}") }
  function close() { if (bar && bar.shell) bar.shell.hide(moduleName) }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // Vertical bars give the widget barSize of width: keep the label short there.
    text: root.vertical || root.compact ? "\u{F0954}" : "\u{F0954} " + (root.status || "…")
    tooltipText: root.status
    active: root.service ? root.service.error !== "" : false
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.service) root.service.refresh()
      } else if (root.opened) {
        root.close()
      } else {
        root.open()
      }
    }
  }
}
