"""Lights of the Boom, a 128 BPM instrumental in two synchronized parts.

An electronic game score inspired by the interlocking claps, mirwās drum,
‘ūd and violin in Kuwaiti ṣaut. See README.md for sources. All notes,
parts, instrument models and effects are original and released under CC0.
Run once from the repo root with python3 tools/audio/night_shift_score.py.
"""
import argparse
from pathlib import Path

import numpy as np

from dust_crown_score import air, clap, drum, freq, lay, lute, pressure
from gen_audio import SR, env, put, sweep, time, wave, write

rng = np.random.default_rng(1961)
BEAT = 60 / 128
BAR = 4 * BEAT
# The pitch collection is shared with After the Ferry. 14 = D4.
# Four phrases. The last turns down to the open A before the returning D.
HOOK = [
    [(0, 18), (.75, 17), (1, 16), (1.75, 14), (2.5, 15), (3, 16), (3.5, 17)],
    [(0, 18), (.75, 17), (1, 16), (2, 21), (3.5, 20)],
    [(0, 19), (1.5, 18), (2, 17), (2.75, 16), (3, 17)],
    [(.5, 15), (1, 16), (1.5, 15), (2, 14), (3.5, 11)],
    [(0, 18), (.75, 17), (1, 16), (1.75, 14), (2.5, 15), (3, 16), (3.5, 17)],
    [(0, 18), (1, 21), (1.5, 22), (2, 23), (3, 21)],
    [(0, 20), (.5, 19), (1.5, 18), (2.5, 17), (3, 16), (3.5, 15)],
    [(0, 14), (1.5, 13), (2, 12), (2.5, 11)],
]
# Scale degrees, bottom to top. Three note drone voicings avoid a sustained
# lead in the middle of the engine range.
CHORDS = {
    0: [0, 4, 9], 1: [1, 5, 10], 3: [-4, 3, 5], -1: [-1, 3, 8],
    -2: [-2, 2, 7], -3: [-3, 0, 4],
}


def bow(n, length, slide=0.0):
    """Bowed string. Integrate the slide and narrow vibrato before adding harmonics."""
    t = time(length)
    vibrato = .0046 * wave(5.4, t, .4 * wave(1.1, t)) * np.minimum(1, 4 * t)
    pitch = freq(n) * (1 + vibrato + slide * np.exp(-t * 22))
    phase = np.cumsum(pitch) / SR
    y = np.zeros_like(t)
    for i in range(1, 15):
        # A small resonant bridge/formant region lifts the fifth to tenth partial.
        bridge = 1 + .98 * np.exp(-((i * freq(n) - 2450) / 570) ** 2)
        y += bridge * np.sin(2 * np.pi * i * phase) / i ** 1.28
    y += .075 * air(t, 2800, 7700) * (.35 + np.exp(-t * 9))
    return y * np.minimum(t * 25, 1) * np.minimum((length - t) * 9, 1)


def wash(root):
    """Two slightly detuned stacks with a rolling amplitude envelope."""
    t = time(BAR * 1.65)
    y = np.zeros_like(t)
    for index, n in enumerate(CHORDS[root]):
        f = freq(n)
        wobble = .21 * wave(.23 + index / 28, t, index)
        for ratio in [.997, 1.004]:
            y += wave(f * ratio, t, wobble) + .34 * wave(2 * f * ratio, t, 2 * wobble)
    return np.tanh(y * .39) * np.maximum(0, np.sin(np.pi * t / t[-1])) ** 1.3


def bass(n, duration):
    t = time(duration)
    f = freq(n)
    # Open the filter envelope at the start of each offbeat. The sub stays mono.
    fuzz = sum(wave(i * f * .993, t) / i for i in range(1, 10))
    body = wave(f, t) + .58 * wave(f * 2.01, t) + .38 * wave(f / 2, t)
    y = np.tanh(1.3 * body + .73 * fuzz * np.exp(-7 * t))
    return y * np.minimum(t * 76, 1) * np.minimum((duration - t) * 21, 1)


def palms(stem, start, answer):
    # A second group picks up the answering bar. Each strike has several hands.
    for side, beats in [(-.7, [.75, 2.5, 3.5] if answer else [1, 3]),
                        (.7, [1.5, 2.75, 3.75] if answer else [1.5, 3.5])]:
        for beat in beats:
            for lag in [-.019, 0, .012]:
                pos = start + beat * BEAT + lag + rng.uniform(-.005, .005)
                lay(stem, pos, clap(), .113 if lag == 0 else .065, side)


def refrain(stem, at, phrase, lead, intensity):
    notes = HOOK[phrase]
    for i, (pulse, n) in enumerate(notes):
        pos = at + pulse * BEAT
        hold = (notes[i + 1][0] if i < len(notes) - 1 else 4) - pulse
        if lead:
            # The bowed line takes the first few beats. A second course
            # follows an octave down on the sustain, like a short reply.
            duration = (hold + .16) * BEAT
            bend = -.058 if i == 0 else .019 if i % 2 else -.026
            lay(stem, pos, bow(n, duration, bend), .127 * intensity, .19)
            lay(stem, pos + .018, lute(n - 7), .137 * intensity, -.36)
            if hold >= 1.5:
                lay(stem, pos + .73 * BEAT, lute(n), .132 * intensity, -.24)
        else:
            if hold >= 1 and i > 0:
                lay(stem, pos - .055, lute(n - 1, .113), .074 * intensity, .28)
            lay(stem, pos + rng.uniform(-.008, .008), lute(n), .265 * intensity, -.23)
            if i in [0, 3]:
                lay(stem, pos + .014, lute(n - 7), .143 * intensity, .38)


def rhythm(stem, at, bar):
    for p in [0, .75, 1.5, 2.25, 3, 3.5]:
        down = p in [0, 2.25]
        lay(stem, at + p * BEAT, drum(down), .213 if down else .116, -.31)
    if bar % 8 not in [2, 3]:
        palms(stem, at, bar % 4 == 3)
    if bar % 4 == 3:
        for i in range(4):
            lay(stem, at + BEAT * (3 + i * .25), drum(i % 3 == 0), .14 + i * .025, .38)


def chase(stem, at, bar, root):
    # Half-time breaks leave room for the motor.
    half = 12 <= bar < 16 or 22 <= bar < 24
    strikes = [0, 1.75, 2.5] if half else [0, 1, 2, 3]
    if bar % 8 == 7:
        strikes = [0, 1, 2, 2.75, 3.25]
    for p in strikes:
        lay(stem, at + p * BEAT, pressure(), .74)
    for beat in ([.5, 1.25, 2, 3] if half else [.5, 1.5, 2.5, 3.5]):
        pitch = root + (7 if beat == 3.5 and bar % 2 else 0)
        lay(stem, at + beat * BEAT, bass(pitch, .43 * BEAT), .39)
    for i in range(16):
        t = time(.17)
        metal = air(t, 6750, 15000) * env(t, .053 if i % 4 == 2 else .013)
        lay(stem, at + BEAT * (i / 4 + .016 * (i % 2)), metal, .145 if i % 4 == 2 else .063,
            .54 if i % 2 else -.54)
    for p in [1, 3]:
        t = time(.38)
        snap = .69 * air(t, 900, 7000) * env(t, .069) + sweep(t, 420, 184, .022) * env(t, .057)
        lay(stem, at + p * BEAT, snap, .436)
    if bar % 8 == 7:
        t = time(BAR)
        lay(stem, at, air(t, 580, 6800) * (t / BAR) ** 3, .245)


def master(stem, wrap=True):
    # Stereo early reflections and a dotted eighth echo. Keep the attack dry.
    wet = stem.copy()
    for delay, amount in [(.019, .09), (.037, .072), (.079, .066), (.173, .052),
                          (.75 * BEAT, .122), (1.5 * BEAT, .053)]:
        offset = round(delay * SR)
        wet[offset:] += amount * stem[:-offset, ::-1]
        if wrap:
            wet[:offset] += amount * stem[-offset:, ::-1]
    if wrap:
        # The final rise ends in wide-band noise. Ease the join at zero
        # without adding a frame or shifting the downbeat between stems.
        edge = round(SR * .001)
        wet[:edge] *= np.linspace(0, 1, edge)[:, None]
        wet[-2 * edge:] *= np.linspace(1, 0, 2 * edge)[:, None]
    return np.tanh(wet * 1.02)


def compose(out):
    bed = np.zeros((round(32 * BAR * SR), 2))
    rush = np.zeros_like(bed)
    for bar, root in enumerate([0, 0, 3, 1, 0, 3, -1, -3,
                                0, -2, 3, 1, 0, 1, -1, -3,
                                -2, -2, 3, -1, 1, 1, -1, -3,
                                0, 0, 3, 1, 0, 0, -1, -3]):
        at = BAR * bar
        lay(bed, at - .34 * BAR, wash(root), .212, .07)
        if bar < 16 or bar >= 24:
            refrain(bed, at, bar % 8, 8 <= bar < 16 or bar in [25, 27, 29, 31], 1.0)
        else:
            # The middle eight pull the melody apart before its return.
            for i, p in enumerate([0, .75, 1.5, 2.5, 3.5]):
                n = CHORDS[root][[1, 2, 1, 0, 1][i]] + 7
                lay(bed, at + p * BEAT, lute(n), .178, .41 if i % 2 else -.41)
            lay(bed, at + .5 * BEAT, bow(CHORDS[root][2] + 7, BEAT * 2.75, -.085), .131)
        if bar not in [15, 22, 23]:
            rhythm(bed, at, bar)
        chase(rush, at, bar, root)
    write(out, "boom_lights", master(bed), .63)
    write(out, "boom_pulse", master(rush), .61)


def resolve(out):
    victory = np.zeros((round(5 * BAR * SR), 2))
    for i, root in enumerate([0, 0, 3, -3, 0]):
        at = i * BAR
        if i < 4:
            lay(victory, at, wash(root), .25)
            rhythm(victory, at, i)
            refrain(victory, at, i, i in [1, 2], 1.05)
        for beat in ([0, 1.5, 3] if i < 4 else [0]):
            lay(victory, at + beat * BEAT, pressure(), .52)
    # Final strum rings out once. No reverberant tail wraps over its beginning.
    for i, n in enumerate([7, 11, 14, 16, 18, 21]):
        lay(victory, 4 * BAR + .019 * i, lute(n), .196, i * .16 - .4)
    last = master(victory, wrap=False)
    last[:220] *= np.linspace(0, 1, 220)[:, None]
    last[-SR:] *= np.linspace(1, 0, SR)[:, None] ** 1.6
    write(out, "boom_home", last, .66)


def strikes(out):
    # This low, dry layer sits beneath the existing spatial signature.
    # Echo timings match the second pulse in DriveFeedback.Channel.
    for driver, delay, pitch in [
        ("hero", .16, 49), ("raider", .11, 109), ("scrap", .21, 64),
        ("desert", .24, 45), ("police", .10, 142), ("toxic", .22, 80)
    ]:
        t = time(.59)
        first = sweep(t, 392, pitch, .016) * env(t, .093)
        first += .32 * air(t, 100, 870) * env(t, .050)
        snap = sweep(t, pitch * 3.6, pitch * .74, .028) * env(t, .118)
        snap += .37 * wave(pitch * 2, t) * env(t, .152)
        put(first, delay, snap * .79)
        write(out, "cabin_" + driver, np.tanh(first * 1.57), .77)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, default=Path("assets/audio"), nargs="?")
    dest = parser.parse_args().out
    dest.mkdir(parents=True, exist_ok=True)
    compose(dest)
    resolve(dest)
    strikes(dest)
