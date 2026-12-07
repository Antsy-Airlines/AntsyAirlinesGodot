#!/usr/bin/env python3
"""Makes the chaos sounds and the flight music for Antsy Airlines from scratch (no samples, so no licences).

    python3 tools/generate_chaos_sounds.py            # writes assets/Sounds/chaos/*.ogg (needs numpy and ffmpeg)

Every sound is synthesised here, so tweak a number and run it again to change one. Loops are cut to whole
cycles (or cross-faded) so they repeat without a click; their .import files turn looping on.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "Sounds", "chaos")
rng = np.random.default_rng(7)  # fixed seed: the same sounds every run


def t_for(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def tone(freq, seconds, shape="sine"):
    t = t_for(seconds)
    phase = 2 * np.pi * freq * t
    if shape == "square":
        return np.tanh(np.sin(phase) * 4.0)  # a soft square, not too harsh
    if shape == "saw":
        return 2.0 * ((freq * t) % 1.0) - 1.0
    if shape == "triangle":
        return 2.0 * np.abs(2.0 * ((freq * t) % 1.0) - 1.0) - 1.0
    return np.sin(phase)


def env(n, attack=0.005, release=0.03):
    """A short fade in and out so notes don't click."""
    e = np.ones(n)
    a = max(1, int(attack * RATE))
    r = max(1, int(release * RATE))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r)
    return e


def place(track, sound, at):
    start = int(at * RATE)
    end = min(len(track), start + len(sound))
    track[start:end] += sound[: end - start]


def lowpass(x, cutoff):
    """One-pole low-pass filter."""
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def loop_crossfade(x, fade_seconds):
    """Makes a loop seamless: the tail fades into the head."""
    n = int(fade_seconds * RATE)
    head = x[:n].copy()
    body = x[n:].copy()
    body[-n:] = body[-n:] * np.linspace(1, 0, n) + head * np.linspace(0, 1, n)
    return body


def normalise(x, peak=0.8):
    m = np.max(np.abs(x))
    return x if m == 0 else x * (peak / m)


# ---------------- the sounds ----------------

def door_alarm():
    """Two-tone klaxon for the emergency door: hi-lo, hi-lo."""
    track = np.zeros(int(1.4 * RATE))
    for i, f in enumerate([880, 660, 880, 660]):
        note = (tone(f, 0.33, "saw") * 0.6 + tone(f * 2, 0.33) * 0.2) * env(int(0.33 * RATE), 0.01, 0.04)
        place(track, note, i * 0.35)
    return normalise(np.tanh(track * 1.5), 0.7)


def electrical_alarm():
    """Electrical fault: a mains buzz with sparks crackling and a quick double beep."""
    seconds = 2.0
    t = t_for(seconds)
    buzz = np.sign(np.sin(2 * np.pi * 100 * t)) * 0.12 + np.sin(2 * np.pi * 200 * t) * 0.08  # whole cycles in 2 s
    sparks = np.zeros_like(t)
    for _ in range(26):
        at = rng.uniform(0, seconds - 0.03)
        n = int(rng.uniform(0.004, 0.02) * RATE)
        place(sparks, rng.normal(0, 1, n) * np.exp(-np.linspace(0, 6, n)) * rng.uniform(0.3, 0.8), at)
    beeps = np.zeros_like(t)
    for at in (0.0, 0.16, 1.0, 1.16):
        place(beeps, tone(1320, 0.11, "square") * 0.35 * env(int(0.11 * RATE)), at)
    return normalise(buzz + sparks + beeps, 0.7)


def request_chime():
    """Cabin call chime for a food or water request: a soft two-note bell."""
    track = np.zeros(int(1.6 * RATE))
    for at, f in ((0.0, 659.25), (0.38, 523.25)):
        n = int(1.2 * RATE)
        decay = np.exp(-np.linspace(0, 5, n))
        bell = (np.sin(2 * np.pi * f * t_for(1.2)) + 0.35 * np.sin(2 * np.pi * f * 2.76 * t_for(1.2)) * np.exp(-np.linspace(0, 12, n)))
        place(track, bell * decay * env(n, 0.003, 0.05), at)
    return normalise(track, 0.6)


def turbulence_rumble():
    """Rough air: deep filtered noise that surges and rattles (loops)."""
    seconds = 4.5
    noise = rng.normal(0, 1, int(seconds * RATE))
    deep = lowpass(lowpass(noise, 90.0), 90.0)
    rattle = lowpass(noise, 900.0) * 0.08
    t = t_for(seconds)
    surge = 0.65 + 0.35 * np.sin(2 * np.pi * t / seconds * 3) * np.sin(2 * np.pi * t / seconds * 5 + 1.0)
    jolts = np.zeros_like(t)
    for _ in range(7):
        at = rng.uniform(0.1, seconds - 0.4)
        n = int(0.35 * RATE)
        place(jolts, np.exp(-np.linspace(0, 5, n)) * 0.8, at)
    x = (deep / np.max(np.abs(deep))) * (surge + jolts) + rattle * (0.5 + jolts)
    return normalise(loop_crossfade(x, 0.5), 0.8)


def gear_warning():
    """Landing gear warning: three quick high beeps, then quiet (loops)."""
    track = np.zeros(int(1.5 * RATE))
    for i in range(3):
        place(track, tone(1500, 0.09, "square") * env(int(0.09 * RATE)), i * 0.14)
    return normalise(track, 0.5)


def approach_chime():
    """The cabin chime when the final approach starts: three rising notes."""
    track = np.zeros(int(2.0 * RATE))
    for i, f in enumerate((523.25, 659.25, 783.99)):
        n = int(1.1 * RATE)
        place(track, np.sin(2 * np.pi * f * t_for(1.1)) * np.exp(-np.linspace(0, 4.5, n)) * env(n, 0.003, 0.05), i * 0.22)
    return normalise(track, 0.6)


def landed_jingle():
    """A short happy jingle when the wheels touch down safely."""
    track = np.zeros(int(2.2 * RATE))
    notes = ((0.0, 523.25), (0.15, 659.25), (0.3, 783.99), (0.45, 1046.5), (0.75, 783.99), (0.9, 1046.5))
    for at, f in notes:
        n = int(0.7 * RATE)
        place(track, (tone(f, 0.7, "triangle") * 0.7 + tone(f * 2, 0.7) * 0.15) * np.exp(-np.linspace(0, 5, n)) * env(n), at)
    return normalise(track, 0.65)


def flight_music():
    """Flight music: an upbeat, slightly frantic loop (Am F C G at 132 bpm, 8 bars twice, with a busier second half)."""
    bpm = 132
    beat = 60.0 / bpm
    bars = 16
    total = bars * 4 * beat
    track = np.zeros(int(total * RATE) + RATE)
    chords = [(220.0, [440.0, 523.25, 659.25]), (174.61, [349.23, 440.0, 523.25]),
              (130.81, [392.0, 523.25, 659.25]), (196.0, [392.0, 493.88, 587.33])]
    for bar in range(bars):
        root, tones = chords[bar % 4]
        start = bar * 4 * beat
        busy = bar >= 8
        # bass: eighth notes on the root, octave jump on the off-beats
        for i in range(8):
            f = root / 2 if i % 2 == 0 else root
            n = int(beat / 2 * RATE)
            place(track, tone(f, beat / 2, "triangle") * 0.32 * env(n, 0.004, 0.04), start + i * beat / 2)
        # arpeggio: sixteenths in the busy half, eighths before
        step = beat / 4 if busy else beat / 2
        count = 16 if busy else 8
        for i in range(count):
            f = tones[i % 3] * (2 if (i // 3) % 2 and busy else 1)
            n = int(step * RATE)
            place(track, tone(f, step, "square") * 0.07 * env(n, 0.003, step * 0.5), start + i * step)
        # drums: kick on 1 and 3, snare on 2 and 4, hats on the off-beats
        for b in range(4):
            at = start + b * beat
            if b % 2 == 0:
                n = int(0.18 * RATE)
                sweep = np.sin(2 * np.pi * np.cumsum(np.linspace(140, 45, n)) / RATE)
                place(track, sweep * np.exp(-np.linspace(0, 7, n)) * 0.55, at)
            else:
                n = int(0.15 * RATE)
                place(track, rng.normal(0, 1, n) * np.exp(-np.linspace(0, 9, n)) * 0.16, at)
            n = int(0.04 * RATE)
            hat = np.diff(rng.normal(0, 1, n + 1)) * np.exp(-np.linspace(0, 8, n)) * 0.05
            place(track, hat, at + beat / 2)
    track = track[: int(total * RATE)]  # exactly 16 bars, so the loop lands on the beat
    return normalise(np.tanh(track * 1.2), 0.6)


def radio_call():
    """Air traffic control calling: a squelch burst, two radio beeps and garbled 'voice' chirps (loops)."""
    seconds = 3.0
    track = np.zeros(int(seconds * RATE))
    n = int(0.12 * RATE)
    place(track, lowpass(rng.normal(0, 1, n), 2500.0) * env(n) * 0.5, 0.0)
    for at in (0.18, 0.36):
        place(track, tone(1750, 0.12, "square") * 0.3 * env(int(0.12 * RATE)), at)
    at = 0.6
    while at < 2.3:
        d = rng.uniform(0.05, 0.14)
        f = rng.uniform(380, 720)
        chirp = np.sin(2 * np.pi * np.cumsum(np.linspace(f, f * rng.uniform(0.8, 1.3), int(d * RATE))) / RATE)
        place(track, np.tanh(chirp * 3) * 0.25 * env(int(d * RATE), 0.004, 0.02), at)
        at += d + rng.uniform(0.01, 0.06)
    n = int(0.1 * RATE)
    place(track, lowpass(rng.normal(0, 1, n), 2500.0) * env(n) * 0.4, 2.35)
    return normalise(track, 0.6)


def engine_sputter():
    """A failing engine: coughs and bangs over a struggling low drone (loops)."""
    seconds = 3.0
    t = t_for(seconds)
    drone = tone(55, seconds, "saw") * 0.25 * (0.6 + 0.4 * np.sin(2 * np.pi * t * 2 / seconds))
    track = lowpass(drone, 300.0)
    for _ in range(9):
        at = rng.uniform(0.05, seconds - 0.3)
        n = int(rng.uniform(0.06, 0.2) * RATE)
        cough = lowpass(rng.normal(0, 1, n), 700.0) * np.exp(-np.linspace(0, 6, n))
        place(track, cough * rng.uniform(1.5, 3.0), at)
    return normalise(loop_crossfade(track, 0.3), 0.7)


SOUNDS = {
    "door_alarm": door_alarm,
    "electrical_alarm": electrical_alarm,
    "request_chime": request_chime,
    "turbulence_rumble": turbulence_rumble,
    "gear_warning": gear_warning,
    "approach_chime": approach_chime,
    "landed_jingle": landed_jingle,
    "radio_call": radio_call,
    "engine_sputter": engine_sputter,
    "flight_music": flight_music,
}


def write_ogg(name, samples):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((np.clip(samples, -1, 1) * 32767).astype(np.int16).tobytes())
    target = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", "5", target], check=True)
    os.remove(path)
    print("wrote", os.path.relpath(target))


if __name__ == "__main__":
    wanted = sys.argv[1:] or list(SOUNDS)
    for sound in wanted:
        write_ogg(sound, SOUNDS[sound]())
