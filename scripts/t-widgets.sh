#!/usr/bin/env bash
# t-widgets: the terminal widgets on the laptop screen (oscilloscope, Gengar, Gargantua, ...).
#   t-widgets reset   put every running terminal widget back where its window rule places it,
#                     set the canvas zoom back to 100% and start the widgets that are not running
#   t-widgets hdmi    open the tw2 combo on the HDMI screen (2x2 grid, not in autostart); `t-widgets hdmi close` closes it
#   t-widgets list    show each widget: where it is now and where it belongs
#   t-widgets watch [nofix]  also puts a widget back when Hyprland squeezes it out of place (nofix: do not). Keep only the combo that is on screen running: the other groups (terminal-widgets/groups.json)
#                     are paused (SIGSTOP) while the canvas is somewhere else and resumed when they come into view
#   t-widgets resume  continue everything the watcher paused (it also does this by itself when it stops)
# The place and size come from the astrax-* window rules in hypr/config/windowrules.lua, so a new
# widget only needs its own rule (and a launcher in LAUNCHERS below to be restarted by "reset").
set -u
RULES="$HOME/.config/hypr/config/windowrules.lua"
[ -f "$RULES" ] || RULES="$HOME/Astrax/.config/hypr/config/windowrules.lua"
TW="$HOME/Astrax/terminal-widgets"
[ -d "$TW" ] || TW="$(cd "$(dirname "${BASH_SOURCE[0]}")/../terminal-widgets" 2>/dev/null && pwd)"

exec python3 -I - "${1:-reset}" "$RULES" "$TW" "${2:-}" <<'PY'
import atexit, json, os, re, signal, subprocess, sys, time

cmd, rules, tw = sys.argv[1], sys.argv[2], sys.argv[3]
LAUNCHERS = {
    "astrax-oscope":    [tw + "/run-tw1.sh"],   # the whole tw1 combo in one window
    "astrax-gengar":    [tw + "/gengar/run-gengar.sh"],
    "astrax-gargantua": [tw + "/gargantua/run-gargantua.sh"],
    # tw2: Gengar and the waveform are the same widgets under another window class
    "astrax-tw2-combo": [tw + "/run-tw2.sh"],   # the whole tw2 combo in one window
    "astrax-tw2-gengar": ["env", "ASTRAX_TW_CLASS=astrax-tw2-gengar", tw + "/gengar/run-gengar.sh"],
    "astrax-tw2-lavat":  [tw + "/tw2/run-lavat.sh"],
    "astrax-tw2-cava":   [tw + "/tw2/run-cava.sh"],
    "astrax-tw2-wave":   ["env", "ASTRAX_TW_CLASS=astrax-tw2-wave", tw + "/run-oscope.sh", "--source", "monitor"],
    # tw2h: tw2 for the HDMI screen (opened only with `t-widgets hdmi`)
    "astrax-tw2h-gengar": ["env", "ASTRAX_TW_CLASS=astrax-tw2h-gengar", tw + "/gengar/run-gengar.sh"],
    "astrax-tw2h-lavat":  ["env", "ASTRAX_TW_CLASS=astrax-tw2h-lavat", tw + "/tw2/run-lavat.sh"],
    "astrax-tw2h-cava":   ["env", "ASTRAX_TW_CLASS=astrax-tw2h-cava", tw + "/tw2/run-cava.sh"],
    "astrax-tw2h-wave":   ["env", "ASTRAX_TW_CLASS=astrax-tw2h-wave", tw + "/run-oscope.sh", "--source", "monitor"],
}
OPTIONAL = "astrax-tw2h-"   # widgets that only start on request (t-widgets hdmi), never from reset

def hc(*a):
    return subprocess.run(["hyprctl", *a], capture_output=True, text=True, timeout=6).stdout

def targets():
    out = {}
    for line in open(rules, encoding="utf-8"):
        if line.lstrip().startswith("--"):
            continue
        m = re.search(r'class\s*=\s*"\^\((astrax-[\w-]+)\)\$"', line)
        mv = re.search(r'move\s*=\s*\{\s*"?(-?\d+)"?\s*,\s*"?(-?\d+)"?\s*\}', line)
        sz = re.search(r'size\s*=\s*\{\s*(\d+)\s*,\s*(\d+)\s*\}', line)
        mon = re.search(r'monitor\s*=\s*"([^"]+)"', line)
        if m and mv and sz and mon:
            out[m.group(1)] = (mon.group(1), int(mv.group(1)), int(mv.group(2)), int(sz.group(1)), int(sz.group(2)))
    return out

def state():
    mons = {m["name"]: m for m in json.loads(hc("monitors", "-j"))}
    cls = {}
    for c in json.loads(hc("clients", "-j")):
        cls.setdefault(c["class"], []).append(c)
    return mons, cls

PAUSED_F = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "t-widgets.paused")


def group_classes():
    home = os.path.expanduser("~")
    for f in (os.environ.get("ASTRAX_TW_GROUPS"), home + "/.config/astrax/t-widget-groups.json", tw + "/groups.json"):
        try:
            if f and os.path.exists(f):
                return {k: list(v) for k, v in json.load(open(f)).items() if isinstance(v, list)}
        except Exception:
            pass
    return {}


def descendants(pids):
    """pids plus every process below them (kitty -> shell/python/cava/lavat)."""
    kids = {}
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                pp = int(open("/proc/%s/stat" % d).read().rsplit(")", 1)[1].split()[1])
            except Exception:
                continue
            kids.setdefault(pp, []).append(int(d))
    out, todo = set(), list(pids)
    while todo:
        x = todo.pop()
        if x not in out:
            out.add(x)
            todo.extend(kids.get(x, []))
    return out


def pipewire_client(pid):
    """A stopped PipeWire client stalls the whole audio graph (no app can start a stream)."""
    try:
        with open("/proc/%d/maps" % pid) as f:
            return "libpipewire" in f.read()
    except OSError:
        return False


def comm(pid):
    try:
        return open("/proc/%d/comm" % pid).read().strip()
    except OSError:
        return ""


def signal_all(pids, sig):
    if sig == signal.SIGSTOP:
        # never stop kitty: it is a Wayland client, and Hyprland can drop the connection of one that does not answer
        # (the window closes). With everything inside it stopped it has nothing to draw anyway.
        # tmux goes first: a running tmux server wakes up the panes that get stopped.
        names = {p: comm(p) for p in pids}
        pids = sorted((p for p in pids if names[p] not in ("kitty", "kitten")), key=lambda p: not names[p].startswith("tmux"))
    for pid in pids:
        if sig == signal.SIGSTOP and pipewire_client(pid):
            continue
        try:
            os.kill(pid, sig)
        except (ProcessLookupError, PermissionError):
            pass


def resume_all():
    """Continue whatever the watcher stopped (the list survives a crashed watcher)."""
    try:
        pids = json.load(open(PAUSED_F))
    except Exception:
        pids = []
    signal_all(pids, signal.SIGCONT)
    try:
        os.remove(PAUSED_F)
    except FileNotFoundError:
        pass
    return len(pids)


def visible_rect(mon, mons_by_name):
    """Part of the world a monitor shows: its own rect, or the zoomed/panned one with the canvas on."""
    m = mons_by_name[mon]
    sc = m.get("scale") or 1.0
    x, y, w, h = m["x"], m["y"], m["width"] / sc, m["height"] / sc
    try:
        z = json.loads(hc("canvaszoom", "get"))
    except Exception:
        z = None
    if z and z.get("active") and z.get("monitor") == mon:
        k, tx, ty = float(z.get("zoom") or 1), float(z.get("tx") or 0), float(z.get("ty") or 0)
        if k > 0:
            return x - tx / k, y - ty / k, w / k, h / k, True
    # zoom is only readable for the screen the cursor is on; for the other one assume it is not zoomed
    return x, y, w, h, True


def on_screen(b, mon, clients, cls_group):
    """False when the group is on another workspace than the one the monitor shows, or when an app
    window above it hides every one of its widgets (a fullscreen window, or a floating one over >=85% of each)."""
    ws = (mon.get("activeWorkspace") or {}).get("id")
    mine = [m for m in b["members"] if m[4] == ws]
    if not mine:
        return False
    above = []
    for c in clients:
        if cls_group.get(c.get("class", "")) or not c.get("mapped", True) or c.get("hidden"):
            continue
        if c.get("workspace", {}).get("id") != ws:
            continue
        if (c.get("fullscreen") or 0) > 0:
            return False
        if c.get("floating"):
            fh = c.get("focusHistoryID", -1)
            above.append((c["at"][0], c["at"][1], c["size"][0], c["size"][1], 10 ** 6 if fh < 0 else fh))
    for x, y, w, h, _, mfh in mine:
        covered = False
        for ax, ay, aw, ah, afh in above:
            if afh >= mfh:
                continue
            ix = max(0, min(x + w, ax + aw) - max(x, ax)); iy = max(0, min(y + h, ay + ah) - max(y, ay))
            if ix * iy >= 0.85 * w * h:
                covered = True
                break
        if not covered:
            return True
    return False


def fix_drift(cl, mons, T, state, last):
    """Hyprland sometimes squeezes widgets that sit off-screen back inside their monitor. Panning moves every widget
    by the same amount, so the offset of a widget from where its rule puts it must be the same for all of them on a
    screen; a widget whose offset differs from the common one is put back (after 3 ticks in a row, never the focused one)."""
    try:
        active = json.loads(hc("activewindow")).get("address")
    except Exception:
        active = None
    seen_now = set()
    for mon in {v[0] for v in T.values()}:
        if mon not in mons:
            continue
        ox, oy = mons[mon]["x"], mons[mon]["y"]
        rows = []
        for c in cl:
            t = T.get(c.get("class", ""))
            if t and t[0] == mon:
                rows.append((c, (c["at"][0] - ox - t[1], c["at"][1] - oy - t[2]), t))
        if len(rows) < 2:         # each combo can be a single window
            continue
        ds = [d for _, d, _ in rows]
        if max(d[0] for d in ds) - min(d[0] for d in ds) <= 6 and max(d[1] for d in ds) - min(d[1] for d in ds) <= 6:
            last[mon] = ds[0]         # everything agrees: remember this offset (it follows every pan)
        tally = {}
        for d in ds:
            tally.setdefault((round(d[0] / 4), round(d[1] / 4)), []).append(d)
        best = max(tally.values(), key=len)
        if len(best) * 2 > len(rows):
            dx, dy = best[0]          # most widgets agree
        elif mon in last:
            dx, dy = last[mon]        # no majority (a whole combo got squeezed): go back to the last good offset
        else:
            continue
        for c, d, t in rows:
            off = abs(d[0] - dx) > 6 or abs(d[1] - dy) > 6 or abs(c["size"][0] - t[3]) > 6 or abs(c["size"][1] - t[4]) > 6
            if not off or c["address"] == active:
                continue
            a = c["address"]; seen_now.add(a)
            state[a] = state.get(a, 0) + 1
            if state[a] >= 3:
                state.pop(a)
                hc("dispatch", 'hl.dsp.window.resize({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, t[3], t[4]))
                hc("dispatch", 'hl.dsp.window.move({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, ox + t[1] + dx, oy + t[2] + dy))
    for a in list(state):
        if a not in seen_now:
            state.pop(a)


def watch():
    import fcntl
    lock = open(os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "t-widgets.watch.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit(0)                   # another watcher is already running
    groups = group_classes()
    cls_group = {c: g for g, cl in groups.items() for c in cl}
    hidden_ticks = {}
    drift = {}
    last_ok = {}
    fixing = len(sys.argv) < 5 or sys.argv[4] != "nofix"
    Tt = {k: v for k, v in targets().items() if not k.startswith(OPTIONAL)} if fixing else {}
    paused = {}                       # group -> set of pids stopped
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    atexit.register(resume_all)
    resume_all()                      # start clean
    while True:
        try:
            mons = {m["name"]: m for m in json.loads(hc("monitors", "-j"))}
            by_id = {m["id"]: m["name"] for m in mons.values()}
            cl = json.loads(hc("clients", "-j"))
        except Exception:
            time.sleep(2)
            continue
        if Tt:
            try:
                fix_drift(cl, mons, Tt, drift, last_ok)
            except Exception:
                pass
        boxes = {}
        for c in cl:
            g = cls_group.get(c.get("class", ""))
            if not g:
                continue
            b = boxes.setdefault(g, {"x0": 1e9, "y0": 1e9, "x1": -1e9, "y1": -1e9, "pids": set(), "mon": by_id.get(c["monitor"]), "area": 0, "members": []})
            fh = c.get("focusHistoryID", -1)
            b["members"].append((c["at"][0], c["at"][1], c["size"][0], c["size"][1], c["workspace"]["id"], 10 ** 6 if fh < 0 else fh))
            b["x0"] = min(b["x0"], c["at"][0]); b["y0"] = min(b["y0"], c["at"][1])
            b["x1"] = max(b["x1"], c["at"][0] + c["size"][0]); b["y1"] = max(b["y1"], c["at"][1] + c["size"][1])
            b["pids"].add(c["pid"])
            if c["size"][0] * c["size"][1] > b["area"]:
                b["area"] = c["size"][0] * c["size"][1]
                b["mon"] = by_id.get(c["monitor"]) or b["mon"]
        for g, b in boxes.items():
            if b["mon"] not in mons:
                continue
            vx, vy, vw, vh, known = visible_rect(b["mon"], mons)
            if not known:
                continue
            seen = b["x0"] < vx + vw and b["x1"] > vx and b["y0"] < vy + vh and b["y1"] > vy
            if seen:
                seen = on_screen(b, mons[b["mon"]], cl, cls_group)
            if seen:
                hidden_ticks[g] = 0
                if g in paused:
                    signal_all(paused.pop(g), signal.SIGCONT)
            else:
                hidden_ticks[g] = hidden_ticks.get(g, 0) + 1
                if hidden_ticks[g] >= 2 and g not in paused:    # out of view for 2 ticks in a row (not just mid-animation)
                    paused[g] = descendants(b["pids"])
                    signal_all(paused[g], signal.SIGSTOP)
        for g in list(paused):        # a group that vanished (windows closed): forget it
            if g not in boxes:
                paused.pop(g)
        allp = sorted(set().union(*paused.values())) if paused else []
        try:
            json.dump(allp, open(PAUSED_F, "w"))
        except Exception:
            pass
        time.sleep(1.0)


if cmd == "resume":
    print("resumed %d process(es)" % resume_all())
    sys.exit(0)
if cmd == "watch":
    watch()
    sys.exit(0)

T = targets()
if not T:
    sys.exit("t-widgets: no astrax-* widget rules found in " + rules)
mons, clients = state()

if cmd == "list":
    for k, (mon, x, y, w, h) in T.items():
        for c in clients.get(k, []) or [None]:
            now = "not running" if c is None else "at %d,%d  %dx%d  (%s)" % (c["at"][0], c["at"][1], c["size"][0], c["size"][1], c["monitor"])
            print("%-18s %s   belongs at %s %d,%d %dx%d" % (k, now, mon, x, y, w, h))
    sys.exit(0)

hdmi_close = cmd == "hdmi" and len(sys.argv) > 4 and sys.argv[4] == "close"
if hdmi_close:
    for k in T:
        if k.startswith(OPTIONAL):
            for c in clients.get(k, []):
                hc("dispatch", 'hl.dsp.window.close({ window = "address:%s" })' % c["address"])
    print("tw2h closed")
    sys.exit(0)
if cmd not in ("reset", "hdmi"):
    sys.exit("usage: t-widgets reset | hdmi [close] | list | watch | resume")
# reset leaves the on-request widgets alone; hdmi handles only them
T = {k: v for k, v in T.items() if k.startswith(OPTIONAL) == (cmd == "hdmi")}

# zoom is per monitor: with the Infinite Canvas zoomed out on one screen its widgets look tiny there
# and normal-sized on the other. Back to 100% first (does nothing without the canvas plugin).
resume_all()  # a paused widget would not repaint at its new size
subprocess.run(["hyprctl", "canvaszoom", "reset"], capture_output=True, timeout=6)
time.sleep(0.8)

started = []
for k, (mon, x, y, w, h) in T.items():
    if mon not in mons:
        print("%s: monitor %s is not connected, skipped" % (k, mon))
        continue
    cs = clients.get(k, [])
    if not cs:
        if k in LAUNCHERS:
            subprocess.Popen(LAUNCHERS[k], start_new_session=True, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            started.append(k)
        else:
            print("%s: not running and I have no launcher for it" % k)
        continue
    ax, ay = mons[mon]["x"] + x, mons[mon]["y"] + y
    for c in cs:
        a = c["address"]
        hc("dispatch", 'hl.dsp.window.resize({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, w, h))
        hc("dispatch", 'hl.dsp.window.move({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, ax, ay))

time.sleep(5 if started else 0.7)   # let the move animation finish before checking
mons, clients = state()
if started:                         # Hyprland opens a window inside the screen: take the new ones to their real place
    for k in started:
        mon, x, y, w, h = T[k]
        for c in clients.get(k, []):
            a = c["address"]
            hc("dispatch", 'hl.dsp.window.resize({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, w, h))
            hc("dispatch", 'hl.dsp.window.move({ window = "address:%s", x = %d, y = %d, relative = false })' % (a, mons[mon]["x"] + x, mons[mon]["y"] + y))
    time.sleep(0.9)
    mons, clients = state()
bad = 0
for k, (mon, x, y, w, h) in T.items():
    if mon not in mons:
        continue
    ex, ey = mons[mon]["x"] + x, mons[mon]["y"] + y
    for c in clients.get(k, []):
        ok = abs(c["at"][0] - ex) <= 2 and abs(c["at"][1] - ey) <= 2 and abs(c["size"][0] - w) <= 2 and abs(c["size"][1] - h) <= 2
        bad += 0 if ok else 1
        print("%-18s %s  %d,%d %dx%d%s" % (k, "ok " if ok else "OFF", c["at"][0], c["at"][1], c["size"][0], c["size"][1], " (started)" if k in started else ""))
sys.exit(1 if bad else 0)
PY
