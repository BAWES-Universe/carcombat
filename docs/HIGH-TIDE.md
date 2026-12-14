# High Tide

**Listen for three quickening beats. Drive clear of the ring before the last one lands.** If you see Bader's face on the left and hear “برّدها!”, he's about to freeze every exposed enemy around the spot where he sounded the warning. The ring stays there even if he moves. Break sight, shield, wreck him or leave the circle. A driver entering it at the last instant can still take the hit.

## The Garage is your loadout

The game has six named drivers and 32 seats in a full Dust Crown. Every combat seat gets its Garage driver's kit, including both local players, repeating AI characters with their own callsigns, and players taken over by the server. Paint has no effect. Heatball keeps its sport rules.

- **Earn it.** Fill one charge per 65 effective damage, capped at one use. A Power pickup adds 25. A live Supply Run fills the gauge in one grab. Look for the gold badge at the contested pad. A rising seal, sound and gold slot mark the moment you cross the threshold. A wreck clears it. Signature hits cannot refill the meter.
- **Choose it.** Press **R** on a fresh keyboard setup, or use the short route on the gold panel. From rockets, go one position left on the D-pad or scroll up. Fire with the regular selected-weapon trigger. The machine gun stays independent. Existing bindings still apply. [Controls](CONTROLS.md)
- **Time it.** Attacks need at least one exposed opponent at commitment. If there is no target, keep the charge. All four attacks give 650 ms of simulation time before checking again. Both guards are immediate. A longer pickup shield always wins. Online, travel time and server scheduling affect how much warning reaches each player.

| Driver and home | Call | Move | Play and counterplay |
| --- | --- | --- | --- |
| Ghalia · Jahra | ولّعها! · Light it up! | Red Tide | 34 base damage within 16 m. Catch a pile-up at a turn. Boost across the nearest edge. |
| Mishal · Qurain | طافك! · Too slow! | Ghost Run | Full Heat and 2 seconds of shielding. Break a trap or force a pass. Pursuers can hold a shot for the exit. |
| Rashed · Shuwaikh | ثابت! · Holding firm! | Drydock | Needs 20 missing HP. Repairs up to 30 and guards for 1 second. Get him to spend it before committing a burst. |
| Hessa · Mutla | هبّ الشمال! · Here comes the shamal! | Sirocco | 14 within 20 m with a strong shove. Fight for the uphill side of a pass or the inner edge of the storm. |
| Bader · Salmiya | برّدها! · Cool it! | Whiteout | 8 within 17 m and up to 1.15 seconds of freeze. Existing freeze protection still applies. Keep a guard in reserve. |
| Noor · Ahmadi | اشحن! · Charge! | Black Rain | 19 within 18 m. Recovers actual damage up to 25 HP total. Split the group and deny her the second target. |

### Why the warning comes first

[Blizzard's GDC audio talk](https://www.gdcvault.com/play/1023317/Overwatch-The-Elusive-Goal-Play) made reaction time the test for the mix. [D.Va](https://overwatch.blizzard.com/en-us/heroes/dva/) illustrates committing to a delayed threat. [Marvel Rivals' Adam Warlock](https://www.marvelrivals.com/heroes/index.html) makes the place of a cast matter to a team. [Apex's ability guide](https://help.ea.com/en/articles/apex-legends/abilities/) shows how an attack unfolding over time, like Bangalore's, can push people into motion.

Here a car going 100 km/h can cover 18 m in the warning. The three accents are spaced at 0, 260 and 433 ms. The 605 ms lead-in leaves a short break before the release. At low speed or near a cliff, a shield or cover may be the better answer. The warning does not pause the game, turn the steering wheel or move the aim point.

Each viewport follows its own driver or spectator target. Within 90 m, the card shows the driver's portrait, name, signature and optional translated line. Nearby players get the same performance. A single receiver prioritizes a threat to either seat over the local driver and then over incidental calls. Simultaneous speech can be dropped. Each threat still has a bearing and a field. Local engine layers and distant incidental effects give the line space. The **Driver voices**, **Driver captions** and **Reduced motion** settings are independent. [The Six](THE-SIX.md) documents the existing Arabic recordings. The editor and regular Windows build include them. The default Steam field build keeps its rights-safe illustrations, synthesized cues and captions. Studio audio on Steam needs [rights review](STEAM_RIGHTS.md).

### Fire across the road

Lay Napalm across a bottleneck, top of a ramp or exit from a turn. One pool can strike a given driver for 14 on ignition, then four ticks of 4.5, then thirteen of 1. The full raw pool budget stays 45, plus up to 12 splash. Jump before the leading edge or turn out. Staying in the fire costs more. A second entry into that same pool does not grant it a second ignition. Timing, hit geometry, upgrades and shields affect the observed loss.

### Online rollout

Publish the matching module to **junkyard-heat** once, before distributing the new game. Use the release bundle's **Publish Maincloud.cmd** or the [server instructions](../server/README.md) with `--delete-data=never`. Drain old rooms first to avoid mixing gameplay rules. Distribute the matching client including the generated bindings to every player. No data deletion, database rename, new API key, profile reset or new daemon is needed.

The public `signature_state` is one row per combatant. The request supplies a room and a sequence only. The server derives the driver, charge, origin, eligible targets and effect. It schedules one private timer per offensive cast, rechecks eligibility and computes damage at resolution. Bots use the same path. Old or duplicate requests cannot spend the next charge. Incoming snapshots rebuild the rack without replaying completed hits. The server checks sight against its navigation representation, while offline checks actual physics. Very fine cover can differ. Napalm tracks exposure in a private table. Human contact reports still originate from the firing client and go through server validation. This is not a complete server physics simulation.
