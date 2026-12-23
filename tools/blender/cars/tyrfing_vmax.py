"""Tyrfing Vmax: the same cabin drawn out for top speed. Long tail, two fins instead of a wing, closed wheels."""
import numpy as np

import redline_parts as P
from redline_kit import Outline
from tyrfing_r import TyrfingR


class TyrfingVmax(TyrfingR):
    long_tail = 0.20

    def draw(self):
        super().draw()
        self.vents = []
        self.mouths = [(Outline([(-0.30, 0.165), (-0.30, 0.290), (0.26, 0.290), (0.34, 0.165)], 0.03), -1.95),
                       (Outline([(0.60, 0.175), (0.60, 0.325), (0.72, 0.385), (0.835, 0.400), (0.85, 0.28), (0.80, 0.175)], 0.035), -1.86)]
        self.rims = (dict(n=9, kind="multi", dish=0.024, spoke=0.044), dict(n=9, kind="aero", dish=0.018, spoke=0.030))
        self.split = dict(y=0.105, spread=62, grow=0.022, centre=-1.2, depth=0.30)
        self.skirts = dict(y=0.120, z0=-0.88, z1=0.90, out=0.030)
        self.fins = (-0.50, -0.25, 0.25, 0.50)

    def aero(self):
        out = []
        for s in (-1, 1):  # two fins, from the haunches to the very tail
            out.append(P.plate([(0.92, 0.90), (1.55, 1.045), (2.20, 1.135), (2.40, 1.140), (2.34, 0.72), (1.60, 0.86)], "x", s * 0.63, 0.018, "carbon"))
        out.append(P.wing(1.26, 0.790, 2.20, 0.20, angle=-7, thick=0.07, camber=-0.02, k=9))
        return out

    wing3 = dict(span=1.30, y=1.125, z=2.10, chord=0.24, stand_x=0.40, foot_y=0.84, ends=False)

    def upgrades(self):
        return [("Up_Aero3", P.rear_wing(**self.wing3)), ("Up_Aero5", P.splitter(self, 0.088, spread=64, grow=0.075, centre=-1.2, thick=0.012))]


CAR = TyrfingVmax
