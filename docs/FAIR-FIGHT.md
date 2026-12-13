# Fair Fight

A Freeze hit opens a short attack window. The driver on the receiving end gets a guaranteed window to steer, dodge and shoot again. Other weapons can still wreck them.

## The four-bolt problem

Previously a driver could carry four bolts, fire every second and restart a 2.2 s stun with each hit. Impacts at 0, 1, 2 and 3 seconds could remove control continuously until 5.2 s. A smaller magazine alone would still allow a squad to alternate attackers.

Now the **victim** owns the clock. The first valid hit disables controls for **1.3 s**, followed by **4.5 s of stun immunity**. At the same four impact times the driver can act from 1.3 s and is vulnerable to another stun at 5.8 s. Every bolt still deals its six base damage. Even continuous coordinated hits can occupy at most about 22.4% of control time in the long run. This bound applies to Freeze, not physical impacts or wrecks.

- A shield blocks the stun and chip damage. Allied contact and rollout never stun. Bader's offline Whiteout uses the same protection after its 1.15 s stun.
- A cyan bearing warns only the threatened seat when a closing, locked bolt could stun it within about a second. Crossing the 60° pursuit cone breaks lock for good. Leave the fuse radius too. A point-blank shot offers little reaction time.
- The weapon rack shows thaw and immunity countdowns. A driver aiming Freeze at a protected rival sees the remaining window and can change weapons or take the chip damage. AI drivers save their bolts for vulnerable targets.
- Steering and weapons return together. The immunity clock cannot be restarted by extra hits. Repair, cover and a saved tank of Heat are ways to turn the fight around. A wreck resets the rack in respawning modes.

## Choosing a shot

| Tool | Pickup / carry limit | Commitment and answer |
| --- | --- | --- |
| MG | Unlimited | Independent pressure at 11 rounds/s. Keep the nose on target. Break the sight line to escape. |
| Heat rocket | 20 Heat per launch | A 0.7 s cycle competes with boost fuel. A late sideways dodge can break pursuit. |
| Homing | 4 / 8 | Light seekers remain the sustained pressure option. Turn across the flight path and use hard cover. |
| Power | 1 / 1 | The 34 m/s heavy hitter rewards close timing or a lead. Deny the direct hit and put a wall between you and the blast. |
| Freeze | 2 / 2 | Make space for a teammate, set up a follow-up or buy time to escape. Use a different weapon after contact. |
| Napalm | 3 / 3 | Predict the route. Drive out of the pool to stop burn ticks. A solid divider also cuts the damage path. |
| Mines | 3 / 3 | Lay a trap with 0.8 s arming time. Change lanes early, jump clear or let cover screen the sensor. |

Base weapon damage, travel speeds, ordinary launch intervals, MG art and audio stay intact. The cap limits carried ammunition. Active mines retain their separate six-per-owner ceiling. A full rack leaves a pad for another driver, including two cars on the pad together. Large-world pickup visibility includes both local cameras. Switching weapons uses the previous shot's recovery, with the existing server jitter tolerance.

## Why these choices

| Reference | Observation and decision |
| --- | --- |
| PlayStation's [Twisted Metal hands-on](https://blog.playstation.com/2011/05/18/twisted-metal-multiplayer-hands-on-jaffes-last-laugh/) and [vehicle tactics](https://blog.playstation.com/2012/02/10/twisted-metal-university-lesson-2-vehicle-tactics/) | Ice Blast belongs alongside differentiated attacks that reward timing and risk. Preserve the setup, make the high-damage follow-up a separate decision. |
| Activision's [Vigilante 8 N64 manual](https://www.gamesdatabase.org/Media/SYSTEM/Nintendo_N64/Manual/formated/Vigilante_8_-_1999_-_Activision.pdf), Power-Ups and Rules of Engagement | A dedicated gun coexists with three carried weapons, firing limits, temporary shielding and radar jamming. Here the stable selection keys stay intact. Per-kind caps limit stockpiles without discarding an unrelated pickup. |
| Blizzard's [Overwatch April 2020 balance notes](https://overwatch.blizzard.com/en-us/news/patch-notes/live/2020/04/) | Blizzard shortened Mei's freeze stun from 1.5 to 1.3 s. At our speeds 1.3 s covers about 44 m of Power flight before inherited velocity. That rewards a nearby setup and leaves room to evade a distant follow-up. The additional immunity is our rule for crowded fields. |
| Epic's [Fortnite v7.40 notes](https://www.fortnite.com/patch-notes/v7-40) | Moving rocket launchers from chests to supply drops concentrated a high-impact pickup at contested sites. Here one Power round makes repeat use depend on another trip across the map. Limiting stock also keeps pads available to a recovering driver. |

## Verification and limits

Run from the repo root with an imported Godot 4.6 project.

```sh
godot --headless --fixed-fps 60 --path . -s tools/fair_fight_test.gd
godot --headless --fixed-fps 60 --path . -s tools/ordnance_fx_test.gd
godot --headless --fixed-fps 60 --path . -s tools/combat_sync_test.gd
(cd server/carcombat && cargo test --locked)
# With this branch published to a disposable local carcombat database
godot --headless --path . -s tools/fair_fight_online_smoke.gd -- --port=3000
```

The local regression uses real combatants, HUD instruments, an intervening wall and controlled contact times. In a separate Corniche run, three independent Godot connections staged routes and contacts through ordinary SpacetimeDB reducers. Two shooters landed four hits at **0, 679, 1967 and 2343 ms**. All three subscriptions agreed on one **1.300 s** freeze and **24 HP** lost. The server rejected an MG attempt during the stun, accepted it after thaw, rejected reuse of a bolt against a second victim, and left a second pad available when a full driver attempted to claim it. The smoke test exercises server rules rather than simulating vehicle physics or Internet latency.

Republish the module with `--delete-data=never` and update clients together. The guard derives from the existing `match_player.frozen_until` timestamp. No extra timers, public rows or per-frame RPCs are required. A rack above the new limit in a live room is clamped on display and on the next launch. One bolt can damage only one victim. Human clients still propose contacts, subject to server validation. Godot checks current-world collision for human shots. Server rivals use their existing baked approximation of cover. Moving props and changing gates can differ between those models. Real friends on high-latency links and human playtests against coordinated squads remain important checks for the timing.
