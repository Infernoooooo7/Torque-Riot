"""Roadhammer 440: muscle coupe. Long flat bonnet with a power bulge and a face like a double-headed hammer: two
square lamp blocks joined by one thin slot across a closed nose; the same sign behind. Fastback, short deck, wide hips."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, smax, smax_all, smin, step


class Roadhammer(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.76
        self.wheel_r, self.wheel_w = (0.355, 0.36), (0.275, 0.315)
        self.wheel_x = (0.795, 0.80)
        self.arch_r, self.arch_in = (0.40, 0.405), (0.50, 0.47)
        self.rim_r, self.disc_r = (0.258, 0.262), (0.185, 0.18)
        self.rims = (dict(n=5, kind="dish", dish=0.022, spoke=0.042), dict(n=5, kind="dish", dish=0.045, spoke=0.042))
        self.clear = 0.135
        self.hc = Curve([(-2.4, 0.80), (-2.0, 0.865), (-1.4, 0.925), (-0.8, 0.965), (-0.4, 0.985), (0.6, 1.0), (1.5, 1.005), (2.0, 0.985), (2.4, 0.985)], 0.09)
        self.hf = Curve([(-2.4, 0.815), (-2.0, 0.885), (-1.38, 0.935), (-0.8, 0.925), (0.0, 0.92), (0.6, 0.955), (1.2, 1.015), (1.6, 1.015), (2.1, 0.985), (2.4, 0.965)], 0.10)
        self.xf = Curve([(-2.4, 0.78), (-1.38, 0.80), (0.0, 0.80), (1.38, 0.82), (2.4, 0.80)], 0.12)
        self.w = Curve([(-2.4, 0.945), (-1.9, 0.965), (-1.38, 0.965), (-0.6, 0.945), (0.15, 0.915), (0.8, 0.955), (1.38, 1.01), (1.9, 0.985), (2.4, 0.945)], 0.12)
        self.yw = Curve([(-2.4, 0.80), (-1.38, 0.815), (-0.5, 0.80), (0.3, 0.80), (0.9, 0.87), (1.38, 0.905), (1.9, 0.885), (2.4, 0.86)], 0.10)
        self.up, self.up2 = as_curve(0.50), as_curve(0.30)
        self.lo, self.lo2 = Curve([(-2.4, 0.03), (-1.38, 0.05), (0.0, 0.11), (0.9, 0.06), (1.38, 0.06), (2.4, 0.05)], 0.12), as_curve(0.07)
        self.r_waist = 0.016
        self.k_top = Curve([(-2.4, 0.03), (-1.9, 0.05), (-1.3, 0.09), (0, 0.10), (1.3, 0.13), (1.9, 0.06), (2.4, 0.03)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.15, 0.16, 0.06
        self.nose_x = Curve([(0, -2.385), (0.10, -2.383), (0.4, -2.36), (0.7, -2.31), (0.9, -2.215), (1.0, -2.10)], 0.05)
        self.nose_y = Curve([(0.05, 0.11), (0.18, 0.045), (0.32, 0.02), (0.50, 0.0), (0.56, 0.018), (0.74, -0.005), (0.82, -0.02), (1.0, 0.05)], 0.018)
        self.tail_x = Curve([(0, 2.385), (0.4, 2.375), (0.7, 2.335), (0.9, 2.25), (1.0, 2.16)], 0.06)
        self.tail_y = Curve([(0.05, -0.16), (0.2, -0.07), (0.40, 0.0), (0.56, 0.0), (0.61, -0.035), (0.86, -0.02), (0.98, 0.03), (1.05, 0.03)], 0.016)
        # greenhouse: fastback
        self.rc = Curve([(-1.0, 0.68), (-0.62, 0.94), (-0.25, 1.17), (-0.02, 1.285), (0.2, 1.335), (0.45, 1.345), (0.8, 1.31), (1.25, 1.18), (1.7, 1.02), (2.1, 0.87)], 0.09)
        self.can_bow = Curve([(-0.6, 0.42), (0.0, 0.30), (0.4, 0.0), (1.0, -0.12), (2.0, -0.25)], 0.12)
        self.can_crown = as_curve(0.085)
        self.belt = as_curve(0.95)
        self.cb = Curve([(-1.0, 0.70), (-0.4, 0.795), (0.2, 0.815), (0.8, 0.785), (1.3, 0.69), (1.9, 0.52)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.42), as_curve(0.30)
        self.k_can = Curve([(-0.6, 0.06), (0.2, 0.10), (1.2, 0.10)], 0.1)
        self.k_union = 0.025
        self.can_z = (-0.95, 2.05)
        self.top_mods.append(self.bulge)
        self.side_mods.append(self.flank)
        self.cuts = [
            ("grille", self.grille, 0.012, "trim", ("trim", lambda x, y, z: -self.front(x, y) + z - 0.055)),
            ("chin", self.chin, 0.014, "trim", ("grille", lambda x, y, z: -2.10 - z)),
            ("scoop", self.scoop, 0.010, "trim", ("grille", lambda x, y, z: -1.43 - z)),
            ("duct", self.duct, 0.010, "trim"),
        ]
        self.cab = {"z": (-0.55, 1.25), "dash": (-0.12, 0.97), "seat_z": 0.42, "seat_x": 0.37, "head": 1.17, "belt": 0.95, "floor": 0.27, "half": 0.72}

    # ---- sculpture
    @staticmethod
    def bulge(x, z):
        """Power bulge down the middle of the bonnet; crisp edges, open at the front."""
        e = 0.285 + 0.035 * (z + 1.4)
        a = step(z, -2.0, -1.62) * (1 - step(z, -0.85, -0.45))
        side = step(e + 0.022 - x, 0.0, 0.055)
        return 0.040 * a * side + 0.012 * (1 - step(z, -0.6, -0.3)) * bend(x - e - 0.12, 0.01)

    def flank(self, y, z):
        """A hollow between the wheels under the shoulder, fading into the rear hip."""
        a = step(z, -0.95, -0.35) * (1 - step(z, 0.72, 1.02))
        t = (0.665 + 0.04 * z) - y
        return -0.040 * a * (step(t, 0.0, 0.055) - step(t, 0.10, 0.36)) + 0.016 * bump(np.hypot(z - 1.38, y - 0.36) - 0.43, 0.05) + 0.014 * bump(np.hypot(z + 1.38, y - 0.355) - 0.425, 0.05)

    _chin = Outline([(-0.70, 0.200), (-0.60, 0.455), (0.60, 0.455), (0.70, 0.200)], 0.035)
    _duct = Outline([(0.715, 0.225), (0.68, 0.40), (0.80, 0.40), (0.83, 0.24)], 0.025)

    @staticmethod
    def hammer(x, y, cy, tall, bar, inner, outer, k=0.02):
        """The car's sign, seen from the front or the back: a block at each end of a thin bar."""
        ax = np.abs(x)
        block = smax(np.abs(y - cy) - tall, np.abs(ax - (inner + outer) / 2) - (outer - inner) / 2, k)
        return np.minimum(block, smax(np.abs(y - cy) - bar, ax - inner - 0.02, 0.005))

    def face(self, x, y):
        return self.hammer(x, y, 0.648, 0.088, 0.017, 0.590, 0.885)

    def grille(self, x, y, z):
        return np.maximum(self.face(x, y), z - self.front(x, y) - 0.060)

    def chin(self, x, y, z):
        return np.maximum(self._chin(x, y), z + 2.08)

    def duct(self, x, y, z):
        return np.maximum(self._duct(x, y), z + 2.02)

    def scoop(self, x, y, z):
        h = self.hc(z) + 0.040
        return smax_all(0.012, x - 0.215, y - h + 0.006 - 0.5 * np.maximum(z + 1.66, 0) * 0.2, h - 0.038 - y - 0.0 * z, z + 1.40, -1.80 - z)

    # ---- glass
    def screen(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.03, q + 0.022, self.on_canopy(x, y, z) + 0.006, z + 0.035 - 0.12 * x * x)

    def back(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.05, q + 0.060, self.on_canopy(x, y, z) + 0.014, 0.80 + 0.10 * x * x - z, z - 1.60)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.035, 0.034 - q, self.on_canopy(x, y, z), 0.985 + 0.02 * step(z, 0.2, 1.0) - y, z - 1.02 - 0.55 * (y - 1.0))

    def tail_panel(self, x, y, z):
        ax = np.abs(x)
        return smax_all(0.03, y - 0.845 + 0.02 * ax, 0.625 - y, ax - 0.90, 2.0 - z)

    def detail(self, m):
        extra = []
        P.glaze(self, m, [self.screen, self.back, self.sidewin])
        P.region(m, lambda x, y, z: np.maximum(np.abs(z - 0.60 - 0.12 * (y - 1.0)) - 0.030, self.sidewin(x, y, z) - 0.02), "trim", only=("glass",))
        # black bonnet: the bulge and the panel between the screen and the nose
        P.region(m, lambda x, y, z: smax_all(0.02, x - (0.285 + 0.035 * (z + 1.4)) - 0.012, z + 0.50, -2.24 - z, 0.80 - y), "paint2")
        # tail: sunk panel with two bars a side
        src = P.patch(m, lambda x, y, z: (z > 2.0) & (y > 0.5))
        sel = P.region(m, self.tail_panel, "trim")
        P.lift(m, sel, 0.0, "trim", "trim", push=(0, 0, -0.035))
        sign = lambda x, y, z: self.hammer(x, y, 0.735, 0.066, 0.011, 0.560, 0.870)  # noqa: E731
        extra.append(P.strip(m, sign, -0.5, 0.0, 0.012, "light_tail", src=src, where=lambda x, y, z: 0.026 - np.hypot(np.maximum(np.abs(x - 0.715) - 0.085, 0), np.maximum(np.abs(y - 0.735) - 0.014, 0))))
        P.region(m, lambda x, y, z: smax_all(0.02, y - 0.375, 2.0 - z), "trim")
        P.region(m, lambda x, y, z: y - 0.205, "trim")
        # shut lines
        door = Outline([(-0.60, 0.24), (-0.66, 0.45), (-0.66, 0.80), (-0.55, 1.2), (0.62, 1.2), (0.63, 0.80), (0.60, 0.45), (0.50, 0.24)], 0.07)
        hood = Outline([(-0.76, -2.23), (-0.77, -0.45), (0.77, -0.45), (0.76, -2.23)], 0.05)
        boot = Outline([(-0.66, 1.72), (-0.70, 2.6), (0.70, 2.6), (0.66, 1.72)], 0.05)
        P.gap(m, lambda x, y, z: door(z, y), where=lambda x, y, z: 0.45 - x)
        P.gap(m, lambda x, y, z: hood(x, z), where=lambda x, y, z: np.maximum(0.70 - y, z + 0.47))
        P.gap(m, lambda x, y, z: boot(x, z), where=lambda x, y, z: np.maximum(0.86 - y, 1.0 - z))
        P.gap(m, lambda x, y, z: y - 0.555 - 0.02 * z, where=lambda x, y, z: smax(0.80 - x, np.abs(z + 1.99) - 0.20, 0.01))
        P.gap(m, lambda x, y, z: y - 0.60, where=lambda x, y, z: smax(0.80 - x, np.abs(z - 1.99) - 0.20, 0.01))
        P.gap(m, lambda x, y, z: np.hypot(z - 1.36, y - 0.93) - 0.065, where=lambda x, y, z: 0.6 - x)
        return extra

    def parts(self):
        out = [P.splitter(self, 0.125, spread=52, grow=0.030, centre=-1.0, mat="trim", n=29), P.skirt(self, 0.150, -0.90, 0.90, mat="trim")]
        for s in (-1, 1):
            z = lambda x: float(self.front(np.float64(x), np.float64(0.648)))  # noqa: E731
            for yy in (0.608, 0.688):  # two slabs of light in each block, inside a square frame of light
                out.append(P.led((s * 0.738, yy, z(0.738) + 0.030), (0.092, 0.024), look=(s * 0.18, 0.02, -1)))
            sq = [(0.606, 0.570), (0.870, 0.570), (0.870, 0.726), (0.606, 0.726), (0.606, 0.570)]
            out.append(P.tube([(s * a, b, z(a) + 0.014) for (a0, b0), (a1, b1) in zip(sq, sq[1:]) for a, b in [(a0 + (a1 - a0) * q, b0 + (b1 - b0) * q) for q in (0.04, 0.5, 0.96)]],
                              0.0058, "light_drl", seg=5, caps=False))
            for x in (0.555, 0.665):
                out.append(P.exhaust_tip(s * x, 0.285, 2.36, 0.045, 0.13, seg=16))
            mm = P.mirror((1.00, 1.055, -0.36), (0.105, 0.066, 0.065), arm_to=(0.86, 0.965, -0.38))
            out.append(mm if s > 0 else mm.mirrored())
            zs, yh = (0.36, 0.52), 0.775  # door handle
            out.append(P.tube([(s * (self.surface_x(yh, z) + 0.008), yh, z) for z in np.linspace(*zs, 4)], 0.011, "chrome", seg=5))
        for yy in (0.265, 0.330, 0.395):  # bars in the mouth
            out.append(P.tube([(x, yy, float(self.front(np.float64(abs(x)), np.float64(yy))) + 0.045) for x in np.linspace(-0.60, 0.60, 9)], 0.009, "trim", seg=4))
        lip = P.wing(1.62, 1.015, 2.21, 0.17, angle=-14, thick=0.08, camber=-0.03, sweep=-0.05, droop=0.018, mat="trim", k=11)
        out.append(lip)
        for x in (-0.36, -0.12, 0.12, 0.36):
            out.append(P.plate([(2.02, 0.13), (2.26, 0.16), (2.315, 0.30), (2.10, 0.20)], "x", x, 0.012, "trim"))
        return out

    def upgrades(self):
        blower = Mesh()  # supercharger through the bonnet
        h = float(self.hc(-1.15)) + 0.04
        blower.add(P.box((0, h + 0.055, -1.15), (0.13, 0.065, 0.24), "trim", 0.02))
        for z in np.linspace(-1.34, -0.96, 7):
            blower.add(P.box((0, h + 0.075, z), (0.142, 0.05, 0.011), "chrome", 0.004))
        blower.add(P.box((0, h + 0.150, -1.13), (0.155, 0.035, 0.17), "chrome", 0.012))
        blower.add(P.box((0, h + 0.152, -1.302), (0.135, 0.022, 0.004), "trim"))
        return [("Up_Engine3", blower), ("Up_Aero3", P.rear_wing(1.62, 1.21, 2.06, 0.25, 0.55, 0.98, mat="trim")),
                ("Up_Aero5", P.splitter(self, 0.105, spread=54, grow=0.085, centre=-1.0, thick=0.012, mat="trim", n=29))]

    def points(self):
        out = [(f"Exhaust_{i}", (s * 0.61, 0.285, 2.37)) for i, s in enumerate((-1, 1))]
        out += [(f"Nitro_{i}", (s * 0.61, 0.285, 2.37)) for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.69, 0.65, -2.30)), ("Headlight_R", (0.69, 0.65, -2.30)), ("Taillight_L", (-0.60, 0.74, 2.36)), ("Taillight_R", (0.60, 0.74, 2.36)),
                      ("Hood_Cam", (0, 1.16, -0.80)), ("Driver_Cam", (-0.37, 1.12, 0.32))]


CAR = Roadhammer
