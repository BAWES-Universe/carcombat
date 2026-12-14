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
         "scrape": .2, "wind_loop": .5, "rain_roof": .4,
         "napalm_air": .24, "napalm_ground": .4}


def texture(t, low, high):
    """Unit RMS before envelopes so a narrow rumble survives a broadband snap."""
    x = band(noise(t), low, high)
    return x / np.sqrt(np.mean(x*x))


def engine(rpm, load):
    """Two uneven banks, pressure pulses and a breathing intake.

    A cylinder fires every quarter turn. Each collector receives different
    gaps, including double pulses. Shape the exhaust *after* collecting each
    bank, so a pair really does compress the next return in its pipe.
    """
    t = time(2.25)
    crank = rpm / 60
    banks = [np.zeros_like(t), np.zeros_like(t)]
    pattern = (0, 1, 0, 0, 1, 0, 1, 1)
    runners = np.array([.3, .65, .48, .2, .52, .68, .24, .33]) / 420
    strength = [1, .59, .91, .88, .65, .97, .78, .73]
    k = time(.044)
    for n in range(int(t[-1] * crank * 4)):
        index = n % 8
        b = pattern[index]
        offset = (n + rng.normal(0, .011)) / (4 * crank) + runners[index]
        # Blowdown, negative return and short turbulent wake.
        width = (.0042 - load * .002) * rng.uniform(.9, 1.1)
        pulse = (1. - k/width) * env(k, width, .00026)
        pulse += (.025 + .09 * load) * noise(k) * env(k, width * 1.2, .00028)
        put(banks[b], offset, pulse * strength[index] * rng.uniform(.85, 1.1))
    exhaust = np.zeros_like(t)
    for b, x in enumerate(banks):
        x += band(x, 74 + 28*b, 162 + 30*b) * 1.35 + band(x, 248, 460) * .29
        exhaust += np.tanh(x * (1.92 + .41 * load))
    air = texture(t, 207, 810 + load * 1500)
    air *= .076 + .042 * load + .041 * wave(2 * crank, t, wave(3, t))
    # Second order and crank carry the note through small speakers and
    # changing sample rates. Leave room for the road and projectile hiss.
    phase = .105 * wave(2, t) + .067 * wave(5, t)
    y = band(exhaust, 37, 1260 + load * 1760)
    y += .27 * wave(2 * crank, t, phase) + .24 * wave(crank, t, phase)
    y += .13 * wave(6 * crank, t, phase * 3.0)
    return band(np.tanh(y * 1.52 + air), 31, 2420 + 880 * load)


def scatter(t, count, low, high, start=0.0):
    x = np.zeros_like(t)
    for pos in rng.uniform(start, t[-1], count):
        k = time(rng.uniform(.003, .017))
        put(x, pos, noise(k) * env(k, .002, .0003) * rng.uniform(.2, 1))
    return band(x, low, high)


def surfaces(out):
    t = time(2.2)
    # A pair of tyres judder independently as the contact patches slide.
    rubber = np.zeros_like(t)
    for f, rate in [(644, 4.2), (773, 3.53)]:
        pitch = f + 56 * wave(rate, t) + 25 * texture(t, 6, 32)
        phase = TAU * np.cumsum(pitch) / SR
        rubber += (.14 * np.sin(phase) + .05 * np.sin(phase * 2)) * (1 + .25 * wave(12, t))
    grit = texture(t, 302, 2370) * .18 + texture(t, 500, 940) * .14
    write(out, "tire_squeal", np.tanh(rubber + grit), .72)
    stones = scatter(t, 1530, 440, 4900)
    dirt = texture(t, 65, 530) * .32 + texture(t, 590, 2760) * .12
    write(out, "tire_gravel", np.tanh(dirt + .73 * stones))
    roll = texture(t, 45, 340) * .32 + .084 * texture(t, 500, 3300)
    write(out, "road", np.tanh(roll + scatter(t, 350, 940, 5200) * .19), .71)
    # Dragging bodywork: broad torn edges instead of sustained metal tones.
    drag = .34 * texture(t, 160, 860) + .17 * texture(t, 1090, 3890)
    drag *= .82 + .19 * texture(t, 3, 43)
    write(out, "scrape", np.tanh(drag + scatter(t, 215, 1130, 6700) * .41), .75)
    jet = texture(t, 55, 480) * .38 + texture(t, 689, 3790) * .14
    jet *= .93 + .16 * wave(16, t, .6 * wave(3, t)) + .08 * wave(31, t)
    write(out, "boost_hold", np.tanh(jet + .123 * wave(94, t) + .046 * wave(734, t)), .76)
    t = time(6.5)
    gust = .77 + .17 * wave(.33, t) + .08 * wave(.83, t)
    write(out, "wind_loop", (texture(t, 72, 420) + .36 * texture(t, 420, 2140)) * gust)
    for terrain in ("wafra", "jal"):
        frontier_wind(out, terrain)
    t = time(4.4)
    rain = texture(t, 680, 6260) * .21 + texture(t, 120, 670) * .19
    write(out, "rain_roof", np.tanh(rain + scatter(t, 5300, 440, 7200) * .45), .81)


def frontier_wind(out, terrain):
    """One wide stereo bed replaces (never stacks with) the mono wind loop."""
    t = time(18.5)
    gust = .72 + .16 * wave(.187, t) + .085 * wave(.61, t)
    air = .36 * texture(t, 58, 530) * gust
    sides = []
    for phase in (0, 1.3):
        wash = texture(t, 178, 1420) * .11 * gust
        if terrain == "wafra":
            leaves = texture(t, 720, 4700) * .071 + .135 * scatter(t, 4200, 460, 4340)
            wash += leaves * (.82 + .41 * wave(.3, t, phase) + .14 * wave(5, t, phase))
        else:
            # Wind blowing over a ledge and distant rolling surf.
            wavelets = (.55 + .42 * wave(.19, t, phase + .45 * wave(.23, t))) ** 2
            wash += texture(t, 198, 283) * .092 * gust
            wash += (.159 * texture(t, 95, 379) + .087 * texture(t, 770, 4010)) * wavelets
        sides.append(loop(np.tanh(wash + air), .5))
    write(out, terrain + "_wind", np.column_stack(sides), .8)


def echo(x):
    y = x.copy()
    for offset, amp in [(.061, .17), (.142, .098), (.285, .044)]:
        put(y, offset, band(x, 160, 3700) * amp)
    return y


def outside(x, size=1.0):
    """Irregular early returns, then diffuse dark decay. Baked, no runtime DSP."""
    t = time(.39 * size)
    tail = texture(t, 191, 2400) * env(t, .082 * size, .042 * size)
    tail *= .22 / np.linalg.norm(tail)
    wet = signal.fftconvolve(x, tail)[:len(x)]
    wall = band(x, 195, 3780)
    put(wet, .022 * size, wall * .21)
    put(wet, .057 * size, wall * .13)
    return x + wet


def shell(length, pitch):
    """A short pressure front, secondary rupture, debris and distant low return."""
    t = time(length)
    slap = texture(t, 1060, 11500) * env(t, .014, .00025)
    punch = sweep(t, 196 * pitch, 49 * pitch, .036) * env(t, .18)
    rubble = texture(t, 117, 897) * env(t, .208 / pitch)
    low = texture(t, 39, 127 * pitch) * env(t, .59 / pitch, .052)
    distant = texture(t, 135, 450) * env(t, .36 / pitch, .14)
    y = slap + 1.29 * punch + .85 * rubble + .91 * low + .35 * distant
    put(y, .13 / pitch, .69 * sweep(t, 141, 38 * pitch, .06) * env(t, .25, .007))
    put(y, .17 / pitch, .35 * texture(t, 554, 3780) * env(t, .15, .004))
    # Fragment returns are transients with varying bandwidths. No metallic chime.
    for at in rng.uniform(.117, .8 * length, 33):
        k = time(.149)
        f = rng.uniform(206, 1570)
        shard = texture(k, f, f * rng.uniform(1.6, 4.8)) * env(k, rng.uniform(.005, .026))
        put(y, at, shard * rng.uniform(.07, .24) * (1 - at / length))
    return outside(np.tanh(1.04 * y), 1.36)


def rapid(out, suffix, ratio):
    """Weight and timing from the original short bark, with a dry, wide snap.
    A slight low-mid reflection reaches the listener before the next shot.
    """
    t = time(.39)
    body = sweep(t, 301 * ratio, 87 * ratio, .012) * env(t, .049, .00043)
    bark = texture(t, 276, 2120) * env(t, .028)
    snap = texture(t, 1640, 9800) * env(t, .0071, .00014)
    slam = 1.49 * body + .82 * bark + .98 * snap
    put(slam, .006 / ratio, .53 * texture(t, 127, 549) * env(t, .031))
    put(slam, .045 * ratio, .17 * texture(t, 740, 4200) * env(t, .009))
    write(out, "mg_shot" + suffix, outside(np.tanh(slam), .61), .91)
    # Dented panel, tiny spray of grit. The driver's confirm owns the high tick.
    hit = .77 * sweep(t, 379 * ratio, 114, .006) * env(t, .036)
    hit += texture(t, 410, 1430) * env(t, .014)
    hit += .73 * texture(t, 1660, 7910) * env(t, .009, .00018)
    put(hit, .027, .21 * texture(t, 710, 3670) * env(t, .014))
    write(out, "bullet_hit" + suffix, outside(np.tanh(hit), .54), .8)
    if not suffix:
        grit = texture(t, 710, 4400) * env(t, .01, .00017)
        for delay, gain in [(.014, .45), (.039, .29), (.074, .17)]:
            put(grit, delay, gain * snap)
        write(out, "ground_hit", np.tanh(grit + .42 * body + .47 * bark), .77)


def transients(out):
    for name, length, pitch in [("explosion", 2.8, 1), ("explosion_small", 1.52, 1.36)]:
        write(out, name, shell(length, pitch), .91)
    for suffix, ratio in [("", 1.), ("_b", .946), ("_c", 1.058)]:
        rapid(out, suffix, ratio)
    t = time(1.4)
    pressure = sweep(t, 247, 67, .023) * env(t, .148)
    crack = texture(t, 1270, 8900) * env(t, .021, .0003)
    jet = texture(t, 103, 876) * env(t, .29, .036)
    trail = texture(t, 880, 5070) * env(t, .19, .034)
    y = pressure + .83 * crack + .76 * jet + .45 * trail
    put(y, .063, .58 * sweep(t, 184, 51, .033) * env(t, .173, .012))
    write(out, "rocket_launch", outside(np.tanh(y * 1.29)), .93)
    t = time(.63)
    woosh = texture(t, 173, 4560) * env(t, .125, .013)
    fuel = sweep(t, 111, 51, .026) * env(t, .137)
    turbine = sweep(t, 154, 734, .129) * env(t, .142, .029)
    write(out, "boost", outside(np.tanh(fuel + .63 * woosh + .19 * turbine
          + .47 * sweep(t, 409, 99, .038) * env(t, .057))), .83)
    flutter = .65 + .34 * sweep(t, 25, 6, .112)
    hiss = band(woosh, 736, 4630) * flutter
    write(out, "boost_release", np.tanh(hiss + .47 * sweep(t, 292, 70, .044) * env(t, .053)), .72)
    # Compression release, then a single restrained exhaust bark as drive returns.
    shift = texture(t, 169, 1400) * env(t, .046, .013) * .39
    put(shift, .064, .71 * sweep(t, 178, 70, .014) * env(t, .051)
        + .31 * texture(t, 183, 2160) * env(t, .023))
    write(out, "gear", np.tanh(shift), .73)
    t = time(.93)
    crunch = texture(t, 197, 1630) * env(t, .077)
    dent = sweep(t, 192, 61, .021) * env(t, .116)
    impact = .85 * crunch + 1.19 * dent + .69 * texture(t, 1618, 6600) * env(t, .027)
    put(impact, .046, .58 * texture(t, 201, 1109) * env(t, .077))
    put(impact, .107, .46 * sweep(t, 122, 47, .033) * env(t, .099))
    write(out, "impact_metal", outside(np.tanh(impact + .58 * scatter(t, 86, 748, 5500) * env(t, .25))), .9)
    spring = sweep(t, 162, 61, .021) * env(t, .101)
    put(spring, .076, .53 * sweep(t, 201, 77, .018) * env(t, .093))
    write(out, "landing", np.tanh(spring + .38 * crunch + .32 * scatter(t, 32, 410, 4190) * env(t, .21)))
    t = time(3.85)
    roll = np.zeros_like(t)
    k = time(2.55)
    for j in [0, .22, .61, 1.3]:
        put(roll, j, texture(k, 32, 550 / (j + .79)) * (.93 - .46 * j) * env(k, .54, .017))
    write(out, "thunder", np.tanh(roll))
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
