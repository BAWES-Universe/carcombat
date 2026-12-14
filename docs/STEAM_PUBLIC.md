# Steam Playtest · public server operations

**Republish the server in place** to enable the admission and cleanup protections. The module adds private policy and account tables, the public open lobby directory and Steam verification to the [online rivals](ONLINE-RIVALS.md) service. Ship the matching client bindings. Steam distribution doesn't deploy this module. No credentials or Steam IDs are needed to build or test it.

## What a room allows

| Player action | Server behavior |
|---|---|
| Accept a room invite before the round | Same public seat and capacity checks as joining by number. A Steam party reserves no seats. |
| Arrive during the countdown | Existing seats reconnect. New arrivals must wait until Live for modes that allow drop-in. |
| Join an in-progress round | A new identity can spawn during Live Deathmatch, Teams or Bounty if there is space. For Dust Crown the roster locks at countdown. |
| Lose the connection | Reconnect with the same SpacetimeDB identity to recover the existing seat. Repeating a join during play grants no additional spawn. A disconnected car remains vulnerable, including to the storm. In AI rooms a substitute can take over after five seconds. |
| Explicitly leave during Live | In human-only matches and live Dust Crown, the seat stays on the scoreboard and counts against capacity. Other AI rooms refill it. Its owner cannot send more input or create another seat in that round. They can enter a different room subject to admission limits. |
| Play again | A fresh room has a new ID. Closing the old round never detaches someone who already moved on. |

A room code is **public routing information**. Everyone can read public match rows. Friends-only Steam visibility doesn't make the underlying game private. Steam status, a persona name or an invite are insufficient evidence of account ownership. A separate Steam cohort can require [verified Steam accounts](STEAM_ACCOUNT.md) backed by the same SpacetimeDB profile keys. Without this policy the server continues to accept portable identities. Keep authentication tokens out of presence strings, URLs, diagnostics and cloud saves.

## Verify and release

1. Build with the locked dependencies and install the [local CLI and WASM target](../server/README.md#run-it-locally). Save the prior published WASM with its checksum.
2. From the repository root, run these checks with `STDB_URL` unset. Each smoke suite creates its own in-memory loopback server. Use an absolute path for the previous artifact.

   ```bash
   (cd server/carcombat && cargo test --locked && cargo build --locked --release --target wasm32-unknown-unknown)
   export SMOKE_WASM="$PWD/server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm"
   PREVIOUS_WASM=/absolute/path/to/previous.wasm bash server/smoke_test.sh
   PREVIOUS_WASM=/absolute/path/to/previous.wasm bash server/smoke_test.sh --launch
   bash server/smoke_test.sh --royale
   bash server/smoke_test.sh --rivals
   LOBBY_SOAK=1 bash server/smoke_test.sh --public
   ```

   The migration check creates a profile on the older module, publishes the new module over it and checks the profile survives. The launch suite also checks that a lobby from the previous module becomes searchable after migration. The public suite exercises Live drop-in, reconnect, leave, scoreboard isolation, cleanup and input bounds. The optional soak uses real time to confirm that a later disconnect resets only that driver's deadline. The CLI clients are parked between calls.
3. Use a separate, owner-controlled staging database for the first Steam cohort. Give the build its own endpoint and test profiles. Verify the destination from two clients before inviting players. Test an explicit leave, a network drop, an expired invite, the final open seat, a Dust Crown lockout and a rematch.
4. After the gates below, the database owner can use the [owner release kit](WINDOWS.md#database-owner-only) or the [source publish instructions](../server/README.md#publish-to-maincloud-later) for the matching channel in [apps.json](../steam/apps.json). Keep `junkyard-heat` for existing portable players. Publish separate locked `junkyard-heat-playtest` and `junkyard-heat-steam` databases for the official builds. Configure the [Steam gate](STEAM_ACCOUNT.md) before admitting anyone. Keep deletion disabled. Stop if the CLI reports an unexpected schema migration. Check a returning profile's XP and cosmetics and play one real match before expanding access.
5. If the rollout fails, stop admitting new Playtest cohorts, capture anonymized failure counts and use a backward-compatible module that preserves the additive schema on the same database. Review its migration with deletion disabled. A code rollback cannot restore expired lobby seats. Never reset the public database as a troubleshooting step.

## Bound a cohort before inviting it

The module accepts up to six rapid room creations per host identity, then recovers one slot every 12 seconds. The allowance persists across reconnects. Failed creations do not consume it. For a public deployment also configure the private `fleet_limits` row through the **database owner's SQL session**. Without it there is no total or AI ceiling. The following staging example allows two rooms in total and only one with server rivals. Use a database you control, verify its name and check there is no slot 1 policy yet. Choose limits after testing.

```sh
spacetime sql "$STAGING_DB" -s "$STAGING_SERVER" 'INSERT INTO fleet_limits (slot,max_rooms,max_ai_rooms) VALUES (1,2,1)'
spacetime sql "$STAGING_DB" -s "$STAGING_SERVER" 'SELECT * FROM fleet_limits'
```

To drain new hosting in staging, change the existing row in place. Use the same command with the previous ceiling to reopen.

```sh
spacetime sql "$STAGING_DB" -s "$STAGING_SERVER" 'UPDATE fleet_limits SET max_rooms=0 WHERE slot=1'
```

A row with `max_rooms=0` blocks new hosts while existing rooms run to completion. At capacity players can still join friends, reconnect and use Find Game. Switching off AI hosting alone leaves human-only hosting available. The overall limit includes Lobby, Countdown, Live and Results. Neither setting reserves player seats or suppresses traffic on existing connections. Never count on these limits alone to control billing. Room discovery is public within a database.

### Repeatable fleet rehearsal

Use a Linux machine with an imported Godot project, the local SpacetimeDB CLI, Python 3, curl and GNU coreutils. The wrapper creates an isolated owner and server on a random loopback port. It takes a WASM path and refuses arbitrary network destinations.

```bash
GODOT=godot bash server/tools/rehearsal.sh \
  server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm \
  --rooms=4 --seats=2 --seconds=45
```

Each room alternates between Wafra and Jal. The script opens independent Godot SDK sessions in a single headless process and fills the grid to 32 with real server bots. Each human seat sends synthetic motion at a target of 20 Hz and occasional MG bursts after the opening truce. The script checks room isolation, both clients' shot streams, trigger delivery, minimum generator throughput, pose acknowledgement and cleanup. It reports connection-to-seat and pose-to-own-row echo times including local SDK polling. A missed generator target invalidates the workload. Check CPU contention and client deaths as well as module latency. This test excludes graphics, internet latency, the Steam exchange, per-bullet hit reports and Maincloud billing.

### What ran for this candidate

In a shared Linux container with a four-vCPU quota, Godot 4.6.3 and SpacetimeDB 2.18.0 ran the command above with concurrent software rendering paused. Eight sessions joined two Wafra and two Jal rooms for 45 seconds of Live play with 120 server bots. All eight sessions shared a host with the server. This measures a specific repeatable local workload. Eight humans with bots in four rooms produce far less replication than 128 independent human clients.

| Metric | Observation |
|---|---|
| Connection to confirmed seat, p95 | 717 ms across 8 joins |
| Client poses submitted / own rows observed | 6,891 / 6,700 |
| Pose echo p50 / p95 / p99 | 29 / 47 / 109 ms across the acknowledged sample |
| Remote pose rows received | 56,968 |
| Scripted MG bursts / replicated | 136 / 136 |
| Distinct bot shots across rooms | 307 |
| Per-room shot stream mismatches | 0 |
| Rows after leave | 0 in open_room, rival_room, car_state, fire_event, motion_debt and pilot |

A preliminary single-room run during software rendering fell short of the generator target. A run before the final project import also logged a missing class registration. Both were discarded. The wrapper now rejects script errors even if gameplay proceeds. Sharing CPU with render jobs or increasing human fan-out can produce very different results. Do not use these observations to set a billing or public capacity limit.

The same candidate passed a local in-place migration from `340bfe2` with deletion disabled. Both the existing profile and pre-upgrade open lobby survived. The checks ran against disposable databases. No Maincloud data or Steam accounts were involved.

## Cost and retention

The client sends poses at [20 Hz](../scripts/game/modes/online_mode.gd). For N continuously active cars, pose submissions scale as `20 × N`. With every player subscribed to the entire match including their own row, fan-out can reach `20 × N²` changed-row deliveries per second.

| Full room | Submitted poses/s | Potential pose row deliveries/s |
|---|---:|---:|
| 8 drivers | 160 | 1,280 |
| 16 drivers | 320 | 5,120 |
| 32 drivers | 640 | 20,480 |

These are planning counts. Actual bytes depend on batching, compression, reconnect snapshots and other activity. Continuous MG bursts can also add up to one private history insert per accepted pose. There is no comparable WAN or billing measurement in the CLI tests.

- A five-second sweep removes up to 8,192 expired fire events with their ledgers. Ordinary events last at least 10 seconds. Mines retain their full 41.6-second hit window.
- New room cleanup uses match and player indexes. Name changes touch the profile and active seat only. Closing a round removes car poses, upgrades, pads, objects, drops and short-lived combat data. Pending timers with missing targets become harmless.
- The existing five-second sweep checks human-only Lobby rows for seats disconnected for at least 180 seconds. It modifies at most 16 lobbies per pass to spread recovery writes after an outage. Empty unplayed rooms disappear. A backlogged sweep can take longer. AI rooms use a separate budget of 16 cleanups per sweep for offline lobby seats and abandoned rooms after 60 seconds. Countdown, Live and Results follow the match timers.
- Profiles, unlocks, played rounds, scoreboard names at the time and kill history persist. Older leftover rows from prior releases are untouched. Find Game now subscribes through the indexed open_room keys. A first sweep backfills any surviving lobbies on migration. Hosting reads the sender’s profile instead of every past game. Once seated, both paths subscribe to the chosen match. These changes reduce initial downloads but do not restrict explicit public queries. Set a retention and deletion policy before an unrestricted release.

## Gates before increasing access

Run a fixed-duration test on staging with real clients in Kuwait and another region. Start with a small room, then fill 8, 16 and 32 seats. Repeat at the expected peak number of concurrent rooms. Include sustained combat, reconnects and repeated rematches. Keep an idle baseline for the same duration.

| Measure | Gate |
|---|---|
| Acquisition and play | Record join success, time to first controllable frame, p50/p95 round-trip time, disconnections and visible corrections. Investigate sustained RTT above 150 ms from Kuwait. |
| Server and storage | Compare reducer errors, scheduled-event lag, room counts and row growth across consecutive rounds. Verify no duplicate seats, unexpected loss of XP or live-state leaks after closure. |
| Budget | Record metered usage for each billing dimension. Subtract idle usage over the same interval and divide by connected player-hours. Project that rate onto the planned player-hours at the same room sizes, add idle usage and reserve headroom. Check the owner's current limits and prices before granting more keys. |

**Hold expansion** if the projected spend exceeds the owner's limit, input processing falls behind or stored rows grow beyond the retention plan. Steam cohort limits control distribution. They cannot throttle direct Maincloud traffic.

## Remaining trust boundaries

- Input size checks run inside reducers after decoding. Display names accept up to 256 bytes and keep at most 20 characters with control and directional override filtering. Catalog identifiers over 128 bytes are rejected. These bounds reduce work and error echo. They cannot meter connections, subscriptions or aggregate request rates.
- Public reads remain possible. Unlocked servers also accept anonymous identities. A connected idle player can still block ready-up. Portable mode assumes one active game process per identity. For Steam cohorts deploy and monitor the [ticket verifier](STEAM_ACCOUNT.md), set the database to locked and test your own audience before admission. Publisher keys must stay on that service.
- Movement remains client-simulated with server sanity checks. [Validation limits](../server/README.md#risks-and-open-decisions) still apply. Treat game-client scores as unverified for competitive leaderboards. Plan reporting, moderation and account deletion before broad public access.
