# Steam capsule art

![Junkyard Heat Steam store and library artwork](evidence/steam/capsules.jpg)

Ghalia's number 27 Inferno, Kuwait Towers at sunset and the two-line Junkyard Heat mark anchor the store and library layouts. The generator renders the real car in a separate 3D studio and draws an original illustrated waterfront in Godot. These are marketing illustrations. Use [gameplay captures](STEAM_STORE.md) for the Steam screenshot slots.

## Rebuild

Use Godot 4.6.3 in an imported checkout, on a desktop with an OpenGL 3 renderer. Run from the project root. Change the final argument to an absolute folder outside the checkout. Existing PNGs with the same names will be replaced.

```powershell
godot --headless --path . --import
godot --path . --disable-render-loop --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy -s tools/steam_capsules.gd -- "C:\JunkyardHeat\Capsules"
```

| Destination | PNG | Dimensions |
| --- | --- | --- |
| Store header | `store_header.png` | 920 × 430 |
| Small capsule | `store_small.png` | 462 × 174 |
| Main capsule | `store_main.png` | 1232 × 706 |
| Vertical capsule | `store_vertical.png` | 748 × 896 |
| Library capsule | `library_capsule.png` | 600 × 900 |
| Library header | `library_header.png` | 920 × 430 |
| Library hero | `library_hero.png` | 3840 × 1240 |
| Library logo | `library_logo.png` | 1280 × 720, transparent |

Review the [store templates](https://partner.steamgames.com/doc/store/assets/standard) and [library templates](https://partner.steamgames.com/doc/store/assets/libraryassets) at upload. Check small-capsule legibility at 120 × 45. Keep the library hero free of text and position the separate logo in Steamworks so it clears the centered car. Inspect the crop on Deck and desktop. Keep prices, review scores, calls to action and release dates off the base artwork.

The script loads only the game's car and font resources. It never starts a match or loads driver portraits, recordings or any external imagery. See [credits](../assets/CREDITS.md) for artwork, materials and the Black Ops One license.
