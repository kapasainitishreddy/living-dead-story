"""Deterministic original night-lane bed for Lantern Lane.

Standard-library synthesis only: canal lap, gutter drips, a pan lid and a far
train. No recordings, samples or music. The 24-second loop is seamless.
"""
from pathlib import Path
import math
import random
import struct
import wave

RATE = 22050
SECONDS = 24
COUNT = RATE * SECONDS
rng = random.Random(617)


def bed(smooth):
    """Low-passed noise whose tail is folded into its head."""
    a = b = 0.0
    join = RATE
    out = []
    for n in range(COUNT + join + RATE):
        a += smooth * (rng.uniform(-1, 1) - a)
        b += smooth * (a - b)
        if n >= RATE:
            out.append(b)
    for n in range(join):
        blend = 0.5 - 0.5 * math.cos(math.pi * n / join)
        out[n] = out[COUNT + n] * (1 - blend) + out[n] * blend
    return out[:COUNT]


hush, water = bed(0.05), bed(0.16)
samples = []
for n in range(COUNT):
    t = n / RATE
    w = math.tau * t / SECONDS
    lap = max(0.0, math.sin(5 * w)) ** 3 + 0.6 * max(0.0, math.sin(7 * w + 1.3)) ** 4
    samples.append(0.16 * hush[n] * (0.8 + 0.2 * math.sin(2 * w)) + 0.10 * lap * water[n])


def add(when, length, voice):
    start = int(when * RATE)
    for j in range(int(length * RATE)):
        samples[(start + j) % COUNT] += voice(j / RATE, j / (length * RATE))


# Drips: a falling-then-rising blip, never on a beat.
when = 0.4
while when < SECONDS:
    pitch, level = rng.uniform(900, 1900), rng.uniform(0.006, 0.022)
    add(when, 0.09, lambda t, p: level * math.exp(-46 * t) * min(1, t * 900) * math.sin(math.tau * (pitch * t + 2600 * t * t)))
    when += rng.uniform(0.28, 1.7)
# A pan lid, twice; a very distant train crossing the viaduct, once.
for at, pitch in ((6.2, 611), (17.9, 588)):
    add(at, 0.8, lambda t, p: 0.010 * math.exp(-5 * t) * min(1, t * 400) * (math.sin(math.tau * pitch * t) + 0.5 * math.sin(math.tau * pitch * 2.71 * t)))
add(9.5, 8.0, lambda t, p: 0.020 * math.sin(math.pi * p) ** 2 * (math.sin(math.tau * 47 * t) + 0.6 * math.sin(math.tau * 71 * t)) * (0.7 + 0.3 * math.sin(math.tau * 3.1 * t)))

peak = max(abs(s) for s in samples)
gain = 0.42 / peak
out = Path(__file__).resolve().parents[1] / "game/assets/original/lantern_lane.wav"
with wave.open(str(out), "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(RATE)
    wav.writeframes(b"".join(struct.pack("<h", round(s * gain * 32767)) for s in samples))
rms = math.sqrt(sum((s * gain) ** 2 for s in samples) / COUNT)
print(out, "rms %.4f peak %.2f seam %.5f" % (rms, peak * gain, abs(samples[0] - samples[-1]) * gain))
