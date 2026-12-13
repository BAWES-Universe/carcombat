# The Six · 0.12.0

[Watch the cast with sound](evidence/six/six.mp4) · [Drive to Wafra Market](evidence/six/wafra.mp4) · [Character research](CAST-RESEARCH.md) · [Navigation research](ROUTES-RESEARCH.md)

![The Six, selection page](evidence/six/lineup.jpg)

## Meet the drivers

Open **Night Shift** from the title with **N / Triangle / Y**, then **Tab / L1 / LB**. Change drivers with left and right. Pause on one to hear them. Confirm to go to their story. Confirm again to meet their rival. For two players press **F / R1 / RB** on the story page. P2 needs a controller.

Look for the same object in the illustration, the garage and the silhouette ahead. Try rotating the car with the mouse or right stick. The driver stories and rewards remain in the existing Night Shift profile. You can finish a cup that you started before this update.

![Six cars in their earned finishes, viewed from behind](evidence/six/cars.jpg)

| Driver | Tell at speed | Look and listen |
|---|---|---|
| Ghalia · 27 · Jahra | Two raised pistons | Embers rise off her first burnt piston. She wants her father to hear that engine. |
| Mishal · 13 · Qurain | Courier case and brass flask | Chevrons run down his sleeve. Your tea is getting cold. |
| Rashed · 64 · Shuwaikh | Recovery frame and red hook | Sparks scatter off the hook. He can arrange a tow. |
| Hessa · 81 · Mutla | Camp lamps and rolled textile | Her amber lamp pulses. Follow the light when the shamal comes. |
| Bader · 05 · Salmiya | Rods, swinging floats and cooler | His glasses catch the sun as he laughs. Catch of the day is zubaidi. |
| Noor · 39 · Ahmadi | Copper motor with a moving rotor | The winding comes alive in her hand. Another field test for her next car. |

**Audio** in Settings has separate switches for driver voices and English captions. Driver voice volume follows SFX. One receiver serves both seats. The callouts use confirmed events and short cooldowns. Music dips during playback. A new choice cancels the previous preview. Reduced motion holds portrait and keepsake effects still.

![Bader and Hessa on Gulf Road](evidence/six/faceoff.jpg)
![Garage profile and selection strip](evidence/six/garage.png)
![Scripted duel result](evidence/six/podium.png)

## Read the road

The local map has the car at the centre and the nose up. Its pale cone turns with the camera. The north mark moves around the rim. Red triangles are threats, cyan marks are teammates, a gold ring marks a lock, and the bounty carries a crown. A chevron above or below a contact means different elevations. Edge cues keep a bearing on a contact that leaves the local window.

![Threat during a staged Wafra crossing](evidence/six/threat.jpg)

**Tap M / Create / View** for north up. Move with the mouse or right stick. **Hold the same map control again for 0.42 seconds** to place a personal pin, or tap to dismiss. Open and hold over the existing pin to remove it. The pin clears on arrival or when its supply is taken. A wheel binding uses the displayed alternative. The map stays live. The other seat can keep driving with independent controls. These directions are straight-line bearings. Watch the roads, raised decks, ramps and gate indicators to choose a route.

![The chart with a destination and the next eye](evidence/six/chart.jpg)

- **Dust Crown** uses the orange storm boundary, red hatching outside and a dashed mint forecast. Outside the storm, the next safe edge takes priority over a personal pin. The chart keeps the 200 m rival limit, including when expanded. Wafra filters distant loot to strategic supplies.
- **Deathmatch and Night Shift** call out nearby repairs when armor falls below 35%. Bounty points out the leader. Look for routes opening at the port, souq, ridge and airfield.
- **965 Rush** plots the course and next gate. **Heatball** tracks the ball and team goals. **Couch Clash** and two-seat Heatball share the terrain texture and keep two independent views.

![P1 has the field map open in the souq, P2 keeps driving](evidence/six/couchfield.jpg)
![Co-op Heatball](evidence/six/soccer.jpg)
![Survey of the eleven generated basemaps, without live markers](evidence/six/atlas.png)

## Recording sheet

Original lines in selection, start, signature, KO and victory order. English captions are in [driver_lines.gd](../scripts/audio/driver_lines.gd). The performances use ElevenLabs library voices. Four voice profiles are labelled Kuwaiti and two are Saudi. Treat dialect, pronunciation and delivery as candidates for review with Kuwaiti speakers.

| Driver | Voice | Selection | Start | Signature | KO | Victory |
|---|---|---|---|---|---|---|
| Ghalia | Reem | من كراج أبوي بالجَهْرا... لي خطّ البداية. | يَبَه، اسمع صوتها! | ولّعها! | تبي أصلّحها لك؟ | يَبَه، الكاس لك. |
| Mishal | Jassim Almathkour | استكانتين شاي بالهيل... أوصّلهم حارّين. | يلا، نختصر! | طافك! | شايك بَرَد! | يمّه، الشاي عليّ. |
| Rashed | احمد النعيمي | هالسّطحة رجّعناها... قطعة قطعة. | شدّ حيلك! | ثابت! | أدزّ لك سطحة؟ | هالفوز حقّ شباب الشويخ. |
| Hessa | Maryam Essa | ضيّعت الدرب بالمطلاع؟ اتبع لمباتي. | خلك وراي! | هبّ الشمال! | قلت لك، وراي. | الحمد لله، وصلنا. |
| Bader | ابو صقر | قالوا تقاعد... رحت أَحْدِق. | يلا يا شباب! | برّدها! | صِدْتَك! | اليوم غدانا زبيدي! |
| Noor | Nouf | يسمّونه خردة... أنا أسمّيه مستقبل. | نجرّب؟ | اشحن! | خلص شحنك؟ | التجربة نجحت. |

Each take was cut at pauses, high-passed at 78 Hz, faded at both ends and normalized with FFmpeg loudnorm targeting -16 LUFS and -2 dBTP. The game uses 44.1 kHz mono Ogg Vorbis files. To replace a line, record the corresponding cue under `assets/audio/drivers/<variant>_<cue>.ogg` and run the radio test. [Licenses](../assets/CREDITS.md).

## Verification and scope

- Run `bash tools/ci_local.sh --keep`. The new suites are `atlas`, `navigation`, `coachwork` and `driver_radio`, plus the expanded Night Shift test. Use `godot --fixed-fps 60 -s tools/navigation_test.gd -- --photos` with a renderer to capture paired maps under `user://`.
- For the [cast film](../tools/driver_reel.gd), use Godot Movie Maker at 20 fps. The [crossing](../tools/frontier_drive.gd) uses 24 fps and a scripted start, storm clock, nearby rivals and input. Both films use Godot's rendered frames and mix. They demonstrate the UI and timing, not real-time hardware performance.
- No new table, reducer, replicated state or server deployment. Online play keeps the server's three current vehicle classes and local portraits for their associated drivers. Heatball, stock cars and anonymous bots retain their own identities. Pins stay on the local seat. The podium and story still use existing outcomes and saves.
