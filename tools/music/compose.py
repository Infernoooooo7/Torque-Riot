#!/usr/bin/env python3
"""Torque Riot's soundtrack: every track is composed, played, mixed and mastered by this script.

Original music: rock and heavy metal. Guitars, bass, kick and snare are modelled in metal.py; cymbals, toms and
strings come from FluidR3 GM (MIT, Frank Wen; Ubuntu package fluid-soundfont-gm).
Needs fluidsynth, ffmpeg, numpy, scipy.   python3 tools/music/compose.py [--only id,id] [--jobs 4] [--out dir]
"""
import argparse, math, os, random, struct, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
import metal
from metal import MINOR, PHRYG, DORIAN, HARM

SR = 44100
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/music")

# id, title, style, bpm, lowest string (MIDI), scale, riff roots, chorus roots (scale degrees), seed
TRACKS = [
    ("rust_hammer", "Rust Hammer", "thrash", 178, 40, MINOR, [0, 0, 5, 6], [5, 6, 0, 0], 101),
    ("throat_of_the_v8", "Throat of the V8", "groove", 118, 38, PHRYG, [0, 0, 1, 0], [0, 5, 6, 1], 102),
    ("chain_lightning", "Chain Lightning", "gallop", 164, 40, MINOR, [0, 5, 6, 0], [5, 6, 0, 2], 103),
    ("burn_the_barricade", "Burn the Barricade", "thrash", 190, 40, PHRYG, [0, 1, 0, 6], [0, 5, 3, 6], 104),
    ("iron_verdict", "Iron Verdict", "groove", 126, 36, MINOR, [0, 0, 3, 2], [0, 5, 2, 6], 105),
    ("teeth_and_gears", "Teeth and Gears", "groove", 134, 38, PHRYG, [0, 0, 6, 1], [5, 3, 6, 0], 106),
    ("last_plate_standing", "Last Plate Standing", "gallop", 152, 38, HARM, [0, 0, 5, 4], [0, 5, 2, 4], 107),
    ("scrapyard_sermon", "Scrapyard Sermon", "doom", 84, 36, PHRYG, [0, 1, 0, 6], [0, 5, 6, 0], 108),
    ("no_brakes", "No Brakes", "thrash", 184, 38, MINOR, [0, 2, 0, 6], [0, 5, 2, 6], 109),
    ("red_mist", "Red Mist", "gallop", 172, 40, HARM, [0, 5, 4, 0], [0, 2, 5, 4], 110),
    ("kerb_crusher", "Kerb Crusher", "hard", 142, 40, DORIAN, [0, 0, 3, 6], [3, 6, 0, 0], 111),
    ("nitro_saints", "Nitro Saints", "gallop", 168, 38, MINOR, [0, 6, 5, 6], [5, 6, 0, 0], 112),
    ("black_flag", "Black Flag Lap", "hard", 150, 40, MINOR, [0, 0, 6, 5], [0, 5, 2, 6], 113),
    ("redline_reaper", "Redline Reaper", "thrash", 186, 40, HARM, [0, 0, 5, 4], [0, 5, 2, 4], 114),
    ("wheels_of_iron", "Wheels of Iron", "gallop", 158, 40, DORIAN, [0, 6, 3, 0], [0, 3, 6, 0], 115),
    ("overrun", "Overrun", "hard", 146, 38, MINOR, [0, 5, 6, 0], [0, 6, 5, 6], 116),
    ("thunder_over_asphalt", "Thunder over Asphalt", "hard", 132, 38, MINOR, [0, 0, 5, 3], [5, 2, 6, 0], 117),
    ("garage_at_midnight", "Garage at Midnight", "ballad", 92, 40, MINOR, [0, 5, 2, 6], [5, 6, 0, 0], 118),
    ("cold_chrome", "Cold Chrome", "ballad", 86, 38, MINOR, [0, 3, 5, 6], [0, 5, 2, 6], 119),
    ("oil_and_ember", "Oil and Ember", "ballad", 98, 40, DORIAN, [0, 6, 3, 0], [0, 2, 6, 3], 120),
    ("denim_and_diesel", "Denim and Diesel", "hard", 116, 40, DORIAN, [0, 0, 3, 0], [6, 3, 0, 0], 121),
    ("gasoline_hymn", "Gasoline Hymn", "ballad", 80, 36, HARM, [0, 5, 3, 4], [0, 5, 2, 4], 122),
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


class Song:
    def __init__(self, spec):
        self.id, self.title, self.style, self.bpm, self.key, self.scale, self.prog, self.lift, seed = spec
        self.rng = random.Random(seed)
        self.beat = 60.0 / self.bpm
        self.bar = self.beat * 4
        self.s16 = self.beat / 4
        self.hook = self._hook()

    def note(self, degree, octave=0):
        n = len(self.scale)
        return self.key + 12 * (octave + degree // n) + self.scale[degree % n]

    def roots(self, degrees):
        """Semitones above the open string; the seventh goes below when there is room."""
        return [self.scale[d % 7] for d in degrees]

    def _hook(self):
        """Four bars to remember: a rhythm stated, answered, repeated and turned; strong beats on chord notes."""
        r = self.rng
        a, b = r.sample(RHYTHMS, 2)
        out, at = [], r.choice([2, 4])
        for bar, cell in enumerate([a, b, a, [(0, 12), (12, 4)]]):
            tones = [self.lift[bar % len(self.lift)] + k for k in (0, 2, 4, 7)]
            for s, d in cell:
                if s % 8 == 0:
                    want = [t + 7 * o for t in tones for o in (-1, 0, 1)]
                    at = min(want, key=lambda t: abs(t - at) + r.random() * 1.6)
                else:
                    at += r.choice([-1, -1, 1, 1, 2, -2])
                at = max(0, min(10, at))
                out.append((bar * 16 + s, d, at))
        return out

    def melody(self, bar0, bars, octave):
        out = []
        for start in range(0, bars, 4):
            for s, d, deg in self.hook:
                if s // 16 + start < bars:
                    out.append(((bar0 + start) * self.bar + s * self.s16, d * self.s16 * 0.97, self.note(deg, octave), 104 + self.rng.randint(-5, 5)))
        return out


RHYTHMS = [
    [(0, 6), (6, 2), (8, 4), (12, 4)], [(0, 4), (4, 2), (6, 6), (12, 4)], [(0, 3), (3, 3), (6, 2), (8, 8)],
    [(0, 8), (8, 3), (11, 3), (14, 2)], [(0, 6), (6, 6), (12, 2), (14, 2)], [(0, 2), (2, 2), (4, 4), (8, 6), (14, 2)],
]

# Sections (what, bars): every song says its riff, lifts, says it harder, breaks down, burns, and comes home.
SHAPES = {
    "fast": [("alone", 4), ("riff", 8), ("riff2", 8), ("lift", 8), ("riff", 8), ("break", 8), ("solo", 16), ("lift", 8), ("riff2", 8)],
    "mid": [("alone", 4), ("riff", 8), ("lift", 8), ("riff2", 8), ("break", 4), ("solo", 8), ("lift", 8), ("riff", 8)],
    "slow": [("clean", 4), ("clean2", 8), ("lift", 8), ("clean2", 4), ("solo", 8), ("lift", 8)],
    "doom": [("alone", 4), ("riff", 8), ("lift", 8), ("break", 4), ("solo", 8), ("riff2", 8)],
}
SHAPE_OF = {"thrash": "fast", "gallop": "fast", "groove": "mid", "hard": "mid", "ballad": "slow", "doom": "doom"}
GAIN = {"thrash": 15.0, "gallop": 12.0, "groove": 16.0, "hard": 7.0, "ballad": 7.5, "doom": 18.0}
CRASH, CRASH2, RIDE, BELL, CHINA, HAT, OPEN = 49, 57, 51, 53, 52, 42, 46


def compose(spec):
    g = Song(spec)
    r = g.rng
    shape = SHAPES[SHAPE_OF[g.style]]
    bars = sum(n for _, n in shape)
    length = int((bars * g.bar + 3.5) * SR)
    band = metal.Band(g, length, g.key)
    main = metal.riff(r, g.scale, {"doom": "groove", "ballad": "hard"}.get(g.style, g.style))
    second = metal.riff(r, g.scale, {"thrash": "gallop", "gallop": "thrash", "groove": "groove", "hard": "groove", "ballad": "hard", "doom": "doom"}[g.style])
    roots, lift = g.roots(g.prog), g.roots(g.lift)
    kit, clean, pad = [], np.zeros(length), []
    feel = {"thrash": "skank", "gallop": "gallop", "groove": "half", "hard": "rock", "ballad": "rock", "doom": "half"}[g.style]

    def play(kind, b0, n, ride, crash=True, fill=True):
        kicks, snares, _ = metal.beat(kind, r)
        for b in range(n):
            t0 = (b0 + b) * g.bar
            last = fill and b == n - 1
            for s in kicks[b % len(kicks)]:
                if not (last and s >= 8):
                    band.kicks.append((t0 + s * g.s16, 0.85 if len(kicks[0]) > 8 and s % 2 else 1.0))
            for s in snares:
                if not (last and s >= 8):
                    band.snares.append((t0 + s * g.s16, r.uniform(0.92, 1.0)))
            for s in range(0, 16, 2 if g.bpm > 170 and ride != HAT else 2 if ride == HAT else 4):
                if not (last and s >= 8):
                    kit.append((t0 + s * g.s16 + r.uniform(0, 0.004), 0.2, ride, (100 if s % 4 == 0 else 76) + r.randint(-6, 6)))
            if crash and b % 4 == 0:
                kit.append((t0, 1.5, CRASH if b % 8 == 0 else CRASH2, 112))
            if last:  # round the toms and into the next part
                for i, s in enumerate(r.choice([[8, 9, 10, 11, 12, 13, 14, 15], [8, 10, 11, 12, 14, 15], [8, 9, 10, 12, 13, 14]])):
                    if i < 2:
                        band.snares.append((t0 + s * g.s16, 0.8 + 0.1 * i))
                    else:
                        kit.append((t0 + s * g.s16, 0.3, [50, 48, 47, 45, 43, 41][min(5, i - 2)], 112 + r.randint(-5, 5)))
                    if i % 2 == 0:
                        band.kicks.append((t0 + s * g.s16, 0.9))

    def picked(b0, n, degrees):
        """A clean guitar walking through the chords, letting them ring."""
        for b in range(n):
            root = g.key + 12 + g.scale[degrees[b % len(degrees)] % 7]
            third = [x for x in (3, 4) if (root - g.key + x) % 12 in g.scale][:1] or [3]
            fig = [0, 7, 12, 12 + third[0], 19, 12 + third[0], 12, 7]
            for i, up in enumerate(fig):
                at = (b0 + b) * g.bar + i * g.s16 * 2
                y = metal.string(root + up, g.s16 * (16 - i * 2) + 0.5, b * 8 + i, 0.0, 0.55)
                k = int(at * SR)
                m = min(len(y), length - k)
                clean[k:k + m] += y[:m] * (0.8 if i else 1.0)

    at = 0
    for what, n in shape:
        if what == "alone":  # one guitar, then the band falls in on it
            keep = band.tracks["gtr_r"], band.tracks["bass"]
            band.tracks["gtr_r"], band.tracks["bass"] = np.zeros(length), np.zeros(length)
            band.play_riff(main, at, n // 2, roots)
            band.tracks["gtr_r"], band.tracks["bass"] = keep
            band.play_riff(main, at + n // 2, n - n // 2, roots)
            for s in range(0, 16 * (n // 2), 4):
                kit.append((at * g.bar + s * g.s16, 0.1, 44, 84))
            play("rock", at + n // 2, n - n // 2, OPEN)
        elif what == "riff":
            band.play_riff(main, at, n, roots)
            play(feel, at, n, HAT if g.style in ("hard", "groove") else RIDE)
        elif what == "riff2":
            band.play_riff(second, at, n, roots)
            play({"skank": "double", "gallop": "skank"}.get(feel, "rock"), at, n, RIDE)
        elif what == "lift":
            band.chords(at, n, lift, [(0, 6), (6, 6), (12, 4)] if g.style not in ("ballad", "doom") else [(0, 16)])
            band.lead(g.melody(at, n, 2 if g.key < 40 else 2), None)
            play("double" if g.style in ("thrash", "gallop") else "rock", at, n, BELL if g.bpm > 150 else OPEN)
            pad.append((at, n))
        elif what == "break":  # half the speed, twice the weight
            hits = r.choice([[(0, 2), (3, 2), (6, 2), (10, 1), (11, 1), (14, 2)], [(0, 3), (3, 3), (6, 2), (12, 1), (13, 1), (14, 1)]])
            low = [[(s, d, 0, 1, 1) for s, d in hits], [(s, d, 0, 1, 1) for s, d in hits[:-1]] + [(hits[-1][0], 2, g.scale[1], 0, 1)]]
            band.play_riff(low, at, n, [0])
            play("half", at, n, CHINA)
            for b in range(n):  # the kick drum plays what the guitars play
                for s, _ in hits:
                    band.kicks.append(((at + b) * g.bar + s * g.s16, 0.9))
        elif what == "solo":
            back = [(0, 6), (6, 6), (12, 4)] if g.style in ("hard", "ballad", "doom") else [(0, 3), (3, 3), (6, 2), (8, 3), (11, 3), (14, 2)]
            band.chords(at, n, roots, back)
            notes = metal.solo(g, at, n, 2)
            half = [x for x in notes if x[0] >= (at + n - 4) * g.bar]
            band.lead([x for x in notes if x not in half])
            band.lead(half, lambda p: _third(g, p))  # the last bars in harmony
            play("gallop" if g.style in ("thrash", "gallop") else "rock", at, n, RIDE)
        elif what in ("clean", "clean2"):
            picked(at, n, g.prog)
            pad.append((at, n))
            if what == "clean2":
                for b in range(n):
                    low = g.key + g.scale[g.prog[b % 4] % 7]
                    band.bass((at + b) * g.bar, g.bar * 0.95, low if low < 40 else low - 12, 0)
                play("rock", at, n, HAT, False)
        at += n

    parts = band.sound(GAIN[g.style])
    if np.abs(clean).max() > 0:
        c = filt(clean, "high", 150)
        wob = np.interp(np.arange(length) - 380 - 160 * np.sin(2 * np.pi * 0.7 * np.arange(length) / SR), np.arange(length), c)
        parts["clean"] = np.stack([c + 0.45 * wob, c - 0.45 * wob], 1)
    notes = []
    for b0, n in pad:  # strings, far back, under the big moments
        for b in range(n):
            d = (g.lift if g.style != "ballad" or b0 else g.prog)[b % 4]
            notes += [((b0 + b) * g.bar, g.bar, g.note(d + k, 2), 70) for k in (0, 2, 4)]
    parts["pad"] = play_midi(notes, 48, length)
    parts["kit"] = play_midi(kit, 16, length, True)
    drum, snare = np.zeros((length, 2)), np.zeros((length, 2))
    one = metal.metal_kick()
    for t, v in {round(t, 4): (t, v) for t, v in band.kicks}.values():
        add(drum, t, one, v)
    takes = [metal.metal_snare(i) for i in range(5)]
    for i, (t, v) in enumerate(band.snares):
        add(snare, t + 0.001, takes[i % 5], v)

    # name: gain, reverb, echo
    mix = {"gtr_l": (0.60, 0.04, 0), "gtr_r": (0.60, 0.04, 0), "bass": (0.72, 0, 0), "solo": (0.66, 0.16, 0.22), "harm": (0.5, 0.16, 0.2),
           "clean": (0.85, 0.3, 0.2), "pad": (0.2, 0.3, 0), "kit": (0.5, 0.1, 0)}
    dry, wet, ech = drum * 0.62 + snare * 0.62, snare * 0.13 + drum * 0.01, np.zeros((length, 2))
    for name, y in parts.items():
        gain, rv, ec = mix[name]
        if name != "bass":
            y = filt(y, "high", 95 if name.startswith("gtr") else 160)
        loud = np.abs(y).max(1) > 1e-3
        rms = np.sqrt(np.mean(y[loud] ** 2)) if loud.any() else 1.0
        y = y * (0.16 / rms) * gain
        dry += y
        wet += y * rv
        ech += y * ec
    out = dry + reverb(wet, 1.6) + echo(ech, g.beat * 0.75)
    # The tail rings on over the first bar, so the track loops without a seam.
    end = int(bars * g.bar * SR)
    tail = out[end:]
    out = out[:end]
    out[: len(tail)] += tail
    return master(out), bars * g.bar


def _third(g, p):
    """The scale's third above a note."""
    up = p + 3
    while (up - g.key) % 12 not in g.scale:
        up += 1
    return up


def master(x):
    x = filt(x, "high", 28)
    x = x - 0.34 * filt(x, "high", 2200, 1)  # a phone's speaker shouts up there by itself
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
