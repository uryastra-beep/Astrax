#!/bin/sh
# Terminal widget: cava (audio spectrum bars) in the oscilloscope's purples. kitty window class astrax-tw2-cava
# (the window rule in windowrules.lua strips the bar and places it).
DIR="$(cd "$(dirname "$0")" && pwd)"
exec setsid kitty --class "${ASTRAX_TW_CLASS:-astrax-tw2-cava}" --title "${ASTRAX_TW_CLASS:-astrax-tw2-cava}" \
  -o window_padding_width=0 -o background=#000000 -o background_opacity="${ASTRAX_TW_OPACITY:-0.75}" \
  -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
  -o cursor_blink_interval=0 -o scrollback_lines=0 -o font_size=10 \
  cava -p "$DIR/cava.conf" "$@"
