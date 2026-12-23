#!/usr/bin/env python3
"""Torque Riot's soundtrack: every track is composed, played, mixed and mastered by this script.

Original music. Real instruments come from FluidR3 GM (MIT, Frank Wen; Ubuntu package
fluid-soundfont-gm); synths, effects and the mix are made here.
Needs fluidsynth, ffmpeg, numpy, scipy.   python3 tools/music/compose.py [--only id,id] [--jobs 4] [--out dir]
"""
import argparse, math, os, random, struct, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/music")
MINOR, DORIAN, PHRYG, MAJOR = [0, 2, 3, 5, 7, 8, 10], [0, 2, 3, 5, 7, 9, 10], [0, 1, 3, 5, 7, 8, 10], [0, 2, 4, 5, 7, 9, 11]

# id, title, genre, bpm, key (MIDI root), scale, chords (scale degrees, one per bar), seed
TRACKS = [
    ("midnight_toll", "Midnight Toll", "synthwave", 108, 45, MINOR, [0, 5, 2, 6], 11),
    ("chrome_horizon", "Chrome Horizon", "synthwave", 116, 42, MINOR, [0, 0, 5, 6], 12),
    ("last_exit", "Last Exit", "synthwave", 122, 40, DORIAN, [0, 3, 5, 6], 13),
    ("redshift", "Redshift", "dnb", 174, 41, MINOR, [0, 5, 3, 6], 21),
    ("slipstream", "Slipstream", "dnb", 172, 45, DORIAN, [0, 6, 3, 5], 22),
    ("apex_hunter", "Apex Hunter", "dnb", 176, 38, PHRYG, [0, 0, 1, 6], 23),
    ("overboost", "Overboost", "house", 128, 43, MINOR, [0, 5, 6, 3], 31),
    ("glass_city", "Glass City", "house", 126, 40, MINOR, [5, 6, 0, 0], 32),
    ("torque_curve", "Torque Curve", "house", 130, 45, DORIAN, [0, 3, 0, 6], 33),
    ("scrap_metal", "Scrap Metal", "rock", 148, 40, MINOR, [0, 0, 5, 6], 41),
    ("bent_chassis", "Bent Chassis", "rock", 160, 38, PHRYG, [0, 1, 0, 6], 42),
    ("loose_cannon", "Loose Cannon", "rock", 138, 43, DORIAN, [0, 3, 6, 0], 43),
    ("full_send", "Full Send", "rock", 168, 40, MINOR, [0, 5, 2, 6], 44),
    ("grease_and_gold", "Grease and Gold", "funk", 112, 40, DORIAN, [0, 0, 3, 3], 51),
    ("backyard_bandits", "Backyard Bandits", "funk", 118, 43, DORIAN, [0, 6, 3, 0], 52),
    ("oil_slick", "Oil Slick", "funk", 106, 45, MINOR, [0, 3, 5, 4], 53),
    ("heavy_haul", "Heavy Haul", "trap", 142, 41, PHRYG, [0, 0, 1, 0], 61),
    ("crown_of_rust", "Crown of Rust", "trap", 146, 38, MINOR, [0, 5, 0, 6], 62),
    ("garage_lights", "Garage Lights", "chill", 88, 45, DORIAN, [0, 3, 5, 6], 71),
    ("paddock_dawn", "Paddock Dawn", "chill", 94, 48, MAJOR, [0, 4, 5, 3], 72),
    ("wet_asphalt", "Wet Asphalt", "chill", 84, 43, MINOR, [0, 5, 2, 6], 73),
    ("grid_walk", "Grid Walk", "chill", 100, 40, MINOR, [5, 6, 0, 2], 74),
]


# ------------------------------------------------------------------ playing the instruments

def _vlq(n):
    out = [n & 0x7F]
    while n > 0x7F:
        n >>= 7
        out.append((n & 0x7F) | 0x80)
    return bytes(reversed(out))


def play_midi(notes, program, length, drums=False):
    """notes: (start_s, dur_s, pitch, velocity). Returns stereo float audio of `length` samples."""
    if not notes:
        return np.zeros((length, 2))
    ch, tick = (9 if drums else 0), 1000.0  # 1 tick = 0.5 ms at 120 bpm / 1000 ppq
    ev = [(0, bytes([0xC0 | ch, program]))]
    for s, d, p, v in notes:
        p, v = int(p), int(min(127, max(1, v)))
        ev.append((max(1, int(s * 2 * tick)), bytes([0x90 | ch, p, v])))
        ev.append((max(2, int((s + d) * 2 * tick)), bytes([0x80 | ch, p, 0])))
    ev.sort(key=lambda e: (e[0], e[1][0] & 0xF0 != 0x80))
    data, last = b"", 0
    for t, b in ev:
        data += _vlq(t - last) + b
        last = t
    data += b"\x00\xff\x2f\x00"
    with tempfile.TemporaryDirectory() as tmp:
        mid, raw = os.path.join(tmp, "a.mid"), os.path.join(tmp, "a.raw")
        with open(mid, "wb") as f:
            f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, int(tick)) + b"MTrk" + struct.pack(">I", len(data)) + data)
        subprocess.run(["fluidsynth", "-ni", "-g", "0.6", "-r", str(SR), "-R", "0", "-C", "0", "-O", "float", "-T", "raw",
                        "-F", raw, SF2, mid], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        a = np.fromfile(raw, dtype=np.float32).reshape(-1, 2).astype(float)
    out = np.zeros((length, 2))
    n = min(length, len(a))
    out[:n] = a[:n]
    return out


# ------------------------------------------------------------------ synths and effects

def hz(p):
    return 440.0 * 2 ** ((p - 69) / 12)


def filt(x, kind, freq, order=2):
    return sosfilt(butter(order, np.clip(np.asarray(freq) / (SR / 2), 1e-4, 0.98), kind, output="sos"), x, axis=0)


def saw(freq, n, phase=0.0):
    """Band-limited sawtooth (polyBLEP)."""
    dt = freq / SR
    t = (phase + dt * np.arange(n)) % 1.0
    y = 2 * t - 1
    a = t < dt
    y[a] -= 2 * (t[a] / dt) - (t[a] / dt) ** 2 - 1
    b = t > 1 - dt
    x = (t[b] - 1) / dt
    y[b] -= x * x + 2 * x + 1
    return y


def adsr(n, a, d, s, r):
    na, nd, nr = int(a * SR) + 1, int(d * SR) + 1, int(r * SR) + 1
    e = np.full(n, float(s))
    e[:na] = np.linspace(0, 1, na)[: len(e[:na])]
    seg = e[na:na + nd]
    seg[:] = (s + (1 - s) * np.exp(-4 * np.arange(len(seg)) / nd))
    k = min(nr, n)
    e[n - k:] *= np.linspace(1, 0, k)
    return e


def supersaw(p, dur, rng, voices=7, spread=0.012, a=0.01, r=0.12, bright=6000):
    n = int((dur + r) * SR)
    y = np.zeros((n, 2))
    for i in range(voices):
        k = (i - (voices - 1) / 2) / max(1, (voices - 1) / 2)
        s = saw(hz(p) * (1 + spread * k), n, rng.random())
        y[:, 0] += s * (0.5 - 0.4 * k)
        y[:, 1] += s * (0.5 + 0.4 * k)
    return filt(y / voices, "low", bright) * adsr(n, a, 0.25, 0.75, r)[:, None]


def pluck(p, dur, rng, bright=3500):
    n = int((dur + 0.18) * SR)
    s = 0.6 * saw(hz(p), n, rng.random()) + 0.4 * saw(hz(p) * 1.006, n, rng.random())
    e = np.exp(-np.arange(n) / SR * 9)
    y = filt(s, "low", bright) * e + filt(s, "low", 900) * adsr(n, 0.002, 0.15, 0.25, 0.1) * 0.7
    return np.stack([y, y], 1)


def reese(p, dur, rng, bright=700):
    """The growling bass of drum and bass: detuned saws whose beating is the movement, over a clean sub."""
    n = int((dur + 0.04) * SR)
    s = saw(hz(p), n, rng.random()) + saw(hz(p) * 1.011, n, rng.random()) + saw(hz(p) * 0.991, n, rng.random())
    wob = 0.5 + 0.5 * np.sin(2 * np.pi * np.arange(n) / SR * 1.7 + rng.random() * 6)
    y = filt(s, "low", bright) * (1 - wob) + filt(s, "low", bright * 2.6) * wob
    y = np.tanh(y * 1.1) * 0.55 + 0.55 * np.sin(2 * np.pi * hz(p) * np.arange(n) / SR)
    y *= adsr(n, 0.004, 0.1, 0.9, 0.04)
    return np.stack([y, y], 1)


def synth_bass(p, dur, rng, bright=900):
    n = int((dur + 0.03) * SR)
    s = saw(hz(p), n, rng.random())
    e = np.exp(-np.arange(n) / SR * 10)
    y = filt(s, "low", bright * 2.2) * e + filt(s, "low", bright * 0.6) * 0.8
    y = np.tanh(1.4 * y) * 0.6 + 0.5 * np.sin(2 * np.pi * hz(p) * np.arange(n) / SR)
    y *= adsr(n, 0.003, 0.1, 0.85, 0.03)
    return np.stack([y, y], 1)


def sub808(p, dur, rng, bright=0):
    n = int((dur + 0.08) * SR)
    t = np.arange(n) / SR
    f = hz(p) * (1 + 1.2 * np.exp(-t * 45))
    y = np.tanh(2.0 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * adsr(n, 0.002, 0.5, 0.6, 0.08)
    return np.stack([y, y], 1) * 0.8


def kick(punch=1.0):
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 47 + 170 * np.exp(-t * 38 * punch)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)
    click = np.random.default_rng(1).normal(size=n) * np.exp(-t * 420) * 0.25
    y = np.tanh(1.7 * (y + click))
    return np.stack([y, y], 1) * 0.8


def clap(rng):
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    e = sum(np.where(t >= d, np.exp(-(t - d) * 90), 0) for d in (0, 0.011, 0.023)) * 0.5 + np.where(t >= 0.03, np.exp(-(t - 0.03) * 17), 0) * 0.7
    y = np.random.default_rng(rng.randrange(9999)).normal(size=(n, 2)) * e[:, None]
    return filt(y, "band", [900, 6500]) * 0.6


def riser(dur):
    n = int(dur * SR)
    k = np.linspace(0, 1, n)
    x = np.random.default_rng(5).normal(size=(n, 2))
    y = sum(filt(x, "band", [f, f * 1.9]) * np.exp(-((k - c) / 0.2) ** 2)[:, None] for c, f in ((0.1, 400), (0.35, 900), (0.6, 2000), (0.85, 4000), (1.05, 7500)))
    return y * (k ** 2)[:, None] * 0.35


def add(buf, at, y, gain=1.0):
    i = int(at * SR)
    n = min(len(y), len(buf) - i)
    if n > 0 and i >= 0:
        buf[i:i + n] += y[:n] * gain


def reverb(x, seconds, seed=3, dark=5000):
    n = int(seconds * SR)
    ir = np.random.default_rng(seed).normal(size=(n, 2)) * np.exp(-6.9 * np.arange(n) / n)[:, None]
    ir = filt(filt(ir, "low", dark), "high", 250)
    ir /= np.sqrt((ir ** 2).sum(0))
    return np.stack([fftconvolve(x[:, c], ir[:, c])[: len(x)] for c in (0, 1)], 1)


def echo(x, beat, times=4, fb=0.45):
    out, d = np.zeros_like(x), int(beat * SR)
    y = filt(x, "band", [300, 5000])
    for i in range(1, times + 1):
        y = y[:, ::-1]
        if d * i < len(x):
            out[d * i:] += y[: len(x) - d * i] * fb ** i
    return out


def pump(length, hits, depth, rel):
    """Sidechain: everything makes room for the kick."""
    g = np.ones(length)
    n = int(rel * SR)
    shape = 1 - depth * (1 - np.linspace(0, 1, n) ** 0.7)
    for t in hits:
        i = int(t * SR)
        m = min(n, length - i)
        if m > 0:
            g[i:i + m] = np.minimum(g[i:i + m], shape[:m])
    return g[:, None]


def amp(x, drive):
    """A guitar amplifier: tight lows, drive, loudspeaker."""
    y = np.tanh(filt(x, "high", 110) * drive)
    return filt(filt(y, "low", 4800, 4), "high", 80)


# ------------------------------------------------------------------ composing

RHYTHMS = [  # one bar of a melody: (start, length) in sixteenths
    [(0, 3), (3, 3), (6, 2), (8, 4), (12, 4)], [(0, 6), (6, 2), (8, 6), (14, 2)], [(0, 2), (2, 2), (4, 4), (10, 2), (12, 4)],
    [(0, 4), (6, 2), (8, 3), (11, 5)], [(2, 2), (4, 2), (6, 4), (12, 4)], [(0, 8), (8, 2), (10, 2), (12, 4)], [(0, 3), (3, 3), (6, 6), (12, 2), (14, 2)]]


class Song:
    def __init__(self, spec):
        self.id, self.title, self.genre, self.bpm, self.key, self.scale, self.prog, seed = spec
        self.rng = random.Random(seed)
        self.beat = 60.0 / self.bpm
        self.bar = self.beat * 4
        self.s16 = self.beat / 4
        self.kicks = []
        self.hook = self._hook()

    def note(self, degree, octave=0):
        n = len(self.scale)
        return self.key + 12 * (octave + degree // n) + self.scale[degree % n]

    def chord(self, bar, size=3):
        root = self.prog[bar % len(self.prog)]
        return [root + 2 * i for i in range(size)]

    def _hook(self):
        """Four bars to remember: a rhythm stated, answered, repeated and turned; strong beats on chord notes."""
        r = self.rng
        a, b = r.sample(RHYTHMS, 2)
        out, at = [], r.choice([2, 4])
        for bar, cell in enumerate([a, a, a, b]):
            tones = [self.prog[bar % len(self.prog)] + k for k in (0, 2, 4, 7)]
            for s, d in cell:
                if s % 8 == 0:
                    want = [t + 7 * o for t in tones for o in (-1, 0, 1)]
                    at = min(want, key=lambda t: abs(t - at) + r.random() * 1.6)
                else:
                    at += r.choice([-1, -1, 1, 1, 2, -2])
                at = max(-1, min(10, at))
                out.append((bar * 16 + s, d, at))
        return out

    def melody(self, bar0, bars, octave, vel, sparse=False):
        for start in range(0, bars, 4):
            for s, d, deg in self.hook:
                if s // 16 + start >= bars or (sparse and s % 8 not in (0, 6)):
                    continue
                swing = self.rng.uniform(-0.004, 0.006)
                yield ((bar0 + start) * self.bar + s * self.s16 + swing, d * self.s16 * 0.92, self.note(deg, octave), vel + self.rng.randint(-7, 7))

    def drums(self, bar0, bars, kicks, snares, hats, open_hats=(), ghost=(), fill=True, kick_n=36, snare_n=38):
        """Patterns in sixteenths. The last bar of a section ends in a fill."""
        r, out = self.rng, []
        for b in range(bars):
            t0 = (bar0 + b) * self.bar
            filling = fill and b == bars - 1
            for s in kicks[b % len(kicks)]:
                self.kicks.append(t0 + s * self.s16)
                out.append((t0 + s * self.s16, 0.1, kick_n, 118 + r.randint(-5, 5)))
            for s in snares:
                if not (filling and s >= 8):
                    out.append((t0 + s * self.s16 + 0.002, 0.1, snare_n, 116 + r.randint(-6, 6)))
            for s in hats:
                out.append((t0 + s * self.s16 + r.uniform(0, 0.005), 0.05, 42, (92 if s % 4 == 0 else 62) + r.randint(-9, 9)))
            for s in open_hats:
                out.append((t0 + s * self.s16, 0.1, 46, 84 + r.randint(-6, 6)))
            for s in ghost:
                out.append((t0 + s * self.s16, 0.05, snare_n, 34 + r.randint(-6, 10)))
            if filling:
                for i, s in enumerate(r.choice([[8, 10, 12, 13, 14, 15], [8, 9, 10, 12, 14, 15], [10, 11, 12, 13, 14, 15]])):
                    out.append((t0 + s * self.s16, 0.1, r.choice([snare_n, 48, 45, 43]) if i else snare_n, 84 + i * 7))
        return out


FULL16 = list(range(16))
EIGHTHS = list(range(0, 16, 2))


def arrange(bars):
    """Sections (name, first bar, bars): a way in, the tune, a breath, the tune bigger, a way back to the top."""
    unit = bars // 8
    out, at = [], 0
    for name, n in (("intro", 1), ("a", 2), ("break", 1), ("drop", 2), ("b", 1), ("out", 1)):
        out.append((name, at, n * unit))
        at += n * unit
    return out


def compose(spec):
    g = Song(spec)
    r = g.rng
    bars = max(32, 8 * round(95.0 / g.bar / 8))
    length = int((bars * g.bar + 4.0) * SR)
    stem = {}  # name -> (audio, gain, reverb send, echo send, pumped)
    midi = {}  # name -> (program, drums?, notes)
    synth = {}

    def buf(name):
        return synth.setdefault(name, np.zeros((length, 2)))

    def inst(name, program, notes, drums=False):
        midi.setdefault(name, [program, drums, []])[2].extend(notes)

    genre = g.genre
    for name, b0, n in arrange(bars):
        big = name in ("a", "drop", "b")
        drop = name == "drop"
        t0 = b0 * g.bar
        if name in ("a", "drop", "b"):
            inst("crash", 0, [(t0, 2.0, 49, 100 if not drop else 116)], True)
        if name in ("intro", "break"):
            add(buf("fx"), t0 + (n - 2) * g.bar, riser(2 * g.bar))

        def chords_at(fn, every=1):
            for b in range(0, n, every):
                fn(b0 + b, [g.note(d, 1) for d in g.chord(b0 + b)])

        if genre == "synthwave":
            if name != "break":
                inst("drums", 24, g.drums(b0, n, [[0, 4, 8, 12]] if big else [[0, 8]], [4, 12] if name != "intro" else [], EIGHTHS, [14] if big else []), True)
                for b in range(n):
                    if big:
                        for s in (4, 12):
                            add(buf("clap"), (b0 + b) * g.bar + s * g.s16, clap(r), 0.9)
                    root = g.note(g.chord(b0 + b)[0], -1 if g.key > 42 else 0)
                    for s in range(0, 16, 2):
                        add(buf("bass"), (b0 + b) * g.bar + s * g.s16, synth_bass(root + (12 if s % 8 == 6 else 0), g.s16 * 1.7, r), 0.9)
            chords_at(lambda b, c: [add(buf("pad"), b * g.bar, supersaw(p, g.bar * 0.98, r, 7, 0.009, 0.25, 0.4, 2600 if not drop else 4200), 0.5) for p in c])
            for b in range(n):  # the arpeggio
                c = [g.note(d, 2) for d in g.chord(b0 + b, 4)]
                for s in range(16):
                    if name != "intro" or s % 2 == 0:
                        add(buf("arp"), (b0 + b) * g.bar + s * g.s16, pluck(c[[0, 2, 1, 3, 2, 1, 3, 2][s % 8]], g.s16 * 0.8, r, 2600 if not big else 4200), 0.45)
            if big:
                for s, d, p, v in g.melody(b0, n, 2, 100):
                    add(buf("lead"), s, supersaw(p, d, r, 5, 0.007, 0.012, 0.1, 5200), 0.75)
            if name == "break":
                inst("keys", 4, g.melody(b0, n, 2, 84, True))
        elif genre == "dnb":
            k = [[0, 10], [0, 7, 10]] if not drop else [[0, 10], [0, 3, 10], [0, 10], [0, 7, 10, 13]]
            if name != "break":
                inst("drums", 16, g.drums(b0, n, k if name != "intro" else [[0]], [4, 12] if name != "intro" else [], EIGHTHS if name == "intro" else FULL16, [6] if big else [], [7, 9, 15] if big else []), True)
            if big or name == "out":
                pat = r.choice([[(0, 6), (6, 4), (10, 6)], [(0, 3), (3, 3), (6, 4), (10, 2), (12, 4)], [(0, 10), (10, 3), (13, 3)]])
                for b in range(n):
                    root = g.note(g.chord(b0 + b)[0], 0 if g.key < 40 else -1)
                    for i, (s, d) in enumerate(pat):
                        up = r.choice([0, 0, 0, 12, 7]) if i else 0
                        add(buf("bass"), (b0 + b) * g.bar + s * g.s16, reese(root + up, d * g.s16 * 0.95, r, 900 if drop else 600), 0.85)
            chords_at(lambda b, c: [add(buf("pad"), b * g.bar, supersaw(p + 12 * (name == "break"), g.bar, r, 7, 0.011, 0.4, 0.6, 2200), 0.5) for p in c])
            if name in ("intro", "break", "b"):
                inst("keys", 0 if name != "b" else 11, g.melody(b0, n, 2, 82, name == "intro"))
            if drop:
                for s, d, p, v in g.melody(b0, n, 2, 100):
                    add(buf("lead"), s, supersaw(p, d, r, 7, 0.011, 0.006, 0.08, 7000), 0.6)
        elif genre == "house":
            if name != "break":
                inst("drums", 24, g.drums(b0, n, [[0, 4, 8, 12]], [], [0, 4, 8, 12] if name == "intro" else FULL16, [2, 6, 10, 14] if big else []), True)
                if name != "intro":
                    for b in range(n):
                        for s in (4, 12):
                            add(buf("clap"), (b0 + b) * g.bar + s * g.s16, clap(r), 1.0)
            stabs = r.choice([[0, 3, 6, 10, 12], [0, 3, 6, 8, 11, 14], [2, 6, 10, 14]])
            for b in range(n):
                c = [g.note(d, 1) for d in g.chord(b0 + b, 4)]
                if name == "break":
                    for p in c:
                        add(buf("pad"), (b0 + b) * g.bar, supersaw(p, g.bar, r, 7, 0.01, 0.3, 0.4, 1200 + 3000 * b / n), 0.6)
                elif name != "intro":
                    for s in stabs:
                        for p in c:
                            add(buf("stab"), (b0 + b) * g.bar + s * g.s16, supersaw(p, g.s16 * 1.4, r, 7, 0.012, 0.004, 0.06, 6500 if drop else 3200), 0.45)
                if name != "break":
                    root = g.note(g.chord(b0 + b)[0], -1 if g.key > 41 else 0)
                    for s in (2, 3, 6, 7, 10, 11, 14, 15) if big else (2, 6, 10, 14):
                        add(buf("bass"), (b0 + b) * g.bar + s * g.s16, synth_bass(root + (12 if s in (7, 15) else 0), g.s16 * 0.9, r, 1300 if drop else 800), 1.0)
            if name in ("break", "b"):
                inst("keys", 0, g.melody(b0, n, 2, 88))
            if drop:
                for s, d, p, v in g.melody(b0, n, 2, 100):
                    add(buf("lead"), s, pluck(p + 12, d, r, 6000), 0.7)
        elif genre == "rock":
            k = r.choice([[[0, 2, 8, 10], [0, 6, 8, 11]], [[0, 3, 8, 10], [0, 3, 6, 10]], [[0, 8, 10], [0, 2, 8, 11, 14]]])
            half = name == "break"
            inst("drums", 16, g.drums(b0, n, k if not half else [[0, 10]], ([4, 12] if not half else [8]) if name != "intro" else [12], EIGHTHS if not drop else [], EIGHTHS[::2] if drop else ([14] if big else []), [7, 9] if big else []), True)
            chug = r.choice([[0, 2, 3, 6, 8, 10, 11, 14], [0, 1, 2, 4, 6, 7, 8, 10, 12, 14], [0, 3, 6, 8, 11, 14]])
            for b in range(n):
                root = g.note(g.chord(b0 + b)[0], 0)
                root = root + 12 if root < 38 else root
                bt = (b0 + b) * g.bar
                inst("bass", 34, [(bt + s * g.s16, g.s16 * 1.7, root - 12, 108) for s in (chug if not half else [0, 8])])
                for side in ("gtr_l", "gtr_r"):
                    late = r.uniform(0.004, 0.014) if side == "gtr_r" else 0.0
                    if drop or name == "b" or half:  # open chords
                        for s, d in ([(0, 6), (6, 6), (12, 4)] if not half else [(0, 16)]):
                            inst(side, 30, [(bt + s * g.s16 + late, d * g.s16 * 0.95, root + i, 104 + r.randint(-5, 5)) for i in (0, 7, 12)])
                    else:  # palm-muted riff
                        for s in chug:
                            open_note = s in (0, 14)
                            inst(side, 30, [(bt + s * g.s16 + late, g.s16 * (1.6 if open_note else 0.7), root + i, (112 if open_note else 88) + r.randint(-6, 6)) for i in (0, 7)])
            if name in ("a", "drop", "b"):
                inst("solo", 29, g.melody(b0, n, 2 if g.key < 42 else 1, 108))
            if half:
                inst("keys", 18, [(b * g.bar, g.bar * 0.98, p, 70) for b in range(b0, b0 + n) for p in [g.note(d, 1) for d in g.chord(b)]])
        elif genre == "funk":
            k = r.choice([[[0, 6, 10], [0, 3, 10]], [[0, 7, 10], [0, 2, 10, 13]]])
            inst("drums", 8, g.drums(b0, n, k if name != "break" else [[0]], [4, 12], FULL16 if big else EIGHTHS, [14] if big else [], [7, 9, 15]), True)
            line = r.choice([[(0, 2, 0), (3, 1, 0), (6, 1, 7), (7, 1, 10), (8, 2, 12), (11, 1, 10), (14, 2, 7)],
                             [(0, 3, 0), (4, 1, 12), (6, 1, 10), (8, 1, 7), (10, 2, 5), (13, 1, 3), (14, 2, 0)]])
            for b in range(n):
                root = g.note(g.chord(b0 + b)[0], -1 if g.key > 42 else 0)
                bt = (b0 + b) * g.bar
                inst("bass", 36 if drop else 33, [(bt + s * g.s16, d * g.s16 * 0.8, root + up, 112 - 12 * (s % 4 != 0)) for s, d, up in line])
                c = [g.note(d, 1) + (12 if g.key < 42 else 0) for d in g.chord(b0 + b, 4)]
                if name != "intro":
                    inst("wah", 27, [(bt + s * g.s16, g.s16 * 0.5, p, 78 + r.randint(-8, 8)) for s in (2, 3, 6, 10, 11, 14) for p in c[1:]])
                inst("organ", 16, [(bt + s * g.s16, d * g.s16, p, 74) for s, d in ((0, 3), (6, 2), (10, 5)) for p in c])
            if big:
                brass = [x for x in g.melody(b0, n, 2 if g.key < 42 else 1, 104)]
                inst("brass", 61, brass)
                inst("sax", 66, [(s, d, p - 12, v) for s, d, p, v in brass])
        elif genre == "trap":
            k = [[0, 6, 10], [0, 3, 11], [0, 6, 10], [0, 7, 10, 13]]
            if name != "break":
                hats = EIGHTHS if name == "intro" else FULL16
                inst("drums", 25, g.drums(b0, n, k, [8] if name != "intro" else [], hats, [14] if big else []), True)
                for b in range(n):
                    bt = (b0 + b) * g.bar
                    if name != "intro":
                        add(buf("clap"), bt + 8 * g.s16, clap(r), 1.2)
                    if big and b % 2:  # the hi-hat roll
                        inst("drums", 25, [(bt + 12 * g.s16 + i * g.s16 / 3 * 2, 0.03, 42, 60 + 8 * i) for i in range(6)], True)
                    root = g.note(g.chord(b0 + b)[0], -1 if g.key > 40 else 0)
                    for s, d in ((0, 6), (6, 4), (10, 6)):
                        add(buf("sub"), bt + s * g.s16, sub808(root + (12 if s == 10 and b % 4 == 3 else 0), d * g.s16 * 0.95, r), 0.9)
            for b in range(n):
                c = [g.note(d, 1) for d in g.chord(b0 + b)]
                inst("strings", 48, [((b0 + b) * g.bar, g.bar, p, 84) for p in c])
                if drop:
                    inst("brass", 61, [((b0 + b) * g.bar + s * g.s16, d * g.s16, p, 112) for s, d in ((0, 3), (6, 2), (10, 4)) for p in (c[0] - 12, c[0], c[2] - 12)])
                    inst("choir", 52, [((b0 + b) * g.bar, g.bar, p + 12, 90) for p in c])
            inst("bells", 14 if big else 11, g.melody(b0, n, 2, 92, name == "intro"))
        else:  # chill
            k = [[0, 7, 10], [0, 10]]
            if name not in ("intro", "break"):
                inst("drums", 32, g.drums(b0, n, k, [4, 12], EIGHTHS, [14], [7, 15], fill=drop), True)
            for b in range(n):
                bt = (b0 + b) * g.bar
                c = [g.note(d, 1) for d in g.chord(b0 + b, 4)]
                inst("keys", 4, [(bt + s * g.s16 + i * 0.012, d * g.s16, p, 66 + r.randint(-8, 8)) for s, d in ((0, 7), (7, 9)) for i, p in enumerate(c)])
                for p in c[:3]:
                    add(buf("pad"), bt, supersaw(p, g.bar, r, 5, 0.007, 0.6, 0.8, 1300), 0.45)
                if name != "intro":
                    root = g.note(g.chord(b0 + b)[0], -1 if g.key > 42 else 0)
                    inst("bass", 35, [(bt + s * g.s16, d * g.s16, root + up, 92) for s, d, up in ((0, 5, 0), (7, 3, 0), (10, 4, 7), (14, 2, 12))])
            if name != "intro":
                inst("guitar", 27 if drop else 11, g.melody(b0, n, 1 if drop else 2, 80, name in ("break", "out")))

    # name: gain, reverb, echo, sidechain
    mix = {"drums": (1.0, 0.05, 0, 0), "crash": (0.5, 0.15, 0, 0), "clap": (0.42, 0.12, 0, 0), "fx": (0.5, 0.2, 0, 0), "bass": (0.62, 0, 0, 1), "sub": (0.75, 0, 0, 0.6),
           "pad": (0.42, 0.3, 0, 1), "arp": (0.4, 0.15, 0.4, 0.7), "lead": (0.5, 0.2, 0.3, 0.4), "stab": (0.42, 0.18, 0.12, 1), "keys": (0.9, 0.25, 0.22, 0.4),
           "gtr_l": (0.3, 0.05, 0, 0), "gtr_r": (0.3, 0.05, 0, 0), "solo": (0.36, 0.2, 0.25, 0), "wah": (0.55, 0.08, 0.05, 0), "organ": (0.5, 0.1, 0, 0),
           "brass": (0.75, 0.15, 0.05, 0), "sax": (0.5, 0.12, 0, 0), "strings": (0.7, 0.25, 0, 0.5), "choir": (0.6, 0.3, 0, 0.5), "bells": (0.75, 0.3, 0.35, 0), "guitar": (0.8, 0.22, 0.25, 0)}
    punch = {"synthwave": 0.8, "dnb": 0.7, "house": 1.0, "rock": 0.3, "funk": 0.25, "trap": 0.75, "chill": 0.35}[genre]
    depth = {"synthwave": 0.45, "dnb": 0.35, "house": 0.75, "trap": 0.4, "chill": 0.2}.get(genre, 0.0)
    for name, (program, is_drums, notes) in midi.items():
        synth[name] = play_midi(notes, program, length, is_drums) * 2.2 + synth.get(name, 0)
    if "gtr_l" in synth:
        for side, pan in (("gtr_l", (1.0, 0.15)), ("gtr_r", (0.15, 1.0))):
            synth[side] = amp(synth[side].mean(1, keepdims=True), 5.0) * np.array([pan])
        synth["solo"] = amp(synth["solo"], 3.0)
        synth["bass"] = np.tanh(synth["bass"] * 1.8) * 0.7
    if "wah" in synth:
        w = 0.5 + 0.5 * np.sin(2 * np.pi * np.arange(length) / SR / g.beat)[:, None]
        synth["wah"] = filt(synth["wah"], "band", [500, 1400]) * (1 - w) + filt(synth["wah"], "band", [1200, 3600]) * w
        synth["wah"] = synth["wah"] * np.array([[1.2, 0.5]])
    if "organ" in synth:
        synth["organ"] = synth["organ"] * np.array([[0.5, 1.1]])
    kicks = np.zeros((length, 2))
    one = kick(1.0 if genre != "dnb" else 1.4)
    for t in g.kicks:
        add(kicks, t, one)
    duck = pump(length, g.kicks, depth, min(0.3, g.beat * 0.85)) if depth else 1.0
    dry, wet, ech = kicks * punch, np.zeros((length, 2)), np.zeros((length, 2))
    for name, y in synth.items():
        gain, rv, ec, sc = mix[name]
        if name not in ("bass", "sub", "drums"):
            y = filt(y, "high", 140)
        rms = np.sqrt(np.mean(y[np.abs(y).max(1) > 1e-4] ** 2)) if np.abs(y).max() > 1e-4 else 1.0
        y = y * (0.16 / rms) * gain * (1 - sc + sc * duck)  # every part starts equally loud; the table decides
        dry += y
        wet += y * rv
        ech += y * ec
    out = dry + reverb(wet, 1.8 if genre != "chill" else 2.8) * 1.0 + echo(ech, g.beat * 0.75)
    # The tail rings on over the first bar, so the track loops without a seam.
    end = int(bars * g.bar * SR)
    tail = out[end:]
    out = out[:end]
    out[: len(tail)] += tail
    return master(out), bars * g.bar


def master(x):
    x = filt(x, "high", 28)
    x = x + 0.22 * filt(x, "high", 7000, 1)  # air
    lo = filt(x, "low", 120)
    x = x - lo + lo.mean(1, keepdims=True)  # the lows stay in the middle
    # Glue: a slow compressor on the loudness, then a soft clipper.
    n = int(0.05 * SR)
    p = np.convolve((x ** 2).mean(1), np.ones(n) / n, "same")
    level = np.sqrt(p + 1e-9)
    target = np.percentile(level, 70)
    x = x * (np.minimum(1.0, (target / level)) ** 0.5)[:, None]
    x = x / np.percentile(np.abs(x), 99.5) * 0.8
    x = np.tanh(x * 1.15)
    return x / np.abs(x).max() * 0.89


def lufs(path):
    e = subprocess.run(["ffmpeg", "-nostats", "-i", path, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(e[e.rindex("I:") + 2:].split("LUFS")[0])


def build(job):
    spec, out_dir, quality, loud = job
    np.random.seed(1)
    x, secs = compose(spec)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, spec[0] + ".ogg")
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, "a.f32")
        wav = os.path.join(tmp, "a.wav")
        x.astype(np.float32).tofile(raw)
        src = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", raw]
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error"] + src + [wav], check=True)
        gain = min(loud - lufs(wav), 0.0)  # all tracks equally loud, never pushed into clipping
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error"] + src + ["-af", "volume=%.2fdB" % gain, "-c:a", "libvorbis", "-q:a", str(quality),
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)
    return "%-18s %-10s %5.1f s  %6.1f LUFS  %4d kB" % (spec[0], spec[2], secs, lufs(path), os.path.getsize(path) // 1024)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--quality", type=float, default=1.5)
    ap.add_argument("--loudness", type=float, default=-14.0)
    a = ap.parse_args()
    want = [t for t in TRACKS if not a.only or t[0] in a.only.split(",")]
    with ProcessPoolExecutor(a.jobs) as ex:
        for line in ex.map(build, [(t, a.out, a.quality, a.loudness) for t in want]):
            print(line, flush=True)
