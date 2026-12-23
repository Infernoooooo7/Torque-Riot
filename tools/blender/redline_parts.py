"""Parts shared by the REDLINE cars: wheels, brakes, cabin, lamps, shut lines, wings, exhausts."""
import numpy as np

from redline_kit import (Mesh, Outline, bend, box, gradient, iso, loft, orient_out, revolve, sd_box, sd_capsule,
                         sd_ellipsoid, simplify, smax, smax_all, smin, split, step, tube)

# ---------------------------------------------------------------- surface detailing on the half body


def mid(m):
    return m.v[m.f].mean(1)


def region(m, g, mat, only=("paint",), where=None):
    """Give the faces with g < 0 (g(x, y, z)) the material `mat`, cutting exactly along g = 0."""
    ins = split(m, g(m.v[:, 0], m.v[:, 1], m.v[:, 2]))
    sel = ins & np.isin(m.mat, only)
    if where is not None:
        c = mid(m)
        sel &= where(c[:, 0], c[:, 1], c[:, 2])
    m.mat[sel] = mat
    return sel


def gap(m, sd, where=None, width=0.0065, depth=0.014, only=("paint",)):
    """A shut line along sd = 0: a V groove. `where(x, y, z)` is a field, negative where the line runs."""
    def ev(f):
        return f(m.v[:, 0], m.v[:, 1], m.v[:, 2])
    if where is not None:
        split(m, ev(where))
    split(m, ev(sd))
    split(m, ev(sd) - width / 2)
    split(m, ev(sd) + width / 2)
    c = mid(m)
    sel = (np.abs(sd(c[:, 0], c[:, 1], c[:, 2])) < width / 2) & np.isin(m.mat, only)
    if where is not None:
        sel &= where(c[:, 0], c[:, 1], c[:, 2]) < 0
    m.mat[sel] = "gap"
    owner = np.zeros(len(m.v), bool)
    owner[m.f[sel].ravel()] = True
    other = np.zeros(len(m.v), bool)
    other[m.f[~sel].ravel()] = True
    deep = owner & ~other & (np.abs(ev(sd)) < width * 0.3)
    m.v[deep] -= m.n[deep] * depth
    m.col[deep, :3] = 0.25


def lift(m, sel, d, mat, wall="trim", push=None):
    """Sink the selected faces by `d` metres (along -normal, or `push`) and close the step with walls.
    Returns a copy of the faces at their original place (a lamp cover)."""
    cover = Mesh(m.v, m.n, m.f[sel], "glass", m.col).compact()
    f = m.f[sel]
    e = np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    key = np.sort(e, 1)
    k = key[:, 0] * len(m.v) + key[:, 1]
    _, inv, cnt = np.unique(k, return_inverse=True, return_counts=True)
    rim = e[cnt[inv.ravel()] == 1]
    rim = rim[(np.abs(m.v[rim][:, :, 0]) > 1e-5).any(1)]  # no wall on the centre line: the mirrored half goes on there
    used = np.unique(f)
    new = np.full(len(m.v), -1)
    base = len(m.v)
    new[used] = base + np.arange(len(used))
    off = -m.n[used] * d if push is None else np.broadcast_to(np.asarray(push, float), (len(used), 3))
    nv = m.v[used] + off
    m.v, m.n, m.col = np.vstack([m.v, nv]), np.vstack([m.n, m.n[used]]), np.vstack([m.col, m.col[used]])
    m.f[sel] = new[f]
    m.mat[sel] = mat
    a, b = rim[:, 0], rim[:, 1]
    # walls: their own welded vertices, so that they simplify together with both edges
    wn = np.cross(m.v[b] - m.v[a], m.v[new[a]] - m.v[a])
    ring, ri = np.unique(np.concatenate([a, b]), return_inverse=True)
    acc = np.zeros((len(ring), 3))
    np.add.at(acc, ri[:len(a)], wn)
    np.add.at(acc, ri[len(a):], wn)
    acc /= np.maximum(np.linalg.norm(acc, axis=1, keepdims=True), 1e-12)
    bb, k = len(m.v), len(ring)
    m.v = np.vstack([m.v, m.v[ring], m.v[new[ring]]])
    m.n = np.vstack([m.n, acc, acc])
    m.col = np.vstack([m.col, np.ones((2 * k, 4))])
    ia, ib = bb + ri[:len(a)], bb + ri[len(a):]
    wf = np.vstack([np.stack([ia, ib, ib + k], 1), np.stack([ia, ib + k, ia + k], 1)])
    m.f = np.vstack([m.f, wf])
    m.mat = np.concatenate([m.mat, np.full(len(wf), wall, object)])
    return cover


def strip(m, sd, lo, hi, d, mat, where=None, src=None):
    """A light guide: the part of the surface with lo < sd < hi, sunk by d. Taken from a copy."""
    s = (src or m).copy()
    x = s.v
    split(s, sd(x[:, 0], x[:, 1], x[:, 2]) - lo)
    x = s.v
    split(s, sd(x[:, 0], x[:, 1], x[:, 2]) - hi)
    if where is not None:
        x = s.v
        split(s, where(x[:, 0], x[:, 1], x[:, 2]))
    c = mid(s)
    q = sd(c[:, 0], c[:, 1], c[:, 2])
    sel = (q > lo) & (q < hi)
    if where is not None:
        sel &= where(c[:, 0], c[:, 1], c[:, 2]) < 0
    out = s.select(sel)
    out.mat[:] = mat
    out.v = out.v - out.n * d
    return out


# ---------------------------------------------------------------- wheels

def tyre(r, w, rim_r, seg=48):
    """Low-profile tyre: bulged sidewall, rounded shoulder, two rain grooves."""
    h = w / 2
    side = [(rim_r - 0.004, h - 0.022), (rim_r + 0.006, h - 0.006), (rim_r + 0.022, h + 0.003), ((r + rim_r) / 2 + 0.01, h + 0.005), (r - 0.026, h - 0.004), (r - 0.010, h - 0.014),
            (r - 0.002, h - 0.030)]
    tread = []
    for g in (0.17 * w, -0.17 * w):
        tread += [(r, g + 0.007), (r - 0.009, g), (r, g - 0.007)]
    prof = side + tread + [(r - 0.002, 0.030 - h), (r - 0.018, 0.006 - h), (rim_r + 0.01, 0.004 - h)]
    return orient_out(revolve(prof, seg, "tyre", smooth=38))


def rim(r, w, style, seg=40, tris=1750):
    """Rim for the right side (its face looks to +x). style: dict(n, kind, dish, spoke, lip)."""
    h = w / 2
    lip = style.get("lip", 0.012)
    barrel = [(r - 0.030, -h * 0.9), (r - 0.004, -h + 0.008), (r + 0.004, -h + 0.002), (r + 0.004, -h + 0.016)]
    inner = [(r + 0.002, h - 0.018), (r + 0.006, h - 0.002), (r - lip * 0.4, h), (r - lip, h - 0.006), (r - lip - 0.010, h - 0.040), (r - 0.034, h * 0.2), (r - 0.030, -h * 0.9)]
    m = revolve(inner, seg, "rim", smooth=35)
    m = _face_axis(m)
    n, kind = style["n"], style["kind"]
    dish, width, depth = style.get("dish", 0.03), style.get("spoke", 0.030), style.get("depth", 0.030)
    hub = style.get("hub", 0.062)

    def face_x(q):  # the spoke face: concave from the lip in to the hub
        t = np.clip(q / r, 0, 1)
        return h - 0.012 - dish * (1 - t) ** 1.2 * 1.4

    def f(x, y, z):
        q = np.sqrt(y * y + z * z) + 1e-6
        a = np.arctan2(z, y)
        sec = 2 * np.pi / n
        a = (a + sec / 2) % sec - sec / 2
        u, v = q * np.cos(a), np.abs(q * np.sin(a))
        t = np.clip((q - hub) / (r - hub), 0, 1)
        if kind == "twin":  # pairs of slim spokes that open towards the rim
            c = style.get("open", 0.055)
            d = np.abs(v - (0.010 + c * t)) - width * (0.5 - 0.10 * t)
        elif kind == "y":  # one spoke that forks
            fk = step(t, 0.35, 1.0)
            d = np.minimum(np.abs(v - 0.075 * fk) - width * (0.62 - 0.22 * fk), np.where(t < 0.45, v - width * 0.6, 1.0))
        elif kind == "blade":  # wide directional-looking blades with a groove
            d = v - width * (0.75 + 0.55 * t)
        elif kind == "dish":  # thick five-spoke, classic
            d = v - width * (0.85 + 0.75 * (2 * t - 1) ** 2)
        elif kind == "aero":  # a nearly closed disc with slim slots, for top speed
            d = np.where(t < 0.42, -0.02, width * 0.5 - q * np.sin(np.maximum(sec / 2 - np.abs(a), 0)))
        else:  # "multi": plain slim spokes
            d = v - width * (0.55 - 0.08 * t)
        fx = face_x(q)
        rib = 0.35 * np.minimum(np.maximum(-d, 0), 0.010)  # crowned face
        top = x - (fx + rib - 0.004)
        if kind in ("blade", "dish"):
            top = np.maximum(top, -(np.maximum(v - 0.007 - 0.010 * t, x - fx - 1) + 0) * 0 + top)
        bot = (fx - depth * (1.15 - 0.35 * t)) - x
        sp = smax(smax(d, top, 0.012), bot, 0.010)
        sp = np.maximum(sp, q - r + 0.010)
        hx = face_x(hub * 0.9)
        hb = smax(smax(q - hub, x - hx, 0.014), hx - 0.05 - x, 0.01)
        s = smin(sp, hb, 0.016)
        cap = smax(q - 0.030, np.abs(x - hx) - 0.008, 0.006)
        s = np.minimum(s, cap)
        b = (np.arctan2(z, y) + np.pi / 5) % (2 * np.pi / 5) - np.pi / 5
        bolt = np.sqrt((q * np.cos(b) - 0.046) ** 2 + (q * np.sin(b)) ** 2)
        s = smax(s, -np.maximum(bolt - 0.0095, hx - 0.014 - x), 0.003)
        return s
    s = iso(f, (0.0 if h < 0.1 else h - 0.135, -r, -r), (h + 0.01, r, r), 0.0045, "rim", project=1)
    s = simplify(s, tris, 0.25, error=0.05)
    return m.add(s)


def _face_axis(m):
    """Barrel seen from inside the wheel: faces look at the axle."""
    c = mid(m)
    p = m.v[m.f]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    if (n[:, 1] * c[:, 1] + n[:, 2] * c[:, 2]).sum() > 0:
        m.f = m.f[:, ::-1]
        m.n = -m.n
    return m


def brake(r, side_rear, size=0.19, rear=False):
    """Vented disc and a six-pot caliper; right side, disc centre at the hub."""
    x0 = 0.012
    d = revolve([(size * 0.52, x0 + 0.003), (size, x0 + 0.003), (size, x0 - 0.025), (size * 0.52, x0 - 0.025)], 32, "disc", smooth=30)
    d = orient_out(d)
    hat = orient_out(revolve([(0.02, x0 + 0.030), (size * 0.40, x0 + 0.030), (size * 0.50, x0 + 0.020), (size * 0.53, x0 + 0.004)], 16, "trim", smooth=40))
    span, mid_a = np.radians(30 if not rear else 24), (np.pi / 2 if side_rear else -np.pi / 2)

    def f(x, y, z):
        q = np.sqrt(y * y + z * z) + 1e-6
        a = np.arctan2(z, y) - mid_a - np.radians(18 if side_rear else -18) * -1
        a = (a + np.pi) % (2 * np.pi) - np.pi
        b = smax(np.abs(q - size * 0.86) - size * 0.235, (np.abs(a) - span) * q, 0.02)
        b = smax(b, np.abs(x - x0 + 0.010) - 0.052, 0.016)
        ribs = np.maximum(np.abs(np.abs(a) - span * 0.42) * q - 0.004, q - size * 1.2)
        return smax(b, -np.maximum(ribs, x0 + 0.036 - x), 0.004)
    c = simplify(iso(f, (x0 - 0.075, -size * 1.2, -size * 1.2), (x0 + 0.055, size * 1.2, size * 1.2), 0.0055, "caliper", project=1), 330, 0.3, error=0.08)
    return d.add(hat).add(c)


# ---------------------------------------------------------------- cabin

def cabin(car, spec, tris=2600):
    """The room inside the car, seen through the glass: dash, seats, tunnel. Faces look inwards."""
    z0, z1 = spec["z"]
    floor, half = spec.get("floor", 0.24), spec.get("half", 0.66)
    dash_z, dash_y = spec["dash"]
    seat_z, seat_x = spec.get("seat_z", 0.0), spec.get("seat_x", 0.36)
    hr = spec.get("head", 0.98)

    def f(x, y, z):
        ax = np.abs(x)
        c = car.canopy(x, y, z) + 0.030
        room = smin(np.maximum(c, spec.get("belt", 0.74) - 0.06 - y), sd_box(x, y, z, (0, (floor + 0.8) / 2, (z0 + z1) / 2), (half, (0.8 - floor) / 2, (z1 - z0) / 2), 0.05), 0.02)
        room = np.maximum(room, np.maximum(z0 - z, z - z1))
        room = np.maximum(room, car.solid0(x, y, z) + 0.022)
        # dash: rolled top edge falling to the cowl, binnacle ahead of the driver (left side, x < 0)
        dash = smax(z - dash_z - 0.25 * (y - dash_y), y - dash_y - 0.10 * (dash_z - z), 0.05)
        dash = smin(dash, sd_ellipsoid(x, y, z, (-seat_x, dash_y - 0.01, dash_z + 0.00), (0.20, 0.065, 0.14)), 0.03)
        tun = sd_box(x, y, z, (0, floor + 0.10, (z0 + z1) / 2), (0.115, 0.16, (z1 - z0) / 2), 0.04)
        yy, zz = y - floor, z - seat_z
        back = zz - 0.24 - (yy - 0.10) * 0.36
        sx = np.abs(ax - seat_x)
        wide = 0.235 - 0.06 * step(yy, 0.45, 0.62) - 0.055 * step(yy, 0.62, 0.74)
        bolster = 0.055 * step(sx, 0.11, 0.21)
        rest = smax(smax(np.abs(back + bolster * 0.6) - 0.055 - bolster * 0.6, sx - wide, 0.05), yy - (hr - floor), 0.06)
        cush = smax(smax(np.abs(yy - 0.16 - bolster * 0.6 + 0.10 * (zz + 0.1)) - 0.075 - bolster * 0.6, sx - 0.245, 0.05), np.abs(zz + 0.02) - 0.28, 0.06)
        fit = smin(smin(rest, cush, 0.04), smin(dash, tun, 0.05), 0.02)
        return -np.maximum(room, -fit)
    m = iso(f, (-half - 0.12, floor - 0.02, z0 - 0.02), (half + 0.12, 1.36, z1 + 0.02), 0.017, "interior", project=1)
    m = simplify(m, tris, 0.2, error=0.08)
    # steering wheel
    c = np.array([-seat_x, dash_y + 0.005, dash_z + 0.19])
    a = np.radians(24)
    ring = [c + 0.172 * np.array([np.cos(t), np.sin(t) * np.cos(a), -np.sin(t) * np.sin(a) * -1]) for t in np.linspace(0, 2 * np.pi, 21)]
    m.add(tube(ring, 0.014, "trim", seg=5, caps=False))
    for t in (0.0, np.pi, 1.5 * np.pi):
        m.add(tube([c + np.array([0, 0, -0.02]), c + 0.165 * np.array([np.cos(t), np.sin(t) * np.cos(a), np.sin(t) * np.sin(a)])], 0.012, "trim", seg=4))
    return m


# ---------------------------------------------------------------- bolt-on shapes

def airfoil(chord, thick, camber=0.0, n=9):
    """Closed wing section, leading edge at (0, 0), along +z: [(y, z)]."""
    t = (1 - np.cos(np.linspace(0, np.pi, n))) / 2
    yt = 5 * thick * (0.2969 * np.sqrt(t) - 0.126 * t - 0.3516 * t ** 2 + 0.2843 * t ** 3 - 0.1036 * t ** 4)
    c = camber * 4 * t * (1 - t)
    up = [(chord * (c[i] + yt[i]), chord * t[i]) for i in range(n)]
    lo = [(chord * (c[i] - yt[i]), chord * t[i]) for i in range(n - 2, 0, -1)]
    return up + lo


def wing(span, y, z, chord, angle=8.0, thick=0.10, camber=-0.06, sweep=0.0, droop=0.0, mat="carbon", k=9):
    """Full-width wing; angle in degrees (nose down), sweep: tips further back by this much."""
    sec = np.array(airfoil(chord, thick, camber))
    a = np.radians(angle)
    rings = []
    for x in np.linspace(-span / 2, span / 2, k):
        q = abs(2 * x / span)
        yy = y + sec[:, 0] * np.cos(a) + sec[:, 1] * np.sin(a) - droop * q ** 2
        zz = z - sec[:, 0] * np.sin(a) + sec[:, 1] * np.cos(a) + sweep * q ** 2
        rings.append(np.stack([np.full(len(sec), x), yy, zz], 1))
    return orient_out(loft(rings, mat, smooth=50))


def plate(outline, axis, at, thick, mat, smooth=30.0):
    """Flat sheet from an outline. axis 'x': outline is (z, y); 'y': (x, z)."""
    p = np.array(outline, float)
    rings = []
    for s in (-0.5, 0.5):
        o = np.full(len(p), at + s * thick)
        rings.append(np.stack([o, p[:, 1], p[:, 0]], 1) if axis == "x" else np.stack([p[:, 0], o, p[:, 1]], 1))
    r = np.array(rings)
    v = r.reshape(-1, 3)
    n = len(p)
    f = []
    for j in range(n):
        a0, a1 = j, (j + 1) % n
        f += [[a0, a1, a0 + n], [a1, a1 + n, a0 + n]]
    import bpy  # noqa: F401  (brings mathutils)
    from mathutils.geometry import tessellate_polygon
    from mathutils import Vector
    for t in tessellate_polygon([[Vector((a, b, 0)) for a, b in p]]):
        t = list(t)
        q = p[t]
        ccw = (q[1][0] - q[0][0]) * (q[2][1] - q[0][1]) - (q[1][1] - q[0][1]) * (q[2][0] - q[0][0])
        t = t if ccw > 0 else t[::-1]
        f += [t[::-1], [i + n for i in t]]
    m = Mesh(v, np.zeros_like(v), f, mat)
    m = m.flat_normals(smooth)
    return orient_out(m)


def exhaust_tip(x, y, z, r=0.05, length=0.12, seg=18, mat="chrome", sx=1.0):
    """Rolled-lip pipe pointing back (+z), dark inside."""
    p = [(r * 0.84, -length), (r * 0.98, -length), (r, -0.010), (r * 0.97, 0.0), (r * 0.90, 0.0), (r * 0.86, -0.012)]
    m = revolve(p, seg, mat, smooth=40)
    inn = revolve([(r * 0.86, -0.012), (r * 0.82, -length * 0.85), (0.001, -length * 0.85)], seg, "trim", smooth=40)
    m = orient_out(m)
    for q in (m, inn):
        for arr in (q.v, q.n):  # x axis -> z axis
            arr[:] = np.stack([arr[:, 2], arr[:, 1], arr[:, 0]], 1)
        q.f = q.f[:, ::-1]
        q.v[:, 0] *= sx
    c = mid(inn)
    pts = inn.v[inn.f]
    nn = np.cross(pts[:, 1] - pts[:, 0], pts[:, 2] - pts[:, 0])
    if (nn[:, 2]).sum() < 0:
        inn.f = inn.f[:, ::-1]
        inn.n = -inn.n
    return orient_out(m).add(inn).moved((x, y, z))


def projector(c, r=0.032, mat="light_head", look=(0, 0.02, -1)):
    """Lamp module: chrome bezel ring and a glowing lens, looking along `look`."""
    ring = revolve([(r * 0.86, 0.004), (r * 1.0, 0.012), (r * 1.18, 0.004), (r * 1.22, -0.03)], 16, "chrome", smooth=50)
    lens = revolve([(r * 0.9, 0.0), (r * 0.62, 0.012), (0.001, 0.018)], 16, mat, smooth=60)
    out = Mesh()
    d = np.array(look, float)
    d /= np.linalg.norm(d)
    u = np.cross([0, 1.0, 0], d)
    u /= np.linalg.norm(u)
    w = np.cross(d, u)
    basis = np.stack([d, w, u], 0)
    for q in (ring, lens):
        p = q.v[q.f]
        nn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        if nn[:, 0].sum() < 0:
            q.f, q.n = q.f[:, ::-1], -q.n
        q.v = q.v @ basis + np.array(c, float)
        q.n = q.n @ basis
        if np.linalg.det(basis) < 0:
            q.f = q.f[:, ::-1]
        out.add(q)
    return out


def led(c, half=(0.030, 0.011), look=(0, 0.02, -1), roll=0.0, mat="light_head"):
    """A slim LED module: glowing slot in a chrome frame, looking along `look`."""
    a, b = half
    out = Mesh()
    d = np.array(look, float)
    d /= np.linalg.norm(d)
    u = np.cross([0, 1.0, 0], d)
    u /= np.linalg.norm(u)
    w = np.cross(d, u)
    r = np.radians(roll)
    u, w = u * np.cos(r) + w * np.sin(r), w * np.cos(r) - u * np.sin(r)

    def quad(ha, hb, t):
        return [np.array(c) + u * sa * ha + w * sb * hb + d * t for sa, sb in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = loft([quad(a, b, -0.03), quad(a, b, 0.004), quad(a * 0.86, b * 0.72, 0.006), quad(a * 0.84, b * 0.66, -0.002)], "chrome", caps=False, smooth=25)
    lens = Mesh(quad(a * 0.84, b * 0.66, -0.002), None, [[0, 1, 2], [0, 2, 3]], mat)
    lens.n = np.repeat(d[None], 4, 0)
    p = lens.v[lens.f[0]]
    if np.cross(p[1] - p[0], p[2] - p[0]) @ d < 0:
        lens.f = lens.f[:, ::-1]
    cc = np.array(c) - d * 0.012
    q = mid(f)
    n = np.cross(f.v[f.f][:, 1] - f.v[f.f][:, 0], f.v[f.f][:, 2] - f.v[f.f][:, 0])
    if ((q - cc) * n).sum() < 0:
        f.f, f.n = f.f[:, ::-1], -f.n
    return out.add(f).add(lens)


def mirror(c, size=(0.105, 0.062, 0.062), arm_to=None, tris=420):
    """Door mirror on a slim arm, right side."""
    cx, cy, cz = c
    a, b, d = size

    def f(x, y, z):
        # an angular blade: flat top, belly that rises to the tip, nose swept back, open behind
        u, v, w = (x - cx) / a, y - cy, z - cz
        shell = smax_all(0.022, v - b * (0.62 - 0.22 * u), -v - b * (0.80 - 0.50 * u), x - cx - a * (0.92 + 0.15 * v / b), cx - a * 0.95 - x)
        nose = -w - d * (1.25 - 0.50 * u - 0.55 * (v / b) ** 2)
        s = smax(smax(shell, nose, 0.045), w - d * (0.42 - 0.10 * u), 0.008)
        s = smax(s, -np.maximum(shell + 0.008, d * 0.12 - w), 0.004)
        if arm_to is not None:
            s = smin(s, sd_capsule(x, y, z, (cx - a * 0.55, cy - b * 0.62, cz - 0.01), arm_to, 0.012), 0.016)
        return s
    lo = np.minimum([cx - a - 0.02, cy - b - 0.02, cz - d * 2.0], np.array(arm_to if arm_to else c) - 0.03)
    hi = np.maximum([cx + a + 0.02, cy + b + 0.02, cz + d], np.array(arm_to if arm_to else c) + 0.03)
    m = iso(f, lo, hi, 0.006, "paint", project=1)
    if arm_to is not None:  # the painted cap ends in a clean line
        split(m, np.minimum(m.v[:, 1] - (cy - b * 0.12 + 0.1 * (m.v[:, 0] - cx)), m.v[:, 0] - (cx - a * 0.97)))
    q = mid(m)
    inner = (np.abs(q[:, 2] - cz - d * 0.12) < 0.003) & (np.abs(q[:, 0] - cx) < a * 0.86) & (np.abs(q[:, 1] - cy) < b * 0.9)
    m.mat[inner] = "chrome"
    if arm_to is not None:
        m.mat[((q[:, 1] < cy - b * 0.12 + 0.1 * (q[:, 0] - cx)) | (q[:, 0] < cx - a * 0.97)) & ~inner] = "trim"
    return simplify(m, tris, 0.3, error=0.05)


# ---------------------------------------------------------------- far levels

def extent(m):
    return float((m.v.max(0) - m.v.min(0)).max()) if len(m.v) else 0.0


def far_wheel(r, w, rim_r, n):
    """A wheel for LOD2: tyre, dark barrel and a flat star of spokes, coloured per vertex."""
    h = w / 2
    m = orient_out(revolve([(rim_r, h * 0.9), (r, h * 0.8), (r, -h * 0.8), (rim_r, -h * 0.9)], 14, "tyre", smooth=50))
    face = orient_out(revolve([(0.001, h * 0.62), (rim_r * 0.5, h * 0.66), (rim_r, h * 0.9)], 14, "rim", smooth=60))
    if face.n[:, 0].sum() < 0:
        face.f, face.n = face.f[:, ::-1], -face.n
    m.col[:, :3] = 0.8
    face.col[:, :3] = 0.55
    return m.add(face)



# ---------------------------------------------------------------- jobs most cars share

def glaze(car, m, panes, band=0.022, black=None):
    """Cut the windows: a black frit round every pane (`panes`: fields, negative inside), glass within.
    `black`: another field for black pillars."""
    def frit(x, y, z):
        f = panes[0](x, y, z) - band
        for p in panes[1:]:
            f = np.minimum(f, p(x, y, z) - band)
        return f if black is None else smin(f, black(x, y, z), 0.01)
    region(m, frit, "trim")
    for p in panes:
        region(m, p, "glass", only=("trim",), where=lambda x, y, z: car.on_canopy(x, y, z) < 0)


def pod(m, field, push, mat="trim", wall="trim", clear=0.10, only=("paint",)):
    """A lamp housing: the skin inside `field` becomes a clear cover over a sunk bucket."""
    sel = region(m, field, "pod", only=only)
    cover = lift(m, sel, 0.0, mat, wall, push=push)
    cover.col[:, 3] = clear
    cover.v -= cover.n * 0.0008
    return cover


def patch(m, where, mats=("paint",)):
    """A copy of the skin where `where(x, y, z)` (bool), to cut light guides from before it is sunk."""
    c = mid(m)
    return m.copy().select(where(c[:, 0], c[:, 1], c[:, 2]) & np.isin(m.mat, mats))


def halo(c, r, look=(0, 0.02, -1), thick=0.006, mat="light_drl", seg=18):
    """A glowing ring round a lamp."""
    d = np.array(look, float)
    d /= np.linalg.norm(d)
    u = np.cross([0, 1.0, 0], d)
    u /= np.linalg.norm(u)
    w = np.cross(d, u)
    p = [np.array(c) + r * (np.cos(a) * u + np.sin(a) * w) for a in np.linspace(0, 2 * np.pi, seg + 1)]
    return tube(p, thick, mat, seg=5, caps=False)


def skirt(car, y, z0, z1, out=0.03, inner=0.60, thick=0.02, mat="carbon", n=13):
    """Side sill blades that follow the body, both sides."""
    m = Mesh()
    for s in (-1, 1):
        zs = np.linspace(z0, z1, n)
        o = [(s * (car.surface_x(y + 0.025, z) + out), z) for z in zs] + [(s * inner, z1), (s * inner, z0)]
        m.add(plate(o, "y", y, thick, mat))
    return m


def splitter(car, y, spread=64, grow=0.035, centre=-1.2, depth=0.30, thick=0.016, mat="carbon", n=33):
    front = car.plan(max(y + 0.03, car.clear + 0.02), -spread, spread, n, centre=centre, grow=grow)
    return plate(front + [(x * 0.86, z + depth) for x, z in front[::-1]], "y", y, thick, mat)


def rear_wing(span, y, z, chord, stand_x, foot_y, angle=-9, ends=True, mat="carbon"):
    w = wing(span, y, z, chord, angle=angle, thick=0.11, sweep=-0.02, k=9, mat=mat)
    for s in (-1, 1):
        w.add(plate([(z + 0.02, foot_y), (z + 0.16, foot_y), (z + 0.20, y), (z + 0.07, y)], "x", s * stand_x, 0.014, mat))
        if ends:
            w.add(plate([(z - 0.04, y - 0.06), (z + chord + 0.03, y - 0.03), (z + chord + 0.04, y + 0.07), (z - 0.02, y + 0.04)], "x", s * span / 2, 0.010, mat))
    return w


def pair(m):
    """A right-side part and its mirror image."""
    return m.copy().add(m.mirrored())


def handle(car, y, z0, z1, mat="trim"):
    return pair(tube([(car.surface_x(y, z) + 0.008, y, z) for z in np.linspace(z0, z1, 4)], 0.011, mat, seg=5))


def rim_line(car, outline, r, mat, out=0.0, every=2):
    """A bar that follows a front-view outline [(x, y)] on the nose (a chrome grille surround)."""
    p = outline.p[::every]
    p = np.vstack([p, p[:1]])
    return tube([(x, y, float(car.front(np.float64(abs(x)), np.float64(y))) - out) for x, y in p], r, mat, seg=5, caps=False)


def shut_lines(car, m, door=None, hood=None, boot=None, hood_y=0.60, hood_z=0.0, boot_y=0.75, boot_z=1.0, fuel=None):
    """The usual panel gaps. door: outline in (z, y); hood, boot: outlines in (x, z)."""
    if door is not None:
        gap(m, lambda x, y, z: door(z, y), where=lambda x, y, z: 0.45 - x)
    if hood is not None:
        gap(m, lambda x, y, z: hood(x, z), where=lambda x, y, z: np.maximum(hood_y - y, z - hood_z))
    if boot is not None:
        gap(m, lambda x, y, z: boot(x, z), where=lambda x, y, z: np.maximum(boot_y - y, boot_z - z))
    if fuel is not None:
        gap(m, lambda x, y, z: np.hypot(z - fuel[0], y - fuel[1]) - 0.062, where=lambda x, y, z: 0.6 - x)
