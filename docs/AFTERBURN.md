# Afterburn • the combat pass

[Watch Dust Crown](evidence/afterburn/before.mp4) · [Watch Afterburn with sound](evidence/afterburn/after.mp4) · [Compare takeoff](evidence/afterburn/takeoff.mp4)

**Try it from the title** with **H**, **Square** or **X**. Choose **Safat Flight School**.
It uses the regular car, launcher, opponent and airfield. Miss a side dodge and the rocket can
actually hit you. The lesson resets itself. Finish by cycling to Freeze and hitting the instructor.
Practice does not award career progress. Pause to restart or leave.

## What fires next

![Keyboard and controller layouts with different selections, cooldowns and Heat states](evidence/afterburn/weapons.jpg)

- The large plate is the next special. Read its silhouette, name, rounds, key and check mark together.
  Seconds replace the check while cooling down. A close-range signature can ask you to **GET CLOSE**.
- **Q** or D-pad right takes the first small icon in line. D-pad left goes back.
  **E** or the right bumper fires. Each selection plays a different short tone.
- The left stack stays put. The machine gun is unlimited. The rocket number is the number
  affordable with the Heat you hold now. A partial bar means the launcher is recovering or
  the next rocket still needs more Heat. A freeze or wreck locks the triggers.
- Each Couch Clash driver has a separate rack. The game reads the assigned controls for the seat.
  Above are simulated PlayStation prompts. In online matches the server owns the pickup inventory.
  Driver signatures remain local-mode mechanics.

## Jump straight, flip forward or slip sideways

| Intent | Default keyboard input |
| --- | --- |
| Take off level | Hold W before jumping with Space. A longer first press gives more height. |
| Pitch the nose down | Release W and press it again in the air with normal pitch settings. |
| Front flip | Keep W down and tap Space a second time. |
| Side dodge | Jump, hold A or D and tap Space again. A carried W won't turn this into a diagonal. |
| Diagonal flip | Release and re-press W with a side direction before the second tap. |
| Neutral double jump | Release directional controls before the second tap. |
| Bank and spend Heat | At speed, turn with Ctrl held. Release the slide and hold Shift to boost. |

An accepted ground jump latches the held drive key. The latch suppresses only that key's pitch.
A pad's trigger and stick remain independent, and a ramp launch still allows immediate pitch.
The second keyboard seat gets the same rule with Up and L. There is no takeoff switch.
A dodge moves the car out of the path of a shot. It gives no invulnerability.
An early dodge can still be tracked, and the edge of a blast can still connect.

## Matched captures

| Dust Crown 0.10.0 | Afterburn |
| --- | --- |
| ![Original freeze](evidence/afterburn/ice-before.jpg) | ![Body frost, ice growth and vapour](evidence/afterburn/ice-after.jpg) |
| ![Original HUD](evidence/afterburn/rack-before.jpg) | ![New rack in cooldown](evidence/afterburn/rack-after.jpg) |
| ![Original hit](evidence/afterburn/impact-before.jpg) | ![Blast, hot fragments and pressure ring](evidence/afterburn/impact.jpg) |
| ![Original boost](evidence/afterburn/boost-before.jpg) | ![Afterburn at speed](evidence/afterburn/boost-after.jpg) |
| ![Original split-screen](evidence/afterburn/seats-before.jpg) | ![Two separate racks and Heat accounts](evidence/afterburn/seats-after.jpg) |

![Rocket trail at Safat](evidence/afterburn/rocket.jpg)
![Burning wreck at Safat](evidence/afterburn/wreck.jpg)

## What shaped the design

| Reference | Lesson applied here |
| --- | --- |
| PlayStation on [Twisted Metal weapon tactics](https://blog.playstation.com/2012/02/10/twisted-metal-university-lesson-2-vehicle-tactics/) and [David Jaffe's Turbo Ram](https://blog.playstation.com/2011/05/18/twisted-metal-multiplayer-hands-on-jaffes-last-laugh/) | Weapon choice, timing and turbo expenditure matter together. Put the trigger on the selected icon and translate the existing shared Heat supply into whole rockets. A driver can see the cost of boosting. |
| Psyonix's [boost indicators](https://www.rocketleague.com/en/news/patch-notes-v2-38) and [physics talk overview](https://www.gdcvault.com/play/1024972/It-IS-Rocket-Science-The), plus [RLBot's jump model](https://wiki.rlbot.org/v5/botmaking/jumping-physics/) | Supply should be readable at a glance. Carry throttle separately from pitch. The keyboard latch and side-priority rule are specific to Junkyard Heat. |
| Criterion on [Need for Speed Unbound](https://blog.playstation.com/2022/11/04/how-the-ps5-brings-lakeshore-to-life-in-need-for-speed-unbound/) | Pair the sound and visual signatures of a driving action. Amber wheel trails, ticks and a rising count mark drift income. A pad sends a burst towards the car. A blue exhaust core, turbine and a short camera push mark the spend. |
| [Camera motion talk overview](https://www.gdcvault.com/play/1023557/Math-for-Game-Programmers-Juicing) and [Xbox accessibility guideline 117](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117) | Keep ignition separate from sustained speed. Bound the zoom, keep streaks at the edges, and compute direction per camera. **Motion Low** removes shake, speed zoom and speed streaks. Heat cues at the car and instruments remain. |
| Riot's [Clarity in League](https://www.leagueoflegends.com/en-us/news/dev/clarity-in-league/) | Reserve the largest silhouette for the selected special. Preserve the frozen car's outline and use the actual gameplay radii for mine and fire warnings. Separate launch, near miss, contact and confirmed damage in the mix. |

The Kuwaiti details connect the runway, Al Sadu-inspired diamonds and the detuned
double-string timbre shared with the existing score. See [audio sources and regeneration](../tools/audio/README.md)
and [asset credits](../assets/CREDITS.md). Reference games contributed no assets.

## How to reproduce the comparison

Use Godot 4.6.3 with a display. Run the same external script from either checkout.
The baseline is `534ce1d649920776b859b49cf5bf6a184023c1d0`.

```sh
godot --headless --import
for take in runway ice seats
do
  godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
    --windowed --fixed-fps 24 --write-movie "/tmp/$take.avi" \
    -s /absolute/path/to/afterburn/tools/afterburn_clip.gd -- "$take"
done
```

The 12-second reels are Godot Movie Maker captures with the game mix. They use staged positions,
ammo and inputs, a HUD-free camera for ice and two views at Souq. The cuts trim setup and fade
audio at the joins. The separate silent takeoff comparison isolates the input change on the same
car and camera with the same simulated W and Space presses. The rack gallery shows selected
states. The impact and wreck stills use a separate side camera.

| Sample | Dust Crown | Afterburn |
| --- | ---: | ---: |
| Safat runway, median frame draw calls across 13 samples | 846 | 746 |
| Souq split, median frame draw calls across 5 samples | 837 | 820 |

Read `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` every 12 frames, starting at frame 12.
Captured at 1280×720 on software OpenGL with Mesa llvmpipe. The static weapon silhouettes
share an atlas. The two exhausts and wheel trails share one mesh per active car. The edge
streaks use one MultiMesh per view. These counts measure submissions in two scenes only.
They cannot establish frame time, shader cost or worst-case performance on a PC GPU.

## Checks for a human playtest

1. From the couch, name the next special and its count before cycling. Repeat at the top and
   bottom of the screen. Check whether the signature meter ever looks like the selected weapon.
2. Hold the throttle through the first two lessons. Try a late side dodge against the instructor.
   Then take the same move into a full-lock fight and compare the risk.
3. Collect Heat with the camera facing away from the pad. Listen for the collection cue,
   boost past the last affordable rocket, then release. Repeat with Motion Low.
4. Try a busy online room with real latency and two local controllers in a separate Couch Clash.
   Measure frame times during simultaneous blasts. Check the launcher cues on TV speakers and headphones.
