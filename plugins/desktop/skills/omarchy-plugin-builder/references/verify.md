# Verify a plugin (Omarchy 4.6)

Run these in order from the repo root (the ghq clone), with `P` set to it. All must pass before you report done.

```sh
P=$(pwd)          # the repo root (ghq clone), not the ~/.config/omarchy/plugins symlink
ID=$(jq -r .id "$P/manifest.json")
```

## 1. Manifest and layout (Omarchy)

```sh
omarchy plugin validate "$P"
```

It exits 0 when valid and prints `omarchy-plugin-validate: <reason>` otherwise. Validate the real repo path. Through the plugins-dir symlink without a trailing slash, it reports `symlinks are not allowed inside a plugin folder: <link>`.

## 2. Marketplace manifest and layout rules

These are stricter than step 1 (marketplace `build-catalog.mjs`). Each line prints a failure; no output means pass:

```sh
jq -r '
  def need(f): if (.[f] | type) != "string" or (.[f] | length) == 0 then "manifest: \(f) is required" else empty end;
  def max(f; n): if (.[f] // "" | length) > n then "manifest: \(f) longer than \(n)" else empty end;
  need("id"), need("name"), need("version"), need("author"), need("description"),
  max("id"; 128), max("name"; 120), max("version"; 64), max("author"; 120), max("description"; 500), max("license"; 120),
  (if .schemaVersion != 1 then "manifest: schemaVersion must be 1" else empty end),
  (if (.id | test("^[a-z0-9][a-z0-9._-]*$") | not) or (.id | contains("..")) then "manifest: id must be lowercase [a-z0-9._-]" else empty end),
  (if .id | startswith("omarchy.") then "manifest: omarchy.* is reserved" else empty end),
  (.kinds[]? | select(IN("bar","bar-widget","menu","overlay","panel","service") | not) | "manifest: unsupported kind \(.)")
' "$P/manifest.json"
ls "$P" | grep -qiE '^readme(\.[^/]+)?$'                  || echo "layout: root README missing"
ls "$P" | grep -qiE '^(licen[cs]e|copying)(\.[^/]+)?$'    || echo "layout: root LICENSE missing"
[ "$(git -C "$P" ls-files | grep -cE '^([^/]+/)?manifest\.json$')" = 1 ] || echo "layout: exactly one manifest.json, at the root"
git -C "$P" ls-files -s | awk '$1 == "120000" {print "layout: symlink " $4}'
ls "$P" | grep -iE '^preview\.' | grep -viE '^preview\.(png|jpe?g|webp|avif)$' | sed 's/^/layout: bad preview name /'
```

A preview is optional, at most 50 MiB and 40 megapixels. The README must cover install, usage, dependencies, and removal (see marketplace.md).

## 3. QML lint

The docs' `qmllint -I "$OMARCHY_PATH/shell" …` does not resolve `qs.*` and exits 0 anyway. Use an import root that contains `qs`, plus Omarchy's own lint settings, which have to sit above the linted files:

```sh
L=$(mktemp -d)
ln -s "$OMARCHY_PATH/shell" "$L/qs"
cp "$OMARCHY_PATH/shell/.qmllint.ini" "$L/.qmllint.ini"
mkdir "$L/plugin" && git -C "$P" ls-files -z '*.qml' '*.js' | (cd "$P" && xargs -0 cp --parents -t "$L/plugin")
fail=0
while IFS= read -r -d '' f; do
  /usr/lib/qt6/bin/qmllint -I "$L" "$f" || fail=1
done < <(find "$L/plugin" -name '*.qml' -not -path '*/tests/*' -print0)
rm -rf "$L"; [ $fail = 0 ] && echo "qmllint: ok"
```

- `qmllint` isn't on PATH. It lives at `/usr/lib/qt6/bin/qmllint`.
- The copied ini sets `MaxWarnings=0` (any warning exits 255) and switches off the categories Omarchy's own code can't satisfy (unqualified access, missing property, …). Omarchy's built-in plugins lint clean in this mode. Without it, they produce dozens of warnings.
- Unused imports fail. Unknown types and bad imports fail.
- This mode does **not** catch the Qt 6.12 unqualified-`Color` bug. Step 4 does.
- A dual-host repo lints the same way. Its standalone `shell.qml` and `ui/` import nothing from `qs.*`, so they need no extra root.

## 4. Compatibility rules (marketplace compat checker)

Each match is a failure unless noted:

```sh
q() { git -C "$P" ls-files -z '*.qml' '*.js' | (cd "$P" && xargs -0 grep -nHP "$@") ; }
# Qt 6.12 shadows bare Color: qualify with `import qs.Commons as Commons` + Commons.Color.*
q '^(?!\s*//).*(?<![.\w$])Color\.(background|foreground|accent|selection|muted|urgent|bar|popups|menu|osd|lock|border|surface|text|bg|fg|dark|light|bright|red|green|yellow|blue|magenta|cyan|white|black|alpha)\b'
# Removed palette keys
q '\bColor\.(bg|fg|darkBg|darkerBg|lighterBg|darkFg|lightFg|brightFg)\b'
# Another plugin's / Omarchy's services, or raw registry internals
q '\b(serviceFor|firstPartyServiceFor)\s*\(\s*["'"'"']omarchy\.'
q '\bpluginRegistry\.(firstPartyPlugins|services|loadPlugin|unloadPlugin)\b'
# A second Quickshell process
q '(execDetached\s*\(\s*\[?|command\s*:\s*\[)\s*["'"'"']\s*(quickshell|qs)["'"'"']'
# Shell strings built from values (review each hit; prefer Util.execArgv / Process argv)
q '\b(bar\.run|Util\.execDetached)\s*\([^)]*\+'
# Bar widgets: must handle vertical bars (warning when nothing matches)
jq -r '.entryPoints.barWidget // empty' "$P/manifest.json" | while read -r e; do
  grep -qE '\b(vertical|barSize|fixedEdge)\b' "$P/$e" || echo "warning: $e never reads vertical/barSize/fixedEdge"
done
jq -r 'select(.barWidget.defaultSection == "center") | "note: defaultSection center places the widget in centerEnd, beside the clock"' "$P/manifest.json"
```

## 5. Security baseline (approximation)

The marketplace scans `*.sh *.bash *.zsh *.fish`, extensionless and executable files, `bin/` and `scripts/`, install/setup-named files, entry points, `.qml/.js/.py/.desktop/.service` launcher literals, and shell fences in the root README, except under `.github docs tests test spec specs fixtures coverage node_modules`. This grep catches the findings it raises:

```sh
s() { git -C "$P" ls-files -z | grep -zvE '(^|/)(\.github|docs|tests?|specs?|fixtures|coverage|node_modules)/' \
      | (cd "$P" && xargs -0 grep -nHIiE "$@") ; }
# Findings (fix them): pipe-to-shell, unpinned cargo git, NOPASSWD, shared /tmp PID files
s '(curl|wget)\b[^|]*\|\s*(sudo\s+)?(ba|z|da|a|k)?sh\b|(curl|wget)\b[^|]*\|\s*(fish|python[0-9.]*|node|ruby|perl|php)\b'
s '(source|\.|(ba|z)?sh)\s+<\(\s*(curl|wget)|\$\(\s*(curl|wget)'
s 'cargo\s+install\b.*--git' | grep -vE -- '--rev[ =][0-9a-f]{40}\b'
s 'NOPASSWD'
s '/tmp/[^ "'"'"']*\.pid'
# Needs a full-SHA `git checkout --detach <sha>` before anything builds or runs it
s 'git\s+(clone|fetch|pull)\b'
```

Then list the capabilities that make the result `review-required` instead of `passed`. These lines aren't failures, but mention each one in the report and document it in the README:

```sh
s '\b(sudo|pkexec)\b' | grep -viE 'no (sudo|pkexec)|without (sudo|pkexec)|(do|does)( not|n.t) (use|need|require|run) (sudo|pkexec)'
s '\b(systemctl|systemd-run)\b'; git -C "$P" ls-files '*.service'
s '\b(pacman|paru|yay|apt(-get)?|dnf|zypper|apk)\s+(-[A-Za-z]*[SRU]|install|remove|upgrade|add|del)\b|\b(pip3?|pipx)\s+install\b|\b(npm|pnpm|yarn|bun)\s+(install|add)\b|\b(cargo|go|gem)\s+install\b|\bomarchy\s+pkg\s+(add|drop|remove|update)\b'
git -C "$P" ls-files | grep -iE '(^|/|[-_])(install|installer|setup|uninstall)([-_.]|$)'
s '/etc/sudoers|\bvisudo\b'
```

The marketplace's real scanner (`security-baseline.mjs`) only runs against a pushed public commit. Publishing is out of scope, so this approximation is the check.

## 6. Look at bar widgets

```sh
omarchy agent look plugin "$P"                       # prints `screenshot: <png>`; open and inspect it
omarchy agent look plugin "$P" --set status='"long status text"'
```

- It renders the widget horizontally with `bar` = null and lists QML errors. A widget must therefore render with no bar.
- It can't render a vertical bar, because `vertical` is read-only. Check vertical support statically instead: the entry reads `vertical`/`barSize`, sizes by `implicitHeight` when vertical, and keeps its width within `barSize`. Report that the vertical layout was not checked visually.
- Ignore stray `jq: parse error` lines (from `hyprctl` when it can't reach Hyprland).

## 7. Live lifecycle in the running shell

The plugins-dir entry is a symlink to the ghq clone (see SKILL.md). Live-test only plugins created in this task, and never disable or remove anyone else's.

```sh
start=$(qs log -p "$OMARCHY_PATH/shell" --no-color | wc -l)
ln -sfn "$P" "$HOME/.config/omarchy/plugins/$ID"     # once
omarchy-shell shell reloadPlugins                     # edits in the ghq clone aren't watched (symlinks aren't traversed); edited services may still need `omarchy restart shell` (ask first)
omarchy plugin list --json | jq --arg id "$ID" '.[] | select(.id == $id)'   # present? enabled?
omarchy plugin enable "$ID"                           # once; a bar widget lands in its defaultSection
omarchy-shell "$ID" <ipc-method>                      # each ShellIpc method the plugin declares
omarchy-shell shell summon "$ID" '{}'                 # panel/overlay/menu, or a bar widget with open()/close()/opened → prints ok
omarchy-shell shell hide "$ID"
qs log -p "$OMARCHY_PATH/shell" --no-color | tail -n +$((start + 1)) | grep -F "$ID" | grep -v 'outside of the config folder'
qs log -p "$OMARCHY_PATH/shell" --no-color | tail -n +$((start + 1)) | grep -E 'WARN|ERROR' | grep -F "/omarchy/plugins/$ID/"   # logs show the symlinked path, not $P
```

- Report any new `WARN`/`ERROR` line from the plugin's files: `qs:///…/<file>.qml[line:col]: TypeError: …`, `Binding loop detected`, `Plugin widget <id> failed: …`, `service plugin load failed for <id>: …`, `panel plugin <id> failed to load: …`, or `plugin <id> open() threw: …`.
- `summon` answers `unknown` for an unknown or disabled id.
- A bar widget that is enabled but not placed is never compiled, so its errors appear only after placement.
- `active` in `plugin list --json` refers only to the `bar` kind. Ignore it for other kinds.
- For each kind, also test what applies: click, Escape, summon with a payload, a second summon, disable, re-enable, and `omarchy-shell shell reloadPlugins`.
- To leave the user's setup as it was: `omarchy plugin disable "$ID"`, `rm "$HOME/.config/omarchy/plugins/$ID"`, `omarchy-shell shell rescanPlugins`. Do this only when the user asks or when this was a throwaway test.

## 8. Headless QML tests (optional, for logic-heavy plugins)

To run real plugin QML offscreen without Omarchy or a second shell, use `qmltestrunner` against stub modules (the pattern of the marketplace plugin io.github.mtolhuys.fathom):

```
tests/qml/
  tst_example.qml                    # import QtTest; TestCase { when: windowShown; … }
  stubs/Quickshell/qmldir            # module Quickshell + the few stub types you use
  stubs/Quickshell/Io/qmldir         # module Quickshell.Io / IpcHandler 1.0 IpcHandler.qml
  stubs/qs/Commons/qmldir            # module qs.Commons / singleton Color 1.0 Color.qml / singleton Style 1.0 Style.qml
  run.sh
```

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -import tests/qml/stubs -input tests/qml
```

Keep stubs minimal: only the properties and functions the code under test touches. `tests/` is outside the security scan and the compat check.
