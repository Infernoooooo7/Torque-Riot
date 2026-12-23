#!/usr/bin/env python3
"""Synthesise assets/audio/startup.ogg: the sound of the start-up show (src/ui/start_show.gd, same times
as data/ui_motion.tres). Everything is computed here; no samples. Needs numpy, scipy and ffmpeg."""
import subprocess
import sys
import numpy as np
from scipy.signal import butter, lfilter, sosfilt
from scipy.io import wavfile

SR, LEN = 44100, 5.0
STARTER, CATCH, LAUNCH, HIT = 0.2, 0.75, 2.2, 2.9
rng = np.random.default_rng(22)
n = int(SR * LEN)
t = np.arange(n) / SR


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), x)


def env(points):
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


noise = rng.normal(size=n)
# starter motor: a whir chopped by the compression strokes
starter = env([(STARTER, 0), (STARTER + .04, 1), (CATCH, 1), (CATCH + .06, 0)])
whir = np.sign(np.sin(2 * np.pi * np.cumsum(170 + 30 * np.sin(2 * np.pi * 9 * t)) / SR)) * .25 + band(noise, 900, 2600) * .5
out = whir * starter * (.55 + .45 * np.sin(2 * np.pi * 9 * t)) * .35
# V10: firing pulses from idle to the limiter, two blips, then the run past the camera
rpm = env([(CATCH, 900), (CATCH + .12, 3200), (1.05, 1500), (1.3, 1500), (1.5, 6800), (1.72, 3600), (1.82, 3300), (2.05, 8400), (LAUNCH, 6200),
           (LAUNCH + .6, 8900), (HIT, 6400), (HIT + .8, 4200), (LEN, 3000)])
gain = env([(CATCH - .01, 0), (CATCH + .03, .9), (1.05, .4), (1.3, .4), (1.5, 1), (1.75, .45), (1.85, .5), (2.05, 1), (LAUNCH, .8),
            (HIT - .1, 1.5), (HIT + .05, .5), (HIT + .7, 0), (LEN, 0)])
fire = np.cumsum(rpm / 60 * 5) / SR
engine = np.zeros(n)
for k, a in enumerate([.5, 1, .8, .62, .5, .36, .3, .22, .16, .12, .08, .06]):
    engine += a * np.sin(2 * np.pi * fire * (k + 1) * .5 + rng.uniform(0, 6.28)) * (1 + .1 * np.sin(2 * np.pi * fire * .1 + k))
engine = np.tanh(engine * 1.1) + band(noise, 200, 5000) * .22 * (rpm / 9000)
out += engine * gain * .42
# pops on the lift
for at in (1.62, 1.7, 1.77, 2.13, 2.17):
    p = np.where(t >= at, np.exp(-(t - at) * 55), 0)
    out += band(rng.normal(size=n), 120, 3500) * p * .8
# air as it goes by
out += band(noise, 300, 6000) * env([(LAUNCH + .1, 0), (HIT - .08, .8), (HIT + .25, 0), (LEN, 0)]) * .5
# the two halves of the name meet: sub drop, crack, steel ringing on
h = np.maximum(t - HIT, 0)
on = t >= HIT
out += on * np.sin(2 * np.pi * (38 * h + 60 * (1 - np.exp(-h * 9)) / 9)) * np.exp(-h * 2.6) * 1.1
out += on * band(rng.normal(size=n), 200, 9000) * np.exp(-h * 16) * .9
for f, d, a in ((523, 2.2, .1), (784, 2.6, .08), (1171, 3.2, .07), (1892, 4.5, .06), (2911, 6, .05), (4210, 8, .035)):
    out += on * np.sin(2 * np.pi * f * h) * np.exp(-h * d) * a
# a short hall
wet = np.zeros(n)
for ms, a in ((31, .3), (47, .25), (71, .2), (113, .16), (167, .12), (241, .08)):
    k = int(SR * ms / 1000)
    wet[k:] += out[:-k] * a
b, a = butter(1, 3500, fs=SR)
left = out + lfilter(b, a, wet)
right = out + lfilter(b, a, np.roll(wet, int(SR * .011)))
mix = np.stack([left, right], 1)
mix = np.tanh(mix / np.max(np.abs(mix)) * 1.9) * .82
mix *= env([(0, 1), (LEN - .7, 1), (LEN, 0)])[:, None]
wav = sys.argv[1] if len(sys.argv) > 1 else "/tmp/startup.wav"
wavfile.write(wav, SR, (mix * 32767).astype(np.int16))
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", "assets/audio/startup.ogg"], check=True)
print("rms %.3f" % np.sqrt((mix ** 2).mean()))
