"""Halden GT: grand tourer. Very long bonnet, cabin far back, a closed nose over one low full-width slot with a
floating blade in body colour, slim level lamps of two stacked lines, gills behind the front wheels, full rear
hips and a tapering tail."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, smax, smax_all, smin, step


class Halden(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.80
        self.wheel_r, self.wheel_w = (0.355, 0.36), (0.26, 0.30)
        self.wheel_x = (0.79, 0.80)
        self.arch_r, self.arch_in = (0.393, 0.398), (0.51, 0.48)
        self.rim_r, self.disc_r = (0.262, 0.266), (0.19, 0.18)
        self.rims = (dict(n=10, kind="twin", dish=0.026, spoke=0.020, open=0.026), dict(n=10, kind="twin", dish=0.044, spoke=0.020, open=0.026))
        self.clear = 0.13
        self.hc = Curve([(-2.45, 0.60), (-2.1, 0.735), (-1.7, 0.835), (-1.4, 0.875), (-0.9, 0.915), (-0.35, 0.94), (0.8, 0.94), (1.5, 0.925), (2.0, 0.895), (2.35, 0.88)], 0.11)
        self.hf = Curve([(-2.45, 0.60), (-2.1, 0.77), (-1.75, 0.885), (-1.4, 0.925), (-0.9, 0.90), (-0.1, 0.865), (0.55, 0.90), (1.15, 0.985), (1.45, 0.99), (1.9, 0.935), (2.35, 0.86)], 0.12)
        self.xf = Curve([(-2.45, 0.58), (-1.40, 0.74), (0.0, 0.76), (1.40, 0.79), (2.35, 0.70)], 0.12)
        self.w = Curve([(-2.45, 0.86), (-1.9, 0.925), (-1.40, 0.945), (-0.6, 0.905), (0.1, 0.89), (0.7, 0.925), (1.40, 0.99), (1.9, 0.945), (2.35, 0.85)], 0.14)
        self.yw = Curve([(-2.45, 0.60), (-1.40, 0.76), (-0.3, 0.74), (0.6, 0.79), (1.40, 0.86), (2.35, 0.80)], 0.14)
        self.up, self.up2 = as_curve(0.20), as_curve(0.42)
        self.lo, self.lo2 = Curve([(-2.4, 0.05), (-1.4, 0.05), (0.0, 0.11), (1.4, 0.07), (2.35, 0.14)], 0.12), as_curve(0.09)
        self.r_waist = 0.045
        self.k_top = Curve([(-2.45, 0.07), (-1.9, 0.12), (-1.3, 0.16), (0, 0.13), (1.4, 0.19), (2.0, 0.12), (2.35, 0.05)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.30, 0.26, 0.08
        self.nose_x = Curve([(0, -2.43), (0.3, -2.405), (0.6, -2.30), (0.8, -2.16), (1.0, -1.93)], 0.07)
        self.nose_y = Curve([(0.05, 0.12), (0.18, 0.05), (0.32, 0.012), (0.46, 0.0), (0.60, 0.03), (0.8, 0.14)], 0.05)
        self.tail_x = Curve([(0, 2.31), (0.4, 2.29), (0.65, 2.23), (0.85, 2.11), (1.0, 1.98)], 0.07)
        self.tail_y = Curve([(0.05, -0.24), (0.2, -0.11), (0.38, -0.01), (0.55, 0.0), (0.72, -0.02), (0.86, 0.01), (0.95, 0.03)], 0.035)
        self.rc = Curve([(-0.95, 0.70), (-0.45, 0.94), (-0.05, 1.15), (0.18, 1.235), (0.42, 1.28), (0.70, 1.285), (1.0, 1.245), (1.4, 1.135), (1.8, 0.995), (2.2, 0.83)], 0.10)
        self.can_bow = Curve([(-0.5, 0.48), (0.1, 0.34), (0.5, 0.0), (1.1, -0.16), (2.0, -0.35)], 0.12)
        self.can_crown = as_curve(0.10)
        self.belt = as_curve(0.89)
        self.cb = Curve([(-0.9, 0.66), (-0.25, 0.745), (0.35, 0.765), (0.9, 0.715), (1.4, 0.60), (2.0, 0.43)], 0.13)
        self.tumble, self.tumble2 = as_curve(0.44), as_curve(0.45)
        self.k_can = Curve([(-0.4, 0.06), (0.4, 0.10), (1.4, 0.12)], 0.1)
        self.k_union = 0.040
        self.can_z = (-0.90, 2.05)
        self.top_mods.append(self.bonnet)
        self.side_mods.append(self.flank)
        self.cuts = [
            ("mouth", self.mouth, 0.020, "trim", ("grille", lambda x, y, z: -self.front(x, y) + z - 0.075)),
            ("gill", self.gill, 0.010, "trim"),
            ("vent", self.vent, 0.009, "trim", ("grille", lambda x, y, z: y - self.top(x, z) + 0.026)),
        ]
        self.cab = {"z": (-0.35, 1.45), "dash": (0.08, 0.905), "seat_z": 0.58, "seat_x": 0.35, "head": 1.11, "belt": 0.90, "floor": 0.25, "half": 0.67}

    # ---- sculpture
    @staticmethod
    def bonnet(x, z):
        """A raised centre that narrows towards the nose, edged by two soft creases."""
        a = step(-z, 0.35, 0.75) * (1 - step(-z, 2.0, 2.35))
        e = 0.30 + 0.09 * (z + 1.4)
        return 0.018 * a * step(e - x, -0.02, 0.05)

    @staticmethod
    def flank(y, z):
        a = step(z, -0.98, -0.45) * (1 - step(z, 0.45, 1.0))
        t = (0.60 + 0.06 * z) - y
        return -0.040 * a * (step(t, 0.0, 0.075) - step(t, 0.10, 0.34))

    _mouth = Outline([(-0.74, 0.225), (-0.80, 0.30), (-0.70, 0.385), (-0.30, 0.420), (0.30, 0.420), (0.70, 0.385), (0.80, 0.30), (0.74, 0.225)], 0.045)
    _gill = Outline([(-0.945, 0.46), (-0.895, 0.765), (-0.80, 0.775), (-0.835, 0.47)], 0.03)
    _vent = Outline([(0.40, -1.36), (0.46, -1.36), (0.50, -0.86), (0.455, -0.86)], 0.015)
    _lamp = Outline([(0.455, 0.560), (0.485, 0.602), (0.70, 0.628), (0.93, 0.668), (0.95, 0.622), (0.72, 0.572)], 0.014)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z - self.front(x, y) - 0.095)

    def gill(self, x, y, z):
        return np.maximum(self._gill(z, y), self.side(y, z) - 0.035 - 0.5 * (z + 0.80) * -1 * 0.3 - x)

    def vent(self, x, y, z):
        return np.maximum(np.maximum(self._vent(x, z), 0.6 - y), self.top(x, z) - 0.030 - y)

    # ---- surfaces
    def screen(self, x, y, z):
        return smax_all(0.035, self.pillar(x, y, z) + 0.022, self.on_canopy(x, y, z) + 0.006, z - 0.19 - 0.14 * x * x)

    def back(self, x, y, z):
        return smax_all(0.06, self.pillar(x, y, z) + 0.060, self.on_canopy(x, y, z) + 0.018, 0.98 - z, z - 1.80)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.05, 0.034 - q, self.on_canopy(x, y, z), 0.925 + 0.03 * step(z, 0.3, 1.2) - y, z - 1.22 + 0.4 * (y - 0.95))

    def lamp(self, x, y, z):
        return np.maximum(self._lamp(np.abs(x), y), z + 1.62)

    def tail_lamp(self, x, y, z):
        return smax_all(0.035, np.abs(y - 0.735 - 0.05 * (np.abs(x) - 0.6)) - 0.036, np.abs(x) - 0.845, 0.36 - np.abs(x), 1.7 - z)

    def detail(self, m):
        extra = []
        P.glaze(self, m, [self.screen, self.back, self.sidewin], band=0.016)
        P.region(m, lambda x, y, z: np.maximum(np.abs(z - 0.80 - 0.15 * (y - 0.9)) - 0.022, self.sidewin(x, y, z) - 0.012), "trim", only=("glass",))
        src = P.patch(m, lambda x, y, z: (z < -1.5) & (y > 0.5) & (y < 0.72) & (x > 0.42))
        extra.append(P.pod(m, self.lamp, (-0.006, -0.010, 0.048)))
        mid = lambda x: 0.5835 + 0.225 * np.maximum(x - 0.47, 0) - 0.055 * np.maximum(x - 0.47, 0)  # noqa: E731
        for off, thick, first in ((0.013, 0.0050, 0.50), (-0.013, 0.0038, 0.60)):
            line = lambda x, y, z, off=off, thick=thick, first=first: smax_all(0.003, np.abs(y - mid(x) - off) - thick, first - x, x - 0.925)  # noqa: E731
            extra.append(P.strip(m, line, -0.5, 0.0, 0.010, "light_drl", src=src))
        for x in (0.70, 0.79):
            extra.append(P.led((x, float(mid(np.float64(x))), self.surface_z(x, float(mid(np.float64(x)))) + 0.034), (0.030, 0.009), look=(0.20, 0.05, -1), roll=9))
        src = P.patch(m, lambda x, y, z: (z > 1.6) & (y > 0.6) & (y < 0.85))
        extra.append(P.pod(m, self.tail_lamp, (0, 0, -0.030), clear=0.2))
        extra.append(P.strip(m, self.tail_lamp, -0.020, -0.007, 0.006, "light_tail", src=src))
        extra.append(P.strip(m, self.tail_lamp, -0.5, -0.0315, 0.006, "light_tail", src=src))
        P.region(m, lambda x, y, z: smax_all(0.05, y - 0.315 - 0.04 * np.cos(x * 3), 1.95 - z, x - 0.74), "trim")
        P.region(m, lambda x, y, z: y - 0.185, "trim")
        P.shut_lines(self, m, Outline([(-0.40, 0.23), (-0.50, 0.45), (-0.50, 0.78), (-0.38, 1.15), (0.84, 1.15), (0.84, 0.80), (0.80, 0.50), (0.68, 0.23)], 0.09),
                     Outline([(-0.46, -2.10), (-0.62, -1.75), (-0.66, -0.20), (0.66, -0.20), (0.62, -1.75), (0.46, -2.10)], 0.12), Outline([(-0.40, 1.86), (-0.50, 2.6), (0.50, 2.6), (0.40, 1.86)], 0.06),
                     hood_z=-0.26, hood_y=0.55, boot_y=0.80, fuel=(1.42, 0.905))
        return extra

    def parts(self):
        z = lambda x, y: float(self.front(np.float64(abs(x)), np.float64(y)))  # noqa: E731
        out = [P.splitter(self, 0.125, spread=52, grow=0.020, centre=-1.1, mat="trim", n=27), P.skirt(self, 0.140, -0.93, 0.93, out=0.020, mat="trim")]
        # the blade: a slim wing in body colour right across the slot, with a bright leading edge
        xs = np.linspace(-0.755, 0.755, 13)
        ring = []
        for x in xs:
            h, zz = 0.024 * (1 - 0.45 * abs(x / 0.755) ** 2), z(x, 0.315) + 0.006
            yy = 0.318 + 0.012 * abs(x / 0.755) ** 2
            ring.append([(x, yy - h * 0.5, zz + 0.012), (x, yy, zz), (x, yy + h * 0.6, zz + 0.012), (x, yy + h * 0.5, zz + 0.085), (x, yy - h * 0.5, zz + 0.085)])
        out.append(P.orient_out(P.loft(ring, "paint", smooth=50)))
        out.append(P.tube([(x, 0.318 + 0.012 * abs(x / 0.755) ** 2, z(x, 0.315) + 0.004) for x in xs], 0.0045, "chrome", seg=5))
        for y0 in (0.55, 0.62, 0.69):  # strakes in the gills
            out.append(P.pair(P.tube([(self.surface_x(y0, -0.93 + 0.02) - 0.006, y0 - 0.010, -0.915), (self.surface_x(y0, -0.80) - 0.004, y0 + 0.006, -0.795)], 0.007, "chrome", seg=5)))
        out.append(P.pair(P.exhaust_tip(0.50, 0.255, 2.215, 0.052, 0.13, seg=20)))
        out.append(P.pair(P.mirror((0.965, 0.985, -0.18), (0.098, 0.062, 0.064), arm_to=(0.80, 0.905, -0.20))))
        out.append(P.handle(self, 0.745, 0.56, 0.72, "chrome"))
        for x in (-0.24, 0.0, 0.24):
            out.append(P.plate([(1.98, 0.13), (2.17, 0.155), (2.225, 0.275), (2.05, 0.20)], "x", x, 0.012, "trim"))
        return out

    def upgrades(self):
        return [("Up_Aero3", P.wing(1.36, 0.945, 2.10, 0.20, angle=-18, thick=0.07, sweep=-0.10, droop=0.030, mat="trim", k=11)),
                ("Up_Aero5", P.splitter(self, 0.108, spread=54, grow=0.075, centre=-1.1, thick=0.012, mat="trim", n=27)),
                ("Up_Engine3", P.pair(P.exhaust_tip(0.375, 0.255, 2.235, 0.052, 0.13, seg=20)))]

    def points(self):
        out = [(f"{n}_{i}", (s * 0.50, 0.255, 2.22)) for n in ("Exhaust", "Nitro") for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.72, 0.62, -2.2)), ("Headlight_R", (0.72, 0.62, -2.2)), ("Taillight_L", (-0.62, 0.74, 2.24)), ("Taillight_R", (0.62, 0.74, 2.24)),
                      ("Hood_Cam", (0, 1.08, -0.65)), ("Driver_Cam", (-0.35, 1.07, 0.48))]


CAR = Halden
