"""Falcata V10: mid-engine wedge. One line from nose to roof, cab forward, high rear haunches, a blade
crease that rises from the front wheel into the side intake."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, box, smax, smax_all, smin, step


def ramp(t, r=0.10):
    """0 below t = 0, 1 above t = 1, straight in between with soft corners."""
    return bend(t, r) - bend(t - 1.0, r)


class Falcata(BodyDef):
    wheelbase_note = "2.64 m"

    def __init__(self):
        super().__init__()
        self.hc = Curve([(-2.32, 0.44), (-2.0, 0.555), (-1.6, 0.67), (-1.3, 0.745), (-1.0, 0.81), (-0.5, 0.85), (0.3, 0.87), (1.0, 0.875), (1.6, 0.875), (1.95, 0.885), (2.2, 0.915)], 0.09)
        self.hf = Curve([(-2.32, 0.43), (-2.0, 0.59), (-1.6, 0.765), (-1.32, 0.825), (-1.0, 0.805), (-0.6, 0.765), (0.0, 0.765), (0.5, 0.835), (1.0, 0.935), (1.36, 0.97), (1.75, 0.945), (2.2, 0.90)], 0.10)
        self.xf = Curve([(-2.3, 0.60), (-1.32, 0.76), (0.0, 0.80), (1.3, 0.81), (2.2, 0.80)], 0.12)
        self.w = Curve([(-2.3, 0.93), (-1.8, 0.965), (-1.32, 0.98), (-0.75, 0.95), (0.0, 0.94), (0.6, 0.965), (1.32, 1.005), (1.8, 0.995), (2.2, 0.96)], 0.12)
        self.yw = Curve([(-2.3, 0.50), (-1.75, 0.70), (-1.32, 0.765), (-0.9, 0.72), (-0.3, 0.70), (0.4, 0.76), (1.0, 0.84), (1.32, 0.86), (2.2, 0.82)], 0.12)
        self.up, self.up2 = as_curve(0.45), as_curve(0.35)
        self.lo = Curve([(-2.3, 0.06), (-1.32, 0.05), (-0.6, 0.13), (0.3, 0.16), (1.32, 0.05), (2.2, 0.12)], 0.12)
        self.lo2 = as_curve(0.05)
        self.r_waist = 0.014
        self.drop = as_curve(0.9)
        self.k_top = Curve([(-2.3, 0.022), (-1.9, 0.035), (-1.3, 0.08), (0, 0.10), (1.3, 0.13), (1.9, 0.06), (2.2, 0.025)], 0.1)
        self.k_front, self.k_rear = 0.24, 0.16
        self.nose_x = Curve([(0, -2.31), (0.25, -2.275), (0.6, -2.165), (0.8, -2.045), (1.0, -1.83)], 0.05)
        self.nose_y = Curve([(0.05, 0.05), (0.13, 0.025), (0.20, 0.05), (0.32, 0.035), (0.44, 0.0), (0.8, 0.12)], 0.025)
        self.tail_x = Curve([(0, 2.19), (0.4, 2.18), (0.7, 2.135), (0.9, 2.05), (1.0, 1.98)], 0.06)
        self.tail_y = Curve([(0.05, -0.20), (0.25, -0.10), (0.42, -0.005), (0.58, 0.0), (0.64, -0.03), (0.86, -0.015), (0.97, 0.03)], 0.018)
        # greenhouse
        self.rc = Curve([(-1.6, 0.52), (-1.10, 0.76), (-0.6, 0.985), (-0.3, 1.09), (0.0, 1.142), (0.22, 1.15), (0.6, 1.118), (1.1, 1.025), (1.6, 0.915), (2.2, 0.77)], 0.10)
        self.can_bow = Curve([(-1.0, 0.60), (-0.3, 0.40), (0.2, 0.0), (0.8, -0.15), (2.0, -0.3)], 0.15)
        self.can_crown = as_curve(0.10)
        self.belt = as_curve(0.78)
        self.cb = Curve([(-1.6, 0.60), (-1.0, 0.725), (-0.4, 0.80), (0.1, 0.795), (0.7, 0.70), (1.3, 0.56), (2.2, 0.36)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.46), as_curve(0.45)
        self.k_can = Curve([(-1.0, 0.07), (0, 0.10), (1, 0.10)], 0.1)
        self.k_union = 0.03
        self.side_mods.append(self.blade)
        self.top_mods.append(self.bonnet)
        self.cuts = [
            ("mouth", self.mouth, 0.014, "trim", ("grille", lambda x, y, z: -1.885 - z)),
            ("chin", self.chin, 0.014, "trim", ("grille", lambda x, y, z: -2.02 - z)),
            ("intake", self.intake, 0.012, "trim", ("grille", lambda x, y, z: x - 0.715)),
            ("diffuser", self.diffuser, 0.012, "carbon"),
            ("outlet", self.outlet, 0.010, "trim", ("grille", lambda x, y, z: z - 2.0)),
            ("vent", self.vent, 0.010, "trim", ("grille", lambda x, y, z: y - self.top(x, z) + 0.032)),
        ]
        self.rims = (dict(n=5, kind="y", dish=0.034, spoke=0.034), dict(n=5, kind="y", dish=0.045, spoke=0.034))
        self.cab = {"z": (-0.98, 0.52), "dash": (-0.52, 0.80), "seat_z": -0.02, "seat_x": 0.35, "head": 0.985, "belt": 0.78, "floor": 0.20, "half": 0.70}

    # ---- sculpture
    @staticmethod
    def crease_y(z):
        """The blade: a straight crease rising from behind the front wheel to the rear haunch."""
        return 0.515 + 0.175 * z

    def blade(self, y, z):
        a = step(z, -0.98, -0.30) * (1 - step(z, 0.72, 1.0))
        deep = 0.035 + 0.06 * step(z, -0.2, 0.7)
        t = (self.crease_y(z) - y)
        return -a * deep * (ramp(t / 0.085) - ramp((0.30 + 0.02 * z - y) / 0.11))

    @staticmethod
    def bonnet(x, z):
        """Two creases run from the screen pillars to the nose; the middle sits lower."""
        xc = 0.50 + 0.10 * (z + 1.3)
        a = step(-z, 0.7, 1.05) * (1 - step(-z, 1.95, 2.25))
        return -a * (0.17 * bend(xc - x, 0.010) - 0.17 * bend(xc - 0.14 - x, 0.05))

    _mouth = Outline([(0.40, 0.175), (0.345, 0.36), (0.44, 0.415), (0.80, 0.47), (0.905, 0.44), (0.885, 0.24), (0.82, 0.165)], 0.035)
    _chin = Outline([(-0.32, 0.165), (-0.255, 0.315), (0.255, 0.315), (0.32, 0.165)], 0.03)
    _intake = Outline([(0.36, 0.335), (0.52, 0.565), (0.70, 0.655), (0.90, 0.70), (0.835, 0.50), (0.835, 0.33), (0.78, 0.285), (0.46, 0.27)], 0.035)
    _vent = Outline([(0.20, -1.50), (0.45, -1.36), (0.475, -1.24), (0.235, -1.36)], 0.02)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z + 1.86)

    def chin(self, x, y, z):
        return np.maximum(self._chin(x, y), z + 1.99)

    def intake(self, x, y, z):
        inner = 0.93 - 0.24 * step(z, 0.34, 0.74)
        return smax(self._intake(z, y), inner - x, 0.03)

    def vent(self, x, y, z):
        return np.maximum(np.maximum(self._vent(x, z), 0.6 - y), self.top(x, z) - 0.040 - 0.12 * (z + 1.24) - y)

    _outlet = Outline([(0.73, 0.56), (0.90, 0.60), (0.915, 0.36), (0.80, 0.33)], 0.025)

    def outlet(self, x, y, z):
        return np.maximum(self._outlet(x, y), 1.98 - z)

    @staticmethod
    def diffuser(x, y, z):
        return smax(y - 0.115 - (z - 1.74) * 0.60, x - 0.66 - 0.05 * (z - 1.9), 0.02)

    # ---- surfaces
    _door = Outline([(-0.76, 0.205), (-0.845, 0.40), (-0.845, 0.62), (-0.74, 0.95), (0.42, 0.95), (0.40, 0.62), (0.30, 0.44), (0.24, 0.205)], 0.06)
    _lid = Outline([(-0.55, -1.98), (-0.62, -1.70), (-0.60, -0.6), (0.60, -0.6), (0.62, -1.70), (0.55, -1.98)], 0.08)
    _lamp = Outline([(0.50, -2.115), (0.62, -1.955), (0.80, -1.79), (0.86, -1.60), (0.895, -1.62), (0.925, -1.80), (0.90, -1.93), (0.72, -2.01)], 0.022)
    _cover = Outline([(-0.40, 0.50), (0.40, 0.50), (0.30, 1.62), (-0.30, 1.62)], 0.05)

    def screen(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.03, q + 0.028, self.on_canopy(x, y, z), z + 0.30 - 0.10 * x * x - 0.02)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        low = 0.832 + 0.05 * step(z, -0.3, 0.6) - y
        return smax_all(0.03, 0.050 - q, self.on_canopy(x, y, z), low, z - 0.36 + 0.9 * (y - 0.95))

    def lamp(self, x, y, z):
        return smax(np.maximum(self._lamp(np.abs(x), z), 0.40 - y), 0.030 - self._mouth(np.abs(x), y), 0.02)

    def rear_panel(self, x, y, z):
        ax = np.abs(x)
        low = 0.44 + 0.17 * step(ax, 0.27, 0.40) + 0.05 * step(ax, 0.55, 0.9)  # drops down round the exhausts
        return smax_all(0.03, y - 0.80 + 0.02 * ax, low - y, ax - 0.90, 1.7 - z)

    def detail(self, m):
        extra = []
        ax = lambda f: (lambda x, y, z: f(np.abs(x), y, z))  # noqa: E731
        # glass, black pillars and header (one visor)
        visor = lambda x, y, z: np.minimum(self.screen(x, y, z) - 0.022, self.sidewin(x, y, z) - 0.020)  # noqa: E731
        front_pillar = lambda x, y, z: smax_all(0.02, np.abs(self.pillar(x, y, z)) - 0.05 * (1 - step(z, -0.55, -0.17)), self.on_canopy(x, y, z) + 0.004, z + 0.17)  # noqa: E731
        P.region(m, lambda x, y, z: smin(visor(x, y, z), front_pillar(x, y, z), 0.01), "trim")
        P.region(m, self.screen, "glass", only=("trim",), where=lambda x, y, z: self.on_canopy(x, y, z) < 0)
        P.region(m, self.sidewin, "glass", only=("trim",), where=lambda x, y, z: self.on_canopy(x, y, z) < 0)
        # engine cover: sunken black panel with louvres
        cov = lambda x, y, z: np.maximum(self._cover(x, z), 0.8 - y)  # noqa: E731
        sel = P.region(m, cov, "carbon")
        P.lift(m, sel, 0.028, "trim", "carbon")
        # lamps
        src = m.copy()
        sel = P.region(m, self.lamp, "lamp", only=("paint",))
        cover = P.lift(m, sel, 0.0, "trim", "trim", push=(-0.01, -0.050, 0.045))
        cover.col[:, 3] = 0.10
        cover.v -= cover.n * 0.0008
        extra.append(cover)
        src = src.select((np.abs(P.mid(src)[:, 2] + 1.85) < 0.40) & (P.mid(src)[:, 0] > 0.40) & (src.mat == "paint"))
        up = lambda x, y, z: 0.42 - y  # noqa: E731
        extra.append(P.strip(m, self.lamp, -0.021, -0.008, 0.006, "light_drl",
                             where=lambda x, y, z: np.maximum(up(x, y, z), np.minimum((x - 0.50) * 0.90 - (z + 2.115) + 0.012, np.maximum(0.845 - x, 0.60 - y))), src=src))
        for k, (px, pz) in enumerate(((0.690, -1.960), (0.755, -1.905), (0.820, -1.850))):
            extra.append(P.led((px, self.surface_y(px, pz) - 0.036, pz + 0.004), (0.027, 0.010), look=(0.25, 0.25, -1), roll=-14))
        # rear panel and light bar
        srcr = m.copy()
        srcr = srcr.select((P.mid(srcr)[:, 2] > 1.7) & (P.mid(srcr)[:, 1] > 0.5) & (srcr.mat == "paint"))
        sel = P.region(m, self.rear_panel, "grille")
        P.lift(m, sel, 0.0, "grille", "trim", push=(0, 0, -0.045))
        bar = lambda x, y, z: self.rear_panel(x, y, z)  # noqa: E731
        extra.append(P.strip(m, bar, -0.034, -0.014, 0.010, "light_tail", where=lambda x, y, z: np.maximum(0.665 + 0.09 * step(0.72 - x, 0, 0.02) - y, 1.75 - z), src=srcr))
        # rear bumper: the lower half is carbon
        P.region(m, lambda x, y, z: smax_all(0.02, y - 0.30 - 0.05 * step(x, 0.3, 0.7), 1.80 - z), "carbon")
        # lower body in carbon
        sill = lambda x, y, z: y - 0.185 - 0.02 * step(np.abs(z), 0.6, 2.0)  # noqa: E731
        P.region(m, sill, "carbon")
        # shut lines
        side = lambda x, y, z: self._door(z, y)  # noqa: E731
        P.gap(m, side, where=lambda x, y, z: 0.45 - x)
        P.gap(m, lambda x, y, z: self._lid(x, z), where=lambda x, y, z: np.maximum(0.45 - y, z + 0.9))
        P.gap(m, lambda x, y, z: z + 1.80 - (y - 0.60) * 0.30, where=lambda x, y, z: smax(0.80 - x, np.abs(y - 0.60) - 0.075, 0.01))
        P.gap(m, lambda x, y, z: np.hypot(z - 1.02, y - 0.905) - 0.062, where=lambda x, y, z: 0.6 - x)
        return extra

    def parts(self):
        out = []
        # splitter and side skirts follow the plan of the body
        front = self.plan(0.135, -64, 64, 37, centre=-1.2, grow=0.035)
        back = [(x * 0.86, z + 0.30) for x, z in front[::-1]]
        out.append(P.plate(front + back, "y", 0.105, 0.016, "carbon"))
        for s in (-1, 1):
            zs = np.linspace(-0.86, 0.86, 15)
            xs = [self.surface_x(0.15, z) for z in zs]
            o = [(s * (x + 0.030 + 0.02 * step(z, -0.8, 0.8)), z) for x, z in zip(xs, zs)] + [(s * 0.60, 0.86), (s * 0.60, -0.86)]
            out.append(P.plate(o, "y", 0.122, 0.020, "carbon"))
            out.append(box((s * 0.375, 0.27, -1.98), (0.012, 0.10, 0.10), "trim"))
        # vanes in the mouths
        for s in (-1, 1):
            for k, yy in enumerate((0.235, 0.315)):
                a = [(s * 0.40, yy, -1.95), (s * 0.88, yy + 0.045, -1.90)]
                out.append(P.tube([a[0], a[1]], 0.011, "carbon", seg=4))
        # engine cover louvres
        for i in range(6):
            z = 0.68 + i * 0.155
            w = 0.375 - 0.088 * (z - 0.5)
            y = self.surface_y(0, z)
            out.append(P.wing(2 * w, y - 0.004, z - 0.05, 0.125, angle=-15 + 1.0 * i, thick=0.09, camber=0.0, mat="carbon", k=5))
        # diffuser fins, exhausts
        for x in (-0.48, -0.24, 0.0, 0.24, 0.48):
            out.append(P.plate([(1.78, 0.112), (2.04, 0.135), (2.125, 0.20), (2.13, 0.33), (1.82, 0.14)], "x", x, 0.012, "carbon"))
        for s in (-1, 1):
            out.append(P.exhaust_tip(s * 0.115, 0.535, 2.20, 0.066, 0.14, seg=20))
            m = P.mirror((0.975, 0.915, -0.56), (0.112, 0.050, 0.065), arm_to=(0.80, 0.80, -0.60))
            out.append(m if s > 0 else m.mirrored())
        # deck lip
        out.append(P.wing(1.60, 0.918, 2.045, 0.15, angle=-12, thick=0.07, camber=-0.03, sweep=-0.075, droop=0.012, k=11))
        return out

    def upgrades(self):
        w3 = P.wing(1.66, 1.13, 1.90, 0.27, angle=-9, thick=0.11, sweep=-0.02, k=9)
        for s in (-1, 1):
            w3.add(P.plate([(1.93, 0.92), (2.06, 0.93), (2.10, 1.13), (1.97, 1.13)], "x", s * 0.52, 0.014, "carbon"))
            w3.add(P.plate([(1.86, 1.07), (2.20, 1.10), (2.21, 1.20), (1.88, 1.17)], "x", s * 0.83, 0.010, "carbon"))
        w5 = Mesh()
        front = self.plan(0.135, -66, 66, 33, centre=-1.2, grow=0.085)
        w5.add(P.plate(front + [(x * 0.86, z + 0.30) for x, z in front[::-1]], "y", 0.085, 0.012, "carbon"))
        for s in (-1, 1):
            w5.add(P.wing(0.26, 0.40, -2.02, 0.12, angle=-18, thick=0.10, k=3).moved((s * 0.93, 0, 0.12)))
        return [("Up_Aero3", w3), ("Up_Aero5", w5)]

    def points(self):
        lx, lz = 0.75, -1.90
        return [("Exhaust_0", (-0.115, 0.535, 2.20)), ("Exhaust_1", (0.115, 0.535, 2.20)), ("Nitro_0", (-0.115, 0.535, 2.20)), ("Nitro_1", (0.115, 0.535, 2.20)),
                ("Headlight_L", (-lx, 0.62, lz)), ("Headlight_R", (lx, 0.62, lz)), ("Taillight_L", (-0.78, 0.80, 2.12)), ("Taillight_R", (0.78, 0.80, 2.12)),
                ("Hood_Cam", (0, 0.98, -1.05)), ("Driver_Cam", (-0.35, 0.98, -0.12))]


CAR = Falcata
