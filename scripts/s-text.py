#!/usr/bin/env python3
"""s-text "text": big smooth text that scrolls forever, e.g.  Hola ★ Hola ★ Hola
It fills the terminal height and follows the window when you resize it. The letters come from a real bold font
(Pillow + any installed font, drawn with half-blocks and anti-aliasing); without Pillow it falls back to a
built-in blocky pixel font. By default it moves right to left (`--right` for the other way).

  s-text "Hola"                  scroll "Hola ★ Hola ★ ..." in this terminal (q or Ctrl+C to quit)
  s-text -s 40 "Hola"            speed in columns per second (default 24)
  s-text -c ff8800 "Hola"        colour as hex, or "purple" (default, the Astrax purples) / "rainbow"
  s-text -m "·" "Hola"           separator between repeats (default ★, "" for none)
  s-text -f "Noto Sans" "Hola"   pick the font (name or path to a .ttf/.otf), default: the system's black/bold sans
  s-text --right "Hola"          move left to right
  s-text --blocks "Hola"         force the blocky pixel font (no accents: á -> A)
  s-text -w "Hola"               open it in its own kitty window instead (class astrax-stext)
"""
import argparse, os, shutil, signal, subprocess, sys, time, unicodedata

G = {}
def glyph(ch, rows):
    G[ch] = [r.replace(".", " ") for r in rows.split()]
for ch, rows in {
 "A": ".###. #...# #...# ##### #...# #...# #...#", "B": "####. #...# #...# ####. #...# #...# ####.",
 "C": ".###. #...# #.... #.... #.... #...# .###.", "D": "####. #...# #...# #...# #...# #...# ####.",
 "E": "##### #.... #.... ####. #.... #.... #####", "F": "##### #.... #.... ####. #.... #.... #....",
 "G": ".###. #...# #.... #.### #...# #...# .###.", "H": "#...# #...# #...# ##### #...# #...# #...#",
 "I": "##### ..#.. ..#.. ..#.. ..#.. ..#.. #####", "J": "..### ...#. ...#. ...#. ...#. #..#. .##..",
 "K": "#...# #..#. #.#.. ##... #.#.. #..#. #...#", "L": "#.... #.... #.... #.... #.... #.... #####",
 "M": "#...# ##.## #.#.# #.#.# #...# #...# #...#", "N": "#...# ##..# #.#.# #..## #...# #...# #...#",
 "O": ".###. #...# #...# #...# #...# #...# .###.", "P": "####. #...# #...# ####. #.... #.... #....",
 "Q": ".###. #...# #...# #...# #.#.# #..#. .##.#", "R": "####. #...# #...# ####. #.#.. #..#. #...#",
 "S": ".#### #.... #.... .###. ....# ....# ####.", "T": "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
 "U": "#...# #...# #...# #...# #...# #...# .###.", "V": "#...# #...# #...# #...# #...# .#.#. ..#..",
 "W": "#...# #...# #...# #.#.# #.#.# ##.## #...#", "X": "#...# #...# .#.#. ..#.. .#.#. #...# #...#",
 "Y": "#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..", "Z": "##### ....# ...#. ..#.. .#... #.... #####",
 "0": ".###. #...# #..## #.#.# ##..# #...# .###.", "1": "..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.",
 "2": ".###. #...# ....# ...#. ..#.. .#... #####", "3": "####. ....# ....# .###. ....# ....# ####.",
 "4": "...#. ..##. .#.#. #..#. ##### ...#. ...#.", "5": "##### #.... ####. ....# ....# #...# .###.",
 "6": ".###. #.... #.... ####. #...# #...# .###.", "7": "##### ....# ...#. ..#.. .#... .#... .#...",
 "8": ".###. #...# #...# .###. #...# #...# .###.", "9": ".###. #...# #...# .#### ....# ....# .###.",
 "!": "# # # # # . #", "?": ".###. #...# ....# ...#. ..#.. ..... ..#..", ".": ". . . . . . #", ",": ". . . . . # #",
 ":": ". . # . # . .", "-": "..... ..... ..... ##### ..... ..... .....", "+": "..... ..#.. ..#.. ##### ..#.. ..#.. .....",
 "'": "# # . . . . .", "(": "..# .#. #.. #.. #.. .#. ..#", ")": "#.. .#. ..# ..# ..# .#. #..", "/": "....# ...#. ..#.. ..#.. .#... #.... #....",
 "&": ".##.. #..#. #.#.. .#... #.#.# #..#. .##.#", "★": "..#.. ..#.. ##### .###. .###. .#.#. #...#", "*": "..#.. ..#.. ##### .###. .###. .#.#. #...#",
}.items():
    glyph(ch, rows)
G[" "] = ["   "] * 7
ALIAS = {"¡": "!", "¿": "?", "“": "'", "”": "'", '"': "'", "–": "-", "—": "-", "[": "(", "]": ")"}

def clean(t):
    out = []
    for ch in t:
        ch = ALIAS.get(ch, ch)
        if ch == "★":
            out.append(ch); continue
        base = unicodedata.normalize("NFD", ch)[0].upper() if ch.isalpha() else ch
        if base in G:
            out.append(base)
    return "".join(out)

def bitmap(text):
    cols = []
    for ch in text:
        g = G[ch]
        for x in range(len(g[0])):
            cols.append([g[r][x] == "#" for r in range(7)])
        cols.append([False] * 7)       # letter spacing
    return cols

PURPLES = ((34, 12, 70), (78, 28, 150), (138, 62, 215), (214, 176, 250))
def lerp(stops, t):
    t = min(max(t, 0), 1) * (len(stops) - 1)
    i = min(int(t), len(stops) - 2); f = t - i
    return tuple(int(stops[i][k] + (stops[i + 1][k] - stops[i][k]) * f) for k in range(3))

def row_color(mode, r, nrows):
    t = r / max(nrows - 1, 1)
    if mode == "purple":
        return lerp(PURPLES[::-1] if False else PURPLES, 1 - t * 0.85)   # lighter at the top
    if mode == "rainbow":
        import colorsys
        return tuple(int(v * 255) for v in colorsys.hsv_to_rgb(t * 0.8, 0.6, 1.0))
    h = mode.lstrip("#"); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def find_font(spec):
    """Path of a font file: `spec` (file or fontconfig name) or the system's heaviest sans."""
    if spec and os.path.isfile(spec):
        return spec
    for q in ([spec] if spec else []) + ["sans-serif:weight=black", "sans-serif:bold", "sans-serif"]:
        try:
            r = subprocess.run(["fc-match", "-f", "%{file}", q], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and os.path.isfile(r.stdout.strip()):
                return r.stdout.strip()
        except Exception:
            pass
    return None

def smooth_strip(text, sep, Hp, font_path):
    """Anti-aliased strip of one period (text, star, gap): list of Hp rows of coverage 0..255, plus its width."""
    from PIL import Image, ImageDraw, ImageFont
    probe = ImageFont.truetype(font_path, 200)
    l, t, r, b = probe.getbbox(text, anchor="ls")
    size = max(8, int(200 * Hp * 0.9 / max(b - t, 1)))
    font = ImageFont.truetype(font_path, size)
    l, t, r, b = font.getbbox(text, anchor="ls")
    ih, tw = b - t, r - l
    gap = int(ih * 0.45)
    star = int(ih * 0.62) if sep else 0
    W = tw + gap + ((star + gap) if sep else 0)
    img = Image.new("L", (W, Hp), 0)
    base = (Hp - ih) // 2 - t                       # baseline so that the ink box is centred
    ImageDraw.Draw(img).text((-l, base), text, fill=255, font=font, anchor="ls")
    if sep:
        k = 4; R = star * k // 2
        st = Image.new("L", (star * k, star * k), 0)
        import math
        pts = []
        for i in range(10):
            ang = -math.pi / 2 + i * math.pi / 5
            rad = R if i % 2 == 0 else R * 0.42
            pts.append((R + rad * math.cos(ang), R + rad * math.sin(ang)))
        ImageDraw.Draw(st).polygon(pts, fill=255)
        st = st.resize((star, star), Image.LANCZOS)
        img.paste(st, (tw + gap, (Hp - star) // 2), st)
    px = img.load()
    return [[px[x, y] for x in range(W)] for y in range(Hp)], W

def run_smooth(text, speed, color, sep, font_path, direction):
    out = sys.stdout
    out.write("\x1b[?1049h\x1b[?25l\x1b[2J"); out.flush()
    quit_ = []
    signal.signal(signal.SIGTERM, lambda *a: quit_.append(1))
    try:
        import termios, tty, select
        fd = sys.stdin.fileno(); old = termios.tcgetattr(fd); tty.setcbreak(fd)
    except Exception:
        old = None
    cache = {"H": None}
    t0 = time.monotonic()
    try:
        while not quit_:
            W, H = shutil.get_terminal_size((80, 24))
            if cache["H"] != H:
                Hp = H * 2
                cov, P = smooth_strip(text, sep, Hp, font_path)
                rows = []
                for y in range(H):
                    cells = []
                    ct, cb = row_color(color, 2 * y, Hp), row_color(color, 2 * y + 1, Hp)
                    top, bot = cov[2 * y], cov[2 * y + 1]
                    for x in range(P):
                        a, b = top[x] // 16, bot[x] // 16          # 16 levels of anti-aliasing
                        if not a and not b:
                            cells.append("\x1b[0m ")
                        else:
                            f = tuple(int(c * a / 15) for c in ct); g = tuple(int(c * b / 15) for c in cb)
                            cells.append("\x1b[38;2;%d;%d;%d;48;2;%d;%d;%dm▀" % (*f, *g))
                    reps = W // P + 2
                    rows.append(cells * reps)
                cache.update(H=H, P=P, rows=rows, reps=reps)
                out.write("\x1b[2J")
            P, rows = cache["P"], cache["rows"]
            if W // P + 2 > cache["reps"]:
                cache["H"] = None; continue
            off = int((time.monotonic() - t0) * speed) % P
            if direction == "right":
                off = (P - off) % P
            if (off, W, H) == cache.get("last"):      # nothing moved since the last frame: do not resend it
                frame = None
            else:
                cache["last"] = (off, W, H)
                frame = ["\x1b[H"]
            for y in range(H if frame else 0):
                frame.append("".join(rows[y][off:off + W]) + "\x1b[0m\x1b[K" + ("\r\n" if y < H - 1 else ""))
            if frame:
                out.write("".join(frame)); out.flush()
            if old is not None:
                if select.select([sys.stdin], [], [], 1 / 30)[0]:
                    if sys.stdin.read(1) in ("q", "Q", "\x03"):
                        break
            else:
                time.sleep(1 / 30)
    except KeyboardInterrupt:
        pass
    finally:
        if old is not None:
            termios.tcsetattr(fd, termios.TCSADRAIN, old)
        out.write("\x1b[0m\x1b[?25h\x1b[?1049l"); out.flush()

def run(text, speed, color, sep, direction="right"):
    unit = text + ((" " + sep + " ") if sep else " ")
    period = bitmap(clean(unit) if clean(unit) else "?")
    # the gap after the text: three blank columns more so the words breathe
    period += [[False] * 7] * 4
    P = len(period)
    out = sys.stdout
    out.write("\x1b[?1049h\x1b[?25l\x1b[2J"); out.flush()
    quit_ = []
    signal.signal(signal.SIGTERM, lambda *a: quit_.append(1))
    fd = None
    try:
        import termios, tty, select
        fd = sys.stdin.fileno(); old = termios.tcgetattr(fd); tty.setcbreak(fd)
    except Exception:
        old = None
    t0 = time.monotonic()
    try:
        while not quit_:
            W, H = shutil.get_terminal_size((80, 24))
            s = max(1, H // 7)                   # one font pixel = 2s columns x s rows
            pw = 2 * s
            top = (H - 7 * s) // 2
            off = (time.monotonic() - t0) * speed          # columns moved so far
            if direction == "left":
                off = -off
            frame = ["\x1b[H"]
            lines = {}
            for pr in range(7):
                chars = []
                for x in range(W):
                    pc = int((x - off) // pw) % P
                    chars.append("█" if period[pc][pr] else " ")
                r, g, b = row_color(color, pr, 7)
                lines[pr] = "\x1b[38;2;%d;%d;%dm%s" % (r, g, b, "".join(chars))
            for y in range(H):
                pr = (y - top) // s
                frame.append(lines[pr] if 0 <= (y - top) and 0 <= pr < 7 else " " * W)
                frame.append("\x1b[0m\x1b[K" + ("\r\n" if y < H - 1 else ""))
            out.write("".join(frame)); out.flush()
            if old is not None:
                import select
                if select.select([sys.stdin], [], [], 1 / 30)[0]:
                    if sys.stdin.read(1) in ("q", "Q", "\x03"):
                        break
            else:
                time.sleep(1 / 30)
    except KeyboardInterrupt:
        pass
    finally:
        if old is not None:
            termios.tcsetattr(fd, termios.TCSADRAIN, old)
        out.write("\x1b[0m\x1b[?25h\x1b[?1049l"); out.flush()

def main():
    ap = argparse.ArgumentParser(description="big scrolling text", add_help=True)
    ap.add_argument("text", nargs="+")
    ap.add_argument("-s", "--speed", type=float, default=24)
    ap.add_argument("-c", "--color", default="purple")
    ap.add_argument("-m", "--sep", default="★")
    ap.add_argument("-w", "--window", action="store_true")
    ap.add_argument("-f", "--font", default=None)
    ap.add_argument("--right", action="store_true", help="move left to right (default: right to left)")
    ap.add_argument("--blocks", action="store_true", help="blocky pixel font")
    a = ap.parse_args()
    text = " ".join(a.text)
    direction = "right" if a.right else "left"
    font_path = None
    if not a.blocks:
        try:
            import PIL  # noqa: F401
            font_path = find_font(a.font)
        except ImportError:
            pass
        if font_path is None:
            print("s-text: Pillow or a font was not found, using the blocky font", file=sys.stderr)
    if font_path is None and not clean(text):
        sys.exit("s-text: nothing drawable in that text")
    if a.color not in ("purple", "rainbow"):
        try: row_color(a.color, 0, 7)
        except Exception: sys.exit("s-text: colour must be purple, rainbow or a hex like ff8800")
    if a.window:
        cmd = ["kitty", "--class", "astrax-stext", "--title", "s-text", "-o", "background=#000000", "-o", "window_padding_width=0",
               "-o", "confirm_os_window_close=0", sys.executable, os.path.abspath(__file__), "-s", str(a.speed), "-c", a.color, "-m", a.sep] \
               + (["-f", a.font] if a.font else []) + (["--right"] if a.right else []) + (["--blocks"] if a.blocks else []) + [text]
        subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return
    if font_path:
        run_smooth(text, a.speed, a.color, a.sep, font_path, direction)
    else:
        run(text, a.speed, a.color, a.sep, direction)

if __name__ == "__main__":
    main()
