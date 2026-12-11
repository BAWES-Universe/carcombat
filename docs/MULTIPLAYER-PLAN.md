# Junkyard Heat: SpacetimeDB multiplayer and game-modes plan

*Research date: 2026-12-11. Code read: `cargame/special-weapons` @ `4acabc9`, which contains arena v2 and the weapon pads. `feat/integration` is still @ `3b54d82`, so PRs #30/#31 are not merged yet.*

## 1. How Godot connects to SpacetimeDB today

| Option | Status | Engine / server | License |
|---|---|---|---|
| **Official C# SDK**, `SpacetimeDB.ClientSDK.Godot` | First-party since v2.3.0 (May 2026). The Blackholio demo is C#, `Godot.NET.Sdk/4.6.2` | **Godot 4.6.2 .NET or later**. Older versions are not supported | Apache-2.0 (SDK). The server is BSL 1.1 |
| **plaught-armor/Godot-SpacetimeDB-SDK** | Community, pure GDScript, unofficial. A hard fork of flametime's SDK. v3.0.0 on 2026-11-26, actively maintained | Godot 4.6+ (its editor plugin uses `EditorDock`), SpacetimeDB 2.10.2+ | MIT |
| flametime/Godot-SpacetimeDB-SDK | Community, pure GDScript, MIT, 293★. Last release v0.3.3 on 2026-07-18, for SpacetimeDB 2.3+ | `main` README still says "tested with Godot 4.4.1" | MIT |

**Recommendation: the plaught-armor pure-GDScript SDK, pinned to a release tag, plus an upgrade to Godot 4.6.x.**
- It keeps the project in GDScript, with no .NET build, no C# bridge, and web export through the Compatibility renderer.
- It generates typed bindings, subscriptions, reducers and procedures, a local cache, and auto-reconnect.
- If it stalls, the fallback is the official C# SDK behind a small C# autoload that GDScript calls. That needs the .NET editor, and it makes web and mobile exports harder.
- **Either path means leaving Godot 4.4.1.** Plan the 4.6 upgrade as its own PR and check it against the CI suite.
- Caveat: a main-thread stall longer than 15 s drops the socket (it reconnects automatically).

## 2. What runs where

**Server module:** Rust or C#.

| Table | Key columns |
|---|---|
| `player` | identity, name, online, match_id, car_id |
| `match` | id, mode_id, map_id, phase (lobby/countdown/playing/ended), ends_at, seed, rules (JSON) |
| `car` | car_id, match_id, owner identity, team, pos, rot, vel, ang_vel, tick, seq, health, shield, heat, alive, weapon slots |
| `pad` | pad_id, match_id, kind, pos, state (armed/cooldown), ready_at |
| `projectile` | proj_id, match_id, owner, kind, origin, dir, fired_tick (an event row; clients simulate the flight) |
| `kill` | match_id, killer, victim, weapon, at (kill feed and stats) |
| `score` | match_id, car_id or team, points, kills, deaths, goals |
| mode tables | `zone`, `flag`, `ball`, `storm` (see §6) |
| schedule tables | `match_tick_schedule`, `pad_respawn_schedule`, `respawn_schedule` |

**Reducers (called by clients):**
- `join_match`, `leave_match`
- `report_state(pos, rot, vel, ang_vel, tick, seq)`: the car owner's movement update
- `fire(kind, origin, dir, tick)`
- `claim_pad(pad_id)`
- `report_hit(target, weapon, proj_id, point, tick)`
- `use_special`

**Scheduled reducers:**
- `match_tick` every 250–500 ms: timers, zone scoring, storm shrink, win checks
- `pad_respawn` and car `respawn`: one-shot, at a set time
- `match_end`

Schedule tables can run at intervals or at a set time ([schedule tables docs](https://github.com/clockworklabs/SpacetimeDB/blob/master/docs/docs/00200-core-concepts/00300-tables/00500-schedule-tables.md)).

**Authority model.** SpacetimeDB has no physics engine, and modules can't query Godot's physics world. So use a **hybrid**:

| Concern | Authority | Why |
|---|---|---|
| Car movement | **Owner-authoritative.** Each client simulates its own car and reports state. The server sanity-checks speed, teleport distance and map bounds | Driving feel stays instant, and RigidBody physics stays local |
| Hits, damage, health, kills | **Server-authoritative** | Stops damage and score cheating. The server checks range, cooldown, ammo and line-of-sight roughly, using reported positions |
| Pads, weapons, score, match clock | **Server-authoritative** | `claim_pad` is a transaction, so the first claim wins and two cars can't take the same pad |
| Projectiles | The shooter spawns it locally. The server records the spawn event, and each client simulates the flight | Visuals stay smooth. Hit claims are validated |

**Remote cars:**
- Buffer snapshots and render about 100 ms in the past, interpolating between them.
- Extrapolate for up to about 200 ms when packets are late, then ease back.
- Apply a server correction to your own car only if the server rejects a state. Snap if the gap is large, otherwise blend.

**Rates and bandwidth (estimates):**
- `report_state` at 15–20 Hz. A quantised car row is about 40–60 B.
- In an 8-car match, each client receives about 8 × 20 × 50 B ≈ **8 KB/s**, plus events. Call it 10–15 KB/s with protocol overhead.
- Each client makes about 20 reducer calls per second, plus fire and hit calls.
- Bots online: run by one designated client or the tick, not by every client.

## 3. Hosting and cost

| | Maincloud Free | Maincloud Pro | Self-hosted |
|---|---|---|---|
| Price | $0 | $25/month | VM cost only |
| Included | 2,500 TeV/month ≈ 3M function calls, 12.5 GB egress, ~1 GB storage | 100,000 TeV ≈ 120M calls, 500 GB egress | Unlimited by licence for running your own game. Check the BSL terms |
| Limits | 20 projects, 5 DBs per project. Pauses after 1 week idle and resumes in under 1 s | Backups and replication, pay-as-you-go at 2,592 TeV per $ | You run Nginx/TLS and updates |

Sources: [pricing](https://spacetimedb.com/pricing), [Maincloud docs](https://github.com/clockworklabs/SpacetimeDB/blob/master/docs/docs/00250-how-to/00100-deploy/00100-maincloud.md), [self-hosting](https://github.com/clockworklabs/SpacetimeDB/blob/master/docs/docs/00250-how-to/00100-deploy/00200-self-hosting.md), [FAQ](https://spacetimedb.com/docs/intro/faq/).

**Rough capacity on Free.** One 6–8 car match makes about 150 reducer calls per second, or about 27k per 3-minute match. That is roughly 100 matches a month from the call budget alone. Egress of 12.5 GB ÷ ~10 KB/s per client works out to about 350 client-hours. **Free covers development and a small beta. Expect Pro ($25) once public play starts.** Measure real energy use on the dashboard.

**Region and latency for Kuwait:**
- Maincloud publishes no region choice. Multi-region is an [open feature request (#38)](https://spacetimedb.com/features/requests/38).
- This box sits behind an egress proxy, so I could not measure latency from here.
- **Action:** from Kuwait, run `curl -w '%{time_connect}' https://maincloud.spacetimedb.com` or a WebSocket ping, several times.
- Under ~80 ms RTT, Maincloud is fine with the ~100 ms interpolation buffer. Above ~150 ms, self-host on a VM in the Gulf or nearby: Bahrain, UAE or Mumbai.

## 4. Refactors to do now (prioritised)

1. **Input abstraction.** `car.gd::_read_input()` reads `Input.is_physical_key_pressed` directly, and `combatant.gd` (~l.177) reads J/K/mouse.
   - Add a `CarInput` object (`throttle, steer, handbrake, nitro, mg, rocket, special, seq`) filled by a `LocalInputSource`, `BotInputSource` or `NetInputSource`.
   - `car.gd` already has `use_override`/`override_in` for bots. Make that the only path.
2. **Stable ids.** Cars are found by node name (`Bot_VIPER`) and group scans. Pads are dictionary slots with no id, and projectiles are anonymous nodes.
   - Give every car, pad, projectile and mine a `net_id`.
   - Maps should export spawn points and pad spots with ids. `Junkyard.PICKUP_SPOTS` and `game_mode.gd::_build_spawn_points()` are currently hardcoded.
3. **One game-state authority for events.** Today damage and kills are applied inside `combatant.gd::take_hit/_die` (it increments `killer.kills`), and pads are collected inside `pickups.gd::_collect`.
   - Route hits, kills, pickups and score through a `MatchAuthority` interface with a local implementation now and a network implementation later.
   - The HUD, FX and audio then only listen to its signals.
4. **Pluggable modes and a match-state machine.** `game_mode.gd` *is* deathmatch: `kill_target`, `standings()` by kills, and "first to N" in `_on_died`. It also mixes in menu keys, spawning, bots, hitstop and camera shake. See §6.
5. **No hidden randomness.** Seeded: `junkyard.build(world, 20261210)` is already seeded.
   - Unseeded global `randf`/`randi`/`shuffle`: MG spread and hit/death impulses (`combatant.gd`), spawn choice (`game_mode.gd::_spawn_for`, `pts.shuffle()`), and `bot_driver.gd`.
   - Use a per-match `RandomNumberGenerator` seeded from `match.seed`, and send the seed with fire events.
6. **Fixed simulation step and no global time scaling.** Set `physics_ticks_per_second` explicitly (60). Hitstop sets `Engine.time_scale = 0.05` (`game_mode.gd::_hitstop`), which would desync networked play. Make hitstop visual or local-only.
7. **Presentation from events.** `_die` calls FX and audio directly. Drive them from authority signals instead.
8. **Maps as self-contained scenes.** Each map declares its id, spawn points, pad spots, team bases, goal zones, Crown zone and mode tags. This is needed for many maps anyway.

## 5. Roadmap

| Phase | Scope | Effort | Main risks |
|---|---|---|---|
| **0. Prep** | Godot 4.6 upgrade. Refactors 1–5. Modes base with deathmatch ported | 1–2 weeks | The 4.6 upgrade breaks rendering or tests. Refactors collide with Muse's and the builder's open PRs |
| **1. Prototype** | Local SpacetimeDB. Module with `player`/`car`/`match`. Two clients in one arena see each other's cars move (interpolated). Latency overlay | 1–2 weeks | SDK maturity on 4.6. WebSocket stalls. Quantisation jitter |
| **2. Playable online DM** | Server-validated hits, kills, pads, score, respawns, round clock. 2–6 players, bots filling empty slots. Deploy to Maincloud and measure Kuwait latency | 3–5 weeks | Hit validation fairness under lag (lag compensation). Cheating on movement. Free-tier energy |
| **3. Modes, lobbies, matchmaking** | Team DM, soccer, Crown. `lobby`/`queue` tables, playlist rotation, reconnect and rejoin, parties later | 4–6 weeks | Ball sync (soccer). Matchmaking with a small player base in one region. Mode balance |

## 6. Game modes (Fortnite-style variety, plus Rocket League soccer)

### Framework
- **`GameMode` base** (`scripts/game/modes/game_mode_base.gd`) with hooks:
  - `setup(match_cfg)`, `on_spawn(car)`, `on_kill(killer, victim, weapon)`, `on_damage`, `on_pickup`, `on_tick(dt)`
  - `check_win() -> winner`, `score_rows()`, `respawn_rule`, `teams: bool`, `allowed_weapons`
  - It owns the shared phase machine: lobby → countdown → playing → ended → results.
- **Concrete modes:** `DeathmatchMode` (port of today's logic), `TeamDeathmatchMode`, `BattleRoyaleMode`, `KingOfCrownMode`, `CTFMode`, `JuggernautMode`, `SoccerMode`. Each is a `.tres` `ModeDef` with id, name, rules, player count, time limit and compatible map tags.
- **Playlists:** an ordered list of (mode, map) with weights. **Limited-time modes** are playlist entries with start and end dates (UTC).
- **Map/mode compatibility:** each map scene lists `mode_tags` (e.g. `dm`, `team`, `br`, `soccer`) and the required markers (flags, goals, Crown zone, storm centre). The playlist only pairs compatible maps and modes.
- **Refactor needed in `game_mode.gd`:**
  - split out `MatchDirector`, which handles spawning, bots, phases and the HUD link
  - move the deathmatch rules into `DeathmatchMode`
  - replace `kill_target`/`standings()` by kills with `score` rows
  - move menu/restart keys to the UI layer
  - make `combat_hud.gd` read generic `score_rows()` and mode labels instead of `game.kill_target` and `c.kills`

### Mode ideas
| Mode | Rules | Map needs |
|---|---|---|
| Deathmatch | First to N kills or the clock (today's mode) | Any |
| Team Deathmatch | Two teams, team kill total | Team spawns |
| Battle Royale | Shrinking storm ring that damages cars outside it. Loot drops (weapon crates) fall in. Last car alive wins, no respawns | Large map, storm centre |
| King of the Crown | Hold the Crown zone to earn points per second. Most points wins | Crown platform (arena v2) |
| Capture the Flag | Steal the enemy flag and bring it to your base | Two bases, flag stands |
| Juggernaut / Hunted | One boosted, heavily armoured car. Everyone else hunts it. The killer becomes the Juggernaut | Any |
| **Car soccer** | See below | Soccer arena |

### Car soccer (Rocket League-style)
**Needs:**
- **Ball:** a big `RigidBody3D` sphere, about 1.8–2 m radius. Use a low mass relative to a car, a bouncy physics material (bounce about 0.6), moderate damping, and continuous collision detection.
- **Feel:**
  - The car's speed and hit angle should dominate.
  - Add a small extra impulse along the car's forward direction on contact, so hits feel punchy.
  - Allow aerial hits off ramps.
  - Cap ball speed, and add a curve or spin option later.
- **Goal zones:** `Area3D` boxes behind each goal line. Detect the ball entering, then attribute the goal to the last car that touched the ball.
- **Kickoff:**
  - Reset the ball to the centre and freeze it.
  - Place cars at fixed kickoff spots.
  - Run a 3 s countdown, then release the ball.
  - Repeat after every goal.
- **Arena map:** a rectangular pitch with tall walls, curved corners and wall ramps, two goals, and boost pads (reuse the pad system, `heat` kind). Mark it with the `soccer` tag.
- **Variants:**
  - *weapons-off:* pure soccer, boost only
  - *weapons-on:* pads give weapons, and hits knock cars and can move the ball
  - 1v1, 2v2 and 3v3, with a 5-minute clock and overtime as sudden death

**Network challenge: the ball must be authoritative and in sync.**
- Nobody owns the ball, so owner-authoritative movement doesn't apply. Pick one of these:
  1. **Designated physics host (recommended first).** One client per match, normally the lobby creator, simulates the ball in Godot physics and sends `report_ball(pos, rot, vel, ang_vel, tick)` at 20–30 Hz. The server stores it in the `ball` table and relays it. Other clients interpolate about 100 ms behind, the same as remote cars.
     - Pros: the ball feels exactly like local physics.
     - Cons: the host has an advantage on ball touches, and the match needs host migration if the host leaves.
  2. **Server-simulated ball.** A scheduled reducer at 20–30 Hz integrates a simple sphere model: gravity, wall and floor bounces, damping. Clients send car-ball contact impulses.
     - Pros: fair, no host.
     - Cons: SpacetimeDB modules can't run Godot physics, so the feel will differ from local play. Harder, and it costs energy per tick.
- **Car-ball contacts:**
  - Each client predicts its own car's hits on the ball locally for instant feel.
  - With a physics host, non-host clients send a `ball_touch` hint, and the host's result wins.
  - Everyone reconciles smoothly to the authoritative ball state. Blend small errors and snap large ones.
- **Goals and kickoff are server-authoritative.** The server checks that the ball centre crossed the goal plane, using the relayed ball state. It updates `score`, writes a `goal` event, and schedules the kickoff reset.
- **Boost pads** reuse `claim_pad`.

### How modes map onto SpacetimeDB
| Mode | Tables | Reducers | Scheduled |
|---|---|---|---|
| All | `match.mode_id`, `match.rules`, `score` | `join_match(mode, playlist)` | `match_tick` dispatches to the mode's rules |
| Team DM | `car.team` | `choose_team` | team win check in `match_tick` |
| Battle Royale | `storm` (centre, radius, next_radius, shrink_at), `loot_drop` | `report_state` (storm damage decided by server from position) | storm shrink steps, loot drops |
| King of the Crown | `zone` (owner team/car, contested) | none (server computes from car positions) | points per tick in `match_tick` |
| CTF | `flag` (team, state: home/carried/dropped, carrier, pos) | `pickup_flag`, `drop_flag`, `capture` (validated by distance) | flag auto-return |
| Juggernaut | `match.juggernaut_car` | kill handler transfers the role | none |
| Soccer | `ball`, `goal` events, `score` (team goals) | `report_ball` (host only), `ball_touch` | kickoff release, clock, overtime |

Playlists and limited-time rotations live in a `playlist` table with `starts_at`/`ends_at`. Matchmaking reads it when it creates a match.

## Sources
- Official Godot support (C#, Godot 4.6.2 .NET+): https://github.com/clockworklabs/SpacetimeDB/blob/master/docs/docs/00100-intro/00300-tutorials/00500-godot-tutorial/index.md · release v2.3.0: https://github.com/clockworklabs/SpacetimeDB/releases/tag/v2.3.0 · demo: https://github.com/clockworklabs/SpacetimeDB/tree/master/demo/Blackholio/client-godot · PR: https://github.com/clockworklabs/SpacetimeDB/pull/4920
- C# SDK licence (Apache-2.0): https://github.com/clockworklabs/SpacetimeDB/blob/master/sdks/csharp/LICENSE.txt · server licence (BSL 1.1): https://github.com/clockworklabs/SpacetimeDB/blob/master/LICENSE.txt
- Community GDScript SDKs: https://github.com/plaught-armor/Godot-SpacetimeDB-SDK (MIT) · https://store.godotengine.org/asset/plaught-armor/spacetimedb-sdk/ · https://github.com/flametime/Godot-SpacetimeDB-SDK (MIT)
- Pricing: https://spacetimedb.com/pricing · https://spacetimedb.com/blog/all-new-spacetimedb-pricing
- Regions: https://spacetimedb.com/features/requests/38

## 7. Vigilante 8 lessons (V8, 1998, and V8: 2nd Offense, 1999)

Sources are public only: GameFAQs guides, the manual, the fan wiki, reviews and interviews. No ROMs or extracted assets were used.

| V8 feature | What it was | Fit for Junkyard Heat |
|---|---|---|
| **Weapon special moves** | Each weapon has 2–3 alt-fires, done as a d-pad direction combo plus the MG button, e.g. Interceptor: ↑↑↓ = Halo Decoy, ↑↑↑ = Afterburner. Each costs 2+ rounds of that weapon. The weapon doesn't need to be selected ([manual](https://www.videogamemanual.com/n64/Vigilante%208%20-%202nd%20Offense%20(USA).pdf), [GameRevolution](https://www.gamerevolution.com/guides/31729-vigilante-8-second-offense-ps-cheats)) | Give each special (homing, napalm, mines, freeze) 1–2 alt-fires with the same combo grammar. On a keyboard or pad, use a short direction sequence plus fire, with an optional "modifier + fire" shortcut for accessibility. Show the combo icons in the weapon carousel. Combos become `special_move(weapon, move_id)` input events, validated by the server for ammo cost and cooldown |
| **Salvage upgrades (2nd Offense)** | Destroyed enemies drop salvage worth 2–10 points, in one of four types: acceleration, top speed, armour, target avoidance. 50 points of one type adds a visible chassis part (wide tyres, spoilers, ram bars). 100 in every type gives a new "Hot Rod" chassis. The dropped type depends on the victim's best stat ([manual PDF](https://www.video-games-museum.com/en/manual/Dreamcast/27249_us-Vigilante-8-2nd-Offense.pdf), [GameFAQs guide](https://gamefaqs.gamespot.com/dreamcast/199194-vigilante-8-2nd-offense/faqs/6336), [wiki](https://vigilante8.fandom.com/wiki/Salvage_Points)) | See the progression design below |
| **Destructible, interactive arenas** | Nearly everything could be blown up, and hidden weapons sat behind buildings. Mortars left craters that damaged cars driving over them, and terrain crumbled to reveal secrets. Arenas were alive, with planes taking off and a train on a bridge you could drop ([GameSpot N64 review](https://www.gamespot.com/reviews/vigilante-8-review/1900-2545399/), [Next Generation interview](https://gramstercia.tripod.com/vig8.html)) | Give props (crates, barrels, containers, shacks) health and break states. Breaking one can drop a pad reward or open a shortcut. Add a few set-pieces per map, such as a collapsing ramp or an exploding tanker. Online, each destructible gets an id and a server-owned `prop_state` row, so every client sees the same broken world. Cosmetic debris stays client-side |
| **Quest / story mode** | Each of 8–12 characters had a short run of 4 missions. Vigilantes defend landmarks and installations, Coyotes destroy economic targets, and you always also eliminate the enemies. It could be played co-op ([GameSpot review](https://www.gamespot.com/reviews/vigilante-8-review/1900-2550114/), [MobyGames](https://www.mobygames.com/game/4145/vigilante-8/)) | Add a single-player or co-op **Campaign** built on the modes framework: a `MissionMode` whose objectives are defend, destroy, escort or survive, with waves of bots. Objectives are destructible props with `objective` flags. It is the natural place to earn persistent cosmetics and XP |
| **Vehicle and character variety, 70s style** | Cars were tied to characters, each with a signature special weapon. Stats varied widely: a stunt cycle was fast and fragile, a bus or truck was slow and heavily armoured. The setting was the 1970s Southwest, a prequel to *Interstate '76* ([GameFAQs stats](https://gamefaqs.gamespot.com/dreamcast/199194-vigilante-8-2nd-offense/faqs/6467), [interview](https://gramstercia.tripod.com/vig8.html)) | Give each car class a stat profile (speed, accel, armour, handling) and a signature special, balanced as sidegrades. Our junkyard desert already suits a retro 70s muscle, van and truck look, with period paint and decals as cosmetics |

### Car upgrade and progression design

**Two layers: in-match salvage and a persistent profile.**
- **In-match (temporary, resets each match):** destroyed cars drop **salvage** of one stat type. Collecting it upgrades your car for that match only, capped at 3 levels per stat, with visible parts added at each level. This recreates V8's loop and gives people a reason to fight over drops, like the weapon pads.
- **Persistent (between matches):** XP, level, unlocks and cosmetics. **No persistent stat boosts in online ranked play**, so a new player is never out-statted.
- **Persistent power is allowed only offline or in co-op Campaign**, where upgrades are a difficulty reward.

**Upgrade stats:**

| Stat | Effect per in-match level | Visible part |
|---|---|---|
| Acceleration | +6% drive force | wider tyres |
| Top speed | +4% top speed | spoiler |
| Armour | +8% max health | ram bars / plating |
| Handling (V8's "avoidance") | +5% grip and steering response, smaller lock-on cone for enemies | antenna / skirts |

Keep total gains small (about +15–20% at max), so skill and weapon pickups still decide matches.

**Cosmetic vs power:**
- Cosmetics: paints, decals, rims, horns, wreck effects, name plates, and the "Hot Rod" chassis skin as a prestige reward.
- Power: only the in-match salvage levels, plus car-class sidegrades that everyone can pick.

**Fairness online:**
- The server grants salvage and applies levels. Clients only show them.
- Matchmaking can band by level for new players, but stats never depend on level.
- Ranked modes can disable in-match salvage entirely.

**SpacetimeDB tables:**
- `player_profile`: identity (PK), name, xp, level, selected_car, created_at
- `unlock`: identity, item_id, kind (car/cosmetic/mode), unlocked_at
- `loadout`: identity, car_id, paint, decal, rim, signature_special
- `salvage_drop`: drop_id, match_id, stat, points, pos, state. Spawned by the kill handler, claimed via `claim_salvage(drop_id)`
- `car_upgrade`: match_id, car_id, accel_lvl, speed_lvl, armor_lvl, handling_lvl. Reset when the match starts
- `campaign_progress`: identity, mission_id, stars, persistent upgrade levels (offline/co-op only)
- Reducers: `grant_xp` (server-side at match end), `equip_cosmetic`, `claim_salvage`. XP and unlocks are written only by server reducers, never by client-supplied values.
