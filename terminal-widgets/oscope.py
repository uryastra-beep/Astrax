#!/usr/bin/env python3
"""Terminal oscilloscope: the wave morphs with the audio (it does not scroll).

Shows the most recent audio window (~60 ms) triggered on a zero crossing, like a real
oscilloscope, with temporal smoothing so the shape changes with inertia instead of in jumps.
Braille (2x4 dots per cell) + dark purple truecolor on black #000000, no graticule dots, with ghost lines (echoes). Needs numpy.
60 fps by default, brightness antialiasing (sub-dot motion) and synchronised output (no tearing).
Quit with q or Ctrl+C.

  python3 oscope.py                      # synthetic demo (kick + hats), does not touch your audio
  python3 oscope.py --source monitor     # real audio: what the system is playing (parec)
  python3 oscope.py --smooth 0.12        # more inertia (default 0.04 s); 0.01 = almost raw
  python3 oscope.py --echoes 10 --echo-gap 0.04   # more lines
  python3 oscope.py --glow 1.6           # more glow (0 = no glow)
  python3 oscope.py --no-frame           # no frame: covers the whole window
  python3 oscope.py --fps 120            # if your screen/terminal can take it
  python3 oscope.py --window 40          # ms of audio on screen (default 60)
  ffmpeg -i x.mp4 -f s16le -ac 1 -ar 48000 - | python3 oscope.py --source stdin   # audio from a file
  python3 oscope.py --dump 3 --size 100x28   # 3 frames as plain text (test without a terminal)
"""
import argparse, os, select, signal, subprocess, sys, termios, threading, time, traceback, tty
import numpy as np

# palette of the trace: dark -> electric blue -> bluish white
STOPS = ((0.00, (34, 12, 70)), (0.35, (78, 28, 150)), (0.70, (138, 62, 215)), (1.00, (214, 176, 250)))
LEVELS = 24
FRAME_RGB = (58, 24, 112)
GRID_RGB = (30, 12, 60)
BG = "48;2;0;0;0"                 # pure black background #000000 (painted in every cell, independent of the terminal theme)
HALO = 0.42                       # halo brightness relative to the core
GLOW_RGB = (72, 26, 150)          # glow colour (cell background) at full intensity
GL = 16                           # glow levels
_SGR = {}


def sgr(lf, lg):
    """Escape fg (trace level lf; -1 = no trace) + background (glow level lg; 0 = pure black)."""
    k = (lf, lg)
    if k not in _SGR:
        f = lerp_color((lf + 1) / LEVELS) if lf >= 0 else GRID_RGB
        b = tuple(int(c * lg / GL) for c in GLOW_RGB)
        _SGR[k] = "\x1b[38;2;%d;%d;%d;48;2;%d;%d;%dm" % (f + b)
    return _SGR[k]
CUT = 0.08                        # below this the dot is turned off


def lerp_color(v):
    for (a, ca), (b, cb) in zip(STOPS, STOPS[1:]):
        if v <= b:
            k = (v - a) / (b - a)
            return tuple(int(ca[i] + (cb[i] - ca[i]) * k) for i in range(3))
    return STOPS[-1][1]


def fg(rgb):
    return "\x1b[38;2;%d;%d;%d;%sm" % (rgb + (BG,))


ESC = [fg(lerp_color((i + 1) / LEVELS)) for i in range(LEVELS)]
F_ESC, G_ESC = fg(FRAME_RGB), fg(GRID_RGB)
BR = [chr(0x2800 + i) for i in range(256)]
# braille bit per (row dy, column dx) inside a 2x4 cell
WEIGHTS = np.array([[0x01, 0x08], [0x02, 0x10], [0x04, 0x20], [0x40, 0x80]], dtype=np.uint16)


def box(a, r, axis):
    """Box blur of radius r along one axis (sums of shifted slices, zero borders)."""
    out, n = np.zeros_like(a), a.shape[axis]
    for d in range(-r, r + 1):
        lo, hi = max(0, d), min(n, n + d)                       # out[i] += a[i - d]
        dst = [slice(None), slice(None)]
        src = [slice(None), slice(None)]
        dst[axis], src[axis] = slice(lo, hi), slice(lo - d, hi - d)
        out[tuple(dst)] += a[tuple(src)]
    return out / (2 * r + 1)


# ---------------------------------------------------------------------------
# Audio sources: .sr, .advance(dt) and .latest(n) -> last n samples (float32 in [-1, 1])
# ---------------------------------------------------------------------------
class Synth:
    """Demo without real audio: kick with a pitch sweep + off-beat hats + bass + synth."""
    sr = 24000

    def __init__(self, bpm=150):
        self.bpm, self.n, self.buf, self.rng = bpm, 0, np.zeros(0, np.float32), np.random.default_rng()

    def advance(self, dt):
        m = max(1, int(dt * self.sr))
        t = (self.n + np.arange(m)) / self.sr
        self.n += m
        beat = 60.0 / self.bpm
        ph = t % beat                                              # time since the last hit
        f = 46 + 110 * np.exp(-ph * 22)                            # kick: pitch sweep 156 -> 46 Hz
        kick = np.tanh(2.4 * np.sin(2 * np.pi * f * ph * 0.6 + 6 * (1 - np.exp(-ph * 22)))) * np.exp(-ph * 7)
        hat = (self.rng.random(m) * 2 - 1) * np.exp(-((t + beat / 2) % beat) * 55) * 0.35   # off-beat hat
        notes = np.array([220.0, 262.0, 196.0, 247.0])[(t / (beat * 4)).astype(int) % 4]
        lead = 0.18 * np.sin(2 * np.pi * notes * t) * (0.5 + 0.5 * np.sin(t * 5.3))
        s = 0.8 * kick + hat + lead + 0.06 * np.sin(2 * np.pi * 55 * t)
        self.buf = np.concatenate((self.buf, np.clip(s, -1, 1).astype(np.float32)))[-16384:]

    def latest(self, n):
        b = self.buf[-n:]
        return b if len(b) == n else np.concatenate((np.zeros(n - len(b), np.float32), b))


class Stream:
    """Mono s16le PCM from a pipe (parec of the system monitor, or stdin)."""

    def __init__(self, fobj, sr, proc=None, threaded=True):
        self.f, self.sr, self.proc, self.threaded = fobj, sr, proc, threaded
        self.ring, self.lock = bytearray(), threading.Lock()
        if threaded:
            threading.Thread(target=self._pump, daemon=True).start()

    def _pump(self):
        while True:
            chunk = self.f.read(1024)
            if not chunk:
                return
            self._push(chunk)

    def _push(self, chunk):
        with self.lock:
            self.ring += chunk
            if len(self.ring) > 65536:
                del self.ring[:-32768]

    def advance(self, dt):                                         # only in --dump (no thread): reads what "plays" in dt
        if not self.threaded:
            self._push(self.f.read(int(dt * self.sr) * 2))

    def latest(self, n):
        with self.lock:
            raw = bytes(self.ring[-2 * n:])
        a = np.frombuffer(raw[: len(raw) // 2 * 2], dtype=np.int16).astype(np.float32) / 32768.0
        return a if len(a) == n else np.concatenate((np.zeros(n - len(a), np.float32), a))

    def close(self):
        if self.proc:
            self.proc.terminate()


def open_source(name, threaded=True):
    if name == "synth":
        return Synth()
    if name == "stdin":
        return Stream(sys.stdin.buffer, 48000, threaded=threaded)
    p = subprocess.Popen(["parec", "--device=@DEFAULT_MONITOR@", "--format=s16le", "--rate=48000", "--channels=1",
                          "--latency-msec=10"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return Stream(p.stdout, 48000, proc=p)


# ---------------------------------------------------------------------------
class Scope:
    def __init__(self, cols, rows, source, window_ms=60.0, smooth=0.04, gain=1.0, echoes=8, echo_gap=0.055, glow=1.0, frame=True):
        self.src, self.window_ms, self.smooth, self.gain = source, window_ms, max(smooth, 1e-3), gain
        self.echoes, self.echo_gap, self.glow = echoes, max(echo_gap, 0.005), glow
        self.frame = frame
        self.peak, self.t, self.hist = 0.0, 0.0, []
        self.resize(cols, rows)

    def resize(self, cols, rows):
        self.cols, self.rows = max(cols, 12), max(rows, 6)
        m = 2 if self.frame else 0                               # no frame: the wave fills the whole window
        self.C, self.R = self.cols - m, self.rows - m            # usable cells
        self.dw, self.dh = self.C * 2, self.R * 4                # usable dots
        self.I = np.zeros((self.dh, self.dw), np.float32)        # intensity of each dot
        self.disp = np.zeros(self.dw, np.float32)                # displayed shape (smoothed over time)
        self.hist = []                                           # old echoes have another width: drop them on resize
        self.G = np.zeros((self.R, self.C), np.float32)           # glow per cell
        self.rows_col = np.arange(self.dh, dtype=np.float32)[:, None]
        self.buf_a, self.buf_b = np.empty((self.dh, self.dw), np.float32), np.empty((self.dh, self.dw), np.float32)
        self._build_static()

    def _build_static(self):
        title, C = " WAVEFORM ", self.C
        top = "".join(title[c - 2] if 2 <= c < 2 + len(title) else "─" for c in range(1, self.cols - 1))
        self.top = F_ESC + "┌" + top + "┐"
        self.bottom = F_ESC + "└" + "─" * C + "┘"
        self.bg = [" " * C] * self.R                              # plain interior: no dots or graticule

    # --- audio -> forma objetivo ------------------------------------------
    def target(self, dt):
        sr = self.src.sr
        n = max(64, int(sr * self.window_ms / 1000))
        buf = self.src.latest(2 * n)
        k = max(2, int(sr * 0.0025))                             # low-pass ~2.5 ms: the trigger locks onto the bass
        cs = np.concatenate(([0.0], np.cumsum(buf, dtype=np.float64)))
        lp = (cs[k:] - cs[:-k]) / k                              # lp[j] = mean of buf[j : j+k]
        cross = np.flatnonzero((lp[:-1] <= 0.0) & (lp[1:] > 0.0)) + 1 + k // 2
        cross = cross[cross <= n]
        start = int(cross[-1]) if len(cross) else n              # last rising crossing; no crossing: the most recent samples
        seg = buf[start:start + n]
        rms = float(np.sqrt(np.mean(seg * seg)))
        self.peak = max(rms, self.peak * float(np.exp(-dt / 1.2)))   # RMS AGC: fast attack, slow release
        g = self.gain * min(0.40 / max(self.peak, 0.02), 14.0)       # the wave fills ~half the height; peaks clip at the edge
        edges = (np.arange(self.dw) * n) // self.dw
        mean = np.add.reduceat(seg, edges) / np.diff(np.append(edges, n))
        hi, lo = np.maximum.reduceat(seg, edges), np.minimum.reduceat(seg, edges)
        ext = np.where(np.abs(hi) >= np.abs(lo), hi, lo)
        return np.clip((mean + 0.6 * (ext - mean)) * g, -1.0, 1.0).astype(np.float32)

    def step(self, dt):
        self.src.advance(dt)
        tgt = self.target(dt)
        a = 1.0 - float(np.exp(-dt / self.smooth))               # inertia: the shape morphs, it does not jump
        self.disp += (tgt - self.disp) * a
        self.t += dt
        if not self.hist or self.t - self.hist[-1][0] >= self.echo_gap:       # snapshot of the shape every echo_gap s
            self.hist.append((self.t, self.disp.copy()))
        life = self.echoes * self.echo_gap
        self.hist = [(tb, d) for tb, d in self.hist if self.t - tb < life and len(d) == self.dw]
        self.I.fill(0.0)
        for tb, d in self.hist:                                  # echoes: thin lines that fade with age
            f = float(np.exp(-(self.t - tb) / (life / 2.6)))
            if f > 0.1:
                self.draw(d, f * 0.8, halo=False)
        if self.glow > 0:
            echo = self.I.copy()
            self.I.fill(0.0)
        self.draw(self.disp, 1.0, halo=True)                     # current trace: bright, with halo
        if self.glow > 0:                                        # glow = cell background colour, accumulated where the trace is dense
            cell = self.cells()[2]                               # mean trace light per cell
            self.G = np.clip((cell * 0.8 + box(box(cell, 1, 0), 3, 1) * 2.5) * self.glow, 0.0, 1.0)
            np.maximum(self.I, echo, out=self.I)
        self.I[self.I < CUT] = 0.0

    def draw(self, disp, gain, halo):
        mid, half = (self.dh - 1) / 2 + 0.5, self.dh / 2 - 2
        y = (mid - disp * half).astype(np.float32)               # trace centre in continuous dot coordinates
        prev = np.concatenate(([y[0]], y[:-1]))
        lo, hi = np.minimum(prev, y), np.maximum(prev, y)        # join neighbouring columns without gaps
        lmin, hmax = float(lo.min()), float(hi.max())
        for m, g in ((0.5, gain), (1.5, gain * HALO)) if halo else ((0.5, gain),):
            # perf: only the rows the trace can touch (outside them the coverage is exactly 0 and I >= 0 stays as is)
            ra, rb = max(0, int(np.floor(lmin - m)) - 1), min(self.dh, int(np.ceil(hmax + m)) + 2)
            if ra >= rb:
                continue
            r0 = self.rows_col[ra:rb]
            a, b, I = self.buf_a[ra:rb], self.buf_b[ra:rb], self.I[ra:rb]
            np.minimum(r0 + 1, hi + m, out=a)                    # coverage of each dot by the trace = antialiasing
            np.maximum(r0, lo - m, out=b)
            a -= b
            np.clip(a, 0.0, 1.0, out=a)
            a *= g
            np.maximum(I, a, out=I)

    def cells(self):
        """Per 2x4 braille cell: (bits of lit dots, max brightness, mean brightness)."""
        bits = np.zeros((self.R, self.C), np.uint16)
        mx, tot = np.zeros((self.R, self.C), np.float32), np.zeros((self.R, self.C), np.float32)
        for dy in range(4):
            for dx in range(2):
                v = self.I[dy::4, dx::2]
                bits += (v > 0) * WEIGHTS[dy, dx]
                np.maximum(mx, v, out=mx)
                tot += v
        return bits, mx, tot / 8.0

    # --- render ----------------------------------------------------------
    def render(self, color=True):
        R, C = self.R, self.C
        bits, mx, _ = self.cells()
        lf = np.minimum(LEVELS - 1, (mx * LEVELS).astype(np.int32))
        lg = (self.G * GL).astype(np.int32) if self.glow > 0 else np.zeros((R, C), np.int32)
        out = [self.top if color else self.top[len(F_ESC):]] if self.frame else []
        if color:                                                # perf: same bytes as the generic loop below, with
            return self._render_color(bits, lf, lg, out)         # plain-int lists and a precomputed escape table
        for cy in range(R):
            idx = np.flatnonzero((bits[cy] > 0) | (lg[cy] > 0)).tolist()
            bgrow, row, prev, cur = self.bg[cy], [], 0, None
            brow, frow, grow = bits[cy], lf[cy], lg[cy]
            for cx in idx:
                if cx > prev:
                    if color and cur != "static":
                        row.append(G_ESC)
                    row.append(bgrow[prev:cx])
                    cur = "static"
                b, g = int(brow[cx]), int(grow[cx])
                if color:
                    key = (int(frow[cx]) if b else -1, g)
                    if key != cur:
                        row.append(sgr(*key))
                        cur = key
                    row.append(BR[b] if b else " ")
                else:
                    row.append(BR[b] if b else "░")
                prev = cx + 1
            if prev < C:
                if color and cur != "static":
                    row.append(G_ESC)
                row.append(bgrow[prev:])
            body = "".join(row)
            if not self.frame:
                out.append(body)
            elif color:
                out.append(F_ESC + "│" + body + F_ESC + "│")
            else:
                out.append("│" + body + "│")
        if self.frame:
            out.append(self.bottom if color else self.bottom[len(F_ESC):])
        if not color:
            return "\n".join(out)
        return "\x1b[?2026h\x1b[H" + ("\x1b[48;2;0;0;0m\x1b[K\n").join(out) + "\x1b[48;2;0;0;0m\x1b[K\x1b[0m\x1b[?2026l"

    def _render_color(self, bits, lf, lg, out):
        """Colour path of render() (identical output): ints from tolist() and key code (lf+1)*32+g instead of tuples."""
        C, tab, br, bgr, gesc = self.C, _SGR_TAB, BR, self.bg, G_ESC
        STATIC = -2
        rows_b, rows_f, rows_g = bits.tolist(), lf.tolist(), lg.tolist()
        nz = ((bits > 0) | (lg > 0))
        for cy in range(self.R):
            brow, frow, grow = rows_b[cy], rows_f[cy], rows_g[cy]
            bgrow, row, prev, cur = bgr[cy], [], 0, None
            ap = row.append
            for cx in np.flatnonzero(nz[cy]).tolist():
                if cx > prev:
                    if cur != STATIC:
                        ap(gesc)
                    ap(bgrow[prev:cx])
                    cur = STATIC
                b = brow[cx]
                key = (frow[cx] + 1 if b else 0) * 32 + grow[cx]
                if key != cur:
                    ap(tab[key])
                    cur = key
                ap(br[b] if b else " ")
                prev = cx + 1
            if prev < C:
                if cur != STATIC:
                    ap(gesc)
                ap(bgrow[prev:])
            body = "".join(row)
            out.append(F_ESC + "│" + body + F_ESC + "│" if self.frame else body)
        if self.frame:
            out.append(self.bottom)
        return "\x1b[?2026h\x1b[H" + ("\x1b[48;2;0;0;0m\x1b[K\n").join(out) + "\x1b[48;2;0;0;0m\x1b[K\x1b[0m\x1b[?2026l"


# perf: every escape render() can ask for, by key code (lf + 1) * 32 + lg (lf in -1..LEVELS-1, lg in 0..GL); built with sgr()
_SGR_TAB = {(lf + 1) * 32 + g: sgr(lf, g) for lf in range(-1, LEVELS) for g in range(GL + 1)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fps", type=int, default=60)
    ap.add_argument("--source", choices=("synth", "monitor", "stdin"), default="synth")
    ap.add_argument("--window", type=float, default=60.0, help="ms of audio on screen (60 = like the reference video)")
    ap.add_argument("--smooth", type=float, default=0.04, help="smoothing time constant (s); lower = rawer")
    ap.add_argument("--gain", type=float, default=1.0)
    ap.add_argument("--glow", type=float, default=1.0, help="phosphor bloom brightness (0 = no glow)")
    ap.add_argument("--no-frame", action="store_true", help="no frame or title: the wave covers the whole window")
    ap.add_argument("--echoes", type=int, default=8, help="ghost lines (0 = no echoes)")
    ap.add_argument("--echo-gap", type=float, default=0.055, help="seconds between echoes")
    ap.add_argument("--dump", type=int, default=0, help="print N frames as plain text and exit")
    ap.add_argument("--size", default="", help="WxH (with --dump)")
    a = ap.parse_args()

    if a.dump:
        w, h = (int(n) for n in (a.size or "100x28").split("x"))
        s = Scope(w, h, open_source(a.source, threaded=False), a.window, a.smooth, a.gain, a.echoes, a.echo_gap, a.glow, not a.no_frame)
        for _ in range(a.dump):
            for _ in range(15):
                s.step(1 / 30)
            print(s.render(color=False), end="\n\n")
        return

    cols, rows = os.get_terminal_size()
    src = open_source(a.source)
    scope = Scope(cols, rows, src, a.window, a.smooth, a.gain, a.echoes, a.echo_gap, a.glow, not a.no_frame)
    tin = sys.stdin if a.source != "stdin" else open("/dev/tty")      # with stdin=audio, the keys come from /dev/tty
    fd, old = tin.fileno(), None
    try:
        old = termios.tcgetattr(fd)
        tty.setcbreak(fd)
    except termios.error:
        pass
    sys.stdout.write("\x1b[?1049h\x1b[?25l\x1b[48;2;0;0;0m\x1b[2J")
    resized = []
    signal.signal(signal.SIGWINCH, lambda *_: resized.append(1))
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    frame = 1.0 / max(a.fps, 1)
    last = deadline = time.monotonic()
    shown = None                                                        # last frame written to the terminal
    try:
        while True:
            if resized:
                resized.clear()
                c, r = os.get_terminal_size()
                scope.resize(c, r)
                sys.stdout.write("\x1b[48;2;0;0;0m\x1b[2J")
                shown = None                                            # the screen was cleared: draw the next frame
            now = time.monotonic()
            try:
                scope.step(min(now - last, 0.1))
                frame_txt = scope.render()
            except Exception:                                           # the window never closes because of one frame's error
                with open("/tmp/oscope-error.log", "a") as lf:
                    lf.write(traceback.format_exc() + "\n")
                c, r = os.get_terminal_size()
                scope.resize(c, r)
                frame_txt = ""
            last = now
            if frame_txt != shown:                                      # perf: an identical frame is already on screen
                sys.stdout.write(frame_txt)                             # (silence): skip it, kitty does not redraw
                sys.stdout.flush()
                shown = frame_txt
            deadline += frame                                           # fixed pace: subtract what the frame took
            if deadline < time.monotonic() - frame:
                deadline = time.monotonic()
            quit_ = False
            while (left := deadline - time.monotonic()) > 0:
                if old is not None and select.select([tin], [], [], left)[0]:
                    if tin.read(1).lower() == "q":
                        quit_ = True
                        break
                elif old is None:
                    time.sleep(left)
            if quit_:
                break
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write("\x1b[0m\x1b[?25h\x1b[?1049l")
        sys.stdout.flush()
        if old is not None:
            termios.tcsetattr(fd, termios.TCSADRAIN, old)
        if hasattr(src, "close"):
            src.close()


if __name__ == "__main__":
    main()
