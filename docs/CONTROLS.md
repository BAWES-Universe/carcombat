# Control Room

**Hold the machine gun. Choose your other weapon. Fire both.**

| | Mouse and keyboard | DualSense | Xbox |
|---|---|---|---|
| Machine gun | Hold left click | Hold L1 | Hold LB |
| Fire selected | Right click | R1 | RB |
| Next / previous | Wheel down / up | D-pad right / left | D-pad right / left |
| Look around | Mouse | Right stick | Right stick |
| Track rival or ball | E | R3 | Press right stick |
| Check behind | Hold C | Hold Triangle | Hold Y |

[Full control list](WINDOWS.md) · [Before the change](evidence/controls/before-guide.jpg) · [Practice drill](evidence/controls/drill.jpg)

The [original Control Room guide](evidence/controls/after-guide.jpg) and older clips below show the previous fixed weapon numbers.

Try **Controls → Safat Flight School**. In the last drill, Homing takes **2** and Freeze takes **3**. Select Freeze with **3**, a wheel turn or the indicated D-pad direction. Hold the gun and launch the ice shot. Keep the gun down as you select another weapon. Both sides of the HUD show their own live button.

## First Drive

On a new profile, press **F**, **RB** or **R1** on the title screen, or click **First Drive**. **Play** stays focused for anyone who wants to go straight to a match. You can replay from **Controls → First Drive** at any rank.

1. Pick any driver in the Garage. Drive straight through the Heat pickup on the Safat runway and hold boost.
2. At the firing line, hold the machine gun to earn your signature. Training parks the car so you can try the controls at your own pace.
3. Select the signature with **R** or D-pad left, then fire with right click, **RB** or **R1**. The prompts follow your actual bindings. Try another driver to learn a different effect.
4. Start a real free-for-all against four opponents in your chosen car, or take on the five Flight School drills in the full game. Training grants no career rewards.

On a fresh Deck profile the game starts on Performance with full-resolution menus. A saved graphics preset wins. To try split screen, use two controllers or a keyboard and one controller. If you try it with just the built-in Deck pad, press **B** in the local Garage to unready and back out.

The Steam demo has four offline choices. **First Drive**, **Dust Crown** with 15 AI rivals on Wafra Frontier, **Free For All** at Safat and **Heatball** at the Furnace each open the same Garage. **Add Player 2** switches the lower row to co-op against two bots or opposing teams in Heatball. **Remove Player 2** restores solo play. Use **View Full Game** for the Steam store page once the real app has a public page.

## What changes in a fight

| Run | Long Road [#69](https://github.com/BAWES-Universe/carcombat/pull/69) | Control Room |
|---|---|---|
| Safat, sustained fire through Freeze and Power | [Frame](evidence/controls/before-duel.jpg) · [Clip](evidence/controls/before-duel.mp4) | [Frame](evidence/controls/after-duel.jpg) · [Clip](evidence/controls/after-duel.mp4) |
| Souq, keyboard and PlayStation pad | [Frame](evidence/controls/before-couch.jpg) · [Clip](evidence/controls/before-couch.mp4) | [Frame](evidence/controls/after-couch.jpg) · [Clip](evidence/controls/after-couch.mp4) |
| Wafra, Xbox camera sweep and rear view | | [Frame](evidence/controls/orbit.jpg) · [Clip](evidence/controls/orbit.mp4) |

![P1 has Freeze, P2 has Napalm. Both can sustain MG fire.](evidence/controls/after-couch.jpg)

- The unlimited gun has its own button, even at zero Heat. Normal deployment, stun, death and mode restrictions still apply. The gun never enters the wheel.
- **1** always selects the Heat rocket. **2–6** are the five pickup slots, in the order you see on screen. For example, find Napalm, then Homing. They go to **2** and **3**. Spend the last Napalm and pick up Mines. Mines take **2** and Homing stays on **3**. Ammo top-ups stay with their weapon.
- The wheel and D-pad follow the row, skipping gaps. Rockets stay selectable even while charging. **Q** switches back. You can bind last weapon and individual slots on a controller too.
- **R** selects your [driver’s signature](HIGH-TIDE.md) in local and online combat. Deal 65 damage to fill the meter. Each Power pickup adds 25, and winning a timed supply run fills it. From rockets, one wheel step up or D-pad left reaches it even with a full rack. The gold panel shows the shortest bound route from any other position. Fire with the usual selected trigger. If a pulse needs an exposed rival, move closer and clear the line of sight. Your charge stays intact until activation.
- Existing custom slot keys still select the same **positions**. Their contents now follow your pickups each life. A saved signature binding takes priority. If an earlier layout already used **R** for another action, the signature retains **7**. Check **Settings → Slots** for your bindings.
- Online slots follow the server's confirmed quantities. A reconnect or several new pickups arriving in a single snapshot have no acquisition timestamps, so ties use server inventory order. Only the server can confirm a signature. A rejected activation costs nothing. Once an offensive pulse starts, its ring stays where it was cast for 0.65 seconds. Dodge out, get behind cover or raise a shield before it hits.
- A pickup shows the key or shortest available direction. An empty shortcut explains what's missing and keeps the existing selection. Pickups and server refills leave the trigger alone.
- Hold for repeated rockets. Tap once for each limited shot. A switch while holding the selected trigger requires a fresh pull before spending the next round. Exhausting a pickup returns to rockets with the same protection. The MG continues throughout.
- **F / G / H** or **D-pad up / down / left stick click** buy armor, speed and damage. Hold **Alt** to click an upgrade. Live keys no longer restart the round or pause by accident. Pause with **Esc / Options / Menu / Start**.

### Why these positions?

The old quickbar hid empty slots and sorted by weapon type. The second visible tile could be labelled **5**. Another pickup could then move that tile halfway across the row. The new rack keeps the Heat rocket, five visible spaces and a separate gold charge panel in fixed locations. Its first new pickup always takes the slot beside the rocket. A player can look at the row once and keep steering.

| Design reference | Decision for Junkyard Heat |
|---|---|
| [Twisted Metal 2 control table](https://psxdatacenter.com/games/U/T/SCUS-94306.html) | The gun and selected item have independent triggers. Keep the gun live during every switch, including when a signature unlocks. |
| [Fortnite Quick Weapon beta](https://www.fortnite.com/news/fortnitemares-2023-dawns-in-the-fortnite-battle-royale-v26-30-update) | Its controller action makes slot positions directly accessible. Our face buttons already handle movement and rear view. We preserve those actions and show the shortest D-pad path instead of adding a chord. |
| [PUBG PC commands](https://support.pubg.com/hc/en-us/articles/360002074913-What-are-the-basic-game-commands) | Wheel and number keys both access carried items. The rack shows exactly what each shortcut selects and skips empty cells when scrolling. |
| [EA’s Apex beginner guide](https://help.ea.com/en/articles/apex-legends/how-to-play/) and [Apex controls](https://apexlegends.wiki.gg/wiki/Controls) | A character ability deserves its own shortcut and unmistakable ready cue. An earned signature gets a named unlock banner, driver emblem, a rising double tap on the controller and a distinct sound. Selecting it still requires a separate fire input so a held trigger can never waste it. |

Reproduce the rack comparison at 24 fps with `godot --path . --fixed-fps 24 --write-movie /tmp/rack.avi --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/rack_reel.gd -- /tmp/rack`. Append `split` for a simulated second pad. Use the same script against 768173c. The scene stages the vehicles at Safat, grants Napalm then Homing, injects two damage receipts worth 27 and 38 and turns the wheel once. This isolates input and presentation from projectile and bot timing.

### Finding your way

The small map turns with the car. The **white arrow** points where the car faces and the **blue fan** shows what the camera sees. A red triangle is a rival, a blue circle is a teammate and a gold ring marks a lock. White chevrons show cars above or below you. Red chevrons on the rim point toward rivals outside the local view. In Dust Crown, both maps limit rival contacts to **200 m**. The striped ground is in the storm. Aim for the dashed green circle before it closes.

1. Tap **M / Create / View** during play to see the whole arena with north at the top. Driving and combat stay live.
2. Move the pink brackets with the **mouse** or **right stick**. The map borrows your look controls while open. The readout names nearby landmarks and ready supplies.
3. Hold the same map control until the ring fills to place a **personal pin**. Follow the pink line and the distance marker. The pin clears on arrival, when someone takes a marked pickup or at the next round. To clear it by hand, reopen the chart and hold over the pin. To close the map without changing anything, tap again.

Each split-screen driver gets independent controls, bearings and pins. Pins stay on your screen in online matches. If you bind the map to a wheel direction, a second notch confirms the cursor position or clears an existing pin there.

### Why keep two fire buttons?

Long Road let players shoot a gun and launch a weapon together. A trial layout put everything on one button. It read cleanly but forced an experienced driver to interrupt the gun to launch anything else. Here's a controlled comparison with 100 starting Heat, Heat bleed disabled and the same three rocket pulls at 0.5, 1.5 and 2.5 seconds. Godot ran 180 physics ticks at 60 Hz.

| Input sequence | MG rounds emitted | Rockets | Heat left |
|---|---:|---:|---:|
| Long Road, keep firing | 30 | 3 | 40 |
| Trial, switch back 0.2 s after each rocket | 24 | 3 | 40 |
| Control Room, keep firing | 30 | 3 | 40 |

The trial lost six rounds, or 20% of **gun fire in this sequence**. At 1.5 base damage per hit that's up to nine raw damage. The 0.2 seconds models a driver's actions. It isn't an imposed delay or a universal DPS estimate. The two-button design preserves Long Road's gun cadence and the server's separate cooldowns. Rocket and pickup weapons now share a selector, so you must switch between those two. Their damage, costs and cooldowns are unchanged.

The separate Safat recordings use different inputs for each version to do the same maneuver. Both fired 24 MG rounds over the shorter hold, launched Freeze on frame 39 and Power on frame 84, then scored one kill. This is an input and timing comparison against a staged opponent.

## Camera and driving

Move the mouse or right stick for a full horizontal orbit. Looking around leaves the muzzle pointed along the car. Check behind and release to recover the previous view. Stop to hold a scouting angle. Above 2 m/s the camera starts easing back after 0.85 s of mouse inactivity or 0.45 s on stick. Press **V** to center immediately.

The stick has a circular 18% deadzone, fine movement near center and a 4.4 rad/s outer sweep at default sensitivity. The mouse uses unscaled screen movement. Adjust mouse and stick sensitivity and vertical inversion independently of steering and airborne pitch. Collision checks run after orbit. The chase spring stays independent of wall retraction and shake. Tracking rotates around the driver and gives the current rival a 20% distance advantage to prevent rapid swaps. **E / R3** tracks the ball in Heatball.

Throttle, steering, jumps, dodge, boost, drift and assisted takeoff keep the same tuning. In split-screen, stick driving now uses the solo 20% deadzone in place of the old 15%. A held W through takeoff still gives level throttle and a forward flip. Release and press again to pitch. Binding pitch separately keeps it live.

## Two seats, two layouts

Keyboard and mouse always belong to P1. One pad goes to P2. With two pads each player gets one. Both split-screen combat and two-player Heatball require a second input device. A missing P2 pad pauses an offline match until a replacement is available. Online matches keep running. Each view listens for its own driver's input and shows keyboard, PlayStation or Xbox hints, even when the camera is following a rival.

On the title or Play screen, use **P** or the controller's **Options**, **Menu** or **Start** button to add a player. When two different buttons appear, press either one. In Settings, select **Pad P1** or **Pad P2**, then **Button Prompts** to override the selected pad's legends if a translation layer hides its identity. With one controller the same setting applies to that controller, including when you share the screen with a keyboard player.

![Xbox controller assignments](evidence/controls/bindings.jpg)

Use **Settings → Arsenal / Slots / Drive / View**. Select a row, then press a key, mouse button, wheel direction or pad button, move a stick or squeeze a trigger. The 35 gameplay actions share one binding table. A held action such as steering cannot use a wheel pulse. Mouse motion is the desktop camera input. The four look directions can also use keys. Menu navigation, pause, system buttons and developer shortcuts remain reserved.

[Pad P2 example with the fire buttons swapped](evidence/controls/second-pad.jpg). P2 follows P1 until the first separate edit. **Use P1 Layout** links them again. Conflicts swap assignments. Repeat the input when asked to confirm taking or clearing a binding. Existing settings keep MG overrides. An old rocket rebind takes precedence over special for the new selected trigger. Old special cycling becomes weapon cycling. Review the guide after updating, especially if you used custom controls.

## Design references

Specific examples informed the layout. The original releases, platforms and in-game contexts differ.

| Source | What carried over |
|---|---|
| [Twisted Metal 2, PS1](https://psxdatacenter.com/games/U/T/SCUS-94306.html) and [Vigilante 8, PS1](https://psxdatacenter.com/games/U/V/SLUS-00510.html) control tables, [Activision's N64 manual](https://www.gamesdatabase.org/Media/SYSTEM/Nintendo_N64/Manual/formated/Vigilante_8_-_1999_-_Activision.pdf) | Dedicated MG alongside a cycled, independently fired pickup. The N64 rear check also suits a chase. Here the bumpers fire so analog triggers can keep driving. |
| [Mad Max PC manual, pp. 4–5](https://www.feralinteractive.com/en/manuals/madmax/latest/steam/) and [Crossout guide](https://old.crossout.net/en/game/guide/) | Direct shortcuts alongside wheel cycling, a rear glance, independent mouse fire groups and a way to practice. |
| [Rocket League PS4 controls](https://www.gamepressure.com/rocketleague/playstation-4/z07a71) and [Epic camera guide](https://www.epicgames.com/help/c-37599050/c-32343914/what-are-camera-settings-in-rocket-league-a14443106) | Leave analog driving and jump, boost and slide on familiar controls. Give view movement its own sensitivity and a ball toggle. |
| [Fortnite Quick Weapon](https://www.fortnite.com/news/fortnitemares-2023-dawns-in-the-fortnite-battle-royale-v26-30-update) and [controller customization](https://www.epicgames.com/help/c-34254770/c-33726977/how-to-configure-a-controller-in-fortnite-a23146860) | Predictable slots and custom bindings. Cycling on the D-pad avoids a modifier over jump, boost and drift. It does mean moving a thumb off steering to cycle on a standard grip. |
| [PUBG PC commands](https://support.pubg.com/hc/en-us/articles/360002074913-What-are-the-basic-game-commands) and [Xbox vehicle controls](https://news.xbox.com/en-us/2017/12/10/xbox-control-scheme-playerunknowns-battlegrounds/) | Wheel, direct keys and free look. Keep vehicle driving consistent when changing equipment. |
| [GTA V vehicle input reference](https://docs.fivem.net/docs/game-references/controls/) and [Rockstar's GTA Online bike controls](https://support.rockstargames.com/articles/4DmfF7cqNcxZ20KTjZDguK/gta-online-controls-for-melee-on-motorbikes-ps4-xbox-one-pc) | Separate look and vehicle actions. Context changes can make prompts ambiguous, so display the actual trigger and ammo next to the weapon. |
| Epic's [Rocket League PC split-screen](https://www.epicgames.com/help/c-37599050/c-42869540/how-do-i-play-rocket-league-in-split-screen-on-epic-games-store-a14250290) and [Fortnite split-screen](https://www.epicgames.com/help/c-34254770/c-33726977/how-do-i-use-split-screen-mode-in-fortnite-a10401868) | Each driver owns a device. Rocket League's Epic PC instructions require two pads. Fortnite's documented console flow uses a second controller. Junkyard Heat also supports one keyboard and mouse plus one pad on PC. |
| Xbox accessibility guidelines [107](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-107-input) and [117](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-117-visual-distractions-motion) | Remap individual actions, update prompts, preserve reduced motion and separate camera preferences. |

## Verification

- Godot 4.6.3 Linux headless measured **158.5 km/h** at full throttle and **1.85 s** for 0–100. Run `bash tools/ci_local.sh --keep` for the project suite. The selector test checks the 30-round plus three-rocket sequence, wheel bursts, rebinding and inventory changes. The settings test uses four processes with a disposable Linux profile.
- Run `godot --headless --path . -s tools/online_controls_test.gd` against the existing module published to a **local** SpacetimeDB on port 3000. Use real time. In two runs the observing client received four distinct server fire rows for mouse MG + rocket and pad MG + Power. The test stages travel between pickup pads and uses actual input events and confirmed inventory. No schema or reducer changes.
- Renderer comparison at 1280×720 with Mesa llvmpipe and the Compatibility renderer. For frames 13–52 in the two matched takes, mean total draw calls per frame fell from **702.5 to 651.9** at Safat and from **607.8 to 585.8** in split-screen Souq. The HUD submits its backgrounds as quads and draws inventory sprites and labels in groups. To sample, use the capture command below without `--write-movie /tmp/duel.avi` and look for `DRAW_CALLS`. These counts measure rendering work. Frame time depends on the hardware. The clips show the same layout before this batching change.
- Input polling microbenchmark on a shared VM, Godot debug, two simulated drivers with throttle, steering and look held. In Long Road → branch → branch → Long Road order the median per pair was 30, 58, 82 and 40 microseconds respectively. Each median covers nine batches of 1,024 iterations after warm-up. This measures drive, weapon and view sampling only. The new path does more work for per-seat bindings and camera controls. It doesn't establish end-to-end frame rate.
- For a recording, use a clean profile and run `godot --path . --fixed-fps 24 --write-movie /tmp/duel.avi --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/controls_clip.gd -- duel`. Replace the last argument with `couch` or `orbit`. Copy the same harness to the Long Road checkout for the comparisons. The clips use 1280×720 Godot Movie Maker, staged inventory and input events, software OpenGL and simulated pad families. [Credits](../assets/CREDITS.md).
- Hardware checks still needed include a DualSense and an Xbox pad together over USB and Bluetooth, hotplug during a match, prompts under driver translation, comfort firing both bumpers while accelerating, TV distance, high-refresh frame pacing and a real WAN match on Maincloud.
