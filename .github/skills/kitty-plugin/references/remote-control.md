# Remote control and uv scripts (kitty 0.49.2)

The user's kitty.conf has `allow_remote_control socket-only` and `listen_on unix:@kitty-{kitty_pid}`. Every kitty instance listens on the abstract socket `@kitty-<pid>`. Socket requests are accepted; requests over a window's tty are refused. Programs running inside kitty get `KITTY_LISTEN_ON=unix:@kitty-<pid>` in their environment, so `kitten @` works there with no `--to`. kitty refuses socket peers with a different uid. Any process of the same user can control it.

## uv script template

External remote-control scripts are Python uv scripts that call `kitten @` with argv lists. No package is needed; there is no maintained Python client for the rc protocol. Copy this template to `<config>/scripts/<name>.py` and `chmod +x` it:

```python
#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///
"""Focus the kitty tab whose cwd matches a query. Wiring: map ctrl+shift+g launch --type=overlay ~/.config/kitty/scripts/focus_cwd.py"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys

SOCK_RE = re.compile(r"^@kitty-(\d+)$")


def kitty_sockets() -> dict[int, str]:
    """Listening @kitty-<pid> abstract sockets, by kitty pid."""
    found: dict[int, str] = {}
    with open("/proc/net/unix") as f:
        next(f)
        for line in f:
            parts = line.split()
            if len(parts) >= 8 and parts[3] == "00010000" and (m := SOCK_RE.match(parts[7])):
                found[int(m.group(1))] = f"unix:{parts[7]}"
    return found


def focused_pid() -> int | None:
    """The pid of the focused Hyprland window, if Hyprland is running."""
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or not shutil.which("hyprctl"):
        return None
    cp = subprocess.run(["hyprctl", "activewindow", "-j"], capture_output=True, text=True)
    try:
        return int(json.loads(cp.stdout)["pid"])
    except (ValueError, KeyError, TypeError):
        return None


def kitty_address() -> str:
    """Inside kitty: KITTY_LISTEN_ON. Outside: the focused kitty, else the newest one."""
    if addr := os.environ.get("KITTY_LISTEN_ON"):
        return addr
    socks = kitty_sockets()
    if not socks:
        sys.exit("no kitty is listening on unix:@kitty-<pid> (check listen_on/allow_remote_control)")
    pid = focused_pid()
    return socks[pid] if pid in socks else socks[max(socks)]


def rc(to: str, *args: str) -> str:
    cp = subprocess.run(["kitten", "@", "--to", to, *args], capture_output=True, text=True)
    if cp.returncode != 0:
        sys.exit(f"kitten @ {args[0]}: {cp.stderr.strip()}")
    return cp.stdout


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("query")
    query = parser.parse_args().query
    to = kitty_address()
    for os_window in json.loads(rc(to, "ls")):
        for tab in os_window["tabs"]:
            if any(query in (w["cwd"] or "") for w in tab["windows"]):
                rc(to, "focus-tab", "--match", f"id:{tab['id']}")
                return
    sys.exit(f"no tab with cwd matching {query!r}")


if __name__ == "__main__":
    main()
```

- Add third-party packages with `uv add --script <file> <pkg>`. For reproducibility, set `[tool.uv] exclude-newer = "<RFC 3339 date>"` in the header, or `uv lock --script <file>`.
- fzf or another TUI in an overlay: run the picker with `subprocess.run([...], input=..., stdout=PIPE)` (argv list, stdin data) and keep the terminal attached (`stderr`/tty untouched). Write preview files with `tempfile.mkdtemp()`, not predictable `/tmp` names.
- Wire it with `map … launch --type=overlay ~/.config/kitty/scripts/x.py` (interactive; `launch` doesn't resolve relative paths but does expand `~`), `map … remote_control_script scripts/x.py` (background, no UI; resolved against the config dir; gets remote control even without a global enable), or a Hyprland bind or launcher outside kitty, which uses the socket discovery above.

## kitten @ essentials

| Command | Notes |
|---|---|
| `ls [--match W] [--match-tab T] [--self] [--output-format json\|session]` | JSON: OS windows → `tabs` → `windows`. Window keys: `id`, `title`, `pid`, `cwd`, `cmdline` (root process), `foreground_processes[{pid, cmdline, cwd}]`, `user_vars`, `is_focused`, `is_active`, `at_prompt`, `last_reported_cmdline`, `last_cmd_exit_status`, `lines`, `columns`, `env`, `neighbors`, `session_name`. Tab keys: `id`, `title`, `layout`, `is_focused`, `is_active`, `windows`. `env` can hold secrets: never log it |
| `launch [opts] [CMD…]` | Prints the new **window** id, even for `--type=tab`. `--type window\|tab\|os-window\|overlay\|overlay-main\|background\|clipboard\|primary\|os-panel`, `--cwd current\|last_reported\|oldest\|root\|<path>`, `--location hsplit\|vsplit\|split\|after\|before\|first\|last\|neighbor`, `--keep-focus`, `--title`, `--tab-title`, `--var K=V`, `--env K=V`, `--copy-env`, `--hold`, `--stdin-source @screen\|@screen_scrollback\|@selection\|@last_cmd_output\|…`, `--source-window <match>`, `--allow-remote-control`, `--remote-control-password`, `--watcher`, `--add-to-session`. Its `--match` selects a TAB |
| `focus-window --match W`, `focus-tab --match T` | Exit 1 with "No matching windows" on no match |
| `send-text --match W 'text\r'`, `send-key --match W ctrl+c` | Always exit 0, even when nothing matches. send-text uses Python escapes, so single-quote it in a shell |
| `get-text --match W --extent screen\|all\|selection\|last_cmd_output\|…` | `--ansi`, `--add-wrap-markers` |
| `set-tab-title --match T TITLE`, `set-user-vars --match W K=V` | |
| `close-window --match W`, `close-tab --match T` | |
| `action ACTION [args]` | Runs any kitty.conf action. `--match` is **ignored** in 0.49.2, so focus the target first or use a dedicated command |
| `load-config` | Reloads kitty.conf |
| `select-window` | kitty's visual picker; prints the chosen window id |

`--match` syntax: `field:query` combined with `and`/`or`/`not` and parentheses. Window fields: `id` (negative counts from the newest), `title`, `pid`, `cwd`, `cmdline`, `num`, `env:NAME=VAL`, `var:NAME=VAL`, `state:active|focused|needs_attention|parent_active|parent_focused|focused_os_window|self|overlay_parent`, `neighbor:left|right|top|bottom`, `recent:N`, `session:…`. Tab fields: `id`, `index`, `title`, `window_id`, `window_title`, `pid`, `cwd`, `cmdline`, `env`, `var`, `state`, `recent`, `session`. `cmdline:` and `cwd:` refer to the window's root process (the shell). To find a program the shell started, check `foreground_processes` from `ls`, or a user var the program sets.

Errors to recognize: `Error: open /dev/tty: no such device or address` means no socket was given or found outside kitty. `Failed to connect to unix:@X … connection refused` means a wrong or dead socket.

## Launch placeholders and aliases

- Command-line arguments in `launch` may contain `@selection`, `@active-kitty-window-id`, `@line-count`, `@input-line-number`, `@scrolled-by`, `@cursor-x`, `@cursor-y`, `@first-line-on-screen`, and `@last-line-on-screen`.
- With `--stdin-source`, the program also gets `KITTY_PIPE_DATA={scrolled_by}:{cursor_x},{cursor_y}:{lines},{columns}`.
- `action_alias name launch --type=overlay --cwd=current` defines a reusable preset: `map f1 name ~/.config/kitty/scripts/x.py`.

## Scoped remote control (instead of enabling it globally)

- Per kitten: `@kitten_ui(allow_remote_control=True, remote_control_password='ls focus-tab')`.
- Per window: `launch --allow-remote-control --remote-control-password 'ls focus-*' prog`.
- From a key, without any rc config: `map f1 remote_control set-spacing margin=30`, or `map f1 remote_control_script scripts/x.py`.
- `remote_control_password "<pw>" <cmd globs…>` in kitty.conf defines passwords with command allowlists. They only apply when `allow_remote_control` is `password` or `socket` (for tty requests). Don't change the user's mode without asking.

## Floating popups (tmux display-popup)

- In-window: `launch --type=overlay` (or `overlay-main` for long-running ones) covers the current window.
- Floating and centered over everything (Wayland layer-shell, Hyprland supported): `launch --type=os-panel --os-panel edge=center-sized --os-panel lines=20 --os-panel columns=80 --os-panel focus-policy=exclusive --os-panel hide-on-focus-loss=yes ~/.config/kitty/scripts/picker.py`. See `kitten panel --help` for every `--os-panel` key. The panel is its own OS window, so pass the target window id along (`@active-kitty-window-id`) if the script acts on it.
