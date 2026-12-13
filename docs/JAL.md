# Jal Al-Zor

Jal Al-Zor is a fictional stretch of the escarpment north of Kuwait Bay. Four
through routes meet at **Gate 80**. A highway at radius 832 m links eight outer
districts. Cut across a ridge to pick up missiles and scout the road below, or
drive along the floor of a gully to break sight lines. The bay, distant city and
peaks beyond the guardrail are scenery.

| Direction from Gate 80 | Landmark | Driving choice |
|---|---|---|
| North | Sky Array | Climb to the dishes on the 26 m shelf. Use their bases to break a lock. |
| Northeast | Ridge Camp | Slip through the striped tents or flank on the dirt tracks. |
| East | The Quarry | Cut under the yellow conveyors and use the crusher towers as cover. |
| Southeast | Net Yard | Follow the marked bend past the sail lofts or dive through an open bay. |
| South | Sabiya Span | Take the ramp to claim Power and Napalm 10 m up, or cross beneath along the highway. |
| Southwest | Salt Works | Circle the brine tanks and watch for cars emerging from the salt basin. |
| West | Outpost | Turn off the straight through a service bay before rejoining the loop. |
| Northwest | Wind Farm | Follow the spinning rotors to the open plateau. |

The storm curves toward one of these eight districts, with two approaches per
destination. The last crossing can become a fight above and below the same patch
of road. The storm measures horizontal distance on both levels.

## Wafra review

| From the generated map data | Wafra Frontier | Jal Al-Zor |
|---|---:|---:|
| Playable diameter | 2.1 km | 2.8 km |
| Inside the circular boundary | 3.46 km² | 6.16 km² |
| Royale starts | 32 | 32 |
| Closest pair of starts, horizontal | 192.0 m | 226.4 m |
| Farthest start from its nearest pickup, straight line | 74.3 m | 68.1 m |
| Pickup pads | 119 | 118 |
| Named districts | 9 | 9 |

Wafra already has separated starts, nearby loot, six wadi crossings and nine
two-way loading decks. Its four possible finales cluster around the central
farm lanes. The change keeps those routes and adds four timed supply runs on
both maps. Jal spreads the finales around the loop and has 78% more area with
roughly the same amount of loot. The outlying districts and exposed high ground
are the places to resupply. Travel time and survival depend on the route.

## Verification

Run from the project root after import with Godot 4.6.3. The map tests probe
the actual collision shapes. The supply test checks seeded objectives.

```sh
godot --headless --path . -s tools/wafra_test.gd
godot --headless --path . -s tools/jal_test.gd
godot --headless --path . -s tools/supply_run_test.gd
godot --headless --path . -s tools/map_test.gd -- --map=jal
godot --headless --path . -s server/tools/bake_rival_nav.gd -- --check --map=jal
```

Both maps share an 8 m height lattice with their visible terrain. The server
samples static collision at 4 m intervals. The development survey found a
drivable cell at all 64 spawn positions and every pickup on each map. All
eight spokes and the center of the Jal loop also had continuous samples.
The inner shoulder at Net Yard narrows near the corner of the sail loft.
These checks establish clearance at the sampled points. They do not measure
bot strategy or frame rate on player hardware.

Use a real renderer to regenerate the location photographs. The last argument
is an existing output folder. Supply individual shot names after it to select
views, or omit the names to capture every view.

```sh
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
  -s tools/jal_shots.gd -- /tmp span gate array wind basin coast
```
