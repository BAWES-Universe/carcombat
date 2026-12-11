# UI design brief — Twisted Metal patterns mapped to Junkyard Heat

Owner feedback (Khalid): *"The entire interface is weird. With lots of text and no visuals."*
This brief is the reference for the visual-first rebuild (branch `cargame/tm-ui`). It builds on
Muse's title screen (#24, `muse/title-screen`), which already set the menu flow; this pass changes
the look, not the flow.

## Sources studied

- Twisted Metal: Black (PS2, 2001) — official manual "Gameplay screen" HUD callouts: health meter,
  energy meter, green turbo meter, current-weapon box with ammo count, colour-coded weapon
  inventory, radar with opponent direction/location and repair stations as white markers,
  opponent's health meter, "closest opponent in view" indicator, lives remaining.
- Twisted Metal (PS3, 2012) — strategy guide + reviews: health bar in a bottom corner, small local
  map/radar showing garage and objectives, red sidearm icon that shows reload state, weapons cycled
  with L1/R1, energy attacks on the D-pad (freeze / mine / shield) draining an energy meter.
  Fandom menu concept art: red brush-stroke tab headers, skull rating icons, dark torn panels.
- Twisted Metal 2 (PS1, 1996) — vehicle select: one car at a time, big name, bio, and four ratings
  (Armor / Speed / Special out of 5, plus Handling: sluggish → ultra tight). Black's select:
  `< NAME >` arrows over a full-screen car render, segmented CONTROL/SPEED/ARMOR/SPECIAL bars,
  button-glyph footer (select / back / random).
- Reference frames saved locally (not committed, not used in the game): `/workspace/cc-ref/tm/`.

## What makes it read as Twisted Metal

1. **Icons and meters, almost no words.** The player reads health, turbo and weapons as shapes and
   colours at a glance. Words appear only for names and a handful of big moments.
2. **Colour = weapon.** Every pickup has one colour, used on the pad in the world, the inventory
   icon and the radar blip. Players learn the colour, not the label.
3. **Dark, gritty, high contrast.** Near-black panels, torn/brushed edges, hot accent colours
   (red/orange/yellow), heavy stencil-ish display type.
4. **The car is the hero of every menu.** Select screens and results show the 3D vehicle large.

## Pattern → our game

| Twisted Metal pattern | Junkyard Heat implementation |
|---|---|
| Health meter + car identity (TM:B bottom bar, TM'12 corner) | Bottom-left cluster: live 3D portrait of *your* car (SubViewport, rendered once per variant) inside a 24-segment health ring that drains green → red and flashes on hits. |
| Turbo meter (green) / energy meter | Outer arc on the cluster = **Heat** (our turbo + rocket fuel), with tick marks every rocket's worth so "how many rockets" is visible without a number. Nitro active = arc glows blue. Shield = cyan inner arc. |
| Weapon box + colour inventory, L1/R1 cycle | Bottom-right carousel: big icon of the current special in its colour, ammo as pips; previous/next weapons smaller and dimmer on either side. Sidearm row underneath: MG (∞) and rockets as pips filled from Heat. |
| Sidearm reload light | Rocket icon dims while Heat is below one rocket. |
| Radar with opponents + repair stations | Top-right circular radar, heading-up: enemies as arrows in their colour, pads as tiny type icons (dim while re-arming), the Crown as a gold crown at its position. |
| Opponent health meter / closest opponent in view | Lock-on reticle: rotating brackets on the target, name chip + health bar above it. Small health bars over every on-screen enemy replace the text tags. |
| Kill messages | Icon kill feed: attacker colour chip + name, weapon icon, victim name struck through. |
| Score / lives | Compact top-centre slab: round clock, your kill pips vs the target, leader chip. |
| Pickup feedback | Icon pop with a radial flash at the carousel, no "+ HOMING x2" text. |
| Vehicle select (TM2 ratings, Black `< NAME >`) | 3D turntable of the six variants, `<` `>` arrows, big stencil name, emblem, four segmented bars (Armor / Speed / Handling / Special) with icons, gamepad + keyboard. Armor and Speed apply small real modifiers. |
| Main menu (dark, brushed red headers) | Live arena behind an orbiting camera, dark vignette + grit, big logo, skewed stencil buttons with icons. Built as `FrontEnd extends TitleScreen` so Muse's flow is reused. |
| Results / scoreboard | 3D podium with the top three cars, crown on the winner, icon stats (skull = kills, wreck = deaths). |

## Rules for future UI work

- Prefer a glyph from `scripts/ui/hud_icons.gd` to a word. Add a glyph rather than a label.
- One colour per weapon/pickup (source of truth: `SpecialWeapons.WEAPONS` / `PickupField.KINDS`).
- Display font `Black Ops One` (OFL) for logo/names/big numbers; Kenney Future for small labels.
- Check every screen at 1280x720 and 1920x1080.
- No Twisted Metal assets, logos or names in the game.
