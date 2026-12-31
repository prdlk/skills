// Service entry point (kind "service"): the plugin's headless state, created
// before its bar widget and panels. They reach it with
// bar.shell.serviceFor(<own id>) or the injected `service` property.
import QtQuick
import Quickshell.Io
import qs.Commons
import "Bridge.js" as Bridge

Item {
  id: root

  // Injected by omarchy-shell when declared.
  property var shell: null
  property var manifest: null

  readonly property string pluginId: manifest ? manifest.id : "io.github.prdlk.example"
  property string status: ""
  property bool busy: false
  property string error: ""

  function refresh(): void {
    if (busy) return
    busy = true
    probe.running = true
  }

  // argv list: no shell, nothing to quote. Never build this from untrusted text with "sh -c".
  Process {
    id: probe
    command: ["uptime", "-p"]
    stdout: StdioCollector {
      onStreamFinished: root.status = this.text.trim()
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim() !== "") root.error = this.text.trim()
    }
    onExited: function(exitCode) {
      root.busy = false
      if (exitCode !== 0 && root.error === "") root.error = "uptime exited with " + exitCode
    }
  }

  // Runs only while the shell is up; a service should stay cheap when idle.
  Timer {
    interval: 60000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // ShellIpc (not a raw IpcHandler): answers on omarchy-shell's fast socket and
  // stays unique per target. Call: omarchy-shell io.github.prdlk.example refresh
  ShellIpc {
    target: root.pluginId
    function refresh(): void { root.refresh() }
    function status(): string { return root.status }
  }

  // Lets the bar widget find this service under a replacement bar too.
  Component.onCompleted: Bridge.publish(root)
  Component.onDestruction: Bridge.clear(root)
}
