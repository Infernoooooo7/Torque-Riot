"""Car body from curves: BodyDef holds a car's design curves and turns them into implicit solids."""
import numpy as np

from redline_kit import (Curve, Mesh, Outline, as_curve, bend, bump, gradient, iso, normals, simplify, smax, smin, split,
                         step)


class BodyDef:
    """Half-body design. Curves are functions of z unless noted; a number means constant."""
    cell = 0.007

    def __init__(self):
        self.wheelbase = 2.64
        self.wheel_r = (0.345, 0.36)
        self.wheel_w = (0.255, 0.325)
        self.wheel_x = (0.81, 0.815)
        self.arch_r = (0.385, 0.40)
        self.arch_in = (0.52, 0.48)  # x where the wheel well's inner wall stands
        self.arch_drop = 0.0
        self.clear = 0.115  # ground clearance
        self.k_top = as_curve(0.10)
        self.k_front, self.k_rear, self.k_bottom, self.k_union = 0.30, 0.22, 0.05, 0.035
        self.k_can = as_curve(0.16)
        self.top_mods, self.side_mods, self.front_mods, self.rear_mods, self.can_mods = [], [], [], [], []
        self.cuts = []  # (name, field(x, y, z), k, material[, (back material, field)])
        self.adds = []  # (field, k)
        self.drop = as_curve(0.6)
        self.can_z = (-1.5, 1.9)
        self.r_waist = 0.02
        self.lip = 0.012
        self.up, self.up2, self.lo, self.lo2 = as_curve(0.2), as_curve(0.1), as_curve(0.05), as_curve(0.04)
        self.belt, self.tumble, self.tumble2, self.can_crown = as_curve(0.78), as_curve(0.4), as_curve(0.35), as_curve(0.1)
        self.rims = (dict(n=5, kind="twin"),) * 2
        self.rim_r = (0.257, 0.265)
        self.rim_color = (0.03, 0.03, 0.033)
        self.disc_r = (0.19, 0.185)
        self.tris = 26000  # LOD0 body, everything but the wheels

    @property
    def axle(self):
        return (-self.wheelbase / 2, self.wheelbase / 2)

    # ---- what a car file may override
    cab = None  # redline_parts.cabin() spec

    def detail(self, half):
        return []

    def parts(self):
        return []

    def upgrades(self):
        return []

    def points(self):
        return []

    # ---- height fields
    def top(self, x, z):
        ax = np.sqrt(x * x + 1e-6)
        u = ax / self.xf(z)
        s = step(u)
        hc, hf = self.hc(z), self.hf(z)
        t = hc + (hf - hc) * s - self.drop(z) * np.maximum(u - 0.9, 0.0) ** 2 * 1.2
        for m in self.top_mods:
            t = t + m(ax, z)
        return t

    def side(self, y, z):
        t = y - self.yw(z)
        w = self.w(z) - self.up(z) * bend(t, self.r_waist) - self.up2(z) * np.maximum(t, 0) ** 2 / 0.3
        w = w - self.lo(z) * bend(-t, self.r_waist) - self.lo2(z) * np.maximum(-t, 0) ** 2 / 0.3
        for m in self.side_mods:
            w = w + m(y, z)
        return w

    def front(self, x, y):
        f = self.nose_x(np.abs(x)) + self.nose_y(y)
        for m in self.front_mods:
            f = f - m(np.abs(x), y)
        return f

    def rear(self, x, y):
        f = self.tail_x(np.abs(x)) + self.tail_y(y)
        for m in self.rear_mods:
            f = f + m(np.abs(x), y)
        return f

    def lower(self, x, y, z):
        h = 4e-3
        ax = np.abs(x)
        t = self.top(ax, z)
        ft = (y - t) / np.sqrt(1 + ((self.top(ax, z + h) - t) / h) ** 2 + ((self.top(ax + h, z) - t) / h) ** 2)
        s = self.side(y, z)
        fs = (ax - s) / np.sqrt(1 + ((self.side(y, z + h) - s) / h) ** 2 + ((self.side(y + h, z) - s) / h) ** 2)
        fr = self.front(ax, y)
        ff = (fr - z) / np.sqrt(1 + ((self.front(ax + h, y) - fr) / h) ** 2 + ((self.front(ax, y + h) - fr) / h) ** 2)
        re = self.rear(ax, y)
        fe = (z - re) / np.sqrt(1 + ((self.rear(ax + h, y) - re) / h) ** 2 + ((self.rear(ax, y + h) - re) / h) ** 2)
        p = smax(smax(fs, ff, self.k_front), fe, self.k_rear)
        return smax(smax(p, ft, self.k_top(z)), self.clear - y, self.k_bottom)

    # ---- greenhouse
    def can_parts(self, x, y, z):
        """(roof field, side field) of the greenhouse: their balance is the pillar line."""
        ax = np.abs(x)
        h = 4e-3

        def roof(a, b):
            r = self.rc(b - self.can_bow(b) * a * a) - self.can_crown(b) * a * a
            for m in self.can_mods:
                r = r + m(a, b)
            return r

        def wall(b, c):
            t = np.maximum(b - self.belt(c), 0)
            return self.cb(c) - self.tumble(c) * t - self.tumble2(c) * np.maximum(t, 0) ** 2
        r = roof(ax, z)
        fr = (y - r) / np.sqrt(1 + ((roof(ax, z + h) - r) / h) ** 2 + ((roof(ax + h, z) - r) / h) ** 2)
        w = wall(y, z)
        fw = (ax - w) / np.sqrt(1 + ((wall(y, z + h) - w) / h) ** 2 + ((wall(y + h, z) - w) / h) ** 2)
        return fr, fw

    def canopy(self, x, y, z):
        fr, fw = self.can_parts(x, y, z)
        c = smax(fr, fw, self.k_can(z))
        return np.maximum(np.maximum(c, 0.35 - y), np.maximum(self.can_z[0] - z, z - self.can_z[1]))  # ends hidden in the body

    # ---- wheel wells
    def well(self, x, y, z):
        ax = np.abs(x)
        out = 1e3
        for i in (0, 1):
            d = np.sqrt((z - self.axle[i]) ** 2 + (y - self.wheel_r[i] - self.arch_drop) ** 2) - self.arch_r[i]
            out = np.minimum(out, smax(d, self.arch_in[i] - ax, 0.04))
        return out

    def solid0(self, x, y, z):
        s = smin(self.lower(x, y, z), self.canopy(x, y, z), self.k_union)
        for f, k in self.adds:
            s = smin(s, f(np.abs(x), y, z), k)
        return s

    def solid(self, x, y, z):
        s = self.solid0(x, y, z)
        s = smax(s, -self.well(x, y, z), 0.022)
        for c in self.cuts:
            s = smax(s, -c[1](np.abs(x), y, z), c[2])
        return s

    def pillar(self, x, y, z):
        """Greenhouse coordinate: < 0 on the screens and roof, > 0 on the side windows, 0 along the pillars."""
        fr, fw = self.can_parts(x, y, z)
        return fw - fr

    def on_canopy(self, x, y, z, margin=0.004):
        """< 0 where the surface belongs to the greenhouse."""
        return self.canopy(x, y, z) - self.lower(x, y, z) + margin

    def surface_y(self, x, z, y0=0.3, y1=1.5):
        """Height of the skin at (x, z), seen from above."""
        ys = np.linspace(y1, y0, 600)
        s = self.solid0(np.full(600, float(x)), ys, np.full(600, float(z)))
        i = np.flatnonzero(s < 0)
        return float(ys[i[0]]) if len(i) else y0

    def surface_x(self, y, z):
        """Half width of the skin at (y, z), seen from the side."""
        xs = np.linspace(1.15, 0.0, 600)
        s = self.solid0(xs, np.full(600, float(y)), np.full(600, float(z)))
        i = np.flatnonzero(s < 0)
        return float(xs[i[0]]) if len(i) else 0.0

    def surface_z(self, x, y, front=True):
        """Where the skin is at (x, y), seen from the nose (or from the tail)."""
        zs = np.linspace(-2.7, 0.0, 900) * (1 if front else -1)
        s = self.solid0(np.full(900, float(x)), np.full(900, float(y)), zs)
        i = np.flatnonzero(s < 0)
        return float(zs[i[0]]) if len(i) else 0.0

    def plan(self, y, a0, a1, n=41, centre=0.0, grow=0.0):
        """Outline of the body at height y as [(x, z)], bearing a0..a1 degrees (0 = nose, 90 = right side)."""
        out = []
        r = np.linspace(0.3, 2.9, 1400)
        for a in np.radians(np.linspace(a0, a1, n)):
            dx, dz = np.sin(a), -np.cos(a)
            s = self.solid0(np.abs(dx * r), np.full_like(r, y), centre + dz * r)
            i = np.flatnonzero(s < 0)
            q = r[i[-1]] + grow
            out.append((dx * q, centre + dz * q))
        return out

    def label_solid(self, m):
        """Wheel wells and cut volumes get their own materials, split exactly along their edge."""
        def ev(f):
            return f(m.v[:, 0], m.v[:, 1], m.v[:, 2])
        jobs = [("trim", self.well, None)] + [(mat, f, kw) for mat, f, _, kw in self.cut_labels()]
        for mat, f, back in jobs:
            # the paint rolls `lip` metres over the edge; from there on it is the cut's own surface.
            # Measured by depth under the skin, so the line crosses the wall squarely (no ragged edge).
            split(m, ev(self.solid0) + self.lip)

            def inside(c):
                return (self.solid0(*c.T) + self.lip < 0) & (np.abs(f(np.abs(c[:, 0]), c[:, 1], c[:, 2])) < 0.02)
            m.mat[inside(m.v[m.f].mean(1))] = mat
            if back is not None:  # (name, field): the far wall gets another surface
                split(m, ev(back[1]))
                c = m.v[m.f].mean(1)
                m.mat[inside(c) & (back[1](*c.T) < 0)] = back[0]

    def cut_labels(self):
        return [(c[3], c[1], c[2], c[4] if len(c) > 4 else None) for c in self.cuts]

    def mesh(self, cell=None, z0=-2.6, z1=2.6, top=1.5):
        return iso(self.solid, (0.0, self.clear - 0.05, z0), (1.1, top, z1), cell or self.cell)
