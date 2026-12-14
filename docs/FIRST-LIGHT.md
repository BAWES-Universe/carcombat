# First Light · 0.13.0

> This report describes revision `4e52375`. [Majlis](MAJLIS.md) replaces the vector cast, radio policy and special presentation. Use the [current release instructions](STEAM_BUILD.md) and [media review](STEAM_RIGHTS.md) for new builds.

**Release decision** — prepare Coming Soon, hold paid access. An unsigned Windows build, local network rehearsal and software-rendered captures are useful for review. They cannot establish that a customer can install from Steam, play on their Deck and complete an online match on Maincloud.

[![First Light store and library art](evidence/first-light/capsules.jpg)](STEAM_ART.md)

## Start here

1. On Windows install Python 3.10+ and run `py -3 -B tools/release/steam.py --demo-preview`. Sign in to Steam and launch `build/steam/local-480-0.13.0-demo/content/Junkyard Heat.exe`. Use the adjacent 480 file only on a developer machine. For a full private build drop the preview switch. For a standalone field build without Steam use `py -3 -B tools/release/build.py --field --portable-only`. Extract the resulting archive before playing. [Build instructions](STEAM_BUILD.md).
2. Select First Drive at the title. Pick a driver. Use the prompted controls to drift for Heat, boost, aim, fire and release a signature. Skip at any time. Try a second controller at the sampler and take Heatball through a rematch. Check that Back always gets home and the two save roots stay separate.
3. Fight through Wafra or Jal Al-Zor. Learn the six warning sounds. Watch the impact count when two enemies are close. Try the same shot with reduced motion. The shoulder move, suspended fragments and late receipt give the hit more time on screen without slowing a target's escape. [Cast and camera](FIRST-LIGHT-CAST.md).
4. At the title, open Settings → Display + Support → Run Benchmark. Save a report on each real PC before and after a preset change. A saved report is local. Read it before sharing. [Graphics and stability](STEAM_SUPPORT.md).

![Title, demo, Garage and benchmark](evidence/first-light/onboard.jpg)

## What to review

Six playable leads, 26 invited AI rivals and six combat kits. The Steam field edition uses original vector portraits, synthesized cues and written lines. The conventional editor still includes the optional studio material. The guests add personality without forcing players to memorize 32 different effects.

![All invitations](evidence/first-light/cast.png)

[Store handoff](STEAM_STORE.md) · [English](../steam/store/english.txt) · [Arabic draft](../steam/store/arabic.txt) · [EA answers](../steam/store/early-access.txt) · [Playtest](../steam/store/playtest.txt)

![Jal Al-Zor at the closing eye](evidence/first-light/sky.jpg)

![Staged game captures, offline with field art](evidence/first-light/play.jpg)

Left is 340bfe2 and right is First Light. The first three pairs are Performance. The cliff is Balanced. These are GL Compatibility views on llvmpipe. They show irregular pivot irrigation, a drier grove and corrected cliff shading. The lighter path cut submitted triangles in the three views by 15–20% but increased draw calls. Four groups of roadside details load from reusable mesh resources. Neither change predicts wall time on a given PC.

![Matched Wafra and Jal views](evidence/first-light/world.jpg)

[Balanced Wafra gallery](evidence/first-light/crops.jpg)

### Performance preset measurements

The three views use Godot 4.6.3, GL Compatibility on a shared four-CPU llvmpipe host at 640 × 360. After a warm-up per build, rotate build order three times. Use the median of the three run medians for each view, with 13 forced draws and readbacks per run. The first Wafra readback includes loading the orchard and crops together.

| Time in ms, lower is better | Gulf Shift | High Tide | First Light |
|---|---:|---:|---:|
| Orchard frame | 136.5 | 127.9 | 127.4 |
| Crop frame | 85.2 | 91.9 | 79.6 |
| Canyon frame | 110.3 | 105.8 | 108.1 |
| Wafra first readback | 3,077 | 1,797 | 2,042 |
| Jal first readback | 3,298 | 2,367 | 2,333 |

The crop view improved most. The canyon took 2.3 ms longer than High Tide and Wafra's first readback took 245 ms longer. Run times varied substantially. These static views include synchronization and exclude bots, combat and network work. Use the [hardware checklist](GPU-CHECKLIST.md) before setting system requirements.

## Evidence and its limits

| Exercise | Observation | Remaining risk |
|---|---|---|
| Driving, Godot 4.6.3 fixed step | 158.41 km/h and 1.85 s to 100, handling suite clean | Real hardware input latency |
| [Local server checks](evidence/first-light/server.txt) | 100 Rust tests. Previous profile and open lobby survived an in-place 340bfe2 migration with `--delete-data=never` | Staging and production versions could differ |
| Four simultaneous rooms, 45 seconds Live | 8 SDK seats in one process plus 120 bots. 136 of 136 shot triggers replicated. 6,700 of 6,891 pose echoes observed. p95 echo 47 ms. Six transient tables empty after disconnect | Bot fills are cheaper than 128 human clients. This excludes WAN, Valve, combat reporting load and Maincloud costs |
| [Local identity rehearsal](evidence/first-light/accounts.txt) | Two verified seats, P2 host denial, server XP on fresh login and rejected credentials | Mock Valve responses and a locally trusted issuer key. No live ownership proof |
| Audio teardown | Six of six old exits with a busy 16-voice mixer held resources. Zero of 18 exits in that reproducer after draining it | Other exit paths and physical device changes still need soak testing |

### Real exports, simulated hardware

![Installed Windows field build running on Wine](evidence/first-light/windows.jpg)

A network-disabled Wine 10 prefix installed the standalone field edition, created Start Menu and desktop shortcuts and launched the game. All four payload files matched the portable ZIP by SHA-256. The picture above is the Windows EXE using llvmpipe in Wine with dummy audio. It cannot validate SmartScreen, Bluetooth, physical controllers, an actual GPU or the Steam overlay. The editor fell back to file paths for four SVG icons in the SpacetimeDB add-on during export. Neither game boot nor the release pack probe depended on their editor UIDs.

Both 480 configurations passed the native GodotSteam API probe with 53 methods and 15 callbacks. The real demo EXE opened its offline sampler under Wine with no Steam client. This caught a redundant disconnected banner over the offline badge. The sampler now omits that notice. No 480 binaries are for redistribution.

Two complete local 32-driver matches used a split-screen host plus an independent guest process. All 29 AI seats moved on both maps. Jal peers agreed on 213 first-minute shots, 27 bot signature casts and the podium. Wafra peers agreed on 244 first-minute shots, 20 casts and the podium. The same suite tested co-op, host recovery and a Diwaniya rematch. [Both peers' reports](evidence/first-light/server.txt).

## Go or hold

* **Coming Soon.** The publisher must finish onboarding, pay Valve and obtain the base App ID. Review the content survey, [media ledger and rights](STEAM_RIGHTS.md), especially contributor permissions and store AI artwork. Supply support contacts, privacy terms, legal name, tested specifications and supported languages. Submit the store page for review with time to revise it. Publish the approved page at least two weeks before launch. Treat USD 9.99 as an owner proposal. Use [Steam's current pricing tool](https://partner.steamgames.com/doc/store/pricing) to compare regional recommendations and review every territory, including the Kuwaiti dinar, before submitting. Do not publish provisional prices or dates in artwork.
* **Closed testing.** Enter each assigned ID once in [apps.json](../steam/apps.json). Create and validate depots and packages. Deploy the [verifier](STEAM_ACCOUNT.md) with protected keys. Publish the WASM with deletion disabled. Keep the existing portable service separate from locked Steam databases. Test two licensed accounts, another machine, a revoked license, P2, cold invites, expiry, offline startup, Cloud conflicts and a complete 32-seat match before widening invitations. Never ship Spacewar.
* **Playtest.** Invite in waves. Measure join failures, reconnects, server tick debt, room turnover, reports, cost per player-hour and memory on the real endpoint. Follow the [capacity and containment plan](STEAM_PUBLIC.md). Private-room farming, client movement and hit claims still require caution. Keep competitive rewards off. Set support, deletion and moderation procedures before accepting strangers.
* **Next Fest.** If selected, keep the full game unreleased through the event. Test the separate offline demo from the green Play button, including controller navigation and its base-game store link. Publish the reviewed demo in time for the event. A Playtest doesn't qualify as a demo.
* **Paid Early Access.** Require a clean install, update, recovery and an extended match soak on physical Windows PCs and Deck through Proton. Test integrated and discrete graphics, 800p, 1080p, 1440p, hotplug, two pads, suspended play and resume. Capture the benchmark, verify readability and run the Steam overlay with a real friend. Fix reproducible crashes, save loss and auth failures before charging players. Confirm the proposed EA duration, roadmap and support policy. Only the publisher can sign the distribution agreement, configure prices and packages, request review and press Release.
