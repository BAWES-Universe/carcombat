# Signature highlights

Ghalia calls Red Tide, the field goes up and the chase camera rises above the wrecks. A second shoulder move, a short musical answer and a portrait with the result reward a knockout or a hit on two or more rivals. The visible count comes from the same combat events as the match. A double knockout is enough to earn a featured clip suggestion on Steam.

## Read the moment

* The fixed rim, directional alert and 0.65 s fuse are still the offensive warning. Aim to get outside the rim before the fuse expires. Heat and repair activate immediately.
* Once released, the crest and airborne streaks are aftermath. Only the original hit applies damage. The car, physics clock, steering, getaway window, network updates and bots keep running as usual.
* Near a cast, one shared mesh draws 18 trailing strands in one added draw per view. Performance allows two active casts with this extra detail, other presets four. Budgeting this layer cannot suppress a warning. The extra strands only appear inside 60 m at release.

| Kit | Aftermath | Lifetime after release |
| --- | --- | --- |
| Red Tide | Hot metal arcs above the wave and rains back down | 3.12 s |
| Whiteout | Blue forks split as they climb | 2.48 s |
| Sirocco | Three winds unwind in the rising dust | 3.00 s |
| Black Rain | Oil curls back into the spent field | 2.64 s |
| Drydock | Hot metal spits from the repaired seams | 1.78 s |
| Ghost Run | Two intertwined trails peel off the rear fenders | 2.00 s |

The camera pullback can last up to 2.88 s after impact for a highlight. Free look, rear view, lock camera and map focus take precedence. Split screen keeps the movement in the caster's seat. Reduced Motion skips the camera move, reflected light, portrait punch and airborne strands. Warnings and results remain readable.

The local card folds at 2.1 s and clears at 4.4 s from the call. Each victim gets only their own damage receipt. A kill needs a matching source and special in the round's kill log since the call. Repeated victim events do not multiply hits. A down without a kill stays a hit. Imminent threats always outrank the card.

At 0.66 s after a successful release, listen for the one-bar answer on SFX. It pairs plucked and bowed strings with hand percussion and claps, using the game's existing synthesized instruments at 128 BPM. One instance serves both seats to avoid doubling the accent. Regenerate the original CC0 cue with `python3 tools/audio/signature_encore.py` using NumPy and SciPy.

## Find a highlight on Steam

In the connected full Steam build, use Steam Settings → Game Recording to enable recording. Start recording if using manual capture. Land a signature KO or hit multiple opponents, then open Steam's recording timeline and look for the kit name. Use Steam's clip editor to choose the cut and share it.

Junkyard Heat only proposes [timeline events](https://partner.steamgames.com/doc/api/ISteamTimeline#AddRangeTimelineEvent). The player controls recording and sharing through Steam. Each eligible local cast submits a completed range with a kit title, result, [built-in icon](https://partner.steamgames.com/doc/features/timeline#icons) and priority. Double KOs and higher get Featured priority. Other highlights get Standard priority. Steam decides which suggestions to surface. Metadata excludes account IDs, rooms, player names and story details. Takes over nine seconds of wall time, such as a long menu pause, are skipped. Portable, editor, demo and disconnected builds have no timeline dependency.

## Verify

Run after a Godot 4.6.3 import.

```sh
godot --headless --path . --fixed-fps 60 -s tools/signature_show_test.gd
godot --path . --fixed-fps 30 --resolution 1280x720 --write-movie /tmp/red.avi \
  -s tools/signature_reel.gd -- /tmp/red hero encore --field
godot --path . --fixed-fps 30 --disable-render-loop \
  -s tools/signature_reel.gd -- /tmp/amal hero encore --field enemy --guest=amal stills
godot --path . --fixed-fps 30 --disable-render-loop \
  -s tools/signature_reel.gd -- /tmp/cold police encore --field split enemy stills
```

The optional guest take dresses the AI rival in her race colours and uses her own voice, portrait and kit. It requires an AI caller and the corresponding kit. For example, choose `police` with `--guest=mariam` for Whiteout.

The comparison uses the same script on both revisions. For First Light, copy just `tools/signature_reel.gd` into a separate checkout at `4e52375`. Use `--field` for each build's Steam artwork with score muted. Trim the first four frames of startup and keep the next 180 at 30 fps. The Safat encounter places three stationary rivals, sets two to 27 and 30 HP, grants charge via a simulated hit on frame 4, fires through the usual rack on frame 20 and drives away on frame 84. No scripted damage follows the staged start. This is a repeatable encounter, not a traffic or AI benchmark.

On Linux with OpenGL compatibility and llvmpipe, Red Tide scored two KOs and 91 total damage on three rivals. The split fixture showed Player 2's Whiteout and an 8 HP loss for Player 1. The headless checks cover ordering, deduplication, warnings, focus cancellation, reduced motion and marker payloads with a stub. The seven-argument method and priority values 2 and 3 were also checked through Godot's ClassDB against the pinned GodotSteam 4.24 Linux extension. A live signed-in Steam client is still needed to validate overlay placement, player recording settings and clip exports.
