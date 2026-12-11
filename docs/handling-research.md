# Handling research: Rocket League movement → Junkyard Heat (#34)

Goal from the owner: "I need it as fun to drive" as Rocket League, while keeping it a combat car.
This note covers the numbers we copied, how they map to our units, and where we deliberately
differ. The code is in `scripts/vehicle/car.gd` and `scripts/vehicle/handling_profile.gd`, the camera is in
`scripts/camera/chase_camera.gd`, and the proof is `tools/handling_test.gd`.

## Sources

- Jared Cone (Psyonix), *It IS Rocket Science! The Physics of Rocket League Detailed*, GDC 2018.
  It covers the arcade-first philosophy, Bullet with a custom raycast vehicle, a fixed 120 Hz step,
  "sticky" forces, custom ball-hit impulses, and server-authoritative input-replay netcode.
- RLBot wiki, *Useful game values*: https://wiki.rlbot.org/v5/botmaking/useful-game-values/
  Used for speeds, boost, braking and coasting, angular limits, and the turning-curvature fit.
- RLBot wiki, *The Physics of Jumping*: https://wiki.rlbot.org/v5/botmaking/jumping-physics/
  Used for the jump impulse, hold bonus, minimum hold, and sticky force.
- Sam Mish (RLUtilities), *aerial_control* and *ground_control*: https://www.smish.dev/rocket_league/
  Used for the air torque model (T·u + D·ω) and the speed-dependent curvature.
- HalfwayDead, *Rocket Science #14: Dodges explained*: https://rocketscience.fyi/know/videos/dodges
  Used for the dodge window, the 500 uu/s impulse, 0.65 s duration and vertical-speed cancellation.
- RocketSim constants (docs.rs/rocketsim): jump hold 1458.33 uu/s² for 3–24 ticks, and the ball-hit extra-impulse curve.
- Camera: the Liquipedia pro-settings aggregate, December 2026 (hone.gg): FOV 110, distance 270,
  height 100, angle −3, stiffness 0.35–0.45, swivel 4–6, ball cam on toggle, shake off.

## Unit mapping

RL uses Unreal units, where 1 uu = 1 cm. An Octane is about 118 × 84 × 36 uu (1.2 m long).
Our car is 4.45 m long, about 3.7× larger. If we mapped centimetres straight across, our car would
feel like a slow bus (RL's 1410 uu/s is only 51 km/h). We therefore scale lengths and speeds by
**S = 3.12**, which makes RL's 1410 uu/s drive cap equal our 44 m/s. **Times and angular rates stay
1:1**: a flip still takes 0.65 s and a full roll still runs at 5.5 rad/s. Per-tick RL factors are converted
from 120 Hz to our 60 Hz physics, which stays at 60 Hz as AGENTS.md requires. The test baselines
were measured at 60 Hz.

| Mechanic | Rocket League | Ours (×3.12 length, 1:1 time) | Where |
|---|---|---|---|
| Drive cap (throttle only) | 1410 uu/s | **44 m/s = 158 km/h** | `max_speed` |
| Boost cap / supersonic | 2300 / 2200 uu/s | **61.6 m/s = 222 km/h** (×1.4, not ×1.63) / flag at 95% | `nitro_speed_mult`, `supersonic` |
| Throttle accel | 1600 uu/s² at 0 → 160 at 1400 → 0 at 1410 | 26 m/s² at 0, ×(1−0.9·v/vmax), 0 at the cap → **0–100 km/h 1.85 s** | `accel_force` + `_apply_drive` |
| Coasting | −525 uu/s² | −5 m/s² (RL scaled would be −16; trimmed to keep combat momentum) | `coast_decel` |
| Braking | −3500 uu/s² | 32 kN ≈ −26 m/s² | `brake_force` |
| Car drag | none | 0.3·v² (was 0.85) | `drag_coeff` |
| Turn curvature | 0.0069/uu at 0 → 0.00088/uu at 2300 (piecewise) | same curve at the RL-equivalent speed, ×100/S → r = 4.5 m at rest, ≈10 m at 83 km/h | `curvature()` |
| Yaw response | effectively instant | the yaw rate reaches its target at 9/s and bleeds to 0 at 9/s on release | `turn_rate`, `straighten_rate` |
| Powerslide | lowers lateral friction | grip ×0.12, yaw target ×1.45 | `handbrake_grip_mult`, `powerslide_yaw_mult` |
| Sticky force | 325 uu/s² into the surface (≈ g/2), off for 3 ticks after a jump | 5 m/s² along the averaged wheel-contact normal, +10.5 m/s² on surfaces steeper than 40°, off for 0.05 s after a jump | `sticky_accel`, `wall_stick_accel` |
| Gravity | 650 uu/s² (≈ 5.5 car lengths/s²) | 9.8 on the ground, **×1.6 in the air** (15.7 m/s²) so arcs feel snappy rather than floaty | `air_gravity_mult` |
| Jump | +292 uu/s, then +1458 uu/s² held for 0.025–0.2 s | +5 m/s, then +25 m/s² held for 0.025–0.2 s → **3.06 m full, 1.17 m tap** | `jump_*` |
| Double jump | +292 uu/s within 1.25 s after the hold ends | +5 m/s, same window → **5.79 m** | `double_jump_impulse` |
| Dodge | 500 uu/s horizontal in the stick direction (backflip ~533), 0.65 s, vz damped 35%/tick after 0.15 s | 14 m/s (RL×S would be 15.6), back ×1.07, 0.65 s, same damping at 60 Hz → **+13.9 m/s measured** | `dodge_*` |
| Flip spin | capped at 5.5 rad/s | 5.5 rad/s; a back-stick input against a front flip cancels the pitch (flip cancel / half-flip) | `dodge_spin` |
| Air control | pitch 12.46, yaw 9.11, roll 38.34 rad/s²; damping 2.80 / 1.89 / 4.47 (pitch and yaw damping off at full input) | identical. **Measured pitch 12.46 rad/s², roll 5.5 rad/s** | `air_*` |
| Air throttle | 66.7 uu/s² | 2 m/s² | `air_throttle_accel` |
| Boost accel | 991.7 uu/s² ground, 1058.3 air | 24 kN / 1250 kg = 19.2 m/s² ground, ×1.067 air | `nitro_force`, `air_boost_mult` |
| Boost use | 33.3 boost/s from a 100 tank | **33.3 Heat/s** from the 100 Heat meter (Heat is our boost and ammo) | `nitro_heat_cost` |
| Speed cap behaviour | total speed clamped at 2300, so boost still steers velocity at the cap | same (`_clamp_speed`); this is what lets aerials climb at top speed | `car.gd` |
| Max spin | 5.5 rad/s | 5.5 rad/s | `air_max_spin` |
| Physics tick | 120 Hz | 60 Hz (unchanged; per-tick factors converted) | project |

### Deliberate differences, because it is a combat game

- **Boost cap ×1.4 instead of ×1.63.** Rockets fly at 52 m/s plus half the shooter's speed. At
  ×1.63 (72 m/s) a boosting car could outrun every rocket fired at it. At ×1.4 a chasing rocket still
  closes at about 20 m/s.
- **Air Heat comes only from launches.** Ramp and blast air still earns Heat (`heat_air_rate`), but
  an airtime that starts with a jump earns nothing, so hopping on the spot can't farm ammo.
- **Landing assist.** RL makes you land the car yourself. Ours eases the car's up-vector onto the
  surface normal within 3.2 m of the ground, as long as the car is under 100° off. It works at 30%
  strength while you're steering in the air, so style aerials still count and a sloppy landing in
  a gunfight doesn't cost you the fight.
- **Turtle recovery.** In RL you jump to pop off your roof. Ours does the same but always rolls the car
  back onto its wheels (`_recover`: 6.5 m/s up plus 7.5 rad/s roll). The old auto-righting teleport
  stays as a fallback after 3 s for the player and 1.5 s for bots.
- **Coasting is gentler** (5 vs a scaled 16 m/s²) so you can coast through a turn while shooting.

## Controls (combined layout)

Actions are added by `CarController.ensure_actions()` **only if the action doesn't exist yet**. If
#27 (gamepad, Muse) or #25 (rebinding) define the same action names in `project.godot`, theirs win.
Weapon actions are owned by combat/Muse; the suggestions below are only proposals.

| Action | Keyboard | Gamepad | Rocket League default |
|---|---|---|---|
| `drive_forward` / `drive_back` | W / S (↑/↓) | RT / LT | RT / LT |
| `steer_left` / `steer_right` (yaw in air) | A / D (←/→) | left stick X | left stick |
| `air_pitch_down` / `air_pitch_up` (dodge direction) | W / S | left stick Y | left stick |
| `jump` (double jump, dodge, turtle recovery) | **Space** (was handbrake) | A | A |
| `boost` | Shift | B | B |
| `powerslide` (+ free air roll in the air) | **Ctrl** | X | X |
| `air_roll_left` / `air_roll_right` | Z / X | unbound (pros put it on LB) | unbound |
| `cam_target` (target cam toggle, the ball-cam analogue) | C | R3 | Y |
| `cam_look_left/right` (swivel) | — | right stick X | right stick |
| machine gun (combat lane) | J / LMB | *proposed LB* | — |
| rocket (combat lane) | K / RMB | *proposed Y* | — |
| `special_fire` / cycle (existing) | E·L·MMB / Q·Tab | RB / D-pad | — |

There is one behaviour change for existing players: **Space is now jump and Ctrl is powerslide**.
The on-screen hints in `hud.gd` and `combat_hud.gd` are updated. Muse's `title_screen.gd` hint
(on `cargame/tm-ui` / `muse/title-screen`) still says "SPACE handbrake drift" and needs the same
one-line change.

## Camera

These are the RL pro defaults (FOV 110 horizontal, distance 270 uu = 2.3 car lengths, height 100,
angle −3, stiffness 0.35–0.45, swivel 4–6) mapped to our camera:

- `fov_base` is 74° vertical, which is about 106° horizontal at 16:9 (Godot keeps height). It widens
  with speed to 86°.
- Distance is 7.8 m (was 6.6) and height is 2.7 m. `stiffness` = 0.4 sets how far the boom stretches
  at speed (+21% at 60 m/s). `angle_deg` = −3.
- The camera heading is **yaw-only**, so flips, air rolls and dodges never roll or pitch the camera.
  It swings round at `heading_rate` = 7/s, uses the velocity direction while the nose points
  straight up or down mid-aerial, and feeds velocity forward so a 220 km/h aerial doesn't leave the
  camera trailing.
- **Target cam** (`C` / R3) keeps the nearest live enemy within 140 m in front of the camera with
  the car in the lower foreground, like RL's ball cam. With no enemy in range it falls back to the
  normal chase camera.
- The right stick swivels the camera up to 144° (`swivel_speed` = 5).
- The kill-cam (#22) is untouched and still takes over on death.

## For car soccer later (not implemented)

- Ball: radius 91.25 uu (×3.12 = 2.85 m), mass 30 vs car 180 (1:6), restitution 0.6, max speed
  6000 uu/s, spin capped at 6 rad/s, and linear drag of about 0.0305/s. Cars have no drag.
- RL adds a scripted **extra impulse** on every car–ball touch on top of the physics contact. The
  direction is ball − car with z × 0.35, and the magnitude scales with relative speed on a curve:
  0.65 at ≤500 uu/s, 0.55 at 2300, 0.30 at 4600. That's why hits feel powerful and consistent,
  and soccer should copy it.
- Netcode: Psyonix runs a server-authoritative 120 Hz simulation, with client prediction of your
  own car and input replay on correction. Everything above is deterministic per tick from the
  inputs (`throttle, steer, pitch, roll, jump, boost, powerslide`) plus the movement state
  (`jumped, has_flip, dodging, _dodge_t, _jump_hold_t, _flip_timer`). That is the snapshot a
  SpacetimeDB reducer or rollback buffer would need to carry.
