# Watchers and the tab bar (kitty 0.49.2)

## Watchers

A watcher is a Python file of module-level hook functions.

- `watcher watchers/foo.py` in kitty.conf attaches it to every window. It can repeat, and relative paths resolve against the config dir.
- `launch --watcher=watchers/foo.py …` attaches it to one launched window.
- `on_tab_bar_dirty` and `on_quit` only fire in global (kitty.conf) watchers.

| Hook | `data` |
|---|---|
| `on_load(boss, data)` | `{}`; called once per kitty process, when the file first loads |
| `on_resize(boss, window, data)` | `old_geometry`, `new_geometry`; fires at creation too (old `xnum == ynum == 0`). Deferred one tick |
| `on_focus_change(boss, window, data)` | `focused: bool`. Deferred one tick |
| `on_close(boss, window, data)` | `{}` (0.49.2 has no reason/cause) |
| `on_title_change(boss, window, data)` | `title`, `from_child` |
| `on_set_user_var(boss, window, data)` | `key`, `value` (`None` on delete; newlines become spaces; max 64 vars) |
| `on_cmd_startstop(boss, window, data)` | `is_start`, `cmdline`, `time`, `exit_status` (shell integration) |
| `on_color_scheme_preference_change(boss, window, data)` | `is_dark`, `via_escape_code` |
| `on_tab_bar_dirty(boss, window, data)` | `tab_manager`; global only. **Exceptions are not caught**, so wrap the body in try/except |
| `on_quit(boss, window, data)` | `confirmed` (called twice: False, then True); set `data['aborted'] = True` to cancel. Global only |

`on_cwd_change` and `on_program_status_change` exist only in kitty 0.51+. On 0.49.2, detect a cwd change from `on_title_change` (most shells retitle on `cd`) or from `on_cmd_startstop`.

```python
"""Mark windows whose last command failed. Wiring: watcher watchers/exit_status.py"""
from __future__ import annotations
from typing import TYPE_CHECKING, Any
if TYPE_CHECKING:
    from kitty.boss import Boss
    from kitty.window import Window

def on_cmd_startstop(boss: Boss, window: Window, data: dict[str, Any]) -> None:
    if not data['is_start']:
        status = 'failed' if data['exit_status'] else 'ok'
        boss.call_remote_control(window, ('set-user-vars', f'--match=id:{window.id}', f'last_status={status}'))
```

Loading and reload:

- The file runs with `run_name='__kitty_watcher__'`. It is not put in `sys.modules`, and its directory is not on `sys.path`. To share code with a sibling file, load it by path with `importlib.util.spec_from_file_location(name, os.path.join(kitty.constants.config_dir, 'watchers', 'common.py'))`.
- kitty caches each loaded watcher module for its lifetime. **Editing a watcher needs a kitty restart.** A config reload adds newly listed watchers, but only for windows created afterwards.
- Per-window hooks run synchronously on kitty's main thread, except resize and focus, which run deferred. Keep them cheap. For work that takes time, use `add_timer` to debounce (see `day_session.py` in the user's config for a debounced autosave) and `boss.run_background_process` for subprocesses.
- kitty sets `sys.setswitchinterval(1000)`, so Python threads inside kitty are starved. Don't use threads.

Timers: `from kitty.fast_data_types import add_timer, remove_timer`. `add_timer(callback, seconds, repeats) -> timer_id`, where the callback receives `timer_id`. 0.49.2 caps the number of pending timers, so create repeating timers once and guard them with a module global.

## Custom tab bar

kitty loads exactly `<config dir>/tab_bar.py`. The name and location are fixed. It provides two optional hooks:

### draw_tab: the whole tab chrome (`tab_bar_style custom`)

```python
from kitty.fast_data_types import Screen
from kitty.tab_bar import DrawData, ExtraData, TabBarData, as_rgb
from kitty.tab_bar import draw_title as _draw_template_title   # alias: the module's own draw_title is the {custom} hook

def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int, max_tab_length: int,
             index: int, is_last: bool, extra_data: ExtraData) -> int:
    if extra_data.for_layout:           # measuring pass: move the cursor, skip expensive drawing
        ...
    screen.cursor.bg = as_rgb(draw_data.tab_bg(tab))
    screen.cursor.fg = as_rgb(draw_data.tab_fg(tab))
    screen.draw(' ')
    _draw_template_title(draw_data, screen, tab, index, max_tab_length)   # renders tab_title_template
    screen.draw(' ')
    end = screen.cursor.x
    if is_last and not extra_data.for_layout:
        draw_right_status(draw_data, screen)
    return end                           # end x of THIS tab's click area, not the status's
```

- `TabBarData`: `title`, `is_active`, `needs_attention`, `tab_id`, `num_windows`, `layout_name`, `has_activity_since_last_focus`, `session_name`, `active_session_name`, and per-tab color overrides.
- `DrawData`: `active_fg/bg`, `inactive_fg/bg`, `default_bg` (Color objects), `title_template`, `tab_bar_edge`, `max_tab_title_length`, and `tab_fg(tab)`/`tab_bg(tab)` (ints).
- `ExtraData`: `prev_tab`, `next_tab`, `for_layout`.
- Colors: `as_rgb(int_rgb)`, or `as_rgb(int(color))` for a Color; `0` means the default color. Cursor attributes: `fg`, `bg`, `bold`, `italic`, `dim`, `reverse`. Draw with `screen.draw(text)`; `screen.columns` is the bar width. Measure with `wcswidth`.
- If `draw_tab` raises, kitty logs it and uses the fade style for that redraw.

### draw_title: just the text (`{custom}` in `tab_title_template`)

```python
def draw_title(data: dict) -> str:
    # data: index, title, layout_name, session_name, num_windows, tab (active_wd, active_exe, …), fmt, …
    return f"{data['index']}:{data['title']}"
```

`tab_title_template "{custom}"`, or mix it with fields: `"{fmt.fg.red}{bell_symbol}{fmt.fg.tab}{custom}"`. It runs on every title render, so keep it cheap. `tab.active_wd` and `tab.active_exe` cost a syscall each.

### Status segments (tmux status-right)

The user's layout keeps `tab_bar.py` at the root and puts segments in `tabbar/<segment>.py`. Load each segment by path, because kitty doesn't put the config dir on `sys.path`:

```python
import importlib.util, os
from kitty.constants import config_dir

def _load(name: str):
    spec = importlib.util.spec_from_file_location(f'tabbar_{name}', os.path.join(config_dir, 'tabbar', f'{name}.py'))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

clock = _load('clock')
```

A segment caches its value in a module global. A repeating timer refreshes the cache and marks the tab bar dirty, and `draw_tab` only reads it:

```python
# tabbar/clock.py
import time
from kitty.fast_data_types import add_timer, get_boss

value = ''
_timer: int | None = None

def _tick(timer_id: int | None = None) -> None:
    global value
    value = time.strftime('%H:%M')
    tm = get_boss().active_tab_manager
    if tm is not None:
        tm.mark_tab_bar_dirty()

def start() -> None:
    global _timer
    if _timer is None:
        _tick()
        _timer = add_timer(_tick, 30.0, True)
```

- Draw the status only when `is_last and not extra_data.for_layout`. Pad it to `screen.columns - width`, and drop segments that don't fit.
- Right alignment needs `tab_bar_align left` (start). `center`/`end` shift the whole line, status included. Vertical tab bars (`tab_bar_edge left|right`) can't host a right status.
- Get data that needs a subprocess (git, battery via a CLI) with `boss.run_background_process` / `subprocess.Popen` plus `boss.monitor_pid(pid, callback)`, and store the result. Read files such as `/sys/class/power_supply/BAT*/capacity` directly in the timer.
- The tab bar redraws on its own when titles, tabs or focus change. Timers are only needed for time-based values.

### Reload rules

- `kitten @ load-config` (or ctrl+shift+f5) re-executes `tab_bar.py`, so module-level code such as timer creation runs again. Guard it. `draw_title` picks up edits after one reload; `draw_tab` needs a second reload or a new OS window.
- `auto_reload_config` watches kitty.conf only, not `tab_bar.py`.
