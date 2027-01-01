#!/usr/bin/env python3
"""Astrax Hyperdrive: frees video memory and effects while you play, and puts them back afterwards.

While active it stops the Astrax Dock, turns off Hyprland blur / shadows / animations, switches to the
performance power profile and, with dmemcg-booster installed, gives the game first claim on video memory.

  astrax-hyperdrive on | off | toggle     turn it on by hand
  astrax-hyperdrive auto on|off           turn on by itself when a game starts (off by default)
  astrax-hyperdrive set KEY true|false    KEY: stop_dock, effects, performance, vram
  astrax-hyperdrive status                JSON, used by SUPER+C > Astrax > Hyperdrive

Games: anything Steam launches, Minecraft, and the program names listed in "games" in
~/.config/astrax/hyperdrive.json (for example "games": ["mygame.exe"]).
"""
import fcntl, json, os, re, shutil, signal, subprocess, sys, time
from pathlib import Path

CONFIG = Path.home() / ".config/astrax/hyperdrive.json"
SAVED = Path.home() / ".local/state/astrax/hyperdrive.json"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
LOCK = RUNTIME / "astrax-hyperdrive.lock"
FLAG = RUNTIME / "astrax-hyperdrive"    # holds the daemon's pid while engaged, for programs that want to step aside
CGROUPS = Path("/sys/fs/cgroup")
DOCK = "astrax-mac-dock.service"
EFFECTS = ("decoration:blur:enabled", "decoration:shadow:enabled", "animations:enabled")
OPTIONS = ("stop_dock", "effects", "performance", "vram")
DEFAULTS = {"auto": False, "manual": False, **{k: True for k in OPTIONS}, "games": []}
POLL, GRACE = 2, 10


def config():
    try:
        return {**DEFAULTS, **json.loads(CONFIG.read_text())}
    except (OSError, ValueError):
        return dict(DEFAULTS)


def save_config(key, value):
    cfg = config()
    cfg[key] = value
    CONFIG.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONFIG.with_suffix(".tmp")
    tmp.write_text(json.dumps(cfg, indent=2) + "\n")
    tmp.replace(CONFIG)


def match(argv, extra=()):
    """Name of the game this command line belongs to, or None."""
    if not argv or not argv[0]:
        return None
    exe = re.split(r"[\\/]", argv[0])[-1].lower()
    if exe == "reaper" and "SteamLaunch" in argv:
        return next((f"Steam app {a[6:]}" for a in argv if a.startswith("AppId=")), None)
    if exe in ("java", "javaw.exe") and any("org.prismlauncher" in a or "net.minecraft" in a for a in argv[1:]):
        return "Minecraft"
    if exe in {str(g).lower() for g in extra}:
        return exe
    return None


def processes():
    for p in Path("/proc").iterdir():
        if p.name.isdigit():
            try:
                yield int(p.name), (p / "cmdline").read_bytes().decode(errors="replace").split("\0")
            except OSError:
                pass


def games(extra):
    return [(pid, name) for pid, argv in processes() if (name := match(argv, extra))]


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError) as e:
        print(f"{cmd[0]}: {e}", flush=True)
        return ""


def read_effect(name):
    try:
        d = json.loads(run("hyprctl", "getoption", "-j", name))
        return bool(d.get("bool", d.get("int", True)))
    except ValueError:
        return True


def set_effects(values):
    lua = "hl.config({ decoration = { blur = { enabled = %s }, shadow = { enabled = %s } }, animations = { enabled = %s } })"
    run("hyprctl", "eval", lua % tuple("true" if v else "false" for v in values))


def turn_on(cfg):
    state = {"options": {k: cfg[k] for k in OPTIONS}, "boosted": []}
    if cfg["effects"]:
        state["effects"] = [read_effect(n) for n in EFFECTS]
    if cfg["performance"] and shutil.which("powerprofilesctl"):
        state["power"] = run("powerprofilesctl", "get")
    if cfg["stop_dock"]:
        state["dock"] = run("systemctl", "--user", "is-active", DOCK) in ("active", "activating")
    write_state(state)                  # saved before changing anything, so a crash can still be undone
    FLAG.write_text(str(os.getpid()))
    if "effects" in state:
        set_effects([False] * len(EFFECTS))
    if state.get("power"):
        run("powerprofilesctl", "set", "performance")
    if state.get("dock"):
        run("systemctl", "--user", "stop", DOCK)
    print("Hyperdrive on", flush=True)


def write_state(state):
    SAVED.parent.mkdir(parents=True, exist_ok=True)
    SAVED.write_text(json.dumps(state))


def read_state():
    try:
        return json.loads(SAVED.read_text())
    except (OSError, ValueError):
        return None


def turn_off():
    FLAG.unlink(missing_ok=True)
    state = read_state()
    if state is None:
        return
    if "effects" in state:
        set_effects(state["effects"])
    if state.get("power"):
        run("powerprofilesctl", "set", state["power"])
    if state.get("dock"):
        run("systemctl", "--user", "start", DOCK)
    for path in state.get("boosted", []):       # the scope is usually gone with the game
        try:
            for region in (CGROUPS / "dmem.capacity").read_text().splitlines():
                Path(path, "dmem.low").write_text(region.split()[0] + " 0")
        except (OSError, IndexError):
            pass
    SAVED.unlink(missing_ok=True)
    print("Hyperdrive off", flush=True)


def vram_available():
    try:
        return "vidmem" in (CGROUPS / "dmem.capacity").read_text() or "vram" in (CGROUPS / "dmem.capacity").read_text()
    except OSError:
        return False


def boost(pids):
    """Protect the game's video memory (dmem cgroup). Only for a game with a scope of its own."""
    state = read_state()
    if state is None or not state["options"]["vram"] or not vram_available():
        return
    for pid in pids:
        try:
            cg = Path(f"/proc/{pid}/cgroup").read_text().split("::", 1)[1].strip()
            if not cg.endswith(".scope") or "/app.slice/" not in cg:
                continue
            scope = CGROUPS / cg.lstrip("/")
            current = (scope / "dmem.low").read_text().split("\n")
            for line in (CGROUPS / "dmem.capacity").read_text().splitlines():
                if line not in current:
                    (scope / "dmem.low").write_text(line)
            if str(scope) not in state["boosted"]:
                state["boosted"].append(str(scope))
                write_state(state)
        except (OSError, IndexError):
            pass                        # no dmem controller on this scope: nothing to do


class Controller:
    """One decision per tick; `gone` delays turning off so a game that restarts does not flicker."""
    def __init__(self):
        self.gone = None

    def tick(self, now):
        cfg = config()
        found = games(cfg["games"]) if cfg["auto"] or cfg["manual"] else []
        state = read_state()
        want = cfg["manual"] or (cfg["auto"] and bool(found))
        if want:
            self.gone = None
            if state is not None and state["options"] != {k: cfg[k] for k in OPTIONS}:
                turn_off()              # options changed while on: apply the new set
                state = None
            if state is None:
                turn_on(cfg)
            boost([pid for pid, _ in found])
        elif state is not None:
            self.gone = now if self.gone is None else self.gone
            # switched off by hand (auto off) acts at once; a closed game waits GRACE seconds
            if not cfg["auto"] or now - self.gone >= GRACE:
                turn_off()
                self.gone = None


def lock():
    f = LOCK.open("w")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        f.close()
        return None
    return f


def daemon(boot):
    held = lock()
    if held is None:
        return
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    if boot:
        save_config("manual", False)    # "on" by hand lasts for the session only
    turn_off()                          # leftovers of a session that ended badly
    c = Controller()
    try:
        while True:
            c.tick(time.monotonic())
            time.sleep(POLL)
    finally:
        turn_off()


def daemon_running():
    held = lock()
    if held is None:
        return True
    held.close()
    return False


def ensure_daemon():
    if not daemon_running():
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "daemon"], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def status():
    cfg = config()
    found = games(cfg["games"])
    return {**{k: cfg[k] for k in ("auto", "manual") + OPTIONS}, "active": read_state() is not None,
            "game": found[0][1] if found else "", "daemon": daemon_running(),
            "vramAvailable": vram_available() and shutil.which("dmemcg-booster") is not None}


def main(args):
    switch = {"on": True, "true": True, "off": False, "false": False}
    if args[:1] == ["daemon"]:
        daemon("--boot" in args)
    elif args in ([], ["status"]):
        print(json.dumps(status()))
    elif args in (["on"], ["off"], ["toggle"]):
        save_config("manual", not config()["manual"] if args[0] == "toggle" else switch[args[0]])
        ensure_daemon()
    elif len(args) == 2 and args[0] == "auto" and args[1] in switch:
        save_config("auto", switch[args[1]])
        ensure_daemon()
    elif len(args) == 3 and args[0] == "set" and args[1] in OPTIONS and args[2] in switch:
        save_config(args[1], switch[args[2]])
        ensure_daemon()
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
