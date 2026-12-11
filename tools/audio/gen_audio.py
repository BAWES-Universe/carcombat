"""Procedural sound + music generator for Junkyard Heat (no samples, no third-party audio).

    python3 -m venv /tmp/av && /tmp/av/bin/pip install numpy scipy
    /tmp/av/bin/python tools/audio/gen_audio.py assets/audio

Everything is synthesised from oscillators + filtered noise with a fixed seed, so the output is
reproducible and owned by the project (no licence strings attached). Music is written as WAV
and converted to OGG with ffmpeg when available.
"""
import os, sys, subprocess
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(20261211)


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


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def softclip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def save(name, x, stereo=False):
    x = np.clip(x, -1, 1)
    if stereo and x.ndim == 1:
        x = np.stack([x, x], 1)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16))
    print("wrote", name, "%.2fs" % (len(x) / SR))


def loopify(x, fade=0.05):
    """Crossfade the tail into the head so the loop point is seamless."""
    n = int(SR * fade)
    head, tail = x[:n].copy(), x[-n:].copy()
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


# ----------------------------------------------------------------------------- engine
def engine(base_rpm, load, sec=2.0):
    """V8 cross-plane burble: 4 firings per rev with uneven spacing + exhaust resonance."""
    fire_hz = base_rpm / 60.0 * 4.0
    # make the loop an integer number of firing cycles so pitch shifting stays seamless
    cycles = int(round(sec * fire_hz / 8)) * 8
    sec = cycles / fire_hz
    t = t_axis(sec)
    n = len(t)
    x = np.zeros(n)
    period = SR / fire_hz
    offsets = [0.0, 0.07, -0.05, 0.03, -0.06, 0.05, 0.02, -0.04]  # cross-plane lope
    amps = [1.0, 0.82, 0.93, 0.76, 1.0, 0.85, 0.9, 0.8]
    pulse_len = int(period * 0.9)
    k = np.arange(pulse_len) / SR
    for i in range(cycles):
        start = int((i + offsets[i % 8] * (1.6 - load)) * period) % n
        decay = 55 + 90 * load
        p = np.exp(-k * decay) * np.sin(2 * np.pi * (fire_hz * 0.5) * k) * amps[i % 8]
        p += 0.5 * np.exp(-k * decay * 2) * rng.normal(0, 1, pulse_len) * (0.2 + 0.4 * load)
        end = min(n, start + pulse_len)
        x[start:end] += p[: end - start]
        if start + pulse_len > n:
            x[: start + pulse_len - n] += p[end - start:]
    # exhaust pipe resonances
    y = lp(x, 900 + 2200 * load) * 1.0
    y += 0.6 * bp(x, 90, 260)
    y += 0.25 * load * bp(x, 1200, 3600)
    # intake / mechanical hiss
    y += (0.02 + 0.05 * load) * bp(rng.normal(0, 1, n), 2000, 7000)
    y = softclip(norm(y) * (1.2 + 1.8 * load), 1.5 + 1.5 * load)
    return norm(hp(y, 35), 0.8)

save("engine_idle", engine(1000, 0.15, 2.0))
save("engine_low", engine(2000, 0.35, 2.0))
save("engine_high", engine(2000, 1.0, 2.0))

# ----------------------------------------------------------------------------- tyres
def squeal(sec=3.0):
    t = t_axis(sec)
    n = len(t)
    noise = rng.normal(0, 1, n)
    # rubber stick-slip: a wobbling tonal band around 900-1400 Hz plus grit
    f = 1050 + 140 * np.sin(2 * np.pi * 3.0 * t) + 60 * np.sin(2 * np.pi * 7.3 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.4 * np.sin(2 * ph + 0.3) + 0.2 * np.sin(3.1 * ph)
    tone *= 0.6 + 0.4 * np.abs(lp(rng.normal(0, 1, n), 12))
    grit = bp(noise, 700, 4200) * 0.8
    y = tone * 0.5 + grit
    return loopify(norm(y, 0.7))
save("tire_squeal", squeal())

def gravel(sec=3.0):
    # Sand/gravel scrub under the tyres when sliding off-road.
    n = int(SR * sec)
    x = np.zeros(n)
    hits = rng.integers(0, n, 2600)
    for h in hits:
        L = rng.integers(40, 260)
        e = min(n, h + L)
        x[h:e] += rng.normal(0, 1, e - h) * np.exp(-np.arange(e - h) / (L / 4)) * rng.uniform(0.2, 1)
    y = bp(x, 300, 6000) + 0.5 * lp(rng.normal(0, 1, n), 400)
    return loopify(norm(y, 0.6))
save("tire_gravel", gravel())

# ----------------------------------------------------------------------------- weapons
def mg_shot():
    t = t_axis(0.22)
    n = len(t)
    crack = hp(rng.normal(0, 1, n), 1500) * np.exp(-t * 90)
    body = lp(rng.normal(0, 1, n), 1200) * np.exp(-t * 30)
    thump = np.sin(2 * np.pi * (140 * np.exp(-t * 18)) * t) * np.exp(-t * 28)
    mech = bp(rng.normal(0, 1, n), 3000, 8000) * np.exp(-((t - 0.05) ** 2) / 0.0001) * 0.3
    y = 0.9 * crack + 0.8 * body + 1.2 * thump + mech
    return norm(softclip(norm(y) * 2.5, 2.0), 0.85)
save("mg_shot", mg_shot())

def rocket_launch():
    t = t_axis(1.3)
    n = len(t)
    env = np.minimum(t / 0.02, 1.0) * np.exp(-t * 2.4)
    noise = rng.normal(0, 1, n)
    # swept band = Doppler-ish whoosh moving away
    y = np.zeros(n)
    blk = 512
    for i in range(0, n, blk):
        c = 2600 * np.exp(-t[i] * 1.6) + 300
        seg = noise[max(0, i - 2048): i + blk]
        y[i:i + blk] = bp(seg, c * 0.5, min(c * 1.6, 18000))[-len(y[i:i + blk]):]
    pop = np.sin(2 * np.pi * (90 * np.exp(-t * 10)) * t) * np.exp(-t * 18)
    hiss = hp(noise, 4000) * np.exp(-t * 6) * 0.3
    return norm(y * env * 1.2 + pop * 0.9 + hiss, 0.85)
save("rocket_launch", rocket_launch())

def explosion(sec=3.2, size=1.0):
    t = t_axis(sec)
    n = len(t)
    noise = rng.normal(0, 1, n)
    attack = np.minimum(t / 0.004, 1.0)
    boom = lp(noise, 180 * size + 60) * np.exp(-t * 1.6) * 3.0
    mid = bp(noise, 200, 2200) * np.exp(-t * 4.5)
    crack = hp(noise, 2500) * np.exp(-t * 25) * 0.8
    sub = np.sin(2 * np.pi * (55 * np.exp(-t * 2.0) + 28) * t) * np.exp(-t * 2.2) * 1.4
    # debris crackles in the tail
    deb = np.zeros(n)
    for h in rng.integers(int(SR * 0.15), int(SR * min(2.2, sec - 0.2)), 140):
        L = rng.integers(60, 500)
        e = min(n, h + L)
        deb[h:e] += bp(rng.normal(0, 1, e - h + 64), 1500, 7000)[64:][: e - h] * np.exp(-np.arange(e - h) / (L / 3))
    deb *= np.exp(-t * 1.2) * 0.5
    y = attack * (boom + mid + crack + sub) + deb
    y = softclip(norm(y) * 2.2, 2.2)
    return norm(y, 0.92)
save("explosion", explosion())
save("explosion_small", explosion(1.6, 0.4))

def impact_metal():
    t = t_axis(0.9)
    n = len(t)
    hit = rng.normal(0, 1, n) * np.exp(-t * 60)
    modes = [(212, 6), (537, 9), (893, 11), (1471, 14), (2237, 20), (3110, 26)]
    ring = sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * d) * rng.uniform(0.4, 1)
               for f, d in modes)
    thud = lp(rng.normal(0, 1, n), 300) * np.exp(-t * 20) * 2
    y = hp(hit, 400) * 0.8 + ring * 0.35 + thud
    return norm(softclip(norm(y) * 1.6, 1.4), 0.85)
save("impact_metal", impact_metal())

def bullet_hit():
    t = t_axis(0.25)
    n = len(t)
    tick = hp(rng.normal(0, 1, n), 2000) * np.exp(-t * 80)
    ping = np.sin(2 * np.pi * 2800 * t) * np.exp(-t * 35) * 0.4 + np.sin(2 * np.pi * 4100 * t) * np.exp(-t * 50) * 0.3
    return norm(tick + ping, 0.7)
save("bullet_hit", bullet_hit())

def boost():
    t = t_axis(1.6)
    n = len(t)
    noise = rng.normal(0, 1, n)
    env = np.minimum(t / 0.08, 1.0) * np.exp(-np.maximum(t - 0.9, 0) * 5)
    y = np.zeros(n)
    blk = 512
    for i in range(0, n, blk):
        c = 400 + 3000 * min(t[i] / 0.9, 1.0)
        seg = noise[max(0, i - 2048): i + blk]
        y[i:i + blk] = bp(seg, c * 0.6, c * 1.5)[-len(y[i:i + blk]):]
    whine = np.sin(2 * np.pi * np.cumsum(600 + 2400 * np.minimum(t / 1.0, 1)) / SR) * 0.15
    thump = np.sin(2 * np.pi * 70 * t) * np.exp(-t * 12) * 0.8
    return norm((y + whine) * env + thump, 0.85)
save("boost", boost())

def wind(sec=8.0):
    n = int(SR * sec)
    t = t_axis(sec)
    noise = rng.normal(0, 1, n)
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / sec * 2 + 1.0) * np.sin(2 * np.pi * t / sec * 3)
    y = lp(noise, 500) * gust + 0.15 * bp(noise, 1500, 4000) * gust ** 2
    return loopify(norm(y, 0.5), 0.5)
save("wind_loop", wind())

# ----------------------------------------------------------------------------- music
def music():
    """Dark desert-industrial loop, 100 BPM, D phrygian dominant (Middle-East flavour)."""
    bpm = 100.0
    beat = 60.0 / bpm
    bars = 16
    sec = bars * 4 * beat
    n = int(SR * sec)
    L = np.zeros(n); R = np.zeros(n)

    def place(buf, start_s, x, gain=1.0):
        s = int(start_s * SR)
        e = min(n, s + len(x))
        if s < n:
            buf[s:e] += x[: e - s] * gain

    def kick():
        t = t_axis(0.45)
        f = 48 + 110 * np.exp(-t * 28)
        return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7) + hp(rng.normal(0, 1, len(t)), 3000) * np.exp(-t * 200) * 0.3

    def snare():
        t = t_axis(0.35)
        return (bp(rng.normal(0, 1, len(t)), 900, 7000) * np.exp(-t * 14) * 0.8
                + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25) * 0.6)

    def hat(open_=False):
        t = t_axis(0.25 if open_ else 0.06)
        return hp(rng.normal(0, 1, len(t)), 7000) * np.exp(-t * (14 if open_ else 70)) * 0.35

    def darbuka():
        t = t_axis(0.18)
        return np.sin(2 * np.pi * (330 * np.exp(-t * 6)) * t) * np.exp(-t * 30) * 0.5

    D = 73.42  # D2
    # phrygian dominant on D: D Eb F# G A Bb C
    scale = [0, 1, 4, 5, 7, 8, 10]
    def note(deg, octv=0):
        o, d = divmod(deg, 7)
        return D * 2 ** ((scale[d] + 12 * (o + octv)) / 12.0)

    def saw(f, dur, cutoff, decay=3.0):
        t = t_axis(dur)
        ph = (f * t) % 1.0
        ph2 = (f * 1.006 * t) % 1.0
        x = (2 * ph - 1) + 0.7 * (2 * ph2 - 1)
        x = lp(x, cutoff, 2)
        env = np.minimum(t / 0.005, 1) * np.exp(-t * decay)
        return x * env

    K, S = kick(), snare()
    bass_pat = [0, 0, 7, 0, 1, 0, 5, 4]  # degrees per 8th
    lead = [7, 8, 7, 5, 4, 5, 4, 1, 0, 1, 4, 5, 4, 1, 0, -1]
    for bar in range(bars):
        b0 = bar * 4 * beat
        intro = bar < 2
        for q in range(4):
            tq = b0 + q * beat
            if not intro or q % 2 == 0:
                place(L, tq, K, 0.9); place(R, tq, K, 0.9)
            if q in (1, 3) and not intro:
                place(L, tq, S, 0.55); place(R, tq, S, 0.6)
            for e in range(2):
                hh = hat(open_=(e == 1 and q == 3)) * 0.55
                place(L, tq + e * beat / 2, hh, 0.5); place(R, tq + e * beat / 2 + 0.004, hh, 0.6)
            if bar >= 4 and q in (0, 2):
                db = darbuka()
                place(L, tq + beat * 0.75, db, 0.5); place(R, tq + beat * 0.25 + beat, db * 0.0, 0.0)
        # bass 8ths
        shift = [0, 0, 3, -1][(bar // 2) % 4]
        for e in range(8):
            f = note(bass_pat[e] + shift, 0)
            x = saw(f, beat / 2 * 0.95, 500 + 300 * (e % 2), 5.0)
            place(L, b0 + e * beat / 2, x, 0.45); place(R, b0 + e * beat / 2, x, 0.45)
        # pad (sustained fifth)
        tpad = t_axis(4 * beat)
        root = note(shift, 1)
        pad = sum(np.sin(2 * np.pi * root * m * tpad + m) for m in (1.0, 1.498, 2.003)) / 3
        pad *= np.minimum(tpad / 0.6, 1) * np.minimum((4 * beat - tpad) / 0.6, 1)
        place(L, b0, pad, 0.08); place(R, b0, pad * 0.9, 0.08)
        # lead line from bar 8: oud-ish plucked saw with vibrato
        if bar >= 8:
            for e in range(8):
                deg = lead[(bar % 2) * 8 + e]
                if (bar + e) % 5 == 4:
                    continue
                f = note(deg, 2)
                dur = beat / 2
                t = t_axis(dur * 1.5)
                vib = 1 + 0.006 * np.sin(2 * np.pi * 6 * t)
                ph = np.cumsum(f * vib) / SR
                x = lp((2 * (ph % 1) - 1) + 0.4 * np.sin(2 * np.pi * ph * 2), 2400) * np.exp(-t * 6) * np.minimum(t / 0.003, 1)
                place(L, b0 + e * dur, x, 0.16); place(R, b0 + e * dur + 0.012, x, 0.20)
    mix = np.stack([L, R], 1)
    # simple stereo delay for space
    d = int(SR * beat * 0.75)
    wet = np.zeros_like(mix)
    wet[d:, 0] = mix[:-d, 1] * 0.22
    wet[d:, 1] = mix[:-d, 0] * 0.22
    mix = mix + wet
    mix = np.tanh(mix / (np.max(np.abs(mix)) + 1e-9) * 1.6) * 0.85
    return mix

m = music()
save("music_loop", m)
try:
    src = os.path.join(OUT, "music_loop.wav")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", src, "-c:a", "libvorbis", "-q:a", "5",
                    os.path.join(OUT, "music_loop.ogg")], check=True)
    os.remove(src)
    print("wrote music_loop.ogg")
except Exception as e:
    print("ffmpeg unavailable, kept WAV:", e)
