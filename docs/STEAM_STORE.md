# Junkyard Heat on Steam

Use the [English pitch](../steam/store/english.txt), [Arabic marketing draft](../steam/store/arabic.txt), [Playtest notice](../steam/store/playtest.txt) and [Early Access answers](../steam/store/early-access.txt) as review copy. Confirm the schedule, feature list, wipes, support channels and scope. Get a Kuwaiti copy edit before using Arabic text. No Arabic interface is implied. Do not promise Deck status, specific PC performance or a particular number of simultaneous human players on the basis of bot testing.

## Majlis gameplay capture

The First Light examples below show the previous cast. Recapture the takes with Majlis before store submission. Check the updated portraits, callouts and HUD against the exact depot and include the illustrations and voices in the [AI disclosure and rights review](STEAM_RIGHTS.md).

Open on the chase camera and let the player see what happens when the shot lands. Steam samples six one-second segments of the first visible [trailer](https://partner.steamgames.com/doc/store/trailer) for its microtrailer. Keep the opening and middle readable with audio off. The score uses the game's original stems and the effects are from the takes. Keep the title art at the end.

Use the native 1920 × 1080 gameplay JPEGs in the screenshot slots. Never use the generated capsule illustrations, tracking angle, menu captures or comparison grids there. The staged offline takes set up cars, inventory and inputs. The game handles physics and effects. Split-screen prompts use simulated input. These takes cannot establish network or real-time performance. Check the complete frame against the Steam release candidate and replace any take that misrepresents it.

### Recreate the takes

Use a working tree imported by Godot 4.6.3 on a graphical desktop. These Bash commands assume `godot` points to that binary. Run from the repo root, with the game closed, in a clean test profile. Never use `--headless` to render.

```bash
set -e
out="$HOME/Junkyard-Heat-takes"
mkdir -p "$out"
godot --headless --path . --import
for beat in runway market ramp frontier ridge kickoff clash; do
  godot --path . --resolution 1920x1080 --fixed-fps 60 --disable-render-loop \
    -s tools/steam_capture.gd -- --beat="$beat" --out="$out"
done
godot --path . --resolution 1920x1080 --fixed-fps 60 --disable-render-loop \
  -s tools/steam_capture.gd -- --beat=runway --track --at=2.43 --out="$out"
godot --path . --fixed-fps 60 --write-movie "$out/runway.avi" \
  -s tools/steam_capture.gd -- --beat=runway --track --movie
```

The capture tool uses the shipped illustrations, voices and captions by default. It mutes the score for editing and leaves career progression off. Use `--no-radio` for a take without dialogue or captions. A clean or tracking shot hides the HUD and captions but keeps speech enabled unless muted. Names include the cue time in milliseconds. Set `--at=1.72` after the separator to pick a different instant between 0.1 and 5 seconds. Use `--clean` for a HUD-free take or `--track` for the runway camera. Remove `--disable-render-loop` to keep temporal effects running when preparing finals. Check lighting and timing on the target renderer. Re-record after testing the [release build](STEAM_BUILD.md) on Steam. The review images use the OpenGL compatibility renderer and JPEG compression.

Pair `--movie` with `--write-movie` for roughly five seconds per take. Repeat with each beat, omitting `--track` for the normal view and choosing a different output filename. Godot Movie Maker records the project viewport, currently 1280×720, independently of the still window size. For native 1080p masters record the 1920×1080 window with OBS Studio at 60 fps on a capable PC, without `--write-movie`, `--fixed-fps` or `--disable-render-loop`, keeping `--movie` for the timed run. Trim startup and shutdown frames. Deliver a 16:9 H.264 MP4, 30 or 60 fps, 5 Mbps or higher with stereo AAC at 48 kHz. Confirm sync and check the trailer muted.

### Rebuild the 30-second trailer

![Frames from the actual trailer](evidence/first-light/edit.jpg)

The Sky Array chase starts 380 seconds into a four-car offline match with storm exposure advanced to the same instant. The signature fixture supplies charge before the real activation. The camera track and generated title frame belong in the trailer only. Capture with the same project and a clean profile. The exported movie does not contain Steam or player data.

```bash
# Set out as above and place the output of tools/first_light_art.gd under $art.
art="$HOME/Junkyard-Heat-art"
capture() {
  local name=$1 script=$2
  shift 2
  godot --path . --windowed --resolution 1280x720 --rendering-method gl_compatibility \
    --disable-vsync --fixed-fps 30 --write-movie "$out/$name.avi" -s "tools/$script.gd" -- "$@" --quality=performance
}
for name in ramp runway kickoff frontier ridge; do
  capture "$name" steam_capture --beat="$name" --movie --end=3.7
done
capture souq steam_capture --beat=market --movie --end=2.65
capture runwaytrack steam_capture --beat=runway --track --movie --end=3.1
capture wing wing_reel --field
for name in jump bounty; do capture "$name" kuwait_clip "$name" --field; done
capture hero signature_reel "$out/sig" hero --field
capture policeenemy signature_reel "$out/sig" police --field enemy
capture toxicsplit signature_reel "$out/sig" toxic --field split
python3 -B tools/release/store_cut.py "$out" "$art" "$out/trailer.mp4"
```

The legacy reel switch `--field` keeps the trailer timing and mutes the score. It uses the same cast as gameplay. The Python script uses FFmpeg and ffprobe. It combines the final 16 bars of the game's score with the original effects from the takes. Use a new output filename on a recut. Preview all cuts in motion, check the levels, then pick a 1920 × 1080 poster frame directly from the trailer. The first cut was produced at native 720p and the poster frame was scaled to 1080p. The separate store screenshots are native 1080p.

## What the Steamworks partner must do

1. [Onboard](https://partner.steamgames.com/steamdirect?l=english) the correct legal entity. Sign, verify identity, provide bank and tax details privately, and pay the [Steam Direct fee](https://partner.steamgames.com/doc/gettingstarted/appfee) of USD 100 for the product. The fee is non-refundable. Valve credits it back in a payout after USD 1,000 in adjusted gross revenue. Allow time for verification. Allow at least 30 days after the fee in your plan and at least two weeks of public Coming Soon visibility. Check the dates on your Steamworks dashboard.
2. Claim the game's own App ID. Follow the [build and depot guide](STEAM_BUILD.md). Create linked Playtest and demo apps, set each app's depots, Windows launch executable, permissions and packages. Keep Spacewar 480 local to development. Give the uploader only its required permissions and store credentials outside Git. Configure platform features under your own IDs and publish those settings. Request [Steam keys](https://partner.steamgames.com/doc/features/keys) only if you need private access beyond the dev team or tester signups. Use keys for the correct app and never sell beta access.
3. Complete the store checklist, pricing where applicable, support contact, privacy information, content survey including AI use and violence, tested languages, controller questionnaire and supported systems. Check the current cast and all art and audio rights. Submit the [Coming Soon page](https://partner.steamgames.com/doc/store/coming_soon) at least seven business days before the desired publication. Publish after approval.
4. Submit the [free Playtest](https://partner.steamgames.com/doc/features/playtest) for review. Set it playable and open limited signups on the main page. Follow the [public server checks](STEAM_PUBLIC.md). Start with a small cohort and expand only after checking disconnects, queue health, abuse reports and Maincloud spend. Optional Playtest Friend Invites grant access to eligible friends of 30+ days. In-game invites only connect people who already have access. Set a cap, announce testing windows and explain what carries over.
5. For [Next Fest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest), keep the full game unreleased through the event, including Early Access. A game participates once. Register the base game with its public page. Link the separate [demo](https://partner.steamgames.com/doc/store/application/demos) under Special Settings, submit both its page and build, and release it before kickoff. Pause Playtest activity to concentrate players in the demo. Test the offline sampler, two-controller rematches and the link back to the parent store page.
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

Use [store templates](https://partner.steamgames.com/doc/store/assets/standard) and [library templates](https://partner.steamgames.com/doc/store/assets/libraryassets). Base capsules should use only the art and game branding. Check the title at 120×45. Keep the red car and Kuwait Towers recognizable at thumbnail size. Finish the artwork separately from the game screenshots.

| Asset | Pixels |
| --- | --- |
| Store header, small, main, vertical | 920×430, 462×174, 1232×706, 748×896 |
| Library capsule, header | 600×900, 920×430 |
| Library hero | 3840×1240, text-free with focal subject centered |
| Library logo | Transparent PNG, 1280 wide or 720 tall |
| Screenshots | At least five actual gameplay frames at 1920×1080 or higher, 16:9, no added copy or borders |

Review suitability per image. Mark four as suitable for all ages only if four genuinely qualify under Valve's guidance on violence and other content.
