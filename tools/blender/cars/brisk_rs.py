"""Brisk RS: three-door hot hatch. Short bonnet, tall glasshouse, black roof with a spoiler, boxy flared
arches, a wide grinning lower grille,
slim lamps with two nostrils between them, and glass that wraps right round to the hatch."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, smax, smax_all, smin, step


class Brisk(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.62
        self.wheel_r, self.wheel_w = (0.335, 0.335), (0.24, 0.24)
        self.wheel_x = (0.80, 0.80)
        self.arch_r, self.arch_in = (0.375, 0.375), (0.53, 0.53)
        self.rim_r, self.disc_r = (0.243, 0.243), (0.175, 0.16)
        self.rims = (dict(n=8, kind="twin", dish=0.026, spoke=0.021, open=0.034),) * 2
        self.clear = 0.145
        self.hc = Curve([(-2.15, 0.735), (-1.85, 0.835), (-1.4, 0.905), (-1.0, 0.965), (-0.6, 0.985), (0.5, 0.97), (1.4, 0.98), (2.05, 0.985)], 0.09)
        self.hf = Curve([(-2.15, 0.745), (-1.85, 0.855), (-1.31, 0.935), (-0.8, 0.945), (0.0, 0.935), (0.8, 0.965), (1.31, 1.0), (1.7, 1.0), (2.05, 0.985)], 0.10)
        self.xf = Curve([(-2.15, 0.72), (-1.31, 0.76), (0.0, 0.79), (1.31, 0.80), (2.05, 0.76)], 0.12)
        self.w = Curve([(-2.15, 0.90), (-1.7, 0.925), (-1.31, 0.93), (-0.6, 0.912), (0.1, 0.905), (0.8, 0.915), (1.31, 0.935), (1.7, 0.92), (2.05, 0.885)], 0.12)
        self.yw = Curve([(-2.15, 0.74), (-1.31, 0.80), (0.0, 0.825), (1.31, 0.87), (2.05, 0.88)], 0.12)
        self.up, self.up2 = as_curve(0.42), as_curve(0.35)
        self.lo, self.lo2 = as_curve(0.035), as_curve(0.05)
        self.r_waist = 0.012
        self.k_top = Curve([(-2.15, 0.04), (-1.7, 0.06), (-1.2, 0.09), (0, 0.08), (1.3, 0.09), (2.05, 0.05)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.22, 0.24, 0.06
        self.nose_x = Curve([(0, -2.13), (0.35, -2.105), (0.65, -2.03), (0.85, -1.92), (1.0, -1.76)], 0.05)
        self.nose_y = Curve([(0.05, 0.07), (0.18, 0.02), (0.30, 0.0), (0.52, 0.01), (0.60, -0.005), (0.72, 0.015), (0.85, 0.10), (1.0, 0.22)], 0.022)
        self.tail_x = Curve([(0, 2.02), (0.4, 2.01), (0.7, 1.965), (0.88, 1.88), (1.0, 1.78)], 0.06)
        self.tail_y = Curve([(0.05, -0.16), (0.2, -0.05), (0.38, 0.0), (0.56, -0.005), (0.62, -0.045), (0.85, -0.055), (1.0, -0.085)], 0.018)
        # glasshouse: upright, long roof, steep tail
        self.rc = Curve([(-1.4, 0.72), (-1.02, 0.935), (-0.65, 1.165), (-0.35, 1.325), (-0.1, 1.392), (0.2, 1.42), (0.7, 1.415), (1.15, 1.385), (1.42, 1.345), (1.60, 1.235), (1.80, 1.04), (2.0, 0.83)], 0.055)
        self.can_bow = Curve([(-1.0, 0.36), (-0.3, 0.26), (0.2, 0.0), (1.2, 0.0), (1.6, -0.16), (2.0, -0.22)], 0.12)
        self.can_crown = as_curve(0.06)
        self.belt = as_curve(0.93)
        self.cb = Curve([(-1.3, 0.70), (-0.8, 0.775), (-0.2, 0.815), (0.5, 0.82), (1.1, 0.795), (1.6, 0.735), (2.0, 0.66)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.26), as_curve(0.20)
        self.k_can = Curve([(-0.9, 0.06), (0.2, 0.10), (1.3, 0.09), (1.8, 0.07)], 0.1)
        self.k_union = 0.022
        self.can_z = (-1.35, 1.885)
        self.top_mods.append(self.ribs)
        self.side_mods += [self.flares, self.flank]
        self.cuts = [
            ("mouth", self.mouth, 0.014, "trim", ("grille", lambda x, y, z: -1.965 - z)),
            ("cheek", self.cheek, 0.012, "trim"),
            ("vent", self.vent, 0.009, "trim", ("grille", lambda x, y, z: y - self.top(x, z) + 0.030)),
        ]
        self.cab = {"z": (-0.92, 1.50), "dash": (-0.45, 0.98), "seat_z": 0.05, "seat_x": 0.36, "head": 1.20, "belt": 0.94, "floor": 0.28, "half": 0.70}

    # ---- sculpture
    def flares(self, y, z):
        """Boxy arch flares: a flat-topped lip that steps out of the body."""
        out = 0.0
        for i in (0, 1):
            d = np.hypot(z - self.axle[i], y - self.wheel_r[i]) - self.arch_r[i]
            out = out + 0.030 * (1 - step(d, 0.045, 0.085))
        return out

    @staticmethod
    def flank(y, z):
        """A rising lower crease and a hollow under the door line."""
        a = step(z, -0.95, -0.5) * (1 - step(z, 0.55, 0.95))
        t = (0.47 + 0.10 * z) - y
        return -0.032 * a * (step(t, 0.0, 0.05) - step(t, 0.08, 0.26))

    @staticmethod
    def ribs(x, z):
        a = step(-z, 0.85, 1.15) * (1 - step(-z, 1.8, 2.1))
        xc = 0.44 + 0.10 * (z + 1.4)
        return 0.018 * a * (step(x, xc - 0.03, xc + 0.03) - step(x, xc + 0.05, xc + 0.30))

    _mouth = Outline([(-0.60, 0.225), (-0.70, 0.36), (-0.58, 0.485), (0.58, 0.485), (0.70, 0.36), (0.60, 0.225)], 0.035)
    _cheek = Outline([(0.735, 0.235), (0.785, 0.40), (0.77, 0.50), (0.845, 0.50), (0.855, 0.25)], 0.022)
    _vent = Outline([(0.20, -1.36), (0.40, -1.30), (0.40, -1.21), (0.20, -1.27)], 0.018)
    _lamp = Outline([(0.36, 0.655), (0.40, 0.715), (0.70, 0.765), (0.93, 0.80), (0.95, 0.70), (0.72, 0.625), (0.70, 0.655)], 0.014)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z + 1.94)

    def cheek(self, x, y, z):
        return np.maximum(self._cheek(x, y), z + 1.82)

    def vent(self, x, y, z):
        return np.maximum(np.maximum(self._vent(x, z), 0.6 - y), self.top(x, z) - 0.038 - 0.12 * (z + 1.21) - y)

    # ---- surfaces
    def screen(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.03, q + 0.020, self.on_canopy(x, y, z) + 0.004, z + 0.36 - 0.10 * x * x)

    def back(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.05, q + 0.045, 1.035 - y, 1.50 + 0.05 * x * x - z)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.03, 0.030 - q, self.on_canopy(x, y, z), 0.972 + 0.030 * step(z, 0.0, 1.0) - y, z - 1.08 - 0.45 * (1.33 - y))

    def lamp(self, x, y, z):
        return np.maximum(self._lamp(np.abs(x), y), z + 1.45)

    def tail_lamp(self, x, y, z):
        """Stepped hook at the corner: a bar over the hatch edge that drops down the quarter."""
        ax = np.abs(x)
        bar = smax(np.abs(y - 0.835 - 0.03 * (ax - 0.7)) - 0.042, 0.40 - ax, 0.015)
        drop = smax(np.abs(y - 0.775) - 0.105, 0.70 - ax, 0.015)
        return np.maximum(smin(bar, drop, 0.01), 1.60 - z)

    def detail(self, m):
        extra = []
        # black roof first: from the screen to the spoiler, over the pillars
        P.region(m, lambda x, y, z: smax_all(0.01, self.pillar(x, y, z) - 0.022, self.on_canopy(x, y, z) + 0.004, 1.02 - y), "paint2")
        # the glasshouse wraps round to the hatch: gloss black where a thick body-colour pillar would be
        P.region(m, lambda x, y, z: smax_all(0.02, self.on_canopy(x, y, z) + 0.012, 0.955 + 0.030 * step(z, 0.0, 1.0) - y, 0.9 - z), "paint2")
        P.region(m, lambda x, y, z: np.minimum(np.minimum(self.screen(x, y, z), self.back(x, y, z)), self.sidewin(x, y, z)) - 0.020, "trim", only=("paint", "paint2"))
        for p in (self.screen, self.back, self.sidewin):
            P.region(m, p, "glass", only=("trim",), where=lambda x, y, z: self.canopy(x, y, z) < self.lower(x, y, z) + 0.02)
        P.region(m, lambda x, y, z: np.maximum(np.abs(z - 0.40) - 0.034, self.sidewin(x, y, z) - 0.02), "trim", only=("glass",))
        # front lamps
        src = P.patch(m, lambda x, y, z: (z < -1.4) & (y > 0.55) & (y < 0.90) & (x > 0.3))
        cover = P.pod(m, self.lamp, (-0.008, -0.006, 0.055))
        extra.append(cover)
        extra.append(P.strip(m, self.lamp, -0.019, -0.007, 0.006, "light_drl", where=lambda x, y, z: 0.690 - y + 0.10 * np.maximum(x - 0.5, 0), src=src))
        for x in (0.555, 0.655, 0.755):
            y = 0.690 + 0.10 * (x - 0.555)
            extra.append(P.led((x, y, self.surface_z(x, y) + 0.034), (0.034, 0.016), look=(0.22, 0.04, -1), roll=6))
        # two slim nostrils
        P.region(m, lambda x, y, z: smax_all(0.012, np.abs(y - 0.662 - 0.10 * (x - 0.2)) - 0.017, np.abs(x - 0.185) - 0.105, z + 1.8), "trim")
        # tail lamps
        src = P.patch(m, lambda x, y, z: (z > 1.5) & (y > 0.6) & (y < 0.95) & (x > 0.3))
        extra.append(P.pod(m, self.tail_lamp, (-0.010, 0, -0.030), clear=0.18))
        extra.append(P.strip(m, self.tail_lamp, -0.030, -0.009, 0.008, "light_tail", src=src))
        # rear valance, sills and flares in black
        P.region(m, lambda x, y, z: smax_all(0.03, y - 0.40, 1.75 - z, x - 0.66), "trim")
        P.region(m, lambda x, y, z: y - 0.215, "trim")

        def lip(x, y, z):
            d = np.minimum(np.hypot(z - self.axle[0], y - self.wheel_r[0]), np.hypot(z - self.axle[1], y - self.wheel_r[1])) - self.arch_r[0]
            return np.maximum(d - 0.043, 0.6 - x)
        P.region(m, lip, "trim")
        # number plate recess on the hatch and shut lines
        sel = P.region(m, lambda x, y, z: smax_all(0.02, np.abs(y - 0.665) - 0.065, x - 0.27, 1.7 - z), "trim")
        P.lift(m, sel, 0.0, "trim", "trim", push=(0, 0, -0.022))
        door = Outline([(-0.66, 0.25), (-0.74, 0.50), (-0.74, 0.85), (-0.62, 1.2), (0.44, 1.2), (0.45, 0.80), (0.42, 0.50), (0.36, 0.25)], 0.07)
        hood = Outline([(-0.66, -1.93), (-0.72, -1.55), (-0.76, -0.88), (0.76, -0.88), (0.72, -1.55), (0.66, -1.93)], 0.07)
        hatch = Outline([(-0.60, 0.53), (-0.67, 0.72), (-0.70, 1.5), (0.70, 1.5), (0.67, 0.72), (0.60, 0.53)], 0.05)
        P.gap(m, lambda x, y, z: door(z, y), where=lambda x, y, z: 0.45 - x)
        P.gap(m, lambda x, y, z: hood(x, z), where=lambda x, y, z: np.maximum(0.70 - y, z + 0.90))
        P.gap(m, lambda x, y, z: hatch(x, y), where=lambda x, y, z: np.maximum(1.60 - z, y - 1.0))
        P.gap(m, lambda x, y, z: y - 0.60, where=lambda x, y, z: smax(0.78 - x, np.abs(z + 1.80) - 0.16, 0.01))
        P.gap(m, lambda x, y, z: y - 0.58, where=lambda x, y, z: smax(0.78 - x, np.abs(z - 1.80) - 0.18, 0.01))
        P.gap(m, lambda x, y, z: np.hypot(z - 1.30, y - 0.865) - 0.062, where=lambda x, y, z: 0.6 - x)
        return extra

    def parts(self):
        out = [P.splitter(self, 0.135, spread=56, grow=0.028, centre=-0.95, mat="trim", n=29), P.skirt(self, 0.160, -0.88, 0.88, mat="trim")]
        # roof spoiler
        w = P.wing(1.18, 1.375, 1.36, 0.36, angle=3, thick=0.085, camber=0.02, sweep=-0.10, droop=0.045, mat="paint2", k=11)
        out.append(w)
        for s in (-1, 1):
            out.append(P.exhaust_tip(s * 0.40, 0.285, 2.03, 0.050, 0.13, seg=18))
            mm = P.mirror((0.985, 1.045, -0.60), (0.100, 0.066, 0.065), arm_to=(0.83, 0.965, -0.62))
            mm.mat[mm.mat == "paint"] = "paint2"
            out.append(mm if s > 0 else mm.mirrored())
            out.append(P.tube([(s * (self.surface_x(0.80, z) + 0.008), 0.80, z) for z in np.linspace(0.16, 0.31, 4)], 0.011, "trim", seg=5))
        for yy in (0.30, 0.375):
            z = float(self.front(np.float64(0.3), np.float64(yy)))
            out.append(P.tube([(x, yy, float(self.front(np.float64(abs(x)), np.float64(yy))) + 0.035) for x in np.linspace(-0.62, 0.62, 9)], 0.008, "trim", seg=4))
        for x in (-0.22, 0.0, 0.22):
            out.append(P.plate([(1.72, 0.14), (1.92, 0.165), (1.975, 0.31), (1.80, 0.24)], "x", x, 0.012, "trim"))
        return out

    def upgrades(self):
        w3 = P.rear_wing(1.24, 1.50, 1.42, 0.24, 0.40, 1.375, angle=-8, mat="trim")
        w5 = P.splitter(self, 0.110, spread=58, grow=0.080, centre=-0.95, thick=0.012, mat="trim", n=29)
        return [("Up_Aero3", w3), ("Up_Aero5", w5)]

    def points(self):
        out = [(f"{n}_{i}", (s * 0.40, 0.285, 2.04)) for n in ("Exhaust", "Nitro") for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.66, 0.70, -2.0)), ("Headlight_R", (0.66, 0.70, -2.0)), ("Taillight_L", (-0.72, 0.80, 1.93)), ("Taillight_R", (0.72, 0.80, 1.93)),
                      ("Hood_Cam", (0, 1.14, -1.05)), ("Driver_Cam", (-0.36, 1.16, -0.05))]


CAR = Brisk
