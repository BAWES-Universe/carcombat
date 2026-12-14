# Steam progression and saves

**Spacewar (480) and portable builds keep local saves.** They never post achievements, statistics or times or enable the friends standings. Use the local test below before receiving a Junkyard Heat AppID. Test Steam features under an owned app after configuring Steamworks. Repeat the setup separately for a Playtest app where supported.

[Verified Steam accounts](STEAM_ACCOUNT.md) use a separate server career for online level, XP and unlocks. Keep that service's credentials out of Auto-Cloud.

## Steamworks partner setup

Use [stats.json](../steam/stats.json) as a manual entry worksheet. The first string for each achievement is the display name and the second is its description.

1. Under [Stats & Achievements](https://partner.steamgames.com/doc/features/achievements), create the five **INT** stats with the exact API names. Set by Client, increment only, initial and minimum 0, maximum 9,999,999. Leave Max Change unset so a previously earned career can sync.
2. Create the nine achievements with the worksheet IDs, names and descriptions. Set by Client, visible, no progress stat required. Generate 256×256 RGB icons with Godot 4.6.3. Replace the output argument with an absolute path on your PC.
   ```powershell
   godot --headless --path . -s tools/steam_badges.gd -- "C:\JunkyardHeat\Badges"
   ```
   Upload each `JH_*.png` and matching `JH_*_locked.png`. The sheet shows unlocked badges on the left and locked ones on the right. Source art is original CC0. See [credits](../assets/CREDITS.md).

   ![Nine achievement badges with their locked variants](evidence/steam/achievements.png)

3. Create the three [leaderboards](https://partner.steamgames.com/doc/features/leaderboards) using the worksheet board IDs. Select **Ascending**, **Time Milliseconds**, client writes, community reads. Display names can be “965 Rush / Shuwaikh Port”, “965 Rush / Souq After Dark” and “965 Rush / Mutla Ridge”. Missing boards are never auto-created. A sort or unit mismatch prevents uploads. Use new IDs if course geometry or timing changes.
4. Configure Cloud as below. Publish the partner configuration and test on private builds first. Revisit store feature flags after testing.

### Steam Auto-Cloud

Under [Steam Cloud](https://partner.steamgames.com/doc/features/cloud), set a per-user quota of 4 MiB (4,194,304 bytes) and eight files. Start with developer-only testing. Use normal launch and exit sync. Leave Dynamic Cloud Sync off because an active game holds its Driver Pass in memory.

Use four Windows **Auto-Cloud** entries with root `WinAppDataRoaming`, recursion off and the same subdirectory. In that field replace `APPID` with the decimal application number. Keep Valve's `{64BitSteamID}` token literal.

```text
Godot/app_userdata/Junkyard Heat/steam/APPID/{64BitSteamID}
```

| File pattern | Content |
| --- | --- |
| `driver_pass.cfg` | Driver Pass, paint, chapters, records and keepsakes |
| `rush_1_shuwaikh.bin` | Port best time, splits and ghost |
| `rush_1_souq.bin` | Souq best time, splits and ghost |
| `rush_1_mutla.bin` | Mutla best time, splits and ghost |

Use these **four literal patterns only**. Never sync the full Godot folder. Settings, endpoint, credentials, controls, diagnostic logs, machine-specific files, migration markers, backups and temporary writes stay on the device. The Windows depot on Deck uses the Windows paths via Proton. A future native Linux depot will require a corresponding root override.

### How it behaves

- On first launch with an owned AppID and valid Steam ID, saves move into that app and account's directory. An empty directory can import a copy of legacy career and valid times. The first importing Steam account claims this legacy profile locally. Its original files remain untouched. A populated synced directory takes priority over legacy data. Changing Steam accounts switches careers. Running without the SDK uses the older local profile.
- The game stages new saves beside the destination and renames them after writing. It keeps one local career backup at launch and after saved rounds. On startup an unreadable Steam career is archived as `driver_pass.cfg.damaged-<time>` and the local backup is restored if present. With no backup the career starts blank. For recovery, fully close the game and preserve the entire affected account directory before restoring a known good career. Resolve cross-device conflicts in Steam's sync dialog. There is no attempt to merge divergent careers.
- Every committed Driver Pass result, including eligible online results, uses the game's existing settlement rules. A Rush personal best counts as a win. Couch Clash shares the signed-in profile. The game reconciles cumulative counters and already earned milestones after receiving the correct account's stats at startup and after saved results. It never intentionally decrements Steam totals. Missing stats or failed stores retry at a later result or launch. Stats follow the current career, so rolling back a save can leave Steam totals ahead until the career catches up.
- The boards compare personal bests. Only integer milliseconds leave the game via leaderboard submissions. Ghost samples stay in the save. Each qualifying run must contain every ordered split and match the finish clock. The client sends KeepBest, serializes requests, caps upload attempts at ten per 601 seconds per session and retries outstanding local bests at a future result or launch. The 965 Rush finish screen shows global ranks among returned friends, up to five times including yours when available, and your gap to the fastest friend. No action or wait is required to retry the stage.
- Treat these as **casual** comparisons. Client-side saves and client-writable leaderboards can be edited. Avoid using these results for prizes or ranked matchmaking. A competitive leaderboard would require independent run validation and trusted server submissions.

![965 Rush finish screen with synthetic Steam friend names and times](evidence/steam/rush.jpg)

The screenshot is an in-engine UI check with synthetic results. It does not demonstrate live Steam service access.

## Checks before public release

Run `godot --headless --path . -s tools/steam_progress_test.gd` after the initial Godot import. It uses a temporary folder and a simulated API. Expect one warning during deliberate corruption and recovery. The separate `tools/rush_test.gd` drives the three real courses.

1. With two friends on an owned app, complete Shuwaikh in 965 Rush. Verify both players' times and actual global positions after the second finish. Improve one best, run slower, and verify only the improvement persists. Check the in-game gap, an empty board, and an offline retry.
2. Win a clean Night duel and finish a Cup. Confirm counters and unlocks in Steam, close the game, then relaunch and check that totals stay constant. Earn a result offline and verify reconciliation after reconnecting and relaunching.
3. Fully exit on Windows and wait for Steam to finish syncing. Confirm only the allowlisted files in Steam's cloud log. Launch on Deck, compare the career and race the saved ghost. Change a paint finish, exit, let sync finish and check the return trip. Change accounts on one PC to verify isolation. Test a conflict on disposable saves before enabling Cloud publicly.
