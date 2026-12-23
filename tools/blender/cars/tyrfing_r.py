"""Tyrfing R: a northern track weapon. Visor glass round a teardrop cabin, short nose, a huge forward-swept
wing on swan necks, dive planes, and twin brackets of light at the tail."""
import numpy as np

import redline_parts as P
from redline_kit import Curve, Mesh, Outline, bend, smax_all, smin, step
from redline_super import Super, ramp


class TyrfingR(Super):
    long_tail = 0.0

    def draw(self):
        e = self.long_tail
        self.wheelbase = 2.70
        self.wheel_r, self.wheel_w = (0.345, 0.365), (0.265, 0.345)
        self.wheel_x = (0.825, 0.830)
        self.arch_r = (0.383, 0.402)
        self.rim_r = (0.258, 0.272)
        self.shape(hc=[(-2.24, 0.42), (-2.0, 0.535), (-1.65, 0.665), (-1.35, 0.755), (-1.0, 0.82), (-0.5, 0.86), (0.4, 0.87), (1.2, 0.860), (1.8, 0.835), (2.22 + e, 0.800 - e * 0.4)],
                   hf=[(-2.24, 0.425), (-2.0, 0.60), (-1.68, 0.775), (-1.38, 0.835), (-1.05, 0.80), (-0.6, 0.74), (0.0, 0.76), (0.5, 0.85), (1.0, 0.945), (1.38, 0.965), (1.8, 0.905), (2.22 + e, 0.805 - e * 0.5)],
                   xf=[(-2.24, 0.62), (-1.35, 0.79), (0.0, 0.80), (1.35, 0.82), (2.2, 0.80)],
                   w=[(-2.24, 0.945), (-1.8, 0.985), (-1.35, 0.998), (-0.75, 0.955), (-0.1, 0.945), (0.6, 0.985), (1.35, 1.025), (1.85, 1.01), (2.22 + e, 0.965 - e * 0.3)],
                   yw=[(-2.24, 0.46), (-1.75, 0.68), (-1.35, 0.765), (-0.9, 0.70), (-0.2, 0.66), (0.5, 0.74), (1.0, 0.83), (1.35, 0.855), (2.2, 0.80)],
                   up=0.42, up2=0.35, lo=[(-2.24, 0.05), (-1.35, 0.04), (-0.6, 0.12), (0.4, 0.14), (1.35, 0.04), (2.2, 0.10)], lo2=0.05, drop=0.8,
                   k_top=[(-2.24, 0.025), (-1.9, 0.045), (-1.35, 0.09), (0, 0.10), (1.35, 0.12), (1.9, 0.06), (2.2, 0.025)])
        self.k_front, self.k_rear = 0.26, 0.16
        self.ends([(0, -2.235), (0.25, -2.215), (0.6, -2.125), (0.8, -2.015), (1.0, -1.82)], [(0.05, 0.06), (0.13, 0.03), (0.22, 0.05), (0.34, 0.025), (0.44, 0.0), (0.8, 0.14)],
                  [(0, 2.20 + e), (0.4, 2.19 + e), (0.7, 2.145 + e), (0.9, 2.06 + e), (1.0, 1.99 + e)], [(0.05, -0.22), (0.25, -0.12), (0.42, -0.02), (0.60, 0.0), (0.76, 0.0), (0.95, 0.03)])
        # a helmet: the screen wraps far round, the roof runs out in a long drop
        self.shape(rc=[(-1.65, 0.50), (-1.15, 0.77), (-0.7, 0.995), (-0.38, 1.11), (-0.05, 1.165), (0.2, 1.160), (0.6, 1.105), (1.1, 0.995), (1.6, 0.885), (2.2, 0.76)],
                   can_bow=[(-1.0, 0.80), (-0.4, 0.55), (0.1, 0.05), (0.8, -0.2), (2.0, -0.4)], can_crown=0.12, belt=0.77,
                   cb=[(-1.6, 0.52), (-1.0, 0.70), (-0.4, 0.80), (0.05, 0.79), (0.6, 0.67), (1.2, 0.48), (2.2, 0.24)], tumble=0.44, tumble2=0.50, k_can=[(-1.0, 0.10), (0, 0.13), (1, 0.12)])
        self.k_union = 0.035
        self.screen_end = -0.16
        self.win = (0.822, 0.05, 0.46, 1.0)
        self.side_mods.append(self.scallop)
        self.top_mods.append(self.bonnet)
        self.mouths = [(Outline([(-0.30, 0.165), (-0.30, 0.315), (0.30, 0.315), (0.37, 0.165)], 0.03), -1.93),
                       (Outline([(0.46, 0.170), (0.42, 0.335), (0.62, 0.425), (0.815, 0.455), (0.850, 0.30), (0.80, 0.165)], 0.035), -1.86)]
        self.intakes = [(Outline([(0.26, 0.40), (0.40, 0.66), (0.62, 0.765), (0.86, 0.775), (0.80, 0.60), (0.86, 0.36), (0.74, 0.27), (0.36, 0.27)], 0.045), 0.95, 0.70, 0.24, 0.70)]
        self.vents = [(Outline([(0.14, -1.62), (0.42, -1.50), (0.47, -1.30), (0.18, -1.40)], 0.03), 0.045)]
        self.outlets = [(Outline([(0.62, 0.45), (0.85, 0.50), (0.86, 0.35), (0.66, 0.31)], 0.03), 1.98 + e)]
        self.rims = (dict(n=7, kind="y", dish=0.032, spoke=0.026), dict(n=7, kind="y", dish=0.046, spoke=0.026))
        # lamps: a slim blade that runs back over the wheel
        self.lamp_o = Outline([(0.56, -2.02), (0.70, -1.90), (0.80, -1.70), (0.845, -1.44), (0.885, -1.44), (0.925, -1.70), (0.90, -1.88), (0.76, -1.98)], 0.022)
        self.leds = ((0.720, -1.900), (0.785, -1.835), (0.835, -1.755))
        self.drl = ((-0.018, -0.006, lambda x, y, z: np.maximum(0.42 - y, 0.845 + 0.10 * (z + 1.7) - x)),)
        self.tail_o = Outline([(-0.2, 0.735), (0.66, 0.735), (0.86, 0.715), (0.885, 0.60), (0.50, 0.555), (0.34, 0.475), (-0.2, 0.475)], 0.03)
        self.tail_from = 1.75 + e
        self.tail_strips = ((-0.030, -0.012, lambda x, y, z: 0.56 - x),)
        self.exhausts = ((0.092, 0.560, 2.215 + e, 0.074),)
        self.cover_o = Outline([(-0.2, 0.52), (0.34, 0.52), (0.24, 1.62 + e), (-0.2, 1.62 + e)], 0.05)
        self.louvres = (0.72, 0.165, 6, 0.31, 0.09, -15)
        self.door = Outline([(-0.74, 0.205), (-0.84, 0.42), (-0.86, 0.66), (-0.72, 1.0), (0.34, 1.0), (0.32, 0.66), (0.22, 0.42), (0.18, 0.205)], 0.10)
        self.lid = Outline([(0.50, -1.95), (0.58, -1.66), (0.56, -0.6), (-0.2, -0.6), (-0.2, -1.95)], 0.08)
        self.fuel = (1.06, 0.905)
        self.split = dict(y=0.092, spread=66, grow=0.075, centre=-1.2, depth=0.36)
        self.skirts = dict(y=0.115, z0=-0.88, z1=0.90, out=0.075)
        self.diff = dict(y=0.110, z=1.60 + e, slope=0.62, x=0.74)
        self.fins = (-0.62, -0.40, -0.18, 0.18, 0.40, 0.62)
        self.fin_z = (1.68 + e, 2.17 + e, 0.38)
        self.apron = (0.34, 1.80)
        self.tone = [(lambda x, y, z: smax_all(0.03, y - 0.26 - 0.10 * step(np.abs(z), 0.9, 0.2), np.abs(z) - 0.95), "carbon")]
        self.head_at, self.tail_at = (0.79, 0.66, -1.86), (0.78, 0.70, 2.13 + e)

    @staticmethod
    def scallop(y, z):
        """The door is drawn in under a high shoulder and feeds the intake."""
        a = step(z, -0.95, -0.35) * (1 - step(z, 0.70, 0.98))
        t = 0.70 + 0.05 * z - y
        return -a * (0.045 + 0.05 * step(z, -0.3, 0.6)) * (ramp(t / 0.14) - ramp((0.32 - y) / 0.10))

    @staticmethod
    def bonnet(x, z):
        a = step(-z, 0.7, 1.05) * (1 - step(-z, 1.85, 2.15))
        xc = 0.50 + 0.08 * (z + 1.3)
        return -a * (0.13 * bend(xc - x, 0.014) - 0.13 * bend(xc - 0.16 - x, 0.05))

    def aero(self):
        w = P.wing(1.98, 1.235, 1.93, 0.36, angle=-8, thick=0.095, sweep=-0.24, droop=0.030, k=15)
        w.add(P.wing(1.94, 1.300, 2.245, 0.14, angle=-26, thick=0.09, sweep=-0.24, droop=0.030, k=15))
        for s in (-1, 1):
            w.add(P.plate([(1.64, 1.08), (2.13, 1.14), (2.16, 1.37), (2.00, 1.36), (1.70, 1.24)], "x", s * 0.985, 0.012, "carbon"))
            w.add(P.plate([(1.52, 0.82), (1.76, 0.80), (1.80, 1.10), (1.92, 1.265), (2.10, 1.295), (2.08, 1.335), (1.88, 1.315), (1.70, 1.17)], "x", s * 0.40, 0.016, "carbon"))
        dive = Mesh()
        for yy, zz in ((0.33, -1.98), (0.455, -1.92)):
            x = self.surface_x(yy, zz + 0.12)
            dive.add(P.pair(P.plate([(x - 0.10, zz - 0.04), (x + 0.075, zz + 0.20), (x - 0.02, zz + 0.25)], "y", yy, 0.009, "carbon")))
        return [w, dive]

    def upgrades(self):
        gurney = P.wing(1.96, 1.375, 2.32, 0.10, angle=-38, thick=0.09, sweep=-0.24, droop=0.03, k=13)
        return [("Up_Aero3", gurney), ("Up_Aero5", P.splitter(self, 0.072, spread=68, grow=0.125, centre=-1.2, thick=0.012))]


CAR = TyrfingR
