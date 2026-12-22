"""Tanuki S: light front-engined drift coupe. Low slim nose with a full-width light slot, notchback cabin,
bolted-on over-fenders with a step, big intercooler mouth, ducktail."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bump, smax, smax_all, smin, step


class Tanuki(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.62
        self.wheel_r, self.wheel_w = (0.322, 0.326), (0.24, 0.27)
        self.wheel_x = (0.812, 0.805)
        self.arch_r, self.arch_in = (0.362, 0.366), (0.53, 0.50)
        self.rim_r, self.disc_r = (0.232, 0.234), (0.165, 0.155)
        self.rims = (dict(n=6, kind="multi", dish=0.050, spoke=0.054, depth=0.034), dict(n=6, kind="multi", dish=0.080, spoke=0.054, depth=0.034))
        self.rim_color = (0.42, 0.24, 0.09)
        self.clear = 0.12
        self.hc = Curve([(-2.25, 0.645), (-1.9, 0.745), (-1.4, 0.835), (-1.0, 0.885), (-0.7, 0.915), (0.6, 0.93), (1.3, 0.94), (1.75, 0.945), (1.98, 0.955), (2.2, 0.985)], 0.08)
        self.hf = Curve([(-2.25, 0.65), (-1.9, 0.765), (-1.31, 0.865), (-0.8, 0.87), (0.0, 0.865), (0.7, 0.895), (1.31, 0.94), (1.75, 0.945), (2.2, 0.965)], 0.09)
        self.xf = Curve([(-2.25, 0.66), (-1.31, 0.74), (0.0, 0.76), (1.31, 0.77), (2.2, 0.76)], 0.12)
        self.w = Curve([(-2.25, 0.875), (-1.8, 0.90), (-1.31, 0.905), (-0.5, 0.875), (0.2, 0.868), (0.8, 0.88), (1.31, 0.91), (1.8, 0.90), (2.2, 0.865)], 0.12)
        self.yw = Curve([(-2.25, 0.67), (-1.31, 0.735), (0.0, 0.755), (1.31, 0.80), (2.2, 0.84)], 0.12)
        self.up, self.up2 = as_curve(0.38), as_curve(0.40)
        self.lo, self.lo2 = as_curve(0.045), as_curve(0.06)
        self.r_waist = 0.010
        self.k_top = Curve([(-2.25, 0.022), (-1.8, 0.04), (-1.2, 0.07), (0, 0.07), (1.3, 0.07), (1.9, 0.035), (2.2, 0.02)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.18, 0.15, 0.05
        self.nose_x = Curve([(0, -2.235), (0.35, -2.215), (0.65, -2.15), (0.85, -2.05), (1.0, -1.93)], 0.05)
        self.nose_y = Curve([(0.05, 0.05), (0.16, 0.0), (0.30, 0.0), (0.50, 0.015), (0.60, 0.0), (0.68, 0.02), (0.9, 0.12)], 0.018)
        self.tail_x = Curve([(0, 2.15), (0.4, 2.14), (0.7, 2.10), (0.88, 2.02), (1.0, 1.95)], 0.05)
        self.tail_y = Curve([(0.05, -0.14), (0.2, -0.05), (0.38, 0.0), (0.56, 0.0), (0.62, -0.03), (0.86, -0.015), (0.98, 0.03)], 0.016)
        self.rc = Curve([(-1.15, 0.68), (-0.74, 0.90), (-0.36, 1.11), (-0.12, 1.205), (0.12, 1.25), (0.42, 1.258), (0.70, 1.225), (1.00, 1.11), (1.30, 0.96), (1.6, 0.80)], 0.060)
        self.can_bow = Curve([(-0.8, 0.34), (-0.1, 0.24), (0.3, 0.0), (0.8, -0.14), (1.4, -0.22)], 0.12)
        self.can_crown = as_curve(0.075)
        self.belt = as_curve(0.89)
        self.cb = Curve([(-1.0, 0.67), (-0.4, 0.745), (0.2, 0.76), (0.8, 0.725), (1.4, 0.64)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.34), as_curve(0.30)
        self.k_can = Curve([(-0.7, 0.05), (0.2, 0.08), (1.2, 0.07)], 0.1)
        self.k_union = 0.020
        self.can_z = (-1.1, 1.55)
        self.top_mods.append(self.bonnet)
        self.side_mods += [self.flares, self.flank]
        self.cuts = [
            ("mouth", self.mouth, 0.012, "trim", ("grille", lambda x, y, z: -2.045 - z)),
            ("duct", self.duct, 0.010, "trim"),
            ("vent", self.vent, 0.009, "trim", ("grille", lambda x, y, z: y - self.top(x, z) + 0.030)),
            ("bite", self.bite, 0.010, "trim"),
        ]
        self.cab = {"z": (-0.62, 1.05), "dash": (-0.20, 0.905), "seat_z": 0.32, "seat_x": 0.345, "head": 1.09, "belt": 0.90, "floor": 0.24, "half": 0.66}

    # ---- sculpture
    def flares(self, y, z):
        out = 0.0
        for i in (0, 1):
            d = np.hypot(z - self.axle[i], y - self.wheel_r[i]) - self.arch_r[i]
            out = out + (0.040 if i == 0 else 0.045) * (1 - step(d, 0.060, 0.082))  # riveted-on, so a step
        return out

    @staticmethod
    def flank(y, z):
        a = step(z, -0.85, -0.35) * (1 - step(z, 0.45, 0.85))
        t = (0.60 + 0.05 * z) - y
        return -0.022 * a * (step(t, 0.0, 0.03) - step(t, 0.10, 0.30))

    @staticmethod
    def bonnet(x, z):
        a = step(-z, 0.75, 1.0) * (1 - step(-z, 1.95, 2.2))
        return -0.014 * a * step(0.46 + 0.05 * (z + 1.4) - x, 0.0, 0.05)

    _mouth = Outline([(-0.56, 0.185), (-0.62, 0.40), (-0.50, 0.505), (0.50, 0.505), (0.62, 0.40), (0.56, 0.185)], 0.03)
    _duct = Outline([(0.69, 0.215), (0.725, 0.42), (0.80, 0.43), (0.80, 0.23)], 0.02)
    _vent = Outline([(0.12, -1.42), (0.34, -1.42), (0.31, -1.12), (0.12, -1.12)], 0.018)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z + 2.02)

    def duct(self, x, y, z):
        return np.maximum(self._duct(x, y), z + 1.96)

    def vent(self, x, y, z):
        return np.maximum(np.maximum(self._vent(x, z), 0.6 - y), self.top(x, z) - 0.036 - 0.10 * (z + 1.12) - y)

    @staticmethod
    def bite(x, y, z):
        """The rear bumper is cut away round a plain diffuser tray."""
        return smax_all(0.03, y - 0.255 - (z - 2.0) * 0.3, x - 0.50, 1.86 - z)

    # ---- surfaces
    def screen(self, x, y, z):
        return smax_all(0.025, self.pillar(x, y, z) + 0.018, self.on_canopy(x, y, z) + 0.004, z + 0.12 - 0.10 * x * x)

    def back(self, x, y, z):
        return smax_all(0.04, self.pillar(x, y, z) + 0.040, self.on_canopy(x, y, z) + 0.012, 0.70 - z)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.025, 0.028 - q, self.on_canopy(x, y, z), 0.925 - y, z - 0.90 + 0.55 * (y - 0.93))

    def slot(self, x, y, z):
        """The full-width slot under the bonnet edge; the lamps sit at its ends."""
        ax = np.abs(x)
        return smax_all(0.012, np.abs(y - 0.598 - 0.022 * step(ax, 0.40, 0.85)) - 0.026 - 0.016 * step(ax, 0.36, 0.44), ax - 0.90, z + 1.75)

    def tail_panel(self, x, y, z):
        return smax_all(0.02, np.abs(y - 0.745) - 0.078, np.abs(x) - 0.885, 1.80 - z)

    def detail(self, m):
        extra = []
        P.glaze(self, m, [self.screen, self.back, self.sidewin], band=0.018)
        P.region(m, lambda x, y, z: np.maximum(np.abs(z - 0.46 - 0.10 * (y - 0.9)) - 0.026, self.sidewin(x, y, z) - 0.015), "trim", only=("glass",))
        # light slot
        src = P.patch(m, lambda x, y, z: (z < -1.7) & (np.abs(y - 0.6) < 0.09))
        lamp = lambda x, y, z: np.maximum(self.slot(x, y, z), 0.42 - x)  # noqa: E731
        extra.append(P.pod(m, lamp, (-0.004, 0, 0.045)))
        P.region(m, self.slot, "trim")
        extra.append(P.strip(m, self.slot, -0.5, -0.0, 0.012, "light_drl", src=src, where=lambda x, y, z: np.maximum(np.abs(y - 0.584 - 0.022 * step(x, 0.40, 0.85)) - 0.0055, 0.43 - x)))
        for x in (0.505, 0.605, 0.705):
            y = 0.624 + 0.006 * (x - 0.5)
            extra.append(P.led((x, y, self.surface_z(x, y) + 0.030), (0.038, 0.012), look=(0.12, 0.03, -1)))
        # tail: black panel, long lamps with a bright core
        src = P.patch(m, lambda x, y, z: (z > 1.75) & (np.abs(y - 0.745) < 0.12))
        sel = P.region(m, self.tail_panel, "trim")
        P.lift(m, sel, 0.0, "trim", "trim", push=(0, 0, -0.018))
        tl = lambda x, y, z: smax_all(0.03, np.abs(y - 0.745) - 0.052, x - 0.855, 0.42 - x)  # noqa: E731
        extra.append(P.strip(m, tl, -0.017, -0.001, 0.006, "light_tail", src=src))
        extra.append(P.strip(m, tl, -0.5, -0.034, 0.006, "light_tail", src=src))
        P.region(m, lambda x, y, z: y - 0.185, "trim")
        P.shut_lines(self, m, Outline([(-0.60, 0.21), (-0.68, 0.45), (-0.68, 0.78), (-0.56, 1.15), (0.50, 1.15), (0.50, 0.75), (0.46, 0.45), (0.38, 0.21)], 0.06),
                     Outline([(-0.70, -2.06), (-0.735, -0.62), (0.735, -0.62), (0.70, -2.06)], 0.05), Outline([(-0.64, 1.30), (-0.66, 2.05), (0.66, 2.05), (0.64, 1.30)], 0.05),
                     hood_z=-0.66, hood_y=0.62, boot_y=0.88, fuel=(1.02, 0.80))
        # lids of the hidden lamps
        lid = Outline([(0.40, -1.93), (0.40, -1.70), (0.645, -1.70), (0.645, -1.90)], 0.02)
        P.gap(m, lambda x, y, z: lid(x, z), where=lambda x, y, z: 0.6 - y, width=0.005)
        P.gap(m, lambda x, y, z: y - 0.50, where=lambda x, y, z: smax(0.75 - x, np.abs(z + 1.86) - 0.18, 0.01))
        P.gap(m, lambda x, y, z: y - 0.60, where=lambda x, y, z: smax(0.75 - x, np.abs(z - 1.88) - 0.18, 0.01))
        return extra

    def parts(self):
        out = [P.splitter(self, 0.110, spread=58, grow=0.045, centre=-1.1, n=29, mat="trim"), P.skirt(self, 0.135, -0.88, 0.88, out=0.035, mat="trim")]
        out.append(P.exhaust_tip(0.46, 0.245, 2.13, 0.058, 0.16, seg=18))
        out.append(P.pair(P.mirror((0.965, 0.985, -0.44), (0.095, 0.060, 0.060), arm_to=(0.80, 0.915, -0.47))))
        out.append(P.handle(self, 0.735, 0.24, 0.39))
        z = lambda x, y: float(self.front(np.float64(abs(x)), np.float64(y)))  # noqa: E731
        for yy in np.linspace(0.225, 0.465, 7):  # intercooler tubes
            out.append(P.tube([(x, yy, z(x, yy) + 0.10) for x in np.linspace(-0.54, 0.54, 3)], 0.008, "chrome", seg=4))
        for s in (-1, 1):
            for yy, k in ((0.30, 0.0), (0.42, 0.02)):  # canards
                out.append(P.plate([(s * 0.80, -2.02 + k), (s * 0.965, -1.80 + k), (s * 0.84, -1.76 + k)], "y", yy, 0.007, "trim"))
        out.append(P.wing(1.60, 0.985, 2.035, 0.15, angle=-20, thick=0.08, sweep=-0.045, droop=0.012, mat="paint", k=11))
        for x in (-0.33, -0.11, 0.11, 0.33):
            out.append(P.plate([(1.80, 0.105), (2.06, 0.13), (2.115, 0.25), (1.90, 0.20)], "x", x, 0.010, "trim"))
        return out

    def upgrades(self):
        return [("Up_Aero3", P.rear_wing(1.60, 1.26, 1.86, 0.27, 0.44, 0.94, angle=-10, mat="trim")),
                ("Up_Aero5", P.splitter(self, 0.092, spread=60, grow=0.105, centre=-1.1, thick=0.010, mat="trim", n=29)),
                ("Up_Engine3", P.exhaust_tip(-0.46, 0.245, 2.13, 0.058, 0.16, seg=18))]

    def points(self):
        out = [("Exhaust_0", (0.46, 0.245, 2.14)), ("Nitro_0", (0.46, 0.245, 2.14)), ("Nitro_1", (-0.46, 0.245, 2.14))]
        return out + [("Headlight_L", (-0.62, 0.62, -2.12)), ("Headlight_R", (0.62, 0.62, -2.12)), ("Taillight_L", (-0.64, 0.745, 2.10)), ("Taillight_R", (0.64, 0.745, 2.10)),
                      ("Hood_Cam", (0, 1.06, -0.95)), ("Driver_Cam", (-0.345, 1.05, 0.22))]


CAR = Tanuki
