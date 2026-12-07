# Plugin kinds and the host contract (Omarchy 4.6)

Verify against the installed runtime before relying on a detail: `$OMARCHY_PATH/shell/shell.qml` (loading, injection, IPC), `Ui/PluginBarApi.qml` (the bar facade), `services/PluginShellApi.qml` (the shell facade), `services/PluginRegistry.qml` (manifest rules), and `Ui/qmldir` (exported types).

## Kinds

| Kind | `entryPoints` key | Root type | Lifecycle the shell calls | Closest built-in to read |
|---|---|---|---|---|
| `bar-widget` | `barWidget` | `BarWidget` (or `Panel` for button + popup) from `qs.Ui` | none required; summon/hide need `opened`, `open()`, `close()` | `plugins/panels/clock/BarWidget.qml`, `plugins/menu/BarWidget.qml`, `plugins/services/media/BarWidget.qml` |
| `panel` | `panel` | plain `Item` holding a `PanelWindow`/`OverlayWindow` | `open(payloadJson)`, `close()`, `property bool opened` | `plugins/osd/Osd.qml`, `plugins/panels/fingerprint/Panel.qml` |
| `overlay` | `overlay` | plain `Item` holding an `OverlayWindow` | same as panel | `plugins/emojis/Emojis.qml`, `plugins/clipboard/`, `plugins/reminders/` |
| `menu` | `menu` | plain `Item` | same as panel; the shell facade adds `appLibrary` | `plugins/menu/Menu.qml` |
| `service` | `service` | plain `Item` (no UI) | created at load; no open/close | `plugins/services/battery/Service.qml`, `plugins/services/media/Service.qml` |
| `bar` | `bar` | full bar replacement | `summonBarWidget`, `hideBarWidget`, `isBarWidgetOpen`, `panelWidgetIdAt`, `cycleBackground`, `drawn`, `widgetSpans`, … | `plugins/bar/Bar.qml` (`omarchy plugin clone omarchy.bar`) |

- One plugin may declare several kinds (`["service","bar-widget","overlay"]`); each needs its own entry point. `omarchy plugin validate` fails with `kind '<k>' requires an 'entryPoints.<ep>' to load`.
- When a plugin is both a bar widget and a panel, overlay, or menu, `summon` goes to the panel-type entry (and delivers the payload), not the widget. Only one loader kind is used, in the order panel > overlay > menu.
- A panel nested inside a bar widget (the clock pattern: `BarWidget` + `Loader { source: "Panel.qml" }`) is part of the bar-widget kind. Don't also declare `panel` for it.
- Load order on every registry change: services, then panels, then bar widgets. Services load synchronously; widgets load asynchronously. A bar widget that is enabled but not placed on the bar is never compiled.
- `keepLoaded: true` (a top-level manifest key) keeps a panel, overlay, or menu alive across summon/hide, and keeps a service across `reloadPlugins`. A kept service's code then reloads only on a shell restart. Without it, `hide` destroys the entry item.

Starter files for service + bar widget + overlay are in `assets/templates/` (`manifest.json`, `Service.qml`, `BarWidget.qml`, `Overlay.qml`, `Bridge.js`). They pass validate and the qmllint step and were exercised live in the 4.6 shell.

## What a third-party plugin receives

Facades are API boundaries, not a sandbox: visual plugins share the shell's QML scene. Still, use only what the facades give you.

**Bar widget roots**: the host sets these properties only if the root declares them, and sets them again when they change, so bind to them:

- `bar`: a **PluginBarApi**, not the host bar.
  - Properties: `foreground`, `barForeground` (wallpaper-aware text color for transparent bars, the 4.6 default; use it), `background`, `urgent`, `fontFamily`, `position`, `vertical`, `barSize`, `barHidden`, `sessionLocked`, `transparent`, `shell`, `activePopout`, `layoutConfig`.
  - Functions: `run(cmd)`, `showTooltip`, `hideTooltip`, `requestPopout`, `releasePopout`, `switchPanelFrom`, `registerClickTarget`, `moduleWidgets(ownId)`.
  - Not available: `barSizeFor`, `settings`, or any host object.
- `moduleName`, `settings`, `fixedEdge`, `inTraySection`.
- `underFullscreen`: only if the root declares `readonly property bool acceptsUnderFullscreen: true`. Use it to pause timers and animation while a fullscreen window covers the bar.

**Panel, overlay, menu, and service roots**: the host injects whichever of `omarchyPath`, `shell`, `manifest`, `pluginRegistry`, and `barWidgetRegistry` the root declares. Panel, overlay, and menu roots also get `service` (their own plugin's service). Declare `property var shell: null` and the others so the injection lands.

**`shell` (PluginShellApi)**, scoped to the plugin's own id:

- `serviceFor(ownId)`, `summon(ownId, payloadJson)`, `hide(ownId)`, `toggle(ownId, payloadJson)`, `isPluginOpen(ownId)`, `updateEntryInline(ownId, settings)`.
- `bar`: a scalar view with `barSize`, `barSizes`, `barSizeFor(screenName)`, `position`, `fontFamily`, `barHidden`. Use it to keep independent windows clear of the bar.
- `barConfig` (a detached copy), plus `appLibrary` for the menu kind.
- Any call naming another plugin's id returns null or false silently.
- Only the `bar` kind gets the five narrow `firstPartyServiceFor` proxies (`omarchy.idle`, `.media`, `.nightlight`, `.notifications`, `.remote-session`) and `mutateShellConfig`.
- Authentication services (lock, polkit, fingerprint) are never reachable.

## Own service → own widget, panel, overlay

The service instance (the root of `entryPoints.service`) is the plugin's shared state; there is no singleton.

```qml
// bar widget
readonly property var service: (bar && bar.shell ? bar.shell.serviceFor(moduleName) : null) || Bridge.current()
// panel / overlay / menu: declare `property var service: null` (injected), or use shell.serviceFor(manifest.id)
```

Under a third-party replacement bar, `bar.shell.serviceFor()` returns null. The `Bridge.js` `.pragma library` file (one shared instance per plugin folder) is the fallback: the service publishes itself in `Component.onCompleted` and clears itself in `Component.onDestruction`.

## Summon, hide, payloads

- `omarchy-shell shell summon <id> '<json>'` marks the plugin open, loads its panel, overlay, or menu entry, and calls `open(payloadJson)` once per summon. It prints `ok`, or `unknown` for an unknown or disabled id.
- `omarchy-shell shell hide <id>` calls `close()` and unloads the entry (unless `keepLoaded`). `toggle` reads `opened`.
- Closing from inside (Escape, a click outside) must go through `shell.hide(ownId)` (a `dismiss()` function), or the shell still thinks the plugin is open.
- Parse the payload defensively: `try { JSON.parse(payloadJson || "{}") } catch (e) { … }`.
- A bar-widget-only plugin is summonable only if its root has `opened`, `open()`, and `close()`. With one copy per monitor, the copy on the focused monitor answers, and payloads are dropped.
- Popout etiquette: a widget hosting a popup exposes `close()` (and optionally `closeForPopoutSwitch()` and `popoutSwitchClosing`). `PopupCard` and `KeyboardPanel` call `bar.requestPopout` and `bar.releasePopout` themselves, so opening one closes another plugin's popout.

## Bar layout: vertical, transparent, sections

- `vertical` is true for left and right bars. A vertical slot is forced to `barSize` wide and sized by your `implicitHeight`. Shorten labels (icon only, or stacked lines) and lay out within `barSize`.
- `fixedEdge` is `"start"`, `"end"`, or `"center"`: the edge that stays put when the widget grows. Grow away from it.
- Paint text and icons with `bar.barForeground`; `WidgetButton` already does. Hardcoded or theme colors vanish on transparent bars.
- `defaultSection` is one of `left`, `centerBegin`, `center`, `centerEnd`, `tray`, `right`. `"center"` lands in `centerEnd` beside the clock. `tray` shows only inside the tray drawer while `omarchy.tray` is on the bar.

## Settings (bar widgets only)

- A bar widget's `settings` are the inline keys of its `bar.layout` entry in `~/.config/omarchy/shell.json`.
- Read them with `setting("key", fallback)` (a `BarWidget` function) inside bindings.
- To persist, copy `root.settings`, change it, and call `bar.shell.updateEntryInline(moduleName, newSettings)`. That replaces the entry's inline keys.
- Users change them with `omarchy bar set <id> <key> <value> --json`.
- `barWidget.defaults`, `schema`, and `settingsForm` are copied into the registry, but nothing in 4.6 reads them. Always pass a fallback.
- Panels, overlays, menus, and services get no settings. Keep their config in a `FileView` + `JsonAdapter` file under `$XDG_CONFIG_HOME/<plugin>/`, or `$XDG_STATE_HOME/<plugin>/` for state.

## IPC

- Use `ShellIpc` from `qs.Commons`, not a raw `IpcHandler`. It answers on omarchy-shell's fast socket and keeps only one live copy per target (bar widgets exist once per monitor; raw duplicates trigger Quickshell warnings).
- Name the target after the plugin id. Type every argument and return value (`function refresh(): void`, `function status(): string`); untyped functions aren't registered.
- Call it with `omarchy-shell <target> <method> [args]`, and list targets with `qs ipc -p "$OMARCHY_PATH/shell" show`.
- `Panel` (`qs.Ui`) already exposes `open`, `close`, `show`, `hide`, and `toggle` on `ipcTarget` unless `manageIpc: false`. With it false, declare your own `ShellIpc` for extra methods.
- Bar widgets relay to every monitor's copy with `broadcast("method")`.

## Commands and processes

- `bar.run(cmd)` runs `bash -lc <cmd>`: a shell string. Never concatenate untrusted values into it.
- For commands with arguments, use `Util.execArgv(["prog", arg1, arg2])` (`qs.Commons`), which is detached with literal args, or a Quickshell `Process` with an argv `command` (see quickshell.md). `Util.shellQuote(v)` exists for the rare case where a string is unavoidable.
- Never launch `quickshell`/`qs` from a plugin.

## Hot reload and logs

- Saving under `~/.config/omarchy/plugins/` triggers a reload (inotify, 150 ms debounce; logs `Local plugin changed: <dir>`). inotify doesn't traverse symlinks, so with the ghq-clone symlink layout, run `omarchy-shell shell reloadPlugins` after edits.
- Observed on 4.6.0: edited **service** entries kept running the old code after an in-folder save, `reloadPlugins`, `rescanPlugins`, and disable then enable, whether the folder was a symlink or a real directory. Confirm the new code is live, for example with a version string logged in `Component.onCompleted`. If it isn't, ask the user before running `omarchy restart shell`.
- `rescanPlugins` only adds, updates, and drops plugins, and leaves running ones alone.
- Logs: `qs log -p "$OMARCHY_PATH/shell" -t 200 --no-color`. Plugin errors appear as `WARN scene: qs:///…/<file>.qml[line:col]: …`. Every plugin folder also logs a harmless `Module path "<dir>" is outside of the config folder`.
