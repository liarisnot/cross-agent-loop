# Plan review 2: `docs/features/light-cycle/plan.md` (round 2)

Target: the plan after the plan-1 fixes (4 phases, 13 tasks). Built from `reviews/raw/light-cycle-p2-cm.md` and `reviews/raw/light-cycle-p2-ir.md`.

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| light-cycle-p2-cm | comprehension | cursor/composer-2.5 | none |
| light-cycle-p2-ir | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |

No blockers. Readiness checked all 23 round-1 fixes against the code and confirmed them. Every finding below was fixed in the re-imported plan (4 phases, 15 tasks). None were dismissed.

## Majors
1. The `test` subcommand's sandbox plumbing had no home. `Get-VerifySandboxProcessStartInfo` and `Get-DelegateSandboxJsonFromStdout` now move to WorkGuard (deviation 3). The start-info function leaves out `-Feature` when the name is empty, because the design runs light-cycle tests without `-Feature`. (ir 1)
2. The review fixtures were used by `cycle-core` but owned by `cycle-schemas`. Content assertions were added to the schema task, and the record task may fix a malformed fixture in place. (ir 2)
3. `cycle-core` and `cycle-test-merge` were over budget. They are split along their seams: `cycle-state` / `cycle-record` and `cycle-test` / `cycle-merge`. (ir 3)
4. The `scripts/test.ps1` candidate assertion now reads the runner's text instead of running it. (ir 4)
5. The design's P4 gate (`bench.py usage`) can't run in the sandbox. It is declared as deviation 5 and is now a lead host step at sign-off. (ir 5)
6. The prose tasks' acceptance commands now check the template, SKILL.md and test-plan contents. (ir 6)
7. The routing exclusions now cover every phrase against every non-owner description. (ir 7)
8. The as-built notes go in the design doc at sign-off. (cm 1)
9. The interim contract for `test` and `merge` before they are built is now `not implemented`, with exit 1. (cm 2)

## Nits (fixed)
10. The worktree "dirty" rule and the exclude for hand-built worktrees (ir 8). `exitCode` can be null (ir 9). An `Import-WorkGuard` helper (ir 10). The bench test pins `LOCALAPPDATA` (ir 11). The merge refusal text and `stop.reason` (ir 12). A pointer to the merge failure code to copy (ir 13). The expected answer to the extra-callee search is none (ir 14). No Slow tag on routing tests (ir 15). The live-skill rule's wording (cm 3). The host run is described in place (cm 4). Check-in mode is defined by the gate, not the plan (cm 5, no change needed). How the doctor rules are built (cm 6).
