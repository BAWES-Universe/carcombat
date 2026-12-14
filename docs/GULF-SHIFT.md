# Gulf Shift

[Watch three matched plays with game audio](evidence/gulf-shift/combat.mp4) · [Compare the stereo mix](evidence/gulf-shift/gulf-shift.m4a) · [Hear three MG generations](evidence/gulf-shift/three-eras.m4a)

## Try it in five minutes

1. In **Settings → Graphics**, start on Performance for a laptop. Auto follows the preset. Foliage and Terrain can also be adjusted independently for the next match.
2. In Safat, boost up the marked freighter ramp and jump through the Power badge. The extra height is still required. Driving underneath should leave it available. When full, the pad stays armed for a rival and the driver sees a short full-inventory message.
3. Keep the MG held, collect Napalm, then Homing. With default bindings the Heat rocket is **1**, Napalm **2**, Homing **3**. Refill a weapon and it stays in place. Empty a pocket and the next new weapon takes that space. Cycle past empty slots with the wheel or D-pad. Right click or R1/RB fires the selection. Changing selection while holding fire requires a fresh press for the next weapon.
4. In offline combat deal **65 damage**. Look for your driver's gold card and effect summary. Press **R** or use the highlighted pad route and fire when ready. A custom binding wins. Existing layouts which already use R elsewhere keep 7. Signatures remain offline and are earned through damage. Online inventory arrives as confirmed quantities. After a reconnect, simultaneous additions use snapshot order.
5. Aim at a crossing or a narrow exit. The new Napalm leads a moving rival, then follows its arc without steering. Watch the surface, listen for the distinct incoming and outgoing cues and check the confirmed damage total below the reticle. A jump, a shield or getting clear can save you.

[Control study and remapping](CONTROLS.md) · [Audio production and measurement](../tools/audio/README.md) · [Credits](../assets/CREDITS.md)

| 768173c | Gulf Shift |
| --- | --- |
| ![Fixed weapon order](evidence/gulf-shift/baseline-43.jpg) | ![Acquisition order and an earned Red Tide](evidence/gulf-shift/after-43.jpg) |
| ![Old trail](evidence/gulf-shift/old-rocket.jpg) | ![Round collar and a broken plume](evidence/gulf-shift/new-rocket.jpg) |

| Simulated second pad | Confirmed Napalm damage |
| --- | --- |
| ![Two independent seats](evidence/gulf-shift/after-preview-43.jpg) | ![Burn feedback](evidence/gulf-shift/burn.jpg) |

## The wing stays

![Same run before and after](evidence/gulf-shift/wing.jpg)

Same 204.2 km/h pass, 4.4 m above the wing at the centre. The old sphere, measured from the floor, missed the car. The new build awards Power at entry, at 202.3 km/h. No change to the wing, launch, pad coordinates or driving tune. Eight held-jump approaches with the real car went from two successes to eight. A physical contact test now sweeps the car centre through the badge's horizontal and vertical extent. The game checks intervening solids. The server bounds claims against accepted poses and applies the existing inventory and first-claim rules. Server rivals use their driven segments.

A fast claim travels behind the next movement message on the same connection. If two poses bunch together, the server can drop one. A distance rejection can trigger **one** retry after a fresher pose within six physics ticks. Losing the race to another player never retries.

## Read the fight by ear

The dry comparison plays three 3-second takes from `322c748`, `768173c` and Gulf Shift. Listen for the sustained pitch when impacts overlap. The old bullet hit put 65.9% of its upper-mid decay energy near 1825 Hz on the test signal. The new peak accounts for 9.0%. In a separate 35-second bot diagnostic, the previous client generated 155 bullet impacts within 50 m despite no local trigger pulls. Metal impacts also used total travel speed, even when grazing scenery. The new client checks approach into the wall, limits distant volleys and protects close sounds.

The mixer reel switches builds at **0:23**. It replays the same scripted vehicle and event sequence through Godot without music. Measured integrated loudness is −18.7 and −18.9 LUFS. Speaker systems and actual match density still matter.

## Ground and light

| 768173c | Gulf Shift |
| --- | --- |
| ![Before at Date Groves](evidence/frontiers/wafra_orchard.jpg) | ![A dry orchard with drippers, basins and windfall](evidence/gulf-shift/wafra_orchard.jpg) |
| ![Before at a pivot](evidence/frontiers/wafra_crop.jpg) | ![Fallow furrows and a travelling irrigator](evidence/gulf-shift/wafra_crop.jpg) |
| ![Previous rock colour](evidence/frontiers/jal_fork.jpg) | ![Bedded sandstone after the mineral pass](evidence/gulf-shift/jal_fork.jpg) |
| ![Previous wind farm](evidence/frontiers/jal_flint.jpg) | ![Wind farm with shared stone palette](evidence/gulf-shift/jal_flint.jpg) |

Wafra's sun rises from 13° to 31°. A new light survey, warm ground bounce and brighter Gulf sky keep the back of the windbreak readable. Dry rows replace green rings. The 612 existing trunk colliders remain. Road and wadi windbreaks use distinct hardy trees. Decorative planting follows the actual triangle surface and skips steep cuts and outcrops. One mesh per species and detail tier, metre-based bending, alpha coverage on MSAA, and a gradual distance dissolve replace scaling grass and hard tree swaps. Fine alpha detail may still shimmer without MSAA.

The low path loads only the selected survey and aggregate for the ground. It skips normal maps, triplanar rock relief, grass, wind and the extra terrain shadow casters. The directional atlas on both maps caps at 1024 on Performance and 2048 on Balanced. Cinematic keeps the engine budget. Graphics settings never change the terrain, lane layout, pickups or hitboxes.

## Server and test fixtures

Publish the matching server **once** before giving out the new clients. Use the existing `junkyard-heat` database. No table, binding, map-data or navigation resurvey changes are needed. Never delete the data. Old clients still simulate a slower flight. Arrange a coordinated update between matches.

```sh
cd server/carcombat
cargo build --locked --release --target wasm32-unknown-unknown
spacetime publish junkyard-heat --server maincloud --bin-path target/wasm32-unknown-unknown/release/carcombat.wasm --delete-data=never
```

Napalm travels at 54 m/s, up from 30. The parked 30 m test now hits on tick 30 at 60 Hz, previously tick 53. The original 6 m pool lasts 4.5 s at 10 HP/s with a 12 damage splash and a 57 base budget per victim. It now pays all 18 ticks when occupied throughout. Immediate crossings respect the same 250 ms per-target interval. A high airburst cannot start a fire in a valley more than 12 m below. Online, claims are checked along the arc. This remains a bounded validation model for human reports. It does not simulate the entire client scene on the server.

Run the headless suite with `bash tools/ci_local.sh --keep`. Use a disposable, local SpacetimeDB instance running the module as `carcombat` for these probes.

```sh
godot --headless --max-fps 70 --path . -s tools/gulf_online_smoke.gd -- --port=3000
RIVALS_FINISH=1 GODOT=godot bash tools/jal_online_smoke.sh --map=jal --split
RIVALS_FINISH=1 GODOT=godot bash tools/jal_online_smoke.sh --map=wafra --split
```

The first probe connects three SDK sessions, stages a high-speed airborne crossing, and tests fire, including a downhill claim. The full matches use two headless processes each, one with two local seats, plus 29 server pilots. These exercise local loopback. Public latency, physical controllers, split-screen GPU cost and laptop frame rates require hardware testing.

## Reproduce the views

Use Godot 4.6.3 and the same scripts in both trees. The staged clips use real game rendering and audio. The rack scene injects damage receipts to synchronise the unlock. The wing uses scripted input and the firing scene parks the two cars. Movie Maker exports at a fixed playback rate, independent of rendering time. Both revisions warned of resources still in use on quitting the live capture scenes.

```sh
godot --path . --rendering-method gl_compatibility --fixed-fps 24 --write-movie /tmp/rack.avi -s tools/rack_reel.gd -- /tmp/rack
godot --path . --rendering-method gl_compatibility --fixed-fps 30 --write-movie /tmp/wing.avi -s tools/wing_reel.gd
godot --path . --rendering-method gl_compatibility --fixed-fps 24 --write-movie /tmp/fire.avi -s tools/gulf_flight.gd -- --quality=performance
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --disable-render-loop -s tools/frontier_photos.gd -- wafra /tmp/photos orchard crop --quality=balanced
godot --path . --rendering-method gl_compatibility --resolution 1280x720 --disable-render-loop -s tools/frontier_photos.gd -- jal /tmp/photos fork flint --quality=balanced
```

For render cost, use `--fixed-fps 60 --disable-vsync`, the same resolution on all builds, then add `--frames=7` after the quality argument. Each median measures a draw plus synchronous readback after warm-up. It excludes ordinary game simulation. Static memory is Godot's allocator statistic, not GPU memory. To regenerate the compressed height and outcrop resources after changing terrain or placement, run `godot --headless --path . -s tools/frontier_height_cache_test.gd -- --bake`. CI recomputes 204,850 height samples and compares the 991 outcrop placements.
