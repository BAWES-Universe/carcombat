# Local multiplayer verification

The table and screenshots here cover the initial rivals implementation at `9d5a448`, before Steam integration landed. See [PR 77](https://github.com/BAWES-Universe/carcombat/pull/77) for combined-build checks. These are real-time matches on isolated SpacetimeDB 2.18 standalone servers. Each peer is a separate Godot 4.6.3 process using the game scene, SpacetimeDB SDK, ordinary reducers and its own identity store. Human slots use autopilot or synthetic input. The timings below come from the server's Live → Results timestamps. They exclude map loading and the countdown. Match duration varies by seed and play style.

| Scenario | Live time | Observations |
| --- | ---: | --- |
| Junkyard co-op, two humans with two allied rivals against four | 58.63 s | Both clients observed 93 AI fire events across all seven weapons, 102 AI damage events and 16 eliminations. Team 2 won. The peer saw 528 rival pose updates and 39 stand-in updates through a nine-second host outage. |
| Wafra Frontier, two humans plus 30 rivals | 322.01 s | Both saw all 30 rivals move and agreed on the single survivor and all final placements. The host saw 31 live eliminations. The spectator missed one notification during reconnect. A late join was refused. The eliminated client reconnected without gaining another life. |
| Wafra, earlier independent seed | 312.26 s | One survivor, 31 eliminations, 84 distinct AI-taken pads, all seven weapon types. |
| Junkyard Free For All | Live drop-in | A guest replaced a rival after firing had begun. No historic fire or kills replayed. The host left and the guest inherited the running room. An AI took the vacancy. |
| Junkyard couch co-op and Diwaniya | 77.99 s | Three human seats on two clients plus five bots. Both clients recorded the same result, followed the host into room 2 and confirmed all three human identities, the scorecard, AI settings and unready local seats. |
| Desal mixed teams | Open-game search | Each team had one human and three bots. Both clients saw all six rivals move. |
| Flare Field Bounty | Open-game search | Both peers saw six rivals move, 13 AI fire events, 17 damage events, four AI-taken pads and two kills in the sample. |

The Wafra guest deliberately sends two self-destruct reports and reconnects as a spectator. Both clients must compute the same SHA-256 over the server winner and ordered roster to pass the podium barrier. They need not see identical transient event counts during a disconnected interval. The results below are the actual per-client log lines from one co-op and one Wafra run.

```text
coop-host.log
RIVALS_PODIUM duration_s=58.634367 winner=[0, 2] alive=6 scoreboard=62abcfeccc3c156e4080b17f3f9db15f0699569e9c89f7ec56eb34155ce84d78 weapons={ "rocket": 41, "mg": 32, "homing": 11, "napalm": 3, "freeze": 4, "power": 1, "mines": 1 }
RIVALS_STATS match=1 mp=1 sent=1161 moving=6 locks=4 bot_shots=93 ai_targets=57 damage=102 ai_pads=10 kills=16 offline_motion=0 substitute=0 early=0 friendly=0 duplicates=0
RIVALS_DONE coop fails=0
coop-guest.log
RIVALS_PODIUM duration_s=58.634367 winner=[0, 2] alive=6 scoreboard=62abcfeccc3c156e4080b17f3f9db15f0699569e9c89f7ec56eb34155ce84d78 weapons={ "rocket": 41, "mg": 32, "homing": 11, "napalm": 3, "freeze": 4, "power": 1, "mines": 1 }
RIVALS_STATS match=1 mp=9 sent=1088 moving=6 locks=4 bot_shots=93 ai_targets=57 damage=102 ai_pads=10 kills=16 offline_motion=528 substitute=39 early=0 friendly=0 duplicates=0
RIVALS_DONE coop fails=0
wafra-host.log
RIVALS_PODIUM duration_s=322.01018 winner=[19, 0] alive=1 scoreboard=7fa8fc513877be2a4672926d04d809096360ce4bc995f766ab0d2c320fc95401 weapons={ "rocket": 80, "mg": 67, "homing": 39, "napalm": 23, "freeze": 21, "power": 2, "mines": 34 }
RIVALS_STATS match=2 mp=10 sent=5205 moving=30 locks=3 bot_shots=266 ai_targets=142 damage=263 ai_pads=80 kills=31 offline_motion=0 substitute=0 early=0 friendly=0 duplicates=0
RIVALS_DONE wafra fails=0
wafra-guest.log
RIVALS_PODIUM duration_s=322.01018 winner=[19, 0] alive=1 scoreboard=7fa8fc513877be2a4672926d04d809096360ce4bc995f766ab0d2c320fc95401 weapons={ "rocket": 78, "mg": 66, "homing": 39, "napalm": 23, "freeze": 21, "power": 2, "mines": 34 }
RIVALS_STATS match=2 mp=42 sent=542 moving=30 locks=1 bot_shots=263 ai_targets=140 damage=261 ai_pads=80 kills=30 offline_motion=0 substitute=0 early=0 friendly=0 duplicates=0
RIVALS_DONE wafra fails=0
```

A separate [live split-screen capture](couch.jpg) shows two local seats connected to another process and five rivals during rollout. It came from a one-frame software rendering pass. The assertions ran separately headless. The [room UI examples](ui.md) are rendered fixtures.

The server smoke tests also upgraded a local database from `ee834c8` using `--delete-data=never` and recovered a named profile. They rejected reserved shot IDs, private timer calls, overfilled co-op and live Dust Crown joins. The idle soak verified that an abandoned 32-seat room releases its profile, room policy and private simulation state.

[Reproduction instructions and scope](../../ONLINE-RIVALS.md#reproduce-the-checks). No production database, physical controllers or WAN clients were used. These runs do not measure Maincloud pricing or a frame-rate budget.
