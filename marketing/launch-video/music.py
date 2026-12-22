#!/usr/bin/env python3
"""Writes the launch video's music (assets/music.m4a): an original, upbeat 120 BPM track made
from plain synths, so there's nothing to license. Needs numpy, scipy and ffmpeg.

Timed to index.html: the beat drops when the palette pops in (3.6 s), every scene change gets a
soft accent, and it resolves on the end card (23.6 s). If you move scenes, change CUTS, DROP and END.
"""
import subprocess
from pathlib import Path

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR, LENGTH = 48000, 26.5
BEAT, DROP, END = 0.5, 3.6, 23.6
CUTS = [2.6, 5.6, 9.1, 12.1, 15.1, 18.6, 21.1]
N = int(SR * LENGTH)
rng = np.random.default_rng(7)

# D, A, Bm, G: (bass note, chord), as MIDI notes. Ten bars, then home to D.
D, A, Bm, G = (38, [62, 66, 69, 74]), (45, [61, 64, 69, 73]), (47, [62, 66, 71, 74]), (43, [62, 67, 71, 74])
BARS = [D, A, Bm, G, D, A, Bm, G, Bm, G]


def hz(note): return 440 * 2 ** ((note - 69) / 12)
def filt(x, cutoff, kind): return sosfilt(butter(2, cutoff, kind, fs=SR, output="sos"), x)
def track(): return np.zeros((2, N))


def add(to, at, sound, gain=1.0, pan=0.0):
    """Mixes a mono sound in at a time; pan runs from -1 (left) to 1 (right)."""
    i = int(at * SR)
    sound = sound[: max(0, N - i)]
    angle = (pan + 1) * np.pi / 4
    to[0, i : i + len(sound)] += sound * gain * np.cos(angle) * 1.414
    to[1, i : i + len(sound)] += sound * gain * np.sin(angle) * 1.414


def tone(note, seconds, harmonics, attack=0.004, decay=None, detune=0.0):
    t = np.arange(int(seconds * SR)) / SR
    f = hz(note) * 2 ** (detune / 1200)
    x = sum(a * np.sin(2 * np.pi * f * k * t + k) for k, a in harmonics if f * k < 16000)
    env = np.minimum(1, t / attack) * np.minimum(1, (seconds - t) / 0.03)
    return x * env * (np.exp(-t / decay) if decay else 1)


def pluck(note, seconds=0.6):
    # Bright at the start and mellow after: high harmonics die away faster.
    t = np.arange(int(seconds * SR)) / SR
    x = sum(np.sin(2 * np.pi * hz(note) * k * t) / k ** 1.2 * np.exp(-t * (5 + 5 * k)) for k in range(1, 8))
    return x * np.minimum(1, t / 0.003) * np.minimum(1, (seconds - t) / 0.03)


def pad(notes, seconds, attack=0.15):
    saw = [(k, 1 / k ** 1.6) for k in range(1, 10)]
    return [sum(tone(n, seconds, saw, attack=attack, detune=d) for n in notes) for d in (-6, 6)]


def kick():
    t = np.arange(int(0.32 * SR)) / SR
    return np.sin(2 * np.pi * (48 * t + 110 * 0.03 * (1 - np.exp(-t / 0.03)))) * np.exp(-t / 0.11) * np.minimum(1, t / 0.002)


def noise(seconds, decay, low, high):
    t = np.arange(int(seconds * SR)) / SR
    return filt(rng.standard_normal(len(t)), [low, high], "bandpass") * np.exp(-t / decay)


def clap():
    x = noise(0.3, 0.07, 900, 6000)
    for delay in (0.011, 0.022):
        i = int(delay * SR)
        x[i:] += 0.7 * noise(0.3, 0.07, 900, 6000)[: len(x) - i]
    return x


drums, bass, music = track(), track(), track()

# Intro: a pad swells under the logo while a few plucks climb.
for side, x in zip((-0.7, 0.7), pad(G[1], 2.55, attack=0.9)):
    add(music, 0.1, x, 0.022, side)
for i, note in enumerate([74, 78, 81, 86]):
    add(music, 0.6 + i * BEAT, pluck(note, 0.9), 0.15, (-0.3, 0.3)[i % 2])
# The keys scene: ticks and a riser into the drop.
for side, x in zip((-0.7, 0.7), pad(A[1], 1.0, attack=0.1)):
    add(music, 2.6, x, 0.026, side)
for i in range(4):
    add(drums, 2.6 + i * BEAT / 2, clap(), 0.03 + 0.02 * i)
rise = np.linspace(0, 1, int(1.0 * SR))
add(music, 2.6, filt(rng.standard_normal(len(rise)), 2500, "highpass") * rise ** 3, 0.05)

for bar, (root, chord) in enumerate(BARS):
    at = DROP + bar * 4 * BEAT
    last = bar == len(BARS) - 1
    for side, x in zip((-0.8, 0.8), pad(chord, 4 * BEAT, attack=0.04)):
        add(music, at, x, 0.02, side)
    # A bouncing pluck line on eighth notes, with a high answer from the fifth bar on.
    for step, pick in enumerate([0, 2, 3, 2, 1, 3, 2, 3]):
        add(music, at + step * BEAT / 2, pluck(chord[pick] + 12), 0.2 if step % 2 == 0 else 0.15, (-0.35, 0.35)[step % 2])
        if bar >= 4 and step in (3, 6, 7):
            add(music, at + step * BEAT / 2, pluck(chord[pick] + 24, 0.4), 0.08, 0.6)
    for step in range(8):
        if step % 2 or step == 0:
            add(bass, at + step * BEAT / 2, tone(root, 0.24, [(1, 1), (2, 0.45), (3, 0.2), (4, 0.08)], decay=0.35), 0.26)
    for beat in range(4):
        add(drums, at + beat * BEAT, kick(), 0.7)
        if beat % 2:
            add(drums, at + beat * BEAT, clap(), 0.17)
        add(drums, at + (beat + 0.5) * BEAT, noise(0.16, 0.045, 6500, 15000), 0.11, 0.25)
        for off in (0.25, 0.75):
            add(drums, at + (beat + off) * BEAT, noise(0.06, 0.018, 8000, 16000), 0.045, -0.25)
    if last:  # a short fill into the end card
        for i in range(4):
            add(drums, END - BEAT + i * BEAT / 4, clap(), 0.05 + 0.025 * i)

# Scene changes and the drop: a soft shimmer.
for at in CUTS[1:] + [DROP]:
    add(drums, at, noise(1.0, 0.28, 5000, 14000), 0.07)
# End card: one last chord that rings out.
add(drums, END, kick(), 0.75)
add(drums, END, noise(2.8, 0.55, 4000, 14000), 0.08)
add(bass, END, tone(38, 2.8, [(1, 1), (2, 0.4), (3, 0.15)], decay=0.9), 0.3)
for side, x in zip((-0.8, 0.8), pad([62, 66, 69, 74, 78], 2.9, attack=0.02)):
    add(music, END, x * np.exp(-np.arange(len(x)) / SR / 1.1), 0.035, side)
for i, note in enumerate([74, 78, 81, 86]):
    add(music, END + i * BEAT / 4, pluck(note, 1.4), 0.15, (-0.3, 0.3)[i % 2])

# The kick ducks the pads and bass a little, which gives the pulse.
duck = np.ones(N)
t = np.arange(int(BEAT * SR)) / SR
for beat in range(4 * len(BARS)):
    i = int((DROP + beat * BEAT) * SR)
    duck[i : i + len(t)] = 1 - 0.5 * np.exp(-t / 0.09)
music, bass = music * duck, bass * duck

def level(x): return 20 * np.log10(np.sqrt((x[:, int(DROP * SR):int(END * SR)] ** 2).mean()))
print("levels in dB: drums %.1f, bass %.1f, music %.1f" % (level(drums), level(bass), level(music)))

# A small room, then everything together.
tail = np.arange(int(1.3 * SR)) / SR
room = np.stack([filt(rng.standard_normal(len(tail)), [300, 7000], "bandpass") * np.exp(-tail / 0.3) for _ in range(2)])
room /= np.sqrt((room ** 2).sum(axis=1, keepdims=True))
wet = np.stack([fftconvolve(music[c] + 0.15 * drums[c], room[c])[:N] for c in range(2)])
mix = np.stack([filt(ch, 30, "highpass") for ch in drums + bass + music + 0.28 * wet])
mix = np.tanh(mix / np.abs(mix).max() * 1.5)
mix[:, -int(0.6 * SR):] *= np.linspace(1, 0, int(0.6 * SR)) ** 1.5

out = Path(__file__).parent / "assets/music.m4a"
# -16 LUFS with 1.5 dB of headroom: comfortable on social sites and phones.
measured = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                          input=mix.T.astype("<f4").tobytes(), capture_output=True, check=True).stderr.decode()
loudness = float(measured.rsplit("I:", 1)[1].split("LUFS")[0])
mix *= 10 ** ((-16 - loudness) / 20)
peak = np.abs(mix).max()
if peak > 0.84:
    mix *= 0.84 / peak
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "aac", "-b:a", "192k", str(out)],
               input=mix.T.astype("<f4").tobytes(), check=True)
print("wrote", out)
