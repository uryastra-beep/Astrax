#!/usr/bin/env bash
# slide - several TUIs in one terminal (tmux underneath, its own server, your tmux is not touched)
#   slide lavat - cava - btop - htop   -> 2x2  (TL, TR, BL, BR)
#   slide lavat - cava - htop          -> TL/TR on top, htop full width below
#   slide lavat - cava                 -> half and half
# Commands may take arguments:  slide "cava" - "tte -h" ...
# Without "-" every argument is a command:   slide lavat cava btop
# Quit everything: Alt+q (or close each TUI with its own key). A mouse click changes pane.
# SLIDE_WIDGET=1: widget mode: no lines between panes, no mouse, and the tmux server stays a child of the
#   terminal (so t-widgets can pause it). SLIDE_BOTTOM=47% = height of the bottom pane (with 3 commands).
set -u

usage() {
  echo "usage: slide cmd1 - cmd2 [- cmd3 [- cmd4]]   (4 at most)"
  exit 1
}

cmds=()
if printf '%s\n' "$@" | grep -qx -- '-'; then
  cur=""
  for a in "$@"; do
    if [ "$a" = "-" ]; then
      [ -n "$cur" ] && cmds+=("$cur"); cur=""
    else
      cur="${cur:+$cur }$(printf '%q' "$a")"
    fi
  done
  [ -n "$cur" ] && cmds+=("$cur")
else
  for a in "$@"; do cmds+=("$a"); done
fi

n=${#cmds[@]}
[ "$n" -ge 1 ] || usage
if [ "$n" -gt 4 ]; then echo "slide: 4 at most (you gave $n)"; exit 1; fi
if [ "$n" -eq 1 ]; then eval "exec ${cmds[0]}"; fi

for c in "${cmds[@]}"; do
  first=${c%% *}
  command -v "$first" >/dev/null 2>&1 || { echo "slide: '$first' not found"; exit 1; }
done

unset TMUX
SOCK="slide-$$"
T=(tmux -L "$SOCK" -f /dev/null)
S="slide"

# closing the window (HUP) must not leave the server alive with the TUIs running either
[ -n "${SLIDE_NOATTACH:-}" ] || trap '"${T[@]}" kill-server 2>/dev/null' EXIT HUP TERM

# widget mode: every pane logs its exit code (if tmux dies as a whole, no "pane" line shows up)
if [ -n "${SLIDE_WIDGET:-}" ] && [ -n "${SLIDE_LOG:-}" ]; then
  for i in "${!cmds[@]}"; do
    cmds[i]="${cmds[i]}; echo \"\$(date '+%F %T') pane $((i + 1)) exited with \$?\" >>$(printf '%q' "$SLIDE_LOG")"
  done
fi

if [ -n "${SLIDE_WIDGET:-}" ]; then
  "${T[@]}" -D </dev/null >/dev/null 2>&1 &
  for _ in $(seq 50); do "${T[@]}" show-options -s escape-time >/dev/null 2>&1 && break; sleep 0.05; done
fi

dims=()
[ -n "${SLIDE_SIZE:-}" ] && dims=(-x "${SLIDE_SIZE%x*}" -y "${SLIDE_SIZE#*x}")

[ -n "${SLIDE_WIDGET:-}" ] && "${T[@]}" set -g default-shell /bin/sh
p0=$("${T[@]}" new-session -d -s "$S" "${dims[@]}" -P -F '#{pane_id}' "${cmds[0]}")
p1=$("${T[@]}" split-window -h -t "$p0" -P -F '#{pane_id}' "${cmds[1]}")
if [ "$n" -eq 3 ]; then
  p2=$("${T[@]}" split-window -v -f -t "$p0" -P -F '#{pane_id}' "${cmds[2]}")
elif [ "$n" -eq 4 ]; then
  "${T[@]}" split-window -v -t "$p0" "${cmds[2]}"
  "${T[@]}" split-window -v -t "$p1" "${cmds[3]}"
fi

"${T[@]}" set -g status off
"${T[@]}" set -g mouse on
"${T[@]}" set -g escape-time 0
"${T[@]}" set -g default-terminal tmux-256color
"${T[@]}" set -g terminal-features ',*:RGB'
"${T[@]}" set -g remain-on-exit off
"${T[@]}" set -g pane-border-style 'fg=#2a1f45'
"${T[@]}" set -g pane-active-border-style 'fg=#6d4fc2'
"${T[@]}" set -g pane-border-lines single
if [ -n "${SLIDE_WIDGET:-}" ]; then
  "${T[@]}" set -g mouse off
  "${T[@]}" set -g terminal-features ',*:RGB:sync'
  "${T[@]}" set -g pane-border-lines spaces
  "${T[@]}" set -g pane-border-style 'fg=default,bg=default'
  "${T[@]}" set -g pane-active-border-style 'fg=default,bg=default'
  if [ "$n" -eq 3 ] && [ -n "${SLIDE_BOTTOM:-}" ]; then
    "${T[@]}" resize-pane -t "$p2" -y "$SLIDE_BOTTOM"
    "${T[@]}" set-hook -g window-resized "resize-pane -t $p2 -y $SLIDE_BOTTOM ; resize-pane -t $p0 -x 50%"
  fi
fi
# Not in widget mode: Alt+q on a focused widget closed the whole window without a trace
[ -n "${SLIDE_WIDGET:-}" ] || "${T[@]}" bind -n M-q kill-server
# why it closed (run-combo.sh sets SLIDE_LOG): HUP = the window was closed; otherwise tmux ended on its own
why() { [ -n "${SLIDE_LOG:-}" ] && echo "$(date '+%F %T') slide: $*" >>"$SLIDE_LOG"; }
"${T[@]}" select-pane -t "$p0"

if [ -n "${SLIDE_NOATTACH:-}" ]; then
  echo "$SOCK"; exit 0
fi
hup=
trap 'hup=1; why "HUP, the window was closed"; "${T[@]}" kill-server 2>/dev/null' HUP TERM
"${T[@]}" attach -t "$S"
rc=$?
"${T[@]}" kill-server 2>/dev/null
# A widget only closes when its window is closed. If tmux ended on its own it is started again
# (5 times a minute at most, so a broken setup does not loop)
if [ -n "${SLIDE_WIDGET:-}" ] && [ -z "$hup" ]; then
  now=$(date +%s)
  if [ $((now - ${SLIDE_T0:-0})) -gt 60 ]; then SLIDE_T0=$now; SLIDE_N=0; fi
  SLIDE_N=$((${SLIDE_N:-0} + 1))
  if [ "$SLIDE_N" -le 5 ]; then
    why "tmux ended (attach=$rc), starting it again ($SLIDE_N/5)"
    export SLIDE_T0 SLIDE_N
    trap - EXIT HUP TERM
    sleep 1
    exec bash "$0" "$@"
  fi
  why "tmux ended 5 times in a minute, giving up"
fi
exit 0
