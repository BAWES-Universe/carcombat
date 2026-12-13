# Reading Kuwait at 158 km/h

At the [handling baseline](../AGENTS.md) of 158.5 km/h, a driver covers 22 metres in half a second.
Imagine looking back at the road after that glance. **Which way do I turn? What could hit me?**
Holding the map open in Wafra asks a different question. **Which crossing gets me inside the next circle?**

## What the old displays made hard

At `5767d73`, the combat radar drew a fixed forward fan even while the driver looked sideways.
Its arrows could mean a car's heading or a contact pinned to the rim. Sprint rotated around the
arena centre. Frontier rotated around the car and had its own north-up overview. A player moving
between modes had to relearn where to look for themselves.

On the original 720p Wafra overview, 2,000 metres fit into 372 pixels. A 14-pixel symbol covered
about 75 metres of ground. Enlarging every icon would hide a whole fight under a handful of marks.
That scale calls for landmarks and a destination. The local view can separate individual threats.

## What other games teach

The middle column describes the linked release or guide. The last column gives design priorities
for Junkyard Heat. These are proposals for playtesting, with no assets taken from the references.

| Source | Evidence | Decision to test |
|---|---|---|
| [Twisted Metal Black, PS2 manual, printed p. 6](https://www.gamesdatabase.org/Media/SYSTEM/Sony_Playstation_2/Manual/formated/Twisted_Metal_-_Black_-_2001_-_Sony_Computer_Entertainment.pdf#page=8) | The HUD diagram calls out opponent direction, location and a repair station. | Distinguish heading from an off-map bearing. Let a wounded player find repair in a crowd. |
| [Vigilante 8, N64 manual, PDF sheet 5](https://www.gamesdatabase.org/Media/SYSTEM/Nintendo_N64/Manual/formated/Vigilante_8_-_1999_-_Activision.pdf#page=5) | The team instructions identify a teammate by a grey radar dot. | Show allegiance from each seat's perspective, independent of paint. |
| [Forza Motorsport Update 10](https://forza.net/news/forza-motorsport-update-10) and [GRID Autosport, On-Track Game Screen](https://www.feralinteractive.com/en/manuals/gridautosport/latest/steam/) | Forza introduced proximity radar for blind spots. GRID lists a separate opponent position indicator and minimap. | Protect the area around the player arrow. A car on the rear bumper is the easiest to hide there. |
| [Fortnite v8.00, World Marker Improvements](https://www.fortnite.com/news/patch-notes-v8-00) | Markers gained distance, off-screen indicators, a danger variant and item icons. | Keep a destination's bearing legible when it leaves the local view. A straight-line distance cannot promise a driveable route. |
| [Epic's Fortnite Creative map indicators](https://dev.epicgames.com/documentation/en-us/fortnite-creative/using-map-indicator-devices-in-fortnite-creative) | Creators can select minimap, overview or both, and restrict an indicator to a team. | Put district names on the overview. Reserve local space for the next decision. |
| [PUBG 25.1, Miramar](https://pubg.com/en/news/6548) | The team changed roads and crossings, marked ziplines and updated both maps. | Derive shapes from actual arena data. Emphasise gaps and crossings a driver can recognise on the ground. |
| [EA's Apex Legends beginner guide](https://help.ea.com/en/articles/apex-legends/how-to-play/) | Pings call out enemies, loot and where to go. | Give threats, supplies and objectives distinct silhouettes. These categories also work without network pings. |
| [Rocket League camera settings](https://www.epicgames.com/help/c-37599050/c-32343914/what-are-camera-settings-in-rocket-league-a14443106) | The Ball Cam indicator tells the player when the camera follows the ball. | Separate car direction from camera direction. Check Heatball with the ball behind the driver. |
| [Xbox Accessibility Guideline 103](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/103) | Important information needs a second cue besides colour. | Check ally, rival, target and storm boundaries in greyscale. Use outlines over both sand and shadow. |

## Playtest prompts

1. **Close combat.** With free look held sideways, point to your nose, the car behind you and a live repair. Repeat as the Bounty leader changes.
2. **Dust Crown.** From outside the eye, identify safety now and where it moves next. Open the overview while driving. In a controlled test put rivals 190 and 210 metres away. Only the nearer one should appear on either map. Repeat while spectating from another car.
3. **Couch play.** Give the second driver a different map binding. Open one overview, then both, and check the other driver keeps control. In Heatball ask each player which goal to defend.
4. **965 Rush.** Approach a gate with the following gate in sight. Ask a first-time player which counts next. Check again after crossing and on a restart.

Record wrong turns and missed contacts as well as frame times. A screenshot can reveal overlapping
labels. Only the moving test can show whether a driver has time to act.
