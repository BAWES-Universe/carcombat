# Living Frontiers

> This is the historical #81 report. [Gulf Shift](GULF-SHIFT.md) supersedes the vegetation, material and performance budgets below.

Two fictional landscapes inspired by Kuwait. Open **Play**, select **Dust Crown**, then choose the world. Both maps support **Dust Duos** and the existing Garage. On each map, the routes from the outside start grid to the first pickup stay clear. Once you leave them, take the fast road or climb out of sight.

![The northwest pass leading to the Wind Farm](evidence/frontiers/jal_flint.jpg)

[Watch the ten-second driving film with game audio](evidence/frontiers/frontiers.mp4)

## Three drives to try first

1. **Glass Farms, Wafra.** Start 32 m east of the north–south farm road, halfway between Glass Farms and Cold Store. Face east. Hold full throttle and keep straight. The lip carries you over the cut, with the irrigation pivot off your right. Try correcting the landing with air control.
2. **Quarry ridge, Jal.** Head north from the Quarry around the ring. Halfway towards Ridge Camp, turn outward onto the spine. Look down into the pass before committing to a descent. The storm can send a whole column of cars up the same road.
3. **Western wadi, Wafra.** Start just northwest of Wafra Market. Drive west on the line 120 m north of the market. The launch is long enough to change your facing mid-air. A bad landing here costs more speed than at Glass Farms.

| Car physics run, no jump or boost | Start (x, z) | Heading | Travel | Peak car Y | Longest airtime | Exit |
|---|---|---|---:|---:|---:|---:|
| Glass Farms | 512, 240 | E | 235 m | 20.1 m | 2.12 s | 151.1 km/h |
| Quarry ridge | 772, −320 | ENE | 336 m | 105.1 m | 0.82 s | 153.3 km/h |
| Western wadi | −40, −120 | W | 248 m | 24.4 m | 2.02 s | 97.9 km/h |

![A throttle-only Wafra jump from the moving car camera](evidence/frontiers/wafra_apex.jpg)

## Same ground, two builds

These are in-engine location shots. The camera uses the same X/Z, field of view and heights above the local terrain in both builds. The eye and target move vertically with the ground. The scenes use a clear-weather developer camera with no match or HUD. The driving shots use the game's actual car physics and a scripted camera.

| One Garage at 41396bf | Living Frontiers |
|---|---|
| ![Old northwest berm](evidence/frontiers/before_jal_fork.jpg) | ![Exposed rock beds in the cut above the Wind Farm](evidence/frontiers/jal_fork.jpg) |
| ![Old high plain](evidence/frontiers/before_jal_hill.jpg) | ![High Camp on its graded shoulder](evidence/frontiers/jal_hill.jpg) |
| ![Old Wafra orchard](evidence/frontiers/before_wafra_orchard.jpg) | ![Date clusters, flowering ground cover and young palms](evidence/frontiers/wafra_orchard.jpg) |
| ![Old sand bank](evidence/frontiers/before_wafra_beam.jpg) | ![Well Six at sunset](evidence/frontiers/wafra_beam.jpg) |

## Follow the pennants

There are **36 new places to drive through**. All carry a cache under cover. Twelve have a chart label and an outside Heat relay. The other 24 reward following a flare, a mast, a windsock or a glimpse of woven fabric. Look for two gilded falcons. They are hidden art details with no gameplay bonus.

| Jal Al-Zor · 20 stops | Wafra Frontier · 16 stops |
|---|---|
| High Camp, Well Nine, Oil Sands, Falcon Hill, Dry Dock and Pearl Bay | Sadu Camp, Farm Shop, Well Six, Hay Silos, Crude Line and Dairy |
| ![Storm route, place names and altitude on Jal](evidence/frontiers/jal-map.jpg) | ![Terrain-aware personal pin and forecast on Wafra](evidence/frontiers/wafra-map.jpg) |
| ![Date palms between the rocks south of the bridge](evidence/frontiers/jal_oasis.jpg) | ![Alfalfa rows beneath the irrigation pivot](evidence/frontiers/wafra_crop.jpg) |
| ![A working dhow site on the bay](evidence/frontiers/jal_dhow.jpg) | ![Farm Shop with its silo, cart and woven awning](evidence/frontiers/wafra_farm.jpg) |

Tap **M / Create / View** for the map, aim at the destination and hold the map control to pin it. The line follows passable terrain around steep cuts. Check the altitude at your marker before choosing a side. In split screen each seat has its own pin. The two chart examples above use staged 16-car rounds with an advanced clock.

Jal retains eight district finales and two curved approaches to each. Wafra keeps the four straight approaches and adds four yard destinations with hooked approaches. There are still four single-claim, two-salvage contests. The server and client work backwards from the narrowest pocket to reserve four different pads. They favor alternating routes between relay stops and highways, with 240 m of separation when possible and 40 m of margin at the end of each window.

![Bridge, quayside palms and the skyline beyond Sabiya Span](evidence/frontiers/jal_span.jpg)

## What the tests establish

Two independent Godot clients on loopback joined one local SpacetimeDB instance per map. A split-screen host supplied two seats. A separate player supplied the third. All three seats were scripted. The module filled the other 29 seats. Each game ran to one survivor and both clients agreed on the shot, pose and scoreboard digests. Each field used all seven weapon types. These two rounds measure bot-filled play. Match duration with 32 human players remains untested.

| Full match | Jal | Wafra |
|---|---:|---:|
| Time alive until one survivor | 4m 55s | 5m 32s |
| Bot position samples, seconds 1–60 | 6,807 | 6,936 |
| Unsupported after wheel check | 0 | 1 |
| Total AI distance during sample | 30.57 km | 27.25 km |
| Matched shot rows in first minute | 200 | 220 |
| Districts entered in sample | 7/9 | 8/9 |
| Distinct pads claimed by AI by first shrink | 63 | 65 |
| Final winning seat | 15 | 18 |

The probe checks support under the center first, then at wheel positions when straddling a lip. Four center misses on Jal had support. One of two on Wafra was unsupported for a single sample. No sustained unsupported run remained. A narrow cliff near (1026, −754) in an earlier build drove a new regression test. [Raw samples and digests](evidence/frontiers/two-clients.txt) · [Server test extract](evidence/frontiers/server.txt)

| Split-screen host on Jal | Split-screen host on Wafra |
|---|---|
| ![Online Jal split screen](evidence/frontiers/split-jal.jpg) | ![Online Wafra split screen during opening](evidence/frontiers/split-wafra.jpg) |

These are separate live split-screen photo runs on software GL. Wafra was photographed during development before the final navigation fix. The screenshot readbacks stalled the software renderer, causing a reconnect on Wafra and timed-out inputs on Jal. The two uninterrupted final games ran headless without that step.

### Can the bots get there?

The Rust survey checks all 64 starts against every pad. It found **9,216 of 9,216** routes on Jal and **9,024 of 9,024** on Wafra. Six uphill routes on Jal needed a longer detour allowance based on elevation gain. At the old flat-distance budget, 9,210 passed. Across all 12 maps the result is 22,473/22,622. The remaining misses are on other maps.

The server samples overlapping roads on a 4 m grid. A build step precomputes exits from connected sectors so live bots can steer across a huge map without searching the whole grid. Offline bots and player pins share an elevation-weighted route grid built from the 8 m ground collider. Offline endpoint checks passed on 233/233 Jal and 229/229 Wafra routes from rotating starts. In 12 physical drives, eight Jal cars and four Wafra cars got within 5 m of their goals without an unstick reset. Static reachability cannot guarantee success during collisions, crowded entrances or moving fights.

## Graphics and cost

The large rock cover uses six simplified CC0 scans and derived convex hulls. Small rock flakes sit against individual steep terrain triangles. Only the large pieces block cars. Original botanical art supplies date clusters, fronds, tamarisk, acacia, flowering ground cover and irrigation rows. The 612 original collidable palm trunks on Wafra retain their placements. Extra trees and ground cover are visual. Both quality presets keep the same trees, caches and obstacles.

- Jal has 1,140 trees and 71,624 ground clumps. Wafra has 1,288 trees and 55,323 clumps. These are authored population counts across the whole world. Distance limits and tile culling restrict what gets drawn.
- The Performance preset uses 53,678 and 41,282 clumps respectively. A near date palm drops from 740 to 496 triangles. A distant one uses 66. Ground cover recedes, and decorative trim and distant trees stop casting shadows. The static light survey keeps terrain shadows beyond the near cascades.
- The new scenery costs extra rendering work. These are Godot visible draw-call counts on **Performance**, one clear-weather 960×540 view at a time, no cars. They exclude the cost of full matches, shadow passes and a second viewport. Counts are useful for comparison and do not establish FPS.

| Locations | One Garage | Living Frontiers |
|---|---|---|
| Jal · pass / high / wind / salt | 40 / 30 / 41 / 46 | 99 / 89 / 93 / 109 |
| Wafra · orchard / crop / camp / wells | 116 / 108 / 83 / 102 | 169 / 163 / 135 / 165 |

The reference environment ran Godot 4.6.3 Compatibility on Mesa llvmpipe under Xvfb. Try a wide view over the Wind Farm and a split-screen drive through Date Groves with both cameras close to foliage on a target GPU. Frame times, load times and pop-in on low-end hardware still need that check. Public Maincloud cost, internet latency, Windows controller feel and a signed-in Steam client were outside these runs.

Both the portable and private Steam App 480 exports passed the release runtime boot check. Rendering the packaged flint and orchard views in Performance mode with Godot on Linux produced identical JPEG checksums across editions. These checks exercise exported content. They leave native Windows installation, real Steam sign-in and hardware testing for a device pass.

## Rollout

1. Keep the existing Maincloud database and back it up. Let active rounds and lobbies finish. The two arena IDs are shared with older builds that have different terrain, objectives and pickups.
2. Publish **one matching carcombat module**. The checked-in map export and navigation data plus the compiled routing index ship in that WASM. Use the owner package’s **Publish Maincloud.cmd**, or run the following from a signed-in owner shell in the checkout.

```sh
cd server/carcombat
cargo build --locked --release --target wasm32-unknown-unknown
spacetime publish junkyard-heat --server https://maincloud.spacetimedb.com --bin-path target/wasm32-unknown-unknown/release/carcombat.wasm --delete-data=never --no-config
```

3. Review the publish plan. Stop if it proposes destructive work. This update changes no public schema or bindings. Upgrading the One Garage module in a disposable local database preserved a named profile.
4. Update every standalone and Steam client together, then create new rooms. The new client compares the replicated pickup IDs, types and positions before admitting a frontier seat, including rematches. Old clients lack this check. Offline players only need the game. The project version remains 0.12.0, so identify builds by commit or checksum.

## Reproduce

Start with Godot 4.6.3 on PATH. The [server guide](../server/README.md#regenerate-map-data) covers map export and the two collision bakes. For each live test, use a fresh isolated local instance listening on loopback port 3000 with the matching module named `carcombat`.

```sh
export GODOT=godot
bash tools/ci_local.sh --keep
(cd server/carcombat && cargo test --locked && cargo test --locked --release)
export SMOKE_WASM="$PWD/server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm"
bash server/smoke_test.sh
bash server/smoke_test.sh --royale
bash server/smoke_test.sh --rivals
bash server/smoke_test.sh --public
RIVALS_FINISH=1 bash tools/jal_online_smoke.sh --map=jal --split
RIVALS_FINISH=1 bash tools/jal_online_smoke.sh --map=wafra --split
```

The scenery is checked in. No art tools are needed to play or export. After changing the height field, casting geometry or sun angles, regenerate the masks and verify the server surveys. [Asset provenance and optional generators](../assets/CREDITS.md#living-frontiers).

```sh
godot --headless --path . -s tools/frontier_survey.gd -- /tmp/terrain
python3 tools/branding/frontier_light.py /tmp/terrain
godot --headless --path . --import
godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --disable-render-loop -s tools/frontier_photos.gd -- jal /tmp/photos fork hill flint
godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --disable-render-loop -s tools/frontier_photos.gd -- wafra /tmp/photos orchard beam
godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --fixed-fps 24 --write-movie /tmp/jump.avi -s tools/frontier_flow.gd -- wafra
```

For the driving film repeat with `jal` and a separate output file. For the menu previews, resize the flint and orchard JPEGs to 640×360 at quality 95. For the budget survey use the location IDs in the table at 960×540 and append `--quality=performance` after the view names.
