"""An original plucked answer for multi-car signature hits, CC0.

Reuses the game's simulated ṣaut instruments and pitch collection. This phrase
is independent of the music clock. Its isolated hand percussion and open D/A
ending leave space for the driver's call. No samples or input recordings.

Run from the project root with python3 tools/audio/signature_encore.py
"""
from pathlib import Path

import numpy as np

from dust_crown_score import clap, drum, lute, pressure
from gen_audio import band, env, noise, put, time, write
from night_shift_score import BEAT, bow


def make_answer():
    t = time(4 * BEAT)
    y = np.zeros_like(t)
    # Sharp grace before the first accented note. Two courses answer a
    # fifth apart, followed by a pull-off onto the open string.
    for beat, degree, strength in [
        (0, 15, .20), (.125, 16, .46), (.50, 18, .33), (.86, 20, .22),
        (1, 21, .57), (1.16, 18, .37), (1.72, 17, .24), (2, 14, .42),
    ]:
        offset = beat * BEAT
        put(y, offset, lute(degree, .81) * strength)
        put(y, offset + .014, lute(degree - 7, .74) * strength * .53)
    put(y, .89 * BEAT, bow(21, .51, -.062) * .22)
    put(y, 2 * BEAT, bow(18, .62, .029) * .17)
    for beat in [.125, .68, .875, 1, 1.5, 2]:
        put(y, beat * BEAT, drum(beat in [.125, 1, 2]) * .26)
    put(y, BEAT, pressure() * .54)
    put(y, 2 * BEAT, pressure() * .32)
    for beat in [1, 2]:
        for lag in [-.012, 0, .017]:
            put(y, beat * BEAT + lag, clap() * .17)
    # A breath of reversed cymbal noise gathers into the high octave.
    breath = time(BEAT)
    put(y, 0, band(noise(breath), 2600, 11000) * env(breath[::-1], .13, .015) * .14)
    dry = y.copy()
    for lag, gain in [(.054, .08), (.142, .093), (.75 * BEAT, .073)]:
        put(y, lag, dry * gain)
    return np.tanh(1.07 * y)


if __name__ == "__main__":
    write(Path("assets/audio"), "encore", make_answer(), .82)
