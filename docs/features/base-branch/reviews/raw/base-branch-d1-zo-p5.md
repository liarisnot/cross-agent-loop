<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer persona for a read-only review.The review is a document audit against the Zoom-Out Standard. I'll read the design and the surrounding project context before judging reuse and complexity.The design adds several new helpers and a delivery path. I'll check whether the repo already has equivalents before judging reuse and scope.The design passes the context check. The objective is clear: pieces that are not working software on their own need a long-lived branch the skills can see, and `main` should still receive only a tested increment. The core shape fits this repo. One optional `base` on the feature record, every current `main` rule reads a resolved merge target, `finish` lands on that branch, and `deliver` is the tested `--no-ff` merge into `main`. That keeps the repo-wide lock, avoids an epic record, and matches the rule that `main` gets working software. Rejecting an epic skill, a marker ref, a backlog file, and a remembered "current base" is the right call.

These existing pieces already cover most of the machinery. Reuse them instead of new helpers:

- `Invoke-MergeNoFfOrAbort` already takes `-Trailer` (`skills/feature/scripts/WorkGuard.psm1`).
- `Get-FeatureJsonFromRef` already reads `git show <ref>:<path>`.
- `Test-MergeBaseIsAncestor` already answers the ancestor checks.
- `Invoke-FeatureCommit` already adds and commits named paths on the checkout (`feature.ps1`).
- `Get-OpenCycles`, `delegate.ps1 -SandboxRun`, and the host-run approval path in `stages/build.md` already cover the delivery test.
- `feature new -DesignDoc` and the gap-check headings in `skills/feature/stages/design.md` already adopt an existing design.

## Findings

### 1. Blocker — Two different base-choice procedures

**Affected scope:** "Choosing the base branch"; CUJ 2; implementation item 14 (`skills/brainstorm/SKILL.md`).

**Simplicity rationale:** The architecture says one resolver, `Resolve-MergeTarget`, and gives it four steps: `-Base`, the brief's `Base:` line, the checkout when it is not `main` / `feature/*` / `fix/*`, else `main`. CUJ 2 and the brainstorm task need a different first step: the checked-out feature's recorded base. Item 14 calls that "the same order as new" and then lists the other order. A shared function built from the numbered list commits the next brief to `main` while `feature/worker` is checked out, which is the hole G4 is there to close. `new` cannot hit that case today because it already refuses when a feature is in progress, so the numbered list never grew the step brainstorm needs. One function should take an explicit input for "checkout is `feature/<name>` → that feature's `base`", and both `new -DryRun` and brainstorm approval should call it. The skill prose should stop restating a second order.

### 2. Major — The recorded-base set cannot see the branch it is indexing

**Affected scope:** "Site table" (definition of a recorded base branch); "Done, shipped and base missing" (the `Get-FeatureList` paragraph); G4 and G5.

**Simplicity rationale:** `Get-RecordedBaseBranches` is specified as the only list status, reconcile, `light-cycle`, and the hook read. Its seeds are `base` fields and `Base:` lines on `feature/*` tips and on `main`, plus one extra pass over branches already found. G4 writes the brief onto the base branch itself. After `finish`, a deleted `feature/<name>` leaves `feature.json` on that same branch. Neither of those trees is a seed, so a brief-only branch never shows up in the `main` summary, and the promise that a finished feature whose branch was deleted is still listed as done on its base has no way to find that base. The fixed point only works while a `feature/*` tip or a copy on `main` still names the branch. Seed the set from `docs/briefs/` and `docs/features/*/feature.json` on the branch under query (and on other local branches that are not `feature/*` or `fix/*`). That is the same `git ls-tree` / `git show <ref>:<path>` read `Get-FeatureList` and `Get-FeatureJsonFromRef` already do. A second registry would be the marker file this design already rejected.

### 3. Major — Unadopted design files block delivery of a finished increment

**Affected scope:** "Deliver" step 4; G6; G7; Overview item 4. Contrast with Alternative P.

**Simplicity rationale:** A long-lived base branch is supposed to be delivered many times while later pieces still sit on it as drafts. Briefs with a `Base:` line are claimed, so they do not block. A design file with no `feature.json` and no `Source:` is an unadopted row, and `deliver` refuses while any such row exists. The next piece's design doc is then a hard gate on shipping the increment that is already signed off. Mid-build features were correctly changed to a list on the delivery result, because their commits are not on the base tip. Unadopted docs are the same kind of fact: visible, not part of the tested tree's meaning, and the user's decision. Status rows already make them visible. `deliver` should report them the way it reports `inProgress`, and still merge on a green suite. The tree scan can stay. The refusal is what fights the multi-delivery model. Adoption itself should stay on the paths that already exist: `new -DesignDoc` and the gap check in `stages/design.md`.

### 4. Major — `startSha` and `start-sha-lost` duplicate the start-commit scan

**Affected scope:** "Records"; site table row 11; "Done, shipped and base missing" (`delivery-reverted` sits beside this); implementation items 1, 2, and 4.

**Simplicity rationale:** Membership has to be stored, because ancestry cannot say which branch a feature was cut from. The start commit does not. `Get-XagentMergedTaskIds` already walks `feature/<name>` first-parent history until `feature(<name>): start` and limits the task-trailer range to that commit. A phase-boundary merge of the base branch keeps that commit on the first-parent chain, so the scan still stops in the right place. `startSha` writes a new field onto every new feature, including features whose base is `main`, and adds a reconcile kind for when that copy is no longer an ancestor. Old records keep the scan, so the field is a second mechanism for a lookup git history already answers. Leave row 11 on the subject scan. `delivery-reverted` is the same kind of extra signal: `shippedToMain` is already false when the feature branch is no longer an ancestor of `main`.

### 5. Major — The pre-push hook is a second copy of the undelivered check, and it is installed too late

**Affected scope:** G8; "The `pre-push` hook"; "Detecting a delivery that skipped deliver"; Risks ("The hook blocks pushes…"); implementation items 3, 15, and 21. Alternative S.

**Simplicity rationale:** G8's durable behavior is that reconcile and status report a base branch whose first-parent commits reached `main` without an `Xagent-Delivery` trailer. The hook calls that same check through a new `check-push` subcommand, a tracked `sh` wrapper, a version marker, and four hook states (`installed`, `absent`, `foreign`, `hooksPath`). It fails open when `pwsh` or the script is missing, and `git push --no-verify` skips it. CUJ 4 already says status keeps reporting the contradiction in that case. Install happens only inside `deliver`, so the first hand merge — the push that has never gone through `deliver` — has no hook at all. One function, `Get-UndeliveredBaseCommits`, called from reconcile and status, is the whole feature. The hook, `hooks.Tests.ps1`, and `check-push` are a local speed bump the non-goals already decline to treat as enforcement.

### 6. Nit — A batch object reader, and a second commit path on the checkout

**Affected scope:** NFR "Speed of status"; "The off-checkout commit" step 2; implementation item 1 ("a `cat-file --batch` reader").

**Simplicity rationale:** Nothing in the repo reads objects through `git cat-file --batch`. Status and feature loading go through `Invoke-GitRepo`, `git ls-tree`, and `Get-FeatureJsonFromRef`. A 2-second budget for 30 records is not a measured bottleneck. Add a batch reader only if a status test on that fixture misses the budget. On the checkout path, `Add-FilesToBranch` should call `Invoke-FeatureCommit`. The new code is the detached-worktree path, which tests already use (`git worktree add`, `worktree remove --force`, `worktree prune` in `skills/feature/tests/TestHelpers.ps1`).

### 7. Nit — Name-matching review files into `reviews/adopted/`

**Affected scope:** CUJ 3; "Claims and adoption".

**Simplicity rationale:** `Get-ReviewNumber` only counts `reviews/design-*.md` and `reviews/plan-*.md`, and it already skips `reviews/raw/`. Files elsewhere under `reviews/` do not affect numbering, so a special `adopted/` folder is unnecessary. Status already ignores files outside `docs/designs/` and `docs/briefs/`. Asking the lead to list every base-branch file whose name contains the design's name is a permanent heuristic for a one-time pile of notes. Adopt the design with `-DesignDoc`, as `stages/design.md` does now, and let the user add any review files through the existing `commit-records` path when they want them kept.

### 8. Nit — Altitude in the architecture section

**Affected scope:** "The off-checkout commit" (retry count 3, `.xagent/tmp/commit-<guid>`, `update-ref` compare-and-swap); "The `pre-push` hook" (stdin tuple, "about 25 lines", marker text); schema regex in implementation item 4.

**Simplicity rationale:** The worktree decision belongs in the architecture, because it is the difference from Alternative L. The retry cap, directory pattern, hook byte layout, and branch-name regex are implementation constants. They belong next to the tests that lock them, not in the component design. The site table is the right altitude for the `main` rewrite and should stay.

## What should stay

The resolved merge target, optional `base`, derived `done` / `base-missing`, repo-wide lock, `deliver` requiring `main` already merged into the base branch, the suite run on that exact SHA via `-SandboxRun` with the existing host-run fallback, and `--no-ff` with a trailer through `Invoke-MergeNoFfOrAbort` are the simple version of this feature. The parallel fixture set for "no `base` means today's behavior" is the compatibility check, not a second product.
