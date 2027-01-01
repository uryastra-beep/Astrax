#!/usr/bin/env bash
# A whole combo of terminal widgets in ONE kitty window, split by `slide` (scripts/slide.sh, tmux): no seams, shadows or gaps.
#   run-combo.sh tw1   Gargantua | Gengar on top, oscilloscope below (class astrax-oscope: the Dock looks for that one)
#   run-combo.sh tw2   Gengar | lavat on top, cava | oscilloscope below (class astrax-tw2-combo)
# One window = one font size (ASTRAX_TW_FONT), so the widgets run with --no-autofit. ASTRAX_TW_OPACITY = background opacity.
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SLIDE="$(command -v slide || echo "$HOME/scripts/slide.sh")"
GARGANTUA=(python3 -I "$DIR/gargantua/gargantua.py" --no-autofit)
GENGAR=(python3 -I "$DIR/gengar/gengar-fetch.py" --no-autofit)
WAVE=(python3 -I "$DIR/oscope.py" --no-frame --source monitor)
LAVAT=(lavat -g -c 4e1c96 -k d6b0fa -s 3 -r 6 -b 10)
CAVA=(cava -p "$DIR/tw2/cava.conf")
case "${1:-tw1}" in
  tw1) CLASS=astrax-oscope; export SLIDE_BOTTOM="${SLIDE_BOTTOM:-47%}"
       PANES=("${GARGANTUA[@]}" - "${GENGAR[@]}" - "${WAVE[@]}") ;;
  tw2) CLASS=astrax-tw2-combo
       PANES=("${GENGAR[@]}" - "${LAVAT[@]}" - "${CAVA[@]}" - "${WAVE[@]}") ;;
  *) echo "usage: run-combo.sh tw1|tw2"; exit 1 ;;
esac
OPACITY="${ASTRAX_TW_OPACITY:-0.75}"
# the 7 faintest glow levels of oscope.py, see run-oscope.sh
GLOW="$(LC_ALL=C awk -v o="$OPACITY" 'BEGIN { for (n = 1; n <= 7; n++) printf "#%02x%02x%02x@%.3f ", int(72*n/16), int(26*n/16), int(150*n/16), o + (1-o)*n/8 }')"
export SLIDE_WIDGET=1
# why a window closed: kitty's messages and its exit code (the previous run is kept as .prev)
LOG="${XDG_CACHE_HOME:-$HOME/.cache}/astrax-tw-${1:-tw1}.log"
[ -f "$LOG" ] && mv -f "$LOG" "$LOG.prev"
echo "$(date '+%F %T') start" >"$LOG"
export SLIDE_LOG="$LOG"
setsid -w kitty --class "$CLASS" --title "$CLASS" \
    -o window_padding_width=0 -o background=#000000 -o background_opacity="$OPACITY" -o transparent_background_colors="$GLOW" \
    -o hide_window_decorations=yes -o confirm_os_window_close=0 -o remember_window_size=no \
    -o cursor_blink_interval=0 -o cursor_trail=0 -o scrollback_lines=0 -o font_size="${ASTRAX_TW_FONT:-10}" \
    "$SLIDE" "${PANES[@]}" 2>>"$LOG"
echo "$(date '+%F %T') kitty exit $?" >>"$LOG"
