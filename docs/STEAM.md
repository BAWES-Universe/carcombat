# Steam release desk

**Start with a private two-account build.** The Steam client discovers and invites friends. SpacetimeDB runs the match. A driver can also use the existing room code path. A Steam party lasts through arena changes and rematches until you leave, lose Steam connectivity or close the game.

[![Steam store and library key art](evidence/first-light/capsules.jpg)](STEAM_ART.md)

| Goal | Open |
|---|---|
| Prepare the new release | [First Light](FIRST-LIGHT.md) |
| Lock an online app to licensed players, host the verifier and test XP recovery | [Steam accounts](STEAM_ACCOUNT.md) |
| Test on Windows, build a Playtest or demo, stage a SteamPipe upload, set up Steam Input | [Build and depot instructions](STEAM_BUILD.md) |
| Publish the presence token and try the social flow | [Friends and parties](#friends-and-parties) |
| Configure Cloud, nine achievements, five stats and three friends leaderboards | [Steamworks configuration](STEAM_PROGRESS.md) |
| Manage Maincloud cost, roll out server changes and test reconnects | [Public match operations](STEAM_PUBLIC.md) |
| Test frame pacing, comfort presets and local incident reports | [Display and support](STEAM_SUPPORT.md) |
| Clear player-facing content and complete the AI survey | [Rights and release gates](STEAM_RIGHTS.md) |
| Prepare key art, capture gameplay, request review and plan Next Fest | [Capsules](STEAM_ART.md) · [Store checklist and campaign](STEAM_STORE.md) |

## Friends and parties

[![Friends panel rendered with simulated Steam accounts](evidence/steam/friends.jpg)](evidence/steam/friends.jpg)

This capture uses a deterministic test roster and initials. The live panel requests Steam avatars for the five visible drivers. No Steam account data is included here.

1. [Build the local Steam edition](STEAM_BUILD.md#try-it-privately-with-spacewar) and launch from a signed-in Windows desktop. Both testers need the same game, version, App ID and database. The Steam buttons appear only after initialization succeeds. In a normal editor or standalone build use **Play → Online** and **Join by Code**.
2. At the title select **Friends**. An invitation from the garage starts a friends-only Steam party with up to eight drivers. The Party tab shows the leader and members. Use **Steam Overlay** or **Steam Invites** to use Valve's own interface. In a lobby, use F, Triangle or Y. In a fight, use Pause → Steam Friends. Offline pause stops the clock. Online the world continues and your car coasts.
3. The leader selects **Choose Match**. **Host Room** is the dependable choice for a group. **Find Game** looks for an open lobby on any arena in the playlist. It checks capacity for this PC's local drivers only. Once the server confirms the leader's seat, party members at the menu follow that exact room. Each player picks their chassis and presses Ready. The server assigns teams. A party doesn't reserve slots or guarantee teammates. A race for the last seat can split the party. If it happens, host a fresh room and use **Follow Leader**.
4. **Join** follows an available match directly. Drivers in a party can switch between party and room invitations. Joining another session while playing requires confirmation. Deathmatch, Teams and Bounty accept new drivers during Live. Wait through countdown. Dust Crown locks at countdown. A deliberate departure from a live fight is final for that round. A dropped connection uses the original seat.
5. At the podium press Tab, Triangle or Y for Diwaniya. Choose Play Again for a fresh room following the original host. Party members still playing a different round can use **Follow Leader** when ready. Leaving a party keeps your current seat.
6. Recent shows in-session Maincloud callsigns and Steam profiles where a Steam peer was observed sharing the same published room. On owned apps, the panel also reads Steam's recent players for this game. A callsign has no profile link. A Steam ID is never inferred from a name or accepted as a SpacetimeDB login.

### Partner configuration and validation

- In each app's Steamworks community settings upload [the English Rich Presence localization](../steam/rich_presence_english.txt) and publish. The client sets the classic status string and the enhanced display token. Example output is “Fighting in Shuwaikh Port — 2v2, 3:14 left.” The app supplies the live map, team counts and clock. Steam may cache or throttle what friends see.
- Configure the default Windows launch option and grant both accounts access to that app and branch. Verify a cold invite actually launches the installed game. On Spacewar 480 Valve can start Spacewar instead. Custom localization, Cloud, stats and boards must be validated separately under owned App IDs.
- Test a party invite and a direct room invite from the game and the overlay with the second game open, closed and already playing. Test a full room, a stale code, a leader change, reconnect, expired membership and lobby transition into countdown while the panel is up. Verify the controller can close the panel, return to the previous screen and ready up. Test a Deck keyboard in the driver-name field. No invite grants ownership or Playtest access.
- The launch line accepts a canonical numeric room code scoped by app and endpoint, or a Steam lobby ID with matching lobby metadata. The scope tag prevents accidental cross-game joins on 480. It is public, offers no authentication and contains no URL, token or account. Only the compiled endpoint is used. Custom servers require a manual join. Profile data and bearer tokens stay separate.
- Steam lobbies handle discovery and routing. The public server remains reachable outside Steam, and co-play metadata is client-reported. Do not advertise private servers, verified identity, ranked integrity or atomic group matchmaking. See [server rollout gates](STEAM_PUBLIC.md#remaining-trust-boundaries).

See Valve's [ISteamFriends](https://partner.steamgames.com/doc/api/ISteamFriends), [lobbies](https://partner.steamgames.com/doc/features/multiplayer/matchmaking), [rich presence](https://partner.steamgames.com/doc/features/enhancedrichpresence) and [Steam Input](https://partner.steamgames.com/doc/features/steam_controller) guidance.

## Reproduce the local checks

Run these from an imported Godot 4.6.3 checkout. The three platform suites use test doubles or temporary files. They can run without a Steam login.

```bash
godot --headless --path . --import
for suite in steam_social steam_progress steam_diagnostics; do
  godot --headless --fixed-fps 60 --path . -s "tools/${suite}_test.gd" || exit 1
done
python3 -B tools/release/steam_test.py
python3 -B tools/release/content_audit_test.py
```

For the drop-in test, [start a local server](../server/README.md#run-it-locally) on port 3000 and publish the current module as `carcombat`. In one terminal run `GODOT=godot bash tools/online_smoke.sh 60`. In another, follow `logs.online_host.txt`. Once it prints `ONLINE live`, use the ID from `NET joined match=`, padded to at least six digits.

```bash
godot --headless --path . -s tools/steam_dropin.gd -- --code=000001
```

This third client intentionally starts on Safat. It must load Junkyard, spawn with the server chassis, find both opponents, skip historical fire events, send movement and see the in-progress clock. This exercises the invitation handoff with a local server. Steam transport, Steamworks account permission and Maincloud latency are separate acceptance tests.
