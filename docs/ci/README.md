# CI

**Live.** `.github/workflows/verify.yml` runs on every push to `feat/integration` and every PR into it
(plus manual `workflow_dispatch`).

## What it enforces

| Step | Enforced? | Notes |
|---|---|---|
| import gate | yes | fails on any `SCRIPT ERROR` / `Parse Error` |
| `logic_test` | yes | exit code = failing assertions; top speed must stay 140–155 km/h |
| `devtools_test` | yes | save/reload round-trip |
| `combat_test` | yes | impulse, damage, kill < 30 s, respawn, AI pursuit, wall containment |
| `brawl_test` | **no — informational** | 45 s soak; measured kill counts on identical commits were 2, 12, 4 and 6 against a `>= 3` threshold, so it fails ~1 run in 4 for reasons unrelated to the change. Uploaded as a log, not enforced. |
| `shot` / `overview` captures | yes | Compatibility (`opengl3`) under `xvfb`, no GPU on the runner. PNGs uploaded as artifacts. |

Artifacts: `verify-<sha>` with `shot.png`, `overview.png` and the four logs. 25-minute job timeout.

## Run the same checks locally

```bash
tools/ci_local.sh           # PASS/FAIL per check, exit code = enforced failures
tools/ci_local.sh --keep    # keep shot.png / overview.png / logs.*.txt
GODOT=/path/to/godot tools/ci_local.sh   # non-default binary
```

`tools/ci_local.sh` and the workflow are the same order with the same pass/fail meaning. Change one,
change the other in the same PR.

## Notes

- CI pins Godot `4.4.1-stable` (downloaded and cached). The owner's Windows editor is the 4.4 line;
  both open the same project.
- The runner has no GPU, so Forward+ effects (SSAO/SSIL/SSR/volumetric) are **not** exercised here.
  That needs the owner's machine — `docs/GPU-CHECKLIST.md` and issue #16.
- Making `brawl_test` deterministic (seeded RNG, fixed spawn order) is what turns the last
  informational step into an enforced one.
