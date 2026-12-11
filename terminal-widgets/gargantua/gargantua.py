#!/usr/bin/env python3
"""Gargantua (the Interstellar black hole) in animated ASCII. Real ray tracing (gargantua_core.py), no images.
The font adapts to the window size (kitty with allow_remote_control).

  gargantua.py [--fps 14] [--rows 34] [--font-size 10] [--no-autofit] [--no-lyrics]

When the playing song has synced lyrics (word-by-word or syllable-by-syllable) the word being sung (building up
syllable by syllable) replaces the black hole, drawn big,
and the black hole comes back when there are none (see lyrics.py).
"""
import argparse, fcntl, os, re, signal, struct, subprocess, sys, termios, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gargantua_core as G

COLOR = re.compile(rb"\x1b\[38;2;(\d+);(\d+);(\d+)m")
FADE = 0.35      # seconds to fade the black hole / the lyrics out and in


def dim(b, m):
    """scale every truecolour foreground of an encoded frame by m (0..1)"""
    return COLOR.sub(lambda x: b"\x1b[38;2;%d;%d;%dm" % (int(int(x[1]) * m), int(int(x[2]) * m), int(int(x[3]) * m)), b)

RAMP = " .,:;-=+*x#%@"


def out(s):
    os.write(1, s.encode() if isinstance(s, str) else s)


def term_size():
    r, c, xp, yp = struct.unpack("HHHH", fcntl.ioctl(1, termios.TIOCGWINSZ, b"\0" * 8))
    cw, ch = (xp / c, yp / r) if xp and yp and c and r else (10.0, 20.0)
    return c, r, cw, ch, xp, yp


class Widget:
    def __init__(self, a):
        self.a, self.fs, self.c = a, a.font_size, None
        self.resized, self.alive, self.geo = True, True, None
        self.cell_aspect = 0.5
        self.cache = {}                                    # perf: loop frame k -> encoded bytes (the loop repeats exactly)

    def autofit(self, ch, H):
        if not (H and self.a.autofit):
            return False
        if self.c is None:
            self.c = ch / self.fs                          # px of cell height per point, once
        fs = max(5.0, min(40.0, round(H / (self.a.rows * self.c) * 2) / 2))
        if abs(fs - self.fs) < 0.25:
            return False
        r = subprocess.run(["kitten", "@", "set-font-size", "--", str(fs)], capture_output=True, timeout=5)
        if r.returncode:
            self.a.autofit = False
            return False
        self.fs = fs
        return True

    def layout(self):
        cols, rows, cw, ch, W, H = term_size()
        if self.autofit(ch, H):
            return                                         # the font change sends another SIGWINCH
        out("\x1b[2J")
        self.hrows = rows - 2 if (self.a.lyrics and rows >= 8) else rows      # the last two rows are for the now-playing bar
        self.geo = G.trace(cols, self.hrows, cw, ch, ss=2)
        self.cols, self.rows = cols, rows
        self.cell_aspect = cw / ch                         # cell width / height in pixels (for the big lyrics word)
        self.cache = {}                                    # new geometry: cached frames are stale

    def frame(self, t):
        rgb = G.shade(self.geo, t)                         # (Ny, Nx, 3)
        Ny, Nx, _ = rgb.shape
        ss = self.geo["ss"]
        cell = rgb.reshape(self.hrows, ss, self.cols, ss, 3).mean((1, 3))      # (rows, cols, 3)
        L = cell.max(-1)
        dens = np.clip(L * 1.1, 0, 1) ** 0.75
        idx = np.minimum((dens * (len(RAMP) - 1) + 0.5).astype(int), len(RAMP) - 1)
        idx = np.where(L < 0.035, 0, np.maximum(idx, 1))
        scale = np.where(L > 1e-4, 1.0 / np.maximum(L, 1e-4), 0)[..., None]
        col = np.clip(cell * scale * (0.5 + 0.5 * np.minimum(L * 1.6, 1.0))[..., None] * 255, 0, 255).astype(int) // 8 * 8 + 4
        col = np.minimum(col, 255)
        lines = []
        for y in range(self.hrows):
            s, last = [], None
            for x in range(self.cols):
                i = idx[y, x]
                if i == 0:
                    s.append(" "); continue
                k = (col[y, x, 0], col[y, x, 1], col[y, x, 2])
                if k != last:
                    s.append("\x1b[38;2;%d;%d;%dm" % k); last = k
                s.append(RAMP[i])
            lines.append(f"\x1b[{y + 1};1H" + "".join(s) + "\x1b[m\x1b[K")
        return "\x1b[?2026h" + "".join(lines) + "\x1b[?2026l"

    def run(self):
        signal.signal(signal.SIGWINCH, lambda *_: setattr(self, "resized", True))
        for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(s, lambda *_: setattr(self, "alive", False))
        out("\x1b[?1049h\x1b[?25l")
        per = self.a.fps * G.LOOP
        loopn = int(per) if per > 0 and per == int(per) else 0   # frames per loop (integer: each loop repeats the same frames)
        feed = None
        if self.a.lyrics:
            try:
                from lyrics import Feed
                if self.a.demo:                            # testing aid: --demo FILE[:START_SECONDS]
                    feed = Feed.__new__(Feed)
                    import threading
                    feed.lock, feed.sample, feed.cache, feed.raster, feed.alive, feed.proc, feed.req = threading.Lock(), {}, {}, {}, False, None, None
                    f, _, st = self.a.demo.partition(":")
                    feed.demo(f, float(st or 14))
                    feed.player.update(title="VAZIO - Super Slowed", artist="UdieNnx", length=130.8)
                else:
                    feed = Feed()
                if not feed.ok:
                    feed = None
            except Exception:
                feed = None
        mode, fade, last_out, last_bar, tprev = "hole", 1.0, None, None, time.time()
        try:
            t0 = time.time()
            while self.alive:
                if self.resized:
                    self.resized = False
                    self.layout()
                    t0 = time.time(); last_out = None; last_bar = None
                if self.geo is None:
                    time.sleep(0.1); continue
                now = time.time()
                dt, tprev = now - tprev, now
                want = "lyr" if (feed is not None and feed.available()) else "hole"
                if want != mode:                           # fade the current view out, swap, fade the new one in
                    fade = max(0.0, fade - dt / FADE)
                    if fade == 0.0:
                        mode = want; last_out = None; last_bar = None; out("\x1b[2J")
                else:
                    fade = min(1.0, fade + dt / FADE)
                n = int((now - t0) * self.a.fps)
                if mode == "lyr":
                    try:
                        b = feed.render(self.cols, self.rows, fade, self.cell_aspect)
                    except Exception:                      # a lyrics problem must never kill the widget: back to the black hole
                        feed.close(); feed = None; b = None
                        mode = "hole"; fade = 0.0; last_out = None; last_bar = None; out("\x1b[2J")
                    b = b.encode() if b is not None else None
                    if b is None:
                        fade = 0.0                         # lyrics vanished mid-frame: go back to the black hole
                else:
                    if loopn:                              # perf: shade each loop frame once, then replay the same bytes
                        k = n % loopn
                        b = self.cache.get(k)
                        if b is None:
                            b = self.cache[k] = self.frame(k / loopn).encode()
                    else:
                        b = self.frame((n / self.a.fps / G.LOOP) % 1.0).encode()
                    if fade < 1.0:
                        b = dim(b, fade)
                if b is not None and b != last_out:        # perf: identical frame = nothing to write
                    out(b); last_out = b
                if mode == "hole" and feed is not None and self.hrows < self.rows:
                    try:                                   # the now-playing row under the black hole (own write, once per change)
                        bb = feed.bar(self.cols, self.rows, fade).encode()
                    except Exception:
                        bb = None
                    if bb is not None and bb != last_bar:
                        out(bb); last_bar = bb
                time.sleep(max(0.005, (n + 1) / self.a.fps - (time.time() - t0)))
        finally:
            if feed is not None:
                feed.close()
            out("\x1b[?25h\x1b[?1049l")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--fps", type=float, default=14)
    ap.add_argument("--rows", type=float, default=34, help="target rows (the font size adjusts to this)")
    ap.add_argument("--font-size", type=float, default=10)
    ap.add_argument("--no-autofit", dest="autofit", action="store_false")
    ap.add_argument("--demo", default="", help=argparse.SUPPRESS)
    ap.add_argument("--no-lyrics", dest="lyrics", action="store_false", help="never show lyrics, only the black hole")
    a = ap.parse_args()
    Widget(a).run()
