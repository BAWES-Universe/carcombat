# Junkyard Heat audio

The generators in this directory produce original CC0 synthesis. The exported
game uses the checked-in WAV and Ogg files. Players need no extra software.

## Render the assets

From the repository root, with Python 3, NumPy, SciPy and FFmpeg with
`libvorbis` installed, run

```sh
python3 tools/audio/gen_audio.py assets/audio
python3 tools/audio/gen_pickup_audio.py assets/audio
godot --headless --import
godot --headless --fixed-fps 60 -s tools/audio_test.gd -- --audio-test
```

Pass `--skip-music` to the first command to retain the score. The first
script renders driving, weather, basic attacks and explosions. The second
renders pickups, selectable weapons, signatures and feedback. Both accept
an alternate output directory for comparisons. Targeting and Heatball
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

Every local driver's SFX bus has two small one-shot players. The first
handles the weapon selector, signature-ready cue and drift meter. The
second gives rapid damage feedback. The selector sound travels with the
seat so a car moving 60 metres a second can still hear the latch close.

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

## Capture the game mix

Use a display and the Godot movie writer to record stereo sound and frames
together. The headless test checks signal routing and game events using a
dummy driver. It cannot establish acoustic quality or speaker compatibility.

```sh
godot --write-movie /tmp/drive.avi --fixed-fps 30 -s tools/drive_clip.gd
ffmpeg -i /tmp/drive.avi -vn -af ebur128=peak=true -f null -
```
