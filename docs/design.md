# Design decisions (locked)

- **Engine:** Godot 4.4 stable (matches the Windows editor already installed at `D:\Godot`).
- **Arena:** desert junkyard modelled on Kuwait — sand tones, low dusty sun, container walls,
  tire stacks, oil drums, concrete barriers, wreck shells, dune crests on the horizon.
- **Camera:** chase only. Free-look turret is deliberately out for M0; revisit after feel is proven.
- **Tone:** loud arcade, not grim. Big speed, big drift, readable hits.
- **Core thesis: the driving is the ammo.** Drifting, near-misses, airtime and ramming charge Heat;
  weapons spend it. Machine gun ≈ free, rockets cost real Heat, special costs everything.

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
| M1 | Combat: MG + rockets, damage, health, kill, respawn | Kill within 30 s of engagement, hits readable |
| M2 | Juice: explosion stack, tracers, hitstop, tire smoke, skid marks, damage smoke, engine fire | 10 s clip looks like a game |
| M3 | Art: one arena + one hero car from generated assets | GLBs hold 60 fps on the Windows GPU |
| M4 | AI: two opponents (chase / kite / flee-to-heal) | Human loses sometimes |
| M5 | Arena 2, round loop, results, menu; web build on R2 | Link can be sent to a friend |
