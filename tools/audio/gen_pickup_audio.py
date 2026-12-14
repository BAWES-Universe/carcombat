"""Rack, Heat, driver and status instruments for Junkyard Heat. Original CC0 synthesis.

    python3 tools/audio/gen_pickup_audio.py assets/audio

All times in seconds. The score's D, Eb, F#, G, A, Bb, C pitch collection
carries over to the dashboard. Only the controls and rewards are in tune.
World effects use inharmonic resonances and broadband transients instead.
"""
import argparse
from pathlib import Path

import numpy as np

from gen_audio import band, echo, env, outside, put, sweep, texture, time, wave, write
from dust_crown_score import clap, drum, lute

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
    # One damped, two-part tick. A sustained burst must never play a
    # resonant chime on top of every distant bullet hit.
    hit = .51 * thump(t, 374, .009) + grit(t, 1240, 6310) * env(t, .006, .00023)
    put(hit, .014, texture(t, 650, 2210) * env(t, .006, .0003) * .49)
    write(out, "confirm", np.tanh(hit), .71)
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


def rewards(out):
    # A Hijaz-coloured response using the double courses, palm claps and
    # drum from After the Ferry. Cadence on D after the rising pickup.
    t = time(1.28)
    seal = thump(t, 69, .095) + .23 * texture(t, 360, 3090) * env(t, .019)
    put(seal, .015, .5 * drum(False))
    put(seal, .215, .75 * drum(True))
    put(seal, .2, .53 * clap())
    for at, degree, strength in [(.012, 7, .73), (.079, 8, .62), (.143, 9, .89),
                                 (.223, 11, .97), (.244, 14, .86), (.275, 7, .71)]:
        put(seal, at, strength * lute(degree, .98))
    write(out, "signature_ready", echo(np.tanh(seal * 1.08)), .83)
    t = time(.31)
    hiss = texture(t, 820, 5070) * env(t, .066, .002)
    ember = texture(t, 128, 612) * env(t, .078, .012)
    write(out, "burn_taken", np.tanh(thump(t, 71, .065) + .55 * hiss + .63 * ember))
    write(out, "burn_dealt", np.tanh(.35 * hiss + .84 * string(t, D * 2, .042)), .73)


def frost(out):
    t = time(.71)
    shiver = sweep(t, 173, 1810, .21) * env(t, .103)
    jet = texture(t, 1900, 9400) * env(t, .129, .016)
    ice = texture(t, 223, 1430) * env(t, .087)
    write(out, "freeze_fire", outside(np.tanh(thump(t, 112) + .43 * shiver + .37 * jet + .63 * ice)))
    t = time(1.46)
    fissure = texture(t, 1210, 7400) * env(t, .037, .0002)
    glass = sum(wave(f, t, .27 * wave(17, t)) * env(t, tau, .012) for f, tau in (
        (483, .117), (1209, .153), (1938, .132), (2975, .092), (3889, .126)))
    chips_out = .31 * chips(t, 75, 1.2, 930, 4720)
    write(out, "freeze_hit", outside(np.tanh(.83 * fissure + thump(t, 79, .103)
          + .091 * glass + chips_out + .27 * sweep(t, 1881, 210, .085) * env(t, .099))), .89)
    t = time(.72)
    breath = texture(t, 870, 4250) * env(t, .14, .025)
    write(out, "thaw", np.tanh(.49 * chips(t, 30, .6, 680, 3310)
          + thump(t, 198, .034) + .48 * breath + .16 * sweep(t, 1231, 81, .124) * env(t, .121)))


def specials(out):
    t = time(1.55)
    rumble = texture(t, 52, 458) * env(t, .29, .026)
    ramjet = texture(t, 660, 5770) * env(t, .149, .038)
    release = texture(t, 1110, 7720) * env(t, .021, .0004)
    power = 1.23 * thump(t, 53, .191) + .79 * rumble + .33 * ramjet + .73 * release
    put(power, .052, .64 * sweep(t, 321, 74, .027) * env(t, .118))
    write(out, "power_launch", outside(np.tanh(power)), .89)
    t = time(.84)
    hunt = sweep(t, 301, 1157, .091) * env(t, .127, .02)
    blast = texture(t, 179, 1970) * env(t, .151) + .61 * texture(t, 1290, 6730) * env(t, .035)
    launch = thump(t, 86, .115) + .23 * hunt + .76 * blast
    put(launch, .095, .47 * blast)
    write(out, "homing_launch", outside(np.tanh(launch)), .89)
    wind = texture(t, 390, 5800) * env(t, .087, .028)
    pass_by = sweep(t, 1211, 150, .067) * env(t, .109, .026)
    write(out, "flyby", np.tanh(.64 * wind + .28 * pass_by + .64 * texture(t, 130, 680) * env(t, .143, .02)))
    t = time(.68)
    drop = thump(t, 99, .06) + texture(t, 233, 3680) * env(t, .019, .0003)
    # The mine settles on its base, then arms with a quiet double pip.
    put(drop, .087, .49 * thump(t, 152, .033))
    for at in [.147, .227]:
        put(drop, at, wave(987, t) * env(t, .024, .002) * .26)
    write(out, "mine_drop", np.tanh(drop + .29 * chips(t, 7, .18, 233, 1180)))
    ignition = texture(t, 770, 4190) * env(t, .118, .0002)
    billow = texture(t, 187, 671) * env(t, .119, .021)
    launch = thump(t, 61, .092) + .54 * ignition + .74 * billow
    put(launch, .047, .61 * thump(t, 119, .111) + .19 * ignition)
    write(out, "napalm_launch", outside(np.tanh(1.21 * launch)), .9)
    t = time(2.42)
    flame = texture(t, 46, 690) * env(t, .34, .012)
    hiss = .43 * texture(t, 470, 4680) * env(t, .34) * (.79 + .21 * wave(12, t))
    eruption = 1.26 * thump(t, 49, .137) + .84 * flame + hiss
    put(eruption, .138, .46 * flame + .73 * thump(t, 64, .215))
    put(eruption, .284, .49 * np.flip(flame[:6600]) * np.minimum(1, t[:6600] / .028))
    write(out, "napalm", outside(np.tanh(eruption + .51 * chips(t, 131, 2.28, 550, 3340))), .93)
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
        ("hero", spark + .65 * thump(t, 92, .281) + .42 * chips(t, 29, .75, 327, 1584)),
        ("desert", 1.49 * sand + .82 * thump(t, 40, .244) + .42 * chips(t, 101, 1.25, 471, 3125)),
        ("police", .54 * spark + .37 * chips(t, 42, .89, 1370, 4620)
         + .21 * wave(702, t, 8.2 * wave(6.4, t)) * env(t, .272)),
        ("toxic", .75 * sand + phrase(t, [(.04, 13, .71), (.16, 7, .61), (.3, 0, .82)], .124)
         + .35 * sweep(t, 1280, 92, .228) * env(t, .272)),
        ("raider", sand + .31 * sweep(t, 106, 1211, .24) * env(t, .251)
         + phrase(t, [(.061, -5, .87), (.14, 0, .91), (.24, 7, .85)], .143)),
        ("scrap", .43 * chips(t, 25, .44, 193, 944, True)
         + phrase(t, [(.055, 0, .92), (.102, 4, .82), (.156, 7, .91), (.216, 12, 1)], .16)),
    ]:
        write(out, "sig_" + name, outside(np.tanh(1.12 * knock + .83 * body)), .86)


def tells(out):
    """Three accelerating strokes answer the driver before the 650 ms payoff.
    Each lead-in leaves a 45 ms cut for the transient. Original CC0 sounds.
    """
    t = time(.605)
    for name, note, step in [
        ("hero", -5, 12), ("police", 12, 7), ("desert", -12, 13), ("toxic", 0, 4)
    ]:
        taps = np.zeros_like(t)
        for beat, jump in [(0, 0), (.26, 1), (.433, step)]:
            k = time(.21)
            skin = .41 * thump(k, 93, .042) + grit(k, 380, 2400) * env(k, .022)
            pluck = string(k, D * 2 ** ((note + jump) / 12), .065)
            put(taps, beat, skin + .83 * pluck)
        # Motor spin, singing ice, sand gust and a reverse voltage drop.
        if name == "hero":
            body = sweep(t, 66, 368, .43) + .62 * texture(t, 134, 710)
        elif name == "police":
            body = wave(851, t, 6 * wave(9, t)) + chips(t, 60, .54, 1460, 3610)
        elif name == "desert":
            body = 1.25 * texture(t, 112, 608) + .15 * texture(t, 1300, 4410)
        else:
            body = sweep(t, 741, 110, .28) + .52 * sweep(t, 96, 920, .34)
        wake = (t / t[-1]) ** 2 * np.clip((t[-1] - t) * 24, 0, 1)
        write(out, "tell_" + name, np.tanh(taps + body * wake * .77), .80)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, default=Path("assets/audio"), nargs="?")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    dashboard(args.out)
    frost(args.out)
    specials(args.out)
    signatures(args.out)
    rewards(args.out)
    tells(args.out)
