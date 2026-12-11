"""Original CC0 stadium cues. Run from the repo root with stock Python 3."""
import math
import random
import struct
import wave

RATE = 24000
rng = random.Random(831)


def write(name, seconds, sound):
    samples = []
    for i in range(int(RATE * seconds)):
        t = i / RATE
        gate = min(1, t * 180, (seconds - t) * 15)
        samples.append(int(28000 * gate * math.tanh(sound(t))))
    with wave.open("assets/audio/heatball_" + name + ".wav", "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", ""))
        out.writeframes(struct.pack("<%dh" % len(samples), *samples))


def note(freq, t):
    return math.sin(math.tau * freq * t)


def horn(t):
    # A pair of detuned harbour horns over a rising band of crowd noise.
    choir = sum(note(f, t + 0.00024 * note(5, t)) * a
                for root in (146.83, 220.6, 294.3)
                for f, a in [(root, .3), (root * 2, .09), (root * 3, .11)])
    swell = min(1, t * 6) * min(1, (2.2 - t) * .8)
    return (choir * (1.0 if t < .27 or t > .36 else .22) * min(1, (2.2 - t) ** 3)
            + rng.uniform(-.15, .15) * swell + .8 * note(58 - 12 * t, t) * math.exp(-8 * t))


write("goal", 2.2, horn)
write("tick", .2, lambda t: (note(660, t) + .4 * note(990, t)) * math.exp(-15 * t))
write("kickoff", .6, lambda t: (note(1320, t) + note(880, t) + .45 * note(440, t)) * math.exp(-6 * t))
