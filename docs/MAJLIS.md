# Majlis · 0.14.0

Amal melts the broken tail lights the crew brings to her Al Rai workshop. When the glass starts glowing in her hand, listen for **شوفوا لمعتها** and get outside the rim. At Wafra, Saleh has a very different reason to want you off his crops.

[![Amal and the field](evidence/majlis/amal.jpg)](evidence/majlis/gallery.mp4)

**[Hear eight rivals in the gallery](evidence/majlis/gallery.mp4)** · **[Compare the same six seconds of combat](evidence/majlis/red-tide.mp4)**

## Meet the field

Open **32 Drivers** on the full game or demo title with **G / LB / L1**. Use arrows, WASD, the left stick, D-pad or the portrait grid. Press **Enter / A / Cross** to hear a call. Back returns to the same menu selection. A listen never spends Heat, changes your Garage pick or advances a save.

[![Six playable Garage drivers and 26 AI rivals](evidence/majlis/Majlis.jpg)](evidence/majlis/Majlis.jpg)

Compare the same grid on **[First Light for Steam](evidence/majlis/First-Light-Steam.jpg)** and **[First Light for desktop](evidence/majlis/First-Light-Desktop.jpg)**. The six original painted leads now travel with the 26 newly painted challengers in all editions. Each guest has one recorded signature call, a number, district, trade, livery, story and a piece of motion anchored to the portrait. Try the steam lifting from Ali's coffee, the ticks of Jassim's watch and the glint on Sara's lens. Reduced Motion leaves the illustrations still.

The six leads are selectable. Guests are AI invitations in the existing field. Their chassis, signature kits and seat assignments stay compatible with First Light. An 8 × 4 HUD texture with individual face crops handles a full lobby. Detailed gallery prints load on demand and only three recent guest prints stay in the cache.

## Give the hit a second beat

![The warning, aftermath and confirmed result in the old and new takes](evidence/majlis/red-tide.jpg)

First Light's Steam presentation is on the left, Majlis on the right. At Safat the same seeded fixture puts three rivals in range of Red Tide, two with low armor. Their brains are paused, positions and throttle are scripted and the score bus is muted. The rack, damage, callouts, camera, HUD and game mix run live. Both takes give 91 damage across three hits and two KOs. These are repeatable tests, not footage of an online match.

The warning still lasts 0.65 s. On a big hit the second camera movement and music follow the result. A local card stays for up to 4.4 s. Six different effects outlast the blast. There is no change to the physics clock. Try manual look or Reduced Motion to check camera priority. With Steam recording enabled, look in the timeline for a suggestion after a multi-hit or KO. No clip is saved or posted by the game. [Timings, Steam behavior and reproduction](MAJLIS-SIGNATURES.md).

![Split screen Whiteout with Bader casting on the second seat](evidence/majlis/split.jpg)

## On the way to the arena

![The first response after Garage confirmation](evidence/majlis/departure.jpg)

At the Garage the client requests the selected map's dynamic resources two at a time. Online, the map loads before the lobby opens. The online playlist starts reading after 220 ms on a venue and abandons unwanted resources when you switch. The online Garage preloads vehicle parts. Code joins do not prefetch an unknown destination. No preload creates a second match. The title transition displays the destination or connection screen on the first swap after the old scene exits, with no fixed delay.

Wafra and Jal now reuse 197 terrain tiles and four horizons built from the same samples as the colliders. Missing or stale height signatures fall back to generation. In one headless Godot 4.6.3 check the Wafra light mesh went from 36.6 ms to 9.6 ms, the full mesh from 43.1 to 6.8 ms. Jal measured 68.0 to 21.0 ms and 97.8 to 19.9 ms. These figures isolate mesh preparation.

### Match entry

Wafra, Godot 4.6.3, 640 × 360 Compatibility on shared Linux llvmpipe. These are elapsed times from the [individual runs](evidence/majlis/timings.csv). Each sample starts a fresh process. A readback includes the first rendered image copied to the CPU.

| Warm median | First Light | Majlis |
|---|---:|---:|
| Garage confirm to destination frame submission, Performance | No destination frame | 64 ms |
| Garage confirm to match scene ready, Performance | 647 ms | 615 ms |
| Garage confirm to first match readback, Performance | 1,430 ms | 1,250 ms |
| Direct orchard survey to first readback, Performance | 1,001 ms | 1,168 ms |
| Direct orchard survey to first readback, Balanced | 1,204 ms | 1,217 ms |

The final Garage sample (Garage-Pool in the CSV) runs the real menu, 24 Garage frames and 16 local drivers. Five trials per version used the same warmed cache, with order reversed on alternating pairs. The destination swap returned in 44–67 ms. First match readback ranged from 1,361–1,870 ms before and 1,077–1,331 ms after. All five pairs improved on this shared host. A swap return measures submission, not panel latency.

The initial loader (Garage in the CSV) measured 1,328 → 1,103 ms at median, with two slower pairs. Repeated Godot threaded load polling left zero-reference objects at shutdown. The final loader uses two independent worker jobs and joins both even if the process quits mid-read. The same 36 cycles between Safat and Wafra went from six leaked entries to zero. The Garage test exercises quitting with both reads outstanding.

Direct surveys bypass all menu prefetch. Across three warm pairs per preset this path showed a slower Performance median and little change on Balanced. Empty shader caches still cost seconds. Single orchard runs took 15.09 to 17.36 seconds on Performance and 19.67 to 12.63 seconds on Balanced. Driver compilation and software rasterization dominate the long tail. **Instant first play on modest PCs is still unproven.** Repeat on target Windows hardware after a driver install and on a second run.

### Out in the field

Same cameras and Balanced preset with First Light on the left. Between the wheel tracks at Wafra, follow the wet edge under the pivot. The beds keep more green between plants. On Balanced and Cinematic, 15 spray sources share a single additional draw. Performance keeps the planted strips and omits animated mist.

![Wafra pivot comparison](evidence/majlis/wafra_crop.jpg)

At Jal, look just above the short palm at the left of the cut. The pale rock now follows the canyon's strata and light. The boulder and its collision are still there.

![Jal canyon comparison](evidence/majlis/jal_canyon.jpg)

## Reproduce

Use Godot 4.6.3 from the checkout root. For comparison, run the same new garage and movie scripts by absolute path against an imported checkout of `4e52375`. Omit `--departure=/absolute/path.png` when timing. Its PNG encoding blocks the next frame.

```sh
godot --headless --import
godot --headless -s tools/cast_prints_test.gd
godot --headless --fixed-fps 60 -s tools/driver_gallery_test.gd
godot --headless --fixed-fps 60 -s tools/driver_radio_test.gd -- --audio-test
godot --headless --fixed-fps 60 -s tools/signature_show_test.gd
godot --headless --fixed-fps 60 -s tools/garage_test.gd
godot --headless -s tools/frontier_height_cache_test.gd
godot --disable-render-loop -s tools/field_cast_sheet.gd -- /tmp/field.png
godot --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/voices.avi -s tools/driver_gallery_reel.gd -- --drivers=amal,fahad,lulwa,saleh,mariam,hamad,wafa,yousif
godot --resolution 640x360 --fixed-fps 60 --disable-render-loop --rendering-method gl_compatibility --audio-driver Dummy -s tools/garage_entry.gd -- wafra --quality=performance --garage-frames=24
godot --resolution 640x360 --fixed-fps 60 --disable-render-loop --rendering-method gl_compatibility --audio-driver Dummy -s tools/frontier_photos.gd -- wafra /tmp/farm orchard crop --quality=balanced --frames=5
godot --resolution 640x360 --fixed-fps 60 --disable-render-loop --rendering-method gl_compatibility --audio-driver Dummy -s tools/frontier_photos.gd -- jal /tmp/ridge canyon --quality=balanced --frames=5
```

## Release boundary

No Maincloud publish, authentication rollout, schema update, data deletion, account relink or save migration. Update both clients for matching media. Driving measured 158.41 km/h and 1.85 s to 100 on both revisions.

Review the [radio sheet](MAJLIS-RADIO.md), [credits](../assets/CREDITS.md) and [Valve disclosure and review process](STEAM_RIGHTS.md) before public distribution. The local Steam App 480 build is for private testing. The publisher must verify the vendor terms and rights in effect when assets were generated. Have a Kuwaiti speaker check the performances and captions before release.

The developer tests use Linux, Mesa llvmpipe, simulated controller events and local test data. Real Windows GPUs, Deck, physical controllers, a signed-in Steam recording session, production Steam authentication and live Maincloud traffic remain release checks. The original First Light store footage needs to be recaptured for a Majlis store submission.
