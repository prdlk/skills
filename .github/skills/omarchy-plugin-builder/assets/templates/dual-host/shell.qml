//@ pragma UseQApplication
// Standalone host for machines without Omarchy: `quickshell -p <repo>`.
// Runs only while the Omarchy plugin is not enabled; never start it from the plugin.
import Quickshell
import "ui"

ShellRoot {
  ExampleUi {
    standalone: true
  }
}
