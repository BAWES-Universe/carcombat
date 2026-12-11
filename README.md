# Junkyard Heat

Car combat in a Kuwait desert junkyard. Godot 4.6, built agent-first: every scene, script and
tuning constant lives in text so the agent can edit, run, see and verify without a person in the
editor.

Status: **M1 (combat)** — arcade raycast suspension, drift-charged Heat meter with nitro on Shift,
chase camera, junkyard arena closed by a boundary wall, machine gun + rockets as physics impulses,
health, death and respawn, 4 enemy bots, deathmatch rounds (first to 10 kills or 3:00) with
start/results screens and a combat HUD (damage direction, kill feed, scoreboard).
(This branch is the gameplay lane; hero car, audio and arena art live on `feat/art-audio`.)

## Run it

Windows editor (your side):

1. Open `D:\Godot\carcombat` with Godot 4.6.x stable (4.6.3 in CI; download from godotengine.org). Opening in 4.6 upgrades the project once; do not open it in 4.4 again.
2. F5 to play, then ENTER to start the round. Controls: **W/S** throttle/brake-reverse, **A/D**
   steer, **SPACE** handbrake, **LMB/J** machine gun, **RMB/K** rocket (costs Heat), **SHIFT** nitro
   (burns Heat), **R** restart round.

Headless (agent side, no GPU needed):

```bash
G=/workspace/tools/godot4.6/Godot_v4.6.3-stable_linux.x86_64
cd /mnt/d/Godot/carcombat
$G --headless --path . --import                                  # build gate
$G --headless --path . -s tools/logic_test.gd                    # feel assertions, exit code = failures
$G --headless --path . -s tools/devtools_test.gd                 # dev-panel assertions
$G --headless --path . -s tools/combat_test.gd                   # combat assertions
$G --headless --path . -s tools/brawl_test.gd                    # bot free-for-all soak (45 s, 5 cars)
xvfb-run -a -s "-screen 0 1280x720x24" $G --path . \
  --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/shot.gd   # shot.png
$G --headless --path . -s tools/accel_probe.gd                   # what caps top speed (param sweep)
```

## Layout

```
main.tscn / main.gd           world, sun, sky, spawns car + camera + HUD
scenes/car/car.tscn            RigidBody3D + scripts/vehicle/car.gd
scripts/vehicle/car.gd         arcade car; handling tunables come from config/car_tuning.tres
scripts/combat/                weapons, health, damage, respawn
scripts/ai/bot_driver.gd       enemy bots
scripts/game/game_mode.gd      deathmatch round loop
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

## Design rule enforced in code

Heat is only earned while the player is doing something (`handbrake or |steer| > 0.15`) and only
when the car is sliding. Passive speed earns nothing, and coasting out of a slide pays nothing —
otherwise the meter rewards the player for letting the car spin unattended.

## Measured (headless, Godot 4.4)

| Check | Value |
|---|---|
| 0→92 km/h | 3.0 s |
| Top speed, 8 s full throttle | 144 km/h (asymptote ~155) |
| Handbrake drift, 1.5 s | 50° yaw, 16-20 m/s lateral slip, +29 Heat |
| Heat decay when idle | full meter drains in ~9 s |
| All feel assertions | 12/12 pass, exit 0 (logic_test) |
| Combat assertions | 17/17 pass, exit 0 (combat_test) |

## Known gaps (deliberate, per plan)

- `feat/integration` merges gameplay + art/audio: bots drive hero-car variants (VIPER toxic,
  RAZOR police, SCORCH raider, DUNE desert, JACKAL scrap) painted in their name colour; guns fire
  from the model's muzzle markers; all combat events play through AudioDirector.
- A stuck bot gets a respawn-style reset after 4.5 s with no progress (rare, but visible).
- Renderer note: agent frames run the Compatibility renderer under software GL (llvmpipe). Judge
  final look on the Windows GPU (Forward+); volumetric fog and SSAO only exist there.
