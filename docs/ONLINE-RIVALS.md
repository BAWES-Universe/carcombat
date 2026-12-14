# Online rivals

## Two friends, one team

1. Use matching game builds on both PCs. Open [Play → Online](PLAY.md). On a shared PC, turn on **Split Screen** before hosting or joining. Use two pads, or a keyboard and mouse plus a pad.
2. Choose **Co-op vs Bots** for 4v4 with Street bots. **Settings** lets you change the arena, team size and difficulty. Two friends get two AI teammates against four AI opponents. A third or fourth friend replaces an ally. Both local seats count.
3. Choose **Host Room**. Copy the entire invite with **C**, **Square** or **X** and send it to your friend. On the other PC, open **Join by Code** from the title, paste the invitation and choose **Join Room**. Codes identify public rooms. For a two-PC test, wait until your friend is in the lobby before you press Ready.
4. Choose cars and ready each local seat. The first 12 seconds are for positioning. After the round, each PC can choose **Rematch**. The host chooses the next arena and the Diwaniya card tracks the first driver to three wins.

[Measured results and peer logs](evidence/rivals/verification.md) · [Earlier room menu and lobby previews](evidence/rivals/ui.md) · [Two local views on a live multiplayer server](evidence/rivals/couch.jpg)

## Who takes a seat?

| Playlist | Grid and arrival rules |
| --- | --- |
| Co-op | 4, 6 or 8 total. All humans join the same team. No one takes a seat on the opposing team. |
| Team Battle | Two teams with human and AI drivers. A replacement inherits the side and preserves earned team points. |
| Free For All and Bounty | Everyone competes individually. Rival slots yield to friends with a room code. |
| Dust Crown | One life each. Up to 32 on Wafra Frontier or Jal Al-Zor, 16 on sprint maps. Join during the lobby. Once countdown starts, entrants cannot displace a rival. Reconnecting drivers keep their car or their spectator placement. |
| Dust Duos | 4 to 32 in complete pairs, or up to 16 in a Sprint. Same lobby lock as Dust Crown. Park within 10 m for three seconds to rescue a stranded teammate. |
| Heatball | Furnace Bay. Four cars with bot fill. Players Only supports two to four drivers. Heatball Co-op keeps both friends on cyan. |

Outside co-op, the grid controls minimum attendance. More humans can grow it to the map limit. Under **Settings**, select the driver count to switch to **Players Only**. **Find Game** checks lobbies across arenas for enough open seats. It keeps Co-op and Team Battle separate. A room code can also join a live non-royale fight. Countdown is locked. Dropping into an ongoing fight gives a fresh spawn without replaying earlier attacks. Leaving forfeits the seat for this round. Friends can still invite you to the next one.

Diwaniya follows named rivals by stable driver slot across room codes. A new human takes their own identity. Alternate cars or duplicate names do not transfer personal kills, inventory or wins. The scorecard remains local to the session. P2 uses a separate local profile tied to P1 and that server, so both keep their own identity across rematches.

In the Steam edition the friends panel counts a replaceable bot as an open seat. Co-op only offers allied seats, and a live Dust Crown room never advertises a drop-in. Server rivals stay out of the Steam group count and recent players. Both local drivers follow a Steam invitation together when split-screen is enabled. The standalone Windows builds use room invites directly.

## The drivers

| Driver | Approach |
| --- | --- |
| Ghalia · Inferno | Close pursuit and a strong preference for returning fire on the last attacker |
| Mishal · Raider | Fast overtakes and wide approaches |
| Rashed · Scrapjaw | Tight inside lines, late retreats and mine runs |
| Hessa · Sandstorm | Sweep around a flank and break away early for repairs |
| Bader · Enforcer | Pressure the leader and look for Freeze openings |
| Noor · Sludge | Range farther for supplies and line up a power shot |

Larger fields reuse the six styles with numbered callsigns. Steering accounts for traffic, the next storm position, teammates' pressure, low health, pads and recent hits. **Rookie**, **Street** and **Ace** set separate skill bands. Each adjusts within a narrow band using the connected humans' mean kills minus deaths. This changes commitment, aim error, evasion and decision timing. Damage, speed limits, weapon cooldowns and pickup amounts stay fixed.

## What runs on Maincloud

The server owns rival decisions, movement, fire, hits, pickups, purchases, storm damage and respawns. A host only picks the initial settings. The ordinary player and pose streams also carry rivals. The **rival_room** row holds the target size, tier and co-op flag. There is no client reducer for controlling a rival. No AI gets a persistent account. A private clock runs per live AI room. A single server fire event can represent a short MG burst. Server shots reserve the high bit of the shot ID, including during a human's temporary absence.

- The simulation aims for 10 Hz. With more than 12 living cars, distant rivals beyond 120 m from connected living players take alternating steering ticks. Projectiles still use swept contacts. The route planner has a fixed search budget.
- A lost socket retains its seat. In AI rooms, after five seconds a stand-in drives the same car if someone is still watching or playing. A returning driver gets the server pose, HP and inventory. Kills credited during takeover do not pay personal kill XP. The oldest connected human leads the room. A vacant lobby seat expires after a minute.
- With no humans connected the AI stops driving and firing. The clock checks for a return once per second. Existing round and storm timers still advance. Housekeeping closes abandoned AI rooms after a minute plus its sweep interval. Explicit last-player exit closes the room immediately. Results stop the simulation. Historical scoreboards remain under the existing retention policy.
- Split-screen uses a second authenticated session. P1 replicates the shared world. P2 subscribes to its own profile, seat and pose, the room and the small upgrade table. Each seat sends its own controls through the existing movement and combat reducers.
- Maincloud cost is unmeasured. Before a public rollout, measure compute, bandwidth, snapshot size and tick delay with multiple simultaneous rooms and Kuwait clients. Replicated pose traffic still grows with spectators and players.

### Limits

The server drives a kinematic car over static, layered map surveys. It approximates contact and blast cover. It cannot match every rigid-body bounce, opening gate, moving prop, aerial shortcut or vertical impulse. Rivals can trigger plates and suffer active hazards and landmark blasts. They do not deliberately demolish scenery. Rivals use all seven weapons and their own [driver signatures](HIGH-TIDE.md). Each combatant has one replicated charge and cast record. The server checks exposure when a pulse starts and again when it lands. The 965 Rush and local split-screen challenges remain offline. [Ridge Run](RIDGE-RUN.md) adds Heatball online and a separate two-driver squad playlist with revives.

As before, human clients propose their own motion and hits, subject to server validation. Server control prevents a client from steering a rival, claiming its shots or advancing its clock. It does not solve all client fraud, public-table visibility, multiple anonymous identities or denial of service.

## Publish once, then update the clients

Use the existing database owner's SpacetimeDB account. First verify the target and review the migration plan. From the repository root run

```bash
cd server/carcombat
cargo build --locked --release --target wasm32-unknown-unknown
spacetime publish junkyard-heat -s https://maincloud.spacetimedb.com \
  --bin-path target/wasm32-unknown-unknown/release/carcombat.wasm \
  --no-config --delete-data=never
```

Stop if the CLI proposes a destructive migration. Do not recreate the database. The module adds tables and a new creation reducer. The existing table layouts and reducer argument lists are unchanged. Rebuild and redistribute the client including the checked-in Godot bindings, then have both friends update. Neither friend needs a server process or additional credentials. No new service or runtime asset download is needed.

## Reproduce the checks

Run in a Godot 4.6.3 checkout with Rust, the wasm32 target, SpacetimeDB CLI 2.18, Bash, curl and Python 3. The smoke scripts use isolated loopback servers and temporary identities.

```bash
godot --headless --path . --import
godot --headless --path . -s tools/rivals_ui_test.gd
godot --headless --path . -s tools/online_series_test.gd
(cd server/carcombat && cargo test --locked && cargo build --release --locked --target wasm32-unknown-unknown)
wasm="$PWD/server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm"
RIVALS_WASM="$wasm" RIVALS_IDLE_SOAK=1 RIVALS_SAMPLE=1 bash server/rivals_test.sh
RIVALS_FINISH=1 GODOT=godot bash tools/online_rivals_smoke.sh "$wasm"
```

Set `PREVIOUS_WASM` to an absolute path to the previous release module to create a named profile and check that it survives the in-place upgrade. The multi-client runner uses separate Godot processes, identities and data directories. It drives the human seats by autopilot or injected gamepad and keyboard actions. With `RIVALS_FINISH=1` the two clients wait through real-time co-op and Wafra results and compare a SHA-256 digest of the winner plus every seat's ID, team, kills, deaths, score and alive flag. The Wafra guest deliberately submits a duplicate elimination and reconnects as a spectator. Run an individual scenario by appending `coop`, `wafra`, `ffa`, `couch`, `teams` or `bounty`. Use `RIVALS_SERIES=1` with `couch` or `coop` to exercise the podium and follow the host into another lobby. Omit the finish flag for the short version.

After changing arena collision or hazards, regenerate the two surveys by running these commands without the final `-- --check`, review the diff, and verify with

```bash
godot --headless --path . -s server/tools/bake_rival_nav.gd -- --check
godot --headless --path . -s server/tools/bake_rival_hazards.gd -- --check
(cd server/carcombat && cargo test --release --locked rival_nav -- --nocapture)
```
