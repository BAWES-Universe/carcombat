"""Rebuild the original Dust Crown instruments, cues and score. No sample packs.

    python3 tools/audio/gen_audio.py assets/audio

Requires NumPy, SciPy and ffmpeg with libvorbis. No runtime dependencies.
All time units in seconds and frequencies in Hz. Output is released under CC0.
"""
import argparse
import subprocess
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
TAU = np.pi * 2
rng = np.random.default_rng(965)


def time(length):
    return np.arange(round(SR * length)) / SR


def noise(t):
    return rng.standard_normal(len(t))


def wave(hz, t, offset=0):
    return np.sin(TAU * hz * t + offset)


def sweep(t, hz, end, decay):
    # Integrate a falling exponential to keep phase continuous through the bend.
    return wave(end, t, TAU * (hz - end) * decay * (1 - np.exp(-t / decay)))


def env(t, decay, attack=.001):
    return np.minimum(1, t / attack) * np.exp(-t / decay)


def band(x, low, high):
    sos = signal.butter(2, [low, high], btype="bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def peak(x):
    return x / np.max(np.abs(x))


def loop(x, overlap=.08):
    n = round(SR * overlap)
    weight = np.linspace(0, 1, n)
    y = x[:-n].copy()
    y[:n] = y[:n] * weight + x[-n:] * (1 - weight)
    return y


def put(dest, seconds, x):
    start = round(seconds * SR)
    dest[start:start+len(x)] += x[:len(dest)-start]


def write(directory, name, data, level=.82):
    if data.ndim == 1:
        data = band(data, 24, 16200)
        if name in LOOPS:
            data = loop(data, LOOPS[name])
        else:
            data[-440:] *= np.linspace(1, 0, 440)
    pcm = np.round(peak(data) * level * 32767).astype("<i2")
    if data.ndim == 1:
        wavfile.write(directory / (name + ".wav"), SR, pcm)
    else:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ac", "2",
                        "-ar", str(SR), "-i", "-", "-codec:a", "libvorbis", "-q:a", "5",
                        "-fflags", "+bitexact", str(directory / (name + ".ogg"))],
                       input=pcm.tobytes(), check=True)
    print(name, round(len(pcm) / SR, 3), "sec")


# Crossfades align to an integer number of four-stroke firing cycles on every engine.
LOOPS = {"engine_idle": .25, "engine_low": .25, "engine_high": .25,
         "tire_squeal": .2, "tire_gravel": .2, "boost_hold": .2, "road": .2,
         "scrape": .2, "wind_loop": .5, "rain_roof": .4}


def engine(rpm, load):
    """Two uneven exhaust banks. Air, crank and pipe modes live in separate bands."""
    t = time(2.25)
    crank = rpm / 60
    y = np.zeros_like(t)
    # Pressure pulses alternate along the manifolds, delayed by different runner lengths.
    pattern = [1, .57, .82, .44, .96, .69, .49, .83]
    jitter = [0, .03, -.04, .02, -.01, .05, -.03, .01]
    k = time(.085)
    for n in range(int(t[-1] * crank * 4)):
        offset = (n + jitter[n % 8] + rng.normal(0, .017)) / (4 * crank)
        left = n % 8 in (0, 3, 5, 6)
        pipe = (103 if left else 131) + crank * .74
        stroke = sweep(k, 2.8 * pipe, pipe, .003) * env(k, .013, .0004)
        stroke += .43 * wave(2.2 * pipe, k) * env(k, .007)
        stroke += (.29 + load) * band(noise(k), 720, 5800) * env(k, .002, .0002)
        put(y, .001 + offset + .0006 * left, stroke * pattern[n % 8] * rng.uniform(.9, 1.1))
    y += .54 * band(y, 65, 218) + band(y, 440, 590) * .35
    intake = band(noise(t), 150, 1050 + 2600 * load) * (.26 + .74 * load)
    intake *= 1 + .37 * wave(2 * crank, t)
    y = np.tanh(y * (1.25 + load)) + intake * .4
    y += .12 * wave(crank * 2, t, .18 * wave(6, t)) + .065 * wave(7 * crank, t)
    return y


def scatter(t, count, low, high, start=0.0):
    x = np.zeros_like(t)
    for pos in rng.uniform(start, t[-1], count):
        k = time(rng.uniform(.003, .017))
        put(x, pos, noise(k) * env(k, .002, .0003) * rng.uniform(.2, 1))
    return band(x, low, high)


def surfaces(out):
    t = time(2.2)
    n = noise(t)
    # Front and back tyres break traction at slightly different frequencies.
    f = 770 + 72 * wave(3, t) + 15 * wave(8, t) + 260 * band(n, 4, 19)
    phase = TAU * np.cumsum(f) / SR
    rubber = .16 * np.sin(phase) + .08 * np.sin(1.36 * phase)
    grit = band(n, 440, 3700) * .56 + band(n, 620, 980)
    write(out, "tire_squeal", (rubber + grit) * (.77 + .13 * wave(13, t)), .71)
    write(out, "tire_gravel", scatter(t, 2800, 180, 6200) + 1.4 * band(n, 55, 430))
    write(out, "road", band(n, 45, 450) * 1.8 + .26 * band(n, 500, 3100)
          + scatter(t, 350, 940, 5200) * .14)
    metal = sum(band(n, f, f + 63) for f in [521, 823, 1241, 2422, 3710])
    write(out, "scrape", metal + scatter(t, 215, 1130, 5400) * .72)
    write(out, "boost_hold", band(n, 48, 980) * 1.4 + band(n, 580, 4100) * .64
          + .014 * wave(1517, t, 1.1 * wave(3, t)) + .05 * wave(122, t))
    t = time(6.5)
    gust = .77 + .17 * wave(.33, t) + .08 * wave(.83, t)
    write(out, "wind_loop", (band(noise(t), 67, 450) + .25 * band(noise(t), 860, 1810)) * gust)
    t = time(4.4)
    roof = np.zeros_like(t)
    k = time(.032)
    for p in rng.uniform(0, t[-1], 480):
        hz = rng.uniform(435, 2650)
        tap = wave(hz, k) * env(k, .003, .0003) + .52 * wave(hz * .58, k) * env(k, .01)
        put(roof, p, tap * rng.uniform(.04, .54))
    write(out, "rain_roof", roof + .17 * band(noise(t), 690, 7200)
          + scatter(t, 2700, 1260, 8100) * .25)


def blast(duration, pitch=1.0):
    t = time(duration)
    n = noise(t)
    whack = sweep(t, 182, 42 * pitch, .042) * env(t, .22)
    crack = band(n, 2400, 13000) * env(t, .012, .0002)
    sparks = scatter(t, int(duration * 78), 1550, 6200, .073) * env(t, .52, .08)
    body = band(n, 170, 960) * env(t, .21) + band(n, 28, 122) * env(t, .65, .022) * 2.46
    return np.tanh(1.19 * whack + 1.5 * crack + 2.6 * body + .8 * sparks)


def echo(x):
    y = x.copy()
    for offset, amp in [(.061, .17), (.142, .098), (.285, .044)]:
        put(y, offset, band(x, 160, 3700) * amp)
    return y


def transients(out):
    for name, length, pitch in [("explosion", 2.8, 1), ("explosion_small", 1.52, 1.36)]:
        write(out, name, echo(blast(length, pitch)), .91)
    t = time(.39)
    mech = band(noise(t), 1820, 6300) * (env(t, .006) + env(abs(t - .076), .005))
    kick = sweep(t, 301, 78, .012) * env(t, .057)
    write(out, "mg_shot", echo(np.tanh(kick * 1.36 + mech * .94
          + band(noise(t), 285, 2200) * env(t, .031) * 2.75)), .88)
    write(out, "bullet_hit", band(noise(t), 1550, 9000) * env(t, .019, .00025)
          + .26 * sweep(t, 3800, 1850, .043) * env(t, .049), .74)
    t = time(1.4)
    pressure = sweep(t, 227, 64, .028) * env(t, .19)
    air = band(noise(t), 60, 940) * env(t, .35, .04)
    trail = band(noise(t), 1420, 8300) * env(t, .18, .02)
    write(out, "rocket_launch", echo(np.tanh(.65 * blast(1.4, 1.18)
          + pressure + 2.8 * air + .92 * trail + .052 * sweep(t, 1660, 260, .29) * env(t, .3, .1))))
    t = time(.52)
    woosh = band(noise(t), 173, 5400) * env(t, .116, .009)
    write(out, "boost", sweep(t, 108, 44, .026) * env(t, .117)
          + woosh + sweep(t, 374, 1660, .13) * env(t, .094, .048) * .17)
    write(out, "gear", .45 * woosh + band(noise(t), 251, 1190) * env(t, .024)
          + .59 * sweep(t, 159, 70, .018) * env(t, .053)
          + .18 * sweep(t, 2140, 1020, .062) * env(t, .07, .037))
    t = time(.93)
    body = sum(wave(hz, t) * env(t, tau) for hz, tau in
               [(128, .065), (305, .17), (728, .09), (1257, .08), (2771, .061)])
    crunch = band(noise(t), 250, 2870) * env(t, .085)
    write(out, "impact_metal", echo(np.tanh(.28 * body + 2.4 * crunch
          + .6 * sweep(t, 236, 66, .021) * env(t, .14) + .72 * scatter(t, 52, 1500, 8300) * env(t, .22))))
    spring = sweep(t, 172, 50, .033) * env(t, .09)
    put(spring, .067, .53 * sweep(t, 201, 77, .018) * env(t, .11))
    write(out, "landing", np.tanh(spring + crunch + .08 * body + .26 * scatter(t, 29, 410, 4200) * env(t, .21)))
    t = time(3.85)
    roll = np.zeros_like(t)
    for j in [0, .22, .61, 1.3]:
        put(roll, j, band(blast(2.55), 28, 530 / (j + .57)) * (.88 - .46 * j))
    write(out, "thunder", roll)
    t = time(1.15)
    warn = sum(wave(f, t) * env(t, .24, .024) for f in [233, 349, 468])
    put(warn, .245, .74 * warn.copy())
    write(out, "warning", echo(warn))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, default=Path("assets/audio"), nargs="?")
    parser.add_argument("--skip-music", action="store_true")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for name, rpm, load in [("idle", 960, .15), ("low", 2400, .54), ("high", 4800, 1)]:
        write(args.out, "engine_" + name, engine(rpm, load), .71)
    surfaces(args.out)
    transients(args.out)
    if not args.skip_music:
        from dust_crown_score import compose
        compose(args.out, write)
