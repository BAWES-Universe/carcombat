# Ridge Run

This update stacks on [Play Together #78](https://github.com/BAWES-Universe/carcombat/pull/78). Use a matching game and server build. The project version still reads 0.12.0, so identify the package by its commit and checksum.

![Sabiya Span](evidence/ridge/span.jpg)

## Try it in ten minutes

1. In **Play → Offline → Dust Crown**, open **Arena**, choose **Jal Al-Zor** and start. Press **M** or Create / View to see the highway loop. Hold the same button over a district to set your own route. Reach an interchange from the side to drive underneath, or approach north–south to climb onto the span. [Nine destinations and the Wafra review](JAL.md).
2. In the same match, watch for a gold nut on the map. The first car to reach that Heat pad collects two salvage, enough for a first upgrade. Spend it on armor, speed or damage. Both large maps have four windows at 0:28–1:18, 1:40–2:40, 3:00–4:00 and 4:30–5:20 on the seven-minute clock. The selected pad must be inside the forecast circle at closing. The bonus disappears after one claim. The server authenticates the car, checks proximity and pays the bonus in the pad transaction. No new world-item stream is needed.
3. For a local combat game, **Add Player 2 → Co-op vs Bots**. Connect a controller for P2. Share a score against two AI drivers. First to ten KOs or the lead after three minutes wins. A tie goes to sudden death. In a Duel, try shooting Freeze twice at the same car. The gun and steering return together. Repeated hits cannot restart the stun. [Weapon reference, genre research and tests](FAIR-FIGHT.md).
4. On two PCs, one player hosts **Online → Dust Duos** and sends the invite with **C / Square / X**. The other uses **Join by Code**. Wait for both players to appear before readying up. Check the matching pair numbers. Two people on the same PC stay together. Remaining humans pair by join order before AI fill. With bots off, bring an even number of drivers, at least four. Both 32-car maps and the smaller 16-car Sprints work.
5. For a shorter online match, choose **Online → Heatball**. **Settings → Heatball Co-op** keeps the human drivers together against two bots. Mixed teams and Players Only are also available. The ball, kickoff, goals, assists and clock belong to the server. First to five or a lead after three minutes wins. A tie starts up to 90 seconds of golden goal.

### Saving a teammate

After a combat knock, a stranded teammate has 20 seconds. Follow the rescue bearing. Stop within 10 m on the same level with a clear path for three seconds. Leaving, losing sight or driving away interrupts the hold. The rescue clock samples once per storm tick. A successful rescue preserves inventory, restores 40% HP and grants a short shield. If the storm reaches the stranded car or the partner is eliminated, the rescue is lost. A storm kill, fall or forfeit cannot trigger a rescue. Pairs share placement. Surviving pairs tied at time are ranked by combined HP, then KOs, then team number. This is a two-driver squad format. There is no four-person or offline squad queue.

| Jal Al-Zor | Wafra Frontier |
| --- | --- |
| ![Nine district road map](evidence/ridge/jal.jpg) | ![Farm belt and timed supply](evidence/ridge/wafra.jpg) |

| Sky Array on Jal | Gate 80 on Jal |
| --- | --- |
| ![Satellite dishes above the basin](evidence/ridge/array.jpg) | ![Gate 80 underpass on Jal](evidence/ridge/gate.jpg) |

The map screenshots use seed 965 with the offline clock advanced to 45 seconds. The bridge, dishes and Gate 80 are in-engine location views. Reproduce the views with `tools/jal_shots.gd`.

| First hit | After thaw |
| --- | --- |
| ![Control lock and duration](evidence/ridge/ice.jpg) | ![Two views of the immunity timer](evidence/ridge/guard.jpg) |

| Offline co-op | Online Heatball |
| --- | --- |
| ![Offline co-op score strip](evidence/ridge/crew.jpg) | ![Online Heatball split screen](evidence/ridge/heatball.jpg) |

The first three images above are staged split-screen checks with a virtual controller. The Heatball view is a live server match. This [Jal split-screen frame](evidence/ridge/split.jpg) came from a separate software-rendered capture that stalled the connection. The two clients recovered, but missed events during that run. The clean 32-seat checks below ran headless.

## Deployment

The database owner publishes **one** locked release module to **junkyard-heat** on Maincloud. Drain active rooms first, keep a backup and use the existing database. No token, migration script, seed job or player reset is included. The public tables added are `duos_rescue`, `heatball_state` and `heatball_stats`. There is also a private pairing table and a new `duos_partner` reducer. Existing profile and match rows keep their shape. The same module embeds the new map, server navigation, pickups, timing and combat rules.

From this checkout with Rust, the wasm32-unknown-unknown target and the SpacetimeDB CLI installed, run the following in the module folder. Only the owner signs in.

```sh
cd server/carcombat
cargo build --locked --release --target wasm32-unknown-unknown
spacetime login
spacetime publish junkyard-heat --server https://maincloud.spacetimedb.com --bin-path target/wasm32-unknown-unknown/release/carcombat.wasm --delete-data=never --no-config
```

Alternatively, extract the matching Maincloud package and use **Publish Maincloud.cmd**. Review the CLI plan. Stop if it would drop or replace existing data. Update every standalone and Steam client together after publishing. Old clients cannot display the new modes, predict the new ammunition limits or load Jal. Offline-only players need only the game. Local verification never published to the public service.

## Reproducing the checks

Use Godot 4.6.3 on PATH as `godot`. Start each game smoke with an empty loopback-only SpacetimeDB instance on port 3000, published as `carcombat`. The CLI smoke suites start their own disposable servers. Use `PREVIOUS_WASM` with a previous module to test an in-place update and saved profile.

```sh
export GODOT=godot
bash tools/ci_local.sh --keep
(cd server/carcombat && cargo test --locked && cargo test --locked --release rival_nav -- --nocapture)
export SMOKE_WASM="$PWD/server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm"
bash server/smoke_test.sh
bash server/smoke_test.sh --royale
bash server/smoke_test.sh --rivals
bash server/smoke_test.sh --public
# Run the following independently against local carcombat.
godot --headless --path . -s tools/fair_fight_online_smoke.gd -- --port=3000
godot --headless --path . -s tools/supply_run_test.gd -- --port=3000
godot --headless --path . -s tools/duos_test.gd -- --port=3000
bash tools/online_smoke.sh 25
RIVALS_FINISH=1 bash tools/jal_online_smoke.sh
bash tools/jal_online_smoke.sh --split
DB=carcombat FULL=1 bash tools/heatball_online_smoke.sh
DB=carcombat SPLIT=1 bash tools/heatball_online_smoke.sh
```

[Why shot reception used to be flaky](SHOT-CHECK.md) · [Evidence and remaining limits](evidence/ridge/results.md)
