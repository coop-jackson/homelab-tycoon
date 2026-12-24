"""Makes every sound in the game from scratch. No samples, no downloads, so there is nothing to license.

    python3 tools/make_audio.py                 build everything into assets/audio/
    python3 tools/make_audio.py buy night_shift build only these
    python3 tools/make_audio.py --check         measure the files that are there

Needs numpy, scipy and ffmpeg (with libvorbis). The result is the same on every run.

Tuning: every effect uses only the notes C D E G A. Those notes also belong to the keys of all
music tracks (C, F and G major), so an effect never clashes with the music.

Loops: music and ambience are rendered on a circle. A note that rings past the end carries on at the
start, and filters, echo and tape wobble wrap around too, so there is no seam to hide.
"""
import os
import subprocess
import sys
import zlib

import numpy as np
from scipy import fft, ndimage, signal

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
PEAK_DB = -6.0            # loudest sample of every effect
MUSIC_LUFS = -20.0        # average loudness of every track
AMBIENCE_LUFS = -27.0
TAU = 2 * np.pi


# --- Building blocks ------------------------------------------------------------------------------

def rng_for(name):
    """A fixed random stream per sound, so rebuilding gives the same file."""
    return np.random.default_rng(zlib.crc32(name.encode()))

def db(x):
    return 10 ** (x / 20)

def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)

def seconds(dur):
    return np.arange(int(dur * SR)) / SR

def ramp_in(x, dur):
    n = min(int(dur * SR), len(x))
    x = x.copy()
    x[:n] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)
    return x

def ramp_out(x, dur):
    return ramp_in(x[::-1], dur)[::-1]

def band(x, lo, hi, slope=2.0):
    """Zero-phase band filter that wraps around. Safe for loops."""
    f = fft.rfftfreq(x.shape[-1], 1 / SR)
    f[0] = 1e-3
    gain = 1 / np.sqrt(1 + (lo / f) ** (2 * slope)) if lo > 0 else np.ones_like(f)
    if hi > 0:
        gain = gain / np.sqrt(1 + (f / hi) ** (2 * slope))
    return fft.irfft(fft.rfft(x) * gain, x.shape[-1])

def noise(rng, dur, lo, hi, slope=3.0):
    x = band(rng.standard_normal(int(dur * SR)), lo, hi, slope)
    return x / np.max(np.abs(x))

def glide(f0, f1, dur, bend=1.0):
    """Phase of a tone that slides from f0 to f1."""
    t = seconds(dur)
    f = f0 * (f1 / f0) ** ((t / dur) ** bend)
    return TAU * np.cumsum(f) / SR

def mix(dur, *parts):
    """Adds (start, gain, sound) parts into one mono clip."""
    out = np.zeros(int(dur * SR))
    for start, gain, x in parts:
        a = int(start * SR)
        n = min(len(x), len(out) - a)
        out[a:a + n] += gain * x[:n]
    return out


# --- Instruments ----------------------------------------------------------------------------------

def mallet(f, ring=0.16, bright=0.25):
    """Soft wooden key, like a marimba with felt heads."""
    t = seconds(ring * 6)
    x = np.sin(TAU * f * t) * np.exp(-t / ring)
    x += bright * np.sin(TAU * f * 2 * t) * np.exp(-t / (ring * 0.5))
    if f * 3.93 < 5000:
        x += bright * 0.6 * np.sin(TAU * f * 3.93 * t) * np.exp(-t / (ring * 0.2))
    return ramp_in(x, 0.003)

def bell(f, ring=0.5, bright=0.3):
    """Round bell. Vibraphone at long settings."""
    t = seconds(ring * 5)
    x = np.sin(TAU * f * t) * np.exp(-t / ring)
    x += bright * 0.5 * np.sin(TAU * f * 2.0 * t + 0.4) * np.exp(-t / (ring * 0.6))
    if f * 4 < 5500:
        x += bright * 0.4 * np.sin(TAU * f * 4.0 * t) * np.exp(-t / (ring * 0.16))
    return ramp_in(x, 0.004)

def epiano(f, dur, vel=0.7):
    """Electric piano: a sine bent by a sine, with a short metallic tine on top."""
    t = seconds(dur + 0.7)
    index = (0.5 + 1.9 * vel) * min(1.0, 330 / f) * np.exp(-t / 0.5) + 0.2
    x = np.sin(TAU * f * t + index * np.sin(TAU * f * t))
    tine = 7 if f < 330 else 4
    x += 0.16 * vel * np.exp(-t / 0.09) * np.sin(TAU * f * tine * t)
    x *= np.exp(-t / (1.9 * (220 / f) ** 0.35))
    x *= np.exp(-np.maximum(t - dur, 0) / 0.13)
    return vel * ramp_out(ramp_in(x, 0.005), 0.05)

def felt_piano(f, dur, vel=0.7):
    """Upright piano with felt over the strings: dark, and with a soft knock."""
    t = seconds(dur + 0.9)
    x = np.zeros_like(t)
    for k in range(1, 13):
        fk = f * k * np.sqrt(1 + 0.0004 * k * k)
        if fk > 3800:
            break
        x += k ** -(1.9 - 0.8 * vel) * np.sin(TAU * fk * t + k * k * 0.7) * np.exp(-t * k ** 0.6 / (2.3 * (220 / f) ** 0.4))
    knock = np.exp(-t / 0.012) * np.sin(TAU * 170 * t) * 0.18
    x = (x + knock) * np.exp(-np.maximum(t - dur, 0) / 0.18)
    return vel * ramp_out(ramp_in(x, 0.007), 0.06)

def guitar(rng, f, dur, vel=0.7):
    """Plucked nylon string: a burst of noise running around a short delay line."""
    period = int(SR / f - 0.5)
    n = int((dur + 0.4) * SR)
    burst = np.zeros(int(n * 1.02) + 8)
    pluck = band(rng.standard_normal(period), 0, 1500 + 1700 * vel, 1.5)
    # Plucking near the middle of the string removes some overtones and makes it rounder.
    pluck = pluck - np.roll(pluck, period // 3)
    burst[:period] = pluck - pluck.mean()
    loss = 0.5 * 10 ** (-3 * (period / SR) / 2.6)
    ring = signal.lfilter([1.0], np.r_[1.0, np.zeros(period - 1), -loss, -loss], burst)
    # The delay line only allows whole samples. Stretch it to the exact pitch.
    x = np.interp(np.arange(n) * f * (period + 0.5) / SR, np.arange(len(ring)), ring)
    x /= np.max(np.abs(x))
    t = np.arange(n) / SR
    return vel * ramp_out(ramp_in(x, 0.002) * np.exp(-np.maximum(t - dur, 0) / 0.09), 0.05)

def pad(f, dur):
    """Warm bed: three slightly detuned strings with the top rolled off."""
    t = seconds(dur + 1.1)
    out = np.zeros((2, len(t)))
    for cents, left, right in [(-6, 1.0, 0.45), (0, 0.7, 0.7), (6, 0.45, 1.0)]:
        fd = f * 2 ** (cents / 1200)
        x = np.zeros_like(t)
        for k in range(1, 13):
            if fd * k > 2600:
                break
            x += np.sin(TAU * fd * k * t + cents * k) / k / (1 + (fd * k / 700) ** 2)
        out += np.array([[left], [right]]) * x
    env = np.minimum(t / 0.7, 1) ** 1.5 * np.exp(-np.maximum(t - dur, 0) / 0.35)
    return out * ramp_out(env, 0.2)

def bass(f, dur, vel=0.8):
    """Round finger bass. The overtones keep it audible on laptop speakers."""
    t = seconds(dur + 0.15)
    x = np.sin(TAU * f * t) + 0.32 * np.sin(TAU * 2 * f * t) * np.exp(-t / 0.7) + 0.13 * np.sin(TAU * 3 * f * t) * np.exp(-t / 0.3)
    x = np.tanh(1.3 * x) * np.exp(-t / 2.2) * np.exp(-np.maximum(t - dur, 0) / 0.035)
    return vel * ramp_out(ramp_in(x, 0.009), 0.03)

def flute(rng, f, dur, vel=0.7):
    """Breathy lead with a late, slow vibrato."""
    t = seconds(dur + 0.25)
    vib = 0.0045 * np.clip((t - 0.35) / 0.5, 0, 1) * np.sin(TAU * 4.8 * t)
    phase = TAU * np.cumsum(f * (1 + vib)) / SR
    x = np.sin(phase) + 0.22 * np.sin(2 * phase) + 0.07 * np.sin(3 * phase)
    x += 0.10 * noise(rng, len(t) / SR + 1e-6, f * 0.8, f * 2.4)[:len(t)]
    env = np.minimum(t / 0.07, 1) ** 1.3 * (0.82 + 0.18 * np.exp(-t / 0.3)) * np.exp(-np.maximum(t - dur, 0) / 0.07)
    return vel * ramp_out(x * env, 0.05)

def kick():
    t = seconds(0.32)
    x = np.sin(TAU * (54 * t + 62 * 0.028 * (1 - np.exp(-t / 0.028)))) * np.exp(-t / 0.095)
    return ramp_out(ramp_in(np.tanh(1.6 * x), 0.002), 0.05)

def snare(rng):
    t = seconds(0.24)
    x = 0.8 * noise(rng, 0.24, 700, 4200, 1.6) * np.exp(-t / 0.055)
    x += 0.55 * np.sin(TAU * 188 * t) * np.exp(-t / 0.045)
    return ramp_out(ramp_in(x, 0.0015), 0.04)

def rim():
    t = seconds(0.09)
    x = np.sin(TAU * 820 * t) * np.exp(-t / 0.011) + 0.6 * np.sin(TAU * 410 * t) * np.exp(-t / 0.018)
    return ramp_out(ramp_in(x, 0.001), 0.02)

def hat(rng, ring=0.022):
    t = seconds(ring * 6)
    return ramp_out(ramp_in(noise(rng, ring * 6, 3600, 6500, 2.0) * np.exp(-t / ring), 0.0015), 0.01)


# --- Effects --------------------------------------------------------------------------------------

C4, D4, E4, G4, A4 = 60, 62, 64, 67, 69
C5, D5, E5, G5, A5, C6, D6, E6 = 72, 74, 76, 79, 81, 84, 86, 88

def tick(rng, f=900, ring=0.006):
    """A tiny latch."""
    t = seconds(ring * 7)
    return ramp_in(np.sin(TAU * f * t) * np.exp(-t / ring) + 0.5 * noise(rng, ring * 7, 1200, 3800) * np.exp(-t / (ring * 0.6)), 0.001)

def thud(rng, f0, f1, ring, body=0.35):
    """Something with weight being set down."""
    t = seconds(ring * 6)
    x = np.sin(glide(f0, f1, ring * 6, 0.5)) * np.exp(-t / ring)
    return ramp_in(x + body * noise(rng, ring * 6, 180, 1100) * np.exp(-t / (ring * 0.35)), 0.002)

def ui_click(rng):
    t = seconds(0.07)
    x = np.sin(glide(720, 470, 0.07, 0.6)) * np.exp(-t / 0.011)
    return mix(0.08, (0, 1.0, ramp_in(x, 0.0015)), (0, 0.18, tick(rng, 1500, 0.003)))

def ui_hover(rng):
    """A fingertip on felt, for the mouse coming to something."""
    t = seconds(0.045)
    x = np.sin(glide(560, 430, 0.045, 0.6)) * np.exp(-t / 0.007)
    return mix(0.05, (0, 1.0, ramp_in(x, 0.002)), (0, 0.10, tick(rng, 1200, 0.002)))

def ui_open(rng):
    air = noise(rng, 0.2, 500, 2400) * np.sin(np.pi * np.arange(int(0.2 * SR)) / (0.2 * SR)) ** 2
    return mix(0.36, (0, 0.10, air), (0.01, 0.7, mallet(hz(G4), 0.05)), (0.065, 0.8, mallet(hz(C5), 0.07)))

def buy(rng):
    return mix(0.5, (0, 0.5, thud(rng, 210, 140, 0.03)), (0.035, 0.3, tick(rng, 1100)),
        (0.05, 0.75, mallet(hz(G4), 0.09)), (0.12, 0.9, mallet(hz(D5), 0.11)))

def place_device(rng):
    return mix(0.42, (0, 1.0, thud(rng, 230, 130, 0.035)), (0.055, 0.34, tick(rng, 1250)), (0.085, 0.22, tick(rng, 950)),
        (0.17, 0.20, bell(hz(C6), 0.05, 0.1)))

def place_furniture(rng):
    return mix(0.5, (0, 1.0, thud(rng, 165, 88, 0.065, 0.6)), (0.105, 0.35, thud(rng, 190, 110, 0.04, 0.6)), (0.0, 0.12, tick(rng, 600, 0.01)))

def sell(rng):
    coins = [(0.17 + i * 0.045, 0.16 - i * 0.03, bell(hz(n), 0.05, 0.2)) for i, n in enumerate([D6, E6, D6])]
    return mix(0.55, (0, 0.8, mallet(hz(A4), 0.08)), (0.075, 0.85, mallet(hz(E5), 0.10)), *coins)

def cash(rng):
    return mix(0.6, (0, 0.7, bell(hz(E5), 0.07)), (0.075, 0.85, bell(hz(A5), 0.13)), (0.075, 0.10, bell(hz(E6), 0.05, 0.1)))

def lease_signed(rng):
    # A pen stroke, then a stamp with a warm chord.
    pen = noise(rng, 0.2, 900, 2600) * np.abs(np.sin(TAU * 7 * seconds(0.2))) * np.sin(np.pi * np.arange(int(0.2 * SR)) / (0.2 * SR))
    chord = [(0.24 + i * 0.022, 0.42, epiano(hz(n), 0.5, 0.6)) for i, n in enumerate([C4, G4, D5, E5])]
    return mix(1.35, (0, 0.10, pen), (0.23, 0.7, thud(rng, 190, 105, 0.045)), *chord)

def problem(rng):
    # Two soft pulses and a lower answer. Odd overtones make it stand out without being shrill.
    def pulse(f, dur):
        t = seconds(dur)
        x = np.sin(TAU * f * t) + 0.26 * np.sin(TAU * 3 * f * t) + 0.09 * np.sin(TAU * 5 * f * t)
        return ramp_out(ramp_in(x * np.exp(-t / (dur * 0.7)), 0.012), 0.05)
    return mix(0.75, (0, 0.8, pulse(hz(D5), 0.13)), (0.15, 0.8, pulse(hz(D5), 0.13)), (0.30, 0.9, pulse(hz(A4), 0.32)))

def fixed(rng):
    return mix(0.8, (0, 0.30, tick(rng, 800, 0.008)), (0.06, 0.30, tick(rng, 950, 0.008)),
        (0.13, 0.75, mallet(hz(D5), 0.10)), (0.21, 0.9, bell(hz(G5), 0.16, 0.25)))

def achievement(rng):
    run = [(i * 0.085, 0.55, epiano(hz(n), 0.12, 0.8)) for i, n in enumerate([G4, C5, E5])]
    chord = [(0.27 + i * 0.012, 0.42, epiano(hz(n), 0.8, 0.85)) for i, n in enumerate([C4, G4, C5, E5, G5])]
    stars = [(0.42 + i * 0.09, 0.13 - i * 0.02, bell(hz(n), 0.16, 0.2)) for i, n in enumerate([C6, D6, E6])]
    return mix(2.0, *run, *chord, *stars)

def goal(rng):
    return mix(1.0, (0, 0.6, bell(hz(E5), 0.12)), (0.09, 0.7, bell(hz(G5), 0.14)), (0.18, 0.8, bell(hz(C6), 0.2, 0.15)), (0.18, 0.4, epiano(hz(C5), 0.3, 0.5)))

def level_up(rng):
    run = [(i * 0.06, 0.45 + i * 0.05, epiano(hz(n), 0.1, 0.7)) for i, n in enumerate([C5, D5, E5, G5, A5])]
    return mix(1.25, *run, (0.30, 0.8, bell(hz(C6), 0.24, 0.2)), (0.30, 0.45, epiano(hz(E5), 0.35, 0.6)), (0.30, 0.45, epiano(hz(C5), 0.35, 0.6)))

def error(rng):
    def bump(f):
        t = seconds(0.16)
        x = np.sin(TAU * f * t) + 0.3 * np.sin(TAU * 3 * f * t) + 0.35 * np.sin(TAU * 2 * f * t)
        return ramp_out(ramp_in(x * np.exp(-t / 0.05), 0.004), 0.03)
    return mix(0.34, (0, 0.9, bump(hz(E4 - 12))), (0.105, 1.0, bump(hz(C4 - 12))))

def room_move(rng):
    # Air rushing past, a door, and the new room opening up.
    n = int(0.75 * SR)
    sweep = np.zeros(n)
    for lo, at in [(250, 0.2), (420, 0.35), (700, 0.5), (1100, 0.65)]:
        shape = np.exp(-((np.arange(n) / n - at) / 0.2) ** 2)
        sweep += noise(rng, 0.75, lo, lo * 1.8)[:n] * shape
    sweep = ramp_out(ramp_in(sweep, 0.1), 0.12)
    chord = [(0.72 + i * 0.05, 0.34, epiano(hz(m), 1.1, 0.65)) for i, m in enumerate([C4 - 12, G4 - 12, D4, E4, G4, D5])]
    return mix(2.7, (0, 0.13, sweep), (0.62, 0.8, thud(rng, 150, 80, 0.07, 0.5)), (0.60, 0.25, tick(rng, 700, 0.012)), *chord)

def ride(rng):
    # A small engine on its way across town: it pulls away, hums along, toots twice, rolls over a few bumps and stops.
    dur = 7.0
    t = seconds(dur)
    speed = np.clip(t / 1.6, 0, 1) * np.clip((dur - 0.35 - t) / 1.9, 0, 1) ** 0.8
    pitch = 46 + 30 * speed + 5 * np.sin(np.clip(t, 0, 1.6) * 4.0) * (t < 1.6)
    phase = TAU * np.cumsum(pitch) / SR
    putt = np.sin(phase) + 0.55 * np.sin(2 * phase + 0.6) + 0.3 * np.sin(3 * phase + 1.1) + 0.16 * np.sin(5 * phase)
    putt *= 0.72 + 0.28 * np.sin(phase * 0.5) ** 2
    road = band(rng.standard_normal(len(t)), 160, 900, 1.5)
    road = road / np.max(np.abs(road)) * speed * (0.8 + 0.2 * np.sin(TAU * 0.7 * t))
    body = ramp_out(ramp_in(putt * (0.35 + 0.65 * speed), 0.25), 0.5)
    def toot(notes, length):
        s = seconds(length)
        x = sum(np.sin(TAU * hz(n) * s) + 0.4 * np.sin(TAU * 2 * hz(n) * s) + 0.2 * np.sin(TAU * 3 * hz(n) * s) for n in notes)
        return ramp_out(ramp_in(x, 0.012), 0.06)
    horn = [(1.45, 0.16, toot([C5, E5], 0.12)), (1.66, 0.16, toot([C5, E5], 0.22))]
    bumps = [(at, 0.5, thud(rng, 120, 70, 0.05, 0.6)) for at in (2.7, 2.86, 4.35, 4.5)]
    return mix(dur, (0, 0.42, body), (0, 0.4, road), *horn, *bumps)

def confetti(rng):
    # A paper popper: a soft pop, a rustle, and three bright notes on top.
    rustle = noise(rng, 0.7, 1500, 5200) * np.exp(-seconds(0.7) / 0.16)
    notes = [(0.05 + i * 0.07, 0.34, bell(hz(n), 0.34, 0.25)) for i, n in enumerate([G5, C6, E6])]
    return mix(1.4, (0, 0.9, thud(rng, 420, 130, 0.035, 0.7)), (0.01, 0.2, rustle), *notes)

def story(rng):
    # A page turning, then three warm notes that end on a question.
    page = noise(rng, 0.26, 700, 2600) * np.sin(np.pi * (np.arange(int(0.26 * SR)) / (0.26 * SR)) ** 0.6) ** 2
    notes = [(0.14 + i * 0.16, 0.6, epiano(hz(n), 0.55, 0.55)) for i, n in enumerate([G4, A4, D5])]
    return mix(1.7, (0, 0.13, page), *notes, (0.46, 0.3, bell(hz(D5), 0.4, 0.2)), (0.14, 0.3, epiano(hz(C4), 0.9, 0.4)))

# Voices of the pets. A voice is a row of overtones that get louder near the formants, the resonances of a mouth.
# Moving the formants is what turns a tone into "mew" or "woof".

def curve(dur, *points):
    """A smooth line through (part of the way, value) points."""
    at, value = zip(*points)
    x = np.interp(np.linspace(0, 1, int(dur * SR)), at, value)
    return ndimage.gaussian_filter1d(x, 0.012 * SR, mode="nearest")

def voice(rng, dur, pitch, formants, tilt=1.1, rough=0.0, breath=0.05):
    """pitch and the frequencies of the formants are curves. formants: [(curve, width, gain)]. rough shakes the pitch."""
    n = int(dur * SR)
    shake = ndimage.gaussian_filter1d(rng.standard_normal(n), 0.0018 * SR)
    f = pitch * (1 + rough * shake / np.std(shake) + 0.004 * np.sin(TAU * 5.3 * np.arange(n) / SR))
    phase = TAU * np.cumsum(f) / SR
    out = np.zeros(n)
    for k in range(1, 40):
        fk = k * f
        if fk.min() > 6500:
            break
        gain = sum(g / (1 + ((fk - c) / w) ** 2) for c, w, g in formants) + 0.02
        out += k ** -tilt * gain * np.sin(phase * k + k * k * 0.3) * (fk < 7000)
    air = np.zeros(n)
    for c, w, g in formants:
        air += g * noise(rng, dur + 1e-6, max(80, c.mean() - w), c.mean() + w, 2)[:n]
    return out / np.max(np.abs(out)) + breath * air / np.max(np.abs(air))

def shaped(x, *points):
    return x * curve(len(x) / SR, *points)

def purring(rng, dur):
    """Breathing in and out through a throat that opens and closes 26 times a second: many small, uneven crackles
    over a steady breath. Even, deep beats would sound like a helicopter."""
    n = int(dur * SR)
    out = np.zeros(n + SR)
    at = 0.0
    s = seconds(0.05)
    while at < dur:
        inward = (at / 0.95) % 1 > 0.55                  # Breathing in is a little higher and softer.
        crackle = noise(rng, 0.05, 260 if inward else 190, 1700 if inward else 1250, 1.5) * np.exp(-s / rng.uniform(0.006, 0.011))
        chest = np.sin(TAU * rng.uniform(150, 175) * s) * np.exp(-s / 0.012) * 0.35
        i = int(at * SR)
        out[i:i + len(s)] += (crackle + chest) * rng.uniform(0.65, 1.0) * (0.62 if inward else 1.0)
        at += rng.normal(1 / (28 if inward else 25.5), 0.0016)
    out = out[:n] + 0.34 * noise(rng, dur + 1e-6, 250, 2100, 1.5)[:n]
    return ramp_out(ramp_in(out / np.max(np.abs(out)), 0.18), 0.45)

def trill(rng, dur, low, high):
    """"Mrrp?", the sound a cat makes when it is glad to see somebody."""
    x = voice(rng, dur, curve(dur, (0, low), (0.45, low * 1.12), (1, high)),
        [(curve(dur, (0, 420), (0.6, 620), (1, 900)), 240, 1.0), (curve(dur, (0, 1500), (1, 2300)), 420, 0.5)], 1.0, 0.004, 0.05)
    t = seconds(dur)
    roll = 1 - 0.55 * np.clip(1.25 - t / dur * 1.6, 0, 1) * (0.5 + 0.5 * np.sin(TAU * 27 * t))
    return shaped(x * roll[:len(x)], (0, 0), (0.12, 0.7), (0.7, 1.0), (0.93, 0.5), (1, 0))

def meow(rng, dur, low, high):
    x = voice(rng, dur, curve(dur, (0, low), (0.3, high), (0.55, high * 0.96), (1, low * 0.86)),
        [(curve(dur, (0, 330), (0.18, 560), (0.45, 980), (1, 520)), 230, 1.0), (curve(dur, (0, 1300), (0.2, 2350), (0.55, 1650), (1, 950)), 330, 0.75),
            (curve(dur, (0, 3100), (1, 3000)), 500, 0.18)], 0.9, 0.003, 0.05)
    return shaped(x, (0, 0), (0.1, 0.55), (0.3, 1.0), (0.65, 0.7), (0.92, 0.16), (1, 0))

def cat_1(rng):
    return mix(2.0, (0, 0.85, trill(rng, 0.3, 330, 560)), (0.27, 0.34, purring(rng, 1.7)))

def cat_2(rng):
    return mix(1.9, (0, 0.85, meow(rng, 0.5, 430, 640)), (0.44, 0.32, purring(rng, 1.45)))

def cat_3(rng):
    return mix(2.0, (0, 0.4, purring(rng, 1.6)), (1.35, 0.85, trill(rng, 0.24, 380, 610)))

def bark(rng, dur, high, low):
    x = voice(rng, dur, curve(dur, (0, high * 0.8), (0.16, high), (1, low)),
        [(curve(dur, (0, 420), (0.3, 720), (1, 430)), 260, 1.0), (curve(dur, (0, 1000), (0.3, 1450), (1, 950)), 380, 0.55)], 0.85, 0.016, 0.22)
    return shaped(x, (0, 0), (0.07, 1.0), (0.4, 0.75), (1, 0))

def panting(rng, dur, rate):
    out = np.zeros(int(dur * SR))
    for i in range(int(dur * rate)):
        out_ = i % 2 == 0
        puff = noise(rng, 0.15, 500 if out_ else 900, 1700 if out_ else 2600, 1.5)
        a = int(i / rate * SR)
        out[a:a + len(puff)] += (shaped(puff, (0, 0), (0.3, 1.0), (1, 0)) * (1.0 if out_ else 0.6))[:len(out) - a]
    return out

def dog_1(rng):
    return mix(1.5, (0, 0.9, bark(rng, 0.15, 400, 230)), (0.3, 0.3, panting(rng, 1.1, 6.4)))

def dog_2(rng):
    return mix(1.0, (0, 0.8, bark(rng, 0.13, 420, 260)), (0.24, 0.95, bark(rng, 0.16, 440, 240)))

def dog_3(rng):
    # A happy little whine.
    x = voice(rng, 0.42, curve(0.42, (0, 620), (0.5, 900), (1, 700)), [(curve(0.42, (0, 800), (1, 900)), 260, 1.0), (curve(0.42, (0, 2100), (1, 1900)), 400, 0.25)], 1.4, 0.004, 0.06)
    return mix(1.6, (0, 0.5, shaped(x, (0, 0), (0.2, 0.8), (0.6, 1.0), (1, 0))), (0.45, 0.32, panting(rng, 1.05, 6.4)))

def sniffs(rng, count, gap):
    parts = []
    for i in range(count):
        puff = noise(rng, 0.07, 1300, 4200, 1.5)
        parts.append((i * gap + rng.normal(0.02, 0.006), rng.uniform(0.6, 1.0), shaped(puff, (0, 0), (0.35, 1.0), (1, 0))))
    return mix(count * gap + 0.12, *parts)

def rabbit_1(rng):
    return mix(1.1, (0, 0.6, sniffs(rng, 6, 0.13)), (0.0, 0.25, thud(rng, 130, 80, 0.03, 0.4)))

def rabbit_2(rng):
    # Two thumps with a hind leg, and a sniff.
    return mix(1.1, (0, 0.8, thud(rng, 150, 78, 0.045, 0.6)), (0.19, 0.95, thud(rng, 155, 80, 0.05, 0.6)), (0.48, 0.45, sniffs(rng, 3, 0.13)))

def rabbit_3(rng):
    # Grinding teeth, the purr of a rabbit, and one soft squeak.
    clicks = [(i * 0.052 + rng.normal(0, 0.004), rng.uniform(0.25, 0.5), tick(rng, rng.uniform(900, 1300), 0.004)) for i in range(1, 15)]
    x = voice(rng, 0.11, curve(0.11, (0, 780), (0.4, 960), (1, 820)), [(curve(0.11, (0, 1000), (1, 1000)), 350, 1.0)], 1.5, 0.0, 0.08)
    return mix(1.1, *clicks, (0.84, 0.4, shaped(x, (0, 0), (0.3, 1.0), (1, 0))))

def yip(rng, dur, high, low):
    x = voice(rng, dur, curve(dur, (0, high * 0.82), (0.25, high), (1, low)),
        [(curve(dur, (0, 900), (0.3, 1250), (1, 850)), 330, 1.0), (curve(dur, (0, 2300), (1, 2000)), 450, 0.45)], 1.0, 0.008, 0.12)
    return shaped(x, (0, 0), (0.12, 1.0), (0.5, 0.8), (1, 0))

def fox_1(rng):
    return mix(0.9, (0, 0.7, yip(rng, 0.11, 900, 640)), (0.17, 0.9, yip(rng, 0.13, 960, 650)))

def fox_2(rng):
    # Three quick ones that fall, like a laugh.
    return mix(1.0, *[(i * 0.115, 0.9 - i * 0.12, yip(rng, 0.09, 880 - i * 70, 660 - i * 40)) for i in range(4)])

def fox_3(rng):
    x = voice(rng, 0.45, curve(0.45, (0, 520), (0.4, 760), (1, 540)), [(curve(0.45, (0, 600), (0.4, 1000), (1, 600)), 260, 1.0), (curve(0.45, (0, 1600), (1, 1500)), 400, 0.35)], 1.1, 0.006, 0.08)
    return mix(1.0, (0, 0.85, shaped(x, (0, 0), (0.2, 0.9), (0.5, 1.0), (1, 0))))

def honk(rng, dur, start, end):
    """A penguin: a reedy tone through a short nose."""
    x = voice(rng, dur, curve(dur, (0, start * 0.9), (0.15, start), (1, end)),
        [(curve(dur, (0, 620), (0.4, 820), (1, 700)), 170, 1.0), (curve(dur, (0, 1500), (1, 1650)), 220, 0.7), (curve(dur, (0, 2600), (1, 2600)), 300, 0.25)], 0.45, 0.007, 0.05)
    return shaped(x, (0, 0), (0.08, 1.0), (0.75, 0.85), (1, 0))

def penguin_1(rng):
    return mix(0.8, (0, 0.9, honk(rng, 0.3, 330, 392)))

def penguin_2(rng):
    return mix(1.1, *[(at, g, honk(rng, d, a, b)) for at, g, d, a, b in [(0, 0.7, 0.09, 300, 320), (0.14, 0.75, 0.09, 310, 330), (0.28, 0.9, 0.24, 330, 300)]])

def penguin_3(rng):
    return mix(1.0, (0, 0.8, honk(rng, 0.13, 392, 440)), (0.19, 0.9, honk(rng, 0.2, 440, 370)))

def horn(rng, notes, blasts, dur, dark):
    """A car horn somewhere down the street: two reeds, a long way off."""
    parts = []
    for at, length in blasts:
        s = seconds(length)
        x = np.zeros_like(s)
        for f in notes:
            rise = f * (1 - 0.03 * np.exp(-s / 0.012))
            phase = TAU * np.cumsum(rise) / SR
            x += sum(k ** -0.75 * np.sin(phase * k + k) for k in range(1, 14) if f * k < 5200)
        parts.append((at, 0.5, ramp_out(ramp_in(np.tanh(x * 0.5), 0.012), 0.05)))
    near = band(np.r_[mix(dur, *parts), np.zeros(SR)], 180, dark, 1.5)[:int(dur * SR)]
    t = seconds(1.6)
    street = noise(rng, 1.6, 250, 1700, 1.5) * np.exp(-t / 0.42)
    # Walls on the other side of the road answer.
    echo = signal.fftconvolve(near, street / np.sqrt(np.sum(street ** 2)))[:len(near)]
    late = np.r_[np.zeros(int(0.16 * SR)), near][:len(near)]
    return near + 0.55 * echo + 0.18 * late

def horn_1(rng):
    return horn(rng, (hz(67), hz(71)), [(0, 0.13), (0.22, 0.26)], 2.0, 2100)

def horn_2(rng):
    return horn(rng, (hz(65), hz(69)), [(0, 0.42)], 2.1, 1900)

def horn_3(rng):
    # A truck.
    return horn(rng, (hz(55), hz(59), hz(62)), [(0, 0.5), (0.68, 0.24)], 2.6, 1500)

def spin(f0, f1, dur, bend):
    """Fans changing speed. The overtones stay below 2 kHz."""
    phase = glide(f0, f1, dur, bend)
    return np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.25 * np.sin(3 * phase) + 0.12 * np.sin(5 * phase)

def power_down(rng):
    t = seconds(1.3)
    x = spin(330, 62, 1.3, 0.6) * np.exp(-t / 0.5)
    air = noise(rng, 1.3, 200, 1300) * np.exp(-t / 0.3)
    return mix(1.4, (0, 0.6, thud(rng, 160, 80, 0.05, 0.6)), (0, 0.4, tick(rng, 700, 0.01)), (0.02, 0.45, ramp_in(x, 0.01)), (0.02, 0.18, air))

def power_up(rng):
    t = seconds(0.8)
    rise = (t / 0.8) ** 1.2 * np.exp(-np.maximum(t - 0.55, 0) / 0.07)
    x = ramp_out(spin(70, hz(C4), 0.8, 0.7) * rise, 0.05)
    air = noise(rng, 0.8, 250, 1500) * rise
    chord = [(0.55 + i * 0.03, 0.4, epiano(hz(n), 0.4, 0.6)) for i, n in enumerate([C4, G4, C5])]
    return mix(1.6, (0, 0.5, tick(rng, 700, 0.01)), (0, 0.4, thud(rng, 150, 100, 0.03)), (0.03, 0.26, x), (0.03, 0.10, air), *chord)

# name: how much of a small room to add
EFFECTS = {ui_click: 0.0, ui_hover: 0.0, ui_open: 0.10, buy: 0.12, place_device: 0.10, place_furniture: 0.12, sell: 0.12, cash: 0.14,
    lease_signed: 0.16, problem: 0.12, fixed: 0.14, achievement: 0.2, goal: 0.18, level_up: 0.18, error: 0.06,
    story: 0.2, room_move: 0.22, ride: 0.08, confetti: 0.16, power_down: 0.14, power_up: 0.16,
    **{fn: 0.09 for fn in (cat_1, cat_2, cat_3, dog_1, dog_2, dog_3, rabbit_1, rabbit_2, rabbit_3, fox_1, fox_2, fox_3, penguin_1, penguin_2, penguin_3)},
    horn_1: 0.0, horn_2: 0.0, horn_3: 0.0}

def small_room(x, amount, rng):
    if amount <= 0:
        return x
    t = seconds(0.35)
    ir = noise(rng, 0.35, 250, 2600, 1.5) * np.exp(-t / 0.075)
    wet = signal.fftconvolve(x, ir / np.sqrt(np.sum(ir ** 2)))[:len(x)]
    return x + amount * wet

def make_effect(fn, room):
    name = fn.__name__
    x = small_room(fn(rng_for(name)), room, rng_for(name + " room"))
    # Padding keeps the filters from wrapping the tail onto the start.
    x = band(np.r_[x, np.zeros(SR // 2)], 55, 6500, 2)[:len(x)]
    x = ramp_out(ramp_in(x, 0.0015), min(0.06, 0.25 * len(x) / SR))
    x *= db(PEAK_DB) / np.max(np.abs(x))
    save(name + ".wav", x)


# --- Loops ----------------------------------------------------------------------------------------

class Tape:
    """A stereo loop. Whatever runs past the end lands at the beginning."""
    def __init__(self, length):
        self.n = length
        self.x = np.zeros((2, length))

    def add(self, sound, at, gain=1.0, pan=0.0):
        s = np.atleast_2d(sound)
        if s.shape[0] == 1:
            # Equal power, so a sound is as loud at the side as in the middle.
            a = (pan + 1) * np.pi / 4
            s = np.array([[np.cos(a)], [np.sin(a)]]) * s * np.sqrt(2)
        i = int(round(at * SR)) % self.n
        while s.shape[1]:
            k = min(s.shape[1], self.n - i)
            self.x[:, i:i + k] += gain * s[:, :k]
            s = s[:, k:]
            i = 0

def reverb(x, rng, length, lo, hi):
    t = seconds(length * 3)
    out = np.zeros_like(x)
    for ch in range(2):
        ir = np.zeros(x.shape[1])
        tail = noise(rng, length * 3, lo, hi, 1.5) * np.exp(-t / (length * 0.45))
        tail = ramp_in(tail, 0.02)
        ir[:len(tail)] = tail / np.sqrt(np.sum(tail ** 2))
        out[ch] = fft.irfft(fft.rfft(x[ch]) * fft.rfft(ir), x.shape[1])
    return out

def wobble(x, rng, wow=0.0011, flutter=0.00022):
    """Tape speed drift. Every cycle fits the loop a whole number of times."""
    n = x.shape[1]
    t = np.arange(n) / SR
    shift = np.zeros(n)
    for rate, depth in [(0.31, wow), (0.53, wow * 0.6), (5.7, flutter)]:
        cycles = max(1, round(rate * n / SR))
        f = cycles * SR / n
        shift += depth / (TAU * f) * SR * np.sin(TAU * f * t + rng.uniform(0, TAU))
    at = np.arange(n) + shift
    return np.array([ndimage.map_coordinates(ch, [at], order=3, mode="grid-wrap") for ch in x])

def ear(x):
    """Weighs the sound the way loudness meters do (ITU BS.1770)."""
    x = np.atleast_2d(x)
    k = np.tan(np.pi * 1681.97 / SR)
    q, vh = 0.70718, 10 ** (4.0 / 20)
    vb, a0 = vh ** 0.49967, 1 + k / q + k * k
    b1 = [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
    a1 = [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
    k = np.tan(np.pi * 38.135 / SR)
    a0 = 1 + k / 0.50033 + k * k
    a2 = [1, 2 * (k * k - 1) / a0, (1 - k / 0.50033 + k * k) / a0]
    return signal.lfilter([1, -2, 1], a2, signal.lfilter(b1, a1, x))

def lufs(x):
    """Average loudness of a stereo clip, without the silence gate."""
    return -0.691 + 10 * np.log10(np.sum(np.mean(ear(x) ** 2, axis=1)) + 1e-12)

def loudest(x, window=0.2):
    """Loudness of the loudest moment. This is what counts for a short effect. Mono plays on both speakers."""
    y = np.sum(ear(np.vstack([x, x]) if np.ndim(x) == 1 else x) ** 2, axis=0)
    n = min(int(window * SR), len(y))
    c = np.cumsum(np.r_[0, y, np.zeros(n)])
    return -0.691 + 10 * np.log10(np.max(c[n:] - c[:-n]) / n + 1e-12)


# --- Music ----------------------------------------------------------------------------------------
# Every track has 24 bars: A, B, then A again with a turn that leads back to the start.
# A chord is (bass note, [keys]). A bar holds one chord, or two for half a bar each.
# A melody note is (bar, beat, note, beats). Drum patterns have 16 steps, 1 to 9 for loudness.


def form(a, end1, b, end2):
    return a + [end1] + b + a + [end2]

# C major. Fmaj9, Em7, Dm9, Cmaj9. The borrowed F minor in the middle gives it the late-night color.
NIGHT_SHIFT = {
    "bpm": 76, "swing": 0.22, "keys": "epiano", "lead": "bell",
    "chords": form(
        [(41, [57, 60, 64, 67]), (40, [55, 59, 62, 67]), (38, [53, 57, 60, 64]), (48, [52, 55, 59, 62]),
            (41, [57, 60, 64, 67]), (40, [55, 59, 62, 67]), [(38, [53, 57, 60, 64]), (43, [53, 57, 59, 64])]],
        (48, [52, 57, 62, 67]),
        [(45, [55, 60, 64, 71]), (38, [53, 57, 60, 64]), [(43, [53, 57, 60, 64]), (43, [53, 57, 59, 64])], (48, [52, 59, 62, 67]),
            (41, [57, 60, 64, 67]), (41, [56, 60, 62, 65]), (40, [55, 59, 62, 67]), (43, [53, 60, 62, 65])],
        [(48, [52, 57, 62, 67]), (48, [52, 58, 62, 67])]),
    "melody": [(8, 1, 76, 1), (8, 2, 79, .5), (8, 2.5, 76, 1), (8, 3.5, 74, .5), (9, .5, 72, 2), (9, 3, 69, .5), (9, 3.5, 72, .5),
        (10, 0, 74, 1.5), (10, 1.5, 76, 1), (10, 2.5, 74, 1.5), (11, 1, 67, 1), (11, 2, 71, 2),
        (12, .5, 72, .5), (12, 1, 76, 1), (12, 2, 79, 1.5), (12, 3.5, 81, .5), (13, 0, 80, 2), (13, 2, 79, 1), (13, 3, 77, 1),
        (14, 0, 76, 1.5), (14, 1.5, 74, 1), (14, 2.5, 71, 1.5), (15, 0, 72, 2), (15, 2, 74, 2),
        (16, 2, 76, .5), (16, 2.5, 79, .5), (16, 3, 84, 1.5), (17, 1, 83, 1), (17, 2, 79, 2), (18, .5, 81, 1), (18, 1.5, 79, 1), (18, 2.5, 76, 1.5),
        (19, .5, 74, .5), (19, 1, 76, 2.5), (20, 2, 76, .5), (20, 2.5, 79, .5), (20, 3, 81, 1.5), (21, 1, 79, 1), (21, 2, 74, 2),
        (22, .5, 79, 1), (22, 1.5, 76, 1), (22, 2.5, 74, 1.5), (23, 0, 72, 3)],
    "kick": ["9.........7.....", "9......5..7....."], "snare": ["....7.......7...", "....7.......7..3"], "rim": [],
    "hat": ["5.3.5.3.5.3.5.32", "5.3.5.235.3.5.3."], "no_drums": [0, 1], "light_drums": [2, 3, 15],
    "level": {"keys": 0, "arp": None, "pad": -11, "bass": -3.5, "drums": -4, "lead": -4},
}

# F major. A plucked guitar walks through ii, V, I, vi while a flute sings over the middle part.
BLINKING_LIGHTS = {
    "bpm": 84, "swing": 0.18, "keys": "epiano", "lead": "flute",
    "chords": form(
        [(43, [53, 58, 62, 69]), (48, [58, 62, 64, 69]), (41, [57, 60, 64, 67]), (38, [53, 60, 64, 69]),
            (43, [53, 58, 62, 69]), (48, [58, 62, 64, 69]), (41, [57, 60, 64, 67])],
        [(38, [53, 60, 64, 69]), (38, [54, 60, 64, 69])],
        [(46, [57, 60, 62, 65]), (45, [55, 60, 64, 67]), (43, [53, 58, 62, 69]), (48, [58, 62, 65, 67]),
            (46, [57, 60, 62, 65]), (45, [55, 60, 64, 67]), [(43, [53, 58, 62, 69]), (48, [58, 62, 64, 69])], (41, [57, 60, 64, 67])],
        [(38, [53, 60, 64, 69]), (38, [54, 60, 64, 69])]),
    "melody": [(8, 0, 74, 1.5), (8, 1.5, 77, .5), (8, 2, 81, 1.5), (8, 3.5, 79, .5), (9, 0, 76, 2.5), (9, 3, 72, .5), (9, 3.5, 74, .5),
        (10, 0, 77, 1), (10, 1, 74, 1), (10, 2, 69, 1.5), (10, 3.5, 72, .5), (11, 0, 74, 3),
        (12, 0, 74, 1.5), (12, 1.5, 77, .5), (12, 2, 84, 1.5), (12, 3.5, 81, .5), (13, 0, 79, 2), (13, 2.5, 76, .5), (13, 3, 72, 1),
        (14, 0, 74, 1.5), (14, 1.5, 76, .5), (14, 2, 81, 1), (14, 3, 79, 1), (15, 0, 79, 1), (15, 1, 72, 2.5),
        (17, 2, 81, .5), (17, 2.5, 79, .5), (17, 3, 76, 1.5), (19, 1, 81, 1), (19, 2, 79, 1), (19, 3, 76, 1.5),
        (21, 2, 74, .5), (21, 2.5, 76, .5), (21, 3, 79, 1), (22, 0, 81, 3)],
    "kick": ["9.....5...7.....", "9.....5...7..4.."], "snare": ["............7...", "....5.......7..."], "rim": ["....6.....3.....", "..........3....."],
    "hat": ["4.3.4.3.4.3.4.3.", "4.3.4.3.4.2343.."], "no_drums": [0, 1], "light_drums": [2, 3, 14, 15],
    "level": {"keys": -7, "arp": -1, "pad": -10, "bass": -3.5, "drums": -5, "lead": -5},
}

# G major. Slow felt piano over a wide pad, with a bell answering in the middle part.
WARM_RACKS = {
    "bpm": 70, "swing": 0.16, "keys": "piano", "lead": "bell",
    "chords": form(
        [(48, [59, 62, 64, 67]), (38, [57, 59, 62, 66]), (47, [57, 62, 66, 69]), (40, [55, 59, 62, 64]),
            (48, [59, 62, 64, 67]), (38, [57, 59, 62, 66]), (43, [57, 59, 62, 66])],
        (43, [55, 59, 62, 64]),
        [(45, [55, 60, 64, 71]), (38, [55, 57, 60, 64]), (43, [57, 59, 62, 66]), (40, [55, 59, 62, 64]),
            (45, [55, 60, 64, 67]), (38, [55, 57, 60, 64]), (47, [57, 62, 66, 69]), (40, [55, 59, 62, 64])],
        [(43, [55, 59, 62, 64]), (43, [53, 57, 59, 62])]),
    "melody": [(3, 2, 78, .5), (3, 2.5, 79, .5), (3, 3, 74, 1), (7, 1, 74, .5), (7, 1.5, 76, .5), (7, 2, 79, 2),
        (8, 0, 76, 1), (8, 1, 79, 1), (8, 2, 83, 1.5), (8, 3.5, 81, .5), (9, 0, 79, 2), (9, 2.5, 76, .5), (9, 3, 74, 1),
        (10, .5, 71, .5), (10, 1, 74, 1), (10, 2, 78, 2), (11, 0, 79, 1.5), (11, 1.5, 78, .5), (11, 2, 74, 2),
        (12, 0, 76, 1), (12, 1, 79, 1), (12, 2, 84, 1.5), (12, 3.5, 83, .5), (13, 0, 81, 2), (13, 2.5, 79, .5), (13, 3, 76, 1),
        (14, 0, 78, 1.5), (14, 1.5, 74, .5), (14, 2, 69, 2), (15, 0, 71, 1), (15, 1, 74, 1), (15, 2, 76, 2),
        (19, 2, 78, .5), (19, 2.5, 79, .5), (19, 3, 83, 1.5), (21, 1, 81, 1), (21, 2, 78, 2), (22, 2, 74, 2), (23, 0, 76, 2)],
    "kick": ["8.........5.....", "8..............."], "snare": [], "rim": ["....5.......5...", "....5.......5..2"],
    "hat": ["3...2...3...2...", "3...2...3...2.2."], "no_drums": [0, 1, 2, 3], "light_drums": [15, 16],
    "level": {"keys": 0, "arp": None, "pad": -7, "bass": -4, "drums": -8, "lead": -6},
}

# A minor. A guitar rolls along like wheels on rails, and a flute looks out of the window.
LATE_TRAIN = {
    "bpm": 88, "swing": 0.08, "keys": "epiano", "lead": "flute",
    "chords": form(
        [(45, [55, 60, 64, 71]), (41, [57, 60, 64, 67]), (48, [55, 59, 62, 64]), (43, [57, 59, 62, 64]),
            (45, [55, 60, 64, 71]), (41, [57, 60, 64, 67]), (38, [53, 57, 60, 64])],
        (40, [55, 59, 62, 67]),
        [(41, [57, 60, 64, 67]), (43, [57, 59, 62, 64]), (40, [55, 59, 62, 67]), (45, [55, 60, 64, 71]),
            (38, [53, 57, 60, 64]), (43, [53, 57, 59, 64]), (48, [55, 59, 62, 64]), [(47, [53, 57, 62, 69]), (40, [56, 59, 62, 64])]],
        (45, [55, 60, 64, 71])),
    "melody": [(8, 0, 72, 1.5), (8, 1.5, 76, .5), (8, 2, 79, 2), (9, 0, 76, 1), (9, 1, 74, 1), (9, 2, 71, 1.5), (9, 3.5, 74, .5),
        (10, 0, 79, 2), (10, 2.5, 76, .5), (10, 3, 74, 1), (11, 0, 76, 1), (11, 1, 71, .5), (11, 1.5, 69, 2),
        (12, 0, 76, 1.5), (12, 1.5, 77, .5), (12, 2, 74, 1), (12, 3, 72, 1), (13, 0, 71, 1.5), (13, 1.5, 74, .5), (13, 2, 76, 2),
        (14, 0, 79, 1.5), (14, 1.5, 83, .5), (14, 2, 79, 1), (14, 3, 76, 1), (15, 0, 77, 1), (15, 1, 74, 1), (15, 2, 71, 2),
        (16, 2, 72, .5), (16, 2.5, 76, .5), (16, 3, 79, 1.5), (17, 1, 76, 2.5), (18, 1, 74, .5), (18, 1.5, 76, 1.5), (19, 1, 74, 1), (19, 2, 71, 2),
        (20, 2, 76, .5), (20, 2.5, 79, .5), (20, 3, 83, 1.5), (21, 1, 81, 1), (21, 2, 79, 1), (21, 3, 76, 1), (22, 0, 76, 1.5), (22, 1.5, 77, .5), (22, 2, 72, 2),
        (23, 0, 71, 3)],
    "kick": ["9.....5.7.....5.", "9.....5.7......."], "snare": [], "rim": ["7..5..6...5.5...", "..5..6..6..5...."],
    "hat": ["4.3.4.3.4.3.4.3.", "4.3.4.3.4.3.4.33"], "no_drums": [0, 1], "light_drums": [2, 3, 15],
    "level": {"keys": -6, "arp": 0, "pad": -11, "bass": -3.5, "drums": -6, "lead": -6},
}

# F major. The quickest one: short chords, and a marimba that hops from lamp to lamp.
GREEN_LIGHTS = {
    "bpm": 94, "swing": 0.24, "keys": "epiano", "lead": "marimba",
    "hits": [[(0, 1.0, 0.6), (1.75, 0.5, 0.45), (3.0, 0.6, 0.4)], [(0.5, 0.7, 0.5), (2.0, 0.9, 0.55), (3.5, 0.4, 0.38)]],
    "chords": form(
        [(41, [57, 60, 64, 67]), (38, [53, 60, 64, 69]), (46, [57, 60, 62, 65]), (48, [58, 62, 65, 67]),
            (41, [57, 60, 64, 67]), (38, [53, 60, 64, 69]), (43, [53, 58, 62, 69])],
        (48, [58, 62, 64, 67]),
        [(46, [57, 60, 62, 65]), (45, [55, 60, 64, 67]), (43, [53, 58, 62, 69]), (48, [58, 62, 64, 67]),
            (46, [57, 60, 62, 65]), (45, [55, 60, 64, 67]), [(43, [53, 58, 62, 69]), (48, [58, 62, 64, 67])], (41, [57, 60, 62, 67])],
        (48, [58, 62, 65, 67])),
    "melody": [(2, 2, 74, .5), (2, 2.5, 77, .5), (2, 3, 81, .5), (3, 0, 79, .5), (3, .75, 77, .5), (3, 1.5, 74, 1),
        (6, 2, 74, .5), (6, 2.5, 77, .5), (6, 3, 82, .5), (7, 0, 79, .5), (7, .75, 76, .5), (7, 1.5, 72, 1),
        (8, 0, 77, .75), (8, .75, 74, .75), (8, 1.5, 72, .5), (8, 2, 74, .75), (8, 2.75, 77, .75), (8, 3.5, 81, .5), (9, 0, 79, .75), (9, .75, 76, .75), (9, 1.5, 72, 1), (9, 3, 67, .5), (9, 3.5, 72, .5),
        (10, 0, 74, .75), (10, .75, 77, .75), (10, 1.5, 81, .5), (10, 2, 82, .75), (10, 2.75, 81, .75), (10, 3.5, 77, .5), (11, 0, 79, 1), (11, 1.5, 76, .5), (11, 2, 74, .5), (11, 2.5, 72, 1),
        (12, 0, 77, .75), (12, .75, 74, .75), (12, 1.5, 72, .5), (12, 2, 74, .75), (12, 2.75, 77, .75), (12, 3.5, 81, .5), (13, 0, 84, .75), (13, .75, 81, .75), (13, 1.5, 79, 1), (13, 3, 76, .5), (13, 3.5, 79, .5),
        (14, 0, 81, .75), (14, .75, 77, .75), (14, 1.5, 74, .5), (14, 2, 76, .75), (14, 2.75, 79, .75), (15, 0, 77, .75), (15, .75, 72, .75), (15, 1.5, 69, 1),
        (16, .5, 72, .5), (16, 1, 76, .5), (16, 1.5, 79, 1), (17, .5, 77, .5), (17, 1, 76, .5), (17, 1.5, 72, 1), (18, 2, 74, .5), (18, 2.5, 77, .5), (18, 3, 81, .5), (19, 0, 79, .5), (19, .75, 77, .5), (19, 1.5, 74, 1),
        (20, .5, 72, .5), (20, 1, 76, .5), (20, 1.5, 81, 1), (21, .5, 79, .5), (21, 1, 76, .5), (21, 1.5, 72, 1), (22, 2, 74, .5), (22, 2.5, 77, .5), (22, 3, 82, .5), (23, 0, 79, .5), (23, .75, 77, .5), (23, 1.5, 72, 1)],
    "kick": ["9.....6..5......", "9....5....7..4.."], "snare": ["....6.......7...", "....6.......7..2"], "rim": ["..........3.....", "......3........."],
    "hat": ["5.3.5.3.5.3.5.33", "5.3.5.3.5.3.5.3."], "no_drums": [0, 1], "light_drums": [15],
    "level": {"keys": -2, "arp": None, "pad": -10, "bass": -3, "drums": -5, "lead": -3},
}

# G major, very slow. Hardly any drums: a felt piano, and a guitar that answers it.
SUNDAY_PATCH = {
    "bpm": 64, "swing": 0.12, "keys": "piano", "lead": "guitar",
    "chords": form(
        [(43, [59, 62, 66, 69]), (40, [55, 59, 62, 66]), (48, [55, 59, 62, 64]), (38, [57, 60, 64, 67]),
            (43, [59, 62, 66, 69]), (40, [55, 59, 62, 66]), (45, [55, 60, 64, 71])],
        (38, [57, 60, 64, 66]),
        [(48, [59, 62, 64, 67]), (47, [57, 62, 66, 69]), (45, [55, 60, 64, 71]), (43, [57, 59, 62, 66]),
            (48, [59, 62, 64, 67]), (48, [58, 60, 63, 67]), (47, [57, 62, 66, 69]), [(45, [55, 60, 64, 67]), (38, [57, 60, 64, 66])]],
        (43, [59, 62, 66, 69])),
    "melody": [(1, 2, 71, .5), (1, 2.5, 74, .5), (1, 3, 78, 1), (3, 2, 76, .5), (3, 2.5, 74, .5), (3, 3, 71, 1), (5, 2, 71, .5), (5, 2.5, 74, .5), (5, 3, 78, 1), (7, 1, 78, 1), (7, 2, 74, 2),
        (8, .5, 74, .5), (8, 1, 76, 1), (8, 2, 79, 2), (9, .5, 78, .5), (9, 1, 74, 1), (9, 2, 69, 2), (10, .5, 72, .5), (10, 1, 76, 1), (10, 2, 79, 1.5), (10, 3.5, 78, .5), (11, 0, 74, 3),
        (12, .5, 74, .5), (12, 1, 76, 1), (12, 2, 83, 2), (13, .5, 82, .5), (13, 1, 79, 1), (13, 2, 75, 2), (14, .5, 74, .5), (14, 1, 78, 1), (14, 2, 81, 2), (15, 0, 79, 1), (15, 1, 76, 1), (15, 2, 74, 2),
        (17, 2, 71, .5), (17, 2.5, 74, .5), (17, 3, 78, 1), (19, 2, 76, .5), (19, 2.5, 74, .5), (19, 3, 71, 1), (21, 2, 71, .5), (21, 2.5, 74, .5), (21, 3, 78, 1), (22, 1, 76, 1), (22, 2, 71, 1), (23, 0, 74, 3)],
    "kick": ["7...............", "7.........4....."], "snare": [], "rim": ["............4...", "............4..."],
    "hat": ["2...2...2...2...", "2...2...2...2.2."], "no_drums": [0, 1, 2, 3, 4, 5, 6, 7, 20, 21, 22, 23], "light_drums": [8],
    "level": {"keys": 0, "arp": None, "pad": -6, "bass": -5, "drums": -10, "lead": -4},
}

# E minor. Night outside: long bell notes over an electric piano, and a slow back beat.
NORTH_WINDOW = {
    "bpm": 74, "swing": 0.2, "keys": "epiano", "lead": "piano",
    "hits": [[(0, 2.6, 0.6), (3.5, 0.5, 0.36)], [(0, 2.0, 0.55), (2.5, 1.3, 0.4)]],
    "chords": form(
        [(40, [55, 59, 62, 66]), (48, [55, 59, 62, 64]), (43, [57, 59, 62, 66]), (38, [57, 59, 62, 66]),
            (40, [55, 59, 62, 66]), (48, [55, 59, 62, 64]), (45, [55, 60, 64, 71])],
        (47, [57, 62, 66, 69]),
        [(48, [55, 59, 64, 67]), (38, [57, 62, 64, 66]), (47, [57, 62, 66, 69]), (40, [55, 59, 62, 66]),
            (45, [55, 60, 64, 71]), (38, [57, 60, 64, 66]), (43, [57, 59, 62, 66]), [(45, [55, 60, 64, 67]), (47, [57, 59, 63, 66])]],
        (40, [55, 59, 62, 67])),
    "melody": [(8, 0, 79, 1.5), (8, 1.5, 76, .5), (8, 2, 71, 2), (9, 0, 74, 1), (9, 1, 76, .5), (9, 1.5, 78, 2), (10, 0, 81, 1.5), (10, 1.5, 78, .5), (10, 2, 74, 2), (11, .5, 71, .5), (11, 1, 74, 1), (11, 2, 76, 2),
        (12, 0, 71, 1), (12, 1, 76, 1), (12, 2, 79, 1.5), (12, 3.5, 81, .5), (13, 0, 78, 2), (13, 2.5, 76, .5), (13, 3, 74, 1), (14, 0, 71, 1), (14, 1, 74, 1), (14, 2, 78, 2), (15, 0, 76, 1), (15, 1, 72, 1), (15, 2, 71, 2),
        (17, 1, 71, .5), (17, 1.5, 74, .5), (17, 2, 79, 2), (18, 1.5, 78, .5), (18, 2, 74, 2), (19, 2, 69, .5), (19, 2.5, 71, .5), (19, 3, 74, 1),
        (21, 1, 76, .5), (21, 1.5, 79, .5), (21, 2, 83, 2), (22, 1, 79, 1), (22, 2, 76, 2), (23, 0, 74, 1), (23, 1, 71, 2.5)],
    "kick": ["9.........6.....", "9.....4...6....."], "snare": ["....6.......6...", "....6.......6..."], "rim": [],
    "hat": ["4...4...4...4.3.", "4...4...4...4..."], "no_drums": [0, 1, 2, 3], "light_drums": [4, 15],
    "level": {"keys": 0, "arp": None, "pad": -8, "bass": -3.5, "drums": -6, "lead": -3},
}

MUSIC = {"night_shift": NIGHT_SHIFT, "blinking_lights": BLINKING_LIGHTS, "warm_racks": WARM_RACKS, "late_train": LATE_TRAIN,
    "green_lights": GREEN_LIGHTS, "sunday_patch": SUNDAY_PATCH, "north_window": NORTH_WINDOW}

def make_music(name):
    song = MUSIC[name]
    rng = rng_for(name)
    bars = len(song["chords"])
    n = fft.next_fast_len(int(bars * 4 * 60 / song["bpm"] * SR), real=True)
    beat = n / SR / (bars * 4)
    stems = {k: Tape(n) for k in ["keys", "arp", "pad", "bass", "drums", "lead"]}
    duck = np.zeros(n)

    def when(bar, at, loose=0.006):
        """Bar and beat to seconds. Every second sixteenth comes late (swing), and nobody plays perfectly."""
        late = song["swing"] * 0.25 if abs(at * 4 % 2 - 1) < 0.01 else 0.0
        return max(0.0, (bar * 4 + at + late) * beat + rng.normal(0, loose))

    def play_keys(f, dur, vel):
        return epiano(f, dur, vel) if song["keys"] == "epiano" else felt_piano(f, dur, vel)

    for bar, entry in enumerate(song["chords"]):
        halves = entry if isinstance(entry, list) else [entry]
        span = 4 / len(halves)
        for h, (root, notes) in enumerate(halves):
            start = h * span
            # Keys: a rolled chord, then a softer push before the bar ends.
            hits = [(0, min(span, 2.2), 0.62)] + ([(2.5, 1.4, 0.42)] if span == 4 else [])
            if song["keys"] == "piano" and span == 4:
                hits = [(0, 3.6, 0.6)]
            if "hits" in song and span == 4:
                hits = song["hits"][bar % len(song["hits"])]
            for at, dur, vel in hits:
                t0 = when(bar, start + at)
                for i, note in enumerate(notes):
                    roll = i * (0.028 if song["keys"] == "piano" else 0.012)
                    v = vel * rng.uniform(0.88, 1.08) * (1.12 if i == len(notes) - 1 else 0.95)
                    stems["keys"].add(play_keys(hz(note), dur * beat, v), t0 + roll, 1.0, (i - 1.5) * 0.16)
            if song["keys"] == "piano" and span == 4 and "hits" not in song:
                # Broken chord in the gaps, one octave up.
                for at, i in [(1.5, 1), (2.0, 2), (2.5, 3), (3.0, 1)] if bar % 2 else [(1.0, 2), (2.5, 1), (3.0, 3)]:
                    stems["keys"].add(felt_piano(hz(notes[i] + 12), 1.2 * beat, rng.uniform(0.26, 0.36)), when(bar, at), 1.0, 0.25)
            if song["level"]["arp"] is not None:
                order = [0, 2, 1, 3, 2, 3, 1, 2] if bar % 2 == 0 else [0, 1, 2, 3, 1, 2, 3, 2]
                for i in range(int(span * 2)):
                    note = notes[order[i]] + (12 if i in (3, 6) else 0)
                    vel = (0.8 if i % 4 == 0 else 0.58) * rng.uniform(0.85, 1.1)
                    stems["arp"].add(guitar(rng, hz(note), 1.3 * beat, vel), when(bar, start + i * 0.5, 0.008), 1.0, -0.22 + 0.12 * (i % 3))
            for note in notes[:3]:
                stems["pad"].add(pad(hz(note), span * beat), (bar * 4 + start) * beat - 0.25)
            fifth = root + 7 if root < 44 else root - 5
            line = [(0, 1.6, root, 0.85), (2.5, 1.0, root if bar % 2 else fifth, 0.62)] if span == 4 else [(0, 1.7, root, 0.8)]
            if span == 4 and bar % 4 == 1 and song["keys"] == "epiano":
                line.append((3.5, 0.45, fifth, 0.5))
            for at, dur, note, vel in line:
                stems["bass"].add(bass(hz(note), dur * beat, vel), when(bar, start + at, 0.004))

    for bar, at, note, dur in song["melody"]:
        vel = rng.uniform(0.6, 0.78)
        sound = {"flute": lambda: flute(rng, hz(note), dur * beat * 0.95, vel), "bell": lambda: vel * bell(hz(note), 0.75, 0.4),
            "marimba": lambda: vel * mallet(hz(note), 0.24, 0.32), "guitar": lambda: guitar(rng, hz(note), dur * beat, vel),
            "piano": lambda: felt_piano(hz(note), dur * beat, vel)}[song["lead"]]()
        stems["lead"].add(sound, when(bar, at, 0.010), 1.0, 0.18)

    hits = {"kick": [kick()], "snare": [snare(rng) for i in range(3)], "rim": [rim()], "hat": [hat(rng) for i in range(5)]}
    gain = {"kick": 1.0, "snare": 0.62, "rim": 0.42, "hat": 0.36}
    side = {"kick": 0.0, "snare": 0.05, "rim": -0.3, "hat": 0.28}
    for bar in range(bars):
        for part in hits:
            if bar in song["no_drums"] or not song[part] or (bar in song["light_drums"] and part in ("kick", "snare")):
                continue
            for step, mark in enumerate(song[part][bar % len(song[part])]):
                if mark == ".":
                    continue
                vel = int(mark) / 9 * rng.uniform(0.85, 1.1)
                # The snare drags a little behind the beat.
                at = when(bar, step / 4, 0.003) + (0.012 if part == "snare" else 0.0)
                sound = hits[part][rng.integers(len(hits[part]))]
                stems["drums"].add(sound, at, gain[part] * vel, side[part])
                if part == "kick":
                    i = int(at * SR)
                    dip = vel * np.exp(-seconds(0.6) / 0.13)
                    np.add.at(duck, (i + np.arange(len(dip))) % n, dip)

    # Balance by measured loudness, not by guessing: each part sits a set distance from the keys.
    out = np.zeros((2, n))
    send = np.zeros((2, n))
    breathe = 1 - 0.22 * np.clip(ndimage.uniform_filter1d(duck, 400, mode="wrap"), 0, 1)
    tone = {"keys": (110, 4200), "arp": (120, 3600), "pad": (160, 1500), "bass": (42, 1400), "drums": (45, 6500), "lead": (250, 4500)}
    echo = {"keys": 0.16, "arp": 0.22, "pad": 0.25, "bass": 0.0, "drums": 0.07, "lead": 0.40}
    for part, tape in stems.items():
        level = song["level"][part]
        if level is None:
            continue
        x = np.array([band(ch, *tone[part], 1.5) for ch in tape.x])
        active = x[:, np.max(np.abs(x), axis=0) > 1e-4]
        x *= db(-24 + level - lufs(active))
        if part == "keys":
            # Slow left-right shimmer, as in a stage piano.
            cycles = round(n / SR * 1.1)
            sway = 0.12 * np.sin(TAU * cycles * np.arange(n) / n)
            x *= np.array([1 + sway, 1 - sway])
        if part not in ("drums", "bass"):
            x *= breathe
        if part == "lead":
            # Dotted eighth echo, half as loud each time.
            d = int(0.75 * beat * SR)
            x = x + 0.26 * np.roll(x[::-1], d, axis=1) + 0.09 * np.roll(x, 2 * d, axis=1)
        out += x
        send += echo[part] * x
    out += 0.9 * reverb(send, rng, 1.5, 260, 2600)

    # Tape: speed drift, soft saturation, a little dust, rounded top and bottom.
    out = wobble(out, rng)
    out *= 0.30 / np.sqrt(np.mean(out ** 2)) * 0.5
    out = np.tanh(out * 1.25) / 1.25
    dust = np.zeros((2, n))
    for i in range(int(n / SR * 5)):
        dust[rng.integers(2), rng.integers(n)] = rng.exponential(0.5) * rng.choice([-1, 1])
    out += np.array([band(d, 900, 3500, 1.5) for d in dust]) * 0.05
    out += np.array([band(rng.standard_normal(n), 400, 4500, 1.0) for ch in range(2)]) * 0.0011
    out = np.array([band(ch, 42, 6800, 2.5) for ch in out])
    out *= db(MUSIC_LUFS - lufs(out))
    save(name + ".ogg", out, 4)


# --- Ambience -------------------------------------------------------------------------------------

def make_ambience(name):
    """Fans and a transformer: shaped noise built directly in the frequency domain, so it repeats perfectly."""
    rng = rng_for(name)
    n = 20 * SR
    f = fft.rfftfreq(n, 1 / SR)
    f[0] = 1
    t = np.arange(n) / SR
    # Air: falls with frequency, with two broad bumps where small fans sit.
    shape = f ** -0.75 / np.sqrt(1 + (75 / f) ** 6) / np.sqrt(1 + (f / 1900) ** 4)
    shape *= 1 + 1.6 * np.exp(-(np.log2(f / 230) / 0.35) ** 2) + 0.9 * np.exp(-(np.log2(f / 620) / 0.4) ** 2)
    def air():
        return fft.irfft(shape * np.exp(1j * rng.uniform(0, TAU, len(f))), n)
    middle, left, right = air(), air(), air()
    x = np.array([middle + 0.7 * left, middle + 0.7 * right])
    x /= np.sqrt(np.mean(x ** 2))
    # Hum lines. Neighbours a fraction of a hertz apart beat slowly against each other.
    for freq, gain in [(120, 0.16), (120.15, 0.07), (240, 0.10), (240.25, 0.05), (360, 0.035), (291, 0.05), (291.4, 0.045), (437.3, 0.03), (436.9, 0.022)]:
        whole = round(freq * n / SR) * SR / n
        for ch in range(2):
            x[ch] += gain * np.sin(TAU * whole * t + rng.uniform(0, TAU))
    x *= 1 + 0.05 * np.sin(TAU * 2 * t * SR / n) + 0.03 * np.sin(TAU * 5 * t * SR / n + 1)
    x = np.array([band(ch, 55, 4200, 2) for ch in x])
    x *= db(AMBIENCE_LUFS - lufs(x))
    save(name + ".ogg", x, 2)


def make_rain(name):
    """Rain heard from inside: a soft wash, plus single drops on the window sill."""
    rng = rng_for(name)
    n = 24 * SR
    f = fft.rfftfreq(n, 1 / SR)
    f[0] = 1
    t = np.arange(n) / SR
    shape = f ** -0.35 / np.sqrt(1 + (260 / f) ** 4) / np.sqrt(1 + (f / 3400) ** 5)
    def wash():
        return fft.irfft(shape * np.exp(1j * rng.uniform(0, TAU, len(f))), n)
    middle, left, right = wash(), wash(), wash()
    x = np.array([middle + 0.9 * left, middle + 0.9 * right])
    x /= np.sqrt(np.mean(x ** 2))
    x *= 1 + 0.12 * np.sin(TAU * 3 * t * SR / n) + 0.07 * np.sin(TAU * 7 * t * SR / n + 2)
    for _ in range(420):
        length = int(rng.uniform(0.012, 0.035) * SR)
        s = np.arange(length) / SR
        drop = np.sin(TAU * rng.uniform(500, 1700) * s * (1 - 4 * s)) * np.exp(-s * rng.uniform(150, 320)) * np.minimum(1, s * 1500)
        at = (rng.integers(n) + np.arange(length)) % n      # wraps, so the loop has no seam
        side = rng.uniform(0.25, 0.75)
        loud = rng.uniform(0.5, 2.2)
        x[0, at] += drop * loud * (1 - side) * 2
        x[1, at] += drop * loud * side * 2
    x = np.array([band(ch, 140, 5200, 2) for ch in x])
    x *= db(AMBIENCE_LUFS + 1 - lufs(x))
    save(name + ".ogg", x, 2)


# What is heard from outside: birds by day, crickets at night, the city, the wind. Everything lands on a Tape, so it loops.

def slow(rng, n, waves, low=0.0):
    """A slow, smooth line between low and 1 that repeats perfectly."""
    t = np.arange(n) / n
    x = sum(np.sin(TAU * (w * t + rng.uniform())) / (i + 1) ** 0.5 for i, w in enumerate(waves))
    x = (x - x.min()) / (x.max() - x.min())
    return low + (1 - low) * x

def far(tape, rng, wet, lo, hi, length=1.3):
    """Mostly the answer of walls and trees, only a little of the sound itself."""
    return tape.x * (1 - wet) + wet * 1.4 * reverb(tape.x, rng, length, lo, hi)

def whistle(rng, f0, f1, dur, wave=0.0):
    t = seconds(dur)
    f = f0 * (f1 / f0) ** (t / dur) * (1 + wave * np.sin(TAU * 27 * t))
    phase = TAU * np.cumsum(f) / SR
    return (np.sin(phase) + 0.12 * np.sin(2 * phase)) * np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.7

def make_birds(name):
    rng = rng_for(name)
    n = 48 * SR
    tape = Tape(n)
    def sparrow(at, pan, loud):
        f = rng.uniform(2900, 3500)
        for i in range(rng.integers(3, 7)):
            tape.add(np.r_[whistle(rng, f, f * 1.35, 0.045), whistle(rng, f * 1.35, f * 0.92, 0.05)], at + i * rng.uniform(0.17, 0.2), 0.5 * loud, pan)
    def robin(at, pan, loud):
        for i in range(rng.integers(5, 9)):
            f = rng.choice([1980, 2217, 2489, 2794, 2960, 3322])
            dur = rng.uniform(0.09, 0.24)
            tape.add(whistle(rng, f, f * rng.uniform(0.88, 1.14), dur, rng.choice([0, 0, 0.03])), at, 0.55 * loud, pan)
            at += dur + rng.uniform(0.03, 0.12)
    def tit(at, pan, loud):
        for i in range(rng.integers(2, 4)):
            tape.add(whistle(rng, 3520, 3480, 0.15), at, 0.5 * loud, pan)
            tape.add(whistle(rng, 2800, 2760, 0.21), at + 0.18, 0.5 * loud, pan)
            at += 0.52
    def dove(at, pan, loud):
        for start, dur, f in [(0, 0.28, 470), (0.42, 0.62, 520), (1.2, 0.34, 465), (1.68, 0.34, 460)]:
            tape.add(whistle(rng, f, f * 0.96, dur), at + start, 0.36 * loud, pan)
    at = 0.6
    calls = [sparrow, robin, tit, sparrow, robin, dove, sparrow, tit, robin]
    while at < 46:
        calls[rng.integers(len(calls))](at, rng.uniform(-0.85, 0.85), rng.uniform(0.35, 1.0))
        at += rng.uniform(1.1, 4.6)
    x = far(tape, rng, 0.55, 500, 5200)
    air = np.array([band(rng.standard_normal(n), 150, 700, 1.2) for ch in range(2)])
    x += air / np.max(np.abs(air)) * 0.05 * slow(rng, n, (2, 3, 5), 0.4)
    x = np.array([band(ch, 180, 6000, 2) for ch in x])
    save(name + ".ogg", x * db(AMBIENCE_LUFS - 5 - lufs(x)), 2)

def make_crickets(name):
    rng = rng_for(name)
    n = 40 * SR
    tape = Tape(n)
    for k in range(7):
        f = rng.uniform(3700, 4700)
        pan, loud = rng.uniform(-0.9, 0.9), rng.uniform(0.2, 0.8)
        gap = 40 / round(40 / rng.uniform(0.48, 0.85))       # fits the loop
        t = seconds(0.022)
        pulse = np.sin(TAU * f * t) * np.sin(np.pi * t / 0.022) ** 1.2
        chirp = np.concatenate([np.r_[pulse, np.zeros(int(0.011 * SR))] * g for g in (0.5, 0.8, 1.0, 0.9)])
        sings = slow(rng, 400, (1, 2, 3))
        for i in range(round(40 / gap)):
            level = sings[int(i * gap * 10) % 400]
            if level > 0.3:
                tape.add(chirp, i * gap + rng.normal(0.02, 0.004), loud * level, pan)
    for at in (9.0, 27.5):
        for start, dur in [(0, 0.3), (0.55, 0.16), (0.8, 0.5)]:
            tape.add(whistle(rng, 345, 330, dur), at + start, 0.32, -0.5)
    x = far(tape, rng, 0.5, 300, 4800, 1.0)
    air = np.array([band(rng.standard_normal(n), 120, 500, 1.2) for ch in range(2)])
    x += air / np.max(np.abs(air)) * 0.09 * slow(rng, n, (1, 3, 4), 0.5)
    x = np.array([band(ch, 110, 5200, 2) for ch in x])
    save(name + ".ogg", x * db(AMBIENCE_LUFS - 10 - lufs(x)), 2)

def make_city(name):
    """A wide street a few houses away: a low murmur, and cars that come and go."""
    rng = rng_for(name)
    n = 44 * SR
    t = np.arange(n) / SR
    x = np.array([band(rng.standard_normal(n), 70, 420, 1.3) for ch in range(2)])
    x = x / np.sqrt(np.mean(x ** 2)) * 0.25 * slow(rng, n, (1, 2, 5), 0.55)
    tape = Tape(n)
    at = 0.5
    while at < 43:
        dur = rng.uniform(3.0, 6.5)
        m = int(dur * SR)
        s = np.linspace(-1, 1, m)
        tyres = band(rng.standard_normal(m), 260, 1500, 1.3)
        engine = np.sin(np.cumsum(TAU * rng.uniform(62, 95) * (1 - 0.05 * s)) / SR)
        car = (tyres / np.std(tyres) * 0.8 + engine * 0.35) * np.exp(-(s / 0.42) ** 2) * np.cos(np.pi / 2 * s)
        way = rng.choice([-1, 1]) * s * 0.8
        a = (way + 1) * np.pi / 4
        tape.add(np.array([np.cos(a), np.sin(a)]) * car, at, rng.uniform(0.15, 0.5))
        at += rng.uniform(1.6, 5.5)
    x += far(tape, rng, 0.45, 200, 2200, 1.1)
    x = np.array([band(ch, 60, 2600, 1.8) for ch in x])
    save(name + ".ogg", x * db(AMBIENCE_LUFS - 5 - lufs(x)), 2)

def make_wind(name):
    rng = rng_for(name)
    n = 40 * SR
    x = np.zeros((2, n))
    # Neighbouring bands swell one after the other, which sounds like gusts around a corner.
    for i, f in enumerate([130, 210, 330, 520, 800]):
        for ch in range(2):
            part = band(rng.standard_normal(n), f * 0.75, f * 1.35, 2)
            x[ch] += part / np.std(part) * slow(rng, n, (2 + i, 3 + i, 5 + 2 * i), 0.12) ** 1.6 * 0.8 ** i
    x = np.array([band(ch, 90, 1500, 2) for ch in x])
    save(name + ".ogg", x * db(AMBIENCE_LUFS - 5 - lufs(x)), 2)


# --- Files ----------------------------------------------------------------------------------------

def save(name, x, quality=4):
    os.makedirs(OUT, exist_ok=True)
    x = np.atleast_2d(x)
    raw = (np.clip(x.T, -1, 1) * 32767).round().astype("<i2").tobytes()
    codec = ["-c:a", "pcm_s16le"] if name.endswith(".wav") else ["-c:a", "libvorbis", "-q:a", str(quality), "-serial_offset", "1"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", str(len(x)), "-i", "-",
        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", *codec, os.path.join(OUT, name)], input=raw, check=True)

def read(path):
    probe = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", "-of", "csv=p=0", path], capture_output=True, text=True, check=True)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, int(probe.stdout.strip().strip(","))).T.astype(float)

def check():
    """Prints length, levels, spectrum and how smooth the start, end and loop point are."""
    total = 0
    print("%-22s %6s %6s %6s %6s %7s %7s %7s  %s" % ("file", "sec", "peak", "rms", "LUFS", "<40Hz", ">6kHz", "center", "edges"))
    for file in sorted(os.listdir(OUT)):
        if not file.endswith((".wav", ".ogg")):
            continue
        path = os.path.join(OUT, file)
        total += os.path.getsize(path)
        x = read(path)
        power = np.sum(np.abs(fft.rfft(x)) ** 2, axis=0)
        f = fft.rfftfreq(x.shape[1], 1 / SR)
        part = lambda m: 10 * np.log10(np.sum(power[m]) / np.sum(power) + 1e-12)
        level = lambda v: 20 * np.log10(v + 1e-9)
        if file.endswith(".wav"):
            loud = loudest(x[0])
            edges = "first %.0f dB, last %.0f dB" % (level(abs(x[0, 0])), level(np.max(np.abs(x[0, -32:]))))
        else:
            loud = lufs(x)
            # The jump across the loop point, next to the jumps found everywhere else.
            jump = np.max(np.abs(x[:, 0] - x[:, -1]))
            usual = np.percentile(np.abs(np.diff(x)), 99)
            edges = "seam %.4f, usual step %.4f" % (jump, usual)
        print("%-22s %6.2f %6.1f %6.1f %6.1f %7.1f %7.1f %6.0f   %s" % (file, x.shape[1] / SR, level(np.max(np.abs(x))),
            level(np.sqrt(np.mean(x ** 2))), loud, part(f < 40), part(f > 6000), np.sum(f * power) / np.sum(power), edges))
    print("total %.2f MB" % (total / 1e6))

def main():
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    if "--check" not in sys.argv:
        for fn, room in EFFECTS.items():
            if not names or fn.__name__ in names:
                make_effect(fn, room)
        if not names or "server_hum" in names:
            make_ambience("server_hum")
        for name, fn in {"rain": make_rain, "birds": make_birds, "crickets": make_crickets, "city": make_city, "wind": make_wind}.items():
            if not names or name in names:
                fn(name)
        for song in MUSIC:
            if not names or song in names:
                make_music(song)
    check()

if __name__ == "__main__":
    main()
