# Migrating tmux plugins to kitty (0.49.2)

Read the tmux plugin's source first: its `.tmux` entry file, scripts, and options. List what it binds, displays, hooks, and stores, then map each piece below. kitty does everything tmux does except remote persistence: there's no detach/attach and no server that outlives the GUI. Say so up front when a plugin depends on it.

## Concept map

| tmux | kitty |
|---|---|
| server / session | kitty instance or OS window; a **session file** + `goto_session` for named sessions |
| window | tab |
| pane | window (arranged by layouts: `splits`, `tall`, `stack`, …) |
| prefix key + binding | `map` with a multi-key sequence: `map ctrl+a>c new_tab_with_cwd` |
| `run-shell` / `bind … run` | `map … remote_control_script scripts/x.py`, `launch --type=background`, or a no-UI kitten |
| `display-popup` | `launch --type=overlay` (in-window) or `launch --type=os-panel --os-panel edge=center-sized …` (floating) |
| `choose-tree`, sessionizer | `goto_session` picker, or a TUI kitten / uv script listing `kitten @ ls` |
| `status-left` / `status-right`, themes | `tab_bar.py` (`draw_tab`, right status) + `tab_title_template` + colors |
| hooks (`after-new-window`, `pane-focus-in`, `client-session-changed`, …) | watchers: `on_load` + `on_resize` (creation), `on_focus_change`, `on_title_change`, `on_tab_bar_dirty`, `on_cmd_startstop`, `on_close` |
| `set -g @plugin-option value` | module constants in the extension, or a `--var`/env passed in the map line |
| `capture-pane` | `kitten @ get-text --extent all`, `launch --stdin-source @screen_scrollback` |
| `send-keys` | `kitten @ send-text` / `send-key` |
| user options / pane variables | user vars: `set-user-vars`, `--match var:K=V`, `on_set_user_var` |
| `resize-pane` | `resize_window` action / `kitten @ resize-window` |
| tmux-resurrect / continuum | `save_as_session` + `startup_session`/`goto_session`; continuum's autosave = a debounced global watcher |

## Status bars and themes

Port each segment to a `tabbar/<segment>.py` module that a timer refreshes and `draw_tab` reads (see watchers-tabbar.md). Map tmux formats to the matching kitty field:

| tmux | kitty |
|---|---|
| `#S` (session) | `session_name` |
| `#I` (window index) | `index` |
| `#W` (window name) | `title` |
| `#{pane_current_path}` | `tab.active_wd` |
| `#{pane_current_command}` | `tab.active_exe` |
| `#{window_zoomed_flag}` | `layout_name == 'stack'` |

Colors come from the theme. Use `draw_data.active_bg` / `inactive_bg` / `default_bg` instead of hardcoding, so theme switches carry over. Never call shell commands from `draw_tab`.

## Popup pickers and sessionizers

- Pick between running things (tabs, windows): a TUI kitten reading `boss` state directly, or a uv script that runs `kitten @ ls`, pipes titles to fzf (argv list), and then `focus-tab --match id:N`. Show it in an overlay.
- Project sessionizer (tmux-sessionizer, sesh): list project directories, then open or switch to a session with `boss.combine(f'goto_session {path}')` from a kitten, or `kitten @ action goto_session <abs path>` from a script. If no session file exists yet, write a minimal one first:

  ```
  # ~/.local/share/kitty/sessions/<name>.kitty-session
  new_tab <name>
  cd /abs/project/path
  launch
  ```

  `goto_session` focuses an already-running session instead of duplicating it. `goto_session -1` returns to the previous one.
- Per-session tab bars in one OS window: `tab_bar_filter session:~ or session:^$`, plus `{session_name}` in the title template.

## Vim-aware navigation (vim-tmux-navigator)

The maintained approach is vim-kitty-navigator. The editor tells kitty it's running through a user var, and kitty lets the keys through:

```conf
map ctrl+h neighboring_window left
map ctrl+j neighboring_window down
map ctrl+k neighboring_window up
map ctrl+l neighboring_window right
map --when-focus-on var:IS_VIM=true ctrl+h
map --when-focus-on var:IS_VIM=true ctrl+j
map --when-focus-on var:IS_VIM=true ctrl+k
map --when-focus-on var:IS_VIM=true ctrl+l
```

The vim side runs `kitten @ set-user-vars IS_VIM=true` on VimEnter and VimResume, and `IS_VIM=false` on VimLeavePre and VimSuspend. At a split edge it runs `kitten @ focus-window --match neighbor:<dir>`. Both work under `socket-only`, because inside kitty `kitten @` uses `KITTY_LISTEN_ON`. A later mapping without an action wins, which is what makes the pass-through work.

For programs that don't set a user var (fzf, tmux-in-kitty, other TUIs), use a no-UI kitten that checks `window.child.foreground_processes` names and either moves focus or re-sends the key. The user's `pass_keys.py` does exactly this, so extend it rather than writing a second one. Match the foreground process name, not `--match cmdline:`, because that only sees the shell.

## Hooks

| tmux hook | watcher |
|---|---|
| `after-new-window`, `after-split-window` | `on_resize` with `old_geometry.xnum == 0` (first layout of a new window) |
| `pane-focus-in` / `pane-focus-out` | `on_focus_change` (`data['focused']`) |
| `after-select-window`, `client-session-changed` | `on_tab_bar_dirty` (global; fires on tab and focus changes) |
| `pane-exited` / `pane-died` | `on_close` |
| `alert-bell`, `alert-activity` | `needs_attention` / `has_activity_since_last_focus` in the tab bar; `--match state:needs_attention` |
| `session-closed` | `on_quit` (global) for the whole instance |
| command finished (monitor-silence-like plugins) | `on_cmd_startstop` with `is_start=False`, `exit_status`, `time` (needs shell integration) |

## Resurrect and continuum

- Save: `save_as_session [--save-only] [--use-foreground-process] [--relocatable] [--match=session:.] [--base-dir DIR] <path|.>`, as a key map or `kitten @ action save_as_session --save-only … /abs/path.kitty-session`. Pass flags before the path, and use an absolute path when running it remotely.
- What's saved in 0.49.2: OS windows, tabs, layouts and split state, cwds, user vars, titles, launch options, and with `--use-foreground-process` the program running in each shell (needs shell integration; it re-runs that program on restore, so beware destructive commands). Not saved: scrollback, OS window size and position, and overlay or kitten windows.
- Restore: `startup_session <path>` (no effect on config reload; `kitty --session=none` disables it), `kitty --session <path>`, or `goto_session <path>`.
- Autosave (continuum): a global watcher that debounces with `add_timer(save, 1, False)` on `on_resize`/`on_close`/`on_focus_change`/`on_cmd_startstop`, plus a repeating timer. It writes `'\n'.join(boss.serialize_state_as_session(path, opts))` atomically. The user's `day_session.py` already implements this, plus scrollback capture (`window.as_text(as_ansi=True, add_history=True)`), so build on it instead of adding a second autosaver.
- Snapshot from a script: `kitten @ ls --output-format session > snapshot.kitty-session`.
- kitty session file keywords (0.49.2): `new_tab`, `new_os_window`, `layout`, `enabled_layouts`, `launch` (can't create tabs), `cd`, `focus`, `focus_tab`, `focus_os_window`, `focus_matching_window`, `os_window_size`, `os_window_class`, `os_window_name`, `os_window_title`, `os_window_state`, `resize_window`, `set_layout_state`, and `title`. `os_window_position` makes 0.49.2 reject the whole file.
