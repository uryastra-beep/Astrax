#!/usr/bin/env python3
"""Gargantua (the Interstellar black hole) in animated ASCII. Real ray tracing (gargantua_core.py), no images.
The font adapts to the window size (kitty with allow_remote_control).

  gargantua.py [--fps 14] [--rows 34] [--font-size 10] [--no-autofit]
"""
import argparse, fcntl, os, signal, struct, subprocess, sys, termios, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gargantua_core as G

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
        self.geo = G.trace(cols, rows, cw, ch, ss=2)
        self.cols, self.rows = cols, rows
        self.cache = {}                                    # new geometry: cached frames are stale

    def frame(self, t):
        rgb = G.shade(self.geo, t)                         # (Ny, Nx, 3)
        Ny, Nx, _ = rgb.shape
        ss = self.geo["ss"]
        cell = rgb.reshape(self.rows, ss, self.cols, ss, 3).mean((1, 3))      # (rows, cols, 3)
        L = cell.max(-1)
        dens = np.clip(L * 1.1, 0, 1) ** 0.75
        idx = np.minimum((dens * (len(RAMP) - 1) + 0.5).astype(int), len(RAMP) - 1)
        idx = np.where(L < 0.035, 0, np.maximum(idx, 1))
        scale = np.where(L > 1e-4, 1.0 / np.maximum(L, 1e-4), 0)[..., None]
        col = np.clip(cell * scale * (0.5 + 0.5 * np.minimum(L * 1.6, 1.0))[..., None] * 255, 0, 255).astype(int) // 8 * 8 + 4
        col = np.minimum(col, 255)
        lines = []
        for y in range(self.rows):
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
        try:
            t0 = time.time()
            while self.alive:
                if self.resized:
                    self.resized = False
                    self.layout()
                    t0 = time.time()
                if self.geo is None:
                    time.sleep(0.1); continue
                el = time.time() - t0
                n = int(el * self.a.fps)
                if loopn:                                  # perf: shade each loop frame once, then replay the same bytes
                    k = n % loopn
                    b = self.cache.get(k)
                    if b is None:
                        b = self.cache[k] = self.frame(k / loopn).encode()
                    out(b)
                else:
                    out(self.frame((n / self.a.fps / G.LOOP) % 1.0))
                time.sleep(max(0.005, (n + 1) / self.a.fps - (time.time() - t0)))
        finally:
            out("\x1b[?25h\x1b[?1049l")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--fps", type=float, default=14)
    ap.add_argument("--rows", type=float, default=34, help="target rows (the font size adjusts to this)")
    ap.add_argument("--font-size", type=float, default=10)
    ap.add_argument("--no-autofit", dest="autofit", action="store_false")
    a = ap.parse_args()
    Widget(a).run()
