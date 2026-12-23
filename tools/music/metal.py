"""The band behind Torque Riot's metal (2.2.3): modelled strings through a modelled amplifier, a drum kit
that hits, and songs written as riffs. compose.py brings the mixing desk.

A guitar note is a plucked string (a noise burst going round a delay line that dulls it a little each time);
palm muting is the hand taking the highs and the ring away. The amplifier is what makes it metal: tight
lows, several valves driven one into the next, and the dull, honking loudspeaker of a 4x12 cabinet.
"""
import math, random
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, firwin2, lfilter

SR = 44100
MINOR, PHRYG, DORIAN, HARM = [0, 2, 3, 5, 7, 8, 10], [0, 1, 3, 5, 7, 8, 10], [0, 2, 3, 5, 7, 9, 10], [0, 2, 3, 5, 7, 8, 11]


def filt(x, kind, freq, order=2):
    return sosfilt(butter(order, np.clip(np.asarray(freq) / (SR / 2), 1e-4, 0.98), kind, output="sos"), x, axis=0)


def hz(p):
    return 440.0 * 2 ** ((p - 69) / 12)


# ------------------------------------------------------------------ strings

def string(p, dur, seed, mute=0.0, bright=0.75, ring=0.9975):
    """A plucked string `dur` s long. mute 0..1: the palm on the bridge."""
    f = hz(p)
    n = int((dur + 0.03) * SR)
    period = SR / f - 0.5
    d = int(period)
    frac = period - d
    rng = np.random.default_rng(seed)
    burst = rng.uniform(-1, 1, d)
    burst = lfilter([bright], [1, bright - 1], burst)
    pick = max(1, int(d * 0.13))  # struck near the bridge: a comb of missing overtones
    burst = burst - 0.9 * np.roll(burst, pick)
    x = np.zeros(n)
    m = min(n, d)
    x[:m] = burst[:m]
    # The loop: y[i] = x[i] + g * lowpass(y)[i - d]. The palm dulls the lowpass and drains the loop.
    g = ring ** (110.0 / f) if mute == 0 else math.exp(-1.0 / (f * (0.022 + 0.07 * (1 - mute))))
    s = 0.5 * (0.35 + 0.65 * mute)
    b0, b1, b2 = (1 - s) * (1 - frac), (1 - s) * frac + s * (1 - frac), s * frac
    a = np.zeros(d + 3)
    a[0] = 1.0
    a[d] -= g * b0
    a[d + 1] -= g * b1
    a[d + 2] -= g * b2
    y = lfilter([1.0], a, x)
    y /= np.abs(y).max() + 1e-9
    k = min(n, int(0.012 * SR))
    y[-k:] *= np.linspace(1, 0, k)
    return y


def lead_note(p, dur, seed, bend=0.0, vib=0.0, slide=0.0):
    """A singing lead: a rich steady tone (the amplifier feeds the string), bent up into the note, shaken as it lasts."""
    n = int((dur + 0.02) * SR)
    t = np.arange(n) / SR
    cents = -bend * np.exp(-t * 26) + slide * np.exp(-t * 40)
    cents = cents + vib * np.clip((t - 0.16) * 5, 0, 1) * np.sin(2 * np.pi * 5.6 * t)
    ph = np.cumsum(hz(p) * 2 ** (cents / 12)) / SR
    y = np.zeros(n)
    for k in range(1, 15):
        if hz(p) * k > 9000:
            break
        y += np.sin(2 * np.pi * k * ph + k * 0.7) * (1.0 / k ** 1.15) * abs(math.sin(math.pi * k * 0.19) + 0.12)
    pick = np.random.default_rng(seed).normal(size=n) * np.exp(-t * 260) * 0.5
    e = np.minimum(1, t * 220) * (0.72 + 0.28 * np.exp(-t * 5))
    k = min(n, int(0.02 * SR))
    e[-k:] *= np.linspace(1, 0, k)
    return (y / 1.6 + pick) * e


# ------------------------------------------------------------------ amplifier and cabinet

def _cab(seed):
    f = [0, 60, 95, 130, 260, 420, 800, 1500, 2300, 3100, 4000, 4900, 6200, 8500, SR / 2]
    db = [-60, -18, -1, 4.5, 2, -2.5, -4, -2.5, 0.5, 1.5, -1, -10, -25, -46, -70]
    r = np.random.default_rng(seed)
    db = np.array(db) + np.concatenate([[0, 0], r.uniform(-1.3, 1.3, len(db) - 4), [0, 0]])
    h = firwin2(1025, f, 10 ** (db / 20), fs=SR)
    c = np.fft.rfft(h, 4096)  # minimum phase: a loudspeaker answers at once
    lg = np.fft.irfft(np.log(np.maximum(np.abs(c), 1e-5)))
    w = np.zeros(4096)
    w[0] = 1
    w[1:2048] = 2
    w[2048] = 1
    return np.fft.irfft(np.exp(np.fft.rfft(lg * w)))[:900]


def _up(x):
    y = np.zeros(len(x) * 4)
    y[::4] = x * 4
    return sosfilt(_AA, y)


_AA = butter(8, 18000 / (SR * 2), output="sos")


def amplifier(x, gain, cab, tight=130.0, bark=1.0):
    """High gain without fizz: four times oversampled, three stages, each asymmetrical and DC-blocked."""
    x = x / (np.sqrt(np.mean(x ** 2)) + 1e-9) * 0.1
    x = filt(x, "high", tight)
    x = x + bark * filt(x, "band", [650, 1700], 1)
    gate = np.sqrt(np.convolve(x ** 2, np.ones(600) / 600, "same"))
    y = _up(x)
    for stage, (drive, bias) in enumerate(((gain, 0.15), (3.2, -0.2), (2.0, 0.08))):
        y = np.tanh(y * drive + bias) - math.tanh(bias)
        y = lfilter([1, -1], [1, -0.9993], y)
        if stage < 2:
            y = sosfilt(_ST, y)
    y = sosfilt(_AA, y)[::4]
    y = y * np.clip(gate / 0.012, 0, 1) ** 1.5
    return fftconvolve(y, _cab(cab))[: len(x)]


_ST = butter(1, 7500 / (SR * 2), output="sos")


# ------------------------------------------------------------------ drums (over the sampled kit)

def metal_kick():
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * np.cumsum(52 + 130 * np.exp(-t * 55)) / SR) * np.exp(-t * 17)
    r = np.random.default_rng(1)
    beater = filt(r.normal(size=n), "band", [2600, 6000]) * np.exp(-t * 210) * 1.5
    y = np.tanh(1.8 * body + beater)
    return np.stack([y, y], 1) * 0.8


def metal_snare(seed):
    n = int(0.26 * SR)
    t = np.arange(n) / SR
    r = np.random.default_rng(seed)
    shell = np.sin(2 * np.pi * np.cumsum(188 + 60 * np.exp(-t * 60)) / SR) * np.exp(-t * 24)
    shell += 0.5 * np.sin(2 * np.pi * 331 * t) * np.exp(-t * 34)
    wires = filt(r.normal(size=(n, 2)), "band", [1700, 9000]) * np.exp(-t * 19)[:, None]
    crack = filt(r.normal(size=n), "band", [900, 4500]) * np.exp(-t * 130)
    return np.tanh((shell * 0.9 + crack * 1.6)[:, None] + wires * 0.85) * 0.75


# ------------------------------------------------------------------ writing

# Riffs: one bar in sixteenths, (start, length, step above the root in semitones, palm muted, chord?)
GALLOP = [(0, 2, 0, 1, 0), (2, 1, 0, 1, 0), (3, 1, 0, 1, 0), (4, 2, 0, 1, 0), (6, 1, 0, 1, 0), (7, 1, 0, 1, 0)]


def riff(rng, scale, style):
    """Two bars: a figure on the open string with a phrase climbing out of it, then the same turned round."""
    def deg(d):
        return scale[d % 7] + 12 * (d // 7)
    if style == "gallop":
        head = [x for x in GALLOP]
    elif style == "thrash":
        head = [(i, 1, 0, 1, 0) for i in range(8)]
        for i in rng.sample([2, 3, 5, 6], 2):
            head[i] = (i, 1, deg(rng.choice([1, 2, 4])), 0, 0)
    elif style == "groove":
        head = [(s, d, 0, 1, 1) for s, d in rng.choice([[(0, 2), (3, 2), (6, 2)], [(0, 1), (1, 1), (3, 2), (6, 1), (7, 1)], [(0, 3), (3, 3), (6, 2)]])]
    else:  # hard rock: open chords that breathe
        head = [(0, 3, 0, 0, 1), (4, 1, 0, 1, 0), (5, 1, 0, 1, 0), (6, 2, deg(rng.choice([2, 3])), 0, 1)]
    walk = rng.choice([[2, 1, 0, -1], [3, 2, 1, 2], [1, 2, 3, 4], [4, 3, 2, 1], [0, 2, 3, 2], [6, 4, 3, 1]])
    lens = rng.choice([[2, 2, 2, 2], [3, 3, 2], [2, 1, 1, 4], [3, 1, 4], [4, 4]])
    tail_a, tail_b, at = [], [], 8
    for i, d in enumerate(lens):
        tail_a.append((at, d, deg(walk[i]), 0, 1 if style != "thrash" or d > 2 else 0))
        tail_b.append((at, d, deg(walk[-1 - i] + (2 if i == len(lens) - 1 else 0)), 0, 1))
        at += d
    return [head + tail_a, head + ([(s + 8, d, u, m, c) for s, d, u, m, c in head] if rng.random() < 0.5 else tail_b)]


class Band:
    """Collects what everybody plays, then sends each through their own amplifier."""

    def __init__(self, g, length, tuning):
        self.g, self.length, self.low = g, length, tuning
        self.tracks = {k: np.zeros(length) for k in ("gtr_l", "gtr_r", "bass", "solo", "harm")}
        self.cache = {}
        self.kicks, self.snares = [], []

    def _pluck(self, p, dur, take, mute):
        key = (p, round(dur, 3), take, mute)
        if key not in self.cache:
            self.cache[key] = string(p, dur, p * 7 + take * 101 + int(mute * 10), mute)
        return self.cache[key]

    def _put(self, name, at, y, gain):
        i = int(at * SR)
        n = min(len(y), self.length - i)
        if i >= 0 and n > 0:
            self.tracks[name][i:i + n] += y[:n] * gain

    def guitars(self, at, dur, p, mute, chord):
        """Both rhythm guitars: the same part played twice, never quite alike."""
        r = self.g.rng
        for side in ("gtr_l", "gtr_r"):
            t = at + abs(r.gauss(0, 0.0035)) + (0.006 if side == "gtr_r" else 0.0)
            take = r.randrange(3) + (3 if side == "gtr_r" else 0)
            for k in ((0, 7, 12) if chord else (0,)):
                self._put(side, t + k * 0.0004, self._pluck(p + k, dur * (0.95 if not mute else 0.9), take, 0.75 if mute else 0.0), (1.0 if k == 0 else 0.72) * r.uniform(0.88, 1.0))

    def bass(self, at, dur, p, mute):
        self._put("bass", at + 0.002, self._pluck(p, dur * 0.96, 9, 0.35 if mute else 0.0), 1.0)

    def play_riff(self, bars2, bar0, n, roots):
        g = self.g
        for b in range(n):
            root = self.low + roots[(b // 2) % len(roots)]
            for s, d, up, mute, chord in bars2[b % 2]:
                at = (bar0 + b) * g.bar + s * g.s16
                self.guitars(at, d * g.s16, root + up, mute, chord)
                self.bass(at, d * g.s16, root + up - (12 if root + up >= 40 else 0), mute)

    def chords(self, bar0, n, roots, hits, driving=True):
        g = self.g
        for b in range(n):
            root = self.low + roots[b % len(roots)]
            for s, d in hits:
                self.guitars((bar0 + b) * g.bar + s * g.s16, d * g.s16, root, 0, 1)
            low = root - (12 if root >= 40 else 0)
            for s in (range(0, 16, 2) if driving else [0]):
                self.bass((bar0 + b) * g.bar + s * g.s16, (2 if driving else 16) * g.s16, low, 0)

    def lead(self, notes, harmony=None):
        """notes: (s, dur, pitch, velocity)."""
        r = self.g.rng
        for i, (s, d, p, v) in enumerate(notes):
            long = d > 0.3
            y = lead_note(p, d, i, bend=r.choice([0, 0, 1, 2]) if long else 0, vib=0.32 if long else 0.0, slide=0 if long else r.choice([0, 0, -1]))
            self._put("solo", s, y, v / 110)
            if harmony is not None:
                self._put("harm", s + 0.004, lead_note(harmony(p), d, i + 500, vib=0.28 if long else 0.0), v / 110)

    def sound(self, gain):
        """name -> stereo audio."""
        out = {}
        for name, pan, cab in (("gtr_l", (1.0, 0.12), 1), ("gtr_r", (0.12, 1.0), 2)):
            out[name] = amplifier(self.tracks[name], gain, cab)[:, None] * np.array([pan])
        b = self.tracks["bass"]
        if np.abs(b).max() > 0:
            b = b / (np.sqrt(np.mean(b ** 2)) + 1e-9) * 0.2
            growl = filt(np.tanh(filt(b, "band", [250, 2500]) * 9), "low", 3600) * 0.4
            b = np.tanh(filt(b, "low", 260) * 1.6) + growl
            out["bass"] = np.stack([b, b], 1)
        for name, pan in (("solo", (0.9, 0.75)), ("harm", (0.55, 0.95))):
            if np.abs(self.tracks[name]).max() > 0:
                out[name] = amplifier(self.tracks[name], gain * 0.45, 3 if name == "solo" else 4, 200, 0.6)[:, None] * np.array([pan])
        return out


def solo(g, bar0, n, octave):
    """A guitar solo over n bars: runs up and down the scale, licks repeated, long notes to breathe on."""
    r, out = g.rng, []
    at = 7
    for b in range(n):
        t0 = (bar0 + b) * g.bar
        root = g.prog[b % len(g.prog)]
        kind = "cry" if b % 4 == 0 else ("run" if b % 4 in (1, 3) else "lick")
        if kind == "cry":
            tones = [root + k + 7 * o for k in (0, 2, 4) for o in (0, 1)]
            at = min(tones, key=lambda t: abs(t - 9) + r.random() * 3)
            out += [(t0, g.s16 * 9, at), (t0 + g.s16 * 10, g.s16 * 2, at + 1), (t0 + g.s16 * 12, g.s16 * 4, at - 1)]
        elif kind == "run":
            way = 1 if at < 8 else -1
            cell = r.choice([[0, 1, 2, 1], [0, 1, 2, 3], [0, 2, 1, 3]])
            for i in range(16):
                out.append((t0 + i * g.s16, g.s16 * 0.98, at + way * (i // 4 + cell[i % 4])))
            at += way * 4
        else:
            lick = r.choice([[0, 2, 4], [4, 2, 0], [0, 3, 1]])
            for i in range(15 if g.bpm > 150 else 12):
                out.append((t0 + i * g.s16, g.s16 * 0.98, at + lick[i % 3]))
            out.append((t0 + 15 * g.s16, g.s16, at))
    return [(s, d, g.note(deg, octave), 104 + r.randint(-6, 6)) for s, d, deg in out]


def beat(kind, r):
    """(kick patterns, snares, hats or ride, bell) in sixteenths."""
    if kind == "double":
        return [list(range(16))], [4, 12], range(0, 16, 2)
    if kind == "skank":
        return [[0, 2, 4, 6, 8, 10, 12, 14]], [2, 6, 10, 14], range(0, 16, 4)
    if kind == "gallop":
        return [[0, 2, 3, 4, 6, 7, 8, 10, 11, 12, 14, 15]], [4, 12], range(0, 16, 4)
    if kind == "half":
        return [[0, 3, 6, 10], [0, 1, 3, 10, 14]], [8], range(0, 16, 4)
    return r.choice([[[0, 6, 8, 10], [0, 3, 8, 10]], [[0, 2, 8, 11], [0, 6, 7, 10]]]), [4, 12], range(0, 16, 2)
