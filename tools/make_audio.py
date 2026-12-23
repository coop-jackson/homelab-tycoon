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

def purr(rng):
    # Soft pulses, about 25 a second, a little slower on the way in than on the way out.
    dur = 1.5
    t = seconds(dur)
    rate = 24 + 2.5 * np.sin(TAU * t / dur)
    pulse = np.clip(np.sin(TAU * np.cumsum(rate) / SR), 0, 1) ** 1.6
    body = noise(rng, dur, 90, 420, 2) + 0.35 * noise(rng, dur, 500, 1100, 2)
    swell = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.7 * (1 - 0.35 * np.exp(-((t - 0.75) / 0.09) ** 2))
    return body * (0.25 + pulse) * swell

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
    story: 0.2, purr: 0.05, room_move: 0.22, ride: 0.08, confetti: 0.16, power_down: 0.14, power_up: 0.16}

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

MUSIC = {"night_shift": NIGHT_SHIFT, "blinking_lights": BLINKING_LIGHTS, "warm_racks": WARM_RACKS}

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
            for at, dur, vel in hits:
                t0 = when(bar, start + at)
                for i, note in enumerate(notes):
                    roll = i * (0.028 if song["keys"] == "piano" else 0.012)
                    v = vel * rng.uniform(0.88, 1.08) * (1.12 if i == len(notes) - 1 else 0.95)
                    stems["keys"].add(play_keys(hz(note), dur * beat, v), t0 + roll, 1.0, (i - 1.5) * 0.16)
            if song["keys"] == "piano" and span == 4:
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
        sound = flute(rng, hz(note), dur * beat * 0.95, vel) if song["lead"] == "flute" else vel * bell(hz(note), 0.75, 0.4)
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
        if not names or "rain" in names:
            make_rain("rain")
        for song in MUSIC:
            if not names or song in names:
                make_music(song)
    check()

if __name__ == "__main__":
    main()
