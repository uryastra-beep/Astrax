#!/usr/bin/env bash
# Opens the oscilloscope in its own kitty window: no padding, #000000 background, no frame (the wave covers the whole window).
# Close with q inside the window. Extra arguments go to oscope.py (e.g. --source monitor).
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# kitty only makes the pure black cells see-through. The 7 faintest glow levels of oscope.py (GLOW_RGB * n/16) get an
# opacity in between, so the glow fades into the transparent background instead of ending in a dark box.
OPACITY="${ASTRAX_TW_OPACITY:-0.75}"
GLOW="$(LC_ALL=C awk -v o="$OPACITY" 'BEGIN { for (n = 1; n <= 7; n++) printf "#%02x%02x%02x@%.3f ", int(72*n/16), int(26*n/16), int(150*n/16), o + (1-o)*n/8 }')"
exec setsid kitty --class "${ASTRAX_TW_CLASS:-astrax-oscope}" --title "${ASTRAX_TW_CLASS:-astrax-oscope}" \
    -o window_padding_width=0 -o background=#000000 -o background_opacity="$OPACITY" -o transparent_background_colors="$GLOW" \
    -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
    -o cursor_blink_interval=0 -o scrollback_lines=0 \
    python3 -I "$DIR/oscope.py" --no-frame "$@"
