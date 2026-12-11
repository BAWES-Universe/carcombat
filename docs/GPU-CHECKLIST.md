# GPU checklist (issue #7) — run on the owner's Windows GPU

CI and agents capture with the **Compatibility** renderer under software GL, which only has
tonemap, glow and the colour grade. The **Forward+** extras below can only be judged on real
hardware. Code: `scripts/world/post_fx.gd` (`PostFX.apply`). Switches (user args after `--`):
`--no-post` disables the whole stack, `--no-forward-extras` keeps only what Compatibility has.

Run the game normally (Forward+ is the project default), then once with `-- --no-forward-extras`
and compare the same spots.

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
