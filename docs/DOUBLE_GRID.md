# Double Grid

## One PC, two frontiers

Open **Play → Offline**. Join with the button printed on the second pad. If you only have one controller, P1 takes keyboard and mouse. With two controllers each seat keeps its own inputs, prompts, haptics and Garage choice. Automatic prompts can see through some Steam Input translations. If the OS only exposes a virtual pad, set each player's button family in Settings.

Choose **Dust Crown** for two rivals and 30 bots. **Dust Duos** puts you on one squad against 15 bot pairs. Both run entirely on the PC, on Wafra Frontier and Jal Al-Zor. There is one simulation, two views and a seven-minute storm. Last survivor or last team ends it early. The world resets on rematch. The online match still belongs to SpacetimeDB.

- A Duos partner disabled in combat has 20 seconds. Pull up within 10 m on the same level with a clear line, slow below 18 km/h and hold the position for three seconds. Stay in the eye. The storm can finish a stranded car.
- After a KO, cycle with D-pad left and right or the keyboard arrow keys. The rival camera binding (right stick click by default) toggles the high angle. Free look and rear glance stay on your own seat.
- Bounty, 965 Rush and the three-stop Final Call are available to two drivers. Play all six home fights in Night Shift Co-op. P1 chooses the chapter and P2 brings backup. A team win shows the story while keeping solo progression separate. Driver Duel remains head-to-head.

## Capture and retest

Use a clean game profile and the Godot 4.6.3 import for each checkout. These tools allow genuine captures of a running match without writing video files to Git. The [recording workflow](../.github/workflows/couch-review.yml) uploads short-lived Actions artifacts. It can be repeated manually on an appropriate checkout. The older build has no offline split Crown so the matched elimination is staged in Clash. The camera fixture extends the test respawn window, knocks out P2 and switches between the same cars. Only the old build needs a direct call into its spectator switch.

```sh
godot --headless --import
godot --headless --fixed-fps 60 -s tools/local_crown_test.gd
godot --headless --fixed-fps 60 -s tools/broadcast_test.gd
godot --headless --fixed-fps 60 -s tools/frontier_routes_test.gd
godot --disable-render-loop --fixed-fps 60 --resolution 960x540 -s tools/couch_capture.gd -- --out=/tmp/crown --quality=performance
ffmpeg -framerate 8 -i /tmp/crown/%05d.jpg -pix_fmt yuv420p /tmp/crown.mp4
```

The time lapse uses two synthetic device IDs, a DualSense profile and an Xbox 360 profile. Steering, triggers and spectator switches go through Godot input events. One picture per simulated second, eight per playback second. The full simulation runs at 60 ticks/s. Use an empty output directory for each run. The scripted driving is a test fixture. Confirm the actual labels, hotplug, rumble and controls with physical devices before release.

## Hardware checklist

Use the same Godot version and user settings on both builds. Match the renderer to the shipped preset. With a single 32-car simulation and both seats on autopilot, run each map at 1280×720 and the target desktop resolution. Change the renderer to vulkan and the rendering method to forward_plus for the high preset. Run with no other active games. Record driver, power profile and hardware. Check frame pacing in an actual exported build too. Readback stalls the pipeline and cannot establish real player FPS.

```sh
godot --fixed-fps 60 --disable-render-loop --rendering-method gl_compatibility --resolution 1280x720 -s tools/split_frame_probe.gd -- --map=wafra --quality=performance --frames=120 --advance=1260
godot --fixed-fps 60 --disable-render-loop --rendering-method gl_compatibility --resolution 1280x720 -s tools/split_frame_probe.gd -- --map=jal --quality=performance --frames=120 --advance=1260
```

Repeat with --headless for simulation alone. For first-frame testing, use tools/garage_entry.gd and tools/frontier_photos.gd separately. The second bypasses the Garage, grid and menu prefetch. Restart between runs, record driver cache state and retain individual samples. Check a close fight and two separated cameras, both drivers spectating, independent pause/menu return, two hotplugged controllers, one pad plus keyboard, alternate Wafra and Jal, and restart from results.

## Content and deployment

- Rebuild the route packs after terrain or cover changes with `godot --headless --fixed-fps 60 -s tools/frontier_routes_test.gd -- --bake`. A mismatched survey falls back to computing routes locally. The six scan hulls retain their extreme vertices. Regeneration uses SciPy's ConvexHull offline. No new runtime library is needed.
- Portraits retain the previous 768 px import source pixels in lossless WebP and use a high quality GPU import. Revalidate the updated media hashes with the publisher before a Steam build.
- The client features require no network services. A later publish of server/carcombat with `--delete-data=never` is needed only for the corrected Wafra AI navigation. No table, reducer interface, Steam service or live database change is part of this review.
