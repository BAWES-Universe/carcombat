# Junkyard Heat

Car combat in a Kuwait desert junkyard. Godot 4.4, built agent-first: every scene, script and
tuning constant lives in text so the agent can edit, run, see and verify without a person in the
editor.

Status: **M0 (feel prototype)** — box car, arcade raycast suspension, drift-charged Heat meter,
chase camera, procedural junkyard arena, HUD. No weapons yet (M1).

## Run it

Windows editor (your side):

1. Open `D:\Godot\carcombat` with `D:\Godot\godot.exe` (4.4 stable).
2. F5 to play. Controls: **W/S** throttle/brake-reverse, **A/D** steer, **SPACE** handbrake.

Headless (agent side, no GPU needed):

```bash
G=~/tools/godot4/Godot_v4.4-stable_linux.x86_64
cd /mnt/d/Godot/carcombat
$G --headless --path . --import                                  # build gate
$G --headless --path . -s tools/logic_test.gd                    # feel assertions, exit code = failures
xvfb-run -a -s "-screen 0 1280x720x24" $G --path . \
  --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/shot.gd   # shot.png
$G --headless --path . -s tools/accel_probe.gd                   # what caps top speed (param sweep)
```

## Layout

```
main.tscn / main.gd           world, sun, sky, spawns car + camera + HUD
scenes/car/car.tscn            RigidBody3D + scripts/vehicle/car.gd
scripts/vehicle/car.gd         ALL handling tunables (engine, steering, suspension, heat)
scripts/camera/chase_camera.gd spring chase cam, speed FOV, shake hook for M1 kills
scripts/ui/hud.gd              speed, heat bar, drift flag, control hint
scripts/world/junkyard.gd      procedural arena: ground, container ring, corridor, scatter, dunes
tools/shot.gd                  time-based capture (frame-based capture lies under software GL)
tools/logic_test.gd            driving assertions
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
| All feel assertions | 6/6 pass, exit 0 |

## Known gaps (deliberate, per plan)

- Everything is an untextured box; art pass is M3 (generated GLBs per `docs/design.md` contract).
- No weapons, damage, enemies, or FX yet (M1/M2).
- Renderer note: agent frames run the Compatibility renderer under software GL (llvmpipe). Judge
  final look on the Windows GPU (Forward+); volumetric fog and SSAO only exist there.
