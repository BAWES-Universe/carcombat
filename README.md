# Junkyard Heat

Arcade car combat and 2v2 car soccer in Godot 4.6.3. Open `project.godot` and press **F5**.
Choose **Play** for the local playlists or **Online** to host or join a SpacetimeDB match.

![Driving through a knockout in the Junkyard](docs/evidence/visuals/Knockout.jpg)

## Graphics

Select **Settings → Graphics** on the title screen. The game saves your preset locally.
**Balanced** is the default. For split-screen or a slower GPU, try **Performance**.
It reduces distant detail, shadows and weather, and renders Forward+ 3D at 80% on each
axis while keeping the interface at full resolution. **Cinematic** adds screen-space
reflections, indirect lighting, volumetric fog and distant depth of field on Forward+.

[See the six arenas and compare presets](docs/GPU-CHECKLIST.md).

![Local playlist screen](docs/evidence/playlists.jpg)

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

## Deathmatch

Pick an arena and car. First to 10 kills wins the local round, or lead the score after three minutes.
Use **WASD**, **Space**, **Ctrl** and **Shift** as above. Fire with the mouse buttons or **J/K**.
Use **Q** to cycle specials and **E** to fire one.

Drive over a wreck's spinning gold salvage to earn two points. Spend on **1** armor,
**2** speed or **3** firepower. Click the tiles or use D-pad up, D-pad down and Y.
Tiers cost 2, 4 and 6. Upgrades survive a respawn and reset each round.
Offline bots collect and spend salvage too.

For [online play](server/README.md), choose the same server, database and arena on both clients.
**Create** hosts a free-for-all, **Teams** hosts team deathmatch and **Join** finds the newest open
lobby on that arena. Select a car and ready up. Leaving the menu open keeps the online simulation running.
Heatball runs locally. Online deathmatch on Furnace Bay requires the updated server map data.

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

## Layout

```
main.tscn / main.gd           world, sun, sky, spawns car + camera + HUD
scenes/car/car.tscn            RigidBody3D + scripts/vehicle/car.gd
scripts/vehicle/car.gd         arcade car; handling tunables come from config/car_tuning.tres
scripts/combat/                weapons, health, damage, respawn
scripts/ai/bot_driver.gd       enemy bots
scripts/game/game_mode.gd      mode registry and shared round loop
scripts/game/modes/            deathmatch, online and Heatball rules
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
