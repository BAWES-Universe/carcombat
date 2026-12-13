# Two-client shot reception

## What failed

Two real headless Godot 4.6.3 clients reproduced the 25-second smoke failure on
`e0ed010` with the Online Rivals module and local SpacetimeDB 2.18.0. Temporary
tracing counted the autopilot's targeting time, `Combatant.shot_seq`, calls to
`NetSession.fire` and the shooter and shot IDs on each incoming `fire_row`.

* In a failing run neither client fired. The host never acquired a lock. The
  guest's longest lock lasted 133 ms against a 250 ms reaction time. Both
  clients launched zero shots, submitted zero fire calls and received zero rows.
  The test cuts the guest connection at 10 seconds, unlocks weapons at 12,
  forces the host through the kill floor at 15 and sends the guest after salvage.
  The two cars can miss each other in the remaining time.
* In a passing run only the guest fired. Both clients counted the same five rows
  from seat 2, with shot IDs 1, 3, 4, 6 and 11. The guest counted its own echoes
  as incoming fire. MG rounds share a burst ID for 0.95 seconds, so the 12 local
  launches in that run produced five fire calls.

The reproduced miss happened before transmission. The historical failures
lacked sender traces, so their exact cause cannot be confirmed retroactively.

## Run the check

[Start a fresh local server](../server/README.md#run-it-locally) with the module
published as `carcombat`. From the repo root run

```sh
GODOT=godot PORT=3000 bash tools/online_smoke.sh 25
```

From second 19, a driver with no confirmed shot taps the regular MG trigger
when available. The test can retry after 1.2 seconds. Normal combat gates,
burst grouping, server acceptance and subscription delivery still apply.
Each client must see both its own accepted fire and fire from the opposite
human test driver. Check `ONLINE_FIRE` in `logs.online_host.txt` and
`logs.online_join.txt` for the trigger count, launches, local and peer rows.
This proves two-way delivery. It does not require a projectile to hit a car.

Append `--observe-fire` after `25` to rely entirely on autopilot aim. This
diagnostic keeps the same assertions and can intentionally fail.

## Controlled reruns

Only the smoke tools changed on the same baseline. Each trial used a fresh
loopback server, two processes, Junkyard deathmatch and 25 live seconds.
Pairs show host / guest.

| Trial | Scripted trigger presses | Local rows | Peer rows | Result |
| --- | --- | --- | --- | --- |
| 1 | 1 / 1 | 1 / 3 | 3 / 1 | Pass |
| 2 | 0 / 0 | 2 / 2 | 2 / 2 | Pass |
| 3 | 0 / 1 | 3 / 1 | 1 / 3 | Pass |
| 4 | 1 / 1 | 1 / 2 | 2 / 1 | Pass |
| Observer only | 0 / 0 | 2 / 0 | 0 / 2 | Expected failure |

In the observer trial the host launched 11 rounds and the guest launched none.
Both clients saw the host's two fire events. The host failed the peer check and
the guest failed local confirmation, correctly exposing one-way fire.
