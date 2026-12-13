# Steam Playtest · public server operations

**Republish the server in place** to enable the admission and cleanup protections. The [online rivals update](ONLINE-RIVALS.md) adds tables and a creation reducer to the SpacetimeDB 2.18 module. Ship the matching client bindings. Steam distribution doesn't deploy this module. No credentials or Steam IDs are needed to build or test it.

## What a room allows

| Player action | Server behavior |
|---|---|
| Accept a room invite before the round | Same public seat and capacity checks as joining by number. A Steam party reserves no seats. |
| Arrive during the countdown | Existing seats reconnect. New arrivals must wait until Live for modes that allow drop-in. |
| Join an in-progress round | A new identity can spawn during Live Deathmatch, Teams or Bounty if there is space. For Dust Crown the roster locks at countdown. |
| Lose the connection | Reconnect with the same SpacetimeDB identity to recover the existing seat. Repeating a join during play grants no additional spawn. A disconnected car remains vulnerable, including to the storm. In AI rooms a substitute can take over after five seconds. |
| Explicitly leave during Live | In human-only matches and live Dust Crown, the seat stays on the scoreboard and counts against capacity. Other AI rooms refill it. Its owner cannot send more input or create another seat in that round. A new room remains available immediately. |
| Play again | A fresh room has a new ID. Closing the old round never detaches someone who already moved on. |

A room code is **public routing information**. Everyone can read public match rows. Friends-only Steam visibility doesn't make the underlying game private. Steam status, a persona name or an invite are insufficient evidence of account ownership. The server uses the existing SpacetimeDB identity. Keep its token out of presence strings, URLs, diagnostics and cloud saves.

## Verify and release

1. Build with the locked dependencies and install the [local CLI and WASM target](../server/README.md#run-it-locally). Save the prior published WASM with its checksum.
2. From the repository root, run these checks with `STDB_URL` unset. Each smoke suite creates its own in-memory loopback server. Use an absolute path for the previous artifact.

   ```bash
   (cd server/carcombat && cargo test --locked && cargo build --locked --release --target wasm32-unknown-unknown)
   PREVIOUS_WASM=/absolute/path/to/previous.wasm bash server/smoke_test.sh
   bash server/smoke_test.sh --royale
   LOBBY_SOAK=1 bash server/smoke_test.sh --public
   ```

   The migration check creates a profile on the older module, publishes the new module over it and checks the profile survives. The public suite exercises Live drop-in, reconnect, leave, scoreboard isolation, cleanup and input bounds. The optional soak uses real time to confirm that a later disconnect resets only that driver's deadline. The CLI clients are parked between calls.
3. Use a separate, owner-controlled staging database for the first Steam cohort. Give the build its own endpoint and test profiles. Verify the destination from two clients before inviting players. Test an explicit leave, a network drop, an expired invite, the final open seat, a Dust Crown lockout and a rematch.
4. After the gates below, the database owner can use the [owner release kit](WINDOWS.md#database-owner-only) or the [source publish instructions](../server/README.md#publish-to-maincloud-later) for `junkyard-heat`. Keep deletion disabled. Stop if the CLI reports an unexpected schema migration. Check a returning profile's XP and cosmetics and play one real match before expanding access.
5. If the rollout fails, stop admitting new Playtest cohorts, capture anonymized failure counts and use a backward-compatible module that preserves the additive schema on the same database. Review its migration with deletion disabled. A code rollback cannot restore expired lobby seats. Never reset the public database as a troubleshooting step.

## Cost and retention

The client sends poses at [20 Hz](../scripts/game/modes/online_mode.gd). For N continuously active cars, pose submissions scale as `20 × N`. With every player subscribed to the entire match including their own row, fan-out can reach `20 × N²` changed-row deliveries per second.

| Full room | Submitted poses/s | Potential pose row deliveries/s |
|---|---:|---:|
| 8 drivers | 160 | 1,280 |
| 16 drivers | 320 | 5,120 |
| 32 drivers | 640 | 20,480 |

These are planning counts. Actual bytes depend on batching, compression, reconnect snapshots and other activity. Continuous MG bursts can also add up to one private history insert per accepted pose. There is no comparable WAN or billing measurement in the CLI tests.

- New room cleanup uses match and player indexes. Name changes touch the profile and active seat only. Closing a round removes car poses, upgrades, pads, objects, drops and short-lived combat data. Pending timers with missing targets become harmless.
- The existing five-second sweep checks human-only Lobby rows for seats disconnected for at least 180 seconds. It modifies at most 16 lobbies per pass to spread recovery writes after an outage. Empty unplayed rooms disappear. A backlogged sweep can take longer. AI rooms use a separate budget of 16 cleanups per sweep for offline lobby seats and abandoned rooms after 60 seconds. Countdown, Live and Results follow the match timers.
- Profiles, unlocks, played rounds, scoreboard names at the time and kill history persist. Older leftover rows from prior releases are untouched. Open searches can still read historical directory rows. Set a retention and deletion policy and measure directory snapshot size before an unrestricted release.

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
- Public reads and new anonymous identities remain possible. A connected idle player can still block ready-up. The single connected flag assumes one active game process per identity. Before offering private or ranked play, add a trusted ticket-verification service and enforce account, room and rate policy on the server. Publisher keys must stay on that service.
- Movement remains client-simulated with server sanity checks. [Validation limits](../server/README.md#risks-and-open-decisions) still apply. Treat game-client scores as unverified for competitive leaderboards. Plan reporting, moderation and account deletion before broad public access.
