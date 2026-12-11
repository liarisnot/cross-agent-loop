# Plan review 1: base-branch

Target: `docs/features/base-branch/plan.md`, 16 tasks in 5 phases. After this review the plan was re-imported with every fix.

## Lens runs

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| base-branch-p1-cm | comprehension | cursor/composer-2.5 | none |
| base-branch-p1-ir | implementation_readiness | cursor/grok-4.7-high | none (pinned: Cursor's "other models" pool, which covers DeepSeek and GLM, is used up until 2026-12-14) |

Raw reports: `reviews/raw/base-branch-p1-cm.md`, `reviews/raw/base-branch-p1-ir.md`.

## Findings and fixes

### Blockers (fixed)

1. **`deliver` could not use the test fixture** (ir). `fake-delegate.ps1` requires `-Worktree`, and it was not in the task's files. Fixed: the fixture is added to `deliver`, which must accept the `-Base <sha>` call and keep the existing users green.
2. **`cycle-prose` would fail a routing test it cannot fix** (ir). The phrase table reads the feature skill's description. Fixed: `cycle-prose` depends on `feature-prose`, which adds the exact description phrases and keeps the existing ones.

### Majors (fixed unless marked)

*   Result shapes pinned: `new` gains `base: "main"`, and `feature.json` stays byte-identical. Status with no base branch gives empty `bases` and `contradictions` (ir).
*   Abandon and finish cases, each with its own assertion, plus the exact other-worktree error string (ir).
*   Exact strings: `<place>`, merge in progress on the base, `merged-without-signoff`, the no-feature reconcile result, ordinal order for `check-push`, light-cycle merge check 1, and the CUJ 4 line written into both briefs (ir; cm #5).
*   `deliver` takes the snapshot of unadopted docs before the merge (ir).
*   The `New-BaseBranchRepo` signature is pinned in `base-readers` (ir).
*   Schema tests: `target` pattern cases, and one status sample holding every new shape (ir).
*   Task filters: every WorkGuard task runs the export-list test; `commit-file` runs the Describes of `Invoke-FeatureCommit`'s callers; `hooks` is a named Describe with each case listed; light-cycle `target` cases run inside the filter; an unresolvable covered sha has its own test (ir).
*   The design file 17 test (no sibling task ids after a base merge) goes to `finish-abandon`. The speed fixture and its fallback go to `status-base` (ir).
*   `doc-claims` now runs after `finish-abandon`, since both edit `feature.ps1` (cm #4). `docs` now runs after `main-literal` (cm #3).
*   The plan summary says what "file N" and "site N" mean (cm #6), and records the move of `hooks.Tests.ps1` to phase 4 as a second deviation (ir nit).
*   `main-literal` allow-list (ir). **Part dismissed:** the brief fixes the categories and the one-line-per-entry rule, not the regexes, because the code they match is written in phases 1–4.
*   Prose tasks' tests (cm #2). **Part dismissed:** `feature-prose` now runs the routing tests; the rest is the lead's diff review.

### Nits

*   Fixed: the sample file is named; phase 1's gate includes the light-cycle tests; `-Base main` is an exception in the resolver; the sandbox `-Base` is the tested commit (cm #10).
*   Dismissed: cm #1, #7, #8, #9 (see decisions.md).

## Dismissed (logged in decisions.md)

comprehension p1 #1, #2 (part), #7, #8, #9; implementation_readiness p1 main-literal (part).
