#!/bin/sh
# Terminal widget: lavat (lava lamp) in the oscilloscope's purples. kitty window class astrax-tw2-lavat
# (the window rule in windowrules.lua strips the bar and places it).
exec setsid kitty --class "${ASTRAX_TW_CLASS:-astrax-tw2-lavat}" --title "${ASTRAX_TW_CLASS:-astrax-tw2-lavat}" \
  -o window_padding_width=0 -o background=#000000 -o background_opacity="${ASTRAX_TW_OPACITY:-0.75}" \
  -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
  -o cursor_blink_interval=0 -o scrollback_lines=0 -o font_size=10 \
  lavat -g -c 4e1c96 -k d6b0fa -s 3 -r 6 -b 10 "$@"
