#!/usr/bin/env bash
# astrax-canvas: the optional Infinite Canvas module (zoom + pan for floating windows).
#
#   astrax-canvas install     download the pinned release, build the plugins, write the defaults
#   astrax-canvas build       rebuild the plugins (after a Hyprland update)
#   astrax-canvas status      one line of JSON for the settings tab
#   astrax-canvas check       say whether it is ready, or what is missing
#   astrax-canvas enable      turn it on (it starts at the next login)
#   astrax-canvas disable     turn it off (the previous infinite-desktop comes back at the next login)
#   astrax-canvas get         the current settings as JSON
#   astrax-canvas set JSON    change settings, e.g. '{"canvas":{"pan_speed":2}}'
#   astrax-canvas hash        hash of the installed Hyprland headers
#   astrax-canvas uninstall   remove the module (your settings file stays)
#
# The code is Infinite Canvas for Hyprland by sarodscommits (MIT,
# https://codeberg.org/sarodscommits/hyprland-infinite-canvas). It is not in this repo: `install`
# clones the exact commit that was audited (PIN below) and refuses to build anything else.
# It builds into ~/.local/share/astrax/canvas and loads only if it was built against the installed
# Hyprland headers, the same rule as the reactive cursor (config/canvas.lua).
# Never hot-load the plugins (hyprctl plugin load): turning it on or off applies at the next login.
set -euo pipefail

URL="https://codeberg.org/sarodscommits/hyprland-infinite-canvas.git"
PIN="0fb34fa6e535694fa94e3d4e9d245c237b71cbf9"
PLUGINS="canvaszoom doubleborder livedrag drawterm touchcanvas"

ROOT="${XDG_DATA_HOME:-$HOME/.local/share}/astrax/canvas"
SRC="$ROOT/src"
LIB="$ROOT/lib"
STAMP="$ROOT/built.hash"
FLAG="${XDG_CONFIG_HOME:-$HOME/.config}/astrax/canvas.enabled"
CONF="${INFINITE_CANVAS_CONFIG:-$HOME/.config/hypr/infinite-canvas.lua}"
LOG="${XDG_CACHE_HOME:-$HOME/.cache}/astrax-canvas.log"
export INFINITE_CANVAS_CONFIG="$CONF"

# What Astrax changes from the upstream defaults so the canvas fits the rest of the rice:
# windows stay tiled until you press SUPER+D, the drag/resize mouse binds already exist, nothing
# touches the wallpaper settings, and the extra gimmicks start off. Zoom lives under CTRL+SUPER
# because SUPER+wheel switches workspaces here.
DEFAULTS='{
  "general": {"all_floating": false, "auto_layout": false, "mouse_binds": false, "hide_default_wallpaper": false},
  "gestures": {"zoom": "CTRL SUPER"},
  "keys": {"zoom_in": "CTRL + SUPER + equal", "zoom_out": "CTRL + SUPER + minus", "zoom_reset": "CTRL + SUPER + 0"},
  "livedrag": {"enabled": false},
  "drawterm": {"enabled": false}
}'

say() { printf '%s\n' "$*"; }
die() { printf 'astrax-canvas: %s\n' "$*" >&2; exit 1; }

# hyprland.pc doesn't always set includedir: fall back to the usual prefix
HEADERS="$(pkg-config --variable=includedir hyprland 2>/dev/null || true)"
HEADERS="${HEADERS:-/usr/include}/hyprland"

headers_hash() {
    [ -d "$HEADERS" ] || return 1
    find "$HEADERS" -type f -name '*.h*' -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1
}

missing_deps() {
    local m=()
    local c
    for c in git hyprctl python3 make g++ pkg-config; do command -v "$c" >/dev/null || m+=("$c"); done
    pkg-config --exists hyprland 2>/dev/null || m+=("hyprland-headers")
    python3 -c "import evdev" 2>/dev/null || m+=("python-evdev")
    printf '%s ' "${m[@]:-}"
}

in_input_group() { id -nG | tr ' ' '\n' | grep -qx input; }

pinned_ok() { [ -d "$SRC/.git" ] && [ "$(git -C "$SRC" rev-parse HEAD 2>/dev/null)" = "$PIN" ]; }

built_ok() {
    local p
    for p in $PLUGINS; do [ -f "$LIB/$p.so" ] || return 1; done
    return 0
}

up_to_date() {
    built_ok || return 1
    [ "$(cat "$STAMP" 2>/dev/null)" = "$(headers_hash 2>/dev/null || echo none)" ]
}

fetch_source() {
    mkdir -p "$ROOT"
    if [ ! -d "$SRC/.git" ]; then
        say "Downloading Infinite Canvas from Codeberg..."
        git clone --quiet "$URL" "$SRC"
    elif ! pinned_ok; then
        git -C "$SRC" fetch --quiet origin
    fi
    git -C "$SRC" checkout --quiet --detach "$PIN" || die "commit $PIN not found upstream"
    pinned_ok || die "the downloaded code is not the audited commit, not building it"
    # the scripts run from ROOT/scripts, exactly like upstream's own installer lays them out
    mkdir -p "$ROOT/scripts"
    install -m 0755 "$SRC"/scripts/*.py "$SRC"/scripts/*.sh "$ROOT/scripts/"
    patch_pan
    patch_nav
}

# Astrax tweak on the installed copy (not on the audited source): the canvas pans only while the pan
# modifiers are held AND the left button is down (SUPER+ALT + drag), instead of on every mouse move.
patch_pan() {
    python3 - "$ROOT/scripts/infinite_desktop_core.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
if "def pan_held" not in s:
    n = s.count('g_held("pan")')
    if n != 3:
        sys.exit("astrax-canvas: unexpected daemon source, pan patch skipped")
    s = s.replace('g_held("pan")', 'pan_held()')
    s = s.replace("def drag_active():", "def pan_held():\n    # Astrax: pan = pan modifiers + left button (drag), not just the modifiers\n    return g_held(\"pan\") and buttons == {BTN_LEFT}\n\ndef drag_active():", 1)
    open(p, "w").write(s)
PY
}

# Astrax tweak, applied to the downloaded copy right before building (the audited commit is restored
# first, so the patch never stacks): a floating window of a canvas workspace is drawn only on the
# monitor that workspace lives on. Without it Hyprland also draws the part of a panned window that
# crosses into the next screen, there unzoomed, so it looks huge next to the zoomed-out original.
patch_plugin() {
    git -C "$SRC" checkout --quiet -- plugins/canvaszoom/main.cpp || die "could not restore the audited source"
    python3 - "$SRC/plugins/canvaszoom/main.cpp" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = "    return rc<origShouldRender>(g_hShouldRender->m_original)(thisptr, w, m);\n}"
if s.count(anchor) != 1:
    sys.exit("astrax-canvas: unexpected canvaszoom source, edge patch skipped")
add = """    // Astrax: a canvas window is drawn only on the monitor its workspace lives on (no leak onto the next screen)
    if (w && w->mapped() && w->isFloating() && w->m_workspace && !(w->m_state & Desktop::View::WINDOW_STATE_PINNED)) {
        const auto home = w->m_workspace->m_monitor.lock();
        if (home && home != m && w->m_workspace == home->m_activeWorkspace && g_layoutManager->dragController()->target() != w->layoutTarget())
            return false;
    }
"""
open(p, "w").write(s.replace(anchor, add + anchor))
PY
}

# Astrax tweak on the installed copy of navigate_windows.py (restored from the audited source first):
#  * windows of a terminal-widget group (terminal-widgets/groups.json: tw1 = oscilloscope + Gengar +
#    Gargantua, ...) count as ONE window for SUPER+arrows, so the whole group is centred;
#  * each screen has its own canvas: when there is no window further in that direction on this screen,
#    the arrow hops to the neighbouring screen and centres what is there (instead of wrapping around).
patch_nav() {
    [ -f "$SRC/scripts/navigate_windows.py" ] && install -m 0755 "$SRC/scripts/navigate_windows.py" "$ROOT/scripts/"
    python3 - "$ROOT/scripts/navigate_windows.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
if "load_groups" in s:
    sys.exit(0)
a = s.find("def pan_to_window(")
b = s.find("def warp_cursor_to_monitor_center")
if a < 0 or b < 0 or a > b or s.count("def pan_to_window(") != 1:
    sys.exit("astrax-canvas: unexpected navigate_windows.py, patch skipped")
new = """def load_groups():
    \"\"\"{group: [classes]} from terminal-widgets/groups.json (Astrax), missing file = no groups.\"\"\"
    import json
    home = os.path.expanduser("~")
    for f in (os.environ.get("ASTRAX_TW_GROUPS"), home + "/.config/astrax/t-widget-groups.json",
              home + "/Astrax/terminal-widgets/groups.json"):
        try:
            if f and os.path.exists(f):
                d = json.load(open(f))
                return {k: list(v) for k, v in d.items() if isinstance(v, list)}
        except Exception:
            pass
    return {}


def build_units(floating):
    \"\"\"Windows, with every terminal-widget group folded into one box that covers all its members.\"\"\"
    groups = load_groups()
    cls_group = {c: g for g, cl in groups.items() for c in cl}
    members = {}
    units = []
    for w in floating:
        g = cls_group.get(w.get("class", ""))
        if g:
            members.setdefault(g, []).append(w)
        else:
            units.append(w)
    for g, ws in members.items():
        x0 = min(w["at"][0] for w in ws); y0 = min(w["at"][1] for w in ws)
        x1 = max(w["at"][0] + w["size"][0] for w in ws); y1 = max(w["at"][1] + w["size"][1] for w in ws)
        main_w = max(ws, key=lambda w: w["size"][0] * w["size"][1])
        units.append({"address": "group:" + g, "class": "astrax-group", "title": g, "floating": True,
                      "at": [x0, y0], "size": [x1 - x0, y1 - y0], "members": [w["address"] for w in ws],
                      "focus": main_w["address"]})
    return units


def unit_of(units, addr):
    for u in units:
        if u["address"] == addr or addr in u.get("members", ()):
            return u
    return None


def pan_to_window(floating, units, target_addr, center_x, center_y):
    target = next((u for u in units if u["address"] == target_addr), None)
    if not target:
        return

    positions = {w["address"]: (w["at"][0], w["at"][1]) for w in floating}

    tx = target["at"][0] + target["size"][0] // 2
    ty = target["at"][1] + target["size"][1] // 2
    dx = center_x - tx
    dy = center_y - ty

    exprs = []
    for w in floating:
        wx, wy = positions[w["address"]]
        exprs.append(move_window_exact_lua(int(wx + dx), int(wy + dy), w["address"]))

    batch_async(exprs)
    notify_parallax(dx, dy)

    if not is_protected(target):
        focus_window(target.get("focus", target_addr))


def monitor_center(name):
    for m in world_monitors() or []:
        if m.get("name") == name:
            w, h = logical_size(m)
            return int(m["x"] + w / 2), int(m["y"] + h / 2)
    return None


def floating_on(ws_id):
    clients = hyprctl_json(["clients"]) or []
    return [w for w in clients if w.get("workspace", {}).get("id") == ws_id and w.get("floating")]


def arrive(mon):
    \"\"\"Focus is now on `mon`: centre the window or group nearest to its centre (nothing to do on a tiled workspace).\"\"\"
    ws_id = (mon.get("activeWorkspace") or {}).get("id")
    fl = floating_on(ws_id)
    c = monitor_center(mon["name"])
    if not fl or not c:
        return
    units = build_units(fl)
    closest = min(units, key=lambda w: ((get_window_center(w)[0] - c[0]) ** 2 + (get_window_center(w)[1] - c[1]) ** 2) ** 0.5
                  + (1000 if is_protected(w) else 0))
    pan_to_window(fl, units, closest["address"], c[0], c[1])


def neighbour_monitor(cur, mons, direction):
    cw, ch = logical_size(cur)
    best = None
    for m in mons:
        if m["name"] == cur["name"]:
            continue
        w, h = logical_size(m)
        if direction == "left" and m["x"] + w <= cur["x"] + 2:
            d = cur["x"] - (m["x"] + w)
        elif direction == "right" and m["x"] >= cur["x"] + cw - 2:
            d = m["x"] - (cur["x"] + cw)
        elif direction == "up" and m["y"] + h <= cur["y"] + 2:
            d = cur["y"] - (m["y"] + h)
        elif direction == "down" and m["y"] >= cur["y"] + ch - 2:
            d = m["y"] - (cur["y"] + ch)
        else:
            continue
        if best is None or d < best[0]:
            best = (d, m)
    return best[1] if best else None


def hop(direction):
    \"\"\"Each screen is its own canvas: go to the screen in that direction. True if there was one.\"\"\"
    mons = hyprctl_json(["monitors"]) or []
    cur = next((m for m in mons if m.get("focused")), None)
    nb = neighbour_monitor(cur, mons, direction) if cur else None
    if not nb:
        return False
    dispatch('hl.dsp.focus({ monitor = "%s" })' % nb["name"])
    arrive(nb)
    return True


def in_direction(u, center, direction):
    ux, uy = get_window_center(u)
    return {"left": ux < center[0], "right": ux > center[0], "up": uy < center[1], "down": uy > center[1]}[direction]


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("left", "right", "up", "down"):
        print("Usage: navigate_windows.py <left|right|up|down>")
        sys.exit(1)

    direction = sys.argv[1]

    with desktop_lock():
        ws = hyprctl_json(["activeworkspace"])
        if not ws:
            sys.exit(1)
        workspace_id = ws["id"]

        clients = hyprctl_json(["clients"]) or []
        ws_clients = [w for w in clients if w.get("workspace", {}).get("id") == workspace_id]
        floating = [w for w in ws_clients if w.get("floating")]

        if not floating:
            # tiled: Hyprland moves focus, across screens too; on arrival centre the canvas of that screen
            before = next((m for m in (hyprctl_json(["monitors"]) or []) if m.get("focused")), None)
            movefocus(direction)
            after = next((m for m in (hyprctl_json(["monitors"]) or []) if m.get("focused")), None)
            if before and after and before["name"] != after["name"]:
                arrive(after)
            return

        units = build_units(floating)
        center_x, center_y = get_monitor_center()
        focused = hyprctl_json(["activewindow"])

        if len(units) <= 1:
            hop(direction)
            return

        near = [u for u in units
                if abs(get_window_center(u)[0] - center_x) < 100 and abs(get_window_center(u)[1] - center_y) < 100]

        if not near:
            closest = min(
                units,
                key=lambda w: (
                    ((get_window_center(w)[0] - center_x)**2 +
                     (get_window_center(w)[1] - center_y)**2) ** 0.5
                    + (1000 if is_protected(w) else 0)
                )
            )
            pan_to_window(floating, units, closest["address"], center_x, center_y)
            return

        cur = None
        if focused and focused.get("address"):
            cur = unit_of(near, focused["address"])
        if cur is None:
            cur = min(near, key=lambda u: abs(get_window_center(u)[0] - center_x) + abs(get_window_center(u)[1] - center_y))

        target = find_target(units, get_window_bounds(cur), (center_x, center_y), direction)
        if target and in_direction(target, (center_x, center_y), direction):
            pan_to_window(floating, units, target["address"], center_x, center_y)
        elif not hop(direction) and target:
            pan_to_window(floating, units, target["address"], center_x, center_y)  # no screen there: wrap round


"""
open(p, "w").write(s[:a] + new + s[b:])
PY
}

build_plugins() {
    pinned_ok || die "nothing downloaded yet: run 'astrax-canvas install'"
    local miss
    miss="$(missing_deps)"
    [ -z "${miss// /}" ] || die "missing: $miss"
    local hash
    hash="$(headers_hash)" || die "Hyprland headers not found in $HEADERS"
    patch_plugin
    mkdir -p "$LIB"
    say "Building the plugins against this Hyprland (a couple of minutes)..."
    # -B: the Makefiles only depend on main.cpp. The install target swaps each .so in with mv, so a
    # library the running session has mapped is never overwritten.
    local failed=0 p
    # shellcheck disable=SC2086
    printf '%s\n' $PLUGINS | xargs -P 3 -I{} sh -c \
        'make -B -C "$1/plugins/$2" install DEST="$3" >"$4.$2" 2>&1 && make -C "$1/plugins/$2" clean >/dev/null 2>&1' \
        _ "$SRC" {} "$LIB" "$LOG" || failed=1
    for p in $PLUGINS; do
        [ -f "$LIB/$p.so" ] || failed=1
        if [ -f "$LOG.$p" ]; then { echo "== $p"; cat "$LOG.$p"; } >>"$LOG.new"; rm -f "$LOG.$p"; fi
    done
    [ -f "$LOG.new" ] && mv -f "$LOG.new" "$LOG"
    [ "$failed" = 0 ] || die "the build failed, see $LOG"
    printf '%s\n' "$hash" >"$STAMP"
    say "Built. Log out and back in to load it (never hot-load it)."
}

write_defaults() {
    [ -f "$CONF" ] && { say "Keeping your settings: $CONF"; return 0; }
    mkdir -p "$(dirname "$CONF")"
    python3 "$ROOT/scripts/canvas_config.py" set "$DEFAULTS" >/dev/null
    say "Wrote the Astrax defaults to $CONF"
}

cmd_status() {
    local installed=false built=false uptodate=false enabled=false active=false input=false pin
    pinned_ok && installed=true
    built_ok && built=true
    up_to_date && uptodate=true
    [ -f "$FLAG" ] && enabled=true
    hyprctl plugin list 2>/dev/null | grep -q 'canvaszoom' && active=true
    in_input_group && input=true
    pin="${PIN:0:7}"
    printf '{"installed":%s,"built":%s,"upToDate":%s,"enabled":%s,"active":%s,"inputGroup":%s,"pin":"%s","missing":"%s"}\n' \
        "$installed" "$built" "$uptodate" "$enabled" "$active" "$input" "$pin" "$(missing_deps | sed 's/ *$//')"
}

cmd_check() {
    local miss
    miss="$(missing_deps)"
    [ -z "${miss// /}" ] || { say "missing: $miss"; exit 1; }
    pinned_ok || { say "not installed: run 'astrax-canvas install'"; exit 1; }
    up_to_date || { say "Hyprland changed since the last build: run 'astrax-canvas build', then log out and back in"; exit 1; }
    in_input_group || say "note: add yourself to the input group (sudo usermod -aG input \$USER) and log in again"
    if [ -f "$FLAG" ]; then say "ready and enabled"; else say "ready, not enabled"; fi
}

case "${1:-}" in
    install)
        miss="$(missing_deps)"
        [ -z "${miss// /}" ] || die "missing: $miss (install them first: sudo pacman -S --needed python-evdev git base-devel hyprland)"
        mkdir -p "$ROOT" "$(dirname "$LOG")"
        exec 9>"$ROOT.lock"
        flock -n 9 || die "another install or build is already running"
        fetch_source
        build_plugins
        write_defaults
        say "Done. Turn it on in SUPER+C > Astrax > Infinite Canvas, then log out and back in."
        ;;
    build)
        mkdir -p "$ROOT" "$(dirname "$LOG")"
        exec 9>"$ROOT.lock"
        flock -n 9 || die "another install or build is already running"
        build_plugins
        [ -f "$ROOT/scripts/canvas_config.py" ] && write_defaults
        ;;
    status) cmd_status ;;
    check) cmd_check ;;
    hash) headers_hash ;;
    patch) patch_pan; patch_nav ;;
    enable)
        up_to_date || die "not built for this Hyprland yet: run 'astrax-canvas install' (or build)"
        mkdir -p "$(dirname "$FLAG")"
        : >"$FLAG"
        say "Enabled. Log out and back in to start it."
        ;;
    disable)
        rm -f "$FLAG"
        say "Disabled. Log out and back in to get the previous infinite-desktop back."
        ;;
    get)
        [ -f "$ROOT/scripts/canvas_config.py" ] || die "not installed"
        python3 "$ROOT/scripts/canvas_config.py" get
        ;;
    set)
        [ -f "$ROOT/scripts/canvas_config.py" ] || die "not installed"
        [ -n "${2:-}" ] || die "usage: astrax-canvas set '{\"section\":{\"key\":value}}'"
        python3 "$ROOT/scripts/canvas_config.py" set "$2"
        ;;
    uninstall)
        rm -f "$FLAG"
        rm -rf "$ROOT" "$ROOT.lock"
        say "Removed $ROOT. Your settings stay in $CONF. Log out and back in to finish."
        ;;
    *)
        sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
        exit 2
        ;;
esac
