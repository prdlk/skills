# Quickshell inside plugins (Quickshell 0.3.2)

Docs: https://quickshell.org/docs/v0.3.0/ (`/docs/` itself is a 404; Context7 has no Quickshell library). Prefer Omarchy's wrappers (`qs.Ui`, `qs.Commons`) where they exist, and use Quickshell directly for I/O, system services, and windows Omarchy doesn't wrap.

## I/O (`import Quickshell.Io`)

**Process**: `command` is an argv list, not a shell string.

```qml
Process {
  id: proc
  command: ["git", "-C", root.repo, "status", "--porcelain"]   // each arg separate; never ["sh","-c", untrusted]
  stdout: StdioCollector { onStreamFinished: root.output = this.text }   // whole output, one-shot commands
  stderr: StdioCollector { onStreamFinished: root.error = this.text.trim() }
  onExited: function(exitCode) { root.busy = false }
}
// start: proc.running = true   (or proc.exec(["cmd","arg"]) to swap the command and start)
```

- `running` defaults to false. Setting it false sends SIGTERM; use `signal(9)` for SIGKILL. The process is killed on shell reload unless started with `startDetached()`.
- Command, environment, and workingDirectory changes made while it runs apply to the next start.
- `environment: ({ VAR: "v", DROP: null })` (the parentheses are required). Also `clearEnvironment`, `workingDirectory`, and `stdinEnabled` with `write()`.
- Use `SplitParser { onRead: line => … }` (default `splitMarker` `"\n"`) for long-running streams such as event listeners.
- One process per plugin, not per widget copy: run it in the service, not in a per-monitor bar widget.
- `Quickshell.execDetached([...])` is fire-and-forget with argv. Detached output is hidden.

**FileView + JsonAdapter**: small files and config.

```qml
FileView {
  path: Quickshell.env("HOME") + "/.config/example/config.json"   // relative paths resolve against Quickshell's cwd, not the QML file
  watchChanges: true
  onFileChanged: reload()
  onAdapterUpdated: writeAdapter()
  JsonAdapter {
    property int intervalSec: 300
    property list<string> hosts: []
  }
}
```

- `preload`, `atomicWrites`, and `printErrors` all default to true. `blockLoading: true` freezes the UI until the file loads; use it only for config needed before any window exists.
- Write with `setText(s)` or `writeAdapter()`. Signals: `loaded`, `loadFailed`, `saved`, `saveFailed`.
- For a file next to the QML, use `Qt.resolvedUrl("data.json")`. For a script inside the plugin: `Qt.resolvedUrl("bin/tool").toString().replace(/^file:\/\//, "")`.
- Inside omarchy-shell, `Quickshell.dataPath()`, `statePath()`, and `cachePath()` point at Omarchy's shell directories, not the plugin's. Use `$XDG_STATE_HOME/<plugin>/` and friends explicitly.

**Socket / SocketServer**: Unix sockets with a `parser` (SplitParser). Call `flush()` after writing.

**IpcHandler**: in Omarchy, use `ShellIpc` (kinds.md). Typed args (`string`, `int`, `bool`, `real`, `color`), at most 10; typed return (`void`, …). Debug with `qs ipc -p "$OMARCHY_PATH/shell" show|call|listen|prop get`.

## System services

Plugins may import these directly; the built-ins and installed marketplace plugins do. Their list models are ObjectModels: bind `model: X.items` in a Repeater/ListView, or read `.values` for a JS list (`model.values[i]` is reactive, `model[i]` isn't). Guard against null: `Mpris.players ? Mpris.players.values : []`.

| Module | Key API | Notes |
|---|---|---|
| `Quickshell.Hyprland` | `Hyprland.focusedWorkspace`, `.focusedMonitor`, `.activeToplevel`, `.workspaces`, `.monitors`, `.toplevels`, `dispatch(str)`, `rawEvent`, `refresh*()`; `GlobalShortcut { appid; name; onPressed }` | Many changes send no event; call `refresh*()`. A GlobalShortcut's appid+name must be unique across the session; bind with `bind = MODS, KEY, global, <appid>:<name>` |
| `Quickshell.Services.Mpris` | `Mpris.players`; player `trackTitle`, `trackArtist`, `trackArtUrl`, `isPlaying`, `canControl`, `togglePlaying()`, `next()` | Check `canX`/`xSupported`. `position` isn't reactive: emit `player.positionChanged()` from a Timer/FrameAnimation while playing |
| `Quickshell.Services.Pipewire` | `Pipewire.defaultAudioSink`/`Source`, `preferredDefaultAudioSink`, `nodes`; `node.audio.volume`/`muted` | Bind nodes first: `PwObjectTracker { objects: sink ? [sink] : [] }`, or the audio props stay invalid. Setting them changes system state |
| `Quickshell.Services.UPower` | `UPower.displayDevice` (`percentage`, `state`, `isLaptopBattery`, `timeToEmpty`), `UPower.onBattery`; `PowerProfiles.profile` | Needs upowerd; power-profiles-daemon for PowerProfiles |
| `Quickshell.Services.SystemTray` | `SystemTray.items`; item `icon`, `title`, `activate()`, `secondaryActivate()`, `menu` | Referencing the singleton starts tracking |
| `Quickshell.Networking` (new in 0.3) | `Networking.devices`, `.wifiEnabled`, `.connectivity` (`NetworkConnectivity.Full`); device `networks`; network `connect()`, `disconnect()` | NetworkManager only |
| `Quickshell.Services.Notifications` | `NotificationServer` | **Don't create one.** Omarchy already owns `org.freedesktop.Notifications` |
| `Quickshell.Wayland` | `WlrLayershell.layer`/`.keyboardFocus`/`.namespace`, `IdleInhibitor`, `IdleMonitor` | Set `namespace` (unique, plugin-derived) so Hyprland layer rules can target the surface |

## Windows

Omarchy wrappers come first:

| Need | Use |
|---|---|
| Popup card from a bar widget | `PopupCard` (`qs.Ui`) |
| Keyboard-driven panel anchored to a bar button | `KeyboardPanel` + `PanelKeyCatcher` |
| Fullscreen surface (scrim, centered card) | `OverlayWindow` (`shown:` not `visible:`; defaults to the Overlay layer and Exclusive keyboard) |
| Anything else (a floating HUD, an edge strip, per-screen windows) | raw `PanelWindow` |

Raw `PanelWindow` and `PopupWindow`:

- `PanelWindow { anchors.top: true; anchors.right: true; implicitWidth: …; implicitHeight: …; color: "transparent"; exclusionMode: ExclusionMode.Ignore }`. Setting `width`/`height` is deprecated; use `implicitWidth`/`implicitHeight`.
- A window that starts opaque can't turn transparent later. Use `color: "transparent"`, with `border.width: 0` on inner transparent Rectangles.
- `mask: Region { item: card }` makes only `card` clickable.
- `PopupWindow` positions through `anchor.window` / `anchor.item` + `anchor.rect.x/y`. `parentWindow`/`relativeX` are deprecated. `grabFocus: true` dismisses it on an outside click.
- Per screen: `Variants { model: Quickshell.screens; PanelWindow { required property var modelData; screen: modelData } }` (`model:`, not `variants:`). Keep Process and Timer outside the delegate.
- `LazyLoader` builds non-Item components (windows) between frames; use `Loader` for Items.
- Keep `WlrKeyboardFocus.Exclusive` brief. Never use it for lock screens.

## Structure and pragmas

- `pragma Singleton` + a `Singleton {}` root for shared state in a standalone config. Inside Omarchy, state belongs in the plugin's service.
- `PersistentProperties { reloadableId: "<unique>"; property bool x }` keeps state across hot reloads.
- `SystemClock { precision: SystemClock.Minutes }`: use `date`, not `new Date()`.
- `//@ pragma …` instance pragmas (UseQApplication, Env, IconTheme, ShellId, DataDir, …) only work at the top of a standalone root `shell.qml`. In plugin files they have no effect.
- Version gates: `Quickshell.hasVersion(0, 3)` at runtime, or `//@ if hasVersion(0, 3)` … `//@ endif`.

## Renames that trip up older tutorials (0.2/0.3)

- `import "root:/…"` became `import qs.<path>`.
- `Quickshell.shellRoot`/`configDir` became `shellDir`, and `configPath()` became `shellPath()`.
- Relative paths outside the shell directory are blocked.
- `qs msg` became `qs ipc call`.
- PopupWindow's `parentWindow`/`relativeX/Y` became `anchor.*`.
- Config paths are no longer canonicalized, so a symlinked config gets a different shell id and data dirs.
- IPC calls only reach instances on the current display unless you pass `--any-display`.

## qs CLI (debugging)

```sh
qs list --all -j                                         # running instances (config_path, pid, id)
qs log -p "$OMARCHY_PATH/shell" -t 200 --no-color        # Omarchy shell log; -f to follow
qs ipc -p "$OMARCHY_PATH/shell" show                     # live IPC targets and typed functions
qs ipc -p "$OMARCHY_PATH/shell" call <target> <fn> [args]
```

Never run `qs kill` against the Omarchy shell.
