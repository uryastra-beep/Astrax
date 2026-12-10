#!/usr/bin/env python3
"""Rotating ASCII Gengar + fastfetch without logo on the right. Text only: works in any truecolor terminal.

The frames (gengar/frames-ascii/fNNNN.png, transparent) are rendered by render_frames.py with Blender and are
converted to characters here (silhouette by alpha, fill by luminance, the model's purple/red/white colour).

  gengar-fetch.py [--fps 14] [--frames-dir DIR] [--refresh 10] [--config fastfetch.jsonc]
"""
import numpy as np
from PIL import Image
import argparse, fcntl, glob, os, re, signal, subprocess, struct, sys, termios, time

HERE = os.path.dirname(os.path.abspath(__file__))
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
COLG = re.compile(r"\x1b\[(\d+)G")
RAMP = " .:-=+*#%@"


def out(s):
    os.write(1, s.encode() if isinstance(s, str) else s)


def gcmd(ctrl, payload=""):
    return "\x1b_G" + ctrl + ";" + payload + "\x1b\\"


def term_size():
    """(cols, rows, cell_w_px, cell_h_px)"""
    r, c, xp, yp = struct.unpack("HHHH", fcntl.ioctl(1, termios.TIOCGWINSZ, b"\0" * 8))
    cw, ch = (xp / c, yp / r) if xp and yp and c and r else (10.0, 20.0)
    return c, r, cw, ch, xp, yp


def vis_len(s):
    return len(ANSI.sub("", s))


def fastfetch_lines(config):
    """colour fastfetch, no logo. Its alignment uses absolute 'go to column N': converted to spaces."""
    try:
        raw = subprocess.run(["fastfetch", "-c", config, "--pipe", "false"], capture_output=True, text=True, timeout=10).stdout
    except Exception as e:  # no fastfetch, or it hung: the widget does not die
        return [f"fastfetch: {e}"]
    lines = []
    for ln in raw.rstrip("\n").split("\n"):
        res, last = "", 0
        for m in COLG.finditer(ln):
            res += ln[last:m.start()]
            res += " " * max(0, int(m.group(1)) - 1 - vis_len(res))
            last = m.end()
        lines.append(res + ln[last:])
    return lines


def clip(s, width):
    """trim to 'width' visible columns without cutting escape sequences"""
    n, i, o = 0, 0, ""
    while i < len(s):
        m = ANSI.match(s, i)
        if m:
            o += m.group(0); i = m.end(); continue
        if n >= width:
            break
        o += s[i]; n += 1; i += 1
    return o + "\x1b[m"


class Widget:
    def __init__(self, a):
        self.a = a
        paths = sorted(glob.glob(os.path.join(a.frames_dir, "f*.png")))
        if not paths:
            sys.exit(f"no frames in {a.frames_dir} (run render_frames.py, see README)")
        ims = [Image.open(p).convert("RGBA") for p in paths]
        # common box for all frames: Gengar does not "dance" when the frame changes
        box = None
        for im in ims:
            b = im.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        self.ims = [im.crop(box) for im in ims]
        self.lines, self.sig = [], None
        self.resized = True
        self.alive = True
        self.art = []
        self.fs = a.font_size
        self.c = None

    def build(self, cols_max, rows_max, cw, ch):
        """ASCII frames (list of 'list of rows') that fit in cols_max x rows_max cells"""
        iw, ih = self.ims[0].size
        # cell = cw x ch px: width in columns and height in rows keep the real aspect of the image
        c = cols_max
        r = round(c * cw * ih / iw / ch)
        if r > rows_max:
            r = rows_max; c = max(4, round(r * ch * iw / ih / cw))
        arrs = []
        for im in self.ims:
            f = np.asarray(im, dtype=np.float32) / 255.0                 # straight alpha: premultiply before shrinking
            f[..., :3] *= f[..., 3:4]
            sm = np.stack([np.asarray(Image.fromarray(f[..., k]).resize((c, r), Image.BOX)) for k in range(4)], -1)
            arrs.append(sm)
        W = np.array([0.30, 0.59, 0.11], dtype=np.float32)
        purple = lambda rgb: rgb[..., 2] >= rgb[..., 0] * 0.85          # purple body; red eyes and white teeth are not
        pl = []
        for x in arrs:
            m = x[..., 3] > 0.5
            rgb = x[..., :3][m] / x[..., 3][m][:, None]
            pl.append((rgb @ W)[purple(rgb)])
        pl = np.concatenate(pl)
        lo, hi = float(np.percentile(pl, 12)), float(np.percentile(pl, 97))
        dark, light = np.array([75, 28, 140], dtype=np.float32), np.array([215, 150, 255], dtype=np.float32)
        frames = []
        for x in arrs:
            alpha = x[..., 3]
            rgb = x[..., :3] / np.maximum(alpha[..., None], 1e-3)
            lum = rgb @ W
            t = np.clip((lum - lo) / max(hi - lo, 1e-3), 0, 1)
            other = ~purple(rgb)                                         # eyes / teeth: their real colour
            dens = np.where(other, 0.80 + 0.20 * np.clip(lum * 1.5, 0, 1), 0.30 + 0.70 * t)
            col = dark + (light - dark) * t[..., None]
            teeth = other & (rgb.min(-1) > 0.55)
            eyes = other & ~teeth & (rgb[..., 0] > rgb[..., 2] * 1.25) & (lum > 0.12)
            col = np.where(teeth[..., None], np.array([245, 240, 250], dtype=np.float32), col)
            col = np.where(eyes[..., None], np.array([255, 70, 95], dtype=np.float32), col)
            col = np.where((other & ~teeth & ~eyes)[..., None], np.array([30, 10, 40], dtype=np.float32), col)   # pupils
            col = np.minimum(col.astype(np.int32) // 12 * 12 + 6, 255)
            rows = []
            for y in range(r):
                s, last = [], None
                for xx in range(c):
                    if alpha[y, xx] < 0.38:
                        s.append(" "); continue
                    ch_ = RAMP[min(len(RAMP) - 1, int(dens[y, xx] * (len(RAMP) - 1) + 0.5))]
                    k = tuple(col[y, xx])
                    if k != last:
                        s.append("\x1b[38;2;%d;%d;%dm" % k); last = k
                    s.append(ch_)
                rows.append("".join(s) + "\x1b[m")
            frames.append(rows)
        return frames, c, r

    def autofit(self, cols, rows, cw, ch, W, H):
        """font size from the window size: the text (and the ASCII) grow/shrink with it.
        Returns True if the font changed (kitty sends a new SIGWINCH and the layout runs again)."""
        if not (W and H and self.a.autofit):
            return False
        # target rows: 26 normally; a narrow window raises it so the text fits next to the ASCII
        k = 2 * W / H - 1.8                                  # ~ (columns per row) minus what the ASCII takes
        want = min(60, max(26, 47 / k)) if k > 0.3 else 60
        if self.c is None:
            self.c = ch / self.fs                            # px of cell height per point, measured only once (no feedback)
        fs = H / (want * self.c)
        fs = max(6.0, min(40.0, round(fs * 2) / 2))          # 0.5 pt steps: no jitter
        if abs(fs - self.fs) < 0.25:
            return False
        r = subprocess.run(["kitten", "@", "set-font-size", "--", str(fs)], capture_output=True, timeout=5)
        if r.returncode:
            self.a.autofit = False                           # no remote control: keep the fixed font size
            return False
        self.fs = fs
        return True

    def layout(self):
        cols, rows, cw, ch, W, H = term_size()
        if self.autofit(cols, rows, cw, ch, W, H):
            return                                           # the font change triggers another SIGWINCH
        out("\x1b[2J")
        max_c = max(8, int(cols * 0.55))
        self.art, ac, ar = self.build(max_c, max(4, rows - 2), cw, ch)
        self.art_w, self.art_h = ac, ar
        self.top = 1 + max(0, (rows - ar) // 2)
        self.left = 2
        self.text_col = ac + 5
        self.cols, self.rows = cols, rows
        self.sig = None                                              # force a redraw of the text

    def draw_text(self):
        w = self.cols - self.text_col
        start = self.top + max(0, (self.art_h - len(self.lines)) // 2)
        for i, ln in enumerate(self.lines):
            r = start + i
            if r > self.rows:
                break
            out(f"\x1b[{r};{self.text_col}H{clip(ln, w)}\x1b[K")

    def draw_art(self, i):
        if not self.art:
            return
        fr = self.art[i % len(self.art)]
        out("\x1b[?2026h" + "".join(f"\x1b[{self.top + k};{self.left}H{row}" for k, row in enumerate(fr)) + "\x1b[?2026l")

    def run(self):
        signal.signal(signal.SIGWINCH, lambda *_: setattr(self, "resized", True))
        for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(s, lambda *_: setattr(self, "alive", False))
        out("\x1b[?1049h\x1b[?25l")                                  # alternate screen, no cursor
        try:
            t0 = time.time(); last = 0.0
            while self.alive:
                if self.resized:
                    self.resized = False
                    self.layout()
                    last = 0.0
                if time.time() - last >= self.a.refresh or self.sig is None:
                    last = time.time()
                    lines = fastfetch_lines(self.a.config)
                    if self.art and lines != self.sig:
                        self.sig, self.lines = lines, lines
                        out("\x1b7"); self.draw_text(); out("\x1b8")
                n = int((time.time() - t0) * self.a.fps)
                self.draw_art(n)
                time.sleep(max(0.005, (n + 1) / self.a.fps - (time.time() - t0)))
        finally:
            out("\x1b[?25h\x1b[?1049l")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--fps", type=float, default=14)
    ap.add_argument("--frames-dir", default=os.path.join(HERE, "frames-ascii"))
    ap.add_argument("--refresh", type=float, default=10, help="seconds between fastfetch refreshes")
    ap.add_argument("--config", default=os.path.join(HERE, "fastfetch.jsonc"))
    ap.add_argument("--font-size", type=float, default=10, help="initial font size (same as run-gengar.sh)")
    ap.add_argument("--no-autofit", dest="autofit", action="store_false", help="fixed font size, do not adapt to the window")
    a = ap.parse_args()
    Widget(a).run()
