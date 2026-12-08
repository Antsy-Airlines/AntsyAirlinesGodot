#!/usr/bin/env python3
"""Makes the task card sounds for Antsy Airlines from scratch (no samples, so no licences).

    python3 tools/generate_ui_sounds.py            # writes assets/Sounds/ui/*.wav (standard library only)

card_in:     a cabin "bing-bong" (high then low) when a task card slides in
card_out:    two soft rising notes when a problem is fixed and its card slides out
card_urgent: a short tick when a card's countdown gets into its last third
"""
import math
import os
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "Sounds", "ui")


def bell(notes, seconds, decay, volume):
    """Sums bell-like notes [(frequency, start second, loudness)] with a few overtones, fading out."""
    samples = [0.0] * int(RATE * seconds)
    for freq, start, amp in notes:
        first = int(RATE * start)
        for i in range(first, len(samples)):
            t = (i - first) / RATE
            env = math.exp(-decay * t) * min(1.0, t * 200.0)  # a 5 ms attack, so it doesn't click
            samples[i] += amp * env * (math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(4 * math.pi * freq * t)
                                       + 0.1 * math.sin(6 * math.pi * freq * t))
    peak = max(abs(s) for s in samples) or 1.0
    return [s / peak * volume for s in samples]


def save(name, samples):
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in samples))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("card_in.wav", bell([(1046.5, 0.0, 1.0), (784.0, 0.16, 1.0)], 0.9, 5.0, 0.35))  # C6 then G5
    save("card_out.wav", bell([(784.0, 0.0, 0.7), (1174.7, 0.09, 0.8)], 0.6, 8.0, 0.28))  # G5 then D6
    save("card_urgent.wav", bell([(1568.0, 0.0, 1.0)], 0.12, 40.0, 0.25))  # G6, very short
