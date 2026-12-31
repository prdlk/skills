#!/usr/bin/env bash
# Throwaway kitty instance for testing kittens, watchers, tab bars and
# remote-control scripts without touching the user's running kitty.
#
# Usage: sandbox.sh start [--visible] [--conf-line '<kitty.conf line>']... [--user-conf]
#        sandbox.sh exec <kitten @ command> [args...]   e.g. exec ls, exec kitten kittens/foo.py
#        sandbox.sh status | log | stop
#
# start builds a temp config dir whose entries are symlinks to the kitty config
# dir ($KITTY_CONFIG_DIRECTORY, else $XDG_CONFIG_HOME/kitty), so relative kitten,
# watcher and tab_bar.py paths resolve to the real files and edits are live
# (kittens re-run on each use; edited watchers need a sandbox restart). Its
# kitty.conf is a minimal one (socket-only remote control, no close
# confirmation) plus each --conf-line, or a copy of the user's kitty.conf with
# --user-conf (its geninclude/watchers then run: beware of side effects outside
# the config dir). The instance starts hidden (enough for remote control, no-UI
# kittens, watchers, and TUI kittens driven by send-key/get-text); --visible
# opens a real OS window for visual checks. Prints to=, dir= and log= lines.
# kitty's stdout/stderr (print() in handle_result, watcher and tab bar
# tracebacks) go to the log. One sandbox at a time.
set -euo pipefail

usage() { sed -n '2,20s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; }
die() { echo "sandbox: $*" >&2; exit 1; }

state_dir=${XDG_RUNTIME_DIR:-/tmp}/kitty-sandbox
state=$state_dir/current
src=${KITTY_CONFIG_DIRECTORY:-${XDG_CONFIG_HOME:-$HOME/.config}/kitty}

load_state() {
  [[ -f $state ]] || die "no sandbox running; use: sandbox.sh start"
  # shellcheck disable=SC1090
  source "$state"
}

alive() { kitten @ --to "$to" ls >/dev/null 2>&1; }

start() {
  local visible=0 user_conf=0 lines=() entry name
  while (($#)); do
    case $1 in
    --visible) visible=1; shift ;;
    --user-conf) user_conf=1; shift ;;
    --conf-line) lines+=("$2"); shift 2 ;;
    *) usage >&2; exit 2 ;;
    esac
  done
  if [[ -f $state ]]; then
    load_state
    alive && die "a sandbox is already running ($to); run: sandbox.sh stop"
    rm -rf "$dir" "$state"
  fi
  [[ -d $src ]] || die "kitty config dir $src not found"
  command -v kitty >/dev/null || die "kitty is not installed"

  mkdir -p "$state_dir"
  dir=$(mktemp -d "${TMPDIR:-/tmp}/kitty-sandbox.XXXXXX")
  for entry in "$src"/* "$src"/.[!.]*; do
    [[ -e $entry ]] || continue
    case ${entry##*/} in .git | kitty.conf) continue ;; esac
    ln -s "$entry" "$dir/${entry##*/}"
  done
  if ((user_conf)); then
    cp "$src/kitty.conf" "$dir/kitty.conf"
  else
    printf '%s\n' "# kitty sandbox: minimal config" "allow_remote_control socket-only" \
      "confirm_os_window_close 0" >"$dir/kitty.conf"
  fi
  ((${#lines[@]} == 0)) || printf '%s\n' "${lines[@]}" >>"$dir/kitty.conf"

  name=kitty-sandbox-$$-$RANDOM
  to=unix:@$name
  local args=(--detach --detached-log "$dir/kitty.log" --config "$dir/kitty.conf"
    --listen-on "$to" -o allow_remote_control=socket-only --session=none
    --class kitty-sandbox --directory "$PWD")
  ((visible)) || args+=(--start-as=hidden)
  KITTY_CONFIG_DIRECTORY=$dir kitty "${args[@]}"

  for _ in $(seq 50); do
    alive && break
    sleep 0.1
  done
  if ! alive; then
    cat "$dir/kitty.log" >&2 2>/dev/null || true
    rm -rf "$dir"
    die "kitty did not start listening on $to"
  fi
  pid=$(pgrep -f -- "--listen-on $to" | head -1 || true)
  printf 'to=%q\ndir=%q\npid=%q\n' "$to" "$dir" "$pid" >"$state"
  printf 'to=%s\ndir=%s\nlog=%s\n' "$to" "$dir" "$dir/kitty.log"
}

stop() {
  load_state
  if alive; then
    kitten @ --to "$to" close-window --match all >/dev/null 2>&1 || true
    sleep 0.3
  fi
  if [[ -n ${pid:-} ]] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null || true; fi
  rm -rf "$dir" "$state"
  echo "stopped"
}

case ${1:-} in
start) shift; start "$@" ;;
exec)
  shift
  (($#)) || { usage >&2; exit 2; }
  load_state
  KITTY_CONFIG_DIRECTORY=$dir exec kitten @ --to "$to" "$@"
  ;;
status)
  load_state
  printf 'to=%s\ndir=%s\nlog=%s\npid=%s\nalive=%s\n' "$to" "$dir" "$dir/kitty.log" "${pid:-}" \
    "$(alive && echo yes || echo no)"
  ;;
log) load_state; cat "$dir/kitty.log" ;;
stop) stop ;;
-h | --help) usage ;;
*) usage >&2; exit 2 ;;
esac
