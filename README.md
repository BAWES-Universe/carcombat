# Junkyard Heat

Arcade car combat, rooftop time trials and 2v2 car soccer in Godot 4.6.3. [Install or build for Windows, set up DualSense and play with friends](docs/WINDOWS.md).

For development, open `project.godot` and press **F5**.
Choose **Play** for the local playlists or **Online** to host or join a SpacetimeDB match.

## Dust Crown

![Wafra Market, the farm belt and the water towers](docs/evidence/long-road/market.jpg)

Choose **Play → Dust Crown → Wafra Frontier** for a 16-car field, or **Online → Dust Crown → Host Room** for 2–32 drivers. Take the first 20 seconds to drive and scout. Weapons and loot unlock together. Cross under the wadi bridges, raid a rooftop and stay inside the moving eye. One life per driver. **M** opens the district map.

For a short match, move right to the **Sprint** arenas. Safat Airfield has a 150-second storm and room for up to 16 online. The compact arenas have a 12-second drive-only opening.

[Read the field guide, see the measurements and compare recordings](docs/LONG-ROAD.md).

Or try **Final Call**. Carry one driver through three rounds, score 20 points
and catch the last flight out of Kuwait. [Driver guide, weather and tournament rules](docs/DUST-CROWN.md).

## Graphics

Select **Settings → Graphics** on the title screen. The game saves your preset locally.
**Balanced** is the default. For split-screen or a slower GPU, try **Performance**.
It reduces distant detail, shadows and weather, and renders Forward+ 3D at 80% on each
axis while keeping the interface at full resolution. **Cinematic** adds screen-space
reflections, indirect lighting, volumetric fog and distant depth of field on Forward+.

[See the six arenas and compare presets](docs/GPU-CHECKLIST.md).

![Local playlist screen](docs/evidence/dust/Playlists.jpg)

## Kuwait districts

| Arena | Take the high line | Change the route |
|---|---|---|
| [Safat Airfield](docs/evidence/dust/Safat.jpg) | Jump the wing of the parked freighter to claim the hidden pickup. | Knock out a baggage shutter and run the service tunnels beneath the terminal. |
| [Shuwaikh Port](docs/evidence/kuwait/shuwaikh.jpg) | Scale the customs warehouse or jump the stacked containers. | Break the red hoist under the gantry. Its span drops between the roofs for 42 seconds. The tunnel underneath still works. |
| [Souq After Dark](docs/evidence/kuwait/souq.jpg) | Follow the woven ramps to the upper bridge and dive across the market. | Break the spice gate to cut east to west beneath both rooftops for 45 seconds. |
| [Mutla Ridge](docs/evidence/kuwait/mutla.jpg) | Climb the interchange or clear the highway in one jump. | Open the striped shutter beside the underpass for 45 seconds of access to the service route. |

The diamond on the combat radar changes from gold to cyan when a route opens.
The layouts are fictional. The landmarks and craft draw on Kuwait's working port,
Souq Al-Mubarakiya, winter camps, the Route 80 corridor and Al Sadu weaving.
On returning maps, try [Pearl Passage](docs/evidence/kuwait/corniche.jpg) under
the Corniche roof, the elevated oilfield run in Flare Field and the intake bridge in Desal Works.

## 965 Rush

Choose a starting venue on the top row of **Play** under **965 Rush**. Drive through the gold gates in order.
Cyan shows the next gate. Check the elevation cue and the route on the radar.
Each gate refills 24 Heat. Boost and powerslide work as in combat.
The clock measures every stage separately and sums three stages for the tour.

**R / Y** retries this stage, preserving earlier stages. **Enter / A** advances after a finish.
Medals appear in the playlist. Personal bests of up to three minutes save locally with
a 15 Hz replay. Your ghost can pass through you. It disappears when too close to see through.

![Racing over the night market](docs/evidence/kuwait/rush.jpg)

## Bounty

Select **Bounty** and any combat arena, or host **Bounty** in **Online**.
A regular knockout earns one point. Taking out the gold-crowned driver earns three.
The crown moves to the highest-scoring living driver with at least one point.
The first to ten wins. At time, points lead, then fewer deaths, then the lower player ID.

![A three-point knockout in Souq After Dark](docs/evidence/kuwait/bounty.jpg)

## Couch Clash

Choose **Couch Duel** or **Couch + Bots**, then pick an arena. First to five wins.
After two minutes the leader wins, with sudden death on a tied score.
**Enter / A** plays another round and **Tab / Y** rotates arenas. Both carry series wins.
The two seats use the Heatball driving layout below, with fixed keyboard bindings. Gamepad buttons follow Settings.

| Action | P1 | P2 | Gamepad |
|---|---|---|---|
| Primary | F or left click | U | LB / L1 |
| Rocket | G or right click | O | Y / Triangle |
| Special | E | Y | RB / R1 |
| Cycle | Q | H | D-pad left or right |
| Target camera | C | I | Right stick click |

![Couch Clash in the market](docs/evidence/kuwait/clash.jpg)

## Heatball

Drive the ball into the other team's net at Furnace Bay. First to five goals wins.
After three minutes, the team ahead wins and a tie goes to golden goal.
Look for the arrow under your score and the matching paint on your teammate.
The ball lights up in the colour of the last car to touch it.

- **Solo** puts you on cyan with one bot against two.
- **Versus** gives each driver a bot teammate and their own half of the screen.
- **Co-op** puts both local drivers on cyan against two bots.

![Two players at kickoff](docs/evidence/heatball-split.jpg)

| Action | P1 | P2 | Gamepad |
|---|---|---|---|
| Drive and steer | WASD | Arrows | Triggers and left stick |
| Jump, double jump or dodge | Space | L | A |
| Boost | Shift | K | B |
| Powerslide | Ctrl | J | X |
| Ball / chase camera | C | I | Right stick click |
| Air roll | Z / X | N / M | |

One connected pad goes to P2 in split-screen. Two pads follow the seat order.
A shared keyboard works too, subject to how many simultaneous keys the keyboard registers.

A touch earns Heat. Six glowing pads offer refills and come back after five seconds.
Try a bank shot off the angled boards or let your teammate take the kickoff and cover the goal.
A pass to a teammate who scores within six seconds earns an assist if the other side never touches the ball.
The results show goals, assists, touches and each driver's fastest ball hit in km/h.
Press **Enter** to rematch and keep the series score. **Esc** or **Start** opens the match menu.

## Afterburn and Safat Flight School

From the title, press **H** or **Square / X** and choose **Safat Flight School**.
Try five live drills with instant retries, from a level takeoff to dodging an incoming rocket.
The [combat guide](docs/AFTERBURN.md) includes gameplay clips and the weapon rack.

- Hold **W** through a jump to keep driving level. Release and press **W** in the air for pitch.
- Tap **Space** again with **W** held for a front flip, with a side direction for a dodge, or with no direction for a double jump.
- Turn at speed with **Ctrl** to earn Heat. Hold **Shift** to boost. Rockets spend the same Heat.
- The big weapon is on **E**. **Q** selects the first reserve. Look for the check mark or the cooldown in seconds.
- Choose **Motion Low** in Settings to turn off camera shake, speed zoom and screen streaks.

## Deathmatch

Pick an arena and car. First to 10 kills wins the local round, or lead the score after five minutes. The first 12 seconds are for positioning.
Use **WASD**, **Space**, **Ctrl** and **Shift** as above. Fire with the mouse buttons or **J/K**.
Use **Q** or the mouse wheel to cycle specials and **E** or middle click to fire one.
Look around with the mouse. **V** centers the camera and **Alt** frees the cursor for upgrades.
Your weapons follow the car's nose and target lock. The star marks a local driver signature.
See **Controls → Pickup Guide** for all twelve marks.

Drive over a wreck's brass salvage nut to earn two points. Spend on **1** armor,
**2** speed or **3** firepower. Hold **Alt** to click the tiles or use D-pad up, D-pad down and left stick click.
Tiers cost 2, 4 and 6. Upgrades survive a respawn and reset each round.
Offline bots collect and spend salvage too.

For [online play](docs/WINDOWS.md#host-and-join), one driver chooses **Online → Host Room** and
shares the code with **C** or **Square**. Friends paste it in **Online** and select **Join Room**.
The arena and mode follow the host. Choose cars and ready up with **Enter** or **Cross**.
**Find Open Game** searches public lobbies on the selected arena and mode.
An online match keeps running when you open the menu.
Heatball, Couch Clash and 965 Rush run locally. Deploy the updated server module for the new maps, pads and Dust Crown.

## Development

Headless (agent side, no GPU needed):

```bash
G=/workspace/tools/godot4.6/Godot_v4.6.3-stable_linux.x86_64
bash tools/ci_local.sh --keep                                    # all local checks and captures
$G --headless --path . --import                                  # build gate
$G --headless --path . -s tools/logic_test.gd                    # feel assertions, exit code = failures
$G --headless --path . -s tools/devtools_test.gd                 # dev-panel assertions
$G --headless --path . -s tools/combat_test.gd                   # combat assertions
$G --headless --fixed-fps 60 --path . -s tools/playlist_test.gd  # playlists, split-screen, goals, upgrades
$G --headless --fixed-fps 60 -s tools/rush_test.gd              # drives all 32 gates and checks replay
$G --headless --fixed-fps 60 -s tools/bounty_test.gd
$G --headless --fixed-fps 60 -s tools/clash_test.gd
$G --headless --fixed-fps 60 -s tools/visual_test.gd -- --quality=performance
$G --headless --path . -s tools/brawl_test.gd                    # bot free-for-all soak (45 s, 5 cars)
xvfb-run -a -s "-screen 0 1280x720x24" $G --path . \
  --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/shot.gd   # shot.png
$G --headless --path . -s tools/accel_probe.gd                   # what caps top speed (param sweep)
```

To render the gameplay clip, run Godot with a display and Movie Maker enabled.
The camera opens on the pitch, follows the bots through a kickoff, then cuts to split-screen.
The second driver starts late for the final kickoff.

```bash
$G --path . --rendering-method gl_compatibility --fixed-fps 24 --write-movie /tmp/Furnace.avi -s tools/heatball_clip.gd
```

For an arena take, replace the script with `-s tools/visual_clip.gd -- junkyard`.
Junkyard uses scripted driving inputs and a weakened opponent on the kicker lane.
`flare_field` and `furnace` use bot drivers. The split-screen take delays the second
driver. `corniche`, `desal` and `canyon` are camera passes with scripted level events.

For the Kuwait footage, use the same Movie Maker flags with `-s tools/kuwait_clip.gd -- rush`.
Other takes are `port`, `launch`, `jump`, `cut`, `market`, `bounty` and `clash`.
These are reproducible scenes with scripted inputs or bots. The hoist and tunnel
are triggered on cue. Bounty starts with a marked, weakened rival.

## Layout

```
main.tscn / main.gd           world, sun, sky, spawns car + camera + HUD
scenes/car/car.tscn            RigidBody3D + scripts/vehicle/car.gd
scripts/vehicle/car.gd         arcade car; handling tunables come from config/car_tuning.tres
scripts/combat/                weapons, health, damage, respawn
scripts/ai/bot_driver.gd       enemy bots
scripts/game/game_mode.gd      mode registry and shared round loop
scripts/game/modes/            combat, online, Couch Clash, Rush and Heatball rules
scripts/heatball/              ball, seat inputs, bots, cameras, boost pads and broadcast HUD
scripts/game/salvage.gd        local wreck drops and upgrades
scripts/ui/combat_hud.gd       combat HUD and screens
scripts/camera/chase_camera.gd spring chase cam, speed FOV, shake hook for M1 kills
scripts/ui/hud.gd              speed, heat bar, drift flag, control hint
scripts/world/junkyard.gd      procedural arena: ground, container ring, corridor, scatter, dunes
tools/shot.gd                  time-based capture (frame-based capture lies under software GL)
tools/logic_test.gd            driving assertions
tools/combat_test.gd           combat assertions
tools/brawl_test.gd            bot free-for-all soak
tools/accel_probe.gd           parameter sweep for whatever caps speed
```

## Driving Heat

Earn Heat by steering or holding powerslide during a drift. Coasting out of a slide gives no extra Heat.

## Historical measurements (headless, Godot 4.4)

| Check | Value |
|---|---|
| 0→92 km/h | 3.0 s |
| Top speed, 8 s full throttle | 144 km/h (asymptote ~155) |
| Handbrake drift, 1.5 s | 50° yaw, 16-20 m/s lateral slip, +29 Heat |
| Heat decay when idle | full meter drains in ~9 s |
| All feel assertions | 12/12 pass, exit 0 (logic_test) |
| Combat assertions | 17/17 pass, exit 0 (combat_test) |

## Playtesting notes

- `feat/integration` merges gameplay + art/audio: bots drive hero-car variants (VIPER toxic,
  RAZOR police, SCORCH raider, DUNE desert, JACKAL scrap) painted in their name colour; guns fire
  from the model's muzzle markers; all combat events play through AudioDirector.
- A stuck bot gets a respawn-style reset after 4.5 s with no progress (rare, but visible).
- Renderer note: agent frames run the Compatibility renderer under software GL (llvmpipe). Judge
  final look on the Windows GPU (Forward+); volumetric fog and SSAO only exist there.
