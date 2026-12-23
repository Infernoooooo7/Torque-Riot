"""Fulmine 90: the poster on the bedroom wall. A doorstop wedge, black waistline, slatted flanks and rear
deck, a box-section wing that grows out of the bodywork."""
import numpy as np

import redline_parts as P
from redline_kit import Outline, bend, smax_all, step
from redline_super import Super, ramp


class Fulmine(Super):
    def draw(self):
        self.wheelbase = 2.48
        self.wheel_r, self.wheel_w, self.wheel_x = (0.330, 0.348), (0.250, 0.345), (0.800, 0.815)
        self.arch_r = (0.370, 0.388)
        self.rim_r = (0.226, 0.236)
        self.shape(0.045, hc=[(-2.30, 0.455), (-2.0, 0.525), (-1.5, 0.635), (-1.0, 0.740), (-0.7, 0.80), (0.3, 0.86), (1.2, 0.905), (1.8, 0.915), (2.12, 0.915)],
                   hf=[(-2.30, 0.450), (-2.0, 0.555), (-1.5, 0.695), (-1.24, 0.740), (-0.9, 0.765), (-0.4, 0.79), (0.3, 0.84), (0.8, 0.885), (1.24, 0.915), (1.8, 0.920), (2.12, 0.915)],
                   xf=[(-2.30, 0.66), (-1.24, 0.80), (0, 0.82), (1.24, 0.84), (2.12, 0.84)],
                   w=[(-2.30, 0.925), (-1.8, 0.955), (-1.24, 0.965), (-0.6, 0.955), (0, 0.955), (0.7, 0.975), (1.24, 0.990), (1.8, 0.985), (2.12, 0.965)],
                   yw=[(-2.30, 0.42), (-1.24, 0.515), (0, 0.545), (1.24, 0.575), (2.12, 0.58)],
                   up=0.22, up2=0.16, lo=[(-2.30, 0.10), (2.12, 0.10)], lo2=0.05, drop=1.0,
                   k_top=[(-2.30, 0.018), (-1.24, 0.035), (0, 0.035), (1.24, 0.04), (2.12, 0.018)])
        self.r_waist = 0.006
        self.k_front, self.k_rear, self.k_bottom, self.k_union = 0.10, 0.06, 0.04, 0.014
        self.ends([(0, -2.31), (0.4, -2.295), (0.7, -2.235), (0.9, -2.15), (1.0, -2.06)], [(0.05, 0.10), (0.14, 0.05), (0.26, 0.02), (0.38, 0.0), (0.46, 0.02), (0.8, 0.20)],
                  [(0, 2.12), (0.5, 2.115), (0.8, 2.09), (1.0, 2.05)], [(0.05, -0.12), (0.25, -0.04), (0.42, 0.0), (0.60, -0.005), (0.92, -0.03)])
        self.shape(0.05, rc=[(-1.4, 0.50), (-1.0, 0.715), (-0.6, 0.925), (-0.28, 1.075), (-0.10, 1.115), (0.25, 1.125), (0.7, 1.075), (1.2, 0.99), (1.7, 0.90), (2.1, 0.83)],
                   can_bow=[(-1.0, 0.28), (-0.3, 0.16), (0.2, 0.0), (2.0, -0.05)], can_crown=0.03, belt=0.795,
                   cb=[(-1.4, 0.74), (-0.9, 0.80), (-0.3, 0.835), (0.3, 0.83), (0.8, 0.775), (1.4, 0.70), (2.1, 0.62)], tumble=0.62, tumble2=0.15, k_can=0.03)
        self.screen_end = -0.20
        self.win = (0.838, 0.05, 0.34, 1.0)
        self.can_z = (-1.5, 1.9)
        self.mouths = [(Outline([(-0.52, 0.185), (-0.52, 0.275), (0.52, 0.275), (0.56, 0.185)], 0.015), -2.06)]
        self.intakes = [(Outline([(0.30, 0.375), (0.36, 0.525), (0.80, 0.565), (0.80, 0.42), (0.70, 0.345), (0.40, 0.335)], 0.02), 0.95, 0.74, 0.28, 0.66),
                        (Outline([(0.46, 0.700), (0.60, 0.840), (0.80, 0.850), (0.80, 0.720)], 0.015), 0.95, 0.76, 0.44, 0.70)]
        self.vents = [(Outline([(0.20, -1.60), (0.56, -1.60), (0.60, -1.44), (0.20, -1.44)], 0.012), 0.040)]
        self.rims = (dict(n=5, kind="dish", dish=0.026, spoke=0.044, lip=0.016), dict(n=5, kind="dish", dish=0.070, spoke=0.044, lip=0.024))
        # slim fixed lamps under the edge of the nose
        self.lamp_from = "front"
        self.lamp_o = Outline([(0.56, 0.345), (0.55, 0.405), (0.92, 0.425), (0.94, 0.350)], 0.010)
        self.lamp_push = (-0.010, -0.002, 0.045)
        self.drl = ((-0.016, -0.006, lambda x, y, z: 0.385 - y),)
        self.leds = ((0.640, 0.368), (0.735, 0.370), (0.825, 0.374))
        self.led_half, self.led_roll, self.led_look, self.led_sink = (0.038, 0.010), 2, (0.12, 0.02, -1), 0.034
        self.tail_o = Outline([(-0.2, 0.800), (0.90, 0.800), (0.905, 0.575), (-0.2, 0.575)], 0.02)
        self.tail_push = -0.040
        self.cover_o = Outline([(-0.2, 0.42), (0.56, 0.42), (0.50, 1.66), (-0.2, 1.66)], 0.02)
        self.louvres = (0.58, 0.155, 7, 0.53, 0.05, -10)
        self.door = Outline([(-0.66, 0.205), (-0.76, 0.40), (-0.74, 0.70), (-0.52, 1.0), (0.42, 1.0), (0.40, 0.70), (0.26, 0.40), (0.22, 0.205)], 0.02)
        self.lid = Outline([(0.62, -2.02), (0.72, -0.98), (-0.2, -0.90), (-0.2, -2.02)], 0.03)
        self.fuel = None
        self.split = dict(y=0.118, spread=60, grow=0.018, centre=-1.2, depth=0.26)
        self.skirts = dict(y=0.126, z0=-0.80, z1=0.80, out=0.018)
        self.diff = dict(y=0.120, z=1.70, slope=0.46, x=0.62)
        self.fins = (-0.45, -0.22, 0.22, 0.45)
        self.fin_z = (1.72, 2.07, 0.30)
        self.apron = (0.27, 1.60)
        self.exhausts = ((0.0, 0.330, 2.190, 0.050), (0.125, 0.330, 2.185, 0.056))
        self.mirror = ((0.985, 0.925, -0.50), (0.092, 0.050, 0.060), (0.84, 0.84, -0.54))
        # the black line round the waist
        self.tone = [(lambda x, y, z: smax_all(0.003, np.abs(y - 0.500 - 0.030 * z) - 0.011, 0.5 - x - 9 * step(np.abs(z), 1.9, 2.0)), "trim")]
        # pop-up lids, drawn in the bonnet
        self.pop = Outline([(0.50, -1.98), (0.86, -1.90), (0.86, -1.68), (0.50, -1.74)], 0.02)
        self.head_at, self.tail_at = (0.74, 0.385, -2.20), (0.64, 0.69, 2.10)

    def more(self, m):
        P.gap(m, lambda x, y, z: self.pop(x, z), where=lambda x, y, z: 0.5 - y)
        out = []
        for x0 in (0.50, 0.69):  # square lamps in pairs
            for yy in (0.640, 0.735):
                z = float(self.rear(np.float64(x0 + 0.075), np.float64(yy))) - 0.012
                p = [(x0, yy - 0.032), (x0 + 0.150, yy - 0.032), (x0 + 0.150, yy + 0.032), (x0, yy + 0.032), (x0, yy - 0.032)]
                out.append(P.tube([(x, y, z) for x, y in p], 0.0095, "light_tail", seg=5, caps=False))
        return out

    def aero(self):
        out = [P.wing(1.90, 1.165, 1.84, 0.30, angle=-5, thick=0.09, camber=-0.03, mat="paint", k=7)]
        for s in (-1, 1):
            out.append(P.plate([(1.42, 0.86), (2.10, 0.86), (2.18, 1.130), (2.16, 1.195), (1.88, 1.190), (1.76, 1.12)], "x", s * 0.940, 0.045, "paint"))
        for yy in (0.40, 0.452, 0.504):  # slats across the side intakes
            out.append(P.pair(P.tube([(self.surface_x(yy, z) - 0.006, yy, z) for z in np.linspace(0.33 + 0.35 * abs(yy - 0.45), 0.79, 4)], 0.0085, "paint", seg=4)))
        return out

    def upgrades(self):
        g = P.wing(1.84, 1.195, 2.12, 0.10, angle=-30, thick=0.09, k=7)
        return [("Up_Aero3", g), ("Up_Aero5", super().upgrades()[1][1])]


CAR = Fulmine
