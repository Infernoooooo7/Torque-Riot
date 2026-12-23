"""Ordinary traffic for REDLINE: python tools/blender/civilians.py [saloon suv van truck] [--out=dir] [--draft]
Writes assets/models/redline/traffic/<id>.glb: nodes "Near" and "Far", one surface each, so a whole street of them is a
handful of draws (src/redline/world/civilian_view.gd). Vertex colours as in the racing cars: r = occlusion, g = kind
(build.KINDS, then "paint" and "box"), b = wheel (1-4). Own designs, of no make."""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE]
import numpy as np  # noqa: E402
import build as B  # noqa: E402
import redline_parts as P  # noqa: E402
from redline_body import BodyDef  # noqa: E402
from redline_kit import Curve, Mesh, Outline, as_curve, box, drop_folds, simplify, smax_all, step, write_glb  # noqa: E402

KINDS = B.KINDS + ["paint", "box", "belly"]
OUT = os.path.join(B.ROOT, "assets", "models", "redline", "traffic")


class Civil(BodyDef):
    """A plain car: smooth sides, upright cabin, and everything on it a patch of another kind."""
    cell = 0.012
    near, far = 3600, 620  # triangles of the whole shell
    high = 1.6  # m, top of the meshing box
    half_long = 2.6
    lamp = (0.655, 0.70, 0.165, 0.050)  # front: x, y, half width, half height
    tail = (0.74, 0.86, 0.13, 0.075)
    grille = (0.42, 0.52, 0.075)  # half width, y, half height
    pillars = (0.16,)  # z of the posts between the side windows
    side_glass = (-1.2, 1.35)
    sill = 0.045  # m of paint over the waist before the glass begins
    doors = ((-0.80, 0.14), (0.18, 1.02))
    screen_from = -0.2  # the windscreen ends here at the latest
    has_back = True

    def __init__(self):
        super().__init__()
        self.wheel_w = (0.21, 0.21)
        self.up, self.up2 = as_curve(0.34), as_curve(0.3)
        self.lo, self.lo2 = as_curve(0.05), as_curve(0.05)
        self.k_front, self.k_rear, self.k_bottom, self.k_union = 0.26, 0.22, 0.06, 0.03
        self.can_crown = as_curve(0.05)

    def dress(self, m):
        belt = lambda z: self.belt(z) + self.sill  # noqa: E731
        q, on = self.pillar, self.on_canopy
        nose, tail = self.nose_x(0.0), self.tail_x(0.0)
        P.region(m, lambda x, y, z: smax_all(0.03, q(x, y, z) + 0.035, on(x, y, z) + 0.012, z - self.screen_from), "glass_far")
        if self.has_back:
            P.region(m, lambda x, y, z: smax_all(0.04, q(x, y, z) + 0.05, belt(z) + 0.05 - y, y - self.back_top, self.back_from - z), "glass_far")
        a, b = self.side_glass
        P.region(m, lambda x, y, z: smax_all(0.03, 0.035 - q(x, y, z), on(x, y, z), belt(z) - y, a - z, z - b), "glass_far")
        for zp in self.pillars:
            P.region(m, lambda x, y, z: np.abs(z - zp) - 0.035, "trim", only=("glass_far",), where=lambda x, y, z: np.abs(x) > 0.5)

        def patch(cx, cy, hx, hy, r=0.03):
            return lambda x, y, z: smax_all(r, np.abs(x - cx) - hx, np.abs(y - cy) - hy)
        front = lambda x, y, z: z < nose + 0.55  # noqa: E731
        rear = lambda x, y, z: z > tail - 0.45  # noqa: E731
        lx, ly, lw, lh = self.lamp
        P.region(m, patch(lx, ly, lw + 0.02, lh + 0.016), "trim", where=front)
        P.region(m, patch(lx, ly, lw, lh), "light_head", only=("trim",), where=front)
        gw, gy, gh = self.grille
        P.region(m, patch(0.0, gy, gw, gh, 0.04), "grille", where=front)
        P.region(m, patch(0.0, 0.29, 0.60, 0.055, 0.03), "grille", where=front)
        tx, ty, tw, th = self.tail
        P.region(m, patch(tx, ty, tw, th), "light_tail", where=rear)
        P.region(m, lambda x, y, z: y - (self.clear + 0.10 + 0.05 * (np.abs(z) > 1.95)), "trim")
        for z0, z1 in self.doors:
            o = Outline([(z0, self.clear + 0.13), (z0, 0.95), (z0, self.high), (z1, self.high), (z1, 0.95), (z1, self.clear + 0.13)], 0.05)
            P.gap(m, lambda x, y, z: o(z, y), where=lambda x, y, z: np.maximum(0.5 - x, y - belt(z)), width=0.011, depth=0.010)

    def bits(self):
        z = self.side_glass[0] + 0.34
        y = float(self.belt(z)) + 0.09
        mm = P.mirror((self.surface_x(0.85, z) + 0.10, y, z), (0.095, 0.066, 0.055), arm_to=(self.surface_x(y, z) - 0.02, y - 0.06, z + 0.02), tris=120)
        back = float(self.tail_x(0.0) + self.tail_y(self.plate_y))
        front = float(self.nose_x(0.0) + self.nose_y(0.40))
        plates = [box((0, self.plate_y, back), (0.26, 0.057, 0.014), "plate"), box((0, 0.40, front), (0.26, 0.057, 0.014), "plate")]
        grips = []
        for z0, z1 in self.doors:
            zg, yg = z1 - 0.17, float(self.belt(z1 - 0.17)) - 0.075
            h = box((self.surface_x(yg, zg) + 0.012, yg, zg), (0.016, 0.014, 0.085), "trim")
            grips += [h, h.mirrored()]
        return [mm, mm.mirrored()] + plates + grips

    def bits_far(self):
        return []


class Saloon(Civil):
    back_top, back_from, plate_y = 1.36, 1.0, 0.70
    side_glass = (-1.2, 1.30)

    def __init__(self):
        super().__init__()
        self.wheelbase = 2.76
        self.wheel_r, self.arch_r = (0.33, 0.33), (0.372, 0.372)
        self.wheel_x, self.arch_in = (0.785, 0.785), (0.54, 0.54)
        self.rim_r = (0.225, 0.225)
        self.clear = 0.165
        self.hc = Curve([(-2.36, 0.68), (-2.1, 0.79), (-1.6, 0.885), (-1.0, 0.965), (-0.5, 0.985), (0.7, 0.98), (1.5, 1.02), (2.0, 1.035), (2.4, 1.02)], 0.10)
        self.hf = Curve([(-2.36, 0.68), (-2.1, 0.80), (-1.38, 0.90), (-0.5, 0.93), (0.8, 0.95), (1.4, 0.985), (2.4, 0.985)], 0.12)
        self.xf = as_curve(0.77)
        self.w = Curve([(-2.36, 0.86), (-1.7, 0.90), (-0.5, 0.905), (0.8, 0.91), (1.6, 0.905), (2.4, 0.86)], 0.15)
        self.yw = Curve([(-2.36, 0.70), (-1.0, 0.76), (1.4, 0.80), (2.4, 0.80)], 0.12)
        self.nose_x = Curve([(0, -2.36), (0.4, -2.33), (0.7, -2.23), (0.88, -2.07), (1.0, -1.9)], 0.06)
        self.nose_y = Curve([(0.05, 0.10), (0.2, 0.02), (0.45, 0.0), (0.6, 0.02), (0.75, 0.09), (0.9, 0.25)], 0.05)
        self.tail_x = Curve([(0, 2.40), (0.4, 2.385), (0.7, 2.32), (0.88, 2.2), (1.0, 2.05)], 0.06)
        self.tail_y = Curve([(0.05, -0.18), (0.25, -0.03), (0.45, 0.0), (0.7, -0.03), (1.0, -0.07)], 0.05)
        self.rc = Curve([(-1.45, 0.70), (-1.05, 0.945), (-0.62, 1.19), (-0.28, 1.355), (0.05, 1.435), (0.45, 1.455), (0.85, 1.425), (1.2, 1.335), (1.55, 1.17), (1.95, 0.96), (2.2, 0.8)], 0.08)
        self.can_bow = Curve([(-1.0, 0.30), (-0.2, 0.18), (0.2, 0.0), (0.9, 0.0), (1.5, -0.15), (2.0, -0.2)], 0.12)
        self.belt = as_curve(0.935)
        self.cb = Curve([(-1.4, 0.70), (-0.8, 0.765), (0.0, 0.795), (0.8, 0.78), (1.5, 0.71), (2.0, 0.62)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.30), as_curve(0.22)
        self.k_can = as_curve(0.10)
        self.can_z = (-1.42, 2.05)


class Suv(Civil):
    back_top, back_from, plate_y = 1.52, 1.75, 0.80
    high, half_long = 1.85, 2.5
    lamp = (0.67, 0.83, 0.16, 0.052)
    tail = (0.80, 0.98, 0.085, 0.13)
    grille = (0.44, 0.68, 0.105)
    side_glass = (-1.05, 1.78)
    pillars = (0.12, 1.08)
    doors = ((-0.74, 0.10), (0.14, 1.00))

    def __init__(self):
        super().__init__()
        self.wheelbase = 2.70
        self.wheel_r, self.arch_r = (0.365, 0.365), (0.415, 0.415)
        self.wheel_x, self.arch_in = (0.805, 0.805), (0.54, 0.54)
        self.wheel_w = (0.235, 0.235)
        self.rim_r = (0.245, 0.245)
        self.clear = 0.215
        self.hc = Curve([(-2.28, 0.88), (-2.05, 0.985), (-1.5, 1.06), (-0.9, 1.10), (0.8, 1.10), (2.3, 1.10)], 0.10)
        self.hf = Curve([(-2.28, 0.87), (-2.05, 0.985), (-1.35, 1.035), (0.8, 1.05), (2.3, 1.05)], 0.12)
        self.xf = as_curve(0.79)
        self.w = Curve([(-2.28, 0.89), (-1.6, 0.925), (0.0, 0.92), (1.5, 0.93), (2.3, 0.89)], 0.15)
        self.yw = as_curve(0.88)
        self.nose_x = Curve([(0, -2.28), (0.45, -2.255), (0.75, -2.17), (0.9, -2.04), (1.0, -1.9)], 0.06)
        self.nose_y = Curve([(0.1, 0.12), (0.3, 0.02), (0.6, 0.0), (0.82, 0.015), (0.95, 0.09), (1.1, 0.22)], 0.04)
        self.tail_x = Curve([(0, 2.28), (0.45, 2.265), (0.75, 2.2), (0.9, 2.1), (1.0, 2.0)], 0.06)
        self.tail_y = Curve([(0.1, -0.16), (0.35, 0.0), (0.6, 0.0), (1.0, -0.05), (1.2, -0.08)], 0.05)
        self.rc = Curve([(-1.25, 0.85), (-0.95, 1.06), (-0.62, 1.29), (-0.32, 1.48), (0.0, 1.605), (0.4, 1.655), (1.0, 1.655), (1.6, 1.61), (1.88, 1.52), (2.06, 1.28), (2.24, 1.0)], 0.07)
        self.can_bow = Curve([(-1.0, 0.28), (-0.2, 0.18), (0.2, 0.0), (1.6, 0.0), (2.0, -0.10)], 0.12)
        self.belt = as_curve(1.055)
        self.cb = Curve([(-1.2, 0.74), (-0.6, 0.80), (0.2, 0.825), (1.2, 0.81), (2.2, 0.74)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.20), as_curve(0.18)
        self.k_can = as_curve(0.10)
        self.can_z = (-1.22, 2.18)

    def bits(self):
        out = super().bits()
        for s in (-1, 1):
            out.append(P.tube([(s * 0.60, 1.655 + 0.028 * (0.0 < t < 1.0), -0.05 + 1.7 * t) for t in np.linspace(0, 1, 5)], 0.014, "trim", seg=5))
        return out


class Van(Civil):
    back_top, back_from, plate_y = 1.78, 2.3, 0.75
    high, half_long = 2.35, 2.85
    lamp = (0.72, 0.84, 0.13, 0.085)
    tail = (0.90, 1.05, 0.055, 0.20)
    grille = (0.46, 0.74, 0.085)
    side_glass = (-1.62, -0.62)
    pillars = ()
    doors = ((-1.52, -0.52), (-0.46, 0.78))
    screen_from = -0.75
    sill = 0.08

    def __init__(self):
        super().__init__()
        self.wheelbase = 3.30
        self.wheel_r, self.arch_r = (0.345, 0.345), (0.39, 0.39)
        self.wheel_x, self.arch_in = (0.845, 0.845), (0.58, 0.58)
        self.rim_r = (0.215, 0.215)
        self.clear = 0.21
        self.hc = Curve([(-2.62, 0.96), (-2.4, 1.04), (-1.9, 1.14), (-1.4, 1.20), (2.7, 1.20)], 0.08)
        self.hf = Curve([(-2.62, 0.95), (-2.4, 1.03), (-1.65, 1.12), (2.7, 1.14)], 0.10)
        self.xf = as_curve(0.86)
        self.w = Curve([(-2.62, 0.92), (-2.0, 0.965), (0.0, 0.985), (2.7, 0.975)], 0.15)
        self.yw = as_curve(0.95)
        self.up, self.up2 = as_curve(0.10), as_curve(0.05)
        self.nose_x = Curve([(0, -2.62), (0.5, -2.585), (0.8, -2.48), (0.95, -2.32), (1.05, -2.2)], 0.06)
        self.nose_y = Curve([(0.1, 0.10), (0.3, 0.01), (0.6, 0.0), (0.9, 0.05), (1.1, 0.20)], 0.05)
        self.tail_x = Curve([(0, 2.62), (0.7, 2.61), (0.9, 2.585), (1.05, 2.5)], 0.05)
        self.tail_y = Curve([(0.1, -0.12), (0.35, 0.0), (1.3, -0.01)], 0.05)
        self.k_rear = 0.09
        self.rc = Curve([(-2.05, 0.95), (-1.8, 1.17), (-1.4, 1.54), (-1.05, 1.86), (-0.78, 2.03), (-0.4, 2.11), (0.6, 2.135), (2.2, 2.12), (2.52, 2.08), (2.61, 1.6), (2.66, 1.0)], 0.06)
        self.can_bow = Curve([(-1.8, 0.24), (-0.9, 0.14), (-0.4, 0.0), (2.3, 0.0), (2.6, -0.02)], 0.12)
        self.belt = as_curve(1.16)
        self.cb = Curve([(-2.0, 0.83), (-1.4, 0.90), (-0.6, 0.94), (2.6, 0.935)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.085), as_curve(0.03)
        self.k_can = as_curve(0.12)
        self.can_z = (-2.02, 2.60)


class Truck(Van):
    """The van's cab with a box behind it."""
    high, half_long = 2.35, 3.6
    has_back = False
    doors = ((-1.52, -0.62),)
    tail = (0.86, 0.72, 0.10, 0.055)
    plate_y = 0.52

    def __init__(self):
        super().__init__()
        self.wheelbase = 4.10
        self.wheel_r, self.arch_r = (0.40, 0.40), (0.46, 0.46)
        self.wheel_x, self.arch_in = (0.87, 0.87), (0.58, 0.58)
        self.wheel_w = (0.24, 0.24)
        self.rim_r = (0.235, 0.235)
        self.clear = 0.30
        self.hc = Curve([(-2.72, 0.98), (-2.4, 1.05), (-1.9, 1.14), (-1.0, 1.18), (-0.62, 1.10), (-0.42, 0.80), (3.6, 0.80)], 0.05)
        self.hf = Curve([(-2.72, 0.97), (-2.4, 1.04), (-1.65, 1.12), (-0.70, 1.10), (-0.42, 0.80), (3.6, 0.80)], 0.05)
        self.w = Curve([(-2.72, 0.92), (-2.0, 0.965), (-0.6, 0.985), (-0.3, 0.97), (3.6, 0.97)], 0.08)
        self.tail_x = Curve([(0, 3.46), (0.9, 3.45), (1.05, 3.42)], 0.05)
        self.nose_x = Curve([(0, -2.72), (0.5, -2.685), (0.8, -2.58), (0.95, -2.42), (1.05, -2.3)], 0.06)
        self.can_z = (-2.02, -0.52)

    @property
    def axle(self):
        return (-1.72, 2.38)

    def bits(self):
        b = box((0, 1.99, 1.50), (1.08, 1.12, 1.98), "box", 0.03)
        frame = [box((s * 1.078, y, 1.50), (0.012, 0.03, 1.98), "trim") for s in (-1, 1) for y in (0.90, 3.08)]
        door = box((0, 1.98, 3.482), (0.010, 1.02, 0.008), "trim")
        bars = [box((s * 0.55, 1.98, 3.485), (0.018, 0.98, 0.012), "chrome") for s in (-1, 1)]
        return super().bits() + [b, door] + frame + bars

    def bits_far(self):
        return [box((0, 1.99, 1.50), (1.08, 1.12, 1.98), "box")]


CARS = {"saloon": Saloon, "suv": Suv, "van": Van, "truck": Truck}


def fuse(m, hub=0):
    m.compact()
    for i, k in enumerate(KINDS):
        sel = m.mat == k
        if sel.any():
            used = np.unique(m.f[sel])
            m.col[used, 1], m.col[used, 2] = i / 255.0, hub / 255.0
            m.mat[sel] = "parts"
    left = set(map(str, m.mat)) - {"parts"}
    assert not left, left
    return m


def build(name, out_dir):
    t0 = time.time()
    car = CARS[name]()
    half = car.mesh(0.022 if "draft" in B.ARGS else car.cell, -car.half_long, car.half_long, car.high)
    car.label_solid(half)
    car.dress(half)
    half.mat[half.mat == "gap"] = "trim"
    levels = []
    for tris, err, bits in ((car.near, 0.02, car.bits()), (car.far, 0.5, car.bits_far())):
        s = half.copy()
        if tris == car.far:  # no lines left to see from there
            s = car.mesh(0.03, -car.half_long, car.half_long, car.high)
            car.label_solid(s)
            doors, car.doors = car.doors, ()
            car.dress(s)
            car.doors = doors
            s.mat[s.mat == "gap"] = "trim"
        m = drop_folds(simplify(s, tris // 2, 0.25, err)).with_mirror()
        for e in bits:
            m.add(e)
        levels.append(m.compact())
    near, far = levels
    wheels = Mesh()
    placed = []
    for i in (0, 1):
        r, w, rr = car.wheel_r[i], car.wheel_w[i], car.rim_r[i]
        style = dict(n=5 if name != "truck" else 6, kind="dish", dish=0.02, spoke=0.05, lip=0.016)
        wm = simplify(B.wheel_ao(P.rim(rr, w, style, seg=20, tris=300).add(P.tyre(r, w, rr, seg=22))), 560, 0.12, 0.2)
        star = P.far_wheel(r, w, rr, 5)
        for side, sx in enumerate((-1, 1)):
            pos = (sx * car.wheel_x[i], r, car.axle[i])
            put = lambda q: (q.copy() if sx > 0 else q.mirrored()).moved(pos)  # noqa: E731
            placed.append(put(wm))
            wheels.add(fuse(put(wm), 2 * i + side + 1))
            far.add(put(star))
    if "noao" not in B.ARGS:
        B.bake_ao([near], placed, samples=64)
        B.bake_ao([far], [], samples=32)
    for m in levels:  # the load box has corners only, and they sit inside its frame
        used = np.unique(m.f[m.mat == "box"])
        m.col[used, 0] = np.where(m.v[used, 1] < 1.5, 0.75, 1.0)
    for m in levels:  # seen when it lies on its side: bare metal and pipes, not the shade of the road it stood on
        a, b, c = (m.v[m.f[:, i]] for i in range(3))
        n = np.cross(b - a, c - a)
        down = (n[:, 1] < -0.6 * np.linalg.norm(n, axis=1)) & (a[:, 1] < car.clear + 0.25)
        m.mat[down] = "belly"
        used = np.unique(m.f[down])
        m.col[used, 0] = 1.0
    near = fuse(near).add(wheels)
    far = fuse(far)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    write_glb(path, [{"name": "Near", "mesh": near}, {"name": "Far", "mesh": far}], {"parts": dict(B.MATERIALS["parts"])})
    print(f"{name}: near {near.tris()} far {far.tris()} size {near.v.min(0).round(2)} {near.v.max(0).round(2)} axles {car.axle} wheel {car.wheel_r[0]} "
          f"{os.path.getsize(path) / 1e6:.2f} MB {time.time() - t0:.0f}s", flush=True)


if __name__ == "__main__":
    for c in B.NAMES or list(CARS):
        build(c, B.ARGS.get("out", OUT))
