# Dual-host plugins: one UI, standalone Quickshell or omarchy-shell

Use this when the same UI must also run on machines without Omarchy ("update our quickshell config"). Inside Omarchy, only the plugin runs: never start the standalone host from the plugin, and never run both at once.

## Layout

The repo root is the plugin (the marketplace allows exactly one `manifest.json`, at the root, and no symlinks):

```
<repo>/
  manifest.json        # entryPoints point at the root entry files
  Service.qml          # Omarchy host: mounts ui/ inside omarchy-shell, passes Omarchy's theme in
  BarWidget.qml        # optional Omarchy-only widget
  shell.qml            # standalone host: `quickshell -p <repo>` (or ~/.config/quickshell/<name> → <repo>)
  ui/
    ExampleUi.qml      # shared module: QtQuick, Quickshell, Quickshell.* and relative imports only
    qmldir             # optional; needed for singletons in ui/ (`singleton Store 1.0 Store.qml`)
  README.md  LICENSE
```

Starter files: `assets/templates/dual-host/` (`shell.qml`, `Service.qml`, `ui/ExampleUi.qml`). They lint clean and validate with a `service` manifest.

## Rules

- **No `qs.*` in `ui/`.** Inside omarchy-shell, `qs.` resolves to `$OMARCHY_PATH/shell`; standalone, it resolves to the repo root, which has no `Commons`. Pass theme values (`background`, `foreground`, `fontFamily`, …) in as properties. Only the Omarchy entry files import `qs.Commons` (qualified, `Commons.Color.*`) and `qs.Ui`.
- **Import the shared module relatively** (`import "ui"`) from both hosts. Quickshell 0.2+ blocks relative paths above the standalone shell's directory. That's why `shell.qml` sits at the repo root and not in a subfolder that reaches `../ui`.
- **Injected properties are Omarchy-only.** `shell`, `manifest`, and `service` are null standalone, so write the shared UI null-safe. Put IPC on `ShellIpc` in the Omarchy entry and a raw `IpcHandler` in `shell.qml`, both delegating to the same functions in `ui/`.
- **Pragmas** (`//@ pragma UseQApplication`, `ShellId`, `Env`, …) go at the top of `shell.qml` only. Plugin files ignore them.
- **Windows** in `ui/` are raw Quickshell (`PanelWindow`, `PopupWindow`, `Variants`), since `KeyboardPanel`, `PopupCard` and `OverlayWindow` are Omarchy-only. Give each a distinct `WlrLayershell.namespace`.
- **State directories:** use explicit `$XDG_STATE_HOME/<name>/` paths. `Quickshell.statePath()` differs between hosts, and with a symlinked standalone config path the shell id changes too, because 0.3 no longer canonicalizes paths.
- **Which host runs** is decided outside the QML. Whatever supervises the standalone host (a daemon, systemd user unit, or autostart) must skip it when `omarchy plugin list --json` shows the plugin enabled.

## Checking

Per the user's rule, the standalone host is lint-only. Lint `shell.qml` and `ui/` with the same qmllint command (verify.md, step 3); they need no `qs` import root. Never launch `quickshell -p <repo>` to test it while omarchy-shell runs. The Omarchy side gets the full verify flow.
