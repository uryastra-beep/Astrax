#!/usr/bin/env bash
# Opens the oscilloscope in its own kitty window: no padding, #000000 background, no frame (the wave covers the whole window).
# Close with q inside the window. Extra arguments go to oscope.py (e.g. --source monitor).
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec setsid kitty --class "${ASTRAX_TW_CLASS:-astrax-oscope}" --title "${ASTRAX_TW_CLASS:-astrax-oscope}" \
    -o window_padding_width=0 -o background=#000000 -o background_opacity=1 \
    -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
    -o cursor_blink_interval=0 -o scrollback_lines=0 \
    python3 -I "$DIR/oscope.py" --no-frame "$@"
