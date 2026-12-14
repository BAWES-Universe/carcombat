# Junkyard Heat: SpacetimeDB server

This is the online multiplayer back end for the game, built as a Rust SpacetimeDB module in `carcombat/`. It follows
[docs/MULTIPLAYER-PLAN.md](https://github.com/BAWES-Universe/carcombat/blob/cargame/multiplayer-plan/docs/MULTIPLAYER-PLAN.md):
- **Each client owns its own car's movement.** The server only sanity-checks it.
- **The server decides the match:** hits, damage, kills, score, pickups, salvage, respawns and the clock.

Godot skips this folder (`.gdignore`). The online client uses the GDScript SDK
`plaught-armor/Godot-SpacetimeDB-SDK`. Local playlists, including Heatball, run without a server.

| | |
|---|---|
| SpacetimeDB | **2.18.0** (CLI + `spacetimedb` crate `2.18.*`). The SDK needs 2.10.2 or later |
| Language | Rust (edition 2024), built to `wasm32-unknown-unknown` |
| Modes | `deathmatch`, `team_deathmatch`, `bounty`, `royale` (Dust Crown), `duos` (Dust Duos) and `heatball`. Wafra and Jal support up to 32 drivers in both survival modes. |
| Maps | `junkyard`, `canyon`, `flare_field`, `corniche`, `desal`, `furnace`, `shuwaikh`, `souq`, `mutla`, `safat`, `wafra`, `jal` (`src/map_data.rs`, generated from the game's `MapRegistry`) |

## Run it locally

```bash
curl -sSf https://install.spacetimedb.com | sh -s -- -y        # CLI + standalone server (free)
rustup target add wasm32-unknown-unknown
cd server/carcombat
cargo test                                   # rules / validation / scoring unit tests
spacetime start                              # local server on :3000 (separate terminal)
spacetime publish carcombat -s local --delete-data=never --yes=migrate   # build + publish
spacetime call -s local -- carcombat create_match '"junkyard"' '"deathmatch"' 10 300
spacetime sql carcombat "SELECT * FROM game_match" -s local
spacetime logs carcombat -s local -f
cd ../..                                      # repo root
bash server/smoke_test.sh                     # legacy smoke on its own in-memory server (:3077)
bash server/smoke_test.sh --launch            # fleet, discovery and combat limits (:3117)
bash server/smoke_test.sh --public            # admission and cleanup (:3087)
LOBBY_SOAK=1 bash server/smoke_test.sh --public   # add an unscaled lobby timeout + reconnect
bash server/smoke_test.sh --royale            # 16- and 32-driver Dust Crown suite (:3097)
WAFRA_SOAK=1 bash server/smoke_test.sh --royale    # add a full unscaled storm against 32 parked cars
PREVIOUS_WASM=/absolute/path/old.wasm bash server/smoke_test.sh  # verify a profile survives a local update
```

Put `--` before the arguments when they include negative numbers (`spacetime call -s local -- db reducer -3 ...`).

### Publish to Maincloud later

The [Windows owner kit](../docs/WINDOWS.md#database-owner-only) includes a prebuilt module and
a confirmation prompt. For a source deployment from `server/carcombat`, review the target first.

```bash
spacetime login                                   # spacetimedb.com account (GitHub sign-in)
spacetime publish junkyard-heat -s https://maincloud.spacetimedb.com --no-config --delete-data=never
```

[Online rivals](../docs/ONLINE-RIVALS.md) adds a public room policy, private simulation tables
and a creation reducer. Existing table layouts and reducer signatures stay intact.
Publish the module in place, then distribute the matching client with the updated bindings.
See the [Steam Playtest operations guide](../docs/STEAM_PUBLIC.md) for deployment gates and remaining risks.
The smoke test's optional `PREVIOUS_WASM` step publishes a previous build to a disposable
database, creates a profile, publishes this version and checks that profile still exists.

Portable builds use `https://maincloud.spacetimedb.com`, database `junkyard-heat`. Official Steam Playtest and release channels use [separate locked databases](../docs/STEAM_ACCOUNT.md). Schema changes that
break existing data need a reviewed migration. Additive columns with `#[default]` are safe.
For a self-hosted server, run `spacetimedb-standalone` on a VPS (for example in the Gulf) behind TLS, then
`spacetime server add`. See "Open decisions" below.

## High Tide combat

Finish active matches, publish once with `--delete-data=never`, then ship the
matching Godot client and bindings. These changes add tables and reducers.
They leave profiles, unlocks, existing table layouts and reducer arguments
intact. Refresh the server navigation bake included in the binary by deploying
this build even if the old module already supports the Garage.

Each combat seat gets its own [signature](carcombat/src/signatures.rs),
including both local seats when connected online. The server resolves the
driver from the Garage choice or AI slot. Heatball has no signatures.
One life holds 65 points. Enemy health lost earns charge up to the remaining
health, excluding signature damage. A successful Power pickup adds 25.
Winning the rotating supply pad fills the meter. Ordinary Heat pads do not.

Subscribe to `signature_state` filtered by match. Send the next sequence
number to activate. The server checks ownership, life, opening truce, freeze,
charge, shared weapon recovery and the driver-specific preconditions.
A rejected request leaves charge intact. A new life resets charge and
cancels any pending pulse but retains the sequence number.

| Signature | Server effect at base stats |
|---|---|
| Red Tide | 34 damage within 16 m |
| Ghost Run | Refill Heat and guard for 2 s |
| Drydock | Recover up to 30 health and guard for 1 s when missing at least 20 health |
| Sirocco | 14 damage and a stronger push within 20 m |
| Whiteout | 8 damage and a 1.15 s stun within 17 m, respecting freeze immunity |
| Black Rain | 19 damage within 18 m, recovering up to 25 health from actual damage |

Guards apply immediately. An offensive cast needs an exposed rival. It
marks a fixed point for 650 ms. A private one-shot timer checks occupants,
teams, shields and static cover again at resolution. A driver can leave the
area, break sight or shield before impact. Wrecking the caster interrupts it.
The server applies damage and emits `damage_event` rows with weapon
`special`. No client hit report can name a target or claim this damage.
Server pilots predict travel over the warning interval and use the same
activation path as humans. The server moves AI cars during knockback.
Human drivers still simulate their own movement and apply the impulse on
damage delivery. The cover test uses the baked navigation layers, so it
cannot reproduce every dynamic Godot collision.

## Shared Garage

The original Garage update kept the Ridge Run schema. High Tide needs the new
bindings above. Clients predating the Garage know only the first three factory
choices and can display the wrong driver.

Each local player calls `choose_car` on their own session while the match is in the lobby.
The server checks the complete identifier against [the generated roster](carcombat/src/roster.rs),
writes it into `match_player.car_variant`, and clears that seat's ready flag.
Old `balanced`, `speed` and `armor` identifiers still select Ghalia, Mishal and Rashed.
The remaining factory identifiers are `desert`, `police` and `toxic`. Paint uses a driver
ID with the finish suffix, e.g. `hero_pearl` or `police_night`. A finish grants no stats.
Unlocks are local cosmetics. The module validates allowed combinations but cannot verify
local progression. AI seats still use the original three chassis and identify their driver
by slot.

The server assigns the same three combat chassis to players and pilots. Heatball always
uses the standard chassis for health and speed validation. A pickup or a revive in
combat uses the selected chassis regardless of finish.

Append a driver to [CarRoster.CARS](../scripts/ui/car_roster.gd) to preserve saved story
indices. Regenerate the checked-in server roster after a driver or chassis change.
Run both commands from the repository root with an imported Godot project.

```sh
godot --headless --path . -s server/tools/export_roster.gd
godot --headless --path . -s server/tools/export_roster.gd -- --check
```

## Opening and respawns

The countdown lasts three seconds. Cars stay on the grid. The server distributes starts
across the field, then turns each car away from easy locks. Once Live, drivers get 12 seconds
to position, or 20 seconds in survival on Wafra or Jal. Use `game_match.state_changed_at` as
the start of the rollout. The authoritative match clock includes this window.
Movement is open. Fire, hit, ram, pickup, salvage and environment calls return `opening truce`.
A fall or deliberate forfeit still counts. On custom test clocks shorter than the truce
the entire round runs without combat.

Respawns and late arrivals avoid overlap, then prefer starts outside opponents' 26° aim
cones out to 150 m. The server treats obstacles as transparent. If escaping every sightline
is impossible, or the nearest driver is within 12 m, the shield lasts four seconds instead
of 1.5 seconds.

## Dust Crown online

Choose **Online**, select Dust Crown and an arena, then share the lobby code before everyone
readies up. Wafra Frontier and Jal Al-Zor both support 32 seats. Wafra has 141 pickups
across a 1,050 m radius. [Jal](../docs/JAL.md) has 144 across a 1,400 m radius.
Smaller sprint arenas use up to 16 seats across all spawn groups.
The roster locks at countdown. If a player explicitly leaves during countdown and only one
driver remains, the server returns to the lobby and clears Ready. A dropped connection
keeps the seat for reconnect. During play the parked car can still take hits and storm damage.
Leaving a live match deliberately counts as a forfeit. A wreck cannot rejoin for a second life.

The server checks accepted car positions once per second. The seed picks a turn toward
one of eight districts on Jal. Wafra mixes four straight routes with arcs to four yards
around the market. The smaller arenas use four cardinal directions. The eye and radius follow
[`royale.rs`](carcombat/src/royale.rs) and [the Godot storm curve](../scripts/game/storm_rules.gd).
The seven-minute storm on both large maps holds until second 60, pauses at 72%, 42% and
19% radius, then contracts through 4.5% at second 400 to zero at 420. Damage starts at
2 HP/s, rising to 5 at second 165, 10 at 275 and 20 at 355. Smaller sprint arenas retain
a 150-second timer, with 20 seconds before the first contraction and two pauses. Sprint
damage rises from 5 HP/s to 10 at 65 seconds and 20 at 105 seconds.
Both large maps run four supply contests in Dust Crown and Dust Duos, at seconds
28–78, 100–160, 180–240 and 270–320. The seed selects different Heat pads inside the
safe zone at each window's end. The existing pickup transaction arbitrates claims.
Armor upgrades, shield pads and jumping do not prevent exposure. A custom time limit scales
the closure and phase changes. Damage ticks still occur every second.

One life per driver. The last survivor wins immediately. If several cars survive at time,
higher health wins, then more KOs, then lower seat ID. The same order breaks simultaneous
storm eliminations. During play `match_player.score` is zero until elimination, then stores
negative place. Survivors receive their final places at Results. The winner has score `-1`.
Use `kills` for KOs and `winner_mp` for the official result. The server uses the existing
match timer and event tables. No public schema or binding changes are needed.

### Regenerate map data

After any change to a map's spawns, pads, bounds or modes:

```bash
godot --headless --path <game checkout> -s "$PWD/server/tools/export_maps.gd" -- --out="$PWD/server/carcombat/src/map_data.rs"
```

After terrain, obstruction or static collision edits, rebuild and verify navigation
from the repository root. Use the same Godot release as the client and CI.

```bash
godot --headless --path . -s server/tools/bake_rival_nav.gd
godot --headless --path . -s server/tools/bake_rival_hazards.gd
godot --headless --path . -s server/tools/bake_rival_nav.gd -- --check
godot --headless --path . -s server/tools/bake_rival_hazards.gd -- --check
(cd server/carcombat && cargo test --release --locked rival_nav -- --nocapture)
```

Commit the generated `src/nav` surveys with the map data. Cargo generates the large-map
routing index in its build directory and embeds it into the module. A rival can query a
next crossing across the entire map, but only searches individual cells in its current
96 m sector. Roads and decks are separate layers. The release test drives a planner
probe from each start to each pad in 1 m steps. It reports extra climbing distance
separately. The debug test samples one pad per start. These checks cover static
routes. Actual steering, driver decisions and moving obstacles need live tests.

Drain existing matches before publishing changed map data. Publish the server with
`--delete-data=never` and distribute the matching client build together. Existing
match rows retain the previous pad layout until those matches close.

## Schema

All tables are `public` unless marked private. They are readable by every client for now; see the risks section.

**Persistent**
| table | key | columns |
|---|---|---|
| `player` | identity | name, online, xp, level, current_match (Option), equipped_paint, created_at |
| `unlock` | id | owner, item_id, unlocked_at. Cosmetic unlocks from XP levels |

**Per match**
| table | key | columns |
|---|---|---|
| `open_room` | match_id | Indexed playlist, Lobby only. Match by number reads game_match directly |
| Operations (private) | slot or identity | fleet_limits, directory_ready, host_meter. See [Steam Playtest operations](../docs/STEAM_PUBLIC.md) |
| Steam career (private) | policy or seat | steam_gate, steam_socket, steam_participation. See [account setup](../docs/STEAM_ACCOUNT.md) |
| `motion_debt` (private) | mp_id | Outstanding jitter allowance for this spawn |
| `rival_room` | match_id | bot_count (minimum total), bot_skill (0–2), bot_coop |
| AI simulation (private) | per match, seat, object or flight | rival_clock, pilot, absent, departed, substitute_score, rival_flight, rival_exposure |
| `game_match` | id | map_id, mode_id, state `Lobby → Countdown → Live → Results → Finished`, host, seed, kill_target, time_limit_s, min/max_players, state_changed_at, phase_ends_at, winner_mp, winner_team |
| `match_player` | id ("mp id") | match_id, identity, name, team (0 FFA, 1/2), car_variant, ready, connected, alive, health, heat, kills, deaths, score, salvage, ammo_{homing,napalm,power,mines,freeze}, shield_until, frozen_until, respawn_at, spawn_id, last_*_at cooldowns |
| `car_state` | mp_id | match_id, owner, pos x/y/z, rot quaternion qx/qy/qz/qw, vel vx/vy/vz, client_tick, updated_at, **spawn_seq**, **correction_seq** |
| `signature_state` | mp_id | match_id, charge, variant, cast_seq, fixed origin x/y/z, cast_at, resolves_at, pending |
| `pickup_pad` | id | match_id, pad_id (map id such as `power_1`), kind, pos, respawn_s, ready, respawn_at, last_taken_by |
| `fire_event` | id | match_id, shooter_mp, shot_id (client-chosen), weapon, origin, dir, target_mp, fired_at. Swept after 10 s or the end of the hit window, whichever comes later |
| `damage_event` | id | match_id, attacker_mp, victim_mp, weapon, amount, at. Kept 10 s, for hit markers and damage numbers |
| `kill_event` | id | match_id, killer_mp (None = arena/suicide), victim_mp, weapon, pos, at. Kill feed, kept as history |
| `salvage_drop` | id | match_id, pos, amount. Dropped by every wreck |
| `car_upgrade` | mp_id | match_id, armor, speed, firepower (0–3). Per match, so it resets every match |
| `mg_pose` *(private)* | id | Accepted poses from the last 775 ms of updates under an active MG burst, indexed by shooter and sample time. Up to 26 rows per driver, cleared at respawn and match cleanup |
| `hit_ledger` *(private)* | id | fire_id, victim_mp, dealt. Enforces the per-shot damage cap |
| `oil_exposure` *(private)* | id | fire_id, victim_mp, first_at, paid. Limits Napalm ignition and burn cadence per pool and driver |

**Schedules** (private): `match_timer` (CountdownDone / TimeLimit / ResultsDone, one-shot), `pad_timer`
(pad re-arm), `respawn_timer`, `signature_timer` (one per offensive cast), `housekeeping_timer` (every 5 s, prunes old events and disconnected lobby seats). Scheduled reducers
refuse to run unless the caller is the database itself.

## Reducers

| reducer | args | what it does / checks |
|---|---|---|
| *(connect)* | | creates `player` ("Driver-xxxx", level 1, `paint_stock`). Marks online and re-flags the match seat connected |
| *(disconnect)* | | marks offline / seat disconnected. Keeps the seat, car and score through the round. In Lobby only, disconnected seats expire after 180 s |
| `set_name` | name | 256 bytes of input, trimmed, at most 20 characters after control and bidi override filtering. Updates profile and active seat only |
| `equip_cosmetic` | item_id | must be in your `unlock` rows |
| `create_match` | map_id, mode_id, kill_target, time_limit_s | the map must exist and the mode must be implemented and supported by the map. 0 uses the default (10 kills / 300 s, or Dust Crown at 420 s on Wafra and 150 s elsewhere without a kill target). Creates the pads and seats the host |
| `create_rival_match` | map_id, mode_id, bot_count, bot_skill, bot_coop | Default clock and kill target. Seats ready AI up to the total grid size. Co-op requires team_deathmatch and 4, 6 or 8 seats. |
| `join_match` | match_id | Free seat in an open match, with no other active match. During Countdown only existing seats reconnect. Up to 8 players with team auto-balance and drop-in spawning, or 32 in survival on Wafra and Jal and 16 in sprints with seats locked at countdown |
| `leave_match` | | In AI rooms, refill unless Dust Crown is live or the round is over. In human-only rooms retain the original live scoreboard seat. Close when everyone leaves and remove unplayed rooms. |
| `choose_car` | match_id, car_variant | [Shared Garage](#shared-garage) driver and finish, lobby only. The server owns health and speed limits. |
| `set_ready` | match_id, ready | when at least 2 players are seated and all are ready: everyone spawns, state → Countdown (3 s) → Live |
| `update_car_state` | match_id, x,y,z, qx,qy,qz,qw, vx,vy,vz, client_tick | movement validation (below) |
| `fire_weapon` | match_id, shot_id, weapon, ox,oy,oz, dx,dy,dz, target_mp? | Live, alive, not frozen, unique shot_id, muzzle within 8 m of your car, cooldown, ammo (specials) / heat 20 (rocket) |
| `activate_signature` | match_id, cast_seq | Request a [driver signature](#high-tide-combat) with the current seat's cast_seq + 1. No aim, origin, damage or target arguments. |
| `report_hit` | match_id, shot_id, victim_mp, damage | the shot is yours, the victim is alive and not shielded, no team kill in TDM, hit validation (below), then damage → kill → score → respawn → win check |
| `report_ram` | match_id, victim_mp, closing_speed | cars within 9 m, horizontal closing speed > 10 m/s, attacker thrust ≥ 6 m/s, cap 30, 1 s cooldown |
| `report_self_destruct` | match_id | your car died to the arena. Counts as a suicide (−1 in DM) |
| `claim_pickup` | match_id, pad_id | Live, alive, pad ready. The accepted car pose must be within 5 m horizontally and from 1 m below to 4.2 m above the pad (5.55 m above Power). **First valid claim wins**. Later claims get `pad not ready`. |
| `collect_salvage` | match_id, drop_id | within 5 m. First one wins (the row is deleted) |
| `buy_upgrade` | match_id, stat | `armor` / `speed` / `firepower`, max level 3, cost 2/4/6 salvage |

Drivers and server pilots collect by crossing a 3.4 m radius around the badge, up to 3.8 m above
the floor or 4.75 m for the large Power badge. This includes the underside of the car during jumps.
Godot checks solid cover before proposing a pickup. The server allows for movement between 20 Hz
poses and checks distance and height against its last accepted pose. It does not simulate Godot's
collision meshes. Fast cars send their claim immediately after the next pose on the same connection.
If the server reports the car too far away, the client retries once with a newer pose within 100 ms of driving.
Server pilots use their actual driven segment without the network allowance.

Heat adds 45, repair adds 35 health and shield grants at least 3 seconds of protection.
Weapon pads add one magazine (homing 4, napalm 3, power 1, mines 3, freeze 2).
Only homing can stack two magazines. Repair and weapon pads stay armed when the driver is full.
Upgrades per level: armour
−8 % damage taken, firepower +6 % to the per-shot cap, speed +5 % to the speed cap.

## Validation rules (anti-cheat)

See `src/rules.rs` and `src/mg_history.rs` for validation constants and unit tests.

- **Movement:**
  - Updates closer together than 30 ms are dropped, and stale `client_tick`s are ignored.
  - The allowed move is `75 m/s × speed_upgrade × dt + 4 m`, with dt capped at 1 s so a silent client can't bank a teleport. The 4 m reserve is shared across successive packets. Driving within budget refills it.
  - Up to 3× the allowed move, the position is **clamped**. Beyond that it is **rejected** and the car stays put. Both bump `correction_seq`.
  - Velocity is clamped to the cap. Positions are kept inside the arena wall (+6 m) and above the kill floor (−10 m). NaN is rejected.
  - During the countdown pose updates are ignored. A frozen car gets 30 % of the cap.
- **Rams** use the horizontal line from attacker to victim. The server clamps the claimed closing speed to their relative velocity along that axis plus 3 m/s. Damage is `0.62 × (closing − 10)` times the attacker's share of closing speed, adjusted by the square root of the base-health ratio (0.8–1.25) and up to a 25% side-impact bonus. Equal cars closing head-on at 44 m/s each take 24.18 damage. Physics mass and driving stay unchanged.
- **Shots:** cooldowns use 85 % of the game's values to allow for jitter (MG burst 0.9 s, rocket 0.7 s, pickups 0.45–1 s). Pickups need ammo. Rockets cost Heat and the server credits 10 Heat/s of regen. A signature starts a shared 0.8 s pickup recovery.
- **Hits** are checked against the shot's origin and direction and the victim's **last server-accepted** position:
  - The shot is at most the weapon's flight/fuse time old, plus 0.6 s.
  - The victim is within range plus 12 m.
  - Aim depends on the weapon type:
    - Ray weapons: the victim is within a cone around the ray (MG 8°, rocket 12°), with a minimum lateral margin for splash. MG rounds later in a burst may instead be within 30° of the shooter's current nose, from its current position (the game's own MG aim assist locks at 26°).
    - A sharp turn may also put a legitimate mid-burst hit outside the current cone. If both aim checks fail, the server retries the same 30° check once from the accepted pose closest to the estimated emission time. It matches the shooter's burst timestamp and spawn sequence, accounts for the projectile's 200 m/s speed and inherited car velocity, and allows a 75 ms timing error. It does not search for a favourable angle. The existing age, range and shared damage limits apply. Only accepted movements within a 0.95 s MG burst produce samples. This adds a private table with no changes to the Godot protocol.
    - Napalm uses the recorded direction, 54 m/s launch speed, 32 m/s² gravity and 1.45 s flight limit. The server samples the arc up to the elapsed time plus clock allowance, accepting a short spill to the floor within 12 m below impact. This bounds plausible hits on slopes and decks without a server-side replica of Godot physics. The shared cap covers both the splash and the pool. A private exposure ledger limits ignition to once per pool and enforces the burn cadence. See [napalm.rs](carcombat/src/napalm.rs) for amounts and jitter allowance.
    - Guided weapons (homing, power, freeze): the victim is within a 60–75° cone beyond 15 m.
    - Mines: the victim is within 10.5 m of where the mine was dropped.
  - An MG burst shares 17 base damage across **all** victims. Reports under 1 are rejected. Rocket (48), homing (26), power (72) and mines (32) have per-car ceilings. Only one vehicle can take direct impact above splash damage. Napalm (57) and freeze (6) have per-victim ceilings.
  - Repeated MG or burn reports can only use the remaining damage allowance. Rocket, power, homing and mine hits settle in a single report per car.
- **Not checked yet:** line of sight for human hit reports, general projectile travel times beyond the MG pose estimate, and a client lying about its own position within the speed envelope. See the risks section.

## Godot client (implemented, step 3)

| Piece | File |
|---|---|
| SDK (MIT, v3.0.0) | `addons/SpacetimeDB/` |
| Generated bindings | `spacetime_bindings/` (regenerate below) |
| Connection, create/join, reducer calls | `scripts/net/net_session.gd` |
| Server-authoritative hits/pickups/score | `scripts/net/network_authority.gd` |
| Online deathmatch (send, snap, interpolate, rows) | `scripts/game/modes/online_mode.gd` |
| Front end | Online defaults to Maincloud. Host Room creates an open lobby. Join Room loads the exact match by numeric ID and follows its map and mode. Find Open Game looks for the newest lobby on the selected arena. For local development choose Server → Local → Save. |

Two-client smoke test against a local server (not in CI yet, it needs `spacetime start`):

```bash
spacetime start &                                   # :3000
(cd server/carcombat && spacetime publish carcombat -s local --yes)
godot --headless --path . -s tools/friend_smoke.gd  # exact code, wrong code, arena switch and reconnect
bash tools/online_smoke.sh 25                       # host + join, both headless, exit = failures
MODE=team_deathmatch bash tools/online_smoke.sh 45  # two teams
MODE=bounty MAP=shuwaikh bash tools/online_smoke.sh 105
```

To check speed upgrades on Furnace Bay, start the following clients in separate terminals with
a local `carcombat` database. Both should report the same server-issued purchase. Append
`--teams` after the argument separator on both commands to exercise team spawns.

```bash
godot --headless --path . -s tools/online_salvage_test.gd --
godot --headless --path . -s tools/online_salvage_test.gd -- --join
```

**Regenerate bindings** after any schema change (server running with the new module published):

```bash
godot --headless --path . --import
godot --headless --path . --script res://addons/SpacetimeDB/cli.gd   # reads addons/SpacetimeDB/plugin_config.tres
```

Map objects (step 8): destructible landmarks and hazard zones are server-owned `map_object` rows
(exported from the map scripts into `map_data.rs` with their key = node path under the map's world
node). Clients request `hit_object` / `trigger_hazard`; the server runs hp, breaks, rebuild and
hazard-phase timers (`object_timer`), chains a wellhead's fire, and every client replays the rows.
Each car reports only its own blast / hazard damage (`report_env_damage`), accepted only while the
object is dangerous and capped; whoever set it off gets the kill. `MAP=<id> bash tools/online_smoke.sh`.
Teams: the ONLINE panel's TEAMS button creates a `team_deathmatch` match (team colours, no friendly
targeting, team score bar). Reconnect: the SDK auto-reconnects with the same token, the server keeps
the seat (`connected=false` meanwhile), and `NetSession` resyncs without replaying old fire/kill
events; a restarted client with a saved identity takes its open seat back.
Salvage: wrecks drop glowing gears (`salvage_drop`); driving within 4 m calls `collect_salvage`.
The upgrade bay (`OnlineUpgrades`, keys 1/2/3 or click) calls `buy_upgrade`.
The [Shared Garage](#shared-garage) lists the seated drivers, receives `choose_car` changes
and sends `set_ready` for each local seat. The countdown starts when enough drivers have
joined and every seat is ready.
Hosts get their room ID from their own player profile. Discovery subscribes to the open lobby directory and exact invites bypass discovery. Once seated, its gameplay
subscription filters by match ID (`NetSession.LOBBY_QUERIES` / `MATCH_QUERIES`). MG rounds after the first in a
burst are checked from the shooter's current pose inside the game's 26° aim-assist cone (+4° slack,
`rules::MG_REAIM_CONE_DEG`); before that fix about a third of MG reports were rejected `OffLine`.

## Client contract (Godot, after the 4.6 upgrade)

**Connect and identity.** Connect with the saved portable token or a fresh [verified Steam session](../docs/STEAM_ACCOUNT.md). Official Steam channels also call `confirm_steam` before entering the lobby. Never save that bearer to disk. The server creates the
`player` row on connect. Call `set_name` once from the profile name.

**Subscribe to:**
```sql
SELECT * FROM player WHERE identity = :sender      -- own profile (xp, level, current_match)
SELECT * FROM unlock WHERE owner = :sender
-- Find Game only, until a seat is confirmed
SELECT game_match.* FROM game_match JOIN open_room ON game_match.id = open_room.match_id
WHERE open_room.playlist = 'royale'
-- Direct invite or own seat
SELECT * FROM game_match WHERE id = M
-- once seated in match M:
SELECT * FROM rival_room WHERE match_id = M
SELECT * FROM match_player WHERE match_id = M
SELECT * FROM car_state    WHERE match_id = M
SELECT * FROM signature_state WHERE match_id = M
SELECT * FROM pickup_pad   WHERE match_id = M
SELECT * FROM fire_event   WHERE match_id = M
SELECT * FROM damage_event WHERE match_id = M
SELECT * FROM kill_event   WHERE match_id = M
SELECT * FROM salvage_drop WHERE match_id = M
SELECT * FROM car_upgrade  WHERE match_id = M
SELECT * FROM map_object   WHERE match_id = M
```

**Each frame or tick:**

1. **Own car:** send `update_car_state` at **15–20 Hz** with an increasing `client_tick`.
   - When your `car_state.spawn_seq` changes, the server has (re)spawned you: teleport to that pose and zero the velocity.
   - When `correction_seq` changes, snap to the server pose (it rejected or clamped you).
2. **Remote cars:** buffer `car_state` rows and render them **about 100 ms behind**, interpolating position, slerping rotation and extrapolating briefly with velocity.
3. **Firing:** pick a `shot_id` (a counter, unique per match) and call `fire_weapon` with the muzzle position and aim direction. Simulate the projectile locally right away.
   - Other clients spawn a cosmetic projectile from each new `fire_event` row and never apply damage themselves.
   - **Only the shooter** calls `report_hit(shot_id, victim_mp, damage)` when its local projectile, splash or burn touches an enemy, with the splash falloff already applied.
   - **Signatures** use `activate_signature` instead. The server publishes the charge, cast and pending warning. On reconnect, restore an active warning using the remaining server time. Skip completed effects and old one-shot rewards.
4. **Health, kills and score come only from `match_player`.** Show hit markers from `damage_event` and the kill feed and kill-cam from `kill_event`. Use `game_match.phase_ends_at` for the countdown or match timer, and `state` for the HUD/results screen (`winner_mp` / `winner_team`).
5. **Pickups:** a pad is shown armed when `pickup_pad.ready`. Its countdown is `respawn_at`. Driving over an armed pad calls `claim_pickup(pad_id)`. Apply the effect only when your `match_player` row changes; don't predict it. This maps directly onto `PickupField.set_pad_ready(id, ready, seconds_left)`.
6. **Death and respawn:** when `alive` goes false, run the wreck and kill-cam. The server respawns you after 2 s (watch `spawn_seq`) except in Dust Crown, where you spectate until Results. Read `shield_until` for the 1.5 s or extended 4 s shield.
7. **Ram:** the faster car (or both) calls `report_ram` on a hard contact. Kill floor or arena deaths call `report_self_destruct`.
8. **Salvage:** show `salvage_drop` rows and call `collect_salvage` on contact. Spend it with `buy_upgrade` in the HUD's upgrade wheel.

**Game-side preparation** (the plan's "do these now" list):
- Route player input through one controller.
- Give cars a network id (`mp_id`).
- Send all damage and kills through one function, so the network build can swap local damage for `report_hit`.
- Let the server pick spawns (`spawn_id`).
- Remove unseeded randomness.

## Tests

- `cargo test` covers Dust Crown storm geometry, timing, scoring, map spawn spacing, movement accept, clamp and reject, speed upgrades, hit range, line, age and cap, splash, guided weapons, mines, firepower, cooldowns, rams, DM and TDM scoring and wins, team balance, XP levels and unlocks, and spawn choice.
- `server/smoke_test.sh` checks two players on a real local server through the `spacetime` CLI.
  - Signature checks cover the Garage choice, opening truce, partial charge, Power and damage credit, death and cleanup.
  - Players: lobby, ready, parked countdown, movement-only rollout and live combat.
  - Movement: driving at about 15 Hz, and a teleport being rejected.
  - Pickups: a concurrent pickup race with exactly one winner (the loser gets `pad not ready`), the pad re-arming, and the power missile pickup.
  - Combat: mass-adjusted ram and cooldown, MG burst ceiling, cooldown and ammo rejections, a forged hit rejected, the per-shot cap, a kill with score, kill feed and salvage drop, a salvage upgrade, and a respawn.
  - Match end: the kill target ends the match, XP is granted (600 / 100), then results close to finished and transient rows are cleaned up.
- `bash server/smoke_test.sh --royale` uses parked CLI identities and a reserve. It checks
  the roster limit, distinct starts, lockout, one life, forfeits, storm damage without pose
  updates, all 16 sprint placements, a cancelled countdown, last survivor and timeout
  ordering. It also starts a full 32-seat Wafra room, rejects seat 33 and verifies the
  20-second truce. Set `WAFRA_SOAK=1` to observe real-time eliminations and all 32 ranks.
  This exercises server rules. Test bandwidth and rendering with real clients separately.
- `bash server/smoke_test.sh --public` checks long inputs, Live drop-in and reconnect, explicit leave, room isolation, name history and cleanup. Set `LOBBY_SOAK=1` to exercise real-time expiry.
- CI configuration for the server lives in `.github/workflows/server.yml`.

- [Server rivals and co-op tests](../docs/ONLINE-RIVALS.md#reproduce-the-checks) use disposable CLI identities and separate Godot processes.

## Risks and open decisions

- **Maincloud capacity.** Measure latency from Kuwait and check the owner's current billing limits before admitting a public cohort. See [Steam Playtest operations](../docs/STEAM_PUBLIC.md).
- **Anti-cheat limits.** These come from the client-authoritative model:
  - A modified client can still move up to the speed cap anywhere, aim perfectly, and report hits that fit the cone, range and cap rules.
  - Server rivals check baked cover. Human hit reports still use the existing geometric validation.
  - Possible mitigations later: a server-side heightmap/obstacle list per map for LOS, statistical flags (hit rate, damage per minute) in a private table, and replay/report tools.
- **Match visibility.** Every client can read every public match row. The client limits discovery to open lobbies. Private matches would also require server-side access controls.
- **Lobby expiry.** If a driver drops before countdown, their seat is eligible for cleanup after 60 s in AI rooms or 180 s in human-only rooms. Reconnecting refreshes the grace period. Once the seat clears, remaining drivers can toggle READY. A connected idle player still occupies a seat.
- **Damage numbers** are copied from the game's GDScript. If the game's balance changes, update `rules.rs` too. A later step could generate both from one table.
- **MG traffic.** Clients announce one burst and report each hit. During the burst, each accepted movement adds a private pose and prunes expired samples for that driver. At 15–20 Hz, 32 drivers continuously firing could add 480–640 inserts/s plus expirations. Measure Maincloud energy before a public beta. The server still depends on owner-reported orientation and timing.
