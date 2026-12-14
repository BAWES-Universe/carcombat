# Junkyard Heat audio

The generators in this directory produce original CC0 synthesis. The exported
game uses the checked-in WAV and Ogg files. Players need no extra software.

## Render the assets

From the repository root, with Python 3, NumPy, SciPy and FFmpeg with
`libvorbis` installed, run

```sh
python3 tools/audio/gen_audio.py assets/audio
python3 tools/audio/gen_pickup_audio.py assets/audio
python3 tools/audio/night_shift_score.py assets/audio
godot --headless --import
godot --headless --fixed-fps 60 -s tools/audio_test.gd -- --audio-test
godot --headless --fixed-fps 60 -s tools/encore_test.gd -- --audio-test
```

Pass `--skip-music` to the first command to retain the score. The first
script renders driving, weather, frontier wind, basic attacks and explosions. The second
renders pickups, selectable weapons, signatures and feedback. The third
creates Lights of the Boom and the six cabin effects. All three accept an
alternate output directory for comparisons. Targeting and Heatball
cues have separate generators in this directory. Synthesis, music and
pitch variation use random seeds independent of match simulation.

## What to listen for

- Launch slowly, then accelerate through the shift points. Three recordings
  of the synthesized exhaust cover idle, midrange and high revs. A shift
  cuts the intake briefly. Free wheels respond to throttle in the air.
- Slide from asphalt to dirt, then drive beneath a bridge in rain. Each local
  seat checks for overhead geometry eight times per second. Rain and wind
  soften under cover and the engine picks up short reflections. The effect
  bypasses in the open. A single upward ray approximates shelter.
- In split play, the two engine and tyre mixes sit slightly left and right.
  Nearby world sounds use the nearer chase camera's frame. Up to three
  nearby opponents get Doppler engines. Of the 24 world one-shot players,
  six are reserved for nearby heavy impacts and launches, and four for
  close shots, boost and pickups. Three takes alternate on repeated MG
  bursts and impacts. A rocket passing a player can whistle as it loses track.
- In Dust Crown the warning plays when the boundary starts moving. Once
  eliminated, cycle through survivors to hear the new camera target's motor.

## The dashboard

Every local driver's SFX bus starts with two small one-shot players. The first
handles the weapon selector and drift meter. The
second gives rapid damage feedback. The selector sound travels with the
seat so a car moving 60 metres a second can still hear the latch close.

Two additional players are allocated on demand. The signature-ready
flourish answers the score with a short double-course lute run, hand drum
and clap. It can finish while the player cycles and fires. Confirmed Napalm
ticks play a sizzling low warning for the victim or a shorter plucked reply
for the attacker. Each seat has a 450 ms cooldown even when several
targets burn. An incoming warning can preempt outgoing feedback.

The first successful signature activation creates one more voice on that
seat's SFX bus. A low double strike underlines the spatial sound. The
second beat arrives 100–240 ms after the first, depending on the driver.
The firing seat's controller gets a corresponding pair of short pulses at
the player's rumble setting. A wreck, pause or disconnect cancels a pending
reply. A stronger impact can override either pulse. Try Ghost Run next to
the desert driver's slower, heavier response.

Each inventory slot has a shared mechanical attack, then a distinct
resonance. The six signature activations have separate sounds. Ice, for
example, uses a rising launch, brittle impact and a shorter release as
the shards fall away. An online remote launch uses its weapon ID. Cosmetic
projectiles never generate a hit confirmation. The cue follows
`Combatant.hit_dealt` in local matches and the server's damage event
online.

As a drift earns each fifth of the Heat meter, the pitch rises through
D, E♭, F♯, A and D, drawn from the score. The detuned
double-string tone returns in the Heat pad arpeggio. A meter tick requires
a clear channel so it cannot interrupt a selector change. The engine
bus blends the sustained turbine loop during boost, with the engine revs
still audible underneath. Ignition and the flutter on release are spatial
SFX. A brief tap will not produce a full release.

## Gulf Shift

- Exhaust comes from two collectors with unequal runner delays. The three
  loops crossfade at equal power. A shift vents, then barks briefly when
  torque returns. Scrapes and slams use the actual contact normals, so a
  40 m/s pass along a guardrail no longer triggers a 40 m/s wall slam. The
  suspension cue owns landings.
- Wafra has dry fronds moving in uneven gusts. Jal has wind across the
  ledge and a rolling wash underneath. These 18-second stereo loops take
  the existing wind channel. The rear suspension probe reads the same
  survey as the road shaders to separate hard tarmac from loose ground.
- The MG restores the longer low body heard in `322c748` with a short,
  broadband attack. Gone are the regular spring return and the high
  pitched metallic tails of hits, confirmations and explosions. Early
  reflections and diffuse returns are rendered into the assets offline.
- Beyond 25 m from **both** local cars the director budgets one MG attack
  every 54 ms and one panel strike every 100 ms. Closer cues and personal
  feedback bypass the limit. A 175 m cutoff allows a camera offset on
  top of the 155 m playback radius.
- All new and updated WAVs and the two frontier wind loops are original
  [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) synthesis.
  The unlock borrows instruments from this project's `dust_crown_score.py`.
  No third-party recordings or samples are used.

## After the Ferry

The original 48-second electronic cue has sixteen six-beat bars. A double-course
lute, small hand drum and claps draw on the instrumentation and phrasing
described in Ahmad Ali AlSalhi’s [Ṣaut in Bahrain and Kuwait](https://pure.royalholloway.ac.uk/ws/portalfiles/portal/30299144/2018alsalhiahmadphd.pdf),
Royal Holloway, 2016, chapters 3 and 4. No recordings or existing melodies
were sampled or transcribed.

Godot’s [AudioStreamSynchronized](https://docs.godotengine.org/en/4.6/classes/class_audiostreamsynchronized.html)
runs the melody and pursuit rhythm on the same clock. Speed, nearby combat
and a closing storm bring in the rhythm. Large transients briefly duck the
music and engine without changing the player's volume settings.

## Lights of the Boom

The title screen, night duels, tournament, Corniche, Shuwaikh, Souq and
Wafra play this 128 BPM theme. Its name refers to Kuwait's wooden sailing
vessel. The melody passes between a double-course lute and a bowed lead
over hand drums. Listen for two groups of clappers answering each other.
The four-beat meter draws on ṣaut shāmī, the claps on sharbuka and the
bowed parts on Ṣāleḥ al-Kuwaiti's practice of leading the instrumental
refrain on violin. See AlSalhi, cited above, pp. 140, 142–144 and 195–196.
The piece is an original electronic interpretation with no samples or
transcribed phrases.

The two synchronized 60-second recordings enter at different eight-bar
boundaries for each tournament stage. Both scores keep the electronic beat
quiet during deployment. It builds at weapons live, in the final 20 seconds
and when either driver in split play falls to a quarter of their armor.
Opening a story ending brings a five-bar reprise to the foreground.
The score keeps time underneath and fades back up when the reprise ends
or the player leaves the page. All three recordings use the Music bus.

The original composition and synthesized files from `night_shift_score.py`
are dedicated to the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
These are `boom_lights.ogg`, `boom_pulse.ogg`, `boom_home.ogg` and the
`cabin_*.wav` effects for hero, raider, scrap, desert, police and toxic.
The script uses the instrument and export helpers in `dust_crown_score.py`
and `gen_audio.py`.

## Capture the game mix

Use a display and the Godot movie writer to record stereo sound and frames
together. The headless test checks signal routing and game events using a
dummy driver. It cannot establish acoustic quality or speaker compatibility.

```sh
godot --write-movie /tmp/drive.avi --fixed-fps 30 -s tools/drive_clip.gd
ffmpeg -i /tmp/drive.avi -vn -af ebur128=peak=true -f null -
```


## Matched audio review

From a full checkout, render a nine-second dry comparison of the MG. The
three equal-gain segments start at 0 s (`322c748`), 3 s (`768173c`) and 6 s
(working tree). Each starts with ten rounds alone, then ten with impacts.

```sh
python3 tools/audio/compare_bursts.py /tmp/three-eras.wav
```

The script also checks narrow ringing in the first take. In the 13–127 ms
decay of `bullet_hit`, the strongest ±10 Hz band carried 65.9% of the
900–3600 Hz energy at `768173c` and 9.0% here. For `confirm` those figures
were 80.1% and 6.3%. This is a timbre diagnostic. Perceived quality still
needs listening tests.

For the stereo mix, use the same `tools/audio_reel.gd` in both checkouts
and import the assets first. It feeds a stationary car scripted telemetry
and combat events through the real game mixer. Music is stopped and pitch
variation is seeded. The fixture is independent of bot decisions and frame
rate. No loudness normalization or post effects are applied.

```sh
godot --rendering-method gl_compatibility --fixed-fps 60 --write-movie /tmp/reel.avi -s tools/audio_reel.gd -- --audio-test
ffmpeg -i /tmp/reel.avi -vn -c:a pcm_s16le /tmp/reel.wav
ffmpeg -i /tmp/reel.wav -af ebur128=peak=true -f null -
```

| Seconds | What to listen for |
| --- | --- |
| 0–8.5 | Idle, launch, shifts, slide, boost and lift |
| 8.5–10.8 | 23 rounds with hit confirmations |
| 11.5 | Chassis impact |
| 12.5, 14.25 | Rocket and homing launches followed by detonations |
| 16.4 | Napalm, then three confirmed damage ticks in the new mix |
| 19, 20 | Rack selections and a signature becoming ready |

The two 22-second Godot 4.6.3 takes measured −18.7 LUFS integrated,
−3.8 dBTP for `768173c`, and −18.9 LUFS, −5.6 dBTP here. This measures the
fixture only. The live score, radio, overlapping drivers and user volume
settings all affect the full game mix.

## High Tide

Run `python3 tools/audio/gen_pickup_audio.py /tmp/cues` to rebuild the four
`tell_*.wav` clips in context. Each has three accelerating plucks over a
different texture and stops 45 ms before the nominal impact. Keep the
pitched cues at 1×. The sound director reserves heavy-effect channels for
these and the spatial releases. Signature speech uses one radio per machine.
See [High Tide](../../docs/HIGH-TIDE.md) for the split-screen priority rule.

For the engine A/B, run both revisions with the latest fixture and the same
Movie Maker settings. All three cars use fixed telemetry. The run contains
no music or other mix stems. Use stereo RMS over 1.8–3.9 s for settled idle
and 6–7.4 s for the moving comparison.

```sh
godot --path . --windowed --resolution 128x72 --rendering-method gl_compatibility \
  --fixed-fps 60 --write-movie /tmp/idle.avi -s tools/idle_reel.gd
ffmpeg -i /tmp/idle.avi -ss 1.8 -t 2.1 -vn -af astats -f null -
```
