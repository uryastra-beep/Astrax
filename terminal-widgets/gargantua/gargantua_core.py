"""Gargantua (Interstellar) by ray tracing in Schwarzschild (M=1), nothing downloaded.
Null rays: d2u/dphi2 = -u + 3u^2 (u=1/r). Camera almost edge-on to a thin disk (no Doppler, as in the film):
the disk looks flat and, through the lens, also arched above and below the horizon."""
import numpy as np

R_IN, R_OUT = 2.6, 15.0
B_CRIT = 3 * np.sqrt(3.0)
DPHI = 0.012
LOOP = 16.0          # seconds per animation loop (chosen so the loop closes exactly)


def trace(cols, rows, cw, ch, ss=2, half_x=15.5, incl_deg=84.0):
    """per-subpixel geometry: dict with r, psi, k (image 0/1/2), captured, b, alpha, sky (sky direction)"""
    Nx, Ny = cols * ss, rows * ss
    half_y = half_x * (rows * ch) / (cols * cw)
    xs = ((np.arange(Nx) + 0.5) / Nx * 2 - 1) * half_x
    ys = (1 - (np.arange(Ny) + 0.5) / Ny * 2) * half_y
    X, Y = np.meshgrid(xs, ys)
    X, Y = X.ravel(), Y.ravel()
    b = np.maximum(np.hypot(X, Y), 1e-3)
    alpha = np.arctan2(Y, X)
    th = np.radians(incl_deg)
    u0 = 0.01
    u = np.full_like(b, u0)
    v = np.sqrt(np.maximum(1 / b**2 - u0**2 * (1 - 2 * u0), 0))
    n = int((3.4 * np.pi) / DPHI)
    U = np.empty((n, b.size), dtype=np.float32)
    cap = np.zeros(b.size, bool); esc = np.zeros(b.size, bool)
    phi_stop = np.full(b.size, n * DPHI)
    f = lambda uu: -uu + 3 * uu * uu
    for i in range(n):
        U[i] = u
        k1u, k1v = v, f(u)
        k2u, k2v = v + 0.5 * DPHI * k1v, f(u + 0.5 * DPHI * k1u)
        k3u, k3v = v + 0.5 * DPHI * k2v, f(u + 0.5 * DPHI * k2u)
        k4u, k4v = v + DPHI * k3v, f(u + DPHI * k3u)
        u = u + DPHI / 6 * (k1u + 2 * k2u + 2 * k3u + k4u)
        v = v + DPHI / 6 * (k1v + 2 * k2v + 2 * k3v + k4v)
        newcap = (u >= 0.5) & ~cap & ~esc
        newesc = (v < 0) & (u <= u0) & ~cap & ~esc
        phi_stop[newcap | newesc] = (i + 1) * DPHI
        cap |= newcap; esc |= newesc
        u = np.where(cap, 0.5, np.where(esc, 0.0, u)); v = np.where(cap | esc, 0.0, v)
    # crossings with the disk plane: tan(phi) = -cot(th)/sin(alpha)
    s = np.sin(alpha); s = np.where(np.abs(s) < 1e-6, 1e-6, s)
    T = -np.cos(th) / np.sin(th) / s
    phi0 = np.where(T > 0, np.arctan(T), np.pi + np.arctan(T))
    r_hit = np.full(b.size, np.nan); psi = np.zeros(b.size); kimg = np.full(b.size, -1)
    ct, st, ca, sa = np.cos(th), np.sin(th), np.cos(alpha), np.sin(alpha)
    for k in range(3):
        phik = phi0 + k * np.pi
        idx = np.clip(phik / DPHI, 0, n - 1.001)
        i0 = idx.astype(int); fr = idx - i0
        uk = U[i0, np.arange(b.size)] * (1 - fr) + U[i0 + 1, np.arange(b.size)] * fr
        rk = 1 / np.maximum(uk, 1e-6)
        ok = (phik < phi_stop) & (rk > R_IN) & (rk < R_OUT) & (kimg < 0)
        px = rk * (np.cos(phik) * st - np.sin(phik) * sa * ct)
        py = rk * np.sin(phik) * ca
        r_hit = np.where(ok, rk, r_hit); psi = np.where(ok, np.arctan2(py, px), psi); kimg = np.where(ok, k, kimg)
    # sky (rays that escape): final direction
    phe = phi_stop
    d = np.stack([np.cos(phe) * st + np.sin(phe) * (-sa * ct), np.sin(phe) * ca, np.cos(phe) * ct + np.sin(phe) * sa * st], -1)
    return dict(r=r_hit, psi=psi, k=kimg, cap=cap, b=b, d=d, shape=(Ny, Nx), ss=ss)


PAL = np.array([[0, 0, 0], [34, 12, 70], [78, 28, 150], [138, 62, 215], [190, 140, 240], [236, 222, 255]], dtype=np.float32) / 255   # the oscilloscope's purples
PX = np.array([0, 0.12, 0.38, 0.65, 0.88, 1.2], dtype=np.float32)


def palette(I):
    I = np.clip(I, 0, 1.2)
    return np.stack([np.interp(I, PX, PAL[:, c]) for c in range(3)], -1)


def shade(g, t):
    """RGB (Ny,Nx,3) in 0..1 for instant t (0..1 inside the loop)"""
    r, psi, k, b = g["r"], g["psi"], g["k"], g["b"]
    hit = k >= 0
    I = np.zeros(r.shape, np.float32)
    rr = np.where(hit, r, R_IN + 1)
    N = np.round(4.0 * (3.0 / rr) ** 1.5)                   # turns per loop (integers: the loop closes)
    ph = psi - 2 * np.pi * N * t
    tex = (0.55 * np.sin(3 * ph + rr * 1.9) + 0.30 * np.sin(7 * ph - rr * 3.3) + 0.15 * np.sin(13 * ph + rr * 5.1))
    bands = 0.5 + 0.5 * np.sin(rr * 7.0)
    base = (R_IN / rr) ** 1.25
    edge = np.clip((rr - R_IN) / 0.5, 0, 1) * np.clip((R_OUT - rr) / 5.0, 0, 1)
    disk = base * (0.62 + 0.30 * tex) * (0.82 + 0.18 * bands) * edge * np.array([1.0, 0.82, 0.62])[np.clip(k, 0, 2)]
    I = np.where(hit, disk * 2.4, 0)
    # photon ring: the thin glow around the shadow
    ring = np.exp(-((b - B_CRIT * 1.015) / 0.32) ** 2)
    I = I + np.where(g["cap"] & ~hit, 0, 0.8 * ring * (~hit))
    rgb = palette(I)
    # stars (warped by the lens): hash of the direction
    d = g["d"]
    th_ = np.degrees(np.arccos(np.clip(d[..., 2], -1, 1))); ph_ = np.degrees(np.arctan2(d[..., 1], d[..., 0]))
    cell = (np.floor(th_ * 2.2).astype(np.int64) * 7919 + np.floor((ph_ + 180) * 2.2).astype(np.int64) * 104729)
    hsh = (np.sin(cell * 12.9898) * 43758.5453) % 1.0
    star = (hsh > 0.9935) & ~hit & ~g["cap"]
    tw = 0.55 + 0.45 * np.sin(2 * np.pi * (t * (1 + (cell % 3)) + hsh * 9))
    rgb = np.where(star[:, None], np.maximum(rgb, np.stack([0.84, 0.76, 1.0])[None] * (0.45 * tw)[:, None]), rgb)
    return rgb.reshape(g["shape"] + (3,))
