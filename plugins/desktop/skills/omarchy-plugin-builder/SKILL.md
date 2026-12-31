---
name: omarchy-plugin-builder
description: Builds Omarchy 4.5/4.6+ shell plugins of any kind (bar-widget, panel, overlay, menu, service, full bar) as marketplace-ready git repos created with the user's ghn function, plus dual-host UIs that also run as a standalone Quickshell config. Covers the PluginBarApi/PluginShellApi facades, Quickshell I/O, services and IPC, qmllint and validation, the marketplace security baseline, and live lifecycle checks in the running omarchy-shell. Use for "make an omarchy plugin", "update our quickshell config", or making a plugin 4.6- or marketplace-compatible; pairs with omarchy-make-plugin (theme, i18n, motion, text safety), and not for moving widgets on the bar (the omarchy skill) or submitting to the marketplace.
---

# Omarchy plugin builder

An Omarchy plugin is a folder of QML that runs inside the single long-lived `omarchy-shell` Quickshell process, unsandboxed, with the user's permissions. This skill builds one as its own git repo (created with `ghn`), linked into `~/.config/omarchy/plugins/<id>`, compatible with Omarchy 4.5/4.6+ and ready for the marketplace (but never submitted).

Written against Omarchy 4.6.0, Quickshell 0.3.2 and Qt 6.12. **The installed runtime is the authority.** Before writing code, run `omarchy version` and read these:

- `skill://omarchy-make-plugin`: Omarchy's own skill, which ships with Omarchy. Follow it for `WidgetButton`/`PopupCard` styling, Nerd Font icons, i18n with `Commons.Translations`, motion with `Style.duration`, and the `Text.PlainText` safety rules. This skill doesn't repeat them.
- `$OMARCHY_PATH/shell/Ui/PluginBarApi.qml`, `$OMARCHY_PATH/shell/services/PluginShellApi.qml`, and `$OMARCHY_PATH/shell/Ui/qmldir`.
- The closest built-in under `$OMARCHY_PATH/shell/plugins/` (see the table in [references/kinds.md](references/kinds.md)).
- `docs/omarchy-shell.md` isn't installed. If needed, fetch https://raw.githubusercontent.com/omacom/omarchy/quattro/docs/omarchy-shell.md.

If any of these disagree with this skill, follow the installed source and tell the user.

## Rules

- Never start a second Quickshell process from a plugin (`quickshell`, `qs`, or a standalone host), and never `qs kill` the Omarchy shell.
- Use only the scoped facades: `bar` (PluginBarApi), `shell` (PluginShellApi), and the injected `service`. Never walk parents into host objects, call other plugins' or `omarchy.*` services, or touch authentication services. `serviceFor()` only returns your own.
- Qt 6.12 shadows bare `Color`. Always `import qs.Commons as Commons` and write `Commons.Color.*`. Unqualified `Style`, `Util` and `Border` are fine.
- Never edit anything under `$OMARCHY_PATH`. Never edit or remove plugins this task didn't create.
- Bind untrusted text (files, network, command output, IPC) with `textFormat: Text.PlainText`.
- Never splice untrusted values into `bar.run(...)` (a `bash -lc` string) or `sh -c`. Use `Util.execArgv([...])` or a `Process` argv list.
- No `curl | sh`, unpinned `cargo install --git` or remote git builds, `NOPASSWD` wildcards, or `/tmp` PID files. Keep runtime state in `$XDG_RUNTIME_DIR` or `$XDG_STATE_HOME`.
- No symlinks inside the repo, and exactly one `manifest.json`, at its root.
- Support vertical, transparent and six-section bars (see [references/kinds.md](references/kinds.md)).
- Don't publish: never make the repo public or file marketplace issues unless the user asks. Don't commit or push unless asked.

## Workflow

Track these steps with `todo`.

### 1. Name and org

Get the orgs with `ghn --orgs`, which prints `<org>\t<host>` lines; if `ghn` is missing, ask for a target directory instead. Then ask with one `ask` form:

- **Plugin name**: a text input, kebab-case `[a-z0-9-]`. It becomes the repo name.
- **Org**: a `<select>` with one `<option value="<org>">` per line, labelled `<org> (<host>)`. Preselect `prdlk`.
- **What it should do**: a textarea, unless the request already says.
- **Kinds**: checkboxes for `bar-widget`, `panel`, `overlay`, `menu`, `service`, `bar`. Preselect your recommendation from the description (see "Choose kinds" below).
- **Dual-host**: a checkbox, "also runs as a standalone Quickshell config". Preselect it only when the user mentioned Quickshell configs.

Plugin ID: `io.github.<org>.<name>` for github.com orgs, `codes.prad.<org>.<name>` for prad.codes orgs. Lowercase, with `-` allowed.

### 2. Create the repo with ghn

```sh
dir=$(fish -c "ghn $org/$name; and pwd")      # the fish wrapper creates <org>/<repo> (private) and cds into the ghq clone
```

`ghn` creates the repo on the org's host (`gh` or `gt`), clones it with ghq to `$(ghq root)/<host>/<org>/<name>`, and prints the directory.

- If the org exists on both hosts, `ghn` opens a `gum` picker, which needs a terminal. Ask the user to run `ghn <org>/<name>` themselves, then continue in that directory.
- If `ghn` fails (the repo already exists, or auth is missing), show its error and stop.

Then link the clone into the plugins directory:

```sh
ln -sfn "$dir" "$HOME/.config/omarchy/plugins/$ID"
```

The ghq clone is the source of truth: edit, lint, commit and push there. omarchy-shell loads the symlinked folder. Two consequences:

- Run `omarchy plugin validate` on `$dir` itself, not on the link.
- inotify doesn't traverse symlinks, so after edits run `omarchy-shell shell reloadPlugins`. On 4.6.0, edited **service** code kept running the old version even after `reloadPlugins`, disable and enable, or an in-folder save. If a change doesn't show up, ask the user before running `omarchy restart shell` (it restarts their bar).

### 3. Choose kinds

| The plugin… | Kinds |
|---|---|
| shows status in the bar, with an optional popup or panel | `bar-widget` (the popup or panel is nested; don't declare `panel`) |
| has background state, polling, or processes shared by its UI | add `service` |
| is summoned by a key or command as a floating surface | `panel` (HUD or anchored), `overlay` (fullscreen with a scrim), or `menu` (summoned list) |
| replaces the whole bar | `bar` (start from `omarchy plugin clone omarchy.bar`) |

### 4. Scaffold

Start from `assets/templates/` (service + bar widget + overlay, with `Bridge.js`). Copy only the entry files for the chosen kinds, rename the id everywhere (manifest, `moduleName`, ShellIpc targets, `WlrLayershell.namespace`), and adapt them. For a dual-host plugin, also copy `assets/templates/dual-host/` and follow [references/dual-host.md](references/dual-host.md).

Write at the repo root:

- `manifest.json`: `schemaVersion` 1, id, name, version `0.1.0`, author (the org), license `MIT`, description, kinds, entryPoints, and `barWidget` with a valid `defaultSection`.
- `README.md`: the sections in [references/marketplace.md](references/marketplace.md).
- `LICENSE`: MIT, with the current year and the org.
- `.gitignore`: add `.qmlls.ini` and `screenshots-local/` if used.
- `i18n/en.json`: per omarchy-make-plugin.

For an existing built-in to adapt instead, `omarchy plugin clone <omarchy.id> --edit` makes a user copy. Port it into the ghn repo with a new id, and drop `omarchy.clonedFrom`.

### 5. Implement

- The host contract per kind, facades, own-service access, summon and hide payloads, settings, IPC, vertical bars: [references/kinds.md](references/kinds.md).
- Processes, files, system services (Hyprland, Mpris, Pipewire, UPower, SystemTray, Networking), windows, and Quickshell 0.3 pitfalls: [references/quickshell.md](references/quickshell.md).
- Styling, icons, translations, motion and text safety: `skill://omarchy-make-plugin`.

### 6. Verify

Run every step in [references/verify.md](references/verify.md) and fix what it reports:

1. `omarchy plugin validate`
2. the marketplace manifest and layout rules
3. qmllint (with the `qs` import root and Omarchy's `.qmllint.ini`, since the docs' bare `-I $OMARCHY_PATH/shell` resolves nothing)
4. the compat greps (unqualified `Color`, foreign services, a second quickshell, vertical support)
5. the security-baseline greps
6. `omarchy agent look plugin` for bar widgets (horizontal only; check vertical statically and say so)
7. the live lifecycle: reloadPlugins, `plugin list --json`, enable, IPC, summon and hide, and new `qs log` errors under the plugin path

For a dual-host plugin, the standalone side is lint-only.

### 7. Report

Report:

- the repo URL and directory, the plugin id, and the plugins-dir link
- the kinds and files
- each verify step's result, including review-required capabilities and the vertical bar not having been checked visually
- what the user must still decide: making the repo public, the preview image, the first commit and push

## Sources

Distilled on 2026-12-07 from:

- Omarchy Plugins: https://plugins.omarchy.org/publish.html, https://plugins.omarchy.org/develop.html; manual https://omarchy.org/manual/shell-plugins/; spec https://github.com/omacom/omarchy/blob/quattro/docs/omarchy-shell.md
- Installed Omarchy 4.6.0 runtime: `shell/shell.qml`, `Ui/{PluginBarApi,BarWidget,Panel,KeyboardPanel,PopupCard,OverlayWindow,PanelKeyCatcher}.qml`, `services/{PluginRegistry,PluginShellApi}.qml`, `Commons/{ShellIpc,IpcRegistry,Util,Style}.qml`, `.qmllint.ini`, `bin/omarchy-{plugin-validate,plugin-add,shell,agent-look-plugin}`, built-in plugins; `skill://omarchy-make-plugin`
- Quickshell v0.3.0 docs: https://quickshell.org/docs/v0.3.0/ (Quickshell.Io, Quickshell, Hyprland, Services.*, Networking, Wayland, guide, changelog to 0.3.2), plus `qs --help`; Context7 has no Quickshell library
- Marketplace repo omacom/omarchy-plugin-marketplace @110e0f2: SECURITY.md (baseline v3), SUBMISSION.md, VERIFICATION.md, scripts/build-catalog.mjs, scripts/security-baseline-*.mjs, site/assets/js/compat-check.js; examples robzolkos/omarchy-agent-usage, asmyshlyaev177/omarchy-last-session, io.github.mtolhuys.fathom (headless tests)
- Live checks on this machine: validate error messages, qmllint import resolution and strictness, `agent look` limits, a full service + bar widget + overlay lifecycle (enable, ShellIpc, summon, hide, disable) through a symlinked plugins-dir entry, shell.json restored afterwards
- User's `ghn` (fish function wrapping `~/.local/bin/ghn`)
