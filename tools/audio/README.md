# Dust Crown audio

All sounds rendered by `gen_audio.py` are original CC0 synthesis. The exported
game uses the checked-in WAV and Ogg files. Players need no extra software.

## Render the assets

From the repository root, with Python 3, NumPy, SciPy and FFmpeg with
`libvorbis` installed, run

```sh
python3 tools/audio/gen_audio.py assets/audio
godot --headless --import
godot --headless --fixed-fps 60 -s tools/audio_test.gd -- --audio-test
```

Pass `--skip-music` to rebuild just the driving, combat and weather sounds.
The generator takes an alternate output directory for comparisons. Random
seeds for synthesis, music and runtime pitch variation are independent of
match simulation. The other generators in this directory maintain the
pre-existing pickups, targeting and Heatball cues separately.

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
  six are reserved for nearby heavy impacts and launches.
- In Dust Crown the warning plays when the boundary starts moving. Once
  eliminated, cycle through survivors to hear the new camera target's motor.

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
