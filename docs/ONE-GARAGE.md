# One Garage

Pick a face, spin their car, choose a finish and lock in. Every playlist uses the same roster and Garage. The top bar shows the event and venue. The ratings reflect the rules of that event. A signature marked **Off** is part of the driver's story and unavailable in that match.

![Hessa's story and Sandstorm on the turntable before a solo match at Jal Al-Zor](evidence/garage/solo.jpg)

## Two drivers on one screen

![Ghalia in Pearl and Bader in Night choosing independently before a local co-op match](evidence/garage/coop.jpg)

Add P2 with **P / Options / Xbox Menu** in Play. One pad belongs to P2 when P1 uses keyboard and mouse. With two pads, each driver has their own controls. Both can pick the same car, wear different finishes and turn the car independently. Check the team trim and HUD in a match. Each seat remembers its own confirmed driver and paint on this profile.

| Action | Keyboard and mouse | DualSense | Xbox |
|---|---|---|---|
| Choose | A/D, arrows, 1–6, click or wheel | D-pad or left stick | D-pad or left stick |
| Rotate | Drag across the car | Right stick | Right stick |
| Cycle unlocked paint | V or click Finish | Triangle | Y |
| Start or toggle Ready | Enter or click | Cross | A |
| Unlock or go back | Esc or right click | Circle | B |
| Show lobby | Tab or click Lobby | R1 | RB |
| Copy invite | C or click the room code | Square | X |
| Steam Friends when connected | F | Options | Menu |

Ready locks your local pick. Press it again or Back to keep browsing while the other seat chooses. To earn Pearl, reach rank 2. To earn Night for a driver, win their Night Shift home duel. Choose a different driver in the story Garage to change your home duel or resume that driver's own Final Call progress.

| [Co-op vs Bots](evidence/garage/crew.jpg) | [Heatball Co-op](evidence/garage/coop_pitch.jpg) | [965 Rush](evidence/garage/rush.jpg) |
|---|---|---|
| ![Two local picks in combat](evidence/garage/crew.jpg) | ![Two local picks on the pitch](evidence/garage/coop_pitch.jpg) | ![Rashed at the start of a time trial](evidence/garage/rush.jpg) |

## Share a room

![Two seats on the hosting PC, one guest and 29 AI drivers on Jal Al-Zor](evidence/garage/jal.jpg)

Give your friend the code to paste into **Join by Code**. The code identifies a public room. Keep one player unready until everyone joins. Change driver or finish at any time in the lobby. A change clears just that seat's Ready. If you press Ready while cycling, the Garage waits for the server to confirm the final pick. During a live round cars are locked, including for late joiners. Choose again in the next lobby.

Check the strip for teammates and other players or open **Lobby** to see the entire field, including AI, pair numbers and check marks. Only the local cars need 3D turntables. The 32-seat panel uses portrait badges and pauses the turntables.

| [Dust Crown on Wafra](evidence/garage/wafra.jpg) | [All 16 pairs in Dust Duos on Jal](evidence/garage/duos-field.jpg) |
|---|---|
| ![Single-seat online Garage](evidence/garage/wafra.jpg) | ![Dust Duos roll call](evidence/garage/duos-field.jpg) |

## Shortcuts from a fresh title

| Host Dust Crown on Wafra | Host Dust Duos on Jal Al-Zor | Browse twelve arenas |
|---|---|---|
| Enter → C → Enter | Enter → Y → Enter | M |
| Cross → R3 → Cross | Cross → Triangle → Cross | L3 |
| A → RS click → A | A → Y → A | LS click |
| Play → Dust Crown shortcut → Host Room | Play → Dust Duos shortcut → Host Room | Click the arena card |

Both shortcuts preview a full online field before you host. These three inputs request a room. Connecting, choosing a driver and readying up happen after that. For either storm on the other big map, use **M / left stick click** on the preview and move one tile sideways. The area recommendations describe suitable groups. The preview shows actual field size. Offline and online capacities differ.

| [Arena grid](evidence/garage/maps.jpg) | [Play before P2 joins](evidence/garage/visible.jpg) | [Duos preview](evidence/garage/duos.jpg) |
|---|---|---|
| ![Size and group recommendations](evidence/garage/maps.jpg) | ![Visible Heatball choices](evidence/garage/visible.jpg) | ![Full Jal field](evidence/garage/duos.jpg) |

See the [Play guide](PLAY.md) for hosting, matchmaking and the complete playlist list.

## Updating and verifying

**Owner deployment** — Publish the corresponding server module once to `junkyard-heat` with `--delete-data=never`, then distribute the matching clients together. The Windows server bundle has a **Publish Maincloud.cmd** helper. See [server instructions](../server/README.md). No schema change, save reset or client binding regeneration is needed. An older server rejects new looks. Older clients can misrepresent them.

**Balance** — Online combat reuses the existing three chassis. Ghalia and Hessa use Balanced, Mishal and Noor use Speed, Rashed and Bader use Armor. Finishes are cosmetic. The game checks local unlocks, and the server validates the driver and finish combination and enforces the chassis. Unlocks are local progression, with no server ownership ledger. Heatball always uses equal tuning. Offline split screen, drills and 965 Rush retain stock driving. The Garage does not add signatures to modes without them.

**Roster** — Append one driver and car record to `CarRoster.CARS` in [car_roster.gd](../scripts/ui/car_roster.gd). Keep existing entries in order for saves and pilot indices. Provide its art, model and any bespoke story, voice and ability content separately. The rails, lobby cards and wire identifiers are derived from that roster. Run `godot --headless --path . -s server/tools/export_roster.gd` and commit the generated Rust list. CI checks it against the source roster.

**Repeat the tests** — Use Godot 4.6.3. Run `bash tools/ci_local.sh` with GODOT set to its path. For the network run, start a disposable SpacetimeDB on loopback and publish this branch there as `carcombat`. Run `GODOT=godot PORT=3000 bash tools/garage_online_smoke.sh` for the nine cases. Each launches two independent Godot processes with isolated profiles. Split hosts add a separate authenticated seat. The script checks the replicated selections, ready transitions, changes after Ready, in-match visuals, class and rejection of invalid or late changes. For a capture, append `jal --shot=/tmp/jal.png` and run under a display. The screenshots above use scripted inputs on the portable asset set. Steam's release content policy still governs portraits and audio.
