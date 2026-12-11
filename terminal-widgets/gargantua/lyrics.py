"""Synced lyrics for the Gargantua widget: word-by-word (WBW) or syllable-by-syllable (WBS) when Astrax has them.

Read-only, like the island's lyrics list: the MPRIS player is polled over D-Bus and the lines come from
`~/.local/lib/iphone-notifications/island-lyrics.py` (spicy/liner bridges, user ratings, Serpantinum's lyrics cache).
Nothing is fetched here. Without D-Bus / that helper the widget simply keeps showing the black hole."""
import bisect, json, os, subprocess, threading, time, unicodedata
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HELPER = os.path.expanduser("~/.local/lib/iphone-notifications/island-lyrics.py")
MPRIS = "org.mpris.MediaPlayer2.Player"
LO, HI, POP = (138, 62, 215), (214, 176, 250), (244, 232, 255)               # the oscilloscope's purple ramp; whiter on a new word


_FONTS = {}


def font_path(text):
    """a bold sans font that has the glyphs (CJK text gets a CJK font); looked up once with fontconfig"""
    if text and all(c in "♪♫" for c in text) and os.path.exists("/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"):
        return "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"                 # the instrumental-gap note: most UI fonts lack it
    cjk = any(ord(c) >= 0x2E80 for c in text)
    if cjk not in _FONTS:
        try:
            pat = "sans:bold:lang=ja" if cjk else "sans:bold"
            _FONTS[cjk] = subprocess.run(["fc-match", "-f", "%{file}", pat], capture_output=True, text=True, timeout=3).stdout.strip()
        except Exception:
            _FONTS[cjk] = ""
    return _FONTS[cjk]


def tw(t):
    """terminal width of a string (wide CJK = 2, combining marks = 0)"""
    return sum(0 if unicodedata.combining(c) else 2 if unicodedata.east_asian_width(c) in ("W", "F") else 1 for c in t)


def clip(t, n):
    """t cut to at most n terminal columns, ending in an ellipsis when it was cut"""
    if tw(t) <= n:
        return t
    out, w = "", 0
    for c in t:
        cwid = tw(c)
        if w + cwid > n - 1:
            break
        out, w = out + c, w + cwid
    return out + "…"


def mmss(sec):
    sec = max(0, int(sec))
    return "%d:%02d" % (sec // 60, sec % 60)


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
        """intensity (2*rows x cols, 0..1) of `shown` drawn big at the place `full` would be centred.
        Two square-ish "pixels" per terminal cell (upper and lower half block)."""
        key = (full, shown, cols, rows, round(cellw, 2))
        g = self.raster.get(key)
        if g is not None:
            return g
        pw = 8
        ph = max(4, int(round(pw * 0.5 / max(cellw, 0.2))))           # a half cell is (ch/2) tall and cw wide
        W, H = cols * pw, rows * 2 * ph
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
        g = a.reshape(rows * 2, ph, cols, pw).mean((1, 3))
        g = np.clip(g * 1.35, 0, 1)
        if len(self.raster) > 200:
            self.raster.clear()
        self.raster[key] = g
        return g

    def render(self, cols, rows, mul=1.0, cellw=0.5):
        """one frame: only the word being sung (or the syllables sung so far), drawn big out of block characters.
        None = nothing to show"""
        cw_ = self.current_word(self.position())
        if cw_ is None:
            return None
        full, shown, age = cw_
        bar = rows >= 8                                               # bottom: a blank row + the "now playing" row
        wrows = rows - 2 if bar else rows
        g = self._grid(full, shown, cols, wrows, cellw)
        pop = max(0.0, 1.0 - age / 0.28)                              # brighter for the first moments of each word

        def rgb(v):
            t = min(1.0, v * 1.1)
            c = [LO[k] + (HI[k] - LO[k]) * t for k in range(3)]
            c = [c[k] + (POP[k] - c[k]) * pop * 0.8 for k in range(3)]
            return tuple(min(255, int(x * v ** 0.6 * mul) // 8 * 8 + 4) for x in c)      # dimmer edges blend into the black

        buf = ["\x1b[?2026h"]
        for y in range(wrows):
            top, bot = g[2 * y], g[2 * y + 1]
            s = [f"\x1b[{y + 1};1H\x1b[2K"]
            if max(top.max(), bot.max()) < 0.08:
                buf.append("".join(s)); continue
            last = None
            for x in range(cols):
                vt, vb = top[x], bot[x]
                ot, ob = vt >= 0.08, vb >= 0.08
                if not ot and not ob:
                    s.append("\x1b[m " if last else " "); last = None; continue
                if ot and ob:
                    ct, cb = rgb(vt), rgb(vb)
                    key = (ct, cb)
                    if key != last:
                        s.append("\x1b[38;2;%d;%d;%d;48;2;%d;%d;%dm" % (ct + cb)); last = key
                    s.append("█" if ct == cb else "▀")
                elif ot:
                    c = rgb(vt); key = (c, None)
                    if key != last:
                        s.append("\x1b[0;38;2;%d;%d;%dm" % c); last = key
                    s.append("▀")
                else:
                    c = rgb(vb); key = (c, None)
                    if key != last:
                        s.append("\x1b[0;38;2;%d;%d;%dm" % c); last = key
                    s.append("▄")
            s.append("\x1b[m")
            buf.append("".join(s))
        if bar:
            buf.append(f"\x1b[{rows - 1};1H\x1b[2K")
            buf.append(self._bar(cols, rows, mul))
        buf.append("\x1b[?2026l")
        return "".join(buf)

    def bar(self, cols, rows, mul=1.0):
        """just the "now playing" row, for the black-hole view (same bytes the lyrics view draws on its last row)"""
        return "\x1b[?2026h" + self._bar(cols, rows, mul) + "\x1b[?2026l"

    def _bar(self, cols, row, mul):
        """`Now playing: title - artist   0:30 [-------o          ] 1:10` on the last row, in the same purples"""
        with self.lock:
            p = self.player
            show = bool(p and p.get("title") and (p["status"] == "Playing" or time.monotonic() - self.last_playing < 120))
        if not show:
            return f"\x1b[{row};1H\x1b[2K"
        pos = self.position()
        length = float(p.get("length") or 0)
        if length > 0:
            pos = min(pos, length)
        name = p["title"] + (" - " + p["artist"] if p.get("artist") else "")
        t0, t1 = mmss(pos), (mmss(length) if length > 0 else "--:--")
        bw = max(12, min(36, cols // 3))
        room = cols - 4 - (len(t0) + len(t1) + 5 + bw) - 2            # 2 columns of margin each side, 2 for the gap
        label = "Now playing: "
        if room < 8:                                                  # narrow window: drop the label, then shrink the bar
            label = ""
            bw = max(8, bw - (8 - room))
            room = cols - 4 - (len(t0) + len(t1) + 5 + bw) - 2
        name = clip(name, max(0, room - tw(label)))
        gap = 2
        pad = max(2, (cols - tw(label) - tw(name) - gap - (len(t0) + len(t1) + 5 + bw)) // 2)       # the whole line centred
        k = int(round((bw - 1) * (pos / length))) if length > 0 else 0

        def fg(c, v=1.0):
            return "\x1b[38;2;%d;%d;%dm" % tuple(min(255, int(x * v * mul)) for x in c)

        return (f"\x1b[{row};1H\x1b[2K" + " " * pad + fg(LO) + label + fg(HI) + name + " " * gap + fg(HI) + t0 + " "
                + fg(LO, 0.7) + "[" + fg(LO) + "-" * k + fg(POP) + "o" + fg(LO, 0.45) + " " * (bw - 1 - k) + fg(LO, 0.7) + "] "
                + fg(HI) + t1 + "\x1b[m")
