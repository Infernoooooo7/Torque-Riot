"""Nocturne X: track hypercar. A narrow fighter canopy between tall wheel pods, undercut flanks over a
wide carbon floor, a roof scoop with a fin back to a swan-neck wing, and upright blades of light."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, bump, sd_ellipsoid, smax, smax_all, smin, step


class Nocturne(BodyDef):
    def __init__(self):
        super().__init__()
        self.wheelbase = 2.76
        self.wheel_r, self.wheel_w = (0.345, 0.36), (0.28, 0.34)
        self.wheel_x = (0.82, 0.805)
        self.arch_r, self.arch_in = (0.380, 0.395), (0.53, 0.47)
        self.rim_r, self.disc_r = (0.246, 0.256), (0.185, 0.18)
        self.rims = (dict(n=10, kind="twin", dish=0.030, spoke=0.017, open=0.030), dict(n=10, kind="twin", dish=0.046, spoke=0.017, open=0.030))
        self.rim_color = (0.05, 0.05, 0.055)
        self.clear = 0.095
        self.hc = Curve([(-2.45, 0.345), (-2.1, 0.44), (-1.6, 0.55), (-1.2, 0.615), (-0.6, 0.655), (0.4, 0.68), (1.2, 0.70), (1.8, 0.725), (2.35, 0.765)], 0.10)
        self.hf = Curve([(-2.45, 0.375), (-2.15, 0.585), (-1.8, 0.745), (-1.42, 0.805), (-1.05, 0.745), (-0.6, 0.655), (0.1, 0.665), (0.7, 0.79), (1.2, 0.905), (1.5, 0.915), (1.9, 0.86), (2.35, 0.785)], 0.10)
        self.xf = Curve([(-2.45, 0.72), (-1.38, 0.80), (0.0, 0.80), (1.38, 0.80), (2.35, 0.78)], 0.12)
        self.w = Curve([(-2.45, 0.955), (-1.9, 0.985), (-1.38, 0.995), (-0.8, 0.955), (0.0, 0.93), (0.7, 0.965), (1.38, 1.005), (1.9, 0.99), (2.35, 0.95)], 0.10)
        self.yw = Curve([(-2.45, 0.36), (-1.9, 0.60), (-1.38, 0.72), (-0.6, 0.60), (0.1, 0.60), (0.8, 0.72), (1.38, 0.82), (2.35, 0.74)], 0.10)
        self.up, self.up2 = as_curve(0.45), as_curve(0.25)
        self.lo, self.lo2 = Curve([(-2.45, 0.03), (-1.38, 0.03), (-0.7, 0.10), (0.4, 0.10), (1.38, 0.03), (2.35, 0.06)], 0.10), as_curve(0.05)
        self.r_waist = 0.010
        self.k_top = Curve([(-2.45, 0.022), (-1.9, 0.05), (-1.3, 0.08), (0, 0.06), (1.38, 0.09), (1.9, 0.05), (2.35, 0.02)], 0.1)
        self.k_front, self.k_rear, self.k_bottom = 0.20, 0.10, 0.04
        self.nose_x = Curve([(0, -2.44), (0.3, -2.41), (0.6, -2.31), (0.8, -2.20), (1.0, -2.02)], 0.05)
        self.nose_y = Curve([(0.05, 0.03), (0.13, 0.0), (0.24, 0.03), (0.36, 0.02), (0.55, 0.10), (0.8, 0.28)], 0.02)
        self.tail_x = Curve([(0, 2.30), (0.5, 2.29), (0.8, 2.25), (1.0, 2.18)], 0.05)
        self.tail_y = Curve([(0.05, -0.18), (0.25, -0.10), (0.42, -0.03), (0.60, -0.02), (0.78, 0.02)], 0.02)
        self.rc = Curve([(-1.6, 0.40), (-1.15, 0.615), (-0.75, 0.835), (-0.45, 0.960), (-0.12, 1.035), (0.15, 1.050), (0.55, 1.02), (1.1, 0.935), (1.7, 0.84), (2.2, 0.74)], 0.10)
        self.can_bow = Curve([(-1.0, 1.05), (-0.3, 0.75), (0.2, 0.0), (0.8, -0.2), (2.0, -0.6)], 0.15)
        self.can_crown = as_curve(0.20)
        self.belt = as_curve(0.69)
        self.cb = Curve([(-1.5, 0.40), (-1.0, 0.52), (-0.35, 0.605), (0.15, 0.60), (0.7, 0.51), (1.3, 0.34), (2.1, 0.14)], 0.12)
        self.tumble, self.tumble2 = as_curve(0.36), as_curve(0.60)
        self.k_can = Curve([(-1.0, 0.10), (0, 0.14), (1, 0.10)], 0.1)
        self.k_union = 0.030
        self.can_z = (-1.5, 2.15)
        self.side_mods.append(self.undercut)
        self.adds = [(self.snorkel, 0.03)]
        self.cuts = [
            ("mouth", self.mouth, 0.012, "trim", ("grille", lambda x, y, z: -1.99 - z)),
            ("intake", self.intake, 0.012, "trim", ("grille", lambda x, y, z: x - 0.66)),
            ("scoop", self.scoop, 0.007, "trim"),
            ("gill", self.gill, 0.008, "trim"),
            ("diffuser", self.diffuser, 0.012, "carbon"),
            ("tail", self.tail_box, 0.012, "trim", ("grille", lambda x, y, z: z - 2.19)),
        ]
        self.cab = {"z": (-0.95, 0.42), "dash": (-0.50, 0.700), "seat_z": -0.05, "seat_x": 0.27, "head": 0.90, "belt": 0.69, "floor": 0.17, "half": 0.50}

    # ---- sculpture
    @staticmethod
    def undercut(y, z):
        """Between the wheel pods the flank is hollowed right back to the tub."""
        a = step(z, -0.98, -0.55) * (1 - step(z, 0.55, 0.98))
        t = (0.555 + 0.10 * z) - y
        return -0.150 * a * step(t, 0.0, 0.17)

    @staticmethod
    def snorkel(x, y, z):
        """Roof scoop: a slim pod that melts back into the spine."""
        r = 1.0 + 0.0 * z
        return smax(sd_ellipsoid(x, y, z, (0, 1.035, 0.45), (0.135, 0.092, 0.80 * r)), 0.02 - z, 0.012)

    def scoop(self, x, y, z):
        return np.maximum(sd_ellipsoid(x, y, z, (0, 1.040, 0.45), (0.115, 0.070, 0.78)), z - 0.16)

    _mouth = Outline([(0.22, 0.155), (0.36, 0.345), (0.60, 0.455), (0.875, 0.475), (0.90, 0.20), (0.84, 0.150)], 0.03)
    _intake = Outline([(0.30, 0.42), (0.52, 0.66), (0.80, 0.755), (0.875, 0.60), (0.865, 0.36), (0.74, 0.27), (0.42, 0.27)], 0.04)

    def mouth(self, x, y, z):
        return np.maximum(self._mouth(x, y), z + 1.96)

    def intake(self, x, y, z):
        return smax(self._intake(z, y), 0.90 - 0.28 * step(z, 0.25, 0.70) - x, 0.03)

    def gill(self, x, y, z):
        """Louvres over the front wheels."""
        s = np.abs((z + 1.40 + 0.35 * (x - 0.77) + 0.04) % 0.08 - 0.04) - 0.024
        return smax_all(0.008, s, np.abs(z + 1.40) - 0.158, np.abs(x - 0.765) - 0.085, self.top(x, z) - 0.028 - y)

    @staticmethod
    def diffuser(x, y, z):
        return smax(y - 0.095 - (z - 1.66) * 0.60, x - 0.74, 0.02)

    def tail_box(self, x, y, z):
        return smax_all(0.02, np.abs(y - 0.605) - 0.082, x - 0.80, 2.165 - z)

    # ---- surfaces
    def screen(self, x, y, z):
        """One bubble: screen and side windows without a pillar."""
        low = 0.745 + 0.02 * step(z, -0.4, 0.4) - y
        front = smax(self.on_canopy(x, y, z) + 0.004, z + 0.10 - 0.25 * (1.05 - y), 0.03)
        return smax_all(0.05, front, np.where(z < -0.75, -0.02, low), z - 0.02)

    def window(self, x, y, z):
        q = self.pillar(x, y, z)
        return smax_all(0.05, 0.045 - q, self.on_canopy(x, y, z) + 0.004, 0.762 - y, z - 0.42 + 0.9 * (y - 0.80), 0.045 - z + 0.0 * y)

    def detail(self, m):
        extra = []
        P.glaze(self, m, [self.screen, self.window], band=0.020)
        # upright blades of light on the nose of each pod
        lamp = lambda x, y, z: smax_all(0.012, np.abs(x - 0.845 - 0.10 * (y - 0.55)) - 0.034, np.abs(y - 0.580) - 0.088, z + 1.7)  # noqa: E731
        src = P.patch(m, lambda x, y, z: (z < -1.75) & (y > 0.45) & (y < 0.72) & (x > 0.72))
        extra.append(P.pod(m, lamp, (-0.006, -0.010, 0.050)))
        extra.append(P.strip(m, lamp, -0.5, 0.0, 0.006, "light_drl", src=src, where=lambda x, y, z: np.abs(x - 0.866 - 0.10 * (y - 0.55)) - 0.0065))
        for y in (0.535, 0.580, 0.625):
            x = 0.832 + 0.10 * (y - 0.55)
            extra.append(P.led((x, y, self.surface_z(x, y) + 0.030), (0.013, 0.017), look=(0.10, 0.20, -1)))
        # carbon: engine deck, spine and everything low
        P.region(m, lambda x, y, z: smax_all(0.04, np.abs(x) - 0.52 + 0.05 * step(z, 0.5, 1.8), 0.62 - z, 0.62 - y, z - 2.12), "carbon")
        P.region(m, lambda x, y, z: smax_all(0.03, x - 0.42 - 0.12 * (z + 1.7), 0.36 - y, z + 1.42, -2.36 - z), "carbon")
        P.region(m, lambda x, y, z: y - 0.170 - 0.06 * step(z, 1.4, 2.0), "carbon")
        P.shut_lines(self, m, Outline([(-0.72, 0.19), (-0.80, 0.42), (-0.70, 0.66), (-0.55, 0.95), (0.26, 0.95), (0.30, 0.62), (0.24, 0.40), (0.20, 0.19)], 0.06))
        P.gap(m, lambda x, y, z: z + 1.02 + 0.25 * (x - 0.7), where=lambda x, y, z: np.maximum(0.44 - x, 0.42 - y))
        P.gap(m, lambda x, y, z: z - 0.98, where=lambda x, y, z: np.maximum(0.50 - x, 0.50 - y))
        return extra

    def parts(self):
        z = lambda x, y: float(self.front(np.float64(abs(x)), np.float64(y)))  # noqa: E731
        out = [P.splitter(self, 0.080, spread=64, grow=0.075, centre=-1.2, depth=0.42, n=35), P.skirt(self, 0.100, -0.92, 0.92, out=0.165, inner=0.55, thick=0.014)]
        out.append(P.pair(P.plate([(-0.90, 0.100), (-0.55, 0.100), (-0.60, 0.19), (-0.86, 0.23)], "x", 0.965, 0.010, "carbon")))
        front = P.wing(1.10, 0.285, -2.36, 0.24, angle=-7, thick=0.08, camber=0.04, sweep=0.10, droop=0.03, k=9)  # front wing under the nose
        out.append(front)
        for x in (0.24, 0.56):
            out.append(P.pair(P.plate([(-2.36, 0.10), (-2.02, 0.10), (-2.06, 0.34), (-2.26, 0.32)], "x", x, 0.010, "carbon")))
        # swan-neck wing and fin
        w = P.wing(1.86, 1.115, 2.00, 0.33, angle=-9, thick=0.10, sweep=-0.03, k=11)
        w.add(P.wing(1.86, 1.170, 2.285, 0.12, angle=-28, thick=0.09, sweep=-0.03, k=11))
        for s in (-1, 1):
            w.add(P.plate([(1.92, 1.00), (2.40, 1.02), (2.43, 1.26), (2.06, 1.22), (1.93, 1.12)], "x", s * 0.93, 0.010, "carbon"))
            w.add(P.plate([(1.72, 0.74), (1.92, 0.75), (1.98, 1.02), (2.10, 1.15), (2.20, 1.16), (2.18, 1.20), (2.04, 1.20), (1.86, 1.06)], "x", s * 0.36, 0.014, "carbon"))
        out.append(w)
        out.append(P.plate([(0.70, 1.02), (1.30, 1.075), (2.02, 1.105), (2.06, 1.09), (2.10, 0.76), (1.3, 0.86)], "x", 0.0, 0.012, "carbon"))
        # tail: two thin blades of light a side, a pair of high pipes
        for s in (-1, 1):
            for yy in (0.640, 0.572):
                out.append(P.tube([(s * x, yy, float(self.rear(np.float64(x), np.float64(yy))) - 0.018) for x in np.linspace(0.30, 0.775, 5)], 0.0085, "light_tail", seg=5))
            out.append(P.exhaust_tip(s * 0.075, 0.605, 2.315, 0.060, 0.16, seg=20))
        for x in (-0.60, -0.36, -0.12, 0.12, 0.36, 0.60):
            out.append(P.plate([(1.72, 0.085), (2.24, 0.100), (2.34, 0.20), (2.30, 0.42), (1.98, 0.24)], "x", x, 0.011, "carbon"))
        out.append(P.pair(P.mirror((0.90, 0.865, -0.62), (0.095, 0.045, 0.060), arm_to=(0.60, 0.755, -0.60))))
        return out

    def upgrades(self):
        dive = Mesh()
        for yy, k in ((0.30, 0.0), (0.40, 0.03)):
            dive.add(P.pair(P.plate([(0.90, -2.13 + k), (1.065, -1.86 + k), (0.93, -1.80 + k)], "y", yy, 0.008, "carbon")))
        return [("Up_Aero3", dive), ("Up_Aero5", P.splitter(self, 0.064, spread=66, grow=0.125, centre=-1.2, thick=0.010, n=35))]

    def points(self):
        out = [(f"{n}_{i}", (s * 0.075, 0.605, 2.32)) for n in ("Exhaust", "Nitro") for i, s in enumerate((-1, 1))]
        return out + [("Headlight_L", (-0.85, 0.58, -2.08)), ("Headlight_R", (0.85, 0.58, -2.08)), ("Taillight_L", (-0.55, 0.605, 2.26)), ("Taillight_R", (0.55, 0.605, 2.26)),
                      ("Hood_Cam", (0, 0.92, -1.0)), ("Driver_Cam", (0.0, 0.92, -0.15))]


CAR = Nocturne
