# Ridge Run playtest record

[How to play, publish and repeat the checks](../../RIDGE-RUN.md) · [Map review](../../JAL.md) · [Weapon decisions and sources](../../FAIR-FIGHT.md) · [Shot investigation](../../SHOT-CHECK.md)

Godot 4.6.3 clients connected over loopback to a real SpacetimeDB 2.18.0 server. Test drivers used scripted inputs or autopilot. A seat is a separate signed-in game identity. Results below distinguish multi-process matches from several SDK connections in one process. No public database was touched.

## One whole 32-driver match on Jal Al-Zor

Two Godot processes, two player seats, 30 server bots. The last car won after **311.05 seconds**. Both clients reported player 22 as the sole survivor, the same first-minute shot IDs, shooters and weapons, and an identical final scoreboard across all 32 rows. The two hashes below are the independently observed event and scoreboard digests. They do not measure position latency.

```text
first_minute_shots=134
events=91250fa4550ea72a304f23d087bd2819137d568f6be71e88e626a178eba2b98d
scoreboard=5a572edb1059b09d489d2185c0033344f148f560cb831d669b8103e7eb424e89
```

All 30 bots moved more than 5 m. By the 66-second sample the clients counted 61 bot shot rows, 66 bot damage events, 57 bot pickup claims and six KOs. Across the full round the bots fired all seven weapon types. A burst of MG rounds can share one shot ID.

| Also exercised | Observation |
| --- | --- |
| Jal split-screen, two processes on an earlier build | Three player seats and 29 bots. All bots moved, both processes agreed on 193 first-minute shots and ten KOs by 66 seconds. A separate [rendered capture](split.jpg) stalled on software rendering long enough to reconnect and missed events. It failed the digest comparison. |
| Freeze on Corniche | Three SDK connections. Two attackers landed bolts at 0, 679, 1973 and 2339 ms. All three clients counted four damage events and **one** stun. The target lost 24 HP, could not fire during the 1.30 s lock and could fire after thaw. A full rack left the next pad available for the second attacker. A separate shield run verified absorption. |
| Jal supply race | Two SDK connections, one contested gold pad. Both saw a single two-salvage payout. No second payout after ten seconds. |
| Dust Duos | Three SDK seats and one server bot. Knock, successful 40% restore, no friendly damage, partner wipe, human and AI victory, shared placement, XP and Diwaniya credit. |
| Online Heatball during development | Two Godot processes allied against two bots finished 4–3 and retained the sport settings for a rematch. A second split-screen run with three player seats and one bot agreed on the 0–1 score through the reset. Combat was disabled. |
| Offline co-op | Simulated 181.28 seconds through results. Rivals won 10–5. Zero friendly KOs. |
| 25-second online check | Host saw two own rows and three peer rows. Guest saw three own rows and two peer rows. No scripted backup presses in this run. The original failing autopilot could finish with no shots fired. Old traces cannot establish the cause of both historical misses. |

## Build and regression gates

- Local CI finished with zero enforced failures. Top speed **158.5 km/h**, 0–100 **1.85 s**. Informational brawl had seven KOs and 15 rocket hits. Inspected both rendered CI frames and the gallery. The Rush test passed its assertions but Godot logged one resource still in use at process exit.
- Debug and release server tests each passed **78/78**. Re-exported map data, hazards and bot navigation matched the checked-in data. The static planner found 18,557 of 19,550 spawn-to-pad routes, including 7,591/7,616 on Wafra and 6,733/7,552 on Jal. These are bounded planning checks. Routes through complex terrain remain a tuning target.
- Core, Rivals, Public and Royale CLI suites passed on the final release WASM. Updated a local previous Online Rivals module in place with `--delete-data=never` and read back the saved profile name `BeforeUpdate`.
- Built the non-Steam Windows x64 portable archive and NSIS installer. Staged the Steam test build for App ID 480. GodotSteam 4.24 exposed 50 expected methods and 14 events. Linux release-template boot checks reached `WORLD_READY` with the exported content.
- The matching Maincloud module SHA-256 is `ba28b46ed726e863a1feb7e271ac9d56326df5f8b3553c698e6479c28facdc2f`. Check the extracted `carcombat.wasm`, not the archive.

## Still to verify

A single full match is a sample, not a duration distribution. Repeat with human drivers at Internet latency, congested connections, simultaneous rooms, a low-end GPU, physical controllers, native Windows installation and signed-in Steam or Deck. Measure Maincloud cost and tick time before public rollout. The online sport uses an authoritative 20 Hz ball simulation and validated car inputs. Contact feel still needs a human comparison with offline rigid-body play. Server bots use simplified motion and static navigation. Four-player squads, offline squads and full replay of events missed during disconnection are outside this change.
