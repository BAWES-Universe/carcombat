"""Rack, Heat, driver and status instruments for Junkyard Heat. Original CC0 synthesis.

    python3 tools/audio/gen_pickup_audio.py assets/audio

All times in seconds. The score's D, Eb, F#, G, A, Bb, C pitch collection
carries over to the dashboard. Only the controls and rewards are in tune.
World effects use inharmonic resonances and broadband transients instead.
"""
import argparse
from pathlib import Path

import numpy as np

from gen_audio import band, echo, env, put, sweep, time, wave, write

rng = np.random.default_rng(196510)
D = 293.665


def grit(t, lo, hi):
    return band(rng.standard_normal(len(t)), lo, hi)


def chips(t, count, span, low, high, metal=False):
    """Scattering fragments. Larger pieces fall first, with distinct ringing modes."""
    y = np.zeros_like(t)
    for at in span * np.sort(rng.random(count)) ** 1.6:
        k = time(.142)
        f = rng.uniform(low, high)
        ring = wave(f, k) + .58 * wave(f * 1.59, k) + .42 * wave(f * 2.143, k)
        tick = ring * env(k, rng.uniform(.007, .049) if metal else .006, .0002)
        tick += grit(k, 2430, 9520) * env(k, .003, .0002)
        put(y, .022 + at, tick * rng.uniform(.2, .66) * (1.0 - .85 * at / span))
    return y


def string(t, hz, decay):
    # Two closely spaced courses under one plectrum.
    phase = t - .00017 * np.exp(-t * 93) + .000022 * wave(5.4, t)
    pair = sum(wave(hz * ratio, phase) + .31 * wave(hz * 2 * ratio, phase)
               + .28 * wave(hz * 3 * ratio, phase) for ratio in (.998, 1.002))
    pick = grit(t, 1650, 6220) * env(t, .005, .0002)
    return pair * env(t, decay, .0016) * .49 + pick * .45


def phrase(t, notes, decay=.089):
    y = np.zeros_like(t)
    for at, semitone, gain in notes:
        put(y, at, string(t, D * 2 ** (semitone / 12), decay) * gain)
    return y


def thump(t, hz=68, decay=.065):
    return sweep(t, 4.6 * hz, hz, .017) * env(t, decay, .0005)


def dashboard(out):
    # One short shifter with a heavier latching sound and a unique resonant
    # plate per slot. Includes the menu switch as a separate, quieter click.
    t = time(.245)
    click = (grit(t, 1910, 6190) + .25 * wave(1260, t)) * env(t, .009, .00028)
    write(out, "cycle", click + .55 * thump(t, 339, .014), .58)
    for name, note in zip(["power", "homing", "freeze", "napalm", "mines", "special"],
                          [-5, 7, 12, 1, 0, 16]):
        detent = .71 * click + .4 * thump(t, 335, .008)
        catch = thump(t, 133, .038) + grit(t, 410, 3770) * env(t, .018)
        put(detent, .031, catch)
        body = phrase(t, [(.024, note, .77), (.041, note + 12, .34)], .053)
        write(out, "rack_" + name, np.tanh(detent + body), .86)
    hit = .83 * thump(t, 551, .014) + grit(t, 870, 5150) * env(t, .008)
    put(hit, .013, wave(1459, t) * env(t, .022) * .41)
    write(out, "confirm", hit, .77)
    write(out, "heat_tick", phrase(t, [(0, 12, 1), (.027, 19, .47)], .045) + .29 * click)
    t = time(.89)
    ramp = sweep(t, 211, 925, .091) * env(t, .094, .007)
    latch = grit(t, 1300, 6700) * env(t, .02) + .74 * thump(t)
    for name, notes in [
        ("pickup", [(0, 7, 1), (.043, 12, .93), (.097, 19, .66)]),
        ("pickup_power", [(0, -5, 1), (.056, 0, .85), (.112, 7, .91), (.19, 16, .67)]),
        ("heat_pickup", [(0, 0, .94), (.035, 1, .77), (.082, 4, .88), (.135, 12, .81)]),
        ("armed", [(0, 12, .67), (.058, 16, .63), (.127, 19, .99), (.135, 7, .75)]),
    ]:
        y = phrase(t, notes, .125) + latch
        if name == "heat_pickup":
            y += .25 * ramp + 1.13 * grit(t, 234, 1970) * env(t, .078, .04)
        write(out, name, echo(np.tanh(y)), .81)


def frost(out):
    t = time(.71)
    shiver = sweep(t, 173, 1810, .21) * env(t, .103)
    jet = grit(t, 2450, 9890) * env(t, .122, .012)
    filament = sum(wave(f, t, .42 * wave(25, t)) for f in (697, 1119, 1834))
    write(out, "freeze_fire", echo(np.tanh(thump(t, 112) + .66 * shiver + .62 * jet
          + .17 * filament * env(t, .175, .038))))
    t = time(1.46)
    fissure = grit(t, 1210, 7400) * env(t, .034, .0002)
    glass = sum(wave(f, t) * env(t, tau, .012) for f, tau in (
        (483, .21), (1209, .28), (1938, .19), (2975, .15), (3889, .16)))
    ice = .53 * chips(t, 55, 1.2, 890, 4610, True)
    write(out, "freeze_hit", echo(np.tanh(1.43 * fissure + thump(t, 79, .09)
          + .18 * glass + ice + .26 * sweep(t, 1881, 210, .085) * env(t, .099))), .89)
    t = time(.72)
    breath = grit(t, 1180, 5590) * env(t, .14, .025)
    write(out, "thaw", np.tanh(.62 * chips(t, 30, .6, 680, 3310, True)
          + thump(t, 198, .034) + breath + .24 * sweep(t, 1231, 81, .124) * env(t, .121)))


def specials(out):
    t = time(1.55)
    rumble = 3.7 * grit(t, 52, 458) * env(t, .33, .026)
    rail = sweep(t, 122, 611, .095) * env(t, .32, .067)
    write(out, "power_launch", echo(np.tanh(1.12 * thump(t, 43, .219) + rumble
          + .19 * rail + .88 * grit(t, 1110, 8760) * env(t, .031))))
    t = time(.84)
    hunt = sum(sweep(t, 301, hz, .091) for hz in (1157, 1201)) * env(t, .18, .02)
    write(out, "homing_launch", echo(np.tanh(thump(t, 86, .114) + .18 * hunt
          + 1.98 * grit(t, 188, 2130) * env(t, .194) + grit(t, 1940, 8920) * env(t, .033))))
    write(out, "flyby", (grit(t, 490, 6130) + .31 * sweep(t, 1209, 155, .063))
          * env(t, .094, .014) + 1.17 * grit(t, 130, 680) * env(t, .132, .021))
    t = time(.68)
    clank = thump(t, 121, .06) + grit(t, 233, 3680) * env(t, .029)
    for at in [.149, .245]:
        put(clank, at, wave(1367, t) * env(t, .027, .002) * .51)
    write(out, "mine_drop", np.tanh(clank + .43 * chips(t, 7, .18, 233, 1180, True)))
    ignition = grit(t, 780, 4690) * env(t, .108, .0002)
    billow = sweep(t, 276, 84, .059) * env(t, .117, .019)
    launch = thump(t, 61, .092) + 1.54 * ignition + .62 * billow
    put(launch, .041, .55 * thump(t, 119, .111) + .45 * ignition)
    write(out, "napalm_launch", echo(np.tanh(1.27 * launch)), .9)
    t = time(2.42)
    flame = 4.1 * grit(t, 46, 690) * env(t, .31, .015)
    hiss = 1.28 * grit(t, 472, 4820) * env(t, .34) * (.79 + .21 * wave(12, t))
    eruption = 1.36 * thump(t, 49, .137) + flame + hiss
    # A delayed roll under the initial impact, followed by spitting drops.
    put(eruption, .138, .58 * flame + .73 * thump(t, 64, .215))
    put(eruption, .284, .49 * np.flip(flame[:6600]) * np.minimum(1, t[:6600] / .028))
    write(out, "napalm", echo(np.tanh(eruption + .61 * chips(t, 131, 2.28, 550, 3340))), .93)
    fire_loops(out)


def fire_loops(out):
    # Independent RNG keeps all six driver signatures bit-for-bit stable.
    fire = np.random.default_rng(96573)
    t = time(1.84)
    air = fire.standard_normal(len(t))
    flutter = .78 + .18 * wave(11.5, t, 1.7 * wave(2.2, t)) + .13 * wave(23, t)
    throat = 4.8 * band(air, 61, 402) + 1.35 * band(air, 430, 1560)
    spit = .48 * band(air, 1800, 6170) * (.7 + .3 * wave(34, t))
    write(out, "napalm_air", np.tanh((throat + spit) * flutter), .86)
    t = time(3.8)
    air = fire.standard_normal(len(t))
    crackle = np.zeros_like(t)
    k = time(.065)
    for at in fire.uniform(0, t[-1], 167):
        # Rare, deep pops sit among the high, short crackles.
        hz = fire.uniform(135, 2760)
        pop = sweep(k, hz * 2.38, hz, .002) * env(k, .007, .00018)
        pop += band(fire.standard_normal(len(k)), 1370, 8400) * env(k, .003)
        put(crackle, at, pop * fire.uniform(.18, 1.6) ** 2)
    heat = 2.9 * band(air, 80, 510) + .64 * band(air, 500, 2320)
    heat *= .65 + .22 * wave(1.35, t) + .25 * wave(3.16, t) + .12 * wave(9.3, t)
    write(out, "napalm_ground", np.tanh(heat + crackle), .87)


def signatures(out):
    t = time(1.43)
    # One family of tympanic knocks, a different response per driver.
    knock = thump(t, 58, .136) + .84 * grit(t, 411, 7710) * env(t, .023)
    spark = sweep(t, 2301, 289, .096) * env(t, .124) + .48 * grit(t, 693, 8330) * env(t, .151)
    sand = 3.18 * grit(t, 91, 771) * env(t, .34, .042)
    for name, body in [
        ("hero", spark + .65 * thump(t, 92, .281) + .53 * chips(t, 29, .75, 327, 1584, True)),
        ("desert", 1.49 * sand + .82 * thump(t, 40, .244) + .42 * chips(t, 101, 1.25, 471, 3125)),
        ("police", .66 * spark + .42 * chips(t, 42, .89, 1370, 4620, True)
         + .27 * wave(702, t, 8.2 * wave(6.4, t)) * env(t, .272)),
        ("toxic", .75 * sand + phrase(t, [(.04, 13, .71), (.16, 7, .61), (.3, 0, .82)], .124)
         + .35 * sweep(t, 1280, 92, .228) * env(t, .272)),
        ("raider", sand + .31 * sweep(t, 106, 1211, .24) * env(t, .251)
         + phrase(t, [(.061, -5, .87), (.14, 0, .91), (.24, 7, .85)], .143)),
        ("scrap", .43 * chips(t, 25, .44, 193, 944, True)
         + phrase(t, [(.055, 0, .92), (.102, 4, .82), (.156, 7, .91), (.216, 12, 1)], .16)),
    ]:
        write(out, "sig_" + name, echo(np.tanh(knock + body)), .86)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, default=Path("assets/audio"), nargs="?")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    dashboard(args.out)
    frost(args.out)
    specials(args.out)
    signatures(args.out)
