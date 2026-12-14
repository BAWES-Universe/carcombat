# Ship Junkyard Heat through Steam

The Steam builder stages one Windows x64 depot. A Steam Deck uses that same build through Proton. The [standalone installer](WINDOWS.md) and a normal editor checkout still run independently of Steam. No partner login, Steamworks SDK checkout, plug-in install or game project edits are needed to build.

## Try it privately with Spacewar

Use a clean checkout on Windows 10/11 x64 or Linux x86-64. Install Python 3.10 or newer, allow several GB of disk space, and run from the repository root. In PowerShell use these commands. On Linux replace `py -3` with `python3`.

```powershell
py -3 -B tools/release/rights.py
py -3 -B tools/release/steam_test.py
py -3 -B tools/release/content_audit_test.py
py -3 -B tools/release/steam.py
```

1. Check for a successful **Staged** message. The first run downloads checksum-pinned Godot 4.6.3 and [GodotSteam 4.24](https://codeberg.org/godotsteam/godotsteam/releases/tag/v4.24-gde) to `.release-cache`. Only the temporary export project loads the GDExtension. The MIT license ships in `NOTICES.txt`. Valve's Steamworks redistributable remains subject to Valve's terms.
2. On Windows, sign into the desktop Steam client. Open `build/steam/local-480-<version>/content` and double-click **Junkyard Heat.exe**. Keep the adjacent `steam_appid.txt` in place for this test. Check the overlay with Shift+Tab. With two friends running the same build concurrently, exercise the social panel, party join and room handoff. Test the offline path with Steam closed.
3. App ID 480 identifies Valve's shared Spacewar test app. Expect its name. Never distribute it. No SteamPipe scripts are created for 480. Steam stats, achievements, leaderboards and account-specific Cloud profiles stay off. A closed-game invite may start Spacewar. Test cold launch, custom presence strings, controller defaults and progression with the actual product installed through Steam.

The builder reuses the [Windows build checks](../tools/release/build.py), loads the native API and checks the SteamHub methods and signals without signing in, audits the packed cast, and requires `WORLD_READY` from the release PCK. On Linux the boot test uses a Linux release runner against those exact PCK bytes. On Windows it runs the exported GUI binary headless. Look in `build/steam/logs` on failure. These checks do not exercise the Steam client, a GPU, Proton, or a live server.

The pull request workflow runs the offline depot and rights tests. Manual dispatch of **Steam depot checks** also checks a private 480 export on both Windows and Linux. It has read-only repository permissions, no Steam credentials and no release or upload step.

## Choose the distribution target

Create each app in Steamworks first. Configure its own Windows depot, grant the depot to the right developer and customer packages, publish the changes and publish a [matching server on Maincloud](STEAM_PUBLIC.md). Only local 480 uses the default portable database. Set up the [account service and gate](STEAM_ACCOUNT.md) on dedicated Steam databases. Use a separate database for validation to isolate signups, peak traffic and room codes. All friends should be on the same App ID, build and endpoint.

| Purpose | Channel | App ID and depot |
| --- | --- | --- |
| Private local smoke | `local` | 480, no depot |
| Invite waves and load tests | `playtest` | Linked Steam Playtest app and its depot |
| Next Fest | `demo` | Linked free demo app and its depot |
| Early Access | `early-access` | Base game and its depot |

The full app and Playtest use the full mode set. The **offline demo** starts at First Drive or a sampler with Wafra, Safat and Heatball. Local play includes a second controller. There is no account exchange or Steam stats and the demo uses a separate save root. The linked demo points back to the base game's store page. On the 480 preview that destination is deliberately unavailable. Treat the sampler as a discovery edition. Shared game resources in its PCK are recoverable and the menu is no copy protection.

Run this today for a private demo rehearsal. Look for `local-480-<version>-demo/content`.

```powershell
py -3 -B tools/release/steam.py --demo-preview
```

When Valve assigns IDs, edit [steam/apps.json](../steam/apps.json). Enter the **base App ID once** under `early-access.app_id`. The demo takes its store link from that same value. Each linked product has a different App ID, a Windows depot of its own and its own row. Enter numbers as integers. Leave unused IDs null. Only the two online channels need HTTPS issuers. Leave credentials out of this file. See [account deployment](STEAM_ACCOUNT.md) for creating the signed service from the same plan. A beta branch on the base app cannot replace the Playtest or Next Fest demo.

All channels use 32 illustrated drivers and 56 Arabic recordings. Before building a partner depot, complete the [publisher review and AI disclosure](STEAM_RIGHTS.md). Set `JH_RIGHTS_REVIEW` in the private build session to the approved cast digest. Previewing a plan does not authorize an export.

```powershell
py -3 -B tools/release/steam.py --channel playtest --plan
py -3 -B tools/release/steam.py --channel playtest
```

- Use `--channel demo` or `--channel early-access` with their own IDs for other targets. Confirm ownership in Steamworks. The tool rejects 480 and invalid numbers on partner builds but cannot verify assignments.
- Save the printed folder alongside the source revision and CI run ID. Existing outputs are protected. For a second build of the same version choose a fresh `--out build/steam-rc2`. Increase `config/version` in `project.godot` when preparing a new release.
- Only `content/` is game data. Check the SHA-256 file list, public database, rights digest, channel, engine and App ID in `build.json`. The five files are the EXE, PCK, release GodotSteam DLL, Valve's `steam_api64.dll` and `NOTICES.txt`. No installer, console, SDK, local App ID text file, save, server or upload script belongs in a depot.

## Preview, validate and promote

1. In Steamworks set the Windows launch executable to `Junkyard Heat.exe` relative to the install root. Leave launch arguments empty. Use the install root as working directory. Configure rich presence using [the English localization file](../steam/rich_presence_english.txt) and follow the [stats, badges, leaderboards and Auto-Cloud setup](STEAM_PROGRESS.md). Publish all required Steamworks settings for each app being tested.
2. On a private release machine outside the checkout, obtain the [Steamworks SDK ContentBuilder](https://partner.steamgames.com/doc/sdk/uploading). Start `tools/ContentBuilder/builder/steamcmd.exe`. Use a dedicated builder with the required app permissions. Type `login YOUR_BUILDER_ACCOUNT` at SteamCMD's prompt and complete Steam Guard there. Keep credentials, session files and logs private.
3. Run the generated preview first. Substitute the complete path printed by the builder. Review SteamCMD's result and generated manifests under the sibling `output` folder. Verify the target IDs and exact five mapped files. Resolve every warning before upload.

   ```text
   run_app_build "C:\path\to\staged-folder\scripts\preview.vdf"
   ```

4. Only when authorized, upload the same reviewed build. This second command transfers files. Neither VDF sets a branch live.

   ```text
   run_app_build "C:\path\to\staged-folder\scripts\upload.vdf"
   quit
   ```

5. Record the Steam build ID. In Steamworks, make it live on a password-protected beta branch for internal QA. Install through the Steam library with a clean customer-equivalent package. Test overlay, cold and warm invites, full/locked rooms, rematch, controller-only navigation, achievements and save sync on two accounts. Exercise an update from the previous build and reinstall on a different PC. Keep a copy of logs and the exact manifest for support.
6. Follow Valve's review requirements before switching the correct app's default branch or opening access. For rollback, stop expansion, restore a known-compatible build ID in Steamworks and validate saves and server compatibility again. A depot rollback does not reverse Maincloud migrations, stats or cloud saves.

## Steam Input and Deck

Use [Steam Input gamepad emulation](https://partner.steamgames.com/doc/features/steam_controller/steam_input_gamepad_emulation_bestpractices) so the game's existing per-seat bindings, analog throttle, look curves and rumble remain the single input path. In each app's controller configuration, publish a recommended **Gamepad** template for Deck and supported controllers. Retain analog triggers, joystick movement on the left and joystick camera on the right. Keep D-pad, stick clicks, face buttons, shoulders, View and Menu one-to-one. Avoid mapping mouse or keyboard actions to the default sticks. No Steam Input action manifest is used.

| Check | Expected on a fresh layout |
| --- | --- |
| First launch | Navigate by D-pad, A confirms and B returns. On Deck focus editable text and check the floating Steam keyboard. Open the Steam overlay and return without a stray confirmation. |
| Flight School | RT/LT change speed progressively. LB sustains the gun, RB fires the selection, D-pad left/right cycle, A jumps, B boosts and X drifts. Check [all assignments](CONTROLS.md). |
| Couch match | One pad is P2 alongside a keyboard. With two pads the first is P1. Check Steam controller order, independent bindings, disconnect and reconnect. Each physical device should appear once. |
| Device labels | With a DualSense and an Xbox pad, check both join keys on the title screen. In the Garage verify Cross on Sony and A on Xbox. Test native USB and Steam Input separately. Where Godot exposes a Steam Input or XInput slot, the Steam build requests the underlying controller family from Valve. A wrapper can hide it. Choose **Settings → Pad P1 / Pad P2 → Button Prompts** to correct one controller. |
| Handheld | Test 1280×800 and 1280×720, HUD, split-screen and social panel readability, Performance graphics, audio, battery, frame pacing and keyboard dismissal. Test dock/undock, sleep and resume during both a local match and a live room. The online clock keeps moving. |

Use Valve's [Deck review checklist](https://partner.steamgames.com/doc/steamdeck/compat) before claiming support. This pipeline ships Windows binaries only. Actual Deck compatibility, glyphs, text input, performance and a Verified rating require hardware and Valve testing.
