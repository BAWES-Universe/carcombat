# CI

**Live.** `.github/workflows/verify.yml` runs on every push to `feat/integration` and every PR into it
(plus manual `workflow_dispatch`).

## What it enforces

| Step | Enforced? | Notes |
|---|---|---|
| import gate | yes | imports resources and GDScript classes |
| `logic_test` | yes | exit code = failing assertions, including top speed |
| `devtools_test` | yes | save/reload round-trip |
| `combat_test` | yes | impulse, damage, kill < 30 s, respawn, AI pursuit, wall containment |
| pickup, handling, UI, map and net | yes | arena, combat, interface and network regression tests |
| controller seats, pad prompts, rooms and friends menu | yes | simulated devices, prompt remapping, invite validation and menu navigation |
| `brawl_test` | **no — informational** | 45 s soak; measured kill counts on identical commits were 2, 12, 4 and 6 against a `>= 3` threshold, so it fails ~1 run in 4 for reasons unrelated to the change. Uploaded as a log, not enforced. |
| `shot` / `overview` captures | yes | Compatibility (`opengl3`) under `xvfb`, no GPU on the runner. PNGs uploaded as artifacts. |

Artifacts: `verify-<sha>` with `shot.png`, `overview.png` and the suite logs. 25-minute job timeout.

## Run the same checks locally

```bash
tools/ci_local.sh           # PASS/FAIL per check, exit code = enforced failures
tools/ci_local.sh --keep    # keep shot.png / overview.png / logs.*.txt
GODOT=/path/to/godot tools/ci_local.sh   # non-default binary
```

The local run also checks playlist, pause, Bounty, Clash and Rush. Keep the shared checks in sync.

See the [Windows release guide](../WINDOWS.md) for the separate x64 build, exported game
boot test, packaging checks and matching server bundle. The release workflow only creates
drafts on matching tags. It never publishes to Maincloud.

## Notes

- CI and the Windows tools use Godot `4.6.3-stable`.
- The runner has no GPU, so Forward+ effects (SSAO/SSIL/SSR/volumetric) are **not** exercised here.
  That needs the owner's machine — `docs/GPU-CHECKLIST.md` and issue #16.
- Making `brawl_test` deterministic (seeded RNG, fixed spawn order) is what turns the last
  informational step into an enforced one.
