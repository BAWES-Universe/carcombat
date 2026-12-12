# Night Shift · 0.11.0

A welder wants to buy his tow truck back by the kilo. A courier owes a retired traffic officer two teas. A girl from Jahra wants one more night in her father’s workshop. Six drivers race for the same cup, each for a different reason.

[![Ghalia at the garage](evidence/night/ghalia.jpg)](evidence/night/ghalia.jpg)

## Play a home duel

Press **N** on the title, **Triangle** on PlayStation or **Y** on Xbox. Mouse users can click the driver portraits on the title card. Pick a driver with left or right. You can jump straight into any story.

| In Night Shift | Keyboard | DualSense | Xbox |
|---|---|---|---|
| Fight the rival | Enter | Cross | A |
| Start or resume Final Call | C | Square | X |
| Two players on the couch | F | R1 | RB |
| Replay earned pages | R | Triangle | Y |
| Back | Esc | Circle | B |

A duel lasts up to 105 seconds after the countdown. The opening 12 seconds are for movement. **Two knockouts win.** At time, more knockouts win, then more damage dealt to the opposing car. Shields, self-damage and excess damage from the killing blow do not add to that total. A dead heat earns neither driver a victory.

Each driver brings one local pickup per life. The rocket starts selected. Look for the short control lesson during deployment. For example, on default keyboard controls Bader presses **4** to select Freeze and right-clicks to fire. The machine gun can keep firing on left click. Damage also charges the car's signature.

| Driver | Arena | Rival | Starting pickup | Signature |
|---|---|---|---|---|
| Ghalia | Junkyard | Noor | Napalm | Red Tide |
| Mishal | Souq | Bader | Homing | Ghost Run |
| Rashed | Shuwaikh | Ghalia | Mines | Drydock |
| Hessa | Mutla | Mishal | Freeze | Sirocco |
| Bader | Corniche | Hessa | Freeze | Whiteout |
| Noor | Flare Field | Rashed | Power missile | Black Rain |

![Home duel opening](evidence/night/radio.jpg)

## What comes home with you

- **Skull** marks a duel win. A first win or a cup unlocks that car’s Night finish. The garage cycles finishes with **V / Triangle / Y**. Existing Pearl preferences are respected.
- **Star** marks a two-KO win with no deaths. The archive separately remembers the quickest winning time, including deployment.
- **Crown** marks a Final Call championship. Take the same driver through Shuwaikh, Souq and Safat. Place first through sixth for 10, 8, 6, 4, 2 or 1 point. Lower placements still count for one. Collect 20 out of 30 to get the ending. The recurring drivers are joined by extra entrants on the final airfield.
- **Resume** from that driver's Night Shift card. Each driver has one checkpoint. Completing the last stage clears it for the next attempt. Play → Final Call still starts a fresh cup. Finishing its first stage replaces that driver's checkpoint.
- **Replay** a driver's earned chapters from the album without extra XP. Press Continue to go to the podium after a win, then Enter to race again. At the duel podium **C / Square / X** goes straight to the cup.

![All six Night finishes in the garage](evidence/night/wraps.jpg)

The game saves this progress locally alongside existing rank and records in `user://driver_pass.cfg`. Story awards and paint are cosmetic. Your online opponents still see the cars and colors synchronized by the server. No login, paid currency or daily reset is involved.

## Play with a friend

### On one screen

Open **Couch Rivals** from the album. With one controller, P1 uses keyboard and mouse and P2 gets the pad. With two, each seat can use its own pad. Lock in with Enter, Cross or A. Until both seats are ready, the same button releases your pick. P1's driver sets the arena. P2 can pick any driver, including the same one. In a mirror match each car wears its seat color.

![Choosing a couch rival](evidence/night/couch.jpg)

First to three KOs or highest score at two minutes, with sudden death for a tie. These are the normal Couch Clash rules with a shorter KO target and one signature per seat. Speed and armor are equal. Win counts carry across rematches and map changes. This mode grants no story awards. Standard Couch Clash and Heatball remain separate on the playlist.

### Across the internet

Use the same build on all PCs. Host from **Online**, copy the room code and have friends join it. Choose cars and ready up. Press **Tab / Triangle / Y** on the podium for **Diwaniya**. The host can choose a compatible next arena with left and right. Everyone should accept the rematch. The first player to earn three wins takes the set. Rematching again starts a new set.

![A three-round online scorecard](evidence/night/series.png)

The game counts confirmed server outcomes once per room. Team wins count for every winning driver and draws count for nobody. A rematch follows the same host and mode. The host's arena list accommodates the previous round's field. A player arriving late sees only the rounds they witnessed. Leaving, switching accounts or closing the game clears that personal card. Older clients may need a fresh room code after an arena change. There is no persistent online ladder.

**Server deployment** — The release keeps Maincloud database `junkyard-heat`, the generated bindings, schema, reducers and simulation. An existing integration server needs no republish or data reset.

## A secret on the waterfront

Choose Bader's duel or a regular Corniche match. Once weapons go live, drive under either shell by the souq. Follow the compass to the striped seafront kickers. Clear either glowing ring **in the air within 15 seconds**. A missed jump can be retried by returning to the passage. The first completion followed by a saved match result gives 100 bonus XP and a permanent mark on Bader's card. The fireworks respect reduced motion. A rival can still hit you on approach.

[![Aiming for the seafront kicker](evidence/night/pearl.jpg)](evidence/night/pearl-run.mp4)

[Watch the run with game audio](evidence/night/pearl-run.mp4) · [See the celebration](evidence/night/fireworks.jpg) · [Hear Lights of the Boom](evidence/night/score.ogg)

The score layers percussion and melody as combat intensifies. Each car has its own synthesized activation sound and motor pulses. [Music notes and instrumentation](../tools/audio/README.md#lights-of-the-boom) · [Original art and licensing](../assets/CREDITS.md) · [Genre and Kuwait research](NIGHT-RESEARCH.md)

## Reproduce the playtests

Use Godot 4.6.3 from the repository root after importing assets. The full check is `bash tools/ci_local.sh --keep`. These are the shorter routes.

| Check | Command |
|---|---|
| Title to ending, save migration, seat assignments and rematches | `godot --headless --fixed-fps 60 -s tools/night_shift_test.gd` |
| Six unforced autopilot duels | `godot --headless --fixed-fps 60 -s tools/duel_probe.gd -- 965` |
| Actual ramp, route rules and split isolation | `godot --headless --fixed-fps 60 -s tools/harbor_test.gd` |
| Paint swaps, geometry and material ownership | `godot --headless --fixed-fps 60 -s tools/livery_test.gd` |
| Score, sound and motor priorities | `godot --headless --fixed-fps 60 -s tools/encore_test.gd -- --audio-test` |
| Series, draw, identities, team wins and arena capacity | `godot --headless --fixed-fps 60 -s tools/online_series_test.gd` |

For an actual local series start a development server per [server setup](../server/README.md). Use empty, distinct XDG_DATA_HOME directories for two Linux clients. Run `godot --headless -s tools/online_series_smoke.gd -- --port=3000` and add `--code=ROOM_CODE` on the guest. The smoke test uses the server's self-destruct action to reach the podium quickly.

Two six-bout test passes with autopilot, seed 965, 60 Hz and hitstop disabled produced 32 KOs in 12 rounds. Three went to the damage tiebreak. These are observations, not predictions of human match lengths. Times include deployment and exclude the countdown.

| Arena | First observation | Second observation |
|---|---:|---:|
| Junkyard | 79.23 s | 74.33 s |
| Souq | 105.02 s | 95.83 s |
| Shuwaikh | 105.02 s | 105.02 s |
| Mutla | 50.38 s | 70.07 s |
| Corniche | 100.00 s | 100.00 s |
| Flare Field | 51.47 s | 51.47 s |

Bader’s autopilot needed its existing recovery near the east ramp on both Corniche runs. A separate replay finished without a reset. Timing can differ with physics contacts. On the same software GL garage view, the finish swap held draw calls at 58 for Raider and 60 for each other car. A staged Corniche promenade view changed from 214 to 222 submissions. These figures cover those camera positions only. They do not establish frame rates on PC hardware.

### Capture notes

[Previous Final Call finish](evidence/night/previous.jpg) · [New ending, spoiler for Bader](evidence/night/ending.jpg) · [Duel podium](evidence/night/podium.jpg)

The screenshots use Godot's Compatibility renderer. Run the Night Shift test with a display and `-- --night-photos` for staged UI captures. It fast-forwards the matches and uses an isolated save. The online capture uses two local accounts and omits background arena rendering. The video is one continuous, bot-free run at 24 fps starting under the souq with scripted inputs and a staged spawn. See [capture script](../tools/harbor_drive.gd). The music preview is a short arrangement of the synchronized layers and ending cue. Real hardware, active friend groups, and a native Kuwaiti review of the stories and music are still valuable next tests.
