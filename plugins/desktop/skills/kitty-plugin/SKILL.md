---
name: kitty-plugin
description: Writes and tests kitty terminal extensions in the kitty config dir. Covers TUI and no-UI kittens, watchers, the custom tab_bar.py and its status segments, and uv Python scripts driving kitten @ remote control. Also migrates tmux plugins (status bars, popup pickers, vim-aware navigation, hooks, resurrect-style sessions) to kitty, and verifies everything in a throwaway kitty before wiring it into kitty.conf. Use for "create a kitty extension/kitten", "add a kitty watcher", "migrate this tmux plugin to kitty", or kitty.conf map/watcher/tab bar code; not for plain kitty.conf option or theme tweaks, Go builtin kittens, or tmux itself.
---

# kitty plugins

kitty has no plugin system. It has extension points that run Python inside or next to the kitty process:

| Kind | Runs where | Lives in | Wired in kitty.conf by |
|---|---|---|---|
| TUI kitten | `main()` in an overlay subprocess; `handle_result()` in kitty | `kittens/<name>.py` | `map <keys> kitten kittens/<name>.py [args]` |
| No-UI kitten | `handle_result()` only, in kitty | `kittens/<name>.py` | `map <keys> kitten kittens/<name>.py [args]` |
| Watcher | kitty, on window/tab events | `watchers/<name>.py` | `watcher watchers/<name>.py` |
| Tab bar | kitty, on every tab bar redraw | `tab_bar.py` (fixed name, config root) + `tabbar/<segment>.py` | `tab_bar_style custom` and/or `{custom}` in `tab_title_template` |
| Remote-control script | its own process, via `kitten @` | `scripts/<name>.py` (uv script) | `map … launch --type=overlay ~/.config/kitty/scripts/<name>.py`, `map … remote_control_script scripts/<name>.py`, or outside kitty |

Paths in the table are relative to the kitty config dir: `$KITTY_CONFIG_DIRECTORY`, else `${XDG_CONFIG_HOME:-~/.config}/kitty`. kitty resolves relative `kitten` and `watcher` paths and `remote_control_script` against that dir. `launch` does not resolve relative paths, but it expands `~`.

Written against kitty 0.49.2 (bundled Python 3.14). Run `kitty --version` first. If it is newer, read the changelog (https://sw.kovidgoyal.net/kitty/changelog/) for the versions in between before relying on anything here. The online docs describe kitty 0.51+. These features from them are **not** in 0.49.2: the `on_cwd_change` and `on_program_status_change` watchers, `on_close` reason data, `launch_wrapper.py`, `restore_session_after_logout`, `os_window_position`, `save_as_session --os-window-geometry`, and `launch --focus-existing`. Verify any internal attribute against the installed source in `/usr/lib/kitty/kitty` and `/usr/lib/kitty/kittens` (`kitty +runpy 'import kitty, os; print(os.path.dirname(kitty.__file__))'` prints the location).

## Rules

- kitty runs **one Python thread**. `handle_result()`, watchers, `draw_tab()`/`draw_title()`, and a kitten's module top-level code (exec'd inside kitty on every invocation) all run on it. Never block, sleep, run subprocesses synchronously, or do network I/O there. Use `add_timer`, `boss.run_background_process`, or a launched script instead.
- Prefer the remote-control API: `boss.call_remote_control(window, ('cmd', '--flag', …))` inside kitty, `kitten @ …` outside. Use internals (Boss, Tab, Window attributes) only when remote control can't do the job, and check each attribute in the installed source first.
- Never read stdin in `handle_result()`: it runs in the kitty process. Screen input arrives through `@result_handler(type_of_input=…)` as `main()`'s stdin.
- Never enable `allow_remote_control yes` globally or call `main.allow_indiscriminate_remote_control()`. The config uses `allow_remote_control socket-only`. Grant more per kitten with `@kitten_ui(allow_remote_control=True, remote_control_password='<cmd> <cmd>')` or per launched window with `launch --allow-remote-control`.
- Never interpolate titles, cwds, selections, or command output into shell strings. Pass argv lists to `subprocess`, `launch`, and `kitten @`; when a shell is unavoidable, pass values as positional parameters (`['sh', '-c', 'cd -- "$1"', 'sh', path]`).
- `kitten @ action --match …` ignores `--match` in 0.49.2 and acts on the active window. Use the dedicated command (`close-window --match`, `focus-window --match`, `send-text --match`, …), or focus the target first.
- Test in the sandbox first (see Verify). Wire into the real kitty.conf only after the sandbox passes.
- New files start with a module docstring that says what the file does and gives the exact kitty.conf line that wires it. Use type hints, importing kitty types under `TYPE_CHECKING`:

  ```python
  """Jump to the tab running the last-used program. Wiring: map ctrl+shift+j kitten kittens/jump_last.py"""
  from __future__ import annotations
  from typing import TYPE_CHECKING
  if TYPE_CHECKING:
      from kitty.boss import Boss
  ```

## Choose the kind

- The user picks from something, types something, or sees a UI → **TUI kitten**, or a uv script in an overlay when it needs third-party packages or fzf.
- One keypress changes kitty state (focus, layout, tabs, sending keys) → **no-UI kitten**.
- React to events (focus, title, command start/stop, user vars, quit) → **watcher**.
- Persistent on-screen information (tmux status-left/right) → **tab bar** segment.
- Needs packages, long-running work, or must run from outside kitty (Hyprland binds, launchers, cron) → **uv remote-control script**.

## Build

- Kittens: [references/kittens.md](references/kittens.md) covers main/handle_result, `result_handler`/`kitten_ui`, Handler/Loop TUIs, input types, deferral with `add_timer`, debugging, and reload behaviour.
- Watchers and the tab bar: [references/watchers-tabbar.md](references/watchers-tabbar.md) covers the hooks present in 0.49.2 with their data, the draw_tab/draw_title contracts, right-aligned status segments, timers, and reload rules.
- Remote-control scripts: [references/remote-control.md](references/remote-control.md) covers the uv script template with socket discovery, `--match` syntax, the `ls` JSON shape, the `launch` options and placeholders, passwords, and os-panel popups.
- tmux migrations: [references/tmux-migration.md](references/tmux-migration.md) gives a concept map and recipes for status bars, popups/sessionizers, vim-aware navigation, hooks, and resurrect/continuum on kitty sessions.

Read the user's existing extensions in the config dir before writing a new one, and reuse their helpers and conventions. You may edit existing extensions when the task needs it.

## Verify

All four steps must pass before you report done.

1. **Syntax under kitty's interpreter**. Kittens, watchers and the tab bar run on kitty's Python, not the system one:

   ```sh
   kitty +runpy 'import sys
   bad = 0
   for f in sys.argv[1:]:
       try: compile(open(f, encoding="utf-8").read(), f, "exec")
       except SyntaxError as e: print(f"{f}:{e.lineno}: {e.msg}", file=sys.stderr); bad += 1
   raise SystemExit(bad)' kittens/foo.py watchers/bar.py tab_bar.py
   ```

   uv scripts: `<config>/scripts/foo.py --help` (with the shebang) or `uv run --script <config>/scripts/foo.py --help`.

2. **Sandbox behaviour**. `skill://kitty-plugin/scripts/sandbox.sh` starts a hidden throwaway kitty whose config dir symlinks to the real one, so edits are live. It has its own minimal kitty.conf, plus the wiring lines you pass:

   ```sh
   SB=skill://kitty-plugin/scripts/sandbox.sh
   $SB start --conf-line 'watcher watchers/bar.py'                 # add --visible for TUI or tab bar visuals
   $SB exec action kitten kittens/foo.py arg1                      # trigger a kitten (exit 1 + "Error: …" if it raises)
   $SB exec get-text --match state:active                          # read the screen, e.g. a TUI kitten's overlay
   $SB exec send-text --match state:active 'b'                     # type into it (send-key for named keys)
   $SB exec ls | jq '.[0].tabs[0] | {title, windows: [.windows[] | {id, title, user_vars}]}'
   $SB log                                                         # kitty stdout/stderr: print()s, watcher/tab bar tracebacks ("[PARSE ERROR] Unknown char after ESC" lines come from the shell prompt and are harmless)
   $SB stop
   ```

   Drive uv scripts against it with `KITTY_LISTEN_ON=<to from start> <config>/scripts/foo.py`. Use `start --user-conf` only when the test needs the full user config. Its geninclude and watchers then run for real and can write outside the config dir (e.g. session archives). Edited watchers and `tab_bar.py` draw_tab need `$SB stop` and `$SB start` again. Kittens and draw_title don't.

3. **Config wiring**. Add the lines to the real kitty.conf, then check it parses. kitty only logs bad lines and still exits 0, so grep:

   ```sh
   kitty +runpy 'import sys
   from kitty.config import load_config
   bad = []
   load_config(sys.argv[1], accumulate_bad_lines=bad)
   for b in bad: print(f"{b.file}:{b.number}: {b.line!r}: {b.exception}")' ~/.config/kitty/kitty.conf 2>&1 | grep -E 'Ignoring|ignoring|:[0-9]+: '
   ```

   No output means it parsed. An unknown action name in `map` is only reported when the key is pressed. `kitty --debug-config` doesn't exist in 0.49.2; the `debug_config` action (ctrl+shift+f6) shows the effective config.

4. **Live reload** (only if a kitty is running). `kitten @ load-config` from inside kitty reloads maps, the tab bar's draw_title, and colors. New watcher lines apply only to windows created afterwards. Edited watchers and `startup_session`/`listen_on`/`allow_remote_control` changes need a kitty restart; tell the user when one is needed.

## Debugging

| Where | Output goes to |
|---|---|
| `print()` in `main()` | the overlay, visible only while it's open |
| `debug(...)` (`from kittens.tui.loop import debug`) in `main()` | kitty's stdout |
| `print()` / tracebacks in `handle_result()`, watchers, `draw_title()` | kitty's stdout/stderr. The sandbox log captures them; for a launcher-started kitty, run `kitty --detach --detached-log /tmp/kitty.log` |
| Exception in `main()` | traceback in the overlay, plus "Press Enter to quit" |
| Exception in a no-UI `handle_result()` or at kitten import | a "Key action failed" error window |
| Exception in `draw_tab()` | logged; kitty falls back to the fade style for that redraw |
| Exception in `on_tab_bar_dirty` | not caught by kitty; it propagates into tab bar code, so wrap the body in try/except |

## Sources

Distilled on 2026-11-30 from:

- kitty docs: https://sw.kovidgoyal.net/kitty/kittens/custom/, /launch/ (watchers, launch options), /conf/ (watcher, tab bar, listen_on, allow_remote_control, remote_control_password, startup_session), /remote-control/, /rc_protocol/, /sessions/, /overview/, /faq/, /changelog/
- Installed kitty 0.49.2 source: kittens/runner.py, kittens/tui/{handler,loop,operations}.py, kitty/{boss,window,tabs,tab_bar,launch,session,child,main,key_encoding,utils,constants}.py, kitty/rc/, kitty/options/definition.py; `kitty --help`, `kitten @ <cmd> --help`
- uv scripts guide: https://docs.astral.sh/uv/guides/scripts/
- Community: kitty-tab-switcher (OsiPog), kitty-action-menu (olispeedy), vim-kitty-navigator (knubie), kitty discussions #4447 and #8891, issues #2422 and #4291
- Live checks with kitty 0.49.2: relative kitten paths and per-run reload, `kitten @ action --match` being ignored, config parse warnings, hidden-instance driving of a TUI kitten via send-text/get-text, uv script remote control, `~` expansion in `launch`
- Context7: not used (kitty's docs and source were read directly)
