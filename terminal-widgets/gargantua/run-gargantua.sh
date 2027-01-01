#!/bin/sh
# Terminal widget: Gargantua (Interstellar) in ASCII. kitty window class astrax-gargantua (the window rule strips the bar).
DIR="$(cd "$(dirname "$0")" && pwd)"
exec setsid kitty --class astrax-gargantua --title astrax-gargantua \
  -o window_padding_width=0 -o background=#000000 -o background_opacity="${ASTRAX_TW_OPACITY:-0.75}" \
  -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
  -o cursor_blink_interval=0 -o scrollback_lines=0 -o font_size=10 -o allow_remote_control=yes \
  python3 -I "$DIR/gargantua.py" "$@"
