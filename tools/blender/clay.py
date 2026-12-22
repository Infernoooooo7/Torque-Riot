"""Quick shape check: the bare solid of a car with plain wheels. Usage: python clay.py car_id out.glb [cell]"""
import importlib
import os
import sys

sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), "cars")]
import numpy as np  # noqa: E402
from redline_kit import revolve, simplify, write_glb  # noqa: E402

c = importlib.import_module(sys.argv[1]).CAR()
m = c.mesh(float(sys.argv[3]) if len(sys.argv) > 3 else 0.014)
v = m.v[m.f].mean(1)
fr, fw = c.can_parts(v[:, 0], v[:, 1], v[:, 2])
can = c.canopy(v[:, 0], v[:, 1], v[:, 2]) < c.lower(v[:, 0], v[:, 1], v[:, 2]) - 0.01
m.mat[can & (np.abs(fr - fw) > 0.03)] = "trim"
m.mat[-c.well(v[:, 0], v[:, 1], v[:, 2]) > c.solid0(v[:, 0], v[:, 1], v[:, 2])] = "tyre"
body = m.with_mirror()
print("raw tris", body.tris(), "size", body.v.min(0), body.v.max(0))
nodes = [{"name": "Body", "mesh": body}]
for i in (0, 1):
    r, w = c.wheel_r[i], c.wheel_w[i] / 2
    t = revolve([(r * .7, -w), (r * .95, -w), (r, -w * .8), (r, w * .8), (r * .95, w), (r * .7, w)], 48, "tyre")
    t.add(revolve([(0.01, w * .6), (r * .7, w * .9)], 48, "chrome")).add(revolve([(r * .7, -w * .9), (0.01, -w * .6)], 48, "chrome"))
    for s in (-1, 1):
        nodes.append({"name": f"W{i}{s}", "mesh": t if s > 0 else t.mirrored(), "pos": (s * c.wheel_x[i], r, c.axle[i])})
write_glb(sys.argv[2], nodes, {k: {} for k in ["paint", "trim", "tyre", "chrome"]})
