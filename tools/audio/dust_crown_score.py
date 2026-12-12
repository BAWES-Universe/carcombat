"""After the Ferry, an original two-stem instrumental for Junkyard Heat.

The six-beat phrasing, double-course lute, small drum and traded claps take
inspiration from Kuwaiti ṣaut. The game score is a modern electronic piece.
See Ahmad Ali AlSalhi, Ṣaut in Bahrain and Kuwait (Royal Holloway, 2016),
chapters 3 and 4. No melodies, recordings or transcriptions are used.

Run gen_audio.py to synthesize both stems together.
"""
import numpy as np
from scipy import signal

SR, BEAT, BARS = 44100, .5, 16
BAR = 6 * BEAT
rng = np.random.default_rng(1965)


def ts(duration):
    return np.arange(round(SR * duration)) / SR


def tone(phase):
    return np.sin(2 * np.pi * phase)


def freq(degree):
    octave, d = divmod(degree, 7)
    semitones = (0, 1, 4, 5, 7, 8, 10)[d] + octave * 12
    return 73.416 * 2 ** (semitones / 12)


def filter_band(x, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], fs=SR, btype="bandpass", output="sos"), x)


def air(t, lo, hi):
    return filter_band(rng.normal(size=len(t)), lo, hi)


def lay(stem, when, x, gain, pan=0.0):
    # Wrap tails into the next downbeat, including anticipatory grace notes.
    start = round(SR * when) % len(stem)
    place = min(len(x), len(stem) - start)
    stereo = gain * x[:, None] * np.sqrt([1 - pan, 1 + pan])
    stem[start:start+place] += stereo[:place]
    stem[:len(x)-place] += stereo[place:]


def lute(note, length=1.4):
    t = ts(length)
    f = freq(note)
    # Two courses detuned in opposite directions, with a hard plectrum attack,
    # bridge resonance, pick position comb and faster decay of high partials.
    phase = f * (t - .0004 * np.exp(-48 * t) + .000051 * tone(5.7 * t))
    x = np.zeros_like(t)
    pluck = rng.uniform(.18, .24)
    for h in range(1, 13):
        angle = h * phase * np.sqrt(1 + .000042 * h * h)
        x += (tone(angle) + tone(angle * 1.0032)) * np.sin(np.pi * h * pluck) / h * np.exp(-(2.6 + h) * t)
    x += .24 * air(t, 1200, 4800) * np.exp(-120 * t)
    x += .52 * filter_band(x, 330, 500) + .25 * filter_band(x, 800, 1230)
    return x * np.minimum(1, t * 660) * np.minimum(1, (length - t) * 39)


def chord(root):
    t = ts(5.2)
    f = freq(root)
    # A low, breathing bed leaves the middle clear for the engine.
    x = sum(tone(t * f * m + .16 * tone(t * m * .31)) for m in [1, 2.008, 3, 3.98, 6.02])
    return np.tanh(x * .42) * np.sin(np.pi * t / 5.2) ** 1.7


def drum(open_head):
    t = ts(.36)
    f = rng.uniform(.971, 1.029) * (166 if open_head else 323)
    phase = f * (t - .003 * np.exp(-50 * t))
    membrane = (tone(phase) + .59 * tone(phase * 1.591) + .29 * tone(phase * 2.145))
    return (membrane * np.exp(-t * (15 if open_head else 34))
            + air(t, 1600, 7400) * np.exp(-t * 85)) * np.minimum(1, 660 * t)


def clap():
    t = ts(.25)
    env = sum(np.exp(-np.abs(t - p) * 232) for p in [.016, .024, .036, .043])
    return air(t, 850, 3900) * (env + np.exp(-28 * t) * .56)


def pressure():
    t = ts(.49)
    x = tone(46 * t - .43 * np.exp(-t * 118) - .73 * np.exp(-t * 27))
    return np.tanh(2.2 * x) * np.exp(-t * 8.7) * np.minimum(1, t * 1100)


def drive(note):
    t = ts(.362)
    f = freq(note)
    x = tone(f * t) + .61 * tone(t * f * 1.013) + .57 * tone(f * 2 * t)
    x = np.tanh(1.75 * x + .26 * tone(4 * f * t))
    return filter_band(x, 38, 760) * np.sin(np.pi * (t / .362) ** .64) ** 1.47


def finish(stem):
    wet = np.zeros_like(stem)
    for n, ms in enumerate([31, 49, 117, 250, 375, 750]):
        wet += np.roll(stem[:, ::-1], round(ms * SR / 1000), axis=0) * [.08, .052, .08, .06, .13, .063][n]
    return np.tanh((stem + wet) * 1.08)


def compose(directory, write):
    base = np.zeros((int(SR * BAR * BARS), 2))
    fast = np.zeros_like(base)
    roots = [0, 0, 3, -1, 0, 0, -2, -3, 0, 1, 0, 3, -2, -1, -2, -3]
    # Four calls and four responses, with a sparser reprise in the second half.
    lead = [
        [(0, 14), (1.5, 15), (2, 16), (3, 18), (4.5, 17), (5, 16)],
        [(.5, 15), (1.5, 14), (3, 11), (5, 13)],
        [(0, 14), (.5, 16), (1, 17), (2.5, 16), (3, 14), (4, 13)],
        [(1, 11), (2.5, 13), (3, 14)],
        [(0, 18), (1.5, 19), (2, 18), (3, 17), (3.5, 16), (5, 15)],
        [(0, 14), (2.5, 11), (3, 14), (4.5, 15), (5, 16)],
        [(0, 17), (1, 16), (2.5, 15), (3, 14), (5, 13)],
        [(.5, 12), (1, 11), (2.5, 15), (3.5, 14)],
    ]
    for bar, root in enumerate(roots):
        at = bar * BAR
        lay(base, at - .47, chord(root), .22, -.1)
        lay(base, at - .42, chord(root + 7), .08, .3)
        for pulse, note in lead[bar % 8]:
            if bar >= 8 and pulse % 1 != 0:
                continue
            pos = at + pulse * BEAT + rng.uniform(-.01, .01)
            if pulse == 3 and bar % 2 == 0:
                lay(base, pos - .067, lute(note - 1, .13), .084, .25)
            lay(base, pos, lute(note if bar < 8 or bar % 3 else note - 7), .171, -.19)
            if bar >= 8:
                lay(base, pos + .017, lute(note - 7), .076, .34)
        for pulse in (0, 1.5, 3, 4, 5.5):
            deep = pulse in (0, 3)
            lay(base, at + pulse * BEAT, drum(deep), .128 if deep else .075, -.42)
            lay(fast, at + pulse * BEAT + .012, drum(not deep), .096, .39)
        for pulse in (1., 4., 5.5) if bar % 4 == 3 else (1., 4.):
            for side in (-.61, .61):
                lay(base, at + pulse * BEAT + rng.uniform(-.021, .004), clap(), .107, side)
        for pulse in (0, 2, 3, 5) if bar % 4 != 3 else (0, 2, 3, 4.5, 5.5):
            lay(fast, at + pulse * BEAT, pressure(), .61)
        for pulse in (.5, 1.5, 2.5, 3.5, 4.5, 5.5):
            lay(fast, at + pulse * BEAT, drive(root if pulse != 5.5 else root + 4), .32)
        for i in range(24):
            t = ts(.1)
            lay(fast, at + i * BEAT / 4, air(t, 7850, 15200) * np.exp(-t * 66),
                .108 if i % 4 == 2 else .047, .49 if i % 2 else -.47)
        if bar % 4 == 3:
            t = ts(1.44)
            rise = air(t, 640, 4150) * (t / 1.44) ** 2
            lay(fast, at + BAR - 1.44, rise, .20, .18)
    write(directory, "music_loop", finish(base), .83)
    write(directory, "music_pursuit", finish(fast), .77)
