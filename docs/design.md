# Design decisions (locked)

- **Engine:** Godot 4.6.x stable (4.6.3 in CI; upgraded from 4.4.1 in Dec 2026, needed by the SpacetimeDB GDScript SDK).
- **Arena:** desert junkyard modelled on Kuwait — sand tones, low dusty sun, container walls,
  tire stacks, oil drums, concrete barriers, wreck shells, dune crests on the horizon.
- **Camera:** chase only. Free-look turret is deliberately out for M0; revisit after feel is proven.
- **Tone:** loud arcade, not grim. Big speed, big drift, readable hits.
- **Core thesis: the driving is the ammo.** Drifting, near-misses, airtime and ramming charge Heat;
  weapons spend it. Machine gun ≈ free, rockets cost real Heat, special costs everything.

## Research constraints (Rocket League study, full text at /home/bawes/games/research/rocket-league.md)

Rocket League's feel is an engineering claim — fixed 120 Hz tick, discrete collision, server
authority — and its readability is free because everything is the ball. A combat game gets neither
for free. Three findings bind our design:

1. **Heat must never be worth hoarding.** RL's boost only buys mobility, so holding it is strictly
   wasteful; damage-buying currency invites hiding and saving. Fix: **Heat is a mobility currency
   first and damage second** — it always powers a nitro boost, weapons spend the same pool, and it
   bleeds while sitting at cap. Fighting must pay: machine-gun hits also add Heat.
2. **We must answer "what hit me?"** Damage direction indicator, attacker marker, rocket smoke
   trails, impact sparks, per-weapon telegraphs. M1 is not done until a hit is attributable in one
   glance. This is the cost RL never had to pay.
3. **Every weapon is a force on a rigid body, never a stat roll or hitscan.** Rockets apply impulse
   to the target and recoil to the shooter; ramming is physics, not a damage formula. Depth then
   emerges from combinations the way air dribbles did — the devs never designed those either.

Also adopted: ~3 minute rounds with a hard clock and early leave; shared handling presets with
cosmetics as the only progression surface; a free-play sandbox with identical physics.

Physics tick: **measured 60 vs 120 Hz** with the same assertion suite — identical results (top 144.5
vs 144.6 km/h, 91 deg yaw in 2 s, same drift slip) at 0.83 s vs 1.16 s CPU (+40% physics cost). No car-level
feel gain, so it stays at 60 Hz; revisit at M1 when projectiles exist, because fast small bodies are what
tunnels at low tick rates.

## Rules that follow from the thesis

1. No downtime — ~3 minute rounds, instant respawn, death costs Heat and position, not a restart.
2. Every hit legible — one shared `Hit` signal (tracer, spark, flash, camera impulse, sound) so all
   weapons feel equally clear even when damage differs.
3. Destruction is gameplay — parts shed as damage and stay as cover; kills leave burning wrecks that
   remain as geometry.

## Asset contract (for M3 generated assets)

- glTF 2.0 binary (`.glb`), 1 unit = 1 metre, scale applied, pivot at origin on the ground plane,
  **-Z forward**.
- Cars ≈ 4.5 m long, ≤ 40k tris, one mesh per destructible part (`body`, `wheel_fl`, `door_l`, `gun`),
  PBR metallic-roughness, ≤ 2K textures.
- Props ≤ 10k tris; collision from a box/cylinder approximation, never the render mesh.
- Naming: `car_<name>_<part>.glb`, `prop_<arena>_<thing>.glb`, lowercase, under `assets/models/`.
- Pipeline: Flux turnaround sheet → Tripo (quad topology) / Meshy 7.1 (texture+rig) / Rodin Gen-2.5
  (hero) → Blender cleanup → GLB.

## Arena layout (M0 implementation)

- Ground 1200 m sand plane, container ring at r≈56 m with random stacking.
- Landing corridor along -Z from spawn (containers stacked two high at ±11/±13 m, tire stacks, drums,
  barriers, wrecks at 8–46 m) so the first seconds of play are never empty sand.
- 34 scattered props between r=16–48 m; 34 dune crests as half-buried scaled spheres at 210–460 m
  (boxes on the horizon read as flat plates — rejected).

## Milestones

| # | Deliverable | Acceptance |
|---|---|---|
| M0 | Feel: arena, box car, chase cam, drift + Heat | Human drives 5 min and says the car feels good ← **done, awaiting verdict** |
| M1 | Combat: MG + rockets (impulse, recoil), damage, health, kill, respawn, Heat-as-mobility | Kill within 30 s of engagement; a hit is attributable at a glance (direction + attacker); hoarding Heat measurably loses |
| M2 | Juice: explosion stack, tracers, hitstop, tire smoke, skid marks, damage smoke, engine fire | 10 s clip looks like a game |
| M3 | Art: one arena + one hero car from generated assets | GLBs hold 60 fps on the Windows GPU |
| M4 | AI: two opponents (chase / kite / flee-to-heal) | Human loses sometimes |
| M5 | Arena 2, round loop, results, menu; web build on R2 | Link can be sent to a friend |
