#!/bin/sh
# Terminal widget: rotating Gengar + fastfetch without logo. kitty window class astrax-gengar (the window rule strips the bar).
DIR="$(cd "$(dirname "$0")" && pwd)"
exec setsid kitty --class "${ASTRAX_TW_CLASS:-astrax-gengar}" --title "${ASTRAX_TW_CLASS:-astrax-gengar}" \
  -o window_padding_width=0 -o background=#000000 -o background_opacity="${ASTRAX_TW_OPACITY:-0.75}" \
  -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
  -o cursor_blink_interval=0 -o scrollback_lines=0 -o font_size=10 -o allow_remote_control=yes \
  python3 -I "$DIR/gengar-fetch.py" "$@"
