# Long Road • Wafra Frontier

![Wafra Market and the three blue water towers](evidence/long-road/market.jpg)

[See the original Safat opening](evidence/long-road/before.mp4) · [Run the new opening](evidence/long-road/after.mp4) · [Drive through Wafra](evidence/long-road/wafra.mp4) · [Fight at the edge of the eye](evidence/long-road/duel.mp4) · [Compare the weapons and turbo](AFTERBURN.md#matched-captures)

## Pick your night

| Playlist | Field | First move | Deadline |
| --- | --- | --- | --- |
| Dust Crown, Wafra Frontier | 16 local including bots, 2–32 online | Scout for 20 seconds. Choose a route before raiding a district. | Last car standing or 7:00 |
| Dust Crown, Sprint | 12 local, 2–16 online | Scout for 12 seconds. Fight over a landmark. | Last car standing or 2:30 |
| Deathmatch / Bounty | Default 5 local, up to 8 online | Drive for 12 seconds. Find a flank and a second exit. | First to 10 kills / points or 5:00 |
| Couch Clash | Two seats, optional bots | Share the starting signal. Each seat has its own pickup tag and rack. | First to 5, 2:00 plus sudden death on a tie |

**Play → Dust Crown** and **Online → Dust Crown** select Wafra first. Move right for a short Sprint.
The cards show wall-to-wall distance, a suggested group size and a recommended mode.
Room codes follow the host's actual pick. Wait for everyone before readying a royale lobby.
There are no filler bots online. Try a Sprint for two or three friends.

![Wafra and the shorter Sprints](evidence/long-road/playlists.jpg)
![The online host and join screen](evidence/long-road/host.jpg)

## Read the land

![The district chart viewed from the south approach](evidence/long-road/districts.jpg)

Wafra is a fictional slice of Kuwait's farming south. The play circle spans 2,100 m across,
about **32.6 times Safat's area** (both measured inside the outer gameplay radius).
Thirty-two solo starts are at least 192 m apart. Each has a supply about 72 m in from its clearing.
There are 119 pads. High-value routes have more than one way out.

- **Lose a tail.** Drop into either wadi for shields. Six bridges give you a choice between crossing fast and driving under cover. Keep one eye on the next white-green circle.
- **Take the high road.** Each district has a two-ended loading ramp with loot on the roof. Cut beneath it if someone is waiting on top.
- **Use the landmarks.** The three blue water towers mark the central market. Palm rows break up the west, glasshouses line the east and grain silos rise to the north. Four outlying towns have fuel depots that can explode.
- **Plan the crossing.** Press **M** or the controller's **View / Create** action for a north-up chart. It lists nearby repairs, shields and power missiles. The rotating radar shows local threats within 200 m and tightens as the eye shrinks. The chart stays live. Bind the map in Settings.

![Under the crossing](evidence/long-road/wadi.jpg)

The match clock starts after the countdown. In the opening you can drive, jump, drift and gain
Heat. You cannot fire, collect loot or damage another car. A deliberate forfeit or leaving the
playable world can still cost a life. The three final ticks lead to a shared unlock cue.

| Wafra live seconds | What the driver sees | Storm damage per second |
| --- | --- | --- |
| 0–60 | Full 1,050 m radius. The first 20 seconds are for scouting. | 2 |
| 60–165 | Contracts to 756 m by 130, holds for 35 seconds. | 2 |
| 165–275 | Contracts to 441 m by 245, holds for 30 seconds. | 5 |
| 275–355 | Contracts to 199.5 m by 340, holds for 15 seconds. | 10 |
| 355–420 | Contracts to 47.25 m by 400, closes completely at 420. | 20 |

The final eye moves toward one of four sites, determined by the match seed. The next eye
always fits inside the current one. A shield cannot stop storm damage. Remaining health,
knockouts and then seat order settle simultaneous finishes.

## Read the fight

![Late duel on the market road](evidence/long-road/duel.jpg)

![Field guide to all twelve badges](evidence/long-road/pickups.jpg)

The **star** marks your driver's earned special in local combat. Deal 65 actual armor damage to charge it.
The **brass nut** at a wreck buys upgrades. Drive over it, then press **F / G / H**
or hold **Alt** and click. Upgrades survive a respawn. A pad's number tells you how long
to wait for a refill. Tags follow your approach and check for roofs and walls.
Open **Controls → Pickup Guide** before the round to see every mark.

![Signature earned, next selection and remaining ammunition](evidence/long-road/signature.jpg)
![Per-seat supplies, triggers and the shared start cue](evidence/long-road/split.jpg)

The images above show the original Long Road controls. [Control Room](CONTROLS.md) keeps the machine gun on **left click**. Use **1–6**, **R** for an earned local signature or the **wheel** to select a second weapon, **Q** to swap back and **right click** to fire it. You can hold both buttons.
The camera looks around independently. **V** centers it. The muzzle still aims with your car
and the reticle reflects that. Menus, focus loss and results release the cursor.
The first split-screen seat owns the mouse. The second player's camera stays independent.

Hold **W** through takeoff for level throttle. Release and press **W** again to pitch.
A second jump with W held still flips forward. **A** or **D** plus that second tap dodges
sideways even if W is still held. A dodge moves you clear, with no invincibility frames.
Use **Ctrl** to drift, **Shift** to spend Heat on thrust or save 20 for a rocket.
[Safat Flight School and the effects breakdown](AFTERBURN.md) cover the drills,
the body frost, shatter, fire, blast, wreck, boost and sound work carried over from #68.

## What changed under the hood

The deploy grid spreads the field before choosing a heading. A 26° cone out to 150 m
protects against free opening locks. Respawns prefer open ground outside enemy sights and
avoid nearby cars. The client can see walls. The server conservatively assumes open sight
lines. If every pad is covered or crowded, the game still spawns you and extends the
shield from 1.5 to 4 seconds. There is **no guarantee of an unseen respawn** on a saturated map.

Bots scout before committing. Drivers flank, pass, disengage or seek repairs. On Wafra they
work separate sectors, allow terrain to break a pursuit and choose a reachable edge of the next eye.
Long-range lock scans are staggered for searching bots. Human and held locks keep full frequency.
Supplies use a spatial grid, distant pads skip animation, and foliage is batched by parcel.

| Controlled 60 Hz test | Dust Crown 0.10.0 | Long Road |
| --- | ---: | ---: |
| Stationary 20 m machine gun, zero spread against 100 HP | 29 hits, 2.93 s | 67 hits, 6.73 s |
| Equal 44 m/s head-on, raw damage per side | 146.2 | 24.18 |
| 44 m/s broadside into a stationary car | 67 | 26.35 |
| 44 m/s rear hit into a stationary car | 67 | 21.08 |

On the old grid a stock car could die before its return collision callback.
Reinforced health exposed the raw potential for each side. The new impact uses the driver's
contribution to closing speed above a 10 m/s threshold. A car contributing less than 6 m/s
cannot deliver a ram. Maximum chassis health is a weight proxy. The square root of the ratio
is bounded to 0.8–1.25. A clean flank adds up to 25%. There is a 30 HP raw cap
and a one-second attacker cooldown. Shields and armor can reduce the outcome.
Steering, suspension, physical mass and the stock acceleration tune are unchanged.

## Measured matches


The baseline is the requested Dust Crown 0.10.0 at `534ce1d`. Afterburn #68 merged while
this work was in progress. Its effects, audio, assisted takeoff, racks and Flight School
are already in the PR base at `bddf3a9`. The new branch keeps that work and adds the features above.

The same external [pace probe](../tools/pace_probe.gd) drove the player and all bots at 60 Hz
in Godot 4.6.3, headless, normal clocks, hit stop and career writes off. Times start when driving
unlocks and include the truce. The three columns use seeds 965, 44 and 212. Physics and collision
ordering still vary between runs. Use these as small samples, not a prediction for your party.

| Match | 965 | 44 | 212 | Median | KOs by 30 s, same order |
| --- | ---: | ---: | ---: | ---: | --- |
| Original Junkyard, 5 cars | 91.3 s | 121.0 s | 108.0 s | 108.0 s | 12, 7, 9 |
| Long Road Junkyard, 5 cars | 179.6 s | 186.3 s | 146.8 s | 179.6 s | 3, 3, 4 |
| Original Safat, 12 cars | 85.7 s | 86.3 s | 100.8 s | 86.3 s | 9, 7, 6 |
| Safat Sprint, 12 cars | 82.0 s | 89.0 s | 77.3 s | 82.0 s | 2, 4, 5 |
| Wafra, 16 cars | 382.0 s | 376.0 s | 371.8 s | 376.0 s | 0, 0, 0 |

Safat's median time to half the field increased from 27.3 to 41.9 seconds. Its median
finish was actually 4.3 seconds earlier. The compact ending still gets crowded fast.
Junkyard's median number of pad claims rose from 45 to 73. A Wafra trial lost seven
cars by one minute, which led to the sector patrols and shorter early pursuits.
The finished Wafra sample used 91, 97 and 81 pickups. A quiet start can still happen if
drivers spread out. First damage arrived at 23.5, 58.5 and 23.0 seconds across these runs.

**Online control.** On local SpacetimeDB 2.18.0, 32 parked drivers reached 16 survivors
by 143 seconds, two by 232 and one by 299 (two-second sampling). This isolates storm pressure.
The SDK room checks used one headless game client and up to 31 independent SDK sessions,
including reconnect, spectating, placements, rematch and a canceled countdown.
Running every subscription in that one Godot thread could only send four movement batches
in 5.46 seconds under load. In a separate receiver test the senders dropped their duplicate
match feeds after launch. They submitted 3,100 pose updates in 5.002 seconds. The game eventually saw an update
from every driver with a tick at least 98 of 100 (ten-second drain allowance). **32 is the tested seat limit, not
a measured Maincloud performance ceiling.** Neither test simulates 32 humans fighting on a WAN.

## Why these rules

| Source | Decision |
| --- | --- |
| PlayStation's [Twisted Metal hands-on](https://blog.playstation.com/2011/05/18/twisted-metal-multiplayer-hands-on-jaffes-last-laugh/) and [vehicle tactics](https://blog.playstation.com/2012/02/10/twisted-metal-university-lesson-2-vehicle-tactics/) | The revival's Turbo Ram preview treats a committed hit as a decision with an opportunity cost. A side hit at speed pays here. A parked target cannot deal reciprocal damage just because the other driver arrived fast. |
| Activision's [Vigilante 8 Nintendo 64 manual](https://www.gamesdatabase.org/Media/SYSTEM/Nintendo_N64/Manual/formated/Vigilante_8_-_1999_-_Activision.pdf), Rules of Engagement, Driving, Weapons and Strategy | The manual warns smaller cars away from ramming larger vehicles, encourages afterburner escapes and calls out MG fire discipline. Chassis weight matters here. A sustained MG takes longer, preserving quick pressure without forcing a reload. No original damage formula was assumed. |
| Psyonix [Bumps and Demos, v1.78](https://www.rocketleague.com/en/news/patch-notes-v1-78) | This experiment was reverted. Its discussion of direction and network disagreement is useful evidence for testing rear, side, head-on and stationary contacts separately. The collision law here is our own. |
| Epic [player spawn pads](https://dev.epicgames.com/documentation/en-us/fortnite-creative/using-player-spawn-pad-devices-in-fortnite-creative) and [advanced storm controller](https://dev.epicgames.com/documentation/en-us/fortnite-creative/using-advanced-storm-controller-devices-in-fortnite-creative) | Enemy distance alone misses direct aim. Add a heading test and protection for the last available start. Reserve holds between contractions for repairs, looting or rotating. |
| PUBG [Miramar](https://pubg.com/en/game-info/maps/miramar) and [25.1 map design notes](https://pubg.com/en/news/6548) | The developers discuss road access, bridge connections, loot efficiency and problems crossing rough fields under blue-zone pressure. Wafra pairs each elevated cache with two exits. The wadis offer a shield route below the faster road. At 44 m/s, the first 60 seconds are enough to drive a clean diameter with time for a turn. |
| Godot [mouse motion](https://docs.godotengine.org/en/4.6/classes/class_inputeventmousemotion.html#class-inputeventmousemotion-property-screen-relative) | Use unscaled motion with a captured cursor. Match sensitivity stays independent of viewport stretch and split layout. |

## Reproduce or deploy

Run from the repository root after importing in Godot 4.6.3. For the original checkout,
pass the absolute path of the new probe to the old project at `534ce1d`.

```sh
godot --headless --fixed-fps 60 -s tools/pace_probe.gd -- deathmatch junkyard 965 44 212
godot --headless --fixed-fps 60 -s tools/pace_probe.gd -- royale safat 965 44 212
godot --headless --fixed-fps 60 -s tools/pace_probe.gd -- royale wafra 965 44 212
godot --headless --fixed-fps 60 -s tools/impact_test.gd
godot --headless --fixed-fps 60 -s tools/deployment_test.gd
godot --headless --fixed-fps 60 -s tools/wafra_test.gd
```

Use the [server guide](../server/README.md) for a private local test and the database owner steps.
The module changes rules and map constants. It keeps the schema, indexes and reducer signatures.
Drain live matches before publishing. Publish in place with `--delete-data=never` and distribute
the matching game build. Old clients lack the new map and will predict different damage.
A local upgrade from the original module retained the test profile. No live service was updated.
With the new module on a disposable loopback database, run the SDK test with
`godot --headless -s tools/royale_online_smoke.gd -- --map=wafra`. Add `--load` for the receiver sample.

The server owns timing, loot, eliminations and hit validation. It uses accepted poses,
not a second Godot physics simulation. The existing online rocket budget and local-only
driver signatures remain distinct from offline combat. The join flow retries a timed-out
initial identity request once, before any room action. Forced disconnect tests can log a
socket-send warning while dropping the connection.

**Capture notes.** The Safat clips use identical throttling, held MG, seed and camera settings.
Only the pre-drive countdown was shortened. The Wafra movie starts at a staged position with
Heat provided and cuts to the last three seconds of deployment. The duel starts with three cars and staged health, inventory and storm time. The chart and pickup examples
use staged positions or inventory. The effects comparisons in Afterburn were captured separately
before this balance pass. All are engine renders. Movie Maker fixes playback FPS. Software GL
capture on Linux cannot establish hardware frame rate or Windows controller feel.
