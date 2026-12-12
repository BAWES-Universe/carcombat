# GPU checklist (issue #7) — run on the owner's Windows GPU

| Junkyard | Rust Canyon | Flare Field |
|---|---|---|
| ![Crane over the Crown](../assets/maps/junkyard_thumb.jpg) | ![Sandstone and the Spine](../assets/maps/canyon_thumb.jpg) | ![Refinery at dusk](../assets/maps/flare_field_thumb.jpg) |
| **Corniche** | **Desal Works** | **Furnace Bay** |
| ![Waterfront](../assets/maps/corniche_thumb.jpg) | ![Brine channel](../assets/maps/desal_thumb.jpg) | ![Night game](../assets/maps/furnace_thumb.jpg) |

Use the same display resolution and map when comparing presets. Set one in the
title settings or pass `-- --quality=performance`, `-- --quality=balanced` or
`-- --quality=cinematic`. A command-line override lasts for the process.

| Preset | All renderers | Additional Forward+ features |
|---|---|---|
| Performance | 95 m shadows, fewer plants, scrap details, rain and embers, no MSAA or glow | 80% width and height for 3D, including both split-screen views |
| Balanced (default) | 145 m shadows, 2× MSAA on the main view, glow, full scenery | SSAO |
| Cinematic | Same as Balanced | SSAO, SSIL, SSR, volumetric fog and distant depth of field on the chase camera |

Run Cinematic once with `-- --quality=cinematic --no-forward-extras` to isolate the
cost of the last column. `--no-post` bypasses the post stack. Software GL captures
show the Compatibility path. Use a physical GPU for frame times.

```bash
godot --path . --rendering-method gl_compatibility --fixed-fps 10 -s tools/art_pass.gd -- /tmp/arenas
godot --path . --fixed-fps 10 -s tools/art_pass.gd -- /tmp/fast junkyard canyon --quality=performance
godot --headless --fixed-fps 60 -s tools/visual_test.gd -- --quality=balanced
```

The camera pass writes one still per location and reports draws and primitives
for that camera. These are single-frame samples. Use the timed fight below for
performance comparisons. The headless test checks light direction, environment
settings, weather, barrier batching and cleanup after 15 simultaneous explosions.

| Effect | Where to look | Pass looks like | Fail looks like |
|---|---|---|---|
| SSAO | Container bases, under the car, tyre walls | Soft contact darkening where objects meet sand | Dark halos around the car against the sky, or none at all |
| SSIL | Shadowed container faces near the sunlit sand | Faint warm bounce on shadowed faces | Colour blotches that crawl when the camera moves |
| SSR | Car glass, chrome, wet-looking concrete pad edges | Subtle reflections that fade at screen edges | Hard-edged reflections popping in/out while driving |
| Volumetric fog | Floodlight beams, distance toward the dunes | Light desert haze, beams barely visible at dusk | Milky screen, dunes vanish, banding in the sky |
| DOF (far only) | Dunes / horizon while driving | Horizon slightly soft, arena fully sharp | Containers or enemy cars blurry within ~80 m |
| Glow | Head/tail lights, floodlight panels, sun | Small blooms on emissive parts only | Sky or sand blooming, whole frame hazy |
| Colour grade | Whole frame | Warm highlights, slightly cool shadows, sand not orange-saturated | Orange cast everywhere or crushed blacks |

Also check: **fps** with F1 dev panel open (record a number with and without
`--no-forward-extras`), and that brake lights brighten on S / SPACE.
Report: GPU model, resolution, fps both ways, and any row that failed with a screenshot.

## Automated pass — `tools/gpu_qa.gd`

One script produces the numbers and the frames, in either renderer, at any resolution. Run these on the
Windows box (Forward+ is the project default; the switch is only for the A/B):

```
godot.exe --path . -s tools/gpu_qa.gd -- --state=menu    --res=1920x1080 --tag=fp-menu
godot.exe --path . -s tools/gpu_qa.gd -- --state=fight   --res=1920x1080 --tag=fp-fight --seconds=60
godot.exe --path . -s tools/gpu_qa.gd -- --state=fight   --res=1920x1080 --tag=fp-fight-noextras --seconds=60 --no-forward-extras
godot.exe --path . -s tools/gpu_qa.gd -- --state=fight   --res=1920x1080 --tag=compat-fight --seconds=60 \
    --rendering-driver opengl3
godot.exe --path . -s tools/gpu_qa.gd -- --state=results --res=1920x1080 --tag=fp-results
```

The fight run also accepts `--write-movie qa.avi --fixed-fps 30` for a clip
(`ffmpeg -i qa.avi -c:v libx264 -pix_fmt yuv420p qa.mp4`).

Each run writes `qa/<tag>_{start,mid,explosion,end}.png` and one `qa/<tag>.json` line beginning
`QA_RESULT` with: `fps_avg`, `fps_1pct_low`, `fps_median`, `frame_ms_avg/p99/worst/best`,
`draw_calls_avg`, `primitives_avg/peak`, `process_ms_avg`, `physics_ms_avg`, `node_count_peak`,
`vram_mb`, `renderer`, `adapter`, `resolution`, `kills_seen`.

Report row per run: GPU + driver, resolution, renderer, fps_avg, fps_1pct_low, draws, frame_ms_p99.
`process_ms` under software rendering includes the rasteriser, so it is only meaningful on a GPU.
