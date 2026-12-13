# Who just passed me?

A driver gets a whole screen in the garage, a few pixels on the radio and a roofline through the dust. Can a player connect those three views after a single race?

In [Night Shift](NIGHT-SHIFT.md), every driver already had a reason to enter the cup. The six portraits used the same helmet outline and almost the same pose. Our starting point was to take one detail from each story that a friend could point to during play.

## Lessons from other casts

| Source | What the source shows | Design decision for Junkyard Heat |
|---|---|---|
| [Twisted Metal 2, North American release summary](https://psxdatacenter.com/games/U/T/SCUS-94306.html) | Axel’s predicament is visible in the outline of the machine itself. [Black](https://psxdatacenter.com/psx2/games2/SCUS-97101.html) reveals more of each driver’s past during the run. These are secondary references. | Give each car a shape with a personal explanation. Seeing Rashed’s recovery gear before learning why he wants a tow truck back should make his ending more satisfying. |
| [Vigilante 8, Activision’s Nintendo 64 manual, PDF sheets 10–14](https://www.gamesdatabase.org/Media/SYSTEM/Nintendo_N64/Manual/formated/Vigilante_8_-_1999_-_Activision.pdf) | The selection guide pairs a short biography, vehicle, ratings and signature. A particular driver’s extravagant stereo explains his special. | Keep the person, car and signature together when choosing. A player should be able to say “the welder fixes his car” without learning a list of names. |
| [Overwatch, Lúcio](https://overwatch.blizzard.com/en-us/heroes/lucio/) and [Blizzard’s sound team at GDC](https://www.gdcvault.com/play/1023317/Overwatch-The-Elusive-Goal-Play) | Music connects a DJ’s family story, movement and abilities. The sound team describes coordinating music, effects and dialogue to help players make decisions in a crowded match. | Give speakers different rhythms. Keep the sentence short, show who said it and leave room for the next critical cue. The player who mutes dialogue still needs the portrait and the reaction. |
| [Apex Legends, PlayStation’s Valkyrie interview](https://blog.playstation.com/2021/04/30/apex-legends-season-9-a-look-at-3v3-arena-mode-the-highflying-valkyrie-and-more/) | Salvage from a parent’s machine gives the pilot her distinctive movement. Its sound can also give away her position. | Connect the garage keepsake to the moving car. A player can recognize Ghalia’s pistons long before seeing the story about her father. Keep gameplay sounds dependable across paint changes. |
| [EA creative lead Ellie Day on introducing Alter](https://blog.playstation.com/2024/05/03/alter-enters-apex-legends-with-new-season-launching-may-7/) | One line establishes how the character feels about danger before the team explains her abilities. | Write reactions that tell us what the driver notices. A courier cares about time, a mechanic hears the engine, a chemist is already thinking about the next test. |

## Reading a shape at speed

Valve’s [illustrative rendering paper, section 4.1 and figure 2](https://cdn.cloudflare.steamstatic.com/apps/valve/2007/NPAR07_IllustrativeRenderingInTeamFortress2.pdf) describes checking the entire cast as solid silhouettes. Clothing folds echo the larger shapes. Riot’s [clarity guide](https://www.leagueoflegends.com/en-us/news/dev/clarity-in-league/) discusses keeping a defining feature across skins, recognizing facing direction and using motion to strengthen recognition.

For this game, that means a different head and shoulder line for each person, a clear expression at portrait scale and an identifying shape above the bodywork. Test the rear three-quarter view first. The player spends most of the match there. Preserve the vehicle’s facing direction and leave the road around it visible. Paint and motion can reinforce recognition, but the cast also has to work in a still frame with reduced motion enabled.

## Six directions for performance

These are art and dialogue intentions for the fictional drivers, drawn from the [roster](../scripts/ui/car_roster.gd) and [story scripts](../scripts/game/night_shift.gd). They are suggestions for what to look and listen for during a playtest.

| Driver | What matters to them | What to carry into a pose, reaction and car |
|---|---|---|
| Ghalia · Jahra | Keeping her father’s workshop open | A mechanic sizing up the next repair. Let her show pride in an imperfect part. The paired copper pistons form a V. |
| Mishal · Qurain | Getting home in time for tea | The courier is half a step ahead of the conversation. A swept delivery box and his mother’s thermos tie speed to a quiet family moment. |
| Rashed · Shuwaikh | Getting the crew’s truck back | Give the welder weight and patience. The recovery frame and red hook recall the part Ghalia bought from the yard. |
| Hessa · Mutla | Getting families safely to camp | A guide looks past the immediate distraction and checks the horizon. Six amber lamps recall the lights she prices in the market. |
| Bader · Salmiya | Going fishing with the old crew | The retired driver can afford to wait. Let him enjoy the joke. Angled rods and the fish on the cooler foreshadow the photo his friends really want. |
| Noor · Ahmadi | Building a quieter second car | Give her the concentration of someone watching a test run. The visible copper winding explains why she collects discarded motors. |

## Grounding the fiction in Kuwait

- [Kuwait Ports Authority](https://kpa.gov.kw/en/shuwaikh-port/) locates the main commercial port in Shuwaikh Industrial Area. Rashed’s crew works around cargo and machinery. [Kuwait National Petroleum Company](https://www.knpc.com/en/our-business/oil-refining/mina-al-ahmadi-refinery) describes the coastal refinery at Mina Al-Ahmadi. Noor’s engineering ambition belongs in that working landscape. Both characters and their employers are fictional.
- [FishBase](https://www.fishbase.se/ComNames/491) records **zubaidi** as the Kuwaiti Arabic name for [silver pomfret](https://www.fishbase.se/summary/Pampus-argenteus.html). That gives Bader’s fishing story a particular catch. The [Aga Khan Award project record](https://the.akdn/en/how-we-work/our-agencies/aga-khan-trust-culture/akaa/water-towers) distinguishes groups of mushroom-shaped water towers from the waterfront landmark. Those shapes help separate Mishal’s homecoming from Bader’s seafront.
- [AlSadu Weaving Cooperative Society](https://alsadu.org.kw/al-sadu-society/) documents both desert and urban textile traditions. Its own [AlSadu Street](https://alsadu.org.kw/alsadu-street/) project shows how women’s weaving informed a contemporary public space. Keep geometric accents tied to specific objects. The game’s stylized graphics are original, with no claim that a racing stripe reproduces an authenticated historical motif.
- A district, skin tone or choice of dress says little about a person’s temperament. Let occupation, age, relationships and individual choices do that work. Before recording a final performance, ask Kuwaiti speakers to review each line in the scene where it plays, including pronunciation, familiarity between rivals and the tone of joking after a loss.

## Questions for a playtest

1. After one bout, shuffle the unlabelled portraits. Can the player match the rival to a rear-view car silhouette on both factory and earned paint?
2. In split-screen, can the lower player tell which driver spoke and which car just went past? Repeat with audio muted and reduced motion enabled.
3. When two reactions coincide with a warning, can both players still hear the warning? Does a caption leave the map and next turn visible?
4. The following day, which driver and which detail do players remember? Ask what felt familiar, what rang false and which two drivers they confused.

These are questions for players. Generated screenshots and automated checks can catch a missing asset or an overlap, but they cannot establish cultural authenticity or recall.
