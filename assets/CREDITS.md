# Asset credits

These credits cover the listed works. CC0 dedications apply only to rights held by the
contributors making them. They grant no rights in trademarks, identities, voice models or
other third-party material. See [Steam editions and disclosure](../docs/STEAM_RIGHTS.md).

## Junkyard Heat website

- The [web edition](../website) uses this project's own six Garage vehicles, arena geometry, gameplay captures, driver stories and painted portraits. The six leads and 26 Majlis guests retain the credits and AI disclosures below. Their web versions are resized WebPs.
- Godot 4.6.3 rendered the actual `CarVisual` meshes and the 12 `MapRegistry` environments. The six opening posters combine those renders with staged lighting, colour grading, headlamp bloom, shadows and a tyre spray element created with OpenAI image generation. The Corniche photograph uses the project's sunset sky and the cars use the Rogland panorama for reflections. The posters and social card are promotional composites. Gameplay images are marked in-game.
- The site lettering, winged skull, grit texture, spark animation, dialogue layout and website compositions are original. The project dedicates its rights in the new art to [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) to the extent permitted. Generated art can be non-exclusive. The Windows, Apple and GitHub marks identify platforms and services and belong to their respective owners.
- **+965** is a 30-second promotional edit of the project's in-engine shots and match footage from First Light, Majlis and Listen to Her. Some shots use slow motion. Its poster is a frame from that film. Its score and the optional site audio reuse original CC0 Redline / +965 music and synthesized game effects, including the boost cue. No third-party music samples or voice recordings are distributed on the site. Production tools include FFmpeg, x264, sharp, FontTools, NumPy and SciPy.
- [Barlow and Barlow Condensed](https://github.com/jpt/barlow) by the Barlow Project Authors and [Cairo](https://github.com/Gue3bara/Cairo) by the Cairo Project Authors are web subsets sourced from [Google Fonts](https://github.com/google/fonts). Both use SIL Open Font License 1.1. See the bundled [Barlow](../website/fonts/barlow-OFL.txt) and [Cairo](../website/fonts/cairo-OFL.txt) licenses.

## Gulf Shift

- Original [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) synthesis in `assets/audio` includes the updated engine, surface, collision, boost, weather, weapon and signature takes, `signature_ready`, `burn_taken`, `burn_dealt` and both frontier wind loops. No recordings were added. See the [audio tools and listening test](../tools/audio/README.md). The generators use Python, NumPy and SciPy (BSD), FFmpeg and libvorbis.
- Original CC0 game art includes the revised botanical atlas, instanced tree and irrigation meshes, lighter terrain material, flight wakes, burn receipts and unlock panel. The two compressed height fields are generated from the original procedural terrain. The new relief and sky grade reuse the credited textures and panoramas below. The HUD uses the existing game fonts and driver art under their respective terms.

## Living Frontiers

All imported scans and terrain photographs below are from [Poly Haven](https://polyhaven.com/license), under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). These are source materials for fictional geography. No real-world maps or satellite imagery of Kuwait were used.

| Source | Contributors | In game |
|---|---|---|
| [Namaqualand Boulder 02](https://polyhaven.com/a/namaqualand_boulder_02) | Greg Zaal, Rico Cilliers | Rock geometry |
| [Namaqualand Boulder 03](https://polyhaven.com/a/namaqualand_boulder_03) | Dario Barresi, Jenelle van Heerden | Rock geometry |
| [Namaqualand Boulder 04](https://polyhaven.com/a/namaqualand_boulder_04) | Jenelle van Heerden | Rock geometry |
| [Namaqualand Boulder 06](https://polyhaven.com/a/namaqualand_boulder_06) | Greg Zaal, Jenelle van Heerden | Rock geometry |
| [Namaqualand Cliff 01](https://polyhaven.com/a/namaqualand_cliff_01) | Jenelle van Heerden, Rico Cilliers | Outcrop geometry |
| [Namaqualand Cliff 02](https://polyhaven.com/a/namaqualand_cliff_02) | Dario Barresi, Rico Cilliers | Outcrop geometry |
| [Cliff Side](https://polyhaven.com/a/cliff_side) | James Ray Cock, Dario Barresi, Jenelle van Heerden | Diffuse and OpenGL normal |
| [Rock Face 03](https://polyhaven.com/a/rock_face_03) | Dario Barresi, Rico Cilliers | Diffuse |
| [Aerial Sand](https://polyhaven.com/a/aerial_sand) | Rob Tuytel | Diffuse |
| [Dry Ground 01](https://polyhaven.com/a/dry_ground_01) | Rob Tuytel | Diffuse |
| [Dry Ground Rocks](https://polyhaven.com/a/dry_ground_rocks) | Rob Tuytel | Diffuse and OpenGL normal |
| [Asphalt 04](https://polyhaven.com/a/asphalt_04) | Sergej Majboroda, Jenelle van Heerden | Diffuse |

- The [Blender preparation script](../tools/blender/frontier_rocks.py) normalizes and simplifies the scans and derives the low-poly collision hulls. Source downloads are the 1K versions. Assets in `frontier/` are local, with no services or plug-ins required at runtime.
- Original art created for the project under CC0 1.0 includes the [botanical atlas](../tools/branding/frontier_flora.py), trees and ground cover, [Wafra irrigation and hay cutting survey](../tools/branding/frontier_pivot.py), [light and mineral maps](../tools/branding/frontier_light.py), [fissured stone relief](../tools/branding/frontier_shale.py), offshore and desert profiles, woven camp motifs inspired by Al Sadu, falcons, dhow frames, farm machinery and oil installations. The project’s existing sky panoramas and surface textures retain their credits below.
- Free creation and capture tools include Godot 4.6.3 (MIT), Blender (GPL), Python, NumPy and SciPy (BSD), Pillow (HPND), Mesa llvmpipe, Xvfb, ImageMagick, FFmpeg and x264. The map previews and [field guide](../docs/LIVING-FRONTIERS.md) show the game’s own scenes. Existing game assets retain their respective licenses.

## Play menu

- The four stills in `assets/play/` use the project's own cars, paint, arenas and effects. [The capture script](../tools/play_art.gd) stages them in Godot 4.6.3. The original compositions are released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Underlying assets retain their licenses below.
- The [menu captures](../docs/PLAY.md) use the game running on Mesa llvmpipe under Xvfb. Research references informed the interaction design. No third-party game artwork was imported.

## Steam artwork

- `tools/steam_badges.gd` contains original geometric achievement icon artwork for Junkyard Heat, released under CC0 1.0. Godot rasterizes the artwork locally with no external fonts or images.
- The project captures in `docs/evidence/steam-store` use the game's own scenes in Godot 4.6.3 with Mesa llvmpipe, Xvfb and FFmpeg. Existing artwork, music and typefaces retain their credits below.

## Online rivals

- Original server navigation and blast visibility data under `server/carcombat/src/nav/` comes from the project's own Godot map collision and hazard nodes. Rebuild it with the [survey scripts](../docs/ONLINE-RIVALS.md#reproduce-the-checks). No external maps, models or datasets are used.
- [Multiplayer evidence](../docs/evidence/rivals/ui.md) uses Godot 4.6.3, Xvfb and Mesa llvmpipe. The game reuses the existing six portraits, voices, liveries, music, sound effects and fonts under their existing terms. No additional media or services are required.

## The Six · 0.12.0

- The keepsake meshes, motion, atlas shapes, typography layouts and marker artwork (including `assets/ui/navigation.svg`) are original work for Junkyard Heat. The visual assets are CC0 1.0. Godot 4.6.3 (MIT) rasterizes local map geometry and authored survey features with its SVG loader. There are no tile providers, map downloads or asset packs.
- Audio preparation used FFmpeg with libvorbis (BSD). Godot Movie Maker, Xvfb and Mesa llvmpipe produced the project captures in `docs/evidence/six`. FFmpeg and x264 (GPL) encoded the demonstration clips. Artwork, music and typefaces retain their existing credits.

### Studio cast

- The six transparent illustrations under `assets/drivers/` were created with OpenAI image generation from the project's fictional Kuwaiti drivers, race numbers and objects. No reference photos, real driver likenesses, brand art or other game assets were supplied.
- The 30 prerecorded Arabic lines under `assets/audio/drivers/` used ElevenLabs on the owner's reported commercial plan. See the [script and voice library credits](../docs/THE-SIX.md#recording-sheet). The project did not clone a voice. Playback is local.
- ElevenLabs voice library profile names by driver are Ghalia (Reem), Mishal (Jassim Almathkour), Rashed (احمد النعيمي), Hessa (Maryam Essa), Bader (ابو صقر) and Noor (Nouf). These are catalog credits. No endorsement is implied.
- The original [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) dedications for these finished outputs extend only to rights the project can dedicate. A paid plan alone does not establish unrestricted downstream reuse. Check the applicable [OpenAI terms](https://openai.com/policies/terms-of-use/), [ElevenLabs terms](https://elevenlabs.io/terms-of-use) and [commercial use guidance](https://help.elevenlabs.io/hc/en-us/articles/13313564601361-Can-I-publish-the-content-I-generate-on-the-platform).

## Night Shift 0.11.0

The team made the following artwork, geometry, music and sounds for Junkyard Heat and dedicates them to the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The dedication covers those assets only. No external recordings, typefaces, textures, character art or vehicle meshes were added.

| Asset | Origin and reproduction |
|---|---|
| Six driver scenes, `assets/night/*.webp` | Original vector compositions with procedural paper grain. Run `python3 tools/branding/night_prints.py`. Uses Inkscape (GPL), NumPy (BSD-3-Clause), Pillow (HPND) and libwebp (BSD). |
| Six Night finishes, `assets/livery/*.png` | Original hand-plotted racing numerals, lettering and motifs. Ghalia carries Sadu diamonds, Mishal a courier zigzag, Rashed a quay anchor, Hessa a hawk, Bader the towers and Noor a molecular lattice. Run `python3 tools/branding/wraps.py` with Inkscape (GPL). The shader applies the finish to existing body panels. |
| Lights of the Boom, `assets/audio/boom_{lights,pulse,home}.ogg` | Original synthesized composition with two synchronized 60 s parts and a 9.375 s coda. [Sound design, references and render steps](../tools/audio/README.md#lights-of-the-boom). |
| `assets/audio/cabin_{hero,raider,scrap,desert,police,toxic}.wav` | Six original synthesized signature sounds. Both score and effects use `tools/audio/night_shift_score.py` with Python (PSF), NumPy and SciPy (BSD), FFmpeg and libvorbis (BSD). |
| Kuwait Towers, sailing boom, Pearl Run and fireworks | Original stylized Godot geometry, route markers and shader in `scripts/world/corniche_*`, using the existing coastal palette. Architectural reference for the silhouettes and mosaic colors comes from [Kuwait's UNESCO submission](https://whc.unesco.org/en/tentativelists/5933/) and [Kuwait Towers](https://en.wikipedia.org/wiki/Kuwait_Towers). |

The screenshots and clip under `docs/evidence/night/` come from the game using Godot 4.6.3, Mesa and FFmpeg. The score preview combines the new stems. These files stay out of the game export. Existing fonts, driver portraits and underlying artwork retain the notices below.

## Poly Haven (CC0 — https://polyhaven.com/license)

| Asset | Type | Used for |
|---|---|---|
| [`wasteland_clouds_puresky`](https://polyhaven.com/a/wasteland_clouds_puresky) by Sergej Majboroda and Jarod Guest | 2k HDRI | Junkyard sky and reflections |
| [`industrial_sunset_02_puresky`](https://polyhaven.com/a/industrial_sunset_02_puresky) by Sergej Majboroda and Jarod Guest | 2k HDRI | Corniche and Flare Field sky and reflections |
| [`kloofendal_overcast_puresky`](https://polyhaven.com/a/kloofendal_overcast_puresky) by Greg Zaal | 2k HDRI | Desal sky and reflections |
| [`kloofendal_48d_partly_cloudy_puresky`](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) by Greg Zaal and Jarod Guest | 2k HDRI | Canyon sky and reflections |
| `sunset_puresky` (2k HDR) | HDRI | Sky + image-based lighting |
| `rogland_sunset` (2k HDR) | HDRI | Alternative sky (unused) |
| `rusty_corrugated_iron` (2k) | PBR | Shipping containers, wrecks, car body |
| `chipped_concrete` (2k) | PBR | Jersey barriers |
| `coast_sand_01` (2k) | PBR | Desert ground |
| `old_tyre` (1k glTF) | Model | Tyre stacks |
| `barrel_03` (1k glTF) | Model | Oil drums |
| `wooden_crate_01` (1k glTF) | Model | Junkyard clutter |
| `metal_jerrycan` (1k glTF) | Model | Junkyard clutter |
| `portable_generator` (1k glTF) | Model | Junkyard clutter |
| `rusted_wheel_rim_01` (1k glTF) | Model | Junkyard clutter |

## Kenney (CC0 — https://kenney.nl/assets/kenney-fonts)

| Asset | Type | Used for |
|---|---|---|
| `Kenney Future.ttf`, `Kenney Future Narrow.ttf` (Kenney Fonts) | Font | Legacy HUD and arena signage |

## Google Fonts (SIL Open Font License 1.1 — licences in `assets/fonts/`)

| Asset | Type | Used for |
|---|---|---|
| `Black Ops One` (Copyright 2022 The Black-Ops Project Authors) | Font | Wordmark and branding. See `BLACK_OPS_ONE_OFL.txt`. |

UI icons (weapons, pickups, emblems, stat glyphs) are drawn procedurally in `scripts/ui/hud_icons.gd`; no icon files are imported.

## Project-generated artwork and audio

Every file below is produced by a script in this repo — rerun the script to regenerate it.

| Asset | Generator | Notes |
|---|---|---|
| `assets/models/car_hero/car_hero_body.glb`, `car_hero_wheel.glb` | `tools/blender/build_hero_car.py` (Blender 4.2, headless) | Hero combat car, ~7.6k + 4×888 tris; materials re-skinned at runtime by `scripts/vehicle/car_visual.gd` |
| `assets/audio/*.wav`, `assets/audio/music_{loop,pursuit}.ogg` | [Audio notes](../tools/audio/README.md), `tools/audio/{gen_audio,dust_crown_score}.py` | Original CC0 synthesis including engine, tyres, combat, rain, thunder and the two layers of *After the Ferry*. No recordings. |
| `assets/models/car_hero/car_{raider,scrap,desert,police,toxic}_body.glb` | `tools/blender/{build_hero_car,crown_bodykits}.py` with Blender 4.3 | Five original CC0 body kits on the same chassis. |
| `assets/fonts/Safat{Text,Display}.ttf` | `python3 tools/branding/safat_type.py` with Shapely 2 and fontTools | Original CC0 typefaces drawn from scratch on a 12-unit grid. No source fonts. |
| Legacy helmet portraits through 0.11.0 and previous Steam prototype (`tools/release/content_audit_helmets/`, commit `8f00854`) | `tools/branding/drivers.py` and Inkscape | Original CC0 vector illustrations of the six drivers. |
| Safat Airfield and its thumbnail | `scripts/world/safat_{airfield,freighter}.gd`, `scripts/shaders/safat_runway.gdshader`, `tools/map_shots.gd` | Fictional airport, marks and freighter built in Godot using original geometry and project materials. |
| Weather, sand wall, puddles and shield | `scripts/shaders/` | Original procedural effects using generated noise and existing concrete. |
| `assets/audio/heatball_{tick,kickoff,goal}.wav` | `python3 tools/audio/gen_heatball.py` | Original CC0 synthesis from oscillators and seeded noise. No recorded samples. |
| Furnace Bay, pitch, water, sky, ball and salvage nut | `scripts/world/furnace_bay.gd`, `scripts/shaders/{pitch,harbour,bay_sky}.gdshader`, `scripts/heatball/ball.gd`, `scripts/game/salvage.gd` | Original procedural geometry, lighting and materials. Pitch uses the existing concrete textures above. |
| `assets/maps/heatball.jpg`, `assets/maps/furnace_thumb.jpg` | `tools/heatball_shots.gd --fixed-fps 10 -- --poster` and `tools/map_shots.gd -- --map=furnace --thumb` | Godot renders using the project's cars, arena, fonts and materials. The screenshots in `docs/evidence/` use the same assets. |
| Ribbed containers, jersey barriers, ramp wedges | `scripts/world/arena_mesh.gd` (runtime) | Procedural ArrayMeshes, textured with the Poly Haven PBR sets above |
| Fence, floodlights, centre pad, sand drifts, sign, hazard stripes, chain-link texture | `scripts/world/arena_dressing.gd`, `scripts/world/junkyard.gd` (runtime) | Visual only, no collision |
| Arena districts, refinery, cranes, rock strata, plant life and animated spectators | `scripts/world/{salvage_yard,canyon_geology,flare_refinery,oilworks,coastal_kit,corniche_district,desal_refinery,furnace_bay}.gd` | Original procedural geometry and instanced detail. Reuses the textures and fonts credited above. |
| Sun and weather, ground, glass, fabric, steel, water, lava-coloured flare plumes and pickup beacons | `scripts/world/{gulf_light,airborne}.gd` and `scripts/shaders/` | Original shaders using the skies, sand and concrete credited above. |
| Fleet markings, combustion, debris and wreck shells | `scripts/vehicle/car_visual.gd`, `scripts/fx/`, `scripts/shaders/{car_paint,combustion,charred}.gdshader` | Original procedural effects on the existing project car. |
| Cockpit instruments, menus, vehicle stage and podium | `scripts/ui/` and `scripts/heatball/scoreboard.gd` | Original vector art and scene geometry, existing project fonts and vehicles. |
| Updated arena thumbnails | `tools/art_pass.gd` | In-engine renders of all six locations. |

## Code dependencies

| Path | Source | License |
|---|---|---|
| Game runtime | [Godot Engine](https://godotengine.org/license/) | MIT. Engine and third-party notices are included in packaged `NOTICES.txt`. |
| Steam builds only | [GodotSteam](https://codeberg.org/godotsteam/godotsteam), GP Garcia, Chris Ridenour and contributors | MIT. Full license in Steam `NOTICES.txt`. The separate Steamworks redistributable is subject to Valve's terms. |
| `addons/SpacetimeDB/` | [plaught-armor/Godot-SpacetimeDB-SDK](https://github.com/plaught-armor/Godot-SpacetimeDB-SDK) v3.0.0, unmodified copy of `godot-client/addons/SpacetimeDB` (plugin not enabled; only its runtime classes are used) | MIT (`addons/SpacetimeDB/LICENSE`) |
| `spacetime_bindings/` | Generated by that SDK's `cli.gd` from `server/carcombat` (do not edit; regenerate) | project |

### Kuwait districts and 965 Rush

- Original procedural assets in this repository include the port gantries,
  vessels, rooftop stores, night market, wind towers, camps, flyover, layered
  terrain, fabric and flag shaders, illustrated Arabic signs, Pearl Passage,
  bridge kits, gates, replay shader, HUD and playlist art.
- These districts reuse the project's credited CC0 skies, concrete and sand
  maps, existing type and generated car model. No external packs or third-party
  game content were added.
- The three new map thumbnails and images in `docs/evidence/kuwait/` are
  captures of these game scenes. See `tools/art_pass.gd` and `tools/kuwait_clip.gd`.
- `assets/audio/lock_{acquire,on}.wav` are original CC0 synthesis (targeting lock cues, `python3 tools/audio/gen_lock_audio.py`). No recorded samples.

## Windows artwork and controller prompts

The Junkyard Heat car emblem, boot screen, installer artwork and procedural
controller marks are original project artwork. The contributors release these
new graphics under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
The wordmark uses the existing Black Ops One typeface under the SIL Open Font
License. See `tools/branding` for the sources and `fonts/BLACK_OPS_ONE_OFL.txt`
for the font license.

## Afterburn combat pass

The new graphics, meshes, HUD icons and synthesized sounds for this pass are
original project work, released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
The existing Safat fonts and previously credited car and arena materials are reused.

- Weapon rack, readiness symbols, Heat feedback and Safat Flight School UI are
  drawn in Godot. Regenerate `assets/ui/rack.png` with `tools/bake_rack.gd`.
  The repeated lozenges on the pad and signature effects draw
  on Al Sadu weaving in Kuwait. No textile image or game artwork was sampled.
- Flight trails, ignition plumes, speed streaks, rocket wakes, freeze crystals,
  hoarfrost, fire, shockwaves, shrapnel and cinder beds use procedural geometry
  and Godot shaders in `scripts/fx` and `scripts/shaders`.
- All new combat, boost and pickup samples were synthesized from scratch with
  Python, NumPy and SciPy. See `tools/audio/README.md` for regeneration details.
- Tools used for capture and presentation include Godot 4.6.3 (MIT), Mesa
  (MIT), Xvfb (X.Org), FFmpeg (LGPL/GPL) and x264 (GPL). No audio or artwork
  from the reference games is included.

## Long Road · Wafra Frontier

Original project graphics for this update are released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

- The Wafra terrain, palms, saltbush, glasshouses, water towers, bridges, road markings, flags, الوفرة lettering, buildings and props are original procedural work. See `scripts/world/wafra_*.gd`, `scripts/maps/wafra_map.gd` and the matching land and vegetation shaders. `assets/maps/wafra_thumb.jpg` is a Godot render. The map is fictional and uses no third-party survey, satellite or street data.
- The Wafra district chart, radar, rolling start and pickup labels are drawn in Godot. Regenerate the enamel supply badges in `assets/ui/supplies.png` with `godot --rendering-method gl_compatibility -s tools/bake_supplies.gd` using the project's own icons. The graphics reuse the credited fonts and materials above. The deployment cue reuses the original Heatball audio.
- The comparison images and movies are captured from the project with Godot Movie Maker, Xvfb and Mesa, then encoded with FFmpeg and x264. No external game assets, footage, music or map imagery were imported.

## Jal Al-Zor

- The escarpment, outcrops, highway markings, flyovers, dishes, turbines, district architecture and landscape shaders are original procedural artwork, released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). See `scripts/maps/jal_map.gd`, `scripts/world/jal_*.gd` and `scripts/shaders/jal_*.gdshader`. This fictional course uses no geographic survey or satellite imagery.
- The scene reuses the project's Corniche towers, Wafra vegetation and street furniture, Mutla rock material and Kuwaiti lettering. The sand, concrete, Kloofendal partly cloudy HDRI and display font are credited above.
- `assets/maps/jal_thumb.jpg` is a Godot 4.6.3 render of Sabiya Span from [the location capture script](../tools/jal_shots.gd), captured with Xvfb and Mesa llvmpipe and resized to 640 × 360 with [ImageMagick](https://imagemagick.org/script/license.php).

## Control Room

- The belt, focus marks, weapon glyphs, wheel arrows and control diagrams are original Godot drawing code, released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The fonts, badge sheet, vehicle art and synthesized selector sounds are existing project assets credited above.
- The comparison images and clips in `docs/evidence/controls` are project renders using Godot 4.6.3 (MIT), Xvfb and Mesa llvmpipe (permissive licenses). FFmpeg and x264 (GPL) encoded the clips. The [control references](../docs/CONTROLS.md) informed interaction design only. No third-party game graphics, sounds or footage were imported.

## Projectile visibility

- The dart meshes, flight trails, tracer and pickup shaders are original procedural work released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). They reuse the project's cloud texture and pickup artwork.
- The comparison in `docs/evidence/flight` uses in-game renders from Godot 4.6.3 with Mesa llvmpipe and Xvfb, the project's Safat Display font and FFmpeg with x264 for encoding.

## Fire and tracers

- The animated fireball, falling droplets, fuel pool, car flames, tracer, muzzle flare and impact sparks are original procedural artwork, released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). They reuse the project's turbulence texture.
- The three `mg_shot` and three `bullet_hit` takes, `ground_hit`, `napalm_launch`, `napalm`, `napalm_air` and `napalm_ground` WAV files are original [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) syntheses. The generators in `tools/audio/gen_audio.py` and `tools/audio/gen_pickup_audio.py` use NumPy and SciPy (BSD). No sampled recordings are included in these cues.
- The comparisons in `docs/evidence/pyro` use Godot 4.6.3 (MIT), Mesa llvmpipe and Xvfb (permissive licenses), the project's Safat Display typeface and FFmpeg with x264 (GPL). The audio comes directly from the two game builds.

## Original machine-gun streak

- The short tracer and white-yellow flare restore the project's original procedural artwork from `1ba1852`. The batched impact sparks and shared flash shader are original work released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The gun and impact sounds are the existing Fire and Tracers cues.
- The comparison in `docs/evidence/short-streak` uses two in-game recordings from Godot 4.6.3 (MIT), Mesa llvmpipe and Xvfb, Safat Display for the labels, and FFmpeg with x264 (GPL) for encoding. The real-time section uses the restored build's audio.

## Steam store illustrations

- The original skyline, racing effects and composition in `tools/steam_capsules.gd` are CC0 1.0. Godot 4.6.3 renders the existing Inferno car, coachwork and credited materials with Black Ops One (SIL OFL 1.1). See [Steam art](../docs/STEAM_ART.md) for the source and sizes. ImageMagick assembles the review sheet.

## One Garage

Original menu graphics drawn in Godot with the existing in-game cars, portraits, fonts and radio assets credited above. No new third-party game assets. Review images in `docs/evidence/garage` are captures of Junkyard Heat rendered with Godot 4.6.3, Mesa and Xvfb. JPEG conversion uses Godot or ImageMagick.

## High Tide

- The four original 605 ms warnings in `audio/tell_*.wav` are CC0 1.0. Rebuild them with [gen_pickup_audio.py](../tools/audio/gen_pickup_audio.py) and NumPy. The mixes use the game's existing radio performances and captions, with attribution in [The Six](../docs/THE-SIX.md). The [Steam rights policy](../docs/STEAM_RIGHTS.md) still applies to voices and portraits.
- Original CC0 1.0 artwork includes the pulse fields, cast graphics, woven charge seal, new date-palm bark and lucerne in [frontier_flora.py](../tools/branding/frontier_flora.py) and sedimentary relief in [frontier_shale.py](../tools/branding/frontier_shale.py). The generators use Python, Pillow and NumPy. These contributions are covered by the [CC0 dedication](https://creativecommons.org/publicdomain/zero/1.0/).
- The demonstrations use the existing game, fonts and audio. Capture and encoding use Godot 4.6.3, Mesa, Xvfb, FFmpeg and x264. No material from the reference games is included.


## First Light

- The original 32 vector portraits are archived at revision `4e52375` (CC0 1.0, Python, SVG and Inkscape). The Majlis portraits below replace them.
- The three store-only backgrounds in [steam/art](../steam/art/) were made with OpenAI image generation from Junkyard Heat's own Godot capsule illustration and subsequent original output. The wordmark is drawn separately with Black Ops One (OFL). The project dedicates its interest in these compositions to CC0 1.0 to the extent it can do so. AI output may be non-exclusive. They stay out of the player depot and are disclosed in [the store notes](../docs/STEAM_STORE.md).
- Capture and encoding use Godot 4.6.3, Mesa, Xvfb and FFmpeg with x264 (GPL). The trailer uses the project's synthesized sounds and music. No extra music or voice license is needed for that cut.

### First Light environments

- The original Wafra pivot texture, `assets/frontier/wafra_pivot.png`, is generated under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) with Python, NumPy, SciPy and Pillow. Its [generator](../tools/branding/frontier_pivot.py) uses no source images.
- The four `assets/frontier/roadside_*.res` meshes are geometry baked from this project's CC0 trail designs for the farm, pump, dhow and camp. Rebuild with Godot 4.6.3 using `--headless -s tools/frontier_stops_test.gd -- --bake`. The existing texture and sky credits still apply.

## Majlis · 0.14.0

- **Painted field.** The 26 transparent prints in `assets/challengers/` were generated for these fictional drivers with OpenAI image generation. We used the project's own portrait of Ghalia for visual direction. No outside character art, reference photos or actor likenesses were supplied. The six Studio cast originals above remain unchanged. The 32-driver HUD sheet in `assets/branding/grid_faces.png` is a derivative of these same portraits, assembled by Godot 4.6.3 with [grid_faces.gd](../tools/branding/grid_faces.gd). The project dedicates its interest in these illustrations under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) to the extent it can do so. Generated output may be non-exclusive.
- **Guest radio.** The 26 additional Arabic `*_skill.ogg` files are prerecorded ElevenLabs Voice Library speech generated on the publisher's reported commercial plan. [Performers, scripts and processing](../docs/MAJLIS-RADIO.md). The project did not clone voices. This credit grants no separate rights to a voice or the vendor's models. See [Steam content and rights](../docs/STEAM_RIGHTS.md) for release review and the AI disclosure covering both editions.
- **Music and motion.** The [encore cue](../tools/audio/signature_encore.py) uses original NumPy and SciPy synthesis of plucked strings, bowed strings, claps and mirwās-inspired percussion. No recorded samples. The cue, signature graphics, gallery graphics and portrait animation artwork are original project work under CC0 1.0.
- **Frontiers.** The updated Wafra pivot uses the original CC0 generator above. The four compressed terrain meshes in `assets/frontier/` are generated from the project's own CC0 surfaces using Godot 4.6.3 and `--headless -s tools/frontier_height_cache_test.gd -- --bake`. The new irrigation graphics and shale treatment are CC0 1.0. No external environment assets were added.
- **Demonstrations.** Godot 4.6.3, Mesa llvmpipe, Xvfb and FFmpeg with x264. The clips contain the same art and audio as the game.

### Portrait compression

- The 32 WebP sources under `assets/drivers/` and `assets/challengers/` preserve the lossless 768 × 768 top level of the original Godot 4.6.3 imports. The source PNGs and the unmodified HUD atlas are available at `593a365`. The underlying illustrations, credits, [AI disclosure and publisher review](../docs/STEAM_RIGHTS.md) carry forward.
- Godot 4.6.3 (MIT) and libwebp (BSD) encode the game textures at 0.96 quality with mipmaps. The comparison report uses Pillow (HPND), NumPy and SciPy (BSD) to inspect the old and new payloads.

## Double Grid

- The Wafra and Jal AStar route packs in `assets/frontier/*_routes.res` are original CC0 1.0 survey data from this game's own terrain and cover, generated with Godot 4.6.3. [Bake and verification tool](../tools/frontier_routes_test.gd).
- The credited Poly Haven scans retain their CC0 1.0 terms. The offline hull preparation uses SciPy (BSD, ConvexHull backed by Qhull). No new third-party content or runtime library is bundled.
