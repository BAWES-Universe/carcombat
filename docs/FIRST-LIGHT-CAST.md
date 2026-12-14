# Dust Crown's invitational

> This report describes revision `4e52375`. [Majlis](MAJLIS.md) replaces the vector cast, radio policy and special presentation. Use the [current release instructions](STEAM_BUILD.md) and [media review](STEAM_RIGHTS.md) for new builds.

The Steam field has six playable Garage drivers and 26 additional AI rivals. A human chooses from the six, and each human takes a seat out of the AI pool. For example, a full two-human race on Wafra has 30 AI entrants. The identity pool has 32 members. Multiple friends can still choose the same Garage driver.

## Meet the field

The portraits, their palette and the material of each jacket come from original vector drawings in `tools/branding/challengers.py`. Run it with Python 3 and Inkscape 1.4 to regenerate the PNGs. The six replacement portraits live in `assets/field_cast` and the guest prints live in `assets/challengers`. The Steam staging step substitutes the six prints at the regular driver paths. See the credits and Steam rights inventory before changing approved files.

Amal works in glass in Al Rai. Watch the red hot shards come off her car as she fires Red Tide. Lulwa, a boatbuilder from Failaka, patches up her ride with Drydock. Listen for the warning that identifies the kit, then read the driver's own call on the transmission. The guests have new written lines. There is no new speech recording. Steam's field build uses the warning tones, captions and impact sounds.

Each guest has a home district, day job, call, number, paint and stripe treatment in `scripts/game/challengers.gd`. The crew looks different in the lobby, arena, kill feed, signature cards, podium and Diwaniya standings. Team and pair markings still indicate allies. Offline Dust Crown rotates guests with the room seed, retaining the original five story opponents in Night Shift. The six kits keep their health and speed multipliers, signatures and AI tuning.

Online, slot numbers come from the synthetic identity and never from a display name or a sorted row index. The six regulars keep their original assignments. Slots 7–32 select invitations in sheet order. A pilot ID is a presentation key, never a Garage or wire token. HUDs and standings on older clients will still use the former numbered aliases. No profile migration, additional subscription, schema or server publish is required for this part.

## Cast and response

* The normal 0.65 s offensive tell stays anchored on the launch point. Evade markings outrank the player's own card. Shield and Heat casts remain instant.
* During a local windup, the lens comes down to the car's shoulder. A distinct release shot plays per kit, with up to 1.63 s of camera motion. Split-screen applies 56% of the displacement and angle in the relevant seat. Rear view, free look, target camera, map focus and kill cam all take priority.
* The nearby front and fragments kick for 130 ms, hang for 330 ms in slow motion, then run out over the next 1.36 s. Only visual effects use this clock. The moving crest is the aftermath. The fixed rim and fuse are the warning. Input, combat, shield windows, simulation and network updates keep their usual time.
* The 3.25 s local card changes to a compact receipt at 1.75 s. Accepted damage is counted once per affected rival. Victims see only their own loss. A whiff generates no damage number. Reduced motion skips lens moves, bank, glints, particle scatter and suspension while retaining warnings and results.

## Verification

From a Godot 4.6.3 editor checkout after resource import, run the following.

```sh
godot --headless --path . --fixed-fps 60 -s tools/signature_show_test.gd
godot --headless --path . --fixed-fps 60 -s tools/rivals_ui_test.gd
godot --headless --path . --fixed-fps 60 -s tools/royale_test.gd
godot --headless --path . --fixed-fps 60 -s tools/audio_test.gd -- --audio-test
```

The Jal and Wafra online smoke uses two production SDK processes. Look for matching `INVITATIONS` lines on both sides alongside the separate shot, route and kit fingerprints. The cast digest covers the slot, registered face, displayed name, racing number and original kit for each AI.

Run these on a graphics-capable host. The first exports the complete cast sheet. The second stages a real charged special against a stationary opponent and takes stills. Swap `hero` for `police`, `desert`, `toxic`, `scrap` or `raider`. Add `enemy` to see a threat, or `split` to see both drivers.

```sh
godot --path . --disable-render-loop -s tools/field_cast_sheet.gd -- /tmp/grid.png
godot --path . --fixed-fps 24 --disable-render-loop -s tools/signature_reel.gd -- /tmp/call hero stills --field
```

The fixture places cars, grants charge via a staged hit and fires through the normal rack. Frame 33 shows the windup. Frames 40–48 show the suspension. Frame 73 shows the result. This is a capture aid and does not simulate matchmaking or traffic.
