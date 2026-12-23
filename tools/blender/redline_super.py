"""Super: a mid-engined body described by outlines. A car file sets curves and outlines; this turns them
into cuts, glass, lamps, tail, aero and shut lines, so a new supercar is mostly its drawing.

Outlines: front and rear views are (|x|, y), so let them run past x = 0; side views (z, y); top views (|x|, z)."""
import numpy as np

import redline_parts as P
from redline_body import BodyDef
from redline_kit import Curve, Mesh, Outline, as_curve, bend, smax, smax_all, smin, step


def ramp(t, r=0.10):
    """0 below t = 0, 1 above t = 1, straight in between with soft corners."""
    return bend(t, r) - bend(t - 1.0, r)


class Super(BodyDef):
    # glass
    screen_end = -0.28  # z where the screen meets the roof
    win = (0.832, 0.05, 0.36, 0.9)  # sill height, its rise to the back, z of the back edge, its lean
    black_pillars = True
    roof = None  # another material for the roof panel
    # lamps
    lamp_from = "top"  # the lamp outline is a top view, or "front"
    lamp_min_y = 0.40
    lamp_push = (-0.010, -0.045, 0.045)
    lamp_clear = 0.10
    drl = ((-0.021, -0.008, None),)  # (lo, hi, where) along the lamp's edge
    leds, led_half, led_roll, led_look, led_sink = (), (0.027, 0.010), -14, (0.25, 0.25, -1), 0.036
    # tail
    tail_from = 1.7  # the tail panel starts behind this z
    tail_push = -0.045
    tail_strips = ()  # (lo, hi, where) along the tail panel's edge
    tail_tubes = ()  # polylines of (x, y), right side
    tail_tube_r = 0.0095
    # aero and carbon
    sill = (0.185, 0.02)
    chin = None  # field: the front bumper's carbon part
    apron = (0.30, 1.80)  # carbon below this height behind this z
    split = dict(y=0.105, spread=64, grow=0.035, centre=-1.2, depth=0.30)
    skirts = dict(y=0.122, z0=-0.86, z1=0.86, out=0.040)
    fins = (-0.48, -0.24, 0.0, 0.24, 0.48)
    fin_z = (1.78, 2.13, 0.33)
    exhausts = ()  # (x, y, z, r)
    mirror = ((0.975, 0.915, -0.56), (0.112, 0.050, 0.065), (0.80, 0.80, -0.60))
    louvres = None  # (z0, step, n, half width at z0, narrowing, angle)

    def __init__(self):
        super().__init__()
        self.mouths, self.intakes, self.vents, self.outlets, self.tone = [], [], [], [], []
        self.lamp_o = self.tail_o = self.cover_o = None
        self.door = self.lid = self.fuel = self.boot = None
        self.diff = dict(y=0.115, z=1.72, slope=0.60, x=0.66)
        self.cab = {"z": (-0.98, 0.52), "dash": (-0.52, 0.80), "seat_z": -0.02, "seat_x": 0.35, "head": 0.985, "belt": 0.78, "floor": 0.20, "half": 0.70}
        self.draw()
        self.finish()

    def shape(self, s=0.10, **kw):
        """Curves by name: a number, or points smoothed over `s` metres."""
        for k, v in kw.items():
            setattr(self, k, as_curve(v, s))

    def ends(self, nose_x, nose_y, tail_x, tail_y):
        self.nose_x, self.nose_y = Curve(nose_x, 0.05), Curve(nose_y, 0.022)
        self.tail_x, self.tail_y = Curve(tail_x, 0.05), Curve(tail_y, 0.018)

    def draw(self):
        raise NotImplementedError

    # ---- cuts from the outlines
    def finish(self):
        c = []
        for i, (o, z0) in enumerate(self.mouths):
            # towards the corner of the nose the walls run in square to the skin, not straight back along it
            mid = o.p.mean(0)
            zf = float(self.front(np.float64(max(mid[0], 0.0)), np.float64(mid[1])))
            c.append((f"mouth{i}", lambda x, y, z, o=o, z0=z0, zf=zf: np.maximum(o(x + 0.75 * step(x, 0.30, 0.75) * (z - zf), y), z - z0), 0.012, "trim", ("grille", lambda x, y, z, z0=z0: z0 - 0.025 - z)))
        for i, (o, x0, x1, z0, z1) in enumerate(self.intakes):  # side view; its floor goes from x0 at z0 in to x1 at z1
            c.append((f"intake{i}", lambda x, y, z, o=o, x0=x0, x1=x1, z0=z0, z1=z1: smax(o(z, y), x0 + (x1 - x0) * step(z, z0, z1) - x, 0.03), 0.012, "trim",
                      ("grille", lambda x, y, z, x1=x1: x - x1 - 0.022)))
        for i, (o, d) in enumerate(self.vents):  # top view, d deep
            c.append((f"vent{i}", lambda x, y, z, o=o, d=d: np.maximum(np.maximum(o(x, z), 0.45 - y), self.top(x, z) - d - y), 0.009, "trim",
                      ("grille", lambda x, y, z, d=d: y - self.top(x, z) + d - 0.010)))
        for i, (o, z0) in enumerate(self.outlets):  # rear view
            mid = o.p.mean(0)
            zr = float(self.rear(np.float64(max(mid[0], 0.0)), np.float64(mid[1])))
            c.append((f"outlet{i}", lambda x, y, z, o=o, z0=z0, zr=zr: np.maximum(o(x + 0.75 * step(x, 0.30, 0.75) * (zr - z), y), z0 - z), 0.010, "trim", ("grille", lambda x, y, z, z0=z0: z - z0 - 0.022)))
        d = self.diff
        if d:
            c.append(("diffuser", lambda x, y, z: smax(y - d["y"] - (z - d["z"]) * d["slope"], x - d["x"], 0.02), 0.012, "carbon"))
        self.cuts = c + self.cuts

    # ---- glass
    def screen(self, x, y, z):
        return smax_all(0.03, self.pillar(x, y, z) + 0.028, self.on_canopy(x, y, z), z - self.screen_end - 0.10 * x * x)

    def sidewin(self, x, y, z):
        y0, rise, z1, lean = self.win
        return smax_all(0.03, 0.050 - self.pillar(x, y, z), self.on_canopy(x, y, z), y0 + rise * step(z, -0.3, 0.6) - y, z - z1 + lean * (y - 0.95))

    def glass(self, m):
        end = self.screen_end
        black = None
        if self.black_pillars:
            def black(x, y, z):
                return smax_all(0.02, np.abs(self.pillar(x, y, z)) - 0.05 * (1 - step(z, end - 0.27, end + 0.11)), self.on_canopy(x, y, z) + 0.004, z - end - 0.11)

        def frit(x, y, z):
            f = np.minimum(self.screen(x, y, z), self.sidewin(x, y, z)) - 0.021
            return f if black is None else smin(f, black(x, y, z), 0.01)
        P.region(m, frit, "trim", only=("paint", "paint2", "carbon"))
        for p in (self.screen, self.sidewin):
            P.region(m, p, "glass", only=("trim",), where=lambda x, y, z: self.on_canopy(x, y, z) < 0)

    # ---- lamps
    def lamp(self, x, y, z):
        if self.lamp_from == "front":
            f = np.maximum(self.lamp_o(np.abs(x), y), z + 1.2)
        else:
            f = np.maximum(self.lamp_o(np.abs(x), z), self.lamp_min_y - y)
        for o, _ in self.mouths:
            f = smax(f, 0.022 - o(np.abs(x), y), 0.02)
        return f

    def lamps(self, m):
        out = []
        if self.lamp_o is None:
            return out
        near = self.lamp
        src = P.patch(m, lambda x, y, z: (near(x, y, z) < 0.05) & (z < -1.0))
        out.append(P.pod(m, self.lamp, self.lamp_push, clear=self.lamp_clear))
        for lo, hi, where in self.drl:
            out.append(P.strip(m, self.lamp, lo, hi, 0.006, "light_drl", src=src, where=where))
        for a, b in self.leds:
            if self.lamp_from == "front":
                c = (a, b, self.surface_z(a, b) + self.led_sink)
            else:
                c = (a, self.surface_y(a, b) - self.led_sink, b + 0.004)
            out.append(P.led(c, self.led_half, look=self.led_look, roll=self.led_roll))
        return out

    # ---- tail
    def tail_panel(self, x, y, z):
        return np.maximum(self.tail_o(np.abs(x), y), self.tail_from - z)

    def tail(self, m):
        out = []
        if self.tail_o is not None:
            src = P.patch(m, lambda x, y, z: (self.tail_panel(x, y, z) < 0.03))
            sel = P.region(m, self.tail_panel, "grille")
            P.lift(m, sel, 0.0, "grille", "trim", push=(0, 0, self.tail_push))
            for lo, hi, where in self.tail_strips:
                out.append(P.strip(m, self.tail_panel, lo, hi, 0.010, "light_tail", src=src, where=where))
        return out

    # ---- everything on the skin
    def detail(self, m):
        for f, mat in self.tone:
            P.region(m, f, mat)
        self.glass(m)
        extra = []
        if self.cover_o is not None:
            sel = P.region(m, lambda x, y, z: np.maximum(self.cover_o(np.abs(x), z), 0.7 - y), "carbon", only=("paint", "paint2", "carbon"))
            P.lift(m, sel, 0.028, "trim", "carbon")
        extra += self.lamps(m)
        extra += self.tail(m)
        P.region(m, self.chin or (lambda x, y, z: smax_all(0.02, y - 0.212, z + 1.55)), "carbon")
        if self.apron:
            P.region(m, lambda x, y, z: smax_all(0.02, y - self.apron[0] - 0.05 * step(x, 0.3, 0.7), self.apron[1] - z), "carbon")
        P.region(m, lambda x, y, z: y - self.sill[0] - self.sill[1] * step(np.abs(z), 0.6, 2.0), "carbon", only=("paint", "paint2"))
        P.shut_lines(self, m, self.door, self.lid, self.boot, hood_y=0.45, hood_z=-0.9, fuel=self.fuel)
        return extra + (self.more(m) or [])

    def more(self, m):
        return []

    # ---- bolt-ons
    def parts(self):
        s, k = self.split, self.skirts
        out = []
        if s:
            out.append(P.splitter(self, s["y"], spread=s["spread"], grow=s["grow"], centre=s["centre"], depth=s["depth"], thick=s.get("thick", 0.016)))
        if k:
            out.append(P.skirt(self, k["y"], k["z0"], k["z1"], out=k["out"]))
        a, b, h = self.fin_z
        for x in self.fins:
            out.append(P.plate([(a, 0.112), (b - 0.09, 0.135), (b - 0.005, 0.20), (b, h), (a + 0.04, 0.14)], "x", x, 0.012, "carbon"))
        for x, y, z, r in self.exhausts:
            e = P.exhaust_tip(x, y, z, r, 0.14, seg=18)
            out.append(e if x == 0 else P.pair(e))
        if self.mirror:
            c, size, arm = self.mirror
            out.append(P.pair(P.mirror(c, size, arm_to=arm)))
        for line in self.tail_tubes:
            t = P.tube([(x, y, float(self.rear(np.float64(x), np.float64(y))) + self.tail_push * 0.35) for x, y in line], self.tail_tube_r, "light_tail", seg=5)
            out.append(P.pair(t))
        if self.louvres:
            z0, dz, n, w0, slim, ang = self.louvres
            for i in range(n):
                z = z0 + i * dz
                out.append(P.wing(2 * (w0 - slim * i * dz), self.surface_y(0, z) - 0.004, z - 0.05, dz * 0.80, angle=ang, thick=0.09, camber=0.0, k=5))
        return out + self.aero()

    def aero(self):
        return []

    wing3 = dict(span=1.62, y=1.10, z=1.90, chord=0.27, stand_x=0.50, foot_y=0.90)

    def upgrades(self):
        front = P.splitter(self, self.split["y"] - 0.020, spread=self.split["spread"] + 2, grow=self.split["grow"] + 0.05, centre=-1.2, thick=0.012)
        for s in (-1, 1):
            front.add(P.wing(0.24, 0.40, 0.0, 0.12, angle=-18, thick=0.10, k=3).moved((s * (self.surface_x(0.42, -1.86) + 0.05), 0, -1.90)))
        return [("Up_Aero3", P.rear_wing(**self.wing3)), ("Up_Aero5", front)]

    def points(self):
        ex = [(s * x, y, z) for x, y, z, _ in (self.exhausts or ((0.3, 0.2, 2.15, 0),))[:1] for s in ((-1, 1) if x else (1,))]
        if len(ex) == 1:
            ex = [(-0.02,) + ex[0][1:], (0.02,) + ex[0][1:]]
        out = [(f"{n}_{i}", p) for n in ("Exhaust", "Nitro") for i, p in enumerate(ex)]
        hx, hy, hz = self.head_at
        tx, ty, tz = self.tail_at
        return out + [("Headlight_L", (-hx, hy, hz)), ("Headlight_R", (hx, hy, hz)), ("Taillight_L", (-tx, ty, tz)), ("Taillight_R", (tx, ty, tz)),
                      ("Hood_Cam", self.hood_at), ("Driver_Cam", self.driver_at)]

    hood_at, driver_at = (0, 1.0, -1.05), (-0.35, 0.98, -0.12)
    head_at, tail_at = (0.75, 0.62, -1.90), (0.74, 0.76, 2.12)
