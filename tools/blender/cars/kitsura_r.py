"""Kitsura R: all-wheel-drive coupe. Square-shouldered and blunt: a closed nose over a mouth that widens
downwards between two fangs, slashed lamps, vented
bonnet, boxed arches that run into a hard shoulder line, notchback roof and a fixed wing."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, smax, smax_all, smin, step


class Kitsura(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.76
        self.wheel_r, self.wheel_w = (0.352, 0.352), (0.27, 0.29)
        self.wheel_x = (0.805, 0.80)
        self.arch_r, self.arch_in = (0.390, 0.390), (0.52, 0.50)
        self.rim_r, self.disc_r = (0.256, 0.256), (0.19, 0.185)
        self.rims = (dict(n=7, kind="y", dish=0.030, spoke=0.030), dict(n=7, kind="y", dish=0.038, spoke=0.030))
        self.clear = 0.125
        self.hc = Curve([(-2.35, 0.745), (-2.0, 0.835), (-1.5, 0.905), (-1.0, 0.95), (-0.6, 0.975), (0.6, 0.985), (1.4, 0.985), (1.9, 0.985), (2.3, 0.985)], 0.08)
        self.hf = Curve([(-2.35, 0.75), (-2.0, 0.86), (-1.6, 0.935), (-1.38, 0.95), (-0.9, 0.94), (0.0, 0.93), (0.7, 0.955), (1.2, 1.005), (1.6, 1.01), (2.3, 0.965)], 0.08)
        self.xf = Curve([(-2.35, 0.72), (-1.38, 0.80), (0.0, 0.80), (1.38, 0.82), (2.3, 0.80)], 0.12)
        self.w = Curve([(-2.35, 0.915), (-1.8, 0.955), (-1.38, 0.965), (-0.8, 0.930), (0.2, 0.915), (0.75, 0.945), (1.38, 0.975), (1.9, 0.965), (2.3, 0.93)], 0.08)
        self.yw = Curve([(-2.35, 0.72), (-1.6, 0.815), (-0.5, 0.825), (0.6, 0.845), (1.38, 0.885), (2.3, 0.885)], 0.10)
        self.up, self.up2 = as_curve(0.65), as_curve(0.20)
        self.lo, self.lo2 = Curve([(-2.35, 0.03), (-1.38, 0.03), (0, 0.075), (1.38, 0.03), (2.3, 0.03)], 0.12), as_curve(0.05)
        self.r_waist = 0.009
        self.k_top = Curve([(-2.35, 0.025), (-1.8, 0.035), (-1.2, 0.05), (0, 0.06), (1.38, 0.06), (1.9, 0.03), (2.3, 0.02)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.15, 0.13, 0.05
        self.nose_x = Curve([(0, -2.345), (0.3, -2.325), (0.6, -2.27), (0.8, -2.18), (1.0, -2.03)], 0.04)
        self.nose_y = Curve([(0.05, 0.09), (0.16, 0.025), (0.28, 0.0), (0.50, 0.012), (0.70, 0.012), (0.77, 0.03), (0.95, 0.14)], 0.016)
        self.tail_x = Curve([(0, 2.28), (0.4, 2.27), (0.7, 2.24), (0.9, 2.17), (1.0, 2.10)], 0.04)
        self.tail_y = Curve([(0.05, -0.18), (0.2, -0.08), (0.38, 0.0), (0.54, 0.0), (0.60, -0.03), (0.88, -0.02), (0.98, 0.02)], 0.014)
        self.rc = Curve([(-1.05, 0.72), (-0.64, 0.95), (-0.26, 1.18), (-0.04, 1.285), (0.2, 1.335), (0.55, 1.335), (0.9, 1.275), (1.25, 1.125), (1.55, 0.985), (1.9, 0.82)], 0.065)
        self.can_bow = Curve([(-0.7, 0.36), (0.0, 0.25), (0.4, 0.0), (1.0, -0.12), (1.8, -0.22)], 0.12)
        self.can_crown = as_curve(0.075)
        self.belt = as_curve(0.955)
        self.cb = Curve([(-1.0, 0.70), (-0.4, 0.80), (0.2, 0.815), (0.9, 0.775), (1.5, 0.66), (1.9, 0.56)], 0.10)
        self.tumble, self.tumble2 = as_curve(0.40), as_curve(0.28)
        self.k_can = Curve([(-0.6, 0.05), (0.2, 0.08), (1.3, 0.07)], 0.1)
        self.k_union = 0.018
        self.can_z = (-1.0, 1.85)
        self.top_mods.append(self.bonnet)
        self.side_mods += [self.boxes, self.flank]
        self.cuts = [
            ("mouth", self.mouth, 0.012, "trim", ("grille", lambda x, y, z: -self.front(x, y) + z - 0.105)),
            ("cheek", self.cheek, 0.010, "trim", ("grille", lambda x, y, z: -2.05 - z)),
            ("nostril", self.nostril, 0.009, "trim", ("grille", lambda x, y, z: y - self.top(x, z) + 0.030)),
            ("fin", self.fin, 0.010, "trim"),
            ("diffuser", self.diffuser, 0.012, "trim"),
        ]
        self.cab = {"z": (-0.55, 1.20), "dash": (-0.12, 0.965), "seat_z": 0.40, "seat_x": 0.37, "head": 1.16, "belt": 0.955, "floor": 0.26, "half": 0.72}

    # ---- sculpture
    def boxes(self, y, z):
        """Boxed arches: wide shoulders over each wheel that end in a hard vertical fold."""
        out = 0.0
        for i in (0, 1):
            dz = np.abs(z - self.axle[i])
            out = out + 0.026 * (1 - step(dz, 0.46, 0.56)) * step(y, 0.20, 0.40)
        return out

    @staticmethod
    def flank(y, z):
        a = step(z, -0.88, -0.60) * (1 - step(z, 0.62, 0.90))
        t = (0.565 + 0.13 * z) - y
        return -0.030 * a * (step(t, 0.0, 0.065) - step(t, 0.12, 0.32))

    @staticmethod
    def bonnet(x, z):
        a = step(-z, 0.65, 0.95) * (1 - step(-z, 2.0, 2.3))
        e = 0.40 + 0.10 * (z + 1.4)
        return 0.024 * a * step(e - x, 0.0, 0.045) - 0.012 * a * step(0.13 - x, 0.0, 0.05)

    _mouth = Outline([(-0.64, 0.190), (-0.585, 0.33), (-0.36, 0.495), (0.36, 0.495), (0.585, 0.33), (0.64, 0.190)], 0.025)
    _cheek = Outline([(0.70, 0.225), (0.755, 0.46), (0.865, 0.50), (0.875, 0.25)], 0.02)
    _nostril = Outline([(0.17, -1.72), (0.33, -1.60), (0.33, -1.34), (0.17, -1.42)], 0.018)
    _fin = Outline([(-0.905, 0.42), (-0.885, 0.70), (-0.80, 0.72), (-0.815, 0.43)], 0.02)
    _lamp = Outline([(0.545, 0.640), (0.560, 0.700), (0.75, 0.745), (0.965, 0.80), (0.965, 0.725), (0.80, 0.655), (0.70, 0.625)], 0.012)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z - self.front(x, y) - 0.13)

    def cheek(self, x, y, z):
        return np.maximum(self._cheek(x, y), z + 2.02)

    def nostril(self, x, y, z):
        return np.maximum(np.maximum(self._nostril(x, z), 0.6 - y), self.top(x, z) - 0.038 - 0.10 * (z + 1.34) - y)

    def fin(self, x, y, z):
        return np.maximum(self._fin(z, y), self.side(y, z) - 0.035 - x)

    @staticmethod
    def diffuser(x, y, z):
        return smax(y - 0.125 - (z - 1.86) * 0.60, x - 0.52, 0.02)

    # ---- surfaces
    def screen(self, x, y, z):
        return smax_all(0.025, self.pillar(x, y, z) + 0.020, self.on_canopy(x, y, z) + 0.004, z + 0.03 - 0.10 * x * x)

    def back(self, x, y, z):
        return smax_all(0.045, self.pillar(x, y, z) + 0.045, self.on_canopy(x, y, z) + 0.012, 0.86 - z)

    def sidewin(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.022, 0.030 - q, self.on_canopy(x, y, z), 0.985 - y, z - 1.03 + 0.75 * np.abs(y - 1.06))

    def lamp(self, x, y, z):
        return np.maximum(self._lamp(np.abs(x), y), z + 1.75)

    def tail_block(self, x, y, z, i):
        """Two nested chevrons a side, pointing outwards."""
        ax = np.abs(x) + 0.95 * np.abs(y - 0.755)
        wide = 0.024 if i else 0.034
        return smax_all(0.008, np.abs(ax - (0.875 - 0.135 * i)) - wide, np.abs(y - 0.755) - 0.066, 1.9 - z)

    def detail(self, m):
        extra = []
        P.glaze(self, m, [self.screen, self.back, self.sidewin], band=0.018,
                black=lambda x, y, z: smax_all(0.02, np.abs(self.pillar(x, y, z)) - 0.05, self.on_canopy(x, y, z) + 0.004, 0.99 - y, z - 0.98))
        P.region(m, lambda x, y, z: np.maximum(np.abs(z - 0.58 - 0.12 * (y - 0.9)) - 0.030, self.sidewin(x, y, z) - 0.015), "trim", only=("glass",))
        src = P.patch(m, lambda x, y, z: (z < -1.7) & (y > 0.58) & (y < 0.86) & (x > 0.5))
        extra.append(P.pod(m, self.lamp, (-0.004, -0.004, 0.050)))
        extra.append(P.strip(m, self.lamp, -0.018, -0.006, 0.006, "light_drl", src=src, where=lambda x, y, z: y - 0.655 - 0.33 * np.maximum(x - 0.68, 0)))
        for x in (0.655, 0.745, 0.835):
            y = 0.690 + 0.27 * (x - 0.655)
            extra.append(P.led((x, y, self.surface_z(x, y) + 0.032), (0.030, 0.013), look=(0.14, 0.03, -1), roll=14))
        # tail: black band with two chevrons a side
        src = P.patch(m, lambda x, y, z: (z > 1.9) & (y > 0.6) & (y < 0.9))
        sel = P.region(m, lambda x, y, z: smax_all(0.02, np.abs(y - 0.755) - 0.092, np.abs(x) - 0.905, 1.9 - z), "trim")
        P.lift(m, sel, 0.0, "trim", "trim", push=(0, 0, -0.022))
        for i in range(2):
            extra.append(P.strip(m, lambda x, y, z, i=i: self.tail_block(x, y, z, i), -0.5, 0.0, 0.004, "light_tail", src=src))
        P.region(m, lambda x, y, z: smax_all(0.03, y - 0.36, 2.0 - z), "trim")
        P.region(m, lambda x, y, z: y - 0.195, "trim")
        P.shut_lines(self, m, Outline([(-0.62, 0.23), (-0.70, 0.45), (-0.70, 0.85), (-0.58, 1.25), (0.64, 1.25), (0.64, 0.85), (0.60, 0.50), (0.50, 0.23)], 0.05),
                     Outline([(-0.66, -2.20), (-0.76, -1.70), (-0.78, -0.52), (0.78, -0.52), (0.76, -1.70), (0.66, -2.20)], 0.05), Outline([(-0.70, 1.58), (-0.72, 2.6), (0.72, 2.6), (0.70, 1.58)], 0.05),
                     hood_z=-0.55, hood_y=0.72, boot_y=0.90, fuel=(1.40, 0.845))
        P.gap(m, lambda x, y, z: y - 0.60, where=lambda x, y, z: smax(0.78 - x, np.abs(z + 1.96) - 0.19, 0.01))
        P.gap(m, lambda x, y, z: y - 0.585, where=lambda x, y, z: smax(0.78 - x, np.abs(z - 1.98) - 0.20, 0.01))
        return extra

    def parts(self):
        z = lambda x, y: float(self.front(np.float64(abs(x)), np.float64(y)))  # noqa: E731
        out = [P.splitter(self, 0.115, spread=56, grow=0.040, centre=-1.1, mat="trim", n=29), P.skirt(self, 0.145, -0.90, 0.90, out=0.035, mat="trim")]
        out.append(P.tube([(x, 0.300, z(x, 0.300) + 0.060) for x in np.linspace(-0.58, 0.58, 7)], 0.010, "trim", seg=5))
        for s in (-1, 1):  # fangs
            tooth = [[(s * x + s * dx, y, z(x, y) + dz) for dx, dz in ((-0.016, 0.03), (0.0, 0.004), (0.016, 0.03), (0.0, 0.07))] for x, y in ((0.300, 0.505), (0.335, 0.34), (0.360, 0.185))]
            out.append(P.orient_out(P.loft(tooth, "paint", smooth=40)))
        for x in (0.43, 0.555):
            out.append(P.pair(P.exhaust_tip(x + 0.12, 0.275, 2.27, 0.050, 0.14, seg=18)))
        out.append(P.pair(P.mirror((1.00, 1.055, -0.38), (0.100, 0.064, 0.064), arm_to=(0.85, 0.975, -0.40))))
        out.append(P.handle(self, 0.805, 0.38, 0.54))
        out.append(P.rear_wing(1.62, 1.215, 1.98, 0.23, 0.62, 0.965, angle=-6, ends=True, mat="trim"))
        for x in (-0.36, -0.12, 0.12, 0.36):
            out.append(P.plate([(1.90, 0.12), (2.16, 0.145), (2.215, 0.29), (1.95, 0.17)], "x", x, 0.012, "trim"))
        return out

    def upgrades(self):
        w = P.wing(1.60, 1.285, 2.04, 0.15, angle=-20, thick=0.09, k=9, mat="trim")
        return [("Up_Aero3", w), ("Up_Aero5", P.splitter(self, 0.095, spread=58, grow=0.095, centre=-1.1, thick=0.012, mat="trim", n=29))]

    def points(self):
        out = [(f"{n}_{i}", (s * 0.61, 0.275, 2.28)) for n in ("Exhaust", "Nitro") for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.74, 0.71, -2.18)), ("Headlight_R", (0.74, 0.71, -2.18)), ("Taillight_L", (-0.68, 0.755, 2.23)), ("Taillight_R", (0.68, 0.755, 2.23)),
                      ("Hood_Cam", (0, 1.13, -0.85)), ("Driver_Cam", (-0.37, 1.11, 0.30))]


CAR = Kitsura
