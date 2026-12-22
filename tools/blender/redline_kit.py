"""Surface kit for the REDLINE cars (docs/redline/CONTRACT.md, "Car model").

A car body is an implicit solid: smooth curves (height, plan and section lines) make a few height
fields, which are joined with smooth min/max. That gives continuous curvature everywhere, creases with a
chosen radius, and arches/intakes with real depth. The solid is meshed finely, split exactly along the
design curves (shut lines, glass, lamps), simplified, and its normals come from the field itself.

Setup: tools/blender/README.md (REDLINE_PYLIB = a
`pip install --target` folder if the libraries are not in the venv). Frame: metres, x right, y up, nose to -z.
"""
import ctypes
import json
import os
import struct
import sys

sys.path.append(os.environ.get("REDLINE_PYLIB", ""))
import numpy as np  # noqa: E402
import meshoptimizer as mo  # noqa: E402
from scipy.interpolate import CubicSpline, PchipInterpolator  # noqa: E402
from scipy.ndimage import gaussian_filter1d, map_coordinates, spline_filter  # noqa: E402
from skimage.measure import marching_cubes  # noqa: E402

# ---------------------------------------------------------------- curves and smooth operators


class Curve:
    """Smooth curve through (t, value) points: monotone interpolation, then a Gaussian of `s` metres."""

    def __init__(self, pts, s=0.07):
        p = np.array(sorted(pts), float)
        step = 0.005
        pad = max(0.6, 4 * s)
        t = np.arange(p[0, 0] - pad, p[-1, 0] + pad, step)
        f = PchipInterpolator(p[:, 0], p[:, 1])
        d = f.derivative()
        v = f(np.clip(t, p[0, 0], p[-1, 0]))
        v = v + np.where(t < p[0, 0], (t - p[0, 0]) * d(p[0, 0]), 0) + np.where(t > p[-1, 0], (t - p[-1, 0]) * d(p[-1, 0]), 0)
        v = gaussian_filter1d(v, s / step, mode="nearest") if s > 0 else v
        self.lo, self.hi = t[0], t[-1]
        self.f = CubicSpline(t[::3], v[::3])

    def __call__(self, t):
        return self.f(np.minimum(np.maximum(t, self.lo), self.hi))


def as_curve(v, s=0.07):
    if isinstance(v, (int, float)):
        return lambda t, _v=float(v): _v + 0.0 * np.asarray(t)
    return v if callable(v) else Curve(v, s)


def smax(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.maximum(a, b) + h * h * h * k / 6.0


def smin(a, b, k):
    return -smax(-a, -b, k)


def smax_all(k, *fs):
    out = fs[0]
    for f in fs[1:]:
        out = smax(out, f, k)
    return out


def bend(t, r):
    """Smooth max(0, t): a crease of about radius r where t crosses 0."""
    return 0.5 * (t + np.sqrt(t * t + r * r))


def step(t, a=0.0, b=1.0):
    """C2 0..1 between a and b."""
    u = np.clip((t - a) / (b - a), 0.0, 1.0)
    return u * u * u * (u * (u * 6 - 15) + 10)


def bump(t, w):
    return np.exp(-(t / w) ** 2)


# ---------------------------------------------------------------- primitive solids

def sd_box(x, y, z, c, h, r=0.02):
    q = [np.abs(x - c[0]) - h[0] + r, np.abs(y - c[1]) - h[1] + r, np.abs(z - c[2]) - h[2] + r]
    out = np.sqrt(np.maximum(q[0], 0) ** 2 + np.maximum(q[1], 0) ** 2 + np.maximum(q[2], 0) ** 2)
    return out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


def sd_ellipsoid(x, y, z, c, r):
    k0 = np.sqrt(((x - c[0]) / r[0]) ** 2 + ((y - c[1]) / r[1]) ** 2 + ((z - c[2]) / r[2]) ** 2)
    k1 = np.sqrt(((x - c[0]) / r[0] ** 2) ** 2 + ((y - c[1]) / r[1] ** 2) ** 2 + ((z - c[2]) / r[2] ** 2) ** 2)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def sd_capsule(x, y, z, a, b, r):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1] + (z - a[2]) * d[2]) / max(1e-9, d @ d), 0, 1)
    return np.sqrt((x - a[0] - t * d[0]) ** 2 + (y - a[1] - t * d[1]) ** 2 + (z - a[2] - t * d[2]) ** 2) - r


def rot_x(y, z, c, deg):
    """Rotate the point about the x axis through c = (y, z): local (y, z) of a part tilted by deg."""
    a = np.radians(deg)
    dy, dz = y - c[0], z - c[1]
    return c[0] + dy * np.cos(a) + dz * np.sin(a), c[1] - dy * np.sin(a) + dz * np.cos(a)


class Outline:
    """Signed distance (negative inside) to a closed smooth outline in 2D. `r` rounds the corners."""

    def __init__(self, pts, r=0.03, closed=True):
        p = np.array(pts, float)
        self.closed = closed
        self.p = self._round(p, r) if r > 0 else p

    def _round(self, p, r):
        out = []
        n = len(p)
        for i in range(n):
            if not self.closed and i in (0, n - 1):
                out.append(p[i])
                continue
            a, b, c = p[i - 1], p[i], p[(i + 1) % n]
            la, lc = np.linalg.norm(a - b), np.linalg.norm(c - b)
            k = min(r, 0.45 * la, 0.45 * lc)
            q0, q1 = b + (a - b) / la * k, b + (c - b) / lc * k
            for t in np.linspace(0, 1, 9):
                out.append((1 - t) ** 2 * q0 + 2 * t * (1 - t) * b + t * t * q1)
        return np.array(out)

    PAD, STEP = 0.20, 0.0025

    def __call__(self, a, b):
        """From a table with cubic interpolation (exact enough: 0.05 mm); past its edge the distance grows on."""
        if not self.closed:
            return self.exact(a, b)
        if not hasattr(self, "t"):
            self.lo, self.hi = self.p.min(0) - self.PAD, self.p.max(0) + self.PAD
            g = [np.arange(self.lo[i], self.hi[i] + 2 * self.STEP, self.STEP) for i in (0, 1)]
            self.hi = np.array([g[0][-1], g[1][-1]])
            self.t = spline_filter(self.exact(g[0][:, None], g[1][None, :]), order=3)
        a, b = np.broadcast_arrays(np.asarray(a, float), np.asarray(b, float))
        ca, cb = np.minimum(np.maximum(a, self.lo[0]), self.hi[0]), np.minimum(np.maximum(b, self.lo[1]), self.hi[1])
        q = np.stack([(ca - self.lo[0]) / self.STEP, (cb - self.lo[1]) / self.STEP])
        return map_coordinates(self.t, q, order=3, prefilter=False, mode="nearest") + np.hypot(a - ca, b - cb)

    def exact(self, a, b):
        a, b = np.broadcast_arrays(np.asarray(a, float), np.asarray(b, float))
        sh = a.shape
        a, b = a.ravel(), b.ravel()
        p = self.p
        best = np.full(a.shape, 1e9)
        inside = np.zeros(a.shape, bool)
        n = len(p)
        for i in range(n if self.closed else n - 1):
            p0, p1 = p[i], p[(i + 1) % n]
            d = p1 - p0
            t = np.clip(((a - p0[0]) * d[0] + (b - p0[1]) * d[1]) / max(1e-12, d @ d), 0, 1)
            best = np.minimum(best, (a - p0[0] - t * d[0]) ** 2 + (b - p0[1] - t * d[1]) ** 2)
            if self.closed and p0[1] != p1[1]:
                cross = (p0[1] > b) != (p1[1] > b)
                inside ^= cross & (a < (p1[0] - p0[0]) * (b - p0[1]) / (p1[1] - p0[1]) + p0[0])
        best = np.sqrt(best)
        return (np.where(inside, -best, best) if self.closed else best).reshape(sh)


# ---------------------------------------------------------------- meshes

class Mesh:
    """Triangle soup with per-corner-free vertices: V, N, F and a material name per face."""

    def __init__(self, v=None, n=None, f=None, mat=None, col=None):
        self.v = np.zeros((0, 3)) if v is None else np.asarray(v, float)
        self.n = np.zeros((0, 3)) if n is None else np.asarray(n, float)
        self.f = np.zeros((0, 3), np.int64) if f is None else np.asarray(f, np.int64)
        self.mat = np.zeros(0, object) if mat is None else (np.full(len(self.f), mat, object) if isinstance(mat, str) else np.asarray(mat, object))
        self.col = np.ones((len(self.v), 4)) if col is None else np.asarray(col, float)

    def copy(self):
        return Mesh(self.v.copy(), self.n.copy(), self.f.copy(), self.mat.copy(), self.col.copy())

    def add(self, other):
        base = len(self.v)
        self.v = np.vstack([self.v, other.v])
        self.n = np.vstack([self.n, other.n])
        self.col = np.vstack([self.col, other.col])
        self.f = np.vstack([self.f, other.f + base])
        self.mat = np.concatenate([self.mat, other.mat])
        return self

    def mirrored(self):
        m = self.copy()
        m.v[:, 0] *= -1
        m.n[:, 0] *= -1
        m.f = m.f[:, ::-1]
        return m

    def with_mirror(self):
        return self.copy().add(self.mirrored())

    def moved(self, d):
        m = self.copy()
        m.v = m.v + np.asarray(d, float)
        return m

    def select(self, mask):
        m = self.copy()
        m.f, m.mat = m.f[mask], m.mat[mask]
        return m.compact()

    def compact(self):
        """Drop unused vertices and give every material its own vertices (the glTF surfaces)."""
        if len(self.f) == 0:
            return Mesh()
        names, mi = np.unique(self.mat.astype(str), return_inverse=True)
        key = self.f * len(names) + mi[:, None]
        u, inv = np.unique(key.ravel(), return_inverse=True)
        src = u // len(names)
        self.v, self.n, self.col = self.v[src], self.n[src], self.col[src]
        self.f = inv.reshape(-1, 3)
        return self

    def tris(self):
        return len(self.f)

    def flat_normals(self, angle=35.0):
        """Smooth normals split at edges sharper than `angle` (for boxes, wings, blades)."""
        p = self.v[self.f]
        fn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        area = np.linalg.norm(fn, axis=1, keepdims=True)
        ok = area[:, 0] > 1e-12
        self.f, self.mat, fn, area = self.f[ok], self.mat[ok], fn[ok], area[ok]
        unit = fn / area
        q = np.round(self.v / 1e-5).astype(np.int64)
        _, pid = np.unique(q, axis=0, return_inverse=True)
        pid = pid.ravel()
        corner_p = pid[self.f].ravel()
        corner_f = np.repeat(np.arange(len(self.f)), 3)
        order = np.argsort(corner_p, kind="stable")
        cosv = np.cos(np.radians(angle))
        out = np.zeros((len(corner_p), 3))
        start = np.flatnonzero(np.r_[True, corner_p[order][1:] != corner_p[order][:-1]])
        for s, e in zip(start, np.r_[start[1:], len(order)]):
            cs = order[s:e]
            fs = corner_f[cs]
            dots = unit[fs] @ unit[fs].T
            w = (dots > cosv).astype(float)
            out[cs] = w @ fn[fs]
        out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)
        self.v = self.v[self.f.ravel()]
        self.col = self.col[self.f.ravel()]
        self.n = out
        self.f = np.arange(len(out)).reshape(-1, 3)
        return self.weld()

    def weld(self):
        q = np.hstack([np.round(self.v / 1e-5), np.round(self.n * 500), np.round(self.col * 255)]).astype(np.int64)
        _, idx, inv = np.unique(q, axis=0, return_index=True, return_inverse=True)
        self.v, self.n, self.col = self.v[idx], self.n[idx], self.col[idx]
        self.f = inv.ravel()[self.f]
        good = (self.f[:, 0] != self.f[:, 1]) & (self.f[:, 1] != self.f[:, 2]) & (self.f[:, 0] != self.f[:, 2])
        self.f, self.mat = self.f[good], self.mat[good]
        return self


def _sample(field, axes, b=12):
    """The field on the grid; far from the surface only every b-th sample is taken (its sign is enough)."""
    def ev(ax):
        v = field(ax[0][:, None, None], ax[1][None, :, None], ax[2][None, None, :])
        return np.broadcast_to(v, [len(a) for a in ax])
    n = [len(a) for a in axes]
    if n[0] * n[1] * n[2] < 1_500_000:
        return ev(axes).astype(np.float32)
    ix = [np.unique(np.r_[np.arange(0, k, b), k - 1]) for k in n]
    c = ev([a[i] for a, i in zip(axes, ix)]).astype(np.float32)
    reach = 1.05 * b * (axes[0][1] - axes[0][0]) * np.sqrt(3)
    near = np.zeros([len(i) - 1 for i in ix], bool)
    pos = np.zeros_like(near)
    for d in np.ndindex(2, 2, 2):
        q = c[tuple(slice(k, c.shape[a] - 1 + k) for a, k in enumerate(d))]
        near |= np.abs(q) < reach
        pos = q > 0
    vol = np.empty(n, np.float32)
    for i, j, k in np.ndindex(*near.shape):
        s = tuple(slice(ix[a][q], ix[a][q + 1] + 1) for a, q in enumerate((i, j, k)))
        if not near[i, j, k]:
            vol[s] = 1.0 if pos[i, j, k] else -1.0
    for i, j, k in np.argwhere(near):
        s = tuple(slice(ix[a][q], ix[a][q + 1] + 1) for a, q in enumerate((i, j, k)))
        vol[s] = ev([a[t] for a, t in zip(axes, s)])
    return vol


def iso(field, lo, hi, cell, mat="paint", project=2):
    """Mesh field = 0 (solid where negative) inside the box; normals from the field's gradient."""
    axes = [np.linspace(lo[i], hi[i], max(3, int(round((hi[i] - lo[i]) / cell)) + 1)) for i in range(3)]
    vol = _sample(field, axes)
    v, f, _, _ = marching_cubes(vol, 0.0, spacing=[a[1] - a[0] for a in axes], gradient_direction="ascent")
    v = v.astype(float) + np.array(lo)
    on_mid = np.abs(v[:, 0] - lo[0]) < 1e-6
    for _ in range(project):
        g = gradient(field, v)
        d = field(v[:, 0], v[:, 1], v[:, 2])
        move = np.clip(d / np.maximum((g * g).sum(1), 0.05), -cell * 0.5, cell * 0.5)
        v = v - g * move[:, None]
        v[on_mid, 0] = lo[0]
    n = normals(field, v)
    p = v[f]
    if np.einsum("ij,ij->i", np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), n[f[:, 0]]).sum() < 0:
        f = f[:, ::-1]
    return Mesh(v, n, f, mat)


def gradient(field, v, h=1e-3):
    x, y, z = v[:, 0], v[:, 1], v[:, 2]
    return np.stack([field(x + h, y, z) - field(x - h, y, z), field(x, y + h, z) - field(x, y - h, z),
                     field(x, y, z + h) - field(x, y, z - h)], 1) / (2 * h)


def normals(field, v, h=1e-3):
    g = gradient(field, v, h)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def split(m, g, eps=1e-4):
    """Cut every triangle along g = 0 (g: a value per vertex). Returns a bool per face: inside (g < 0)."""
    g = np.where(np.abs(g) < eps, 0.0, g)
    f = m.f
    s = np.sign(g[f])
    cross = np.stack([s[:, 0] * s[:, 1] < 0, s[:, 1] * s[:, 2] < 0, s[:, 2] * s[:, 0] < 0], 1)
    hit = cross.any(1)
    if hit.any():
        fc, cc = f[hit], cross[hit]
        ea = np.stack([fc, np.roll(fc, -1, 1)], 2)
        e = np.sort(ea[cc], 1)
        key = e[:, 0] * len(m.v) + e[:, 1]
        u, inv = np.unique(key, return_inverse=True)
        a, b = u // len(m.v), u % len(m.v)
        t = (g[a] / (g[a] - g[b]))[:, None]
        nv = m.v[a] * (1 - t) + m.v[b] * t
        nn = m.n[a] * (1 - t) + m.n[b] * t
        nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        eid = np.full(cc.shape, -1)
        eid[cc] = inv + len(m.v)
        m.col = np.vstack([m.col, m.col[a] * (1 - t) + m.col[b] * t])
        m.v, m.n = np.vstack([m.v, nv]), np.vstack([m.n, nn])
        g = np.concatenate([g, np.zeros(len(u))])
        src = np.flatnonzero(hit)
        nf, ns = [], []
        two = cc.sum(1) == 2
        for k in range(3):  # two crossed edges: vertex k is alone on its side
            sel = two & cc[:, k] & cc[:, (k + 2) % 3]
            v0, v1, v2 = fc[sel, k], fc[sel, (k + 1) % 3], fc[sel, (k + 2) % 3]
            p, q = eid[sel, k], eid[sel, (k + 2) % 3]
            nf += [np.stack([v0, p, q], 1), np.stack([p, v1, v2], 1), np.stack([p, v2, q], 1)]
            ns += [src[sel]] * 3
            sel = ~two & cc[:, k]  # one crossed edge, the third vertex lies on the curve
            v0, v1, v2 = fc[sel, k], fc[sel, (k + 1) % 3], fc[sel, (k + 2) % 3]
            p = eid[sel, k]
            nf += [np.stack([v0, p, v2], 1), np.stack([p, v1, v2], 1)]
            ns += [src[sel]] * 2
        keep = np.flatnonzero(~hit)
        ns = np.concatenate([keep] + ns)
        m.f = np.vstack([f[keep]] + nf)
        m.mat = m.mat[ns]
        m.split_src = ns
    else:
        m.split_src = np.arange(len(f))
    return g[m.f].sum(1) < 0


# How much a surface's reflections matter while simplifying: paint and glass first, wheel wells last.
CARE = {"glass": 1.6, "paint": 1.5, "paint2": 0.8, "gap": 0.35, "trim": 0.10, "carbon": 0.16, "grille": 0.06}


def simplify(m, target, normal_weight=0.35, error=0.02, lock=None):
    """Reduce to about `target` triangles; region borders stay closed (they are seams, not holes)."""
    m.compact()
    if m.tris() <= target:
        return m
    names, mi = np.unique(m.mat.astype(str), return_inverse=True)
    vm = np.zeros(len(m.v))
    vm[m.f.ravel()] = np.repeat(mi, 3)
    pos = np.ascontiguousarray(m.v.astype(np.float32))
    care = np.array([CARE.get(n, 1.0) for n in names])[vm.astype(int)][:, None] if len(names) > 1 else 1.0
    attr = np.ascontiguousarray(np.hstack([m.n * care, vm[:, None]]).astype(np.float32))
    idx = np.ascontiguousarray(m.f.astype(np.uint32).ravel())
    out = np.zeros(len(idx), np.uint32)
    w = np.array([normal_weight] * 3 + [1.0], np.float32)
    fp, up = ctypes.POINTER(ctypes.c_float), ctypes.POINTER(ctypes.c_uint)
    fn = mo.simplifier.lib.meshopt_simplifyWithAttributes  # called directly: the wrapper passes the error as an int
    fn.restype = ctypes.c_size_t
    lk = None if lock is None else lock.astype(np.uint8).ctypes.data_as(ctypes.POINTER(ctypes.c_ubyte))
    n = fn(out.ctypes.data_as(up), idx.ctypes.data_as(up), ctypes.c_size_t(len(idx)), pos.ctypes.data_as(fp), ctypes.c_size_t(len(pos)),
           ctypes.c_size_t(12), attr.ctypes.data_as(fp), ctypes.c_size_t(16), w.ctypes.data_as(fp), ctypes.c_size_t(4), lk,
           ctypes.c_size_t(int(target) * 3), ctypes.c_float(error), ctypes.c_uint(0), None)
    f = out[:n].reshape(-1, 3).astype(np.int64)
    m.mat = names[vm[f[:, 0]].astype(int)].astype(object)
    m.f = f
    return m.compact()


def drop_folds(m):
    """Remove the few triangles simplification folded over (they face against their own normals; their
    neighbours cover the same patch)."""
    p = m.v[m.f]
    fn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    keep = np.einsum("ij,ij->i", fn, m.n[m.f].sum(1)) > 0
    m.f, m.mat = m.f[keep], m.mat[keep]
    return m


# ---------------------------------------------------------------- explicit shapes

def revolve(profile, seg, mat, axis_x=True, smooth=40.0):
    """Turn (radius, x) points round the x axis. The profile's order sets the outside: to its left."""
    p = np.array(profile, float)
    a = np.linspace(0, 2 * np.pi, seg, endpoint=False)
    v = np.stack([np.repeat(p[:, 1], seg), np.outer(p[:, 0], np.cos(a)).ravel(), np.outer(p[:, 0], np.sin(a)).ravel()], 1)
    f = []
    for i in range(len(p) - 1):
        for j in range(seg):
            a0, a1 = i * seg + j, i * seg + (j + 1) % seg
            b0, b1 = a0 + seg, a1 + seg
            f += [[a0, b0, a1], [a1, b0, b1]]
    return Mesh(v, np.zeros_like(v), f, mat).flat_normals(smooth)


def loft(rings, mat, caps=True, smooth=40.0, close=True):
    """Skin over rings (each the same number of points, wound the same way)."""
    r = np.array(rings, float)
    k, n = r.shape[0], r.shape[1]
    v = r.reshape(-1, 3)
    f = []
    for i in range(k - 1):
        for j in range(n if close else n - 1):
            a0, a1 = i * n + j, i * n + (j + 1) % n
            f += [[a0, a1, a0 + n], [a1, a1 + n, a0 + n]]
    if caps:
        for j in range(1, n - 1):
            f += [[0, j + 1, j], [(k - 1) * n, (k - 1) * n + j, (k - 1) * n + j + 1]]
    m = Mesh(v, np.zeros_like(v), f, mat)
    return m.flat_normals(smooth)


def orient_out(m, centre=None):
    """Flip the whole mesh if it is inside out."""
    p = m.v[m.f]
    vol = np.einsum("ij,ij->i", p[:, 0], np.cross(p[:, 1], p[:, 2])).sum()
    if vol < 0:
        m.f = m.f[:, ::-1]
        m.n = -m.n
    return m


def box(c, h, mat, bevel=0.0):
    c, h = np.array(c, float), np.array(h, float)
    if bevel <= 0:
        s = np.array([[-1, -1], [1, -1], [1, 1], [-1, 1]])
    else:
        bx, by = 1 - bevel / h[0], 1 - bevel / h[1]
        s = np.array([[-bx, -1], [bx, -1], [1, -by], [1, by], [bx, 1], [-bx, 1], [-1, by], [-1, -by]])
    rings = [[[c[0] + a * h[0], c[1] + b * h[1], c[2] + zz * h[2]] for a, b in s] for zz in (-1, 1)]
    return orient_out(loft(rings, mat, smooth=30.0))


def tube(path, r, mat, seg=6, caps=True):
    """Round bar along a 3D path."""
    p = np.array(path, float)
    t = np.gradient(p, axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    side = np.cross(t[0], [0.0, 1.0, 0.0] if abs(t[0][1]) < 0.9 else [1.0, 0, 0])
    rings = []
    rr = np.broadcast_to(r, len(p))
    for i in range(len(p)):
        a = side - t[i] * (side @ t[i])  # carried along the path, so the bar never twists or collapses
        a /= max(np.linalg.norm(a), 1e-9)
        side = a
        b = np.cross(a, t[i])
        rings.append([p[i] + rr[i] * (np.cos(q) * a + np.sin(q) * b) for q in np.linspace(0, 2 * np.pi, seg, endpoint=False)])
    return orient_out(loft(rings, mat, caps=caps, smooth=70.0))


# ---------------------------------------------------------------- glTF

def write_glb(path, nodes, materials):
    """nodes: [{name, mesh (Mesh or None), pos}]; materials: {name: glTF material dict}."""
    buf = bytearray()
    views, accs, meshes, gn = [], [], [], []
    mats = list(materials)

    def view(data, target):
        while len(buf) % 4:
            buf.append(0)
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data), "target": target})
        buf.extend(data)
        return len(views) - 1

    cache = {}
    for nd in nodes:
        g = {"name": nd["name"]}
        if nd.get("pos") is not None:
            g["translation"] = [float(c) for c in nd["pos"]]
        m = nd.get("mesh")
        if m is not None and m.tris():
            lost = set(map(str, m.mat)) - set(mats)
            if lost:
                raise ValueError(f"{nd['name']}: no material for {sorted(lost)}")
            if id(m) not in cache:
                prims = []
                for name in [k for k in mats if (m.mat == k).any()]:
                    s = m.select(m.mat == name)
                    pos = np.ascontiguousarray(s.v.astype(np.float32))
                    idx = np.ascontiguousarray(s.f.astype(np.uint32).ravel())
                    idx = mo_cache(idx, len(pos))
                    nrm = s.n.astype(np.float32)
                    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
                    col = np.clip(np.round(s.col * 255), 0, 255).astype(np.uint8)
                    at = {}
                    accs.append({"bufferView": view(pos.tobytes(), 34962), "componentType": 5126, "count": len(pos), "type": "VEC3",
                                 "min": pos.min(0).tolist(), "max": pos.max(0).tolist()})
                    at["POSITION"] = len(accs) - 1
                    accs.append({"bufferView": view(nrm.tobytes(), 34962), "componentType": 5126, "count": len(pos), "type": "VEC3"})
                    at["NORMAL"] = len(accs) - 1
                    accs.append({"bufferView": view(col.tobytes(), 34962), "componentType": 5121, "normalized": True, "count": len(pos), "type": "VEC4"})
                    at["COLOR_0"] = len(accs) - 1
                    small = len(pos) < 65535
                    accs.append({"bufferView": view(idx.astype(np.uint16 if small else np.uint32).tobytes(), 34963),
                                 "componentType": 5123 if small else 5125, "count": len(idx), "type": "SCALAR"})
                    prims.append({"attributes": at, "indices": len(accs) - 1, "material": mats.index(name)})
                meshes.append({"name": nd["name"], "primitives": prims})
                cache[id(m)] = len(meshes) - 1
            g["mesh"] = cache[id(m)]
        gn.append(g)
    while len(buf) % 4:
        buf.append(0)
    doc = {"asset": {"version": "2.0", "generator": "Torque Riot redline_kit"}, "scene": 0,
           "scenes": [{"nodes": list(range(len(gn)))}], "nodes": gn, "meshes": meshes, "accessors": accs, "bufferViews": views,
           "buffers": [{"byteLength": len(buf)}], "materials": [dict(materials[k], name=k) for k in mats]}
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf)))
        fh.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        fh.write(struct.pack("<II", len(buf), 0x004E4942) + bytes(buf))


def mo_cache(idx, nv):
    out = np.zeros_like(idx)
    mo.optimize_vertex_cache(out, idx, len(idx), nv)
    return out
