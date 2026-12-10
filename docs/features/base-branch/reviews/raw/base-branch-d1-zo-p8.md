<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the review task and follow its persona exactly.The review is a document audit of `docs/designs/base-branch.md`. I'll read the design and the code it depends on, then check whether it reinvents existing pieces.The design is large. I'll check the existing feature, light-cycle, and delegate code for pieces it can reuse instead of adding new ones.The core of this design passes the zoom-out bar. One optional `base` field, one resolver, `finish` into that branch, and `deliver` into `main` is the smallest shape that gives large work a home without an epic record. Context is sufficient: the objective and the reason are clear, and the change matches this repo's rule that `main` only receives working software. No blocker.

The extras below are a second product sitting on that core. They should be cut or collapsed before implementation.

## Findings

### 1. Full-branch discovery, then a batch object reader to pay for it

**Severity:** Major

**Affected scope:** "Site table" (recorded base branch, around line 210); "Base-scoped status" (line 241); "Non-Functional Requirements" (line 477); implementation item 1 (`Read-GitObjects`, `Get-RecordedBaseBranches`).

**Simplicity rationale:** `Get-RecordedBaseBranches` treats every local branch except `main`, `feature/*`, and `fix/*` as a candidate and reads `docs/briefs` and `docs/features` out of each tree. Status, reconcile (every feature turn), light-cycle start, and the hook all depend on that set. That crawl is what the 2-second budget and the new `Read-GitObjects` (`git cat-file --batch`, one process shared by four functions) are for.

Nothing in the current code reads git objects that way. `Get-FeatureJsonFromRef` in `skills/feature/scripts/WorkGuard.psm1` already loads one record with `git show <ref>:<path>`, and `Invoke-GitRepo` is the shared git call. Thirty records do not justify a long-lived batch protocol. The budget can stay as a measurement. The reader should not be designed up front.

The crawl exists to avoid Alternative D, a one-line marker. That trade is backwards here. A brief-only branch is already visible when it is the checkout, which is when the brief is approved. Bases named by `feature.json` on `feature/*` tips and on `main` cover every branch that has had a feature. Scanning every experiment branch on every turn, then adding a custom object reader so the scan feels fast, is more machinery than a single-developer repo needs. Keep one function as the boundary, and implement it as a short list of refs plus the existing `git show` helper until a real status call is slow.

### 2. The pre-push hook is a second copy of reconcile, and it fails open

**Severity:** Major

**Affected scope:** Goal G8 (line 63); "The `pre-push` hook" (lines 287–296); implementation items 3, 21, and the install paths on `new` and `deliver`.

**Simplicity rationale:** The property that matters is already in the design: reconcile reports `undelivered-base`, status shows it, and nothing is auto-repaired. The hook does not strengthen that. It is a local speed bump, server-side enforcement is a non-goal, `--no-verify` still pushes, a foreign hook or `core.hooksPath` is only reported, and a missing `pwsh` or script exits 0.

What gets built for that warning is a tracked `sh` wrapper, absolute paths baked in at install, a version marker, four hook states, a `check-push` subcommand, install from both `new` and `deliver`, and a Pester file that drives Git for Windows' `sh`. There is no hook infrastructure in the repo today. This is a new subsystem for an accident the next `feature` turn already reports. Drop the hook and G8's visibility goal still holds. Add it later only if a hand push actually lands on `main` unnoticed.

### 3. Adopting stray review files is a separate feature

**Severity:** Major

**Affected scope:** Goal G6 and CUJ 3 (lines 61, 102); "Moving review files at adoption" (lines 255–256); `commit-records -AdoptReview` in implementation item 2.

**Simplicity rationale:** Unadopted rows for `docs/designs/*.md` and `docs/briefs/*.md` that are not on `main` answer the real gap: a branch can hold docs no skill wrote, and status should show them. `feature new -DesignDoc` already adopts a design doc (`Resolve-NewFeatureDesignDoc` in `skills/feature/scripts/feature.ps1`), and `commit-records` already commits files the lead placed under `docs/features/<name>/`.

The extra workflow does not serve that. The lead lists files outside those two folders whose names contain the design's name, the user picks some, and `-AdoptReview` runs `git mv` into `docs/features/<name>/reviews/adopted/`. The subfolder exists so `Get-ReviewNumber` (same file, around line 206), which only counts `reviews/design-*.md` and `reviews/plan-*.md`, does not change. Reviews are not status rows. Moving them is a convenience, and the numbering rule only matters because of the move. Leave stray reviews where they are. If one belongs to the feature, the lead copies it the way reviews are committed today.

The route hint that classifies an unadopted doc by the gap-check headings (`Detailed Implementation Plan`, `Implementation Plan`, `Work Breakdown`, `Implementation Steps`) is the same kind of extra. Those headings are a prose check in the design stage. Status should name the file. The lead already chooses brainstorm or `feature`, and the design says the user can override the hint.

### 4. Deliver's host run builds a second worktree-and-result path

**Severity:** Major

**Affected scope:** "Deliver" steps 2–3 (lines 261–267); "Failure handling" (line 303).

**Simplicity rationale:** The sandbox path is the right reuse: `delegate.ps1 -SandboxRun -Base <sha>` already checks out that commit in a detached worktree under `<repoParent>/<repoName>.xagent/` (`delegate.ps1` around lines 658 and 768) and removes it. `ConvertFrom-DelegateSandboxResult` in `WorkGuard.psm1` already turns that JSON into passed, exit code, tail, and setup status (`environment-missing`, `sandbox: no free slot`, timeout).

The host fallback does not use what is already there. It describes a new temporary worktree, a leftover sweep on the next `deliver`, and its own pass/fail ladder. `Invoke-TaskTestCommand` in `feature.ps1` (around line 2363) already runs a test command on the host in a worktree and returns `where: host`. `commit-file` separately invents `<root>/commit-<guid>`, a compare-and-swap retry, and its own `commit-*` sweep. `Remove-Worktree` in `delegate.ps1` (around line 393) is private, so a small helper in `WorkGuard` is reasonable. One helper and the two existing runners are enough. A third result interpreter and a second leftover policy are not.

### 5. The skipped-delivery rule is specified as a git recipe

**Severity:** Nit

**Affected scope:** "Detecting a delivery that skipped deliver" (lines 276–282).

**Simplicity rationale:** The rule belongs in the design: own commits start at the first commit whose tree names the branch, and the newest of those already in the target must be covered by an `Xagent-Delivery` trailer. That is what makes a fast-forward visible and keeps `finish` and light-cycle merges off the list. The `rev-list` counting, the format string, and the "n-th commit from 0" steps are implementation. Leave them to the function. The paragraph that starts "This costs two `rev-list` calls" also skips the history walk that finds `start`, which is the real work.

### 6. `new -DryRun` repeats `resolve-base`

**Severity:** Nit

**Affected scope:** "Choosing the base branch" (lines 162–164); implementation item 2.

**Simplicity rationale:** `resolve-base` is the read-only call brainstorm needs, because `new` refuses while a feature is in progress. The lead can run it, say the branch, then run `new`. `-DryRun` is a second announcement command for the same function, with its own tests. One entry point is enough.

The repeatable `-Path`/`-From` pairs on `commit-file` have the same shape. The only caller is one approved brief. A single path matches that caller.
