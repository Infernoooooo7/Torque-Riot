"""Solenne W16: luxury hypercar. Everything is one long drop: round shoulders, a bare-carbon teardrop that runs from
the screen over the roof to the tail, slim lamps with four square lights, and one closed ring of light behind."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, smax, smax_all, smin, step


class Solenne(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.72
        self.wheel_r, self.wheel_w = (0.355, 0.365), (0.28, 0.34)
        self.wheel_x = (0.815, 0.805)
        self.arch_r, self.arch_in = (0.393, 0.403), (0.52, 0.47)
        self.rim_r, self.disc_r = (0.262, 0.270), (0.20, 0.195)
        self.rims = (dict(n=9, kind="blade", dish=0.028, spoke=0.022), dict(n=9, kind="blade", dish=0.046, spoke=0.022))
        self.rim_color = (0.24, 0.24, 0.25)
        self.clear = 0.115
        self.hc = Curve([(-2.40, 0.50), (-2.0, 0.645), (-1.6, 0.745), (-1.3, 0.805), (-1.0, 0.855), (-0.5, 0.90), (0.3, 0.915), (1.0, 0.915), (1.6, 0.895), (2.0, 0.875), (2.35, 0.865)], 0.11)
        self.hf = Curve([(-2.40, 0.50), (-2.0, 0.69), (-1.6, 0.845), (-1.36, 0.885), (-1.0, 0.865), (-0.4, 0.825), (0.3, 0.85), (0.9, 0.95), (1.36, 0.995), (1.8, 0.955), (2.35, 0.86)], 0.13)
        self.xf = Curve([(-2.4, 0.60), (-1.36, 0.76), (0.0, 0.79), (1.36, 0.80), (2.35, 0.72)], 0.12)
        self.w = Curve([(-2.4, 0.92), (-1.8, 0.975), (-1.36, 0.99), (-0.7, 0.955), (0.0, 0.94), (0.6, 0.965), (1.36, 1.015), (1.8, 0.985), (2.35, 0.90)], 0.14)
        self.yw = Curve([(-2.4, 0.52), (-1.36, 0.70), (0.0, 0.70), (1.36, 0.80), (2.35, 0.74)], 0.14)
        self.up, self.up2 = as_curve(0.16), as_curve(0.40)
        self.lo, self.lo2 = Curve([(-2.4, 0.05), (-1.36, 0.06), (0.0, 0.14), (1.36, 0.06), (2.35, 0.15)], 0.12), as_curve(0.08)
        self.r_waist = 0.06
        self.k_top = Curve([(-2.4, 0.06), (-1.9, 0.12), (-1.3, 0.18), (0, 0.15), (1.36, 0.20), (2.0, 0.11), (2.35, 0.04)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.32, 0.26, 0.06
        self.nose_x = Curve([(0, -2.385), (0.3, -2.355), (0.6, -2.25), (0.8, -2.11), (1.0, -1.88)], 0.07)
        self.nose_y = Curve([(0.05, 0.06), (0.15, 0.02), (0.28, 0.0), (0.44, 0.012), (0.56, 0.05), (0.8, 0.18)], 0.035)
        self.tail_x = Curve([(0, 2.31), (0.4, 2.295), (0.65, 2.25), (0.85, 2.15), (1.0, 2.03)], 0.07)
        self.tail_y = Curve([(0.05, -0.22), (0.25, -0.10), (0.42, -0.01), (0.56, 0.0), (0.80, -0.005), (0.90, 0.02)], 0.03)
        self.rc = Curve([(-1.65, 0.52), (-1.10, 0.81), (-0.62, 1.04), (-0.32, 1.14), (-0.02, 1.192), (0.25, 1.195), (0.7, 1.15), (1.2, 1.065), (1.7, 0.965), (2.2, 0.84)], 0.12)
        self.can_bow = Curve([(-1.0, 0.62), (-0.3, 0.42), (0.2, 0.0), (0.9, -0.12), (2.0, -0.4)], 0.15)
        self.can_crown = as_curve(0.13)
        self.belt = as_curve(0.82)
        self.cb = Curve([(-1.6, 0.60), (-1.0, 0.745), (-0.4, 0.82), (0.1, 0.815), (0.7, 0.725), (1.3, 0.545), (1.9, 0.33), (2.2, 0.22)], 0.14)
        self.tumble, self.tumble2 = as_curve(0.46), as_curve(0.55)
        self.k_can = Curve([(-1.0, 0.09), (0, 0.13), (1, 0.13)], 0.1)
        self.k_union = 0.045
        self.can_z = (-1.55, 2.15)
        self.side_mods.append(self.hollow)
        self.cuts = [
            ("mouth", self.mouth, 0.018, "trim", ("grille", lambda x, y, z: -self.front(x, y) + z - 0.075)),
            ("duct", self.duct, 0.016, "trim", ("grille", lambda x, y, z: -1.96 - z)),
            ("intake", self.intake, 0.014, "trim", ("grille", lambda x, y, z: x - 0.735)),
            ("diffuser", self.diffuser, 0.014, "carbon"),
        ]
        self.cab = {"z": (-1.0, 0.56), "dash": (-0.54, 0.845), "seat_z": -0.02, "seat_x": 0.36, "head": 1.02, "belt": 0.82, "floor": 0.21, "half": 0.70}

    # ---- sculpture
    @staticmethod
    def hollow(y, z):
        """One soft hollow that deepens from the door into the intake."""
        a = step(z, -0.95, 0.45) * (1 - step(z, 0.66, 1.0))
        return -0.068 * a * bump(y - (0.53 + 0.05 * z), 0.15)

    _mouth = Outline([(-0.46, 0.20), (-0.40, 0.375), (0.40, 0.375), (0.46, 0.20)], 0.07)
    _duct = Outline([(0.58, 0.19), (0.56, 0.36), (0.72, 0.43), (0.865, 0.43), (0.87, 0.24), (0.80, 0.19)], 0.05)
    _intake = Outline([(0.42, 0.33), (0.555, 0.58), (0.76, 0.80), (0.875, 0.80), (0.815, 0.56), (0.845, 0.36), (0.78, 0.29), (0.52, 0.27)], 0.06)
    _lamp = Outline([(0.44, -2.165), (0.60, -2.045), (0.76, -1.90), (0.895, -1.70), (0.925, -1.76), (0.91, -1.93), (0.76, -2.055), (0.60, -2.14)], 0.035)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z - self.front(x, y) - 0.10)

    def duct(self, x, y, z):
        return np.maximum(self._duct(x, y), z + 1.93)

    def intake(self, x, y, z):
        return smax(self._intake(z, y), 0.95 - 0.25 * step(z, 0.38, 0.76) - x, 0.03)

    @staticmethod
    def diffuser(x, y, z):
        return smax(y - 0.115 - (z - 1.80) * 0.62, x - 0.68, 0.03)

    # ---- surfaces
    def screen(self, x, y, z):
        return smax_all(0.04, self.pillar(x, y, z) + 0.026, self.on_canopy(x, y, z), z + 0.30 - 0.12 * x * x)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.05, 0.050 - q, self.on_canopy(x, y, z), 0.868 + 0.04 * step(z, -0.3, 0.6) - y, z - 0.42 + 0.7 * (y - 0.95))

    def tear(self, x, y, z):
        """The carbon teardrop: roof, engine cover and a tapering tail, all inside the greenhouse's own outline."""
        ax = np.abs(x)
        half = 0.60 - 0.33 * step(z, 0.35, 2.05)
        return smax_all(0.03, ax - half, 0.80 - y, -0.60 - z)

    def lamp(self, x, y, z):
        return smax(self._lamp(np.abs(x), z), 0.600 - y, 0.02)

    def ring(self, x, y, z):
        ax = np.abs(x)
        return smax_all(0.07, np.abs(y - 0.675 - 0.03 * (ax - 0.4)) - 0.088, ax - 0.835, 1.8 - z)

    def detail(self, m):
        extra = []
        P.region(m, self.tear, "carbon")
        front_pillar = lambda x, y, z: smax_all(0.02, np.abs(self.pillar(x, y, z)) - 0.05 * (1 - step(z, -0.5, -0.1)), self.on_canopy(x, y, z) + 0.004, z + 0.12)  # noqa: E731
        P.region(m, lambda x, y, z: smin(np.minimum(self.screen(x, y, z), self.sidewin(x, y, z)) - 0.020, front_pillar(x, y, z), 0.01), "trim", only=("paint", "carbon"))
        for p in (self.screen, self.sidewin):
            P.region(m, p, "glass", only=("trim",), where=lambda x, y, z: self.on_canopy(x, y, z) < 0)
        # engine window in the teardrop
        P.region(m, lambda x, y, z: smax_all(0.06, np.abs(x) - 0.30 + 0.10 * (z - 0.6), 0.52 - z, z - 1.50, 0.9 - y), "grille", only=("carbon",))
        src = P.patch(m, lambda x, y, z: (z < -1.5) & (y > 0.38) & (x > 0.35))
        extra.append(P.pod(m, self.lamp, (-0.010, -0.045, 0.045)))
        extra.append(P.strip(m, self.lamp, -0.019, -0.008, 0.008, "light_drl", src=src, where=lambda x, y, z: np.maximum((z + 2.085) - (x - 0.58) * 0.95, x - 0.86)))
        for k in range(4):
            x, zz = 0.625 + 0.066 * k, -2.055 + 0.062 * k
            extra.append(P.led((x, self.surface_y(x, zz) - 0.030, zz + 0.004), (0.019, 0.017), look=(0.22, 0.28, -1), roll=-10))
        # tail: black oval with one closed ring of light
        src = P.patch(m, lambda x, y, z: (z > 1.75) & (y > 0.5) & (y < 0.85))
        sel = P.region(m, self.ring, "grille")
        P.lift(m, sel, 0.0, "grille", "trim", push=(0, 0, -0.040))
        extra.append(P.strip(m, self.ring, -0.026, -0.009, 0.010, "light_tail", src=src))
        P.region(m, lambda x, y, z: smax_all(0.06, np.abs(y - 0.450) - 0.085, np.abs(x) - 0.33, 1.9 - z), "trim")
        P.region(m, lambda x, y, z: smax_all(0.05, y - 0.33 - 0.05 * np.cos(2.2 * x), 1.85 - z), "carbon")
        P.region(m, lambda x, y, z: y - 0.175, "carbon")
        P.shut_lines(self, m, Outline([(-0.78, 0.20), (-0.88, 0.42), (-0.86, 0.66), (-0.74, 1.05), (0.46, 1.05), (0.46, 0.72), (0.36, 0.45), (0.26, 0.20)], 0.08),
                     Outline([(-0.50, -2.06), (-0.62, -1.70), (-0.60, -0.6), (0.60, -0.6), (0.62, -1.70), (0.50, -2.06)], 0.12), hood_z=-0.98, hood_y=0.5, fuel=(1.05, 0.90))
        return extra

    def parts(self):
        out = [P.splitter(self, 0.105, spread=60, grow=0.022, centre=-1.2, n=31), P.skirt(self, 0.125, -0.88, 0.88, out=0.022)]
        out.append(P.rim_line(self, self._mouth, 0.0075, "chrome", out=0.002, every=3))
        z = lambda x, y: float(self.front(np.float64(abs(x)), np.float64(y)))  # noqa: E731
        for yy in (0.245, 0.285, 0.325):
            out.append(P.tube([(x, yy, z(x, yy) + 0.045) for x in np.linspace(-0.40, 0.40, 7)], 0.0055, "chrome", seg=4))
        for i in range(5):  # engine window bars
            zz = 0.70 + i * 0.165
            out.append(P.wing(2 * (0.30 - 0.10 * (zz - 0.6)), self.surface_y(0, zz) + 0.004, zz - 0.03, 0.055, angle=-10, thick=0.12, camber=0.0, k=5))
        for x in (0.075, 0.215):
            out.append(P.pair(P.exhaust_tip(x, 0.450, 2.345, 0.056, 0.14, seg=18)))
        out.append(P.pair(P.mirror((0.995, 0.965, -0.60), (0.108, 0.056, 0.066), arm_to=(0.83, 0.855, -0.64))))
        for x in (-0.44, -0.22, 0.0, 0.22, 0.44):
            out.append(P.plate([(1.84, 0.112), (2.10, 0.14), (2.19, 0.21), (2.21, 0.33), (1.88, 0.145)], "x", x, 0.012, "carbon"))
        return out

    def upgrades(self):
        return [("Up_Aero3", P.rear_wing(1.56, 1.06, 2.00, 0.29, 0.46, 0.87, angle=-8, ends=False)),
                ("Up_Aero5", P.splitter(self, 0.088, spread=62, grow=0.080, centre=-1.2, thick=0.012, n=31))]

    def points(self):
        out = [(f"{n}_{i}", (s * 0.145, 0.455, 2.31)) for n in ("Exhaust", "Nitro") for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.74, 0.66, -2.0)), ("Headlight_R", (0.74, 0.66, -2.0)), ("Taillight_L", (-0.74, 0.68, 2.22)), ("Taillight_R", (0.74, 0.68, 2.22)),
                      ("Hood_Cam", (0, 1.03, -1.05)), ("Driver_Cam", (-0.36, 1.02, -0.12))]


CAR = Solenne
