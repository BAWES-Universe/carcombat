# Junkyard Heat on Steam

**Draft short description**

> Drift through Kuwait’s night markets to build Heat. Spend it on a burst of speed or a rocket down Safat’s runway. Fight a friend in split-screen, outrun the storm in Wafra or take the wheel for a match of Heatball.

Check the exact modes, region availability and supported devices against the public build before publishing. Use PvP and local multiplayer tags only where supported. A lobby test with developers cannot establish server capacity, PC minimum specs or Steam Deck compatibility.

## The first 22 seconds

Open on a playable camera. Let the car audio carry the cut so it still reads with sound off. The store [trailer](https://partner.steamgames.com/doc/store/trailer) should lead with gameplay. Steam samples six one-second segments of the first visible trailer for a microtrailer. Keep the middle full of action.

| Edit | In-game take | What viewers learn |
| --- | --- | --- |
| 0–3 s | [Safat](evidence/steam-store/runway.jpg), start on the burst and cut on impact | The reticle, rack and napalm tell you what you can do. |
| 3–6 s | [Souq](evidence/steam-store/market.jpg), punch the boost as the skyline clears the roof | Spend Heat on speed. |
| 6–9 s | [Junkyard](evidence/steam-store/ramp.jpg), hold the take over the lip | Collect, jump, land. |
| 9–12 s | [Wafra](evidence/steam-store/frontier.jpg), keep the survivor count and storm clock visible | Dust Crown has a different pace. |
| 12–15 s | [Furnace](evidence/steam-store/kickoff.jpg), cut on the ball touch | Heatball changes the objective. |
| 15–18 s | [Couch Clash](evidence/steam-store/clash.jpg), cut between the two perspectives in one frame | Two local players share the same world. |
| 18–22 s | [Safat tracking pass](evidence/steam-store/track.jpg), hold through the fire and cut to the game logo | Finish on the signature car. |

[![Souq rooftop boost above Kuwait at night](evidence/steam-store/market.jpg)](evidence/steam-store/market.jpg)

The six HUD frames are candidate screenshots. The moving tracking angle is a trailer insert only. All takes use offline play with staged starts, control inputs and inventory. They show the real game simulation, with bots where applicable. The tool feeds P2 scripted inputs with gamepad prompts so Couch Clash can be captured without physical controllers. They establish no networking or frame rate claims. Recapture on the release candidate, check the whole frame at native size and replace any shot that differs from what customers get. For an online beat, record two real Steam clients in an accepted party on the release candidate with consenting testers. Check names, codes and notifications before using that footage.

### Recreate the takes

Use a working tree imported by Godot 4.6.3 on a graphical desktop. These Bash commands assume `godot` points to that binary. Run from the repo root, with the game closed, in a clean test profile. Never use `--headless` to render.

```bash
set -e
out="$HOME/Junkyard-Heat-takes"
mkdir -p "$out"
godot --headless --path . --import
for beat in runway market ramp frontier kickoff clash; do
  godot --path . --resolution 1920x1080 --fixed-fps 60 --disable-render-loop \
    -s tools/steam_capture.gd -- --beat="$beat" --out="$out"
done
godot --path . --resolution 1920x1080 --fixed-fps 60 --disable-render-loop \
  -s tools/steam_capture.gd -- --beat=runway --track --at=2.43 --out="$out"
godot --path . --fixed-fps 60 --write-movie "$out/runway.avi" \
  -s tools/steam_capture.gd -- --beat=runway --track --movie
```

The capture tool loads the cleared helmet art and disables cast recordings and captions for the session. It leaves the career off. See [content and rights](STEAM_RIGHTS.md). Names include the cue time in milliseconds. Set `--at=1.72` after the separator to pick a different instant between 0.1 and 5 seconds. Use `--clean` for a HUD-free take or `--track` for the runway camera. Remove `--disable-render-loop` to keep temporal effects running when preparing finals. Check lighting and timing on the target renderer. Re-record after testing the [release build](STEAM_BUILD.md) on Steam. The review images use the OpenGL compatibility renderer and JPEG compression.

Pair `--movie` with `--write-movie` for roughly five seconds per take. Repeat with each beat, omitting `--track` for the normal view and choosing a different output filename. Godot Movie Maker records the project viewport, currently 1280×720, independently of the still window size. For native 1080p masters record the 1920×1080 window with OBS Studio at 60 fps on a capable PC, without `--write-movie`, `--fixed-fps` or `--disable-render-loop`, keeping `--movie` for the timed run. Trim startup and shutdown frames. Deliver a 16:9 H.264 MP4, 30 or 60 fps, 5 Mbps or higher with stereo AAC at 48 kHz. Confirm sync and check the trailer muted.

## What the Steamworks partner must do

1. [Onboard](https://partner.steamgames.com/steamdirect?l=english) the correct legal entity. Sign, verify identity, provide bank and tax details privately, and pay the [Steam Direct fee](https://partner.steamgames.com/doc/gettingstarted/appfee) of USD 100 for the product. The fee is non-refundable. Valve credits it back in a payout after USD 1,000 in adjusted gross revenue. Allow time for verification. For first titles Valve currently lists 21 days between payment and release and at least two weeks of public Coming Soon visibility. Check the dates on your Steamworks dashboard.
2. Claim the game's own App ID. Follow the [build and depot guide](STEAM_BUILD.md). Create linked Playtest and demo apps, set each app's depots, Windows launch executable, permissions and packages. Keep Spacewar 480 local to development. Give the uploader only its required permissions and store credentials outside Git. Configure platform features under your own IDs and publish those settings. Request [Steam keys](https://partner.steamgames.com/doc/features/keys) only if you need private access beyond the dev team or tester signups. Use keys for the correct app and never sell beta access.
3. Complete the store checklist, pricing where applicable, support contact, privacy information, content survey including AI use and violence, tested languages, controller questionnaire and supported systems. Check the current cast and all art and audio rights. Submit the [Coming Soon page](https://partner.steamgames.com/doc/store/coming_soon) at least seven business days before the desired publication. Publish after approval.
4. Submit the [free Playtest](https://partner.steamgames.com/doc/features/playtest) for review. Set it playable and open limited signups on the main page. Follow the [public server checks](STEAM_PUBLIC.md). Start with a small cohort and expand only after checking disconnects, queue health, abuse reports and Maincloud spend. Optional Playtest Friend Invites grant access to eligible friends of 30+ days. In-game invites only connect people who already have access. Set a cap, announce testing windows and explain what carries over.
5. For [Next Fest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest), keep the full game unreleased through the event, including Early Access. A game participates once. Register the base game with its public page. Link the separate [demo](https://partner.steamgames.com/doc/store/application/demos) under Special Settings, submit both its page and build, and release it before kickoff. Pause Playtest activity to concentrate players in the demo. Check account access, party joining and rematches on the demo itself.
6. For [Early Access](https://partner.steamgames.com/doc/store/earlyaccess), answer Valve's questionnaire about purpose, expected duration, differences at full release, current features, pricing and community involvement. Explain reset risks and limitations. Sell the current game without guarantees about future additions. Update external key pages with required Early Access branding and information. Get the revised page reviewed if adding Early Access later.
7. Before [build review](https://partner.steamgames.com/doc/store/review_process), match the package depots for developers and customers. Install cleanly from Steam and launch with its green Play button for at least five minutes within the prior seven days. Exercise the published default branch on two accounts, with Steam offline and on an actual Deck. Give Valve any special reviewer steps. After approval, the authorized partner must [release the app](https://partner.steamgames.com/doc/store/releasing) and verify the live customer download.

### Next Fest planning dates

Valve lists [February 2027 as cancelled](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest/feb_2027). For [June 2027](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest/june_2027) confirm these dates in Steamworks before scheduling.

| Deadline, Pacific daylight time | Action |
| --- | --- |
| April 25, 11:59 pm | Register before the deadline. This is April 26 at 9:59 am in Kuwait. |
| May 3 | Have the trailer ready for possible Valve selection. |
| May 10 | Submit the demo page and build if joining the June 3 press preview. |
| May 24 | Submit all required review items for the festival. |
| June 14–21, 10 am to 10 am | Festival runs from 8 pm to 8 pm in Kuwait. Keep the demo live. |

### Art handoff

Use [store templates](https://partner.steamgames.com/doc/store/assets/standard) and [library templates](https://partner.steamgames.com/doc/store/assets/libraryassets). Base capsules should use only the art and game branding. Check the title at 120×45. Keep the red car and runway silhouette recognizable at thumbnail size. Finish the artwork separately from the game screenshots.

| Asset | Pixels |
| --- | --- |
| Store header, small, main, vertical | 920×430, 462×174, 1232×706, 748×896 |
| Library capsule, header | 600×900, 920×430 |
| Library hero | 3840×1240, text-free with focal subject centered |
| Library logo | Transparent PNG, 1280 wide or 720 tall |
| Screenshots | At least five actual gameplay frames at 1920×1080 or higher, 16:9, no added copy or borders |

Review suitability per image. Mark four as suitable for all ages only if four genuinely qualify under Valve's guidance on violence and other content.
