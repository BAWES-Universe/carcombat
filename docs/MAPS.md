# Maps (#33)

Every arena is data: a script `scripts/maps/<id>_map.gd` that `extends MapDef`, listed in
`MapRegistry.MAPS`. Game mode, bots and pickups read the loaded map; nothing is hardcoded to the
Junkyard any more.

| id | name | what it is |
|---|---|---|
| `junkyard` | Junkyard | Arena v2 (#23): the Crown (4-ramp platform, power missile on top), container islands, loop jumps. Dusk HDRI. r = 98 m. |
| `canyon` | Rust Canyon | Oil field in a red-rock canyon: the Spine (36 m causeway, ramps at the ends only, power missile in the middle), two mesas + two hoodoos splitting the ring into lanes, tank farms (one burning), pipelines, derricks, kickers. Procedural sky, midday light. r = 92 m. |
| `flare_field` | Flare Field | Oil field at last light (Holland / Hoover Dam inspired): open sand bowl, wall-ride berm, four jumpable hills with turbo, power missile between four destructible wellheads that burn when blown. r = 96 m. |
| `corniche` | Corniche | Gulf seafront (Paris / Casino City inspired): souq roof with the power missile, two end ramps, and the destructible Sea Tower that falls onto the roof as a third ramp. r = 94 m. |
| `desal` | Desal Works | Desalination plant (Hoover Dam / Black Rock inspired): sunken brine channel with the power missile at the bottom; two surge switches electrify the channel (warning, damage, launch). r = 94 m. |
| `furnace` | Furnace Bay | Floodlit harbour with cut corners, enclosed nets and an overhead ball stop. Ten free-for-all starts and four per team. Heatball uses the first two per side, named goal volumes, the centre ball spawn and the six Heat pads. |

Research and design rationale: `docs/map-research.md`.

## Hazards and landmarks (offline only for now)

- `scripts/world/destructible.gd` (`Destructible`): rockets / MG damage it, it swaps `intact` for a `wreck`, blasts nearby cars (credited to the breaker) and optionally rebuilds. Group `map_destructible`.
- `scripts/world/hazard_zone.gd` (`HazardZone`): idle -> warning -> active -> cooldown, triggered by driving on a plate or by an explosion next to it. Group `map_hazard_zone`.
- `scripts/world/arena_kit.gd` (`ArenaKit`): shared box/cylinder bodies, a smooth heightfield ground, bot detour helper.
- `map_test` breaks every Destructible and fires every triggered HazardZone. Online matches do not sync landmark or hazard state yet.

## Choosing a map

First match wins: `main.game_options["map"]` > CLI `-- --map=<id>` > `MapRegistry.select(id)` > `junkyard`.

```
godot --path . -- --map=canyon                       # play
godot --headless --path . -s tools/map_test.gd        # test every map (enforced in CI)
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
  --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/map_shots.gd -- --map=canyon --out=/tmp/shots --thumb
```

## API for menus (map select)

```gdscript
for def in MapRegistry.list():        # Array of MapDef, menu order
    def.id, def.display_name, def.description, def.thumbnail (res:// jpg 480x270), def.modes
MapRegistry.maps_for_mode("deathmatch")
MapRegistry.select("canyon")          # then (re)load main.tscn; or pass game_options {"map": "canyon"}
MapRegistry.current                   # the loaded MapDef at runtime
```

## MapDef schema

| field | meaning |
|---|---|
| `id` | stable lowercase string: registry key, CLI value, future network id |
| `display_name`, `description`, `thumbnail` | for the menu |
| `seed` | every bit of build-time randomness comes from this (deterministic build: checked by map_test) |
| `bounds_radius`, `kill_floor_y` | containment wall radius; below the kill floor a car is put back inside |
| `modes` | mode ids the map has data for. Only `deathmatch` is implemented today. |
| `spawns` | `[{id, pos, group}]`, group `ffa` / `team_a` / `team_b` |
| `player_start`, `bot_start(i)` | pre-round placement (rounds re-place everyone on spawns) |
| `pads` | `[{id, kind, pos}]`, kind = a `PickupField.KINDS` key |
| `waypoints`, `wander_ring` | bot wander hints (empty waypoints = wander in the ring) |
| `route(pos, goal)` | bot nav hint: point to steer at (ramps first, around rocks) |
| `zones` | optional, by name: `{type, pos, radius?, size?, team?}`; types `hill`, `flag`, `ring` (battle royale), `goal` (car soccer, team + box size), `ball_spawn` |
| `env` | sky / fog / sun / fill overrides (see `MapRegistry.build_environment`) |

`MapRegistry.load_map()` also adds a `Markers` node under the world with one `Marker3D` per spawn,
pad, waypoint and zone, named by its id, in groups `map_spawn`, `map_spawn_<group>`, `map_pad`,
`map_waypoint`, `map_zone` (zone fields copied to metadata).

## Multiplayer notes (SpacetimeDB later)

- A match row can carry just the map id; every client builds the same arena from it (fixed seed).
- Pickup state is addressable by pad id: `PickupField.slot_by_id(id)` and
  `PickupField.set_pad_ready(id, ready, seconds_left)` are the hooks a server-owned pad table would drive.
- Spawn choice is still local (`GameMode._spawn_for` uses randomness); a server would pick the spawn id.

## Adding a map

1. `scripts/maps/<id>_map.gd`: `extends MapDef`, fill data in `_init()`, build geometry in `build(parent)`
   (deterministic, colliders on layer 1, a body named `Ground` for the floor), optional `route()`.
2. Add the path to `MapRegistry.MAPS`.
3. `tools/map_test.gd` must pass (spawns/pads/waypoints clear of solids, short brawl with no stuck bots).
4. Add a view to `tools/map_shots.gd`, run it with `--thumb`, look at the frames.
