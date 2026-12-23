"""Bellona V12: the grand tourer. Engine in front, a bonnet that never ends, the cabin sat back on the rear
wheels, one wide egg-crate mouth and a clipped tail with four round lamps."""
import numpy as np

import redline_parts as P
from redline_kit import Outline, bend, smax_all, step
from redline_super import Super, ramp


class Bellona(Super):
    def draw(self):
        self.wheelbase = 2.74
        self.wheel_r, self.wheel_w, self.wheel_x = (0.348, 0.360), (0.265, 0.330), (0.810, 0.810)
        self.arch_r = (0.386, 0.400)
        self.rim_r = (0.262, 0.270)
        self.shape(0.11, hc=[(-2.36, 0.62), (-2.1, 0.735), (-1.7, 0.825), (-1.2, 0.885), (-0.6, 0.93), (0.0, 0.945), (0.8, 0.94), (1.4, 0.94), (1.85, 0.93), (2.14, 0.905)],
                   hf=[(-2.36, 0.60), (-2.1, 0.735), (-1.7, 0.855), (-1.37, 0.885), (-1.0, 0.875), (-0.5, 0.865), (0.2, 0.86), (0.8, 0.90), (1.37, 0.965), (1.8, 0.94), (2.14, 0.89)],
                   xf=[(-2.36, 0.60), (-1.37, 0.77), (0, 0.80), (1.37, 0.79), (2.14, 0.76)],
                   w=[(-2.36, 0.90), (-1.9, 0.955), (-1.37, 0.975), (-0.6, 0.93), (0.1, 0.92), (0.8, 0.955), (1.37, 0.995), (1.8, 0.97), (2.14, 0.91)],
                   yw=[(-2.36, 0.56), (-1.37, 0.74), (-0.4, 0.70), (0.5, 0.74), (1.37, 0.82), (2.14, 0.76)],
                   up=0.34, up2=0.45, lo=[(-2.36, 0.06), (-1.37, 0.05), (-0.4, 0.14), (0.5, 0.14), (1.37, 0.05), (2.14, 0.10)], lo2=0.07, drop=0.8,
                   k_top=[(-2.36, 0.05), (-1.37, 0.12), (0, 0.11), (1.37, 0.15), (2.14, 0.04)])
        self.r_waist = 0.025
        self.k_front, self.k_rear, self.k_union = 0.30, 0.20, 0.035
        self.ends([(0, -2.37), (0.3, -2.345), (0.6, -2.25), (0.8, -2.12), (1.0, -1.90)], [(0.05, 0.10), (0.14, 0.06), (0.30, 0.03), (0.52, 0.0), (0.66, 0.02), (0.9, 0.16)],
                  [(0, 2.13), (0.4, 2.115), (0.7, 2.06), (0.9, 1.97), (1.0, 1.89)], [(0.05, -0.16), (0.25, -0.09), (0.45, -0.01), (0.62, -0.01), (0.84, 0.01), (1.0, 0.04)])
        self.shape(0.10, rc=[(-1.0, 0.62), (-0.55, 0.915), (-0.2, 1.105), (0.12, 1.215), (0.42, 1.250), (0.7, 1.235), (1.1, 1.155), (1.5, 1.045), (1.9, 0.945), (2.3, 0.84)],
                   can_bow=[(-0.7, 0.55), (0.0, 0.35), (0.5, 0.0), (1.2, -0.2), (2.2, -0.4)], can_crown=0.10, belt=0.865,
                   cb=[(-1.0, 0.62), (-0.5, 0.72), (0.1, 0.785), (0.6, 0.775), (1.1, 0.68), (1.6, 0.54), (2.2, 0.36)], tumble=0.46, tumble2=0.45, k_can=0.11)
        self.can_z = (-1.05, 1.95)
        self.screen_end = 0.16
        self.win = (0.912, 0.045, 1.02, 0.55)
        self.cab = {"z": (-0.50, 1.02), "dash": (-0.02, 0.875), "seat_z": 0.47, "seat_x": 0.35, "head": 1.06, "belt": 0.86, "floor": 0.22, "half": 0.68}
        self.side_mods.append(self.flank)
        self.top_mods.append(self.bonnet)
        self.mouths = [(Outline([(-0.56, 0.235), (-0.62, 0.36), (-0.50, 0.475), (0.0, 0.500), (0.50, 0.475), (0.62, 0.36), (0.56, 0.235)], 0.07), -2.02)]
        self.vents = [(Outline([(0.26, -1.36), (0.44, -1.28), (0.47, -0.86), (0.40, -0.84), (0.28, -1.04)], 0.03), 0.035)]
        self.intakes = [(Outline([(-0.93, 0.36), (-0.95, 0.66), (-0.86, 0.72), (-0.74, 0.69), (-0.80, 0.50), (-0.78, 0.36)], 0.025), 0.86, 0.80, -0.95, -0.80)]
        self.rims = (dict(n=5, kind="dish", dish=0.034, spoke=0.034), dict(n=5, kind="dish", dish=0.048, spoke=0.034))
        self.lamp_o = Outline([(0.60, -2.145), (0.70, -1.96), (0.80, -1.76), (0.865, -1.64), (0.895, -1.72), (0.885, -1.90), (0.80, -2.04)], 0.035)
        self.lamp_min_y = 0.56
        self.drl = ((-0.018, -0.007, lambda x, y, z: (x - 0.70) * 0.9 - (z + 1.96) + 0.02),)
        self.leds = ((0.735, -2.000), (0.785, -1.925), (0.828, -1.845))
        self.led_half, self.led_roll = (0.019, 0.016), -20
        self.tail_o = None
        self.cover_o = self.louvres = None
        self.door = Outline([(-0.42, 0.21), (-0.52, 0.44), (-0.50, 0.76), (-0.36, 1.2), (0.84, 1.2), (0.90, 0.80), (0.80, 0.46), (0.70, 0.21)], 0.10)
        self.lid = Outline([(0.56, -2.02), (0.66, -1.6), (0.66, -0.4), (-0.2, -0.4), (-0.2, -2.10)], 0.10)
        self.boot = Outline([(0.58, 1.50), (0.66, 2.02), (-0.2, 2.06), (-0.2, 1.50)], 0.08)
        self.fuel = (1.36, 0.915)
        self.split = dict(y=0.115, spread=58, grow=0.022, centre=-1.2, depth=0.28)
        self.skirts = dict(y=0.125, z0=-0.90, z1=0.90, out=0.024)
        self.diff = dict(y=0.120, z=1.66, slope=0.52, x=0.62)
        self.fins = (-0.30, -0.10, 0.10, 0.30)
        self.fin_z = (1.70, 2.05, 0.31)
        self.exhausts = ((0.485, 0.290, 2.10, 0.050), (0.610, 0.290, 2.075, 0.050))
        self.mirror = ((0.965, 1.005, -0.24), (0.105, 0.058, 0.068), (0.80, 0.90, -0.28))
        self.tone = [(lambda x, y, z: smax_all(0.05, self.pillar(x, y, z) + 0.035, self.on_canopy(x, y, z) + 0.030, 0.90 - z), "paint2")]  # the rear window
        self.hood_at, self.driver_at = (0, 1.10, -0.95), (-0.35, 1.06, 0.36)
        self.head_at, self.tail_at = (0.78, 0.74, -1.98), (0.62, 0.72, 2.07)

    @staticmethod
    def flank(y, z):
        """Air leaves the front wheel over a long scoop that dies out in the door."""
        a = step(z, -1.0, -0.72) * (1 - step(z, -0.1, 0.72))
        t = 0.70 - 0.02 * z - y
        return -a * 0.050 * (ramp(t / 0.10) - ramp((0.36 - y) / 0.12))

    @staticmethod
    def bonnet(x, z):
        """A power dome with a crease each side."""
        a = step(-z, 0.35, 0.7) * (1 - step(-z, 1.95, 2.3))
        xc = 0.30 + 0.05 * (z + 1.3)
        return a * (0.10 * bend(xc - x, 0.02) - 0.10 * bend(xc - 0.22 - x, 0.06))

    def more(self, m):
        out = []
        for x, y in ((0.545, 0.725), (0.715, 0.735)):  # four round lamps
            z = float(self.rear(np.float64(x), np.float64(y)))
            out.append(P.halo((x, y, z + 0.002), 0.056, look=(0.35 * x, 0, 1), thick=0.013, mat="light_tail", seg=20))
            out.append(P.halo((x, y, z + 0.004), 0.026, look=(0.35 * x, 0, 1), thick=0.010, mat="chrome", seg=14))
        P.region(m, lambda x, y, z: smax_all(0.05, 0.40 - y, y - 0.475, x - 0.34, 1.9 - z), "trim")
        P.region(m, lambda x, y, z: np.minimum(np.hypot(x - 0.545, y - 0.725), np.hypot(x - 0.715, y - 0.735)) - 0.064 + 10 * np.maximum(1.8 - z, 0), "trim")
        return out

    def aero(self):
        out = []
        o = self.mouths[0][0]
        for yy in (0.28, 0.325, 0.37, 0.415, 0.46):  # egg-crate grille
            xs = [x for x in np.linspace(-0.62, 0.62, 41) if o.exact(x, yy)[()] < -0.004]
            out.append(P.tube([(x, yy, float(self.front(np.float64(abs(x)), np.float64(yy))) + 0.035) for x in xs[::4] + xs[-1:]], 0.0045, "chrome", seg=4))
        for x in np.linspace(-0.55, 0.55, 12):
            ys = [y for y in np.linspace(0.23, 0.50, 28) if o.exact(x, y)[()] < -0.004]
            if len(ys) > 3:
                out.append(P.tube([(x, y, float(self.front(np.float64(abs(x)), np.float64(y))) + 0.040) for y in (ys[0], ys[len(ys) // 2], ys[-1])], 0.0045, "chrome", seg=4))
        out.append(P.rim_line(self, o, 0.008, "chrome", out=-0.004, every=3))
        out.append(P.wing(1.40, 0.925, 1.965, 0.14, angle=-15, thick=0.07, camber=-0.03, sweep=-0.10, mat="paint", k=11))
        return out

    wing3 = dict(span=1.58, y=1.16, z=1.80, chord=0.28, stand_x=0.46, foot_y=0.93)


CAR = Bellona
