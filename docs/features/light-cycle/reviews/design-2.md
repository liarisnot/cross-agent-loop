# Design review 2: phase-9 re-check of `docs/designs/light-cycle.md`

Target: `docs/designs/light-cycle.md` at `77ed8a0` (lines 1–717), after the design-1 fixes. Phase 9 only (re-audit `d2: phase 9`, requested by the author), run 2026-12-08.

| Run id | Persona | Agent/model that ran | Fallbacks |
|---|---|---|---|
| light-cycle-d2-ir-p9-r1 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |
| light-cycle-d2-cd-p9-r1 | codebase_details | agy/gemini-4-neon-medium | none |
| light-cycle-d2-sy-p9-r1 | style | cursor/glm-5.2-high | none |

Built from `reviews/raw/light-cycle-d2-*.md`. All findings were fixed in `d51d14b` and the commit after it, except one, which is logged as dismissed.

## Blockers (all fixed)

1. **Moving the path functions breaks the existing tests.** (ir 1, cd 1) `feature.Tests.ps1`'s `path rules (unit)` block loads them from `feature.ps1` with `Get-FeatureFunctionScript`. Fixed: file 4 imports them from `WorkGuard.psm1`.
2. **The doctor rule and its count assertion are tied to P1, but the script arrives in P2.** (ir 2, cd 2) Fixed: the doctor rule and its test moved to P2; the count is 3 when `light-cycle.ps1` exists.
3. **No machine contract for `cycle.json`, `files.json`, the summaries or the worker worktree path.** (ir 3, cd Major) Fixed: full JSON shapes with nullability, `workerWorktree`, `title`, and `runs[].commit` per step.
4. **`test` outcomes are mapped only for the happy path.** (ir 4, cd Major) Fixed: a [Test outcomes] table. `environment-missing` and `sandbox:` errors store nothing and leave the phase unchanged. `timeout` and a non-zero exit are failed tests. The test command is wrapped with `New-TaskTestWrapper` and read with `ConvertFrom-DelegateSandboxResult`.
5. **`stop` on a corrupt record conflicts with the schema.** (ir 5) Fixed: a defined rebuilt record with nullable fields, and `stop` creates `<work>` for its lock.
6. **`record` on failed launches.** (cd 3) Fixed: a launch that never started is not passed to `record`. A run that started and failed is stored with `ok: false`, with no phase change and no new id.

## Majors (all fixed)

7. `merge` and `record` were not mutually exclusive. Fixed: lock order (repo, then cycle), and `feature.ps1 new` takes the repo lock before its checks. (ir 6, cd)
8. Review worktrees leaked on the clean path. Fixed: each review is cleaned up right after its `record`. (ir 7, cd)
9. The verdict grammar was undefined. Fixed: exact regexes, criterion names, precedence, and a fixture per case. JSON reviewers put the table in `paraphrase` and the feature line first in a Blocker description. (ir 8, cd)
10. Run-folder counting matched by prefix and survived across cycles of the same name. Fixed: exact folder names; `start` refuses existing folders; the cap stops at `record`; the skill reads `runsLeft` before each launch. (ir 9)
11. No literal `light-cycle.ps1` invocation. Fixed: the command form, `-Repo` and `-Name` on every call, and `Resolve-Repository`. (ir 10)
12. The commit title was not defined. Fixed: the first line with `#` removed, cut by `Limit-CommitMessage`, stored by `approve` and used by both commits. (ir 11)
13. "Drop the cycle" left a branch that blocks the name. Fixed: the lead gives the removal commands and says when the name can be reused. (ir 12)
14. Tests in the sandbox need Pester's test registry off, and `scripts/test.ps1` skipped the new suite. Fixed: gates use `scripts/test.ps1 -Path`, and file 20 adds the folder. (cd)
15. Worker worktree check missed untracked files. Fixed: `Test-MergeBlockingPorcelainLine`. (cd)
16. Style: "It is rare", "never goes far past 8", "is worth". Fixed. (sy 1, 2, 5)

## Nits (fixed unless noted)

17. Output-field wording (ir 13). `files.json` path rules now have one owner, the script (ir 14). The README "two permission rules" sentence (ir 15). Failed launches and `nextRunId` (ir 16). The wrong "D13" reference (cd). The Key Decisions line comes before the brief copy (cd). "About" before a numeric range, and the overview's term (sy 3, 6).
18. Dismissed: sy 4, two "about" hedges in the 2026-11-12 sentence. `docs/HANDOFF.md` records those figures as approximations.
