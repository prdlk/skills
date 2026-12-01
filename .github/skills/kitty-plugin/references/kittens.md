# Kittens (kitty 0.49.2)

A kitten is a Python file with a `main(args)` and an optional `handle_result(...)`. `map <keys> kitten kittens/foo.py a b` runs it. The relative path resolves against the kitty config dir. kitty turns `-` into `_` in the file's basename, so `args[0]` is `kittens/foo_bar.py` and the map arguments follow in `args[1:]`. Arguments are shlex-split, with `~` and `$VAR` expanded, so quote ones that contain spaces. `@selection` among the arguments becomes the active window's selection.

## Lifecycle

```
keypress → kitty execs the file (module top level runs IN kitty) → reads metadata
  no_ui=True:  handle_result(args, None, active_window_id, boss)       ← in kitty, synchronous
  otherwise:   overlay window runs main(args) in `kitty +runpy …` (top level runs again)
               main's return value → JSON → back to kitty
               overlay closes → handle_result(args, answer, target_window_id, boss)  ← only if answer is not None
```

- Edits take effect on the next run: kitty `compile()`s and `exec()`s the file each time, with `__name__ == 'kitten'`, so an `if __name__ == '__main__'` block never runs under kitty.
- Helper modules the kitten imports (`import helpers` from the same dir) are cached in kitty's `sys.modules` until kitty restarts, and the kitten dir is on `sys.path` only while the file execs. Import helpers at top level, not lazily inside `handle_result`. Better still, keep each kitten self-contained.
- Top level runs inside kitty on every keypress: keep it to imports and constants.
- `main()` must return something JSON-serializable, or `None` to skip `handle_result` (cancel). No need to `json.dumps` it yourself.
- `main()`'s cwd is the cwd of the program running in the active window. Its env has `OVERLAID_WINDOW_LINES`/`_COLS`.

## Decorators

```python
from kittens.tui.handler import kitten_ui, result_handler

@result_handler(type_of_input=None, no_ui=False, has_ready_notification=False, open_url_handler=None)
def handle_result(args: list[str], answer: Any, target_window_id: int, boss: Boss) -> None: ...

@kitten_ui(allow_remote_control=False, remote_control_password=False)
def main(args: list[str]) -> Any: ...
```

- `type_of_input`: what kitty pipes to `main()`'s stdin. Values: `text`, `ansi`, `screen`, `screen-ansi`, `history`, `ansi-history`, `screen-history`, `screen-ansi-history`, `output`, `output-ansi`, `output-screen`, `output-screen-ansi`, `first_output`, `last_visited_output`, and `selection`. The `output*` types need shell integration. Read it in `main()` with `sys.stdin.read()` before starting a `Loop`; the Loop opens the tty itself.
- `no_ui=True`: skip `main()` entirely. `handle_result` gets `answer=None`, and `target_window_id` is the active window (0 if none). Use this for one-keypress state changes.
- `@kitten_ui(allow_remote_control=True, remote_control_password='ls focus-window')`: `main()` can call `main.remote_control(['ls'], capture_output=True)` (a `subprocess.run` wrapper; always pass a list), even under `socket-only`, scoped to the listed commands. Without a password, the kitten gets all commands; prefer listing them.
- `open_url_handler(boss, window, url, hyperlink_id, cwd) -> bool`: intercepts URL clicks in the overlay; return True to suppress kitty's default handling.
- `has_ready_notification=True`: the overlay stays hidden until the kitten signals readiness. Set `overlay_ready_report_needed = True` on the Handler. Rarely needed.

## No-UI kitten

```python
"""Toggle the stack layout. Wiring: map f11 kitten kittens/zoom.py"""
from __future__ import annotations
from typing import TYPE_CHECKING
from kittens.tui.handler import result_handler
if TYPE_CHECKING:
    from kitty.boss import Boss

def main(args: list[str]) -> None:
    pass

@result_handler(no_ui=True)
def handle_result(args: list[str], answer: None, target_window_id: int, boss: Boss) -> None:
    tab = boss.active_tab
    if tab is None:
        return
    if tab.current_layout.name == 'stack':
        tab.last_used_layout()
    else:
        tab.goto_layout('stack')
```

Use remote control where it can do the job:

```python
w = boss.window_id_map.get(target_window_id)
if w is not None:
    boss.call_remote_control(w, ('send-text', f'--match=id:{w.id}', 'hello'))
    layout = boss.call_remote_control(None, ('ls', '--match', f'id:{w.id}'))  # str (JSON)
```

`call_remote_control(self_window, args_tuple)` takes the `kitten @` tokens without `@`. It raises on errors; prefix the command with `!` (`('!focus-window', …)`) to log them instead. Always target explicitly with `--match id:<n>` or `--self`. Inside `handle_result` of a UI kitten, the "active" window is still the overlay.

## TUI kitten

```python
"""Pick a session to focus. Wiring: map ctrl+shift+s kitten kittens/pick_session.py"""
from __future__ import annotations
from typing import TYPE_CHECKING, Any
from kittens.tui.handler import Handler, result_handler
from kittens.tui.loop import Loop
from kittens.tui.operations import styled
if TYPE_CHECKING:
    from kitty.boss import Boss
    from kitty.key_encoding import KeyEvent

class Picker(Handler):
    def __init__(self, items: list[str]) -> None:
        self.items, self.index, self.result = items, 0, None

    def initialize(self) -> None:
        self.cmd.set_cursor_visible(False)
        self.draw()

    @Handler.atomic_update
    def draw(self) -> None:
        self.cmd.clear_screen()
        for i, item in enumerate(self.items):
            self.print(styled(item, reverse=i == self.index))

    def on_key(self, key_event: KeyEvent) -> None:
        if key_event.matches('esc'):
            self.quit_loop(1)
        elif key_event.matches('enter'):
            self.result = self.items[self.index]
            self.quit_loop(0)
        elif key_event.matches('up') or key_event.matches('down'):
            self.index = (self.index + (1 if key_event.matches('down') else -1)) % len(self.items)
            self.draw()

    def on_text(self, text: str, in_bracketed_paste: bool = False) -> None:
        ...  # printable input, e.g. a search box

    def on_resize(self, new_size: Any) -> None:
        super().on_resize(new_size)
        self.draw()

def main(args: list[str]) -> str | None:
    handler = Picker(['work', 'notes'])
    Loop().loop(handler)
    return handler.result            # None on Esc → handle_result is skipped

@result_handler()
def handle_result(args: list[str], answer: str, target_window_id: int, boss: Boss) -> None:
    ...
```

- Handler hooks: `initialize`, `finalize`, `on_key(key_event)`, `on_text(text, in_bracketed_paste)`, `on_resize(new_size)`, `on_mouse_event(event)`, `on_click(event)`, `on_interrupt` (ctrl+c), `on_eot` (ctrl+d), `on_term`, `on_hup`. Output goes through `self.print(...)`, `self.write(...)` and `self.cmd.*` (`clear_screen`, `set_cursor_position(x, y)`, `set_cursor_visible`, `set_window_title`, `styled(...)`, `write_to_clipboard(text)`). `@Handler.atomic_update` draws without flicker, and `self.screen_size` holds `rows`, `cols`, and the cell size.
- Keys: the full kitty keyboard protocol is on, so release events arrive too. `key_event.matches('ctrl+x')` matches press and repeat only. Functional key names are uppercase (`ENTER`, `ESCAPE`, `UP`, `F5`), and `matches()` accepts `esc`, `enter`, `ctrl+shift+a`.
- Mouse: set `mouse_tracking = MouseTracking.buttons_only` (or `full`) on the class, from `kittens.tui.operations`. Events carry `cell_x`, `cell_y`, `type` (`EventType.PRESS|RELEASE|MOVE`), and `buttons` (`MouseButton.LEFT…`).
- To return a result, store it on the handler, call `quit_loop(...)`, and return it from `main()` after `loop.loop()`. The loop's return code is ignored. An exception inside the loop shows a traceback overlay, and `main()` continues with no result.
- Use `wcswidth` from `kitty.fast_data_types` to measure text, never `len`.

## Deferring work from handle_result

A UI kitten's `handle_result` runs while the overlay still exists and focus events are suppressed. Changes to focus, layout, tabs or windows, and actions meant for the window under the overlay, should run one event-loop tick later, as kitty's own command palette does:

```python
from functools import partial
from kitty.fast_data_types import add_timer, get_boss

def _apply(target_window_id: int, action: str, timer_id: int | None) -> None:
    boss = get_boss()
    boss.combine(action, boss.window_id_map.get(target_window_id))

@result_handler()
def handle_result(args: list[str], answer: str, target_window_id: int, boss: Boss) -> None:
    add_timer(partial(_apply, target_window_id, f'goto_session {answer}'), 0, False)
```

Lookups and `call_remote_control` calls that name their target with `--match` can run inline. A no-UI `handle_result` has no overlay and can act directly.

`boss.combine(action_string, window)` runs any kitty.conf action, such as `'kitten hints --type url --program @'` or `'launch --type=tab --cwd=current'`.

## Common Boss/Window/Tab API (verify in source before relying on it)

- `boss.window_id_map[id]`, `boss.active_tab`, `boss.active_window`, `boss.all_windows`, `boss.all_tabs`, `boss.match_windows(expr)`, `boss.match_tabs(expr)`, `boss.combine(action, window)`, `boss.call_remote_control(window, args)`, `boss.show_error(title, msg)`, `boss.run_background_process(cmd, …)`.
- `tab.windows`, `tab.active_window`, `tab.current_layout.name`, `tab.goto_layout(name)`, `tab.neighboring_window(direction)`, `tab.set_title(title)`.
- `window.id`, `window.title`, `window.user_vars`, `window.cwd_of_child`, `window.child.foreground_processes` (list of `{pid, cmdline, cwd}`), `window.at_prompt` (shell integration), `window.paste_text(text)`, `window.as_text(...)`, `window.screen`.
- Detect the foreground program from `foreground_processes`, not `--match cmdline:`, which matches the window's root process (the shell).
