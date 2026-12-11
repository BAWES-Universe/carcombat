"""Procedural cues for pickups and special weapons (#23). Same toolkit as gen_audio.py, own seed,
so regenerating these never changes the existing sounds.

    python3 -m venv /tmp/av && /tmp/av/bin/pip install numpy scipy
    /tmp/av/bin/python tools/audio/gen_pickup_audio.py assets/audio
"""
import os, sys
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(20261223)


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def lp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def norm(x, peak=0.85):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def save(name, x):
    x = np.clip(x, -1, 1)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16))
    print("wrote", name, "%.2fs" % (len(x) / SR))


def tone(f, sec, decay):
    t = t_axis(sec)
    return (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t)) * np.exp(-t * decay)


def arp(freqs, step, decay, tail=0.4):
    n = int(SR * (step * len(freqs) + tail))
    y = np.zeros(n)
    for i, f in enumerate(freqs):
        s = tone(f, tail + step, decay)
        o = int(SR * step * i)
        y[o:o + len(s)] += s[: n - o]
    return y


def pickup():
    # Bright rising triad + metallic clank: "got something".
    y = arp([660, 880, 1320], 0.055, 9.0)
    t = t_axis(len(y) / SR)
    clank = hp(rng.normal(0, 1, len(y)), 2500) * np.exp(-t * 50) * 0.4
    return norm(y + clank)


def pickup_power():
    # Big one: low thump + longer rising arpeggio with shimmer.
    y = arp([220, 330, 440, 660, 880], 0.07, 4.0, 0.7)
    t = t_axis(len(y) / SR)
    thump = np.sin(2 * np.pi * (80 * np.exp(-t * 6)) * t) * np.exp(-t * 7) * 1.5
    shimmer = bp(rng.normal(0, 1, len(y)), 5000, 11000) * np.exp(-t * 3) * 0.15
    return norm(y + thump + shimmer)


def cycle():
    t = t_axis(0.09)
    return norm(hp(rng.normal(0, 1, len(t)), 3000) * np.exp(-t * 90) + tone(1800, 0.09, 60) * 0.5, 0.6)


def power_launch():
    t = t_axis(1.8)
    n = len(t)
    noise = rng.normal(0, 1, n)
    roar = lp(noise, 700) * np.minimum(t / 0.05, 1) * np.exp(-t * 1.2) * 2.0
    whine = np.sin(2 * np.pi * np.cumsum(300 + 900 * np.minimum(t / 1.2, 1)) / SR) * np.exp(-t * 1.0) * 0.3
    boom = np.sin(2 * np.pi * (60 * np.exp(-t * 4)) * t) * np.exp(-t * 6) * 1.6
    return norm(roar + whine + boom)


def napalm_launch():
    t = t_axis(0.6)
    n = len(t)
    pop = np.sin(2 * np.pi * (180 * np.exp(-t * 12)) * t) * np.exp(-t * 20)
    hiss = bp(rng.normal(0, 1, n), 800, 4000) * np.exp(-t * 7) * 0.6
    return norm(pop + hiss)


def napalm():
    # Whoomph: low burst + crackling fire tail.
    t = t_axis(1.8)
    n = len(t)
    noise = rng.normal(0, 1, n)
    whoomph = lp(noise, 350) * np.minimum(t / 0.03, 1) * np.exp(-t * 3.0) * 2.5
    roar = bp(noise, 300, 2500) * np.exp(-t * 1.6) * 0.6
    crackle = np.zeros(n)
    for h in rng.integers(int(SR * 0.05), n - 400, 160):
        L = rng.integers(40, 300)
        crackle[h:h + L] += hp(rng.normal(0, 1, L + 32), 2000)[32:] * np.exp(-np.arange(L) / (L / 3))
    crackle *= np.exp(-t * 1.0) * 0.4
    return norm(whoomph + roar + crackle)


def mine_drop():
    t = t_axis(0.5)
    clunk = lp(rng.normal(0, 1, len(t)), 900) * np.exp(-t * 40) * 1.2
    beep = np.sin(2 * np.pi * 1700 * t) * ((t > 0.18) & (t < 0.26)) * 0.5
    beep += np.sin(2 * np.pi * 1700 * t) * ((t > 0.34) & (t < 0.42)) * 0.5
    return norm(clunk + beep, 0.75)


def freeze_fire():
    # Rising electric zap with a crystalline ring.
    t = t_axis(0.55)
    n = len(t)
    f = 400 + 2600 * (t / t[-1])
    zap = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.exp(-t * 5) * 0.25
    zap = bp(zap, 300, 8000)
    ring = sum(np.sin(2 * np.pi * fr * t) * np.exp(-t * 8) for fr in (2093, 3136, 4186)) * 0.25
    fizz = hp(rng.normal(0, 1, n), 5000) * np.exp(-t * 9) * 0.3
    return norm(zap + ring + fizz)


def freeze_hit():
    # Ice crack: sharp transient, glassy partials, crunchy tail.
    t = t_axis(1.0)
    n = len(t)
    crack = hp(rng.normal(0, 1, n), 3000) * np.exp(-t * 70) * 1.2
    glass = sum(np.sin(2 * np.pi * fr * t + rng.uniform(0, 6)) * np.exp(-t * d)
                for fr, d in ((1760, 5), (2637, 7), (3951, 9), (5274, 12))) * 0.3
    crunch = bp(rng.normal(0, 1, n), 1500, 6000) * np.exp(-t * 12) * 0.5
    return norm(crack + glass + crunch)


for name, fn in [("pickup", pickup), ("pickup_power", pickup_power), ("cycle", cycle),
                 ("power_launch", power_launch), ("napalm_launch", napalm_launch), ("napalm", napalm),
                 ("mine_drop", mine_drop), ("freeze_fire", freeze_fire), ("freeze_hit", freeze_hit)]:
    save(name, fn())
