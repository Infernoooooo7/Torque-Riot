"""Sirocco LMH: an endurance racer with a number plate. Flat pontoons over the wheels, a pod of a cabin,
a shark fin to the tail, claws of light and a wing as wide as the car."""
import numpy as np

import redline_parts as P
from redline_kit import Mesh, Outline, bend, sd_ellipsoid, smax, smax_all, step
from redline_super import Super, ramp


class Sirocco(Super):
    def draw(self):
        self.wheelbase = 2.86
        self.wheel_r, self.wheel_w, self.wheel_x = (0.350, 0.360), (0.285, 0.345), (0.835, 0.830)
        self.arch_r = (0.384, 0.396)
        self.rim_r = (0.250, 0.258)
        self.clear = 0.090
        self.shape(0.09, hc=[(-2.46, 0.30), (-2.1, 0.36), (-1.6, 0.47), (-1.1, 0.565), (-0.6, 0.64), (0.4, 0.68), (1.2, 0.70), (1.9, 0.72), (2.42, 0.74)],
                   hf=[(-2.46, 0.36), (-2.2, 0.56), (-1.85, 0.735), (-1.43, 0.795), (-1.0, 0.765), (-0.5, 0.70), (0.2, 0.69), (0.8, 0.775), (1.43, 0.855), (1.9, 0.83), (2.42, 0.745)],
                   xf=[(-2.46, 0.70), (-1.43, 0.72), (0, 0.76), (1.43, 0.74), (2.42, 0.76)],
                   w=[(-2.46, 0.985), (-1.9, 1.005), (-1.43, 1.010), (-0.8, 0.990), (0, 0.985), (0.8, 0.995), (1.43, 1.015), (2.0, 1.0), (2.42, 0.96)],
                   yw=[(-2.46, 0.36), (-1.43, 0.66), (-0.4, 0.58), (0.4, 0.60), (1.43, 0.74), (2.42, 0.68)],
                   up=0.35, up2=0.50, lo=[(-2.46, 0.03), (-1.43, 0.03), (-0.7, 0.07), (0.4, 0.08), (1.43, 0.03), (2.42, 0.06)], lo2=0.05, drop=0.8,
                   k_top=[(-2.46, 0.022), (-1.9, 0.05), (-1.43, 0.07), (0, 0.06), (1.43, 0.08), (2.42, 0.02)])
        self.r_waist = 0.015
        self.k_front, self.k_rear, self.k_bottom, self.k_union = 0.20, 0.10, 0.04, 0.045
        self.ends([(0, -2.40), (0.3, -2.42), (0.65, -2.42), (0.85, -2.33), (1.0, -2.14)], [(0.05, 0.03), (0.12, 0.0), (0.24, 0.05), (0.40, 0.08), (0.60, 0.18), (0.8, 0.34)],
                  [(0, 2.38), (0.5, 2.375), (0.8, 2.34), (1.0, 2.26)], [(0.05, -0.18), (0.25, -0.10), (0.42, -0.03), (0.60, -0.02), (0.78, 0.02)])
        self.shape(0.10, rc=[(-1.55, 0.40), (-1.05, 0.655), (-0.65, 0.880), (-0.35, 1.000), (-0.02, 1.070), (0.25, 1.080), (0.7, 1.035), (1.3, 0.93), (1.9, 0.82), (2.4, 0.71)],
                   can_bow=[(-1.0, 1.0), (-0.3, 0.70), (0.2, 0.0), (0.8, -0.3), (2.2, -0.7)], can_crown=0.20, belt=0.72,
                   cb=[(-1.4, 0.44), (-0.9, 0.57), (-0.35, 0.655), (0.15, 0.650), (0.7, 0.55), (1.3, 0.38), (2.3, 0.14)], tumble=0.34, tumble2=0.60, k_can=0.13)
        self.can_z = (-1.45, 2.25)
        self.screen_end = -0.02
        self.win = (0.785, 0.02, 0.44, 0.7)
        self.side_mods.append(self.waist)
        self.adds = [(self.scoop_pod, 0.03)]
        self.mouths = [(Outline([(0.16, 0.135), (0.22, 0.235), (0.50, 0.300), (0.70, 0.300), (0.74, 0.20), (0.70, 0.135)], 0.03), -2.05)]
        self.intakes = [(Outline([(0.36, 0.42), (0.52, 0.61), (0.84, 0.665), (0.92, 0.54), (0.88, 0.36), (0.74, 0.30), (0.46, 0.30)], 0.04), 0.95, 0.70, 0.36, 0.76)]
        self.outlets = [(Outline([(0.30, 0.52), (0.30, 0.64), (0.80, 0.66), (0.84, 0.52)], 0.03), 2.22)]
        self.rims = (dict(n=12, kind="multi", dish=0.026, spoke=0.026), dict(n=12, kind="multi", dish=0.036, spoke=0.026))
        self.lamp_o = Outline([(0.62, -2.27), (0.66, -1.98), (0.76, -1.80), (0.88, -1.84), (0.93, -2.04), (0.90, -2.22)], 0.03)
        self.lamp_min_y = 0.34
        self.lamp_push = (-0.004, -0.050, 0.050)
        self.drl = ()
        self.leds = ((0.79, -2.115),)
        self.led_half = (0.045, 0.012)
        self.tail_o = None
        self.cover_o = self.louvres = None
        self.door = Outline([(-0.76, 0.205), (-0.82, 0.42), (-0.72, 0.62), (-0.55, 1.0), (0.34, 1.0), (0.36, 0.62), (0.28, 0.42), (0.24, 0.205)], 0.06)
        self.lid = self.fuel = None
        self.split = dict(y=0.078, spread=62, grow=0.060, centre=-1.2, depth=0.44)
        self.skirts = dict(y=0.100, z0=-0.94, z1=0.96, out=0.045)
        self.diff = dict(y=0.095, z=1.76, slope=0.56, x=0.76)
        self.fins = (-0.62, -0.38, -0.13, 0.13, 0.38, 0.62)
        self.fin_z = (1.82, 2.36, 0.36)
        self.apron = (0.30, 2.0)
        self.exhausts = ((0.0, 0.590, 2.385, 0.070),)
        self.mirror = ((0.80, 0.885, -0.74), (0.085, 0.045, 0.060), (0.56, 0.755, -0.72))
        self.cab = {"z": (-0.95, 0.46), "dash": (-0.50, 0.730), "seat_z": -0.02, "seat_x": 0.29, "head": 0.92, "belt": 0.72, "floor": 0.17, "half": 0.54}
        self.hood_at, self.driver_at = (0, 0.94, -0.98), (-0.05, 0.93, -0.12)
        # livery: a dark spine from nose to tail, dark sides below a rising line
        self.tone = [(lambda x, y, z: smax_all(0.04, x - 0.36 - 0.10 * step(z, -1.2, -2.4) - 0.10 * step(z, 0.6, 2.2), 0.40 - y, -2.6 - z, np.maximum(z + 0.80, -9.0) * np.where(z < 0.2, 1.0, -1.0) + np.where(z < 0.2, 0.0, 0.55)), "carbon"),
                     (lambda x, y, z: smax_all(0.03, y - 0.40 - 0.07 * z, np.abs(z) - 1.0), "carbon")]
        self.head_at, self.tail_at = (0.78, 0.56, -2.18), (0.88, 0.62, 2.33)

    @staticmethod
    def waist(y, z):
        a = step(z, -0.98, -0.50) * (1 - step(z, 0.55, 0.98))
        t = 0.56 + 0.07 * z - y
        return -a * 0.090 * (ramp(t / 0.16) - ramp((0.24 - y) / 0.08))

    @staticmethod
    def scoop_pod(x, y, z):
        return smax(sd_ellipsoid(x, y, z, (0, 1.060, 0.55), (0.150, 0.085, 0.85)), 0.06 - z, 0.012)

    def finish(self):
        self.cuts = [("scoop", lambda x, y, z: np.maximum(sd_ellipsoid(x, y, z, (0, 1.066, 0.55), (0.128, 0.064, 0.83)), z - 0.24), 0.007, "trim"),
                     ("gill", self.gill, 0.008, "trim")]
        super().finish()

    def gill(self, x, y, z):
        s = np.abs((z + 1.43 + 0.05) % 0.10 - 0.05) - 0.030
        return smax_all(0.008, s, np.abs(z + 1.43) - 0.20, np.abs(x - 0.74) - 0.10, self.top(x, z) - 0.028 - y)

    def more(self, m):
        out = []
        for k in range(3):  # three claws in each lamp
            x0 = 0.690 + 0.075 * k
            pts = [(x0, -2.185 + 0.02 * k), (x0 + 0.022, -2.07 + 0.02 * k), (x0 + 0.020, -1.945 + 0.02 * k)]
            out.append(P.tube([(x, self.surface_y(x, z) - 0.030, z) for x, z in pts], 0.0095, "light_drl", seg=5))
        return out

    def aero(self):
        w = P.wing(1.96, 0.985, 2.10, 0.32, angle=-9, thick=0.10, sweep=0.0, k=11)
        w.add(P.wing(1.96, 1.045, 2.345, 0.12, angle=-30, thick=0.09, k=11))
        ends = Mesh()
        for s in (-1, 1):
            w.add(P.plate([(1.78, 0.70), (2.40, 0.62), (2.46, 0.80), (2.48, 1.10), (2.16, 1.08), (2.00, 0.90)], "x", s * 0.975, 0.014, "carbon"))
            ends.add(P.tube([(s * 0.985, 0.70, 2.425), (s * 0.985, 0.86, 2.460), (s * 0.985, 1.05, 2.475)], 0.011, "light_tail", seg=5))
            w.add(P.plate([(1.90, 0.74), (2.06, 0.74), (2.16, 0.90), (2.26, 1.00), (2.10, 1.00)], "x", s * 0.36, 0.014, "carbon"))
        fin = P.plate([(0.90, 1.05), (1.50, 1.120), (2.16, 1.155), (2.22, 1.02), (2.20, 0.74), (1.4, 0.88)], "x", 0.0, 0.016, "paint")
        nose = P.wing(1.30, 0.245, -2.38, 0.20, angle=-8, thick=0.08, camber=0.04, sweep=0.0, k=7)
        return [w, ends, fin, nose]

    def upgrades(self):
        g = P.wing(1.94, 1.115, 2.410, 0.10, angle=-42, thick=0.09, k=9)
        dive = Mesh()
        for yy, k in ((0.30, 0.0), (0.41, 0.04)):
            x = self.surface_x(yy, -2.10)
            dive.add(P.pair(P.plate([(x - 0.08, -2.24 + k), (x + 0.075, -1.98 + k), (x - 0.02, -1.92 + k)], "y", yy, 0.009, "carbon")))
        return [("Up_Aero3", g), ("Up_Aero5", dive)]


CAR = Sirocco
