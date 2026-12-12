"""Original CC0 targeting cues (lock acquire tick, lock-on chirp). Run from the repo root with stock Python 3."""
import math
import struct
import wave

RATE = 24000


def write(name, seconds, sound, peak=22000):
    samples = []
    for i in range(int(RATE * seconds)):
        t = i / RATE
        gate = min(1, t * 400, (seconds - t) * 60)
        samples.append(int(peak * gate * math.tanh(sound(t))))
    with wave.open("assets/audio/" + name + ".wav", "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", ""))
        out.writeframes(struct.pack("<%dh" % len(samples), *samples))


def note(freq, t):
    return math.sin(math.tau * freq * t)


def acquire(t):
    # A short rising radar tick: the reticle has found someone and is settling.
    f = 1100 + 900 * t / 0.09
    return 0.9 * (note(f, t) + 0.25 * note(f * 2.01, t)) * math.exp(-28 * t)


def locked(t):
    # Two bright chirps a fifth apart: rockets will home now.
    a = (note(1760, t) + 0.3 * note(3520, t)) * math.exp(-40 * t)
    u = t - 0.085
    b = (note(2637, u) + 0.3 * note(5274, u)) * math.exp(-26 * u) if u > 0 else 0.0
    return 1.1 * (a + b)


write("lock_acquire", 0.09, acquire, 15000)
write("lock_on", 0.24, locked)
