# Player support and recovery

Open **Settings → Display + Support**. A single D-pad Up from the graphics presets reaches it. A or Cross selects a button. B, Circle or Escape goes back one screen. Keyboard arrows and Enter also work.

## First things to try

| Problem | Try |
| --- | --- |
| Camera shake, rumble or missed radio lines | **Reduce Motion + Vibration** reduces camera effects, stops rumble and turns on driver captions. Each preference remains individually adjustable in Settings. |
| Uneven frames, fan noise or battery drain | Cycle **FPS Limit**. Try 30 on a 60 Hz screen, 40 at 80 Hz, 45 at 90 Hz or 60 at 120 Hz. Use a single limiter when possible. Drivers, V-sync, SteamOS and engine launch flags can impose other limits. |
| Display trouble after changing settings | Choose **Safe Display**. This saves windowed mode, Performance, a 60 FPS cap and V-sync. Start a new match to apply arena detail. It preserves controls, audio levels and career progress. |
| Accidental reset | One press arms **Reset Defaults**. Move away or wait five seconds to cancel. Confirming resets local settings including bindings. Career progress is separate. |
| Save failed | Check disk space and write access to the game’s user data. Back up a damaged settings.cfg before renaming it with the game closed. This file can contain private online settings. |

If the game cannot reach Settings, open **Steam → Library → Junkyard Heat → Properties → General → Launch Options** and temporarily enter this line.

```text
--windowed --rendering-method gl_compatibility --rendering-driver opengl3 -- --safe-display --quality=performance --no-post
```

This requests the OpenGL renderer, windowed mode, a 60 FPS cap and lighter effects for this launch. It requires a compatible graphics driver. Choose **Safe Display** to save a conservative setup, quit, remove those launch options and try again.

## In-game graphics benchmark

On the **title screen** of the full game or demo, open **Settings → Display + Support → Run Benchmark**. With a controller, press Up from the graphics presets, A or Cross to enter Support, then Down three times. The run takes about 35 seconds plus map loads. Keep the game in focus at one resolution. Back or Escape cancels. Resizing or switching away invalidates the run. This option is unavailable in a match.

Four scenes use the Wafra orchard, pivot farm, Jal escarpment and canyon cameras. Each samples four seconds after a 1.2 second warm-up. Reduced Motion holds each camera still. The last 12 seconds follow a seeded local eight-car AI fight in Safat. Timing and the fight itself can vary. The scenes run one at a time with your selected preset, foliage, terrain, cap and sync. They award no progress.

**Copy** shares nothing until you paste the result. **Save File** writes `Junkyard-Heat-benchmark.txt` under the local support folder and replaces only the previous benchmark file. **Open Folder** shows that file. These reports include settings, resolution, renderer window size, game canvas size and a recognized graphics model where available. They exclude raw driver strings and account identifiers. If the model is missing, include it manually.

- Average FPS uses measured frames divided by wall time. P50, P95 and P99 describe frame intervals. A P95 of 33 ms means at least 95% of measured frames took 33 ms or less. Worst is the single slowest frame. >50 counts frames over 50 ms.
- Load measures from scene construction until the next frame, including the initial draw. Subsequent cuts on the same map have no separate load. There's no screenshot readback during measurement. The numbers include game logic, driver overhead, V-sync and external frame limiters. They do not isolate GPU time.
- Repeat at the same settings before comparing runs. Label cold and warm runs separately. Software rendering is useful for functional checks only. The benchmark cannot certify Steam Deck support, a 32-player lobby, actual panel presentation times or a particular GPU.

For Windows and handheld release checks see the [hardware matrix](GPU-CHECKLIST.md).

### Functional checks in Godot 4.6.3

The [title-screen capture](evidence/steam/benchmark-start.jpg) shows simulated D-pad navigation to **Run Benchmark** in a 1280 × 800 Linux window. The game canvas is 1280 × 720. A shared machine running Mesa llvmpipe could not finish that full controller test before its time limit. Physical controllers, Deck, Windows drivers and hardware frame rates still need testing.

A separate [results capture](evidence/steam/benchmark-results.jpg) used a direct launch into the benchmark at 640 × 360 with the Performance preset and OpenGL. All five sections produced samples, all three map loads were recorded and shutdown completed without resource warnings. This software driver could not change V-sync. The run exercises the UI and sampling path only. Its tiny sample counts and heavy CPU contention make performance comparisons meaningless. It exposed a stale startup texture size in the text report. The report now reads the texture size at completion, a change still to verify on hardware.

### Audio shutdown

We reproduced the exit warning on Linux with the dummy audio driver. The test started 16 simultaneous voices alternating `boom_lights.ogg` and `tell_hero.wav`, waited two frames and queued their parent for deletion. With `--headless --verbose --fixed-fps 60`, quitting two frames later left resources in use in **6 of 6** runs. Verbose logs identified the WAV, the Ogg stream and its packet sequence. The mixer can take longer than two simulation frames to retire these voices.

Window close and menu quit now free the scene and wait for the next audio mix and main-thread cleanup. The mix wait times out after 400 ms if a device stops responding. The same stress test using this path left resources in use in **0 of 18** runs. This addresses one reproducible source of the warning. Check fresh logs on each platform, especially after device removal.

Run `godot --headless --verbose --fixed-fps 60 --path . -s tools/audio_test.gd -- --audio-test` to check gameplay audio and verify that both live playback objects are released during shutdown. Look for `AUDIO_DONE fails=0` and check the output after it for any warnings from the engine.

## Reporting a problem

1. After an unexpected exit, relaunch the game. Open **Display + Support**. A gold **Session Interrupted** heading indicates an unclean exit.
2. Review the last interrupted session or switch to the current session. **Refresh** updates the preview. A forced quit or power loss can also leave an interrupted session.
3. Choose **Copy** and paste the preview into your support request. Or select **Save File → Open Folder** and attach only `Junkyard-Heat.txt`. Saving again replaces this file. On a handheld the file manager may require desktop mode.
4. Add what you did immediately before the problem, whether it repeats, the type of controller, and whether you were hosting, joining or playing locally. Keep room codes, identities, logs and account files private.

The game never uploads this report. Its preview includes the game and Godot versions, OS family, known graphics vendor and renderer, window size, graphics preset, sampled FPS and cap, map and mode, Steam and Deck status, pad count, and error counts. The first recognized script error may include an approved game script name and line number. Unknown text is discarded. The report excludes account IDs, driver names, raw messages, paths, server addresses, launch arguments, save contents and network tokens.

### Files and limits

The folder is `user://support/` in Godot. Standard Windows installs use `%APPDATA%\Godot\app_userdata\Junkyard Heat\support\`. On Linux use `$XDG_DATA_HOME/godot/app_userdata/Junkyard Heat/support/` or `~/.local/share/godot/app_userdata/Junkyard Heat/support/`. A Windows build under Proton uses its Windows prefix.

- The exported client writes one small local `session.json` at startup, on scene changes and roughly every 30 seconds. It includes a local process ID to avoid overwriting another active client’s session. Clean shutdown removes it.
- On the next launch after an unclean exit, the game replaces `interrupted.json` with the sanitized snapshot. This stays available across clean exits. Only the player’s explicit support **Save File** action creates `Junkyard-Heat.txt`. The benchmark has a separate opt-in file. Close the game before deleting these files.
- Exclude the entire support folder and `settings.cfg` from Steam Auto-Cloud. Sync only the documented per-account career files.
- An interrupted report gives context up to the last checkpoint. It cannot establish why a crash happened. Failures before startup, a full disk, multiple local instances and abrupt shutdowns can leave missing or stale data. A count of zero cannot rule out a crash. This implementation provides no native minidumps, symbolication or automatic incident service.

## Release checks

![Controller focus and report preview in a simulated interrupted session](evidence/steam/support.jpg)

The screenshot shows a **synthetic** interrupted match and script error rendered in Godot on Linux. The Steam state, map, FPS, pad count and error details are fixtures. This image demonstrates the UI only.

Run `godot --headless --path . -s tools/steam_diagnostics_test.gd` with isolated user data. It simulates an interrupted session and pad inputs, verifies redaction, preview and file equality, settings persistence, reset confirmation and clean shutdown. In a graphical test environment add `-- --capture-dir=<existing folder>` to capture the UI with **synthetic** incident details.

Before release, exercise both a clean exit and a forced process exit from an exported build on a disposable profile. Restart and inspect both previews. Test clipboard and file export, private data exclusion, read-only storage, recovery launch options, 1280 × 800 handheld navigation and real V-sync behavior on each supported platform. Keep native symbols for each published build private in case future crash analysis needs them.
