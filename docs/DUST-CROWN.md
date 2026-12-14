# Dust Crown · 0.10.0

![A driver outside the moving eye at Safat](evidence/dust/Storm.jpg)

## Choose your pace

**Wafra Frontier** is now the default. See the [district map and storm schedule](LONG-ROAD.md) for the 2.1 km, 16-car local and up to 32-player online game. The original venues are still available as Sprints.

## Safat Sprint

1. In **Play**, choose **Dust Crown**, then **Safat Airfield**. Pick a driver in the garage. Try Mishal for a fast escape or Rashed for field repairs.
2. Use the first 12 seconds to scout. You have another eight seconds to loot before the first contraction. Climb the freighter wing from the marked ramp for a power pickup, or shoot open a baggage shutter and cut through the terminal.
3. Watch the next eye on the radar. Outside the wall the arrow gives the direction and distance to safety. The tower is a landmark. Its roof offers no protection from the storm.
4. One life per driver. Switch spectator cameras with left and right after a wreck. At the podium, use left and right for standings and **Enter / Cross** to go again.

The local Sprint field has up to twelve drivers. Ten compact arenas support this rule. As the circle contracts, exposure rises from 5 to 10 to 20 armor per second. The last survivor wins. At 150 seconds, health breaks a tie, then knockouts, then seat order. A new match seed can shift the finishing circle to another side of the arena.

![The wing approach](evidence/dust/Wing.jpg)

## Match night

Deploy the matching [SpacetimeDB module](../server/README.md) once, following the [Windows host guide](WINDOWS.md#host-and-join). Give friends the same client version. A host chooses **Online → Dust Crown → Host Room** and sends the invitation. Each guest pastes it and selects **Join Room**. Wait for everyone before readying up. Wafra and Jal Al-Zor support 32 drivers and Sprints support 16. [Online Rivals](ONLINE-RIVALS.md) explains bot fill, split-screen seats and the lobby lock at deployment. A reconnect restores the original seat. During play a disconnected car stays vulnerable and leaving deliberately forfeits the round.

Choose **Rematch** at the podium. Have the host go first. Guests look for a fresh room by that host for 45 seconds. A player who disconnects while unready can hold up the lobby. Reconnect or open another room. Pick **Free For All** for classic online deathmatch with respawns.

![Full Safat lobby on a local server](evidence/dust/Grid.jpg)

## Final Call

**Play → Final Call** starts a local cup. A storm is closing the airport. Five KOs clear the docks at Shuwaikh. Hunt the courier in Souq for seven Bounty points. The last flight leaves Safat in a Dust Crown showdown. Your driver and points travel with you. The standings award 10, 8, 6, 4, 2 and then 1 point per finish. Score **20 of 30** for the cup. Returning to the title ends the current tour.

A finish adds 75 XP to the local profile. Wins add 75, each of the first five KOs adds 10, the current contract adds 40, and lifting the cup adds 100. Contracts rotate on completion. Each rank needs 150 XP. Rank 2 unlocks **Pearl** in the garage with **V / Triangle**. No unlock changes vehicle physics. The profile and cup record live in `user://driver_pass.cfg` on this device. Local split-screen credits player one. Personal bests in 965 Rush count as wins.

![Ghalia and Inferno in the garage](evidence/dust/Garage.jpg)

## Six hometown drivers

In local garage matches, deal 65 damage to fill the gold slot. Select **R** or cycle to the star, then fire with **right click / R1 / RB**. An attack with no exposed target keeps the charge. Signatures cannot recharge themselves. Online retains the server's balanced, speed and armor classes.

| Driver | Home | Car | Signature |
|---|---|---|---|
| Ghalia | Jahra | Inferno | Red Tide blasts nearby rivals |
| Mishal | Qurain | Raider | Ghost Run restores Heat with a two-second shield |
| Rashed | Shuwaikh | Scrapjaw | Drydock repairs 30 armor under a short shield |
| Hessa | Mutla | Sandstorm | Sirocco pushes rivals out of the eye |
| Bader | Salmiya | Enforcer | Whiteout stuns exposed cars |
| Noor | Ahmadi | Sludge | Black Rain siphons armor |

## Weather and sound

Change the forecast in Play with **Q / E**, the shoulder buttons or a click before selecting a combat arena. The top-row events and online rooms use local climate presets. Weather changes the light, visibility and sound. Grip and steering stay constant. Only the battle royale circle causes storm damage.

| Forecast | Where to try it | What to watch for |
|---|---|---|
| Al-Sarayat | Souq, Desal | Rain at roof edges, ripples and light before thunder |
| Coastal fog | Shuwaikh, Corniche | Low cloud across the road and cool light on distant buildings |
| Dust | Mutla, Safat | Blowing grit and gusts under a warm sky |

![Bounty in the rain](evidence/dust/Rain.jpg)

Drive under a roof and listen for engine reflections. Run up through the gears, jump, land, scrape a barrier and boost. In combat, the pursuit layer of *After the Ferry* follows the same clock as the melody. [Sound design, research and reproduction](../tools/audio/README.md).

## References and trade-offs

- The [Kuwait Meteorological Department's climate guide](https://www.met.gov.kw/Climate/climate.php) describes spring Al-Sarayat thunderstorms, winter fog and dry, dust-bearing winds. These forecasts are artistic presets, independent of real-time weather.
- [Kuwait International Airport Terminal 2](https://www.airport-technology.com/projects/kuwait-international-airport-new-terminal/) informed the filtered daylight and tapering supports. Safat, its carriers and its track layout are fictional.
- [Godot 4.6 fog guidance](https://docs.godotengine.org/en/4.6/tutorials/3d/volumetric_fog.html) informed the split between distance fog and a small number of animated banks. Performance mode halves the particle budget and skips the banks and puddles. Rain shelter uses a static height map. Thin, angled and destructible roofs can be approximate. The mixer separately checks for actual overhead cover.
- [Xbox accessibility guidance on text](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/101) informed the use of mixed-width Safat faces, dark backing panels and prominent action prompts. Small secondary labels still need a living-room readability test. Font licenses and all asset provenance are in [credits](../assets/CREDITS.md).

## Reproduce

After importing in Godot 4.6.3, run `bash tools/ci_local.sh --keep`. Run both `bash server/smoke_test.sh` and `bash server/smoke_test.sh --royale` for the local database suites. With the matching module running as `carcombat` on a fresh private localhost instance, run `godot --headless -s tools/royale_online_smoke.gd -- --port=3000`. This uses a full game client and 15 independent SDK connections. It tests protocol and gameplay state, not 16 rendered machines or Internet latency.

The gallery uses Godot renders on Linux with Compatibility graphics. Combat setups, timers, inputs and camera positions were staged for the captures. The lobby uses real local connections. For an accelerated bot match with sound, run `godot --write-movie air.avi --fixed-fps 24 -s tools/dust_reel.gd`. The Safat Sprint storm lasts 150 seconds. The capture script shortens it to 18.
