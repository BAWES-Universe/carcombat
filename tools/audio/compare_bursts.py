"""Render the three-era dry MG reference and measure narrow ringing in the tails.

Run from a checkout containing 322c748 and 768173c:
    python3 tools/audio/compare_bursts.py /tmp/three-eras.wav
"""
import argparse
from io import BytesIO
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
REVISIONS = ("322c748", "768173c", None)


def take(name, revision):
    path = Path("assets/audio") / (name + ".wav")
    data = (subprocess.check_output(["git", "show", revision + ":" + path.as_posix()])
            if revision else path.read_bytes())
    rate, samples = wavfile.read(BytesIO(data))
    if rate != SR or samples.ndim != 1 or samples.dtype != np.int16:
        raise ValueError(f"{path}: expected 44.1 kHz mono PCM16")
    return samples.astype(float) / 32768.0


def report(name, revision):
    # Leave out the impact itself. In the following decay, how much of
    # the 900–3600 Hz energy concentrates around a single ringing partial?
    tail = take(name, revision)[int(.013 * SR):int(.127 * SR)]
    freq, power = signal.periodogram(tail, SR, window="hann", nfft=8192)
    band = (freq > 900) & (freq < 3600)
    peak = freq[band][np.argmax(power[band])]
    percentage = 100 * power[np.abs(freq - peak) < 10].sum() / power[band].sum()
    print(f"{revision or 'working tree'} {name}: {peak:.0f} Hz ± 10 Hz, {percentage:.1f}%")


def compare(path):
    # For each era: ten clean shots, then ten with a strike 60 ms later,
    # then release. All files have the same gain. No runtime processing.
    mix = np.zeros(SR * 3 * len(REVISIONS))
    for segment, rev in enumerate(REVISIONS):
        report("bullet_hit", rev)
        report("confirm", rev)
        shots = [take("mg_shot" + suffix, rev) for suffix in ("", "_b", "_c")]
        hits = [take("bullet_hit" + suffix, rev) for suffix in ("", "_b", "_c")]
        for i in range(20):
            at = SR * segment * 3 + (SR // 10) * i
            shot = shots[i % 3]
            mix[at:at + len(shot)] += shot * .68
            if i >= 10:
                at += round(SR * .06)
                hit = hits[i % 3]
                mix[at:at + len(hit)] += hit * .35
    if np.max(np.abs(mix * .8)) > 1:
        raise ValueError("Comparison clips at the chosen playback gain")
    wavfile.write(path, SR, np.round(mix * 32767 * .8).astype("<i2"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    compare(parser.parse_args().out)
