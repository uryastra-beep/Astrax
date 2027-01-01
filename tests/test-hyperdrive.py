#!/usr/bin/env python3
"""Astrax Hyperdrive logic with fake games and commands: nothing on the real session is touched.
Run: python3 tests/test-hyperdrive.py"""
import importlib.util, json, tempfile
from pathlib import Path

src = Path(__file__).resolve().parent.parent / "scripts/astrax-hyperdrive.py"
spec = importlib.util.spec_from_file_location("hyperdrive", src)
h = importlib.util.module_from_spec(spec)
spec.loader.exec_module(h)

tmp = Path(tempfile.mkdtemp())
h.CONFIG, h.SAVED, h.CGROUPS = tmp / "config.json", tmp / "state.json", tmp / "cgroup"
h.FLAG = tmp / "flag"
calls, running, dock = [], [], ["active"]


def fake_run(*cmd):
    calls.append(" ".join(cmd))
    if cmd[1] == "getoption":
        return '{"bool": true}'
    if cmd[:2] == ("powerprofilesctl", "get"):
        return "balanced"
    if "is-active" in cmd:
        return dock[0]
    return ""


h.run, h.shutil.which, h.games = fake_run, lambda _: "/bin/x", lambda extra: list(running)

reaper = "/x/reaper"
assert h.match([reaper, "SteamLaunch", "AppId=42", "--"]) == "Steam app 42"
assert h.match(["/usr/bin/java", "org.prismlauncher.EntryPoint"]) == "Minecraft"
assert h.match(["Z:\\g\\MyGame.exe"], ["mygame.exe"]) == "mygame.exe"
for argv in (["/usr/bin/steam"], ["grep", "AppId=42"], ["java", "-jar", "x.jar"], [""]):
    assert h.match(argv) is None, argv

c = h.Controller()
running.append((999999999, "Steam app 42"))
c.tick(0)
assert not h.SAVED.exists() and not calls, "off by default: a game alone does nothing"

h.save_config("auto", True)
c.tick(1)
assert h.SAVED.exists() and any("stop astrax-mac-dock" in x for x in calls)
assert "powerprofilesctl set performance" in calls
running.clear()
c.tick(2)
assert h.SAVED.exists(), "waits before letting go"
calls.clear()
c.tick(2 + h.GRACE)
assert not h.SAVED.exists()
assert "powerprofilesctl set balanced" in calls and any("start astrax-mac-dock" in x for x in calls)

h.save_config("auto", False)
h.save_config("manual", True)
dock[0] = "inactive"
calls.clear()
c.tick(20)
assert h.SAVED.exists() and not any("stop astrax" in x for x in calls)
h.save_config("effects", False)                 # changing an option while on reapplies
c.tick(21)
assert "effects" not in json.loads(h.SAVED.read_text())
h.save_config("manual", False)
calls.clear()
c.tick(22)
assert not h.SAVED.exists() and not any("start astrax" in x for x in calls), "a closed Dock stays closed"
print("hyperdrive: all checks passed")
