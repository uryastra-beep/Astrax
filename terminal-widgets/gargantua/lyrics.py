"""Synced lyrics for the Gargantua widget: word-by-word (WBW) or syllable-by-syllable (WBS) when Astrax has them.

Read-only, like the island's lyrics list: the MPRIS player is polled over D-Bus and the lines come from
`~/.local/lib/iphone-notifications/island-lyrics.py` (spicy/liner bridges, user ratings, Serpantinum's lyrics cache).
Nothing is fetched here. Without D-Bus / that helper the widget simply keeps showing the black hole."""
import bisect, json, os, subprocess, threading, time
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HELPER = os.path.expanduser("~/.local/lib/iphone-notifications/island-lyrics.py")
MPRIS = "org.mpris.MediaPlayer2.Player"
RAMP = " .:-=+*#%@"
LO, HI, POP = (206, 96, 30), (255, 236, 205), (255, 252, 244)               # orange -> cream (the disk's colours), white on a new word


_FONTS = {}


def font_path(text):
    """a bold sans font that has the glyphs (CJK text gets a CJK font); looked up once with fontconfig"""
    cjk = any(ord(c) >= 0x2E80 for c in text)
    if cjk not in _FONTS:
        try:
            pat = "sans:bold:lang=ja" if cjk else "sans:bold"
            _FONTS[cjk] = subprocess.run(["fc-match", "-f", "%{file}", pat], capture_output=True, text=True, timeout=3).stdout.strip()
        except Exception:
            _FONTS[cjk] = ""
    return _FONTS[cjk]


class Feed:
    def __init__(self):
        self.lock = threading.Lock()
        self.player = None            # dict(bus, artist, title, length, trackid, identity, status, pos, at)
        self.req = None
        self.lines = []
        self.sample = {}
        self.proc = None
        self.last_playing = 0.0
        self.cache = {}               # line index -> words
        self.raster = {}              # (word, shown, cols, rows) -> intensity grid
        self.alive = True
        self.ok = os.path.exists(HELPER)
        if self.ok:
            try:
                import dbus                                 # noqa: F401
            except Exception:
                self.ok = False
        if self.ok:
            threading.Thread(target=self._poll, daemon=True).start()

    def demo(self, path, start=14.0):
        """testing aid: play a bridge/cache JSON file as if a player were running it from `start` seconds"""
        d = json.load(open(path))
        ls = d.get("lyrics", d) if isinstance(d, dict) else d
        self.lines = sorted([l for l in ls if isinstance(l, dict) and isinstance(l.get("time"), (int, float))], key=lambda l: l["time"])
        self.player = dict(bus="demo", artist="", title="demo", length=0, trackid="", identity="demo", status="Playing", pos=start, at=time.monotonic())
        self.last_playing = time.monotonic()
        self.ok = True

    # ---- player (D-Bus, in its own thread so a slow player never stalls the frames) -------------------------------
    def _poll(self):
        import dbus
        bus = None
        while self.alive:
            try:
                bus = bus or dbus.SessionBus()
                names = [n for n in bus.list_names() if str(n).startswith("org.mpris.MediaPlayer2.") and "playerctld" not in str(n)]
                best = None
                for n in names:
                    p = dbus.Interface(bus.get_object(n, "/org/mpris/MediaPlayer2"), "org.freedesktop.DBus.Properties")
                    st = str(p.Get(MPRIS, "PlaybackStatus", timeout=0.4))
                    if best is None or (st == "Playing" and best[1] != "Playing"):
                        best = (n, st, p)
                if best is None:
                    raise LookupError("no player")
                n, st, p = best
                md = p.Get(MPRIS, "Metadata", timeout=0.4)
                art = md.get("xesam:artist", [])
                artist = ", ".join(str(a) for a in art) if isinstance(art, (list, tuple, dbus.Array)) else str(art)
                title = str(md.get("xesam:title", ""))
                length = float(md.get("mpris:length", 0) or 0) / 1e6
                tid = str(md.get("mpris:trackid", ""))
                ident = str(dbus.Interface(bus.get_object(n, "/org/mpris/MediaPlayer2"), "org.freedesktop.DBus.Properties").Get("org.mpris.MediaPlayer2", "Identity", timeout=0.4))
                pos = float(p.Get(MPRIS, "Position", timeout=0.4)) / 1e6
                now = time.monotonic()
                with self.lock:
                    old = self.player
                    same = old and old["bus"] == str(n) and old["title"] == title and old["status"] == st and old.get("raw") == pos
                    # Position of some players (a phone over Bluetooth) is stale between events: when the raw value did not change
                    # keep interpolating from the last real sample instead of resetting the clock to the stale number
                    self.player = dict(bus=str(n), artist=artist, title=title, length=length, trackid=tid, identity=ident, status=st,
                                       pos=old["pos"] if same else pos, at=old["at"] if same else now, raw=pos)
                    if st == "Playing":
                        self.last_playing = now
                req = json.dumps([str(n), artist, title, length, tid, ident]) if title else None
                self._ensure_helper(req)
            except Exception:
                bus = None
                with self.lock:
                    self.player = None
                self._ensure_helper(None)
            time.sleep(0.4)

    def _ensure_helper(self, req):
        if req == self.req:
            return
        self.req = req
        if self.proc:
            try:
                self.proc.kill()
            except OSError:
                pass
            self.proc = None
        with self.lock:
            self.lines, self.sample, self.cache = [], {}, {}
        if req:
            self.proc = subprocess.Popen(["python3", "-I", HELPER, req], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            threading.Thread(target=self._read, args=(self.proc, req), daemon=True).start()

    def _read(self, proc, req):
        for line in proc.stdout:
            try:
                m = json.loads(line)
            except ValueError:
                continue
            if m.get("key") != req or self.req != req:
                return
            with self.lock:
                if m.get("kind") == "lyrics":
                    ls = [l for l in (m.get("data") or []) if isinstance(l, dict) and isinstance(l.get("time"), (int, float))]
                    self.lines = sorted(ls, key=lambda l: l["time"])
                    self.cache = {}
                elif m.get("kind") == "progress":
                    self.sample = m.get("data") or {}

    def close(self):
        self.alive = False
        if self.proc:
            try:
                self.proc.kill()
            except OSError:
                pass

    # ---- state ------------------------------------------------------------------------------------------------
    def position(self):
        with self.lock:
            p, s = self.player, self.sample
        if not p:
            return 0.0
        now = time.time()
        age = now - float(s.get("stamp", 0) or 0)
        if s and 0 <= age <= 3 and isinstance(s.get("progress"), (int, float)) and (s.get("playing") is None or s.get("playing") == (p["status"] == "Playing")):
            return float(s["progress"]) + (age * float(s.get("rate", 1) or 1) if p["status"] == "Playing" else 0.0)
        return p["pos"] + ((time.monotonic() - p["at"]) if p["status"] == "Playing" else 0.0)

    def available(self):
        """lyrics are on screen: a player is playing (or paused for under 6 s) and this track has timed lines"""
        with self.lock:
            p, ls = self.player, self.lines
        if not p or len(ls) < 2:
            return False
        if p["status"] != "Playing" and time.monotonic() - self.last_playing > 6:
            return False
        pos = self.position()
        return ls[0]["time"] - 2 <= pos <= self._end(ls[-1]) + 3

    @staticmethod
    def _end(ln):
        ws = ln.get("words") or []
        return max([w.get("endTime", 0) or 0 for w in ws if isinstance(w, dict)] + [ln["time"] + 3.0])

    # ---- the word being sung -------------------------------------------------------------------------------------
    def _words(self, i):
        """words of line i as dicts(t0, t1, full, syl=[(t, text)]); line-synced lines get an estimated split"""
        c = self.cache.get(i)
        if c is not None:
            return c
        ls = self.lines
        ln = ls[i]
        nxt = ls[i + 1]["time"] if i + 1 < len(ls) else ln["time"] + 4.0
        out = []
        raw = [w for w in (ln.get("words") or []) if isinstance(w, dict) and str(w.get("text", "")).strip()]
        if raw:
            for k, w in enumerate(raw):
                t1 = w.get("endTime") if isinstance(w.get("endTime"), (int, float)) and w["endTime"] > w["time"] else (raw[k + 1]["time"] if k + 1 < len(raw) else w["time"] + 0.8)
                syl = [(s["time"], str(s["text"])) for s in (w.get("syl") or []) if isinstance(s, dict) and isinstance(s.get("time"), (int, float)) and str(s.get("text", ""))]
                text = str(w["text"]).strip()
                if len(syl) > 1:                                  # syllable-by-syllable (WBS): the word builds up
                    text = "".join(t for _, t in syl).strip() or text
                else:
                    syl = []
                out.append(dict(t0=w["time"], t1=t1, full=text, syl=syl))
        else:                                                      # only line sync: estimate the words from their length
            toks = str(ln.get("mainText", ln.get("text", ""))).replace("\u200b", " ").split() or ["♪"]
            span = max(0.5, min(nxt - ln["time"] - 0.15, 0.42 * len(toks) + 0.8))
            wt = [len(t) + 1 for t in toks]
            t = ln["time"]
            for tok, w in zip(toks, wt):
                d = span * w / sum(wt)
                out.append(dict(t0=t, t1=t + d, full=tok, syl=[]))
                t += d
        self.cache[i] = out
        return out

    def current_word(self, pos):
        """(full word, shown part, seconds since it started) for the word being sung; None before the first line"""
        ls = self.lines
        if len(ls) < 2:
            return None
        i = bisect.bisect_right([l["time"] for l in ls], pos + 0.03) - 1
        if i < 0:
            return None
        ws = self._words(i)
        k = 0
        for j, w in enumerate(ws):
            if pos + 0.03 >= w["t0"]:
                k = j
            else:
                break
        w = ws[k]
        nxt = ls[i + 1]["time"] if i + 1 < len(ls) else float("inf")
        if k == len(ws) - 1 and pos > w["t1"] + 0.5 and nxt - pos > 1.0:
            return ("♫", "♫", pos - w["t1"])                      # instrumental gap between lines
        shown = w["full"]
        if w["syl"]:
            shown = "".join(t for ts, t in w["syl"] if pos + 0.03 >= ts).strip() or w["syl"][0][1].strip()
        return (w["full"], shown, max(0.0, pos - w["t0"]))

    def _grid(self, full, shown, cols, rows, cellw):
        """intensity (rows x cols, 0..1) of `shown` drawn big at the place `full` would be centred"""
        key = (full, shown, cols, rows, round(cellw, 2))
        g = self.raster.get(key)
        if g is not None:
            return g
        cw_, ch_ = 8, max(8, int(round(8 / max(cellw, 0.2))))        # nominal cell in pixels with the real aspect
        W, H = cols * cw_, rows * ch_
        fp = font_path(full)
        size = int(H * 0.6)
        font = ImageFont.truetype(fp, size) if fp else ImageFont.load_default()
        while size > 8:                                              # biggest size where the full word fits (80 % width, 60 % height)
            font = ImageFont.truetype(fp, size) if fp else font
            bb = font.getbbox(full)
            if bb[2] - bb[0] <= W * 0.80 and bb[3] - bb[1] <= H * 0.60:
                break
            size = int(size * 0.92)
        bb = font.getbbox(full)
        x0 = (W - (bb[2] - bb[0])) // 2 - bb[0]
        y0 = (H - (bb[3] - bb[1])) // 2 - bb[1]
        img = Image.new("L", (W, H), 0)
        ImageDraw.Draw(img).text((x0, y0), shown, fill=255, font=font)
        a = np.asarray(img, dtype=np.float32) / 255.0
        g = a.reshape(rows, ch_, cols, cw_).mean((1, 3))
        g = np.clip(g * 1.6, 0, 1)
        if len(self.raster) > 200:
            self.raster.clear()
        self.raster[key] = g
        return g

    def render(self, cols, rows, mul=1.0, cellw=0.5):
        """one frame: only the word being sung (or the syllables sung so far), drawn big. None = nothing to show"""
        cw_ = self.current_word(self.position())
        if cw_ is None:
            return None
        full, shown, age = cw_
        g = self._grid(full, shown, cols, rows, cellw)
        pop = max(0.0, 1.0 - age / 0.28)                              # brighter for the first moments of each word
        buf = ["\x1b[?2026h"]
        for y in range(rows):
            s, last = [f"\x1b[{y + 1};1H\x1b[2K"], None
            row = g[y]
            if row.max() < 0.05:
                buf.append("".join(s)); continue
            for x in range(cols):
                v = row[x]
                if v < 0.06:
                    s.append(" "); continue
                i = min(len(RAMP) - 1, int(v ** 0.8 * (len(RAMP) - 1) + 0.5))
                t = min(1.0, v * 1.15)
                col = [LO[c] + (HI[c] - LO[c]) * t for c in range(3)]
                col = [col[c] + (POP[c] - col[c]) * pop * 0.8 for c in range(3)]
                key = tuple(int(c * mul) // 8 * 8 + 4 for c in col)
                if key != last:
                    s.append("\x1b[38;2;%d;%d;%dm" % (min(key[0], 255), min(key[1], 255), min(key[2], 255))); last = key
                s.append(RAMP[i])
            s.append("\x1b[m")
            buf.append("".join(s))
        buf.append("\x1b[?2026l")
        return "".join(buf)
