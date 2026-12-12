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
script renders driving, weather, basic attacks and explosions. The second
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
handles the weapon selector, signature-ready cue and drift meter. The
second gives rapid damage feedback. The selector sound travels with the
seat so a car moving 60 metres a second can still hear the latch close.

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
