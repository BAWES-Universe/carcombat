# Junkyard Heat for Windows

## Install once

1. On Windows 10 or 11 x64, download **Junkyard-Heat-…-Setup.exe** from the person running the game night or from the [latest published release](https://github.com/BAWES-Universe/carcombat/releases/latest). Both players should use the same version. You can check yours in the bottom right of the title screen.
2. This build is unsigned. Only run a copy from a trusted source. You can compare the result of `Get-FileHash .\Junkyard-Heat-0.9.0-Setup.exe` in PowerShell with the sender's SHA256SUMS.txt. If Windows security policy prevents installation, ask the machine owner.
3. Close the game, double-click Setup and select **Install**. It installs for your Windows account under `%LOCALAPPDATA%\Programs\Junkyard Heat`. Leave **Launch Junkyard Heat** checked and press **Finish**. Later, double-click the desktop icon or use the Start menu.
4. For a portable copy instead, download the **win64.zip**, right-click it and choose **Extract All**. Open the new **Junkyard Heat** folder and run **Junkyard Heat.exe**. Keep the PCK and the other files together.

You need neither Godot nor a SpacetimeDB login to play. **Play** works offline. **Online** requires a running module. The Windows game starts fullscreen. Switch to windowed in **Settings** and try **Performance** for split-screen or a slower GPU. Update your graphics driver if startup fails.

![PlayStation settings, seat assignments, playlists and Heatball kickoff](evidence/windows/controls.jpg)

The top row uses the PlayStation prompt override. The lower row shows the installed Windows game under Wine.

## Play with controllers

1. Connect each DualSense with a data-capable USB cable. For Bluetooth, disconnect the cable, hold Create and PS until the lights flash, then choose **Settings → Bluetooth & devices → Add device → Bluetooth** in Windows and select the controller. Repeat for the other pad.
2. Use the D-pad to navigate, Cross to select and Circle to go back. The title footer counts connected controllers. Press **Square** or **H** there for controls and current seat assignments.
3. Choose **Play → Couch Duel** or **Couch + Bots**, then an arena. For soccer choose **Heatball → Versus** or **Co-op**. With two pads connected before the match, the first is P1 and the second P2. One pad in split-screen belongs to P2 while P1 uses the keyboard. A single pad in solo play drives P1.
4. Press **Options** to pause. Disconnecting a driver's controller pauses local play. Reconnect it and resume. An online match continues during the menu or a controller disconnect. You can use the keyboard to keep driving.

| Default | DualSense |
|---|---|
| Accelerate / brake or reverse | R2 / L2 |
| Steer and pitch in air | Left stick |
| Jump or flip / boost / powerslide | Cross / Circle / Square |
| Primary / rocket / special | L1 / Triangle / R1 |
| Previous / next special | D-pad left / right |
| Target or ball camera | R3 |
| Buy armor / speed / firepower in combat | D-pad up / down / L3 |

**Settings** lets you remap buttons, set rumble strength, toggle the lightbar and force PlayStation prompts. The game uses Godot's standard controller interface. Rumble and LEDs depend on the device, driver and connection. If the count is wrong or prompts show Xbox buttons, try USB, close controller translation software or Steam Input for this game, then reconnect. Windows' **Set up USB game controllers** panel can confirm that each physical pad appears only once.

## Host and join

1. The owner must publish the matching database once. Send your friend the same Setup file or a download link to it. The server ZIP stays with the owner.
2. On the host PC, open **Online**. Keep the generated driver name, use **Roll**, or type one. Choose **Dust Crown** (2–32 on Wafra, 2–16 on smaller maps), **Free For All**, **Teams** or **Bounty**, then choose an arena. Select **Host Room**.
3. While the lobby is open, click the room code or press **Square** or **C** to copy it. Send the whole invitation including any leading zeros to your friend. Codes identify public rooms. Anyone can find a public lobby.
4. Your friend opens **Online**, enters the digits using the controller keypad or keyboard, or uses **Paste** or **Ctrl+V** for the full invitation. Select **Join Room**. The host's arena and rules load automatically. If you used a custom database, paste the entire `database/000123` invitation.
5. Choose cars using left/right. Both players select **Ready** with Cross or Enter. Wait for the countdown. The first 12 seconds of live play, or 20 seconds in Dust Crown on Wafra, allow driving only. Online is one driver per PC. Heatball, Couch Clash and 965 Rush are local playlists.

6. After the match, choose **Rematch**. The host opens a new lobby. Guests have a 45-second search window for the same host. Wait for everyone before readying up. A new code also works.

**Find Open Game** searches the selected arena and mode without a code. A wrong code never sends you to a different room. If a match already started, ask for a fresh lobby. If you cannot connect, check that both copies use the same version and the owner published the module. **Online → Server → Maincloud → Save** restores the shipped endpoint. **Local** is for developers running their own local instance.

![Installed Windows game from the title screen to a two-driver match](evidence/windows/room.jpg)

These are screenshots from the installed game under Wine. These earlier captures predate the Dust Crown playlist and updated lobby. The lobby and match used a temporary local SpacetimeDB server with a second game client.

## Database owner only

This is a separate, one-time setup for a new server. The game build, installer and release workflow never publish or log in.

1. Extract the matching **Maincloud.zip**. Install the free [SpacetimeDB CLI](https://spacetimedb.com/install). The command syntax was checked with 2.18.0.
2. Open PowerShell and run `spacetime login`. Sign in through the browser with your own account. Keep all credentials private.
3. In the extracted folder, double-click **Publish Maincloud.cmd**. Verify the destination and press **Y** only when ready to publish. This targets **junkyard-heat** at `https://maincloud.spacetimedb.com` and disallows deleting existing data. Review CLI prompts. Stop if a migration or breaking change needs review.
4. Confirm that **Online → Host Room** displays a code. Use the same published database when updating the game. Plan migrations and backups separately before changing server schemas.

If the name is taken, follow **READ ME.txt** inside the owner ZIP to publish a unique name. On the host PC, choose **Online → Server → Maincloud**, change **Database** and **Save**. Copy the lobby invite as usual. Friends who paste it need no manual server setup.

## Build from source

1. Download and extract a source checkout to a short path such as `C:\src\jh`. Use the Windows release branch or a release tag that includes this guide.
2. Install [Python 3.10+](https://www.python.org/downloads/windows/) with its launcher. For the installer also install [NSIS 3](https://nsis.sourceforge.io/Download) with its default components. Both tools are free.
3. Double-click **Build Windows.cmd** at the project root. Press **1** for setup and portable or **2** for portable only. The first run needs internet and several GB of free space. The script verifies the official Godot 4.6.3 editor and export templates by SHA-512, caches them under `.release-cache`, imports a clean staging project, checks metadata and boots the exported pack before packaging.
4. Open **build → dist**. **SHA256SUMS.txt** lists this run's game packages. If a step fails, read the console and the corresponding `build/*.log`. Only distribute files from a successful build.

The command-line equivalent is `py -3 tools/release/build.py`. Add `--portable-only` to skip NSIS, or `--database my-public-name` to bake in a different Maincloud name without editing source. Linux x86-64 builders can use `python3` and `makensis` with the same arguments. On Linux the release boot check uses the Linux runtime and the exact Windows PCK. A Windows build checks the actual Windows executable.

For a matching server bundle, install stable Rust and run these from the repo root in PowerShell.

```powershell
rustup target add wasm32-unknown-unknown
cargo test --manifest-path server/carcombat/Cargo.toml --locked
cargo build --manifest-path server/carcombat/Cargo.toml --locked --release --target wasm32-unknown-unknown
py -3 -B tools/release/server_bundle.py
```

## Updates and releases

- **Players** can open **Controls → Releases** for published updates. Close the game. Run the newer installer over the old one or extract the portable ZIP into a fresh folder. Settings, times and local online identity live in `%APPDATA%\Godot\app_userdata\Junkyard Heat`. Uninstall through **Installed apps**. User data stays on disk. Keep the `online` directory private.
- **Maintainers** set `config/version` in `project.godot` to a new `X.Y.Z`. This drives the title, executable, installer and filenames. Build from a tested commit. Check fresh install, upgrade, both controllers, a complete local match and two Internet clients against the intended database.
- **Windows release** in GitHub Actions builds artifacts for testing. A push of a matching version tag such as `v0.9.0` builds both packages and the server kit and creates a **draft** GitHub Release. A wrong tag fails. The workflow needs permission to write releases only for that final tag job. Review the download names, checksums and release notes before publishing. The current source preview has no public release until a maintainer publishes one.
- For a manual release, create a draft in **Releases** from the tested version tag, attach the two game packages and SHA256SUMS.txt, and include the owner kit if wanted. Share the published [release page](https://github.com/BAWES-Universe/carcombat/releases/latest) with friends. No automatic downloads, background updater or embedded credentials are needed.
