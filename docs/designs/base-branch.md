# `base-branch`: features and briefs on a long-lived branch, delivered to `main` in tested increments

*   **Author:** Eugene Chin
*   **Status:** Draft
*   **Date:** 2026-12-10
*   **Brief:** [`docs/briefs/base-branch.md`](../briefs/base-branch.md) (approved 2026-12-10, two lens rounds)

--------------------------------------------------------------------------------

## Overview

Some work is too large for one feature. It is broken into several features, and none of them is working software on its own. Today `feature` always branches from `main` and merges back into `main`, so those pieces either reach `main` half-done or sit on hand-managed branches the skills cannot see.

This design lets `feature`, `brainstorm` and `light-cycle` work against a **base branch** other than `main`, for example `auto-reviewer`:

1. A brief for a piece is approved in `brainstorm` and committed to the base branch, even while the user's checkout is on another feature's branch.
2. `feature new` records the base branch in the feature's `feature.json` and cuts `feature/<name>` from it. `finish` merges the feature back into the base branch, not into `main`.
3. Status, scoped to a base branch, lists every brief, feature and not-yet-adopted design on it, with a stage and a next step, so the user can resume after time away without a hand-kept list.
4. When the base branch holds a working increment, the user asks for a **delivery**. A new `deliver` command tests the base branch tip and merges it into `main` with a recorded trailer. This can happen many times over the base branch's life.
5. A merge of the base branch into `main` that skipped `deliver` is reported by reconcile, and a `pre-push` hook refuses to push it.

The base branch is only for pieces that are not working software on their own. A feature that works by itself still branches from `main`, as today. There is no epic skill and no epic record: the branch is the grouping, and a branch is a base branch because a record names it.

### Terms

*   **Base branch:** a local branch other than `main` that features are cut from and merged back into. A feature's base branch is the `base` field of its `feature.json`; an absent field means `main`.
*   **Resolved merge target:** the one value every rule that used to say `main` now reads: the feature's (or cycle's) recorded base branch, else `main`.
*   **Done:** a feature is done when **signed-off** is recorded and `feature/<name>` is an ancestor of its own base branch. It is derived, never stored.
*   **Delivery:** a `--no-ff` merge of a base branch into `main` made by `deliver`, carrying the trailer `Xagent-Delivery: base=<branch> sha=<tested tip>`. A feature whose branch is an ancestor of `main` is **shipped to `main`**.
*   **Finish** merges a feature into its base branch. **Deliver** merges a base branch into `main`. These two words are used everywhere: status, script output and stage prose.
*   **Unadopted doc:** a design or brief file under `docs/designs/` or `docs/briefs/` on a base branch, absent from `main`'s tree, that no record claims.
*   **Recorded base branch:** a local branch named as a base by some record; defined exactly under the [site table](#site-table).
*   **Own commits of a base branch:** the commits on its first-parent chain from its first record onwards; defined exactly in [Detecting a delivery that skipped deliver](#detecting-a-delivery-that-skipped-deliver).
*   **Off-checkout commit:** a commit of one or more files onto a branch that is not checked out in the user's folder, made in a temporary worktree.
*   **Lead, goldfish, `feature.ps1`, `light-cycle.ps1`, `delegate.ps1`:** as in [`light-cycle`](light-cycle.md#terms).
*   **Lens:** one goldfish review run with one persona (zoom-out, design critic and so on), as used by `brainstorm` and design review.
*   **`brainstorm`:** the skill that shapes a rough idea into an approved concepts brief (`docs/briefs/<name>.md`) through lens rounds, before `feature` designs it ([design](brainstorm.md)).
*   **`WorkGuard.psm1`:** the module holding the in-progress check, the repo lock and the merge helper that `feature.ps1` and `light-cycle.ps1` share.
*   **Reconcile:** `feature.ps1 reconcile`, run by the router at the start of every `feature` turn. It compares local state with git and reports **contradictions** (for example `merged-without-signoff`, or `merge-in-progress`: a `git merge` left unfinished in the checkout) without repairing them.
*   **Task trailer:** the `Xagent-Task: <id>` line on each task merge into `feature/<name>`. `Get-XagentMergedTaskIds` reads them from the first-parent history of `feature/<name>` back to the feature's first commit, `feature(<name>): start`, to know which tasks are merged.
*   **Phase-boundary merge:** at the end of a build phase, `stages/build.md` lets the user bring upstream changes into `feature/<name>` with a merge.
*   **Drift range, rule-file diff:** at sign-off, `stages/signoff.md` reviews `main...feature/<name>` for drift from the design, and status flags when that diff touches the skills' own rule files.
*   **As-built fold:** after sign-off, notes on how the build differed from the design are folded into the design doc.
*   **Gap check:** the check in `stages/design.md` that reads an adopted doc for a problem statement, enough detail to plan from, and an implementation section (a heading such as `Detailed Implementation Plan`, `Implementation Plan`, `Work Breakdown` or `Implementation Steps`).

## The Problem

*   **Large work has no home between `main` and a feature.** A piece that is not working software on its own cannot merge into `main`, because `main` only receives working software. Today the only alternative is a branch the user manages by hand, outside every skill rule.
*   **Hand-managed branches are invisible to the skills.** Status, reconcile and the one-active-feature lock all read `main`. Briefs approved for later pieces are committed only when the checkout is on `main`. A user returning after a week to such a branch has to rebuild from memory which pieces are briefed, designed, built or merged.
*   **Git history cannot answer "which feature belongs to which branch".** Git does not record where a branch was cut from. Once the base branch and `main` merge into each other, ancestry and merge-base give wrong answers. Every brainstorm lens found this; membership has to be written down when a record is created.
*   **`main` has one gate today, and a base branch would bypass it.** `finish` refuses to merge into `main` without sign-off. A base branch merged into `main` by hand passes no check at all: no test run, no record. `light-cycle` adds a second path into `main`, also hardcoded.
*   **Existing branches hold docs no skill wrote.** A branch that becomes a base branch may already hold design docs written outside the skills. A design that ignores them leaves that branch partly untracked.

## Goals

*   **G1. One recorded base branch per feature.** `feature new` writes `base` into `feature.json` (schema field, local branch-name pattern). An absent `base` means `main`; existing records are not rewritten. The base branch is chosen automatically by one resolver that `new` and `brainstorm` both call (see [Choosing the base branch](#choosing-the-base-branch)), announced in one line before anything is written, and can be overridden with `-Base`. A brief that disagrees with a non-`main` checkout is a refusal. Pass: tests for each choice, the override and the refusal; old records still load.
*   **G2. Every `main` rule reads the resolved merge target.** Branch point, `finish` target, `done`, drift range, rule-file diff, abandon target, reconcile checks, done listing, next-step text, the phase-boundary merge, the as-built fold, and `light-cycle`'s four `main` uses, as listed in one site table. Pass: the existing suites pass unchanged for features without `base`, and a parallel set of fixtures with a base branch passes.
*   **G3. Done frees the lock when a piece lands on its base branch.** A signed-off feature merged into its base branch is done and no longer blocks `new` or `light-cycle start`. A signed-off feature whose recorded base branch does not exist is **base missing**: reported, not in progress. Pass: tests for done-on-base, shipped-to-`main` and base-missing.
*   **G4. Briefs reach their base branch at approval.** `brainstorm` commits an approved brief, with `Base:` (and `Source:` when adopted from a doc) lines, to its base branch at approval, also while the checkout is on a feature branch, through the off-checkout commit. The brief is committed once; `feature new` reads it from the base branch and never copies it. Pass: a brief approved while `feature/x` is checked out lands on the base branch, and the user's index, working tree and branch are unchanged.
*   **G5. Base-scoped status.** Compact rows for briefs, features and unadopted docs on a base branch; how far it is behind and ahead of `main`; whether every piece is finished; the hook state. On `main`, one summary line per recorded base branch. Status on a named base branch without checking it out. Pass: fixture repos with each row kind and each summary line.
*   **G6. Existing docs can be adopted.** One claim function decides which files in `docs/designs/` and `docs/briefs/` on a base branch are claimed. Unclaimed ones are unadopted rows. A rough doc is adopted by `brainstorm`'s new "Starting from an existing doc" step; a mostly complete design by `feature new -DesignDoc`. Review docs the user names at adoption move to `docs/features/<name>/reviews/adopted/`. Pass: tests of the claim function, and a trial on a real base branch that ends with no unadopted row.
*   **G7. `main` receives a base branch only through a tested delivery.** `deliver` holds the repo lock, requires `main` to be merged into the base branch already, refuses with an open light cycle, lists features still mid-build and unadopted docs, runs the full suite on the base tip (sandbox first, approved host run as the fallback), and merges `--no-ff` with the trailer only on a green run of an unchanged SHA. It never pushes. Pass: one test per refusal, and the trailer read back exactly with `%(trailers:key=Xagent-Delivery)`.
*   **G8. A delivery that skipped `deliver` is visible.** Reconcile reports a base branch whose own commits (its first-parent chain) reached `main` without a covering delivery trailer, including fast-forwards, and never flags `finish` or `light-cycle` merges. A `pre-push` hook, installed when the first feature on a base branch is created, applies the same rule to pushes of `main` only, fails open with a warning, and its state shows in status. Pass: tests for a fast-forward, a `--no-ff` hand merge, a delivered base, and ordinary `finish` and cycle merges.
*   **G9. One vocabulary.** "done", "delivered", "shipped to `main`", "finish" and "deliver" mean the same thing in status, script output and every stage file, and every combination has a one-line next step. Pass: the stage files and next-step strings are checked by a test for the old "merged into `main`" wording.

## Non-Goals

*   **An epic skill, epic record, backlog file, or any hand-edited list.** The branch and the skills' records are the only sources.
*   **Tracking ideas that have not been brainstormed.**
*   **Sprints, estimates, epic-level gates or an epic-wide drift check.**
*   **Judging whether an increment is working software.** `deliver` checks that the suite passes and that no record contradicts the delivery; the user decides to deliver.
*   **More than one active feature in the checkout.** The one-active-feature lock stays repo-wide.
*   **Merging into a branch that is not checked out.** The off-checkout commit adds files only.
*   **A machine-wide slot or quota budget across skills.**
*   **Base branches that exist only on a remote.** A local branch is required.
*   **Server-side enforcement** (branch protection, required CI checks). The hook is a local speed bump.
*   **Detecting an unchecked merge of a base branch that has since been deleted.**
*   **Detecting a delivery that was later reverted.** `git revert` keeps the reverted commits as ancestors of `main`, so ancestry cannot see it; the user reverts and re-delivers by hand.

## Open Questions

None. Every question from the two brainstorm rounds was decided by the author or by the lead from the lenses (brief, Key Decisions).

## Critical User Journeys (CUJs)

### CUJ 1: Two pieces built on one base branch, then delivered

*   **Given**: a local branch `auto-reviewer` with `main` merged into it; no feature in progress; no open light cycle.
*   **When**: the user checks out `auto-reviewer` and says "design a feature for the queue". `feature new` announces "base branch `auto-reviewer` (from the checkout); finish will merge into `auto-reviewer`", records `base`, installs the `pre-push` hook, and cuts `feature/queue` from it. The feature goes through design, review, plan, build and sign-off as today. `finish` merges it into `auto-reviewer`. The user then designs and finishes `feature/worker` the same way. Finally the user says "deliver auto-reviewer".
*   **Then**: after `finish`, `queue` is **done** and `new` accepts the next feature at once. Status on `auto-reviewer` shows both as done, not shipped. `deliver` runs the full suite on the tip, merges `--no-ff` into `main` with `Xagent-Delivery: base=auto-reviewer sha=<tip>`, and does not push. Status then shows both features as shipped to `main`. Reconcile reports nothing.

### CUJ 2: Approving the next brief while a feature builds

*   **Given**: `feature/worker` (base `auto-reviewer`) is in `build` and checked out, with uncommitted changes in the folder. `auto-reviewer` is not checked out anywhere.
*   **When**: the user brainstorms `retry-policy` and approves the brief. Brainstorm resolves its base branch as `auto-reviewer` (the checked-out feature's base) and writes `Base: auto-reviewer` into it.
*   **Then**: the brief is committed to `auto-reviewer` through a temporary worktree. The lead says "Committed `docs/briefs/retry-policy.md` to `auto-reviewer` at `<sha>`; your checkout stays on `feature/worker`." The user's branch, index and uncommitted files are unchanged. Status on `auto-reviewer` shows a brief row for `retry-policy` with next step "design it as a feature". When `worker` merges the base branch in at its next phase boundary, the brief arrives without a conflict.

### CUJ 3: Adopting docs already on a base branch

*   **Given**: `auto-reviewer` holds two docs written outside the skills, `docs/designs/auto-reviewer.md` and `docs/designs/scoring-rules.md`, plus some review files outside `docs/designs/` and `docs/briefs/`. Suppose the first has an implementation section and the second does not.
*   **When**: the user asks for status on `auto-reviewer`.
*   **Then**: status shows two **unadopted** rows, one per design file, and nothing for the review files (they are outside the scanned folders). The user says "adopt auto-reviewer.md": `feature new -DesignDoc docs/designs/auto-reviewer.md` adopts it in place (the lead offers "design it as a feature" or "brainstorm it" for each row; the user picks); the lead lists the review files and asks which belong to it; the named ones move to `docs/features/auto-reviewer/reviews/adopted/`. The user then says "brainstorm scoring-rules": brainstorm's new step seeds round 1 from the file and asks only its gaps; the approved brief carries `Source: docs/designs/scoring-rules.md`. Status shows no unadopted rows.

### CUJ 4: A hand merge that skipped deliver

*   **Given**: `auto-reviewer` has `main` merged in and is ahead of `main`. The hook is installed (`new` installed it with the first feature on `auto-reviewer`).
*   **When**: the user runs `git switch main` and `git merge auto-reviewer` by hand (a fast-forward), then `git push`.
*   **Then**: the hook refuses the push: "`main` contains `auto-reviewer` commits up to `<sha>` that no delivery covers; run deliver, or reset `main`". Reconcile and status report the same contradiction, naming the base branch and commit. Nothing is repaired automatically. If the user pushes with `--no-verify`, status keeps reporting it.

### CUJ 5: A base branch deleted before delivery

*   **Given**: `queue` is signed off and finished into `auto-reviewer`, which was never delivered. The user deletes `auto-reviewer`.
*   **When**: the user says "design a feature for X" on `main`.
*   **Then**: `new` is not blocked. Status lists `queue` as **base missing** ("base branch `auto-reviewer` not found locally; restore it to deliver"), not in progress.

### CUJ 6: A small fix on a base branch

*   **Given**: `auto-reviewer` is checked out, no feature in progress, no open cycle.
*   **When**: the user says "small fix: typo in the queue log message".
*   **Then**: `light-cycle start` cuts `fix/<name>` from `auto-reviewer`, and its guarded merge lands on `auto-reviewer`. The cycle commit is part of `auto-reviewer`'s first-parent chain, so the next delivery covers it.

## Technical Plan (Architecture)

### Components

| Component | Change |
|---|---|
| `skills/feature/scripts/WorkGuard.psm1` | New `Resolve-BaseBranch`, `Resolve-MergeTarget`, `Get-FeatureBase`, `Get-RecordedBaseBranches`, `Get-DocClaims`, `Add-FilesToBranch`, `Get-UndeliveredBaseCommits`. `Get-EffectiveStage` and `Get-FeatureList` read the resolved base. `Invoke-MergeNoFfOrAbort` unchanged in shape (its `-Trailer` already takes one trailer line). |
| `skills/feature/scripts/feature.ps1` | `new` gains `-Base` and records `base`. Every site in the [site table](#site-table) reads the resolved target. New subcommands `resolve-base`, `commit-file`, `deliver` and `check-push`. `status` gains `-Base`, base-scoped rows and the `main` summary. `reconcile` gains the `undelivered-base` contradiction. |
| `skills/feature/schemas/feature.schema.json`, `status.schema.json` | Optional `base` (pattern of a local branch name, never `main`, `feature/*` or `fix/*`). New status fields. |
| `skills/feature/hooks/pre-push` (new) | `sh` script, tracked, copied into `.git/hooks/` by `new` (first feature on a base branch) and by `deliver`. |
| `skills/light-cycle/scripts/light-cycle.ps1` | Its three `main` literals read `Resolve-MergeTarget` (from the checkout when no feature exists). |
| `skills/brainstorm/SKILL.md` | Step 4 resolves the base with `feature.ps1 resolve-base` and commits through `feature.ps1 commit-file`; new "Starting from an existing doc" step; `Base:` and `Source:` lines. |
| `skills/feature/stages/*.md`, `skills/feature/SKILL.md`, `skills/light-cycle/SKILL.md` | Vocabulary, phase-boundary merge of the base branch, as-built fold on the base branch, deliver rows, base-scoped status report. |

```text
                 brainstorm approve ──commit-file──►  auto-reviewer ──deliver──► main
                                                       ▲      │        (tested, trailer)
                         finish (merge, signed-off) ───┘      │ new -Base / auto
                                                              ▼
                                                        feature/<name>
                 light-cycle: fix/<name> from and back into the resolved target
```

### Records

*   **`feature.json`** gains one optional field, `base`: the base branch name, written once by `new` and never rewritten. It is written only when the base is not `main`, so a `main` feature's record is byte-identical to today's.
*   **Briefs** gain plain lines under `Status:`: `Base: <branch>` (always written by brainstorm at approval, `main` included) and `Source: <path>` (only when the brief was seeded from an existing doc). After `feature new`, `feature.json`'s `base` is authoritative; the brief line is only the input to the automatic choice.
*   **One resolver.** `Get-FeatureBase` is the only code that turns a record into a base branch name (`base`, else `main`). `Resolve-MergeTarget` is the only code that turns the current situation (a feature name, or the checkout) into a merge target. No other code reads `base`.

### Choosing the base branch

One function, `Resolve-BaseBranch`, chooses the base branch for both a new feature and a brief being approved. It returns `base` and `baseFrom` (`flag`, `brief`, `feature`, `checkout` or `default`), checking in this order:

1.  An explicit `-Base <branch>`, which must exist locally and must not be `feature/*` or `fix/*` (`-Base main` is allowed and means no base branch).
2.  The brief's `Base:` line, when a brief of that name exists. Lookup order: an approved `.xagent/brainstorm/<name>/concepts_brief.md`; else `docs/briefs/<name>.md` in the trees of the checkout, `main` and every recorded base branch. If copies on different branches name different bases, it refuses and names them. The value must pass the same checks as `-Base`.
3.  When the checkout is `feature/<f>`: that feature's recorded base (`Get-FeatureBase`). This is the case of a brief approved while a feature builds (CUJ 2).
4.  The checked-out branch, when there is one (not a detached HEAD) and it is not `main`, `feature/*` or `fix/*`.
5.  `main`.

When 2 and 4 both apply and differ, it refuses: "brief says `<x>`, checkout is `<y>`; pass -Base". Two callers, no second copy of the order:

*   `feature.ps1 resolve-base -Repo <repo> -Name <name> [-Base <b>]` is read-only and prints the result. `brainstorm` calls it at approval and writes the result into the brief's `Base:` line. It works while a feature is in progress.
*   `feature.ps1 new` calls the same function and returns the base it recorded. Before `new`, the lead runs `resolve-base` and states the base in chat, so nothing is written before the user sees it.

### Done, shipped and base missing

`Get-EffectiveStage` becomes:

```text
if stored stage is abandoned            -> abandoned
base := Get-FeatureBase(feature)
if base branch does not exist locally:
    if signed-off and branch is ancestor of main -> done   (delivered, then deleted)
    if signed-off                                -> base-missing
    else                                         -> stored stage
if signed-off and feature/<name> is ancestor of base -> done
else                                                  -> stored stage
```

`base-missing` is a derived stage like `done`: never stored, not counted by `Get-InProgressFeatures`. Status adds `shippedToMain` to each done row: the commit recorded in `gates.signed-off.sha` is an ancestor of `main`. That commit survives the deletion of `feature/<name>`, so a feature whose branch was deleted after `finish` still reports correctly. A `base-missing` feature that is shipped is shown as done with the note "delivered; base branch `<b>` since deleted".

`Get-FeatureList` also reads `docs/features/` from every recorded base branch, not only from `main`, so a feature whose branch was deleted after `finish` is still listed as done on its base branch. When one feature appears in several places, the first wins: its `feature/<name>` tip, then a recorded base branch, then `main`.

### Site table

Every `main` site, its new reference, and what happens when `base` is absent (always: the same as today).

| # | Site (today) | New reference |
|---|---|---|
| 1 | `new`: `switch -c feature/<name> main` (`feature.ps1` ~863) | resolved base |
| 2 | `finish`: `show-ref refs/heads/main`, `switch main`, merge (~3263–3299) | feature's base. A base branch checked out in another worktree is a named refusal before any change; `signed-off` stays recorded. |
| 3 | `Get-EffectiveStage` ancestor check (`WorkGuard.psm1` ~95) | feature's base, per the rule above |
| 4 | `Get-FeatureList` reads `main`'s `docs/features/` (~118–130) | `main` plus every recorded base branch |
| 5 | Sign-off drift range `main...feature/<name>` (`stages/signoff.md`) | `<base>...feature/<name>` |
| 6 | `Get-StatusDiffTouchesRuleFiles` `main...feature/<name>` (~621) | `<base>...feature/<name>` |
| 7 | Abandon: `switch main` (~922) | feature's base when it exists and is not checked out in another worktree, else `main`; when neither can be switched to, the abandon still succeeds and reports where the checkout stayed |
| 8 | Reconcile: merge in progress only when on `main` (~2045) | when on `main` or on the feature's base |
| 9 | Reconcile: `merged-without-signoff` against `main` (~2055) | against the feature's base, and against `main` |
| 10 | Next-step strings "merged into main", "Run finish to merge into main" (~577, ~610) | "done on `<base>`", "Run finish to merge into `<base>`"; `main` features keep "main" |
| 11 | Task-trailer range, `feature(<name>): start` subject scan (~1250) | unchanged: the scan follows first parents of `feature/<name>` only, so a merge of the base branch into the feature (a second parent) never brings a sibling feature's task trailers into the range |
| 12 | Phase-boundary merge of `main` into the feature (`stages/build.md`) | merge the feature's base into it, never `main` |
| 13 | As-built fold and post-merge fixes after sign-off (`stages/signoff.md`) | on the feature's base |
| 14 | `light-cycle start`: `not on main` check (~272) | checkout must be the resolved target: `main` or a recorded base branch |
| 15 | `light-cycle start`: `rev-parse main` for the cycle's `baseSha` and `branch fix/<name> main` (~307–308) | the checked-out target for both; recorded in `cycle.json` as `target` (otherwise the merge's diff check would compare against `main` and see the whole base branch) |
| 16 | `light-cycle merge`: `not on main` check (~1284) | `cycle.json` `target` |
| 17 | Test fixtures in `feature.Tests.ps1`, `WorkGuard.Tests.ps1`, `light-cycle.Tests.ps1` | unchanged, plus a parallel base-branch fixture set |
| 18 | Prose: `SKILL.md` (9), `stages/signoff.md` (6), `stages/build.md` (3), `stages/design.md`, `stages/status.md`, `skills/brainstorm/SKILL.md`, `skills/light-cycle/SKILL.md` (4) | the resolved target and the [vocabulary](#terms); each occurrence checked by hand |

A **recorded base branch** is a local branch other than `main`, `feature/*` and `fix/*` that is named as a base by a record, where the records are read from these trees: every `feature/*` tip (its `feature.json` `base`), and every **candidate branch**, meaning every local branch (`refs/heads/*`) except `main`, `feature/*` and `fix/*` (the `Base:` lines of `docs/briefs/*.md` and the `base` of `docs/features/*/feature.json` in that branch's own tree). A candidate branch is recorded only when a record names it. So a branch whose only record is a brief committed onto it, or a feature whose branch was deleted after `finish`, still makes it a base branch. `main`'s tree is read too, so a base branch whose records were delivered stays recorded while it exists. `Get-RecordedBaseBranches` computes the set with `git ls-tree` and `git show <ref>:<path>` (as `Get-FeatureJsonFromRef` does); it is the only list status, reconcile, `light-cycle` and the hook read.

### Reading from the base branch

Reads that today use the working tree read the base branch's ref when the checkout is not on it:

*   `new`'s "design doc already exists" check: `git cat-file -e <base>:<path>`. A file found there without `-DesignDoc` is an adoption prompt (adopt it, or pick another name).
*   Brief discovery in `stages/design.md`: `docs/briefs/<name>.md` is read with `git show <base>:docs/briefs/<name>.md`. The copy step (from `.xagent/brainstorm/` into `docs/briefs/`) runs only when the brief is not yet on the base branch, which after this change means a brief approved before it.

### The off-checkout commit

New subcommand `feature.ps1 commit-file -Repo <repo> -Branch <b> -Path <repo path> -From <file> -Message <m>` (one file; its only caller commits one brief). It calls `Add-FilesToBranch`:

1.  The caller holds the repo lock. `commit-file` takes it itself (it is a top-level command); `Add-FilesToBranch` never does, so `new`, `finish` and `light-cycle` can call it inside their own lock.
2.  If `<b>` is the current checkout: refuse unless the paths are clean, then copy the files and commit them with the existing `Invoke-FeatureCommit` (named paths only).
3.  If `<b>` is checked out in another worktree: refuse, naming the worktree path. To proceed, run the same request from that worktree, where step 2 applies.
4.  Otherwise: take a temporary detached worktree at `<b>` from `New-TempWorktree` (below), copy the file in, `git add`, `git commit` (identity, hooks, signing, line endings and modes all as a normal commit), then `git update-ref refs/heads/<b> <new> <old>` with `-m "<message>"`. On a moved ref, remove the worktree and start again from step 2, at most 3 times. Remove the worktree in `finally`.
5.  `New-TempWorktree` is the one helper for temporary worktrees, shared with `deliver -OnHost`. It creates `<root>/tmp-<pid>-<guid>`, where `<root>` is the sibling folder `delegate.ps1` already uses for its worktrees (`<repo parent>/<repo name>.xagent/`), so no checkout nests inside the user's folder. Before creating one, it removes any `<root>/tmp-*` folder whose `<pid>` is no longer running (`git worktree remove --force`, then `git worktree prune`); a live one may be a `deliver -OnHost` test running outside the lock, so it is kept. `Remove-TempWorktree` removes it in `finally`.
6.  Every `-Path` must be repo-relative, inside the repo, and outside `.git/`; anything else is refused before any change.

It prints `{ok, branch, commit, checkout}`, which the lead turns into "Committed `<path>` to `<b>` at `<short sha>`; your checkout stays on `<checkout>`." It never merges.

### Base-scoped status

`feature.ps1 status` gains `-Base <branch>`. Scope: `-Base` if given; else the selected feature's base; else the checked-out branch when it is a recorded base branch. When the scope is a base branch, the output adds `base` with:

*   `rows`: `{name, kind: feature|brief|unadopted, stage, shippedToMain, next}`. Feature rows come from `Get-FeatureList` filtered by base. Brief rows are files in `docs/briefs/` on the base branch whose `Base:` names it and which have no `feature.json`. Unadopted rows come from `Get-DocClaims`.
*   `behind`, `ahead`: `git rev-list --left-right --count main...<base>`.
*   `allFinished`: no feature row is in progress.
*   `hook`: `installed`, `absent`, `foreign` or `hooksPath`.

Every `status` call, with or without a selected feature, adds `contradictions`: the repo-wide checks (`undelivered-base` for every recorded base branch), so CUJ 4 is reported when no feature is in progress. On `main` with no feature selected, `status` also adds `bases`: one entry per recorded base branch with counts (`briefs`, `inProgress`, `doneNotDelivered`, `unadopted`), `exists`, and its next step. Object reads use `git ls-tree` and `git show <ref>:<path>` through the existing `Invoke-GitRepo`, as `Get-FeatureJsonFromRef` does.

### Claims and adoption

`Get-DocClaims -Base <b>` lists `docs/designs/*.md` and `docs/briefs/*.md` in `<b>`'s tree (`git ls-tree`) and drops every path that also exists in `main`'s tree: those belong to `main` (for example every design and brief written before this change). Of the rest, a path is claimed when:

*   it is `docs/briefs/<n>.md` and the file has a `Base:` line;
*   a `feature.json` in `<b>`'s tree or on a `feature/*` tip names it as `designDoc`;
*   a brief names it in a `Source:` line.

Every other remaining path is an unadopted row; the row names the file only. The lead offers both routes (design it as a feature, or brainstorm it) and the user decides; status does not classify the doc. Reviews are never scanned.

Because a delivered doc is in `main`'s tree, it stops being a row after the delivery. `deliver` therefore lists the unadopted docs it is about to carry into `main` in its result, and the lead shows them before reporting the delivery done; adopting them first is the user's call.

**Moving review files at adoption.** At adoption through `feature new -DesignDoc`, the lead lists files the base branch added outside `docs/designs/` and `docs/briefs/` whose names contain the design's name, and asks which are its reviews. The existing `feature.ps1 commit-records` gains `-AdoptReview <path>` (repeatable): it checks each path is a tracked file outside `docs/features/`, runs `git mv` into `docs/features/<name>/reviews/adopted/`, and commits the removals and additions together on the feature branch, so the tree stays clean. `Get-ReviewNumber` counts only `reviews/design-*.md` and `reviews/plan-*.md`, so the subfolder does not change review numbering.

### Deliver

`feature.ps1 deliver -Repo <repo> -Base <b> [-Command <test>] [-OnHost -Quote <words>]`. Default `-Command` is `pwsh -NoProfile -File scripts/test.ps1` when that file exists on `<b>`; otherwise `deliver` refuses with "pass -Command". The command used is part of the returned summary.

1.  **Checks, under the repo lock.** Refuse unless the checkout is `main` with a clean tree and no merge in progress; `<b>` is a recorded base branch and exists; `main` is an ancestor of `<b>` ("merge `main` into `<b>` first"); `<b>` is ahead of `main` ("nothing to deliver"); and `Get-OpenCycles` is empty. Record `<sha>` = `rev-parse <b>` and `<mainSha>` = `rev-parse main`. Release the lock, so a brief can still be committed during a test run of up to an hour.
2.  **Test.** Without `-OnHost`: `delegate.ps1 -SandboxRun -Repo <repo> -Base <sha> -Command <test> -TimeoutSec 3600` (`-Base` there is the commit to test, not a branch). With `-OnHost`: take a worktree at `<sha>` from `New-TempWorktree`, run the command there with the existing `Invoke-TaskTestCommand` (the host runner `verify -OnHost` uses), remove the worktree, and log the quote in the summary; exit 0 passes, anything else is `failed` with its tail. The sandbox result is read with the existing `ConvertFrom-DelegateSandboxResult`, as phase tests read it:
    *   `ok`, `status: ran`, `exitCode: 0` → passed;
    *   `ran` with another exit code → `{ok: true, delivered: false, status: failed, tail}`;
    *   `environment-missing` → `{ok: true, delivered: false, status: environment-missing, proposal}`; the lead runs `delegate.ps1 -SandboxEnv -Apply` (asking when the proposal needs approval) and delivers again;
    *   `timeout`, `sandbox: no free slot` and other `sandbox:` errors → `delivered: false` with that status; never treated as a test failure or a pass.
3.  **Merge, under the repo lock again.** Refuse unless the checkout is still `main`, the tree is clean, `rev-parse main` is still `<mainSha>` and `rev-parse <b>` is still `<sha>`; otherwise the tested tree is not the one that would be merged ("`main` or `<b>` moved during the test; deliver again"). Then `Invoke-MergeNoFfOrAbort -Branch <sha> -Message "deliver(<b>)" -Trailer "Xagent-Delivery: base=<b> sha=<sha>"`, and check that `HEAD` is a new merge commit whose second parent is `<sha>`.
4.  **Result.** Install the hook if missing (below). Return `{ok, delivered: true, merge, sha, command, inProgress: [...features on <b> still mid-build], unadopted: [...paths carried into main], hook}`. Never push.

The lead follows a new `stages/deliver.md`: run without `-OnHost`; on a failure whose lines look like a sandbox limit, ask the user, quote the lines, and rerun with `-OnHost -Quote` on a clear yes, as phase tests do.

### Detecting a delivery that skipped deliver

A base branch's first-parent chain runs back through the commit it was cut from into `main`'s own history, so "chain commits that are in `main`" is true of every base branch. The check therefore bounds the chain from below and looks only at the boundary between what `main` has and what it does not.

`Get-UndeliveredBaseCommits -Base <b> [-Target <ref or sha>]` (`-Target` defaults to `main`; the hook passes the pushed `<local sha>`):

1.  **Start.** `start` := the oldest commit on `<b>`'s first-parent chain whose tree holds a record naming `<b>` (a brief with `Base: <b>` or a `feature.json` with `base: <b>`), found with `git log --first-parent --reverse <b> -- docs/briefs docs/features` and the shared object reader. The **own commits** of `<b>` are `start` and every first-parent commit after it. With no such commit, `<b>` is not a recorded base branch and is not checked.
2.  **Boundary.** Along a first-parent chain, "is an ancestor of `<target>`" holds for a commit and all commits before it, so the commits not yet in `<target>` form the newest part of the chain. `n` := the count of `git rev-list --first-parent <b> ^<target>`; `K` := the `n`-th commit of `git rev-list --first-parent <b>` counted from 0, the newest chain commit that `<target>` already has. No `K` means nothing of `<b>` is in `<target>`.
3.  **Own?** If `start` is not an ancestor of (or equal to) `K`, only pre-base history is in `<target>`: clean.
4.  **Covered?** `covered` := the `sha` of the newest `Xagent-Delivery: base=<b>` trailer on `<target>`'s first-parent history (`git log --first-parent --format=%(trailers:key=Xagent-Delivery,valueonly) <target>`, stopping at the first match). If `covered` exists and `K` is an ancestor of (or equal to) `covered`, clean. Otherwise report `undelivered-base` with `<b>` and `K`.

This costs two `rev-list` calls and at most two ancestry checks per base branch. It catches fast-forwards (the own commits are then `main`'s own chain) and `--no-ff` hand merges, and never flags `finish` or cycle merges into `main` (they bring no own commit of a base branch). A base branch deleted after an unchecked merge is not detected (non-goal).

Reconcile runs it for every recorded base branch, also when no feature is selected (`feature.ps1 reconcile -Repo <repo>` without `-Name` runs only these repo-wide checks), and status reports the same in `contradictions`. The router runs the repo-wide reconcile when `selected` is null and reports any contradiction before anything else.

### The `pre-push` hook

`skills/feature/hooks/pre-push`, about 25 lines of POSIX `sh`, with a marker line `# xagent-pre-push v1`:

*   It reads stdin lines `<local ref> <local sha> <remote ref> <remote sha>` and exits 0 unless a line has remote ref `refs/heads/main` and a local sha that is not all zeros (a delete).
*   Only then it runs `"<pwsh>" -NoProfile -File "<skill dir>/scripts/feature.ps1" check-push -Repo "$(git rev-parse --show-toplevel)" -Target <local sha>`. The absolute paths of `pwsh` and `<skill dir>` are written into the hook at install, converted to forward slashes and quoted, so spaces in `C:/Program Files/...` work and the hook does not depend on the `PATH` Git gives `sh`. The repo is resolved at run time, so a push from a linked worktree checks that worktree's repo.
*   `check-push` evaluates `Get-UndeliveredBaseCommits` with `-Target <local sha>`: trailers and ancestry are read from what is being pushed, not from local `main`, so `git push origin <b>:main` is checked too. The remote sha is not needed, so a first push to a remote with no `main` (all-zeros remote sha) is checked like any other.
*   It fails open: if `pwsh` or the script is missing, or the script exits with an error other than "undelivered" (exit 3), it prints a warning and exits 0.

`new` installs it when it records the first feature on a base branch, and `deliver` installs it if it is still missing, so the first hand merge is already guarded. Installing means: write it when `.git/hooks/pre-push` (in `--git-common-dir`) is absent and `core.hooksPath` is unset, or replace it when it carries an older marker. Otherwise the command reports the hook state (`foreign` or `hooksPath`) and goes on. Status reads the same state live on every call, so a missing guard is never silent.

### Failure handling

*   Every new refusal is one line of `{ok: false, error}` from the script, in the existing style.
*   `commit-file` failing at brief approval leaves the approved brief in `.xagent/brainstorm/<name>/` and reports the error; the lead does not retry beyond the script's own 3 attempts.
*   `deliver` never leaves a merge in progress: `Invoke-MergeNoFfOrAbort` aborts on conflict, and the conflict is reported.
*   A temporary worktree from `commit-file` or `deliver -OnHost` is removed in `finally`; a leftover is removed by the next `New-TempWorktree` call.

## Alternatives Considered

### Alternative A: An epic skill with its own record and piece list

*   **Pros**: One place lists every piece of a large job, including pieces not yet on any branch.
*   **Cons**: A second, hand-kept source of truth beside the branches; it drifts from them.
*   **Reason for Rejection**: Rejected by author: the branch already groups the work.

### Alternative B: A hand-edited backlog file

*   **Pros**: Ideas can be parked before anyone brainstorms them.
*   **Cons**: Tracking stops being systematic; the file is only as current as the user's memory.
*   **Reason for Rejection**: Rejected by author: an idea the user has not discussed with the skills does not exist for them.

### Alternative C: Inferring membership from git ancestry or merge-base

*   **Pros**: No new field in any record.
*   **Cons**: True only at the moment of branching. After the first merge between `main` and the base branch, every feature on either side looks like a member of both.
*   **Reason for Rejection**: Rejected (all brainstorm round 1 lenses): it gives wrong answers after the first delivery.

### Alternative D: A tracked marker that declares a branch a base branch

*   **Pros**: A base branch is visible even before any record names it.
*   **Cons**: An existing branch needs an adoption commit before use; the marker is one more file to keep in step.
*   **Reason for Rejection**: Rejected: a branch is a base branch because a record names it.

### Alternative E: A remembered "current base branch" in `.xagent/`

*   **Pros**: Status needs no argument and no checkout.
*   **Cons**: Not in git, different per checkout, and wrong as soon as the user switches work.
*   **Reason for Rejection**: Rejected: scope comes from the checkout, or from a branch the user names.

### Alternative F: One active feature per base branch

*   **Pros**: Two pieces on different base branches could build at once.
*   **Cons**: Two in-progress features need two checkouts, and the skills assume one.
*   **Reason for Rejection**: Rejected: with `done` meaning "merged into its base branch", the repo-wide lock frees as soon as a piece lands, which is what the user needed.

### Alternative G: Making `base` a required field

*   **Pros**: Every record states its base explicitly.
*   **Cons**: Every existing `feature.json` would fail validation and need a rewrite on its branch.
*   **Reason for Rejection**: Rejected: an absent field meaning `main` keeps old records valid.

### Alternative H: Falling back to `main` when a base branch is missing

*   **Pros**: No new stage.
*   **Cons**: A piece finished into a base branch that was never delivered is not an ancestor of `main`, so it turns back into in-progress work and holds the one-active-feature lock for ever.
*   **Reason for Rejection**: Rejected in brainstorm round 2 (design_critic, structural, implementation_readiness): replaced by the derived `base-missing` stage.

### Alternative I: Merging `main` straight into features

*   **Pros**: Each feature sees the newest `main` at once.
*   **Cons**: Every feature resolves the same conflicts on its own, and history forms diamonds.
*   **Reason for Rejection**: Rejected: features merge their base branch in; the user merges `main` into the base branch once.

### Alternative J: Keeping a brief approved during a build in `.xagent/` until the checkout returns

*   **Pros**: No off-checkout commit is needed.
*   **Cons**: The brief is outside git until someone remembers it, which is how pieces fall through the cracks.
*   **Reason for Rejection**: Rejected by author: the brief is committed to its base branch at approval.

### Alternative K: Switching the user's checkout to the base branch to commit a brief

*   **Pros**: Uses a plain commit in the user's folder.
*   **Cons**: Breaks the clean-tree and wrong-branch rules in the middle of a build.
*   **Reason for Rejection**: Rejected: the off-checkout commit leaves the checkout alone.

### Alternative L: Git plumbing with a temporary index for the off-checkout commit

*   **Pros**: Leaves no folder behind if interrupted (`GIT_INDEX_FILE`, `hash-object`, `write-tree`, `commit-tree`, `update-ref`).
*   **Cons**: On Windows it needs about six fixes a normal `git commit` gets for free (line endings, file modes, case-only path collisions, signing and commit hooks, temporary index handling, missing identity), and it makes a different kind of commit from every other record commit.
*   **Reason for Rejection**: Chosen in brainstorm round 1; rejected by author in round 2. The temporary worktree is only used when the base branch is checked out nowhere, so it cannot clash.

### Alternative M: A fully manual merge of the base branch into `main`

*   **Pros**: Nothing to build.
*   **Cons**: Nothing checks that `main` receives working software.
*   **Reason for Rejection**: Rejected by author: `deliver` tests the tip first.

### Alternative N: Testing the base tip while `main` has moved on

*   **Pros**: No need to merge `main` into the base branch before delivering.
*   **Cons**: The merge into `main` produces a tree nobody tested.
*   **Reason for Rejection**: Rejected in brainstorm round 2 (design_critic): `deliver` requires `main` to be in the base branch, so the tested tree is the merged tree.

### Alternative O: A delivery test command stored per base branch

*   **Pros**: Each base branch can name its own suite.
*   **Cons**: A third place to name the suite, beside phase tests and the repo's own `scripts/test.ps1`.
*   **Reason for Rejection**: Rejected in brainstorm round 2 (zoom_out): `deliver` defaults to the repo's suite and takes `-Command` otherwise.

### Alternative P: Deliver refusing while a feature on the base branch is mid-build

*   **Pros**: A delivery always comes from a quiet base branch.
*   **Cons**: It protects nothing: an unfinished feature's commits are on `feature/<name>`, not on the base branch. It only makes the user wait.
*   **Reason for Rejection**: Rejected by author in brainstorm round 2: `deliver` lists those features instead.

### Alternative Q: Detecting skipped deliveries from merge commits on `main`

*   **Pros**: Simple to state: a base-branch merge without the trailer.
*   **Cons**: A plain `git merge <base>` fast-forwards whenever `main` is an ancestor of the base branch, which is exactly the state `deliver` requires, so there is often no merge commit at all.
*   **Reason for Rejection**: Rejected in brainstorm round 2 (every lens): the check judges the base branch's own commits instead.

### Alternative R: A `pre-merge-commit` hook

*   **Pros**: Stops a bad merge before it exists.
*   **Cons**: Fast-forward merges never run it.
*   **Reason for Rejection**: Rejected: `pre-push` sees both kinds.

### Alternative S: No hook, reconcile only

*   **Pros**: No untracked, per-clone file; one copy of the rule.
*   **Cons**: Reconcile reports a bad merge only at the next status call, possibly after the push.
*   **Reason for Rejection**: Rejected by author in brainstorm round 2 (zoom_out argued for it): the hook stops the push before it leaves the machine, and it costs nothing on pushes of other branches.

### Alternative T: Unadopted rows from `git diff <merge-base>..<base>`

*   **Pros**: Lists only what the base branch changed.
*   **Cons**: Lists every edited standing doc, and empties itself after a delivery.
*   **Reason for Rejection**: Rejected in brainstorm round 2: rows come from the base branch's tree, minus paths already in `main`, limited to `docs/designs/` and `docs/briefs/`.

### Alternative U: Scanning all of `docs/` for unadopted docs

*   **Pros**: Catches designs kept in unusual folders.
*   **Cons**: Every ordinary note would need a "dismiss" record to stop being a row.
*   **Reason for Rejection**: Rejected by author in brainstorm round 2.

### Alternative V: Matching stray review docs to their likeliest design, and asking once

*   **Pros**: Less for the user to answer.
*   **Cons**: Needs a content matcher the repo does not have, and "asked once" needs a stored answer, a new hand-kept record.
*   **Reason for Rejection**: Rejected in brainstorm round 2: review files move only when the user names them at adoption.

### Alternative W: Adopting every existing doc through `feature new -DesignDoc` only

*   **Pros**: Nothing new to build.
*   **Cons**: Rough notes would skip the brainstorm lenses, and the gap check would draft most of the design from scratch.
*   **Reason for Rejection**: Rejected: `brainstorm` gets a small "Starting from an existing doc" step.

### Alternative X: Storing a start SHA for the task-trailer range

*   **Pros**: An explicit lower bound that does not depend on a commit subject.
*   **Cons**: A field on every record and a reconcile kind for when it goes stale, for a lookup history already answers: `Get-XagentMergedTaskIds` walks only first parents of `feature/<name>`, so merging the base branch in never adds a sibling's trailers.
*   **Reason for Rejection**: Chosen in brainstorm round 1; rejected in design review 1 (zoom_out).

### Alternative Y: Reporting a reverted delivery

*   **Pros**: A revert of a delivery would be visible in status.
*   **Cons**: `git revert` keeps the reverted commits as ancestors of `main`, so ancestry cannot see a revert; the check could only catch a reset.
*   **Reason for Rejection**: Rejected in design review 1: listed as a non-goal.

### Alternative Z: Deliver refusing while unadopted docs exist

*   **Pros**: No doc reaches `main` unadopted.
*   **Cons**: Blocks shipping a finished increment over an unrelated draft.
*   **Reason for Rejection**: Decided by the lead in brainstorm round 2; rejected in design review 1 (zoom_out). `deliver` lists the unadopted docs it carries into `main`, because rows skip paths already in `main` and a delivered doc leaves the list.

### Alternative AA: Installing the hook only at the first `deliver`

*   **Pros**: The hook appears only once deliveries are in use.
*   **Cons**: The first hand merge, before any delivery, is unguarded.
*   **Reason for Rejection**: Rejected in design review 1 (zoom_out): `new` installs it with the first feature on a base branch.

### Alternative AB: Writing the hook into a `core.hooksPath` folder, or refusing when a foreign hook exists

*   **Pros**: The guard is present in repos that use other hook tools.
*   **Cons**: Tools such as Husky regenerate that folder; refusing would block deliveries over a local speed bump.
*   **Reason for Rejection**: Raised in design review 1 (inventive_catalyst); rejected by the author's brainstorm round 2 decision not to install over another tool's hooks. Status reports `foreign` or `hooksPath` on every call.

## Non-Functional Requirements

*   **Compatibility.** A repo with no base branch behaves exactly as today: no `base` field is written for a `main` feature, every existing test passes unchanged, and status output gains only fields that are absent or empty. Old `feature.json` files load without a rewrite.
*   **Speed of status.** Status on a base branch with 30 records stays under 2 s on Windows, measured by a fixture test; ancestry checks run once per feature. If the fixture misses the budget, the readers move to one `git cat-file --batch` process, a change inside the module that no caller sees.
*   **Hook cost.** A push that does not update `main` starts no PowerShell process. A push of `main` checks only the pushed range.
*   **No silent repair.** `undelivered-base` and `base-missing` are reported and change nothing.
*   **Plain language.** "Deliver `auto-reviewer`", "status on `auto-reviewer`" and "adopt `<file>`" are spoken requests. The lead maps them to the `feature.ps1` commands this design names; the user never types a script flag.
*   **Security.** The design adds three places where input reaches a command or a file write, each bounded:
    *   `commit-file` writes only repo-relative paths inside the repo and outside `.git/` (refused otherwise), into a worktree under the sibling `.xagent/` root.
    *   The hook runs code from paths fixed at install (`pwsh` and `<skill dir>`), quoted, and receives only git's own stdin; it passes no stdin text to a shell. A user who can edit `.git/hooks/` can already run anything on push, so the hook adds no new trust.
    *   Branch names from `Base:` lines and `base` fields are validated against the schema pattern before use, and every git call passes them as separate arguments (`Invoke-GitRepo`), never through a shell string.
    *   The `Xagent-Delivery` trailer is a record, not a credential: anyone can type it on a hand merge. It is a speed bump against accidents, consistent with the non-goal on server-side enforcement.

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| A wrong automatic base choice sends a feature's merges to the wrong branch. | The lead runs `resolve-base` and announces the base before `new` writes anything; `-Base` overrides; a brief/checkout disagreement refuses. |
| The user merges `main` the wrong way (into a feature, or the base branch into a feature's `main`). | Phase-boundary prose names the base branch; status's next step says "merge `main` into `<base>`" whenever it is behind. |
| A temporary commit worktree is left behind after a crash. | `New-TempWorktree` removes `tmp-*` worktrees of dead processes under the sibling `.xagent/` root before it creates one. |
| The hook blocks pushes after the skill is rolled back. | It fails open when the script or its records are missing, and it carries a versioned marker that `deliver` replaces. |
| A base branch is deleted after an unchecked merge into `main`. | Not detected (non-goal). Status reports `base-missing` for its features, which prompts the question. |
| The 18-site change misses a literal. | Site table (Technical Plan) plus a test that greps the scripts and stage files for `main` outside an allow-list. |

## Detailed Implementation Plan

### Target Files to Create/Modify

#### 1. `skills/feature/scripts/WorkGuard.psm1` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: New functions:
    *   `Get-FeatureBase` (record → base, `main` when absent), `Resolve-BaseBranch` (the order in [Choosing the base branch](#choosing-the-base-branch)) and `Resolve-MergeTarget` (feature name or checkout → target). The only readers of `base`.
    *   `Get-RecordedBaseBranches`: the definition under the [site table](#site-table).
    *   `Get-EffectiveStage`: the pseudocode in [Done, shipped and base missing](#done-shipped-and-base-missing); returns `base-missing`. `Get-InProgressFeatures` excludes `done`, `abandoned` and `base-missing`.
    *   `Get-FeatureList`: also reads `docs/features/` on every recorded base branch; rows gain `base` and `shippedToMain`.
    *   `Add-FilesToBranch`: [The off-checkout commit](#the-off-checkout-commit); never takes the lock; uses `Invoke-FeatureCommit` (moved into the module) on the checkout path.
    *   `Get-DocClaims`: [Claims and adoption](#claims-and-adoption).
    *   `New-TempWorktree` / `Remove-TempWorktree`: the one temporary-worktree helper, with its leftover sweep ([The off-checkout commit](#the-off-checkout-commit)); used by `Add-FilesToBranch` and `deliver -OnHost`.
    *   `Get-UndeliveredBaseCommits`: [Detecting a delivery that skipped deliver](#detecting-a-delivery-that-skipped-deliver).
*   **Why**: these rules are shared by `feature.ps1`, `light-cycle.ps1` and the hook check; one copy each.

#### 2. `skills/feature/scripts/feature.ps1` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**:
    *   `new`: `-Base`, `Resolve-BaseBranch`; writes `base` (non-`main` only); installs the hook with the first feature on a base branch; design-doc existence check reads `<base>:<path>`; global name check against `main`, recorded bases and `feature/*`.
    *   Sites 1, 2, 5–10 of the site table.
    *   `status`: `-Base`, the `base` block, the `bases` summary and the repo-wide `contradictions` in [Base-scoped status](#base-scoped-status); next-step strings in the new vocabulary.
    *   `reconcile`: kind `undelivered-base`; merge-in-progress on the feature's base; without `-Name`, only the repo-wide checks.
    *   `commit-records -AdoptReview <path>`: moves named review files into `docs/features/<name>/reviews/adopted/` ([Claims and adoption](#claims-and-adoption)).
    *   Abandon (site 7): the other-worktree check before switching.
    *   New subcommands `resolve-base` (read-only), `commit-file`, `deliver`, `check-push` (the hook's entry point: exit 0 clean, exit 3 undelivered with a one-line message, other exits are errors the hook ignores).
    *   `new` and `deliver` install `skills/feature/hooks/pre-push` per [The `pre-push` hook](#the-pre-push-hook).
*   **Why**: `feature.ps1` is the only writer of feature records and today's only path into `main`.

#### 3. `skills/feature/hooks/pre-push` (Create)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: The `sh` hook; `<skill dir>` placeholder filled in at install.
*   **Why**: Git for Windows runs hooks with `sh`; a short wrapper keeps non-`main` pushes free.

#### 4. `skills/feature/schemas/feature.schema.json` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: Optional `base` (string, `^(?!main$)(?!feature/)(?!fix/)[A-Za-z0-9._/-]{1,100}$`, no `..`, no trailing `/` or `.lock`).
*   **Why**: `Write-FeatureJsonFile` validates every write; the schema must land before any writer emits the fields.

#### 5. `skills/feature/schemas/status.schema.json` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: Optional `base` block, `bases` list, `base-missing` stage, `shippedToMain`, hook state.
*   **Why**: status output is schema-checked in tests.

#### 6. `skills/light-cycle/scripts/light-cycle.ps1` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: Sites 14–16: `start` accepts a checkout on `main` or on a recorded base branch, takes `baseSha` from it and cuts `fix/<name>` from it, records `target` in `cycle.json`; `merge` checks the checkout against `target`.
*   **Why**: small fixes on a base branch land on it and are covered by its next delivery.

#### 7. `skills/light-cycle/schemas/cycle.schema.json` (Modify)

*   **Type / Scope**: Script or schema.
*   **Proposed Changes**: Optional `target`, absent meaning `main`.
*   **Why**: old open cycles keep loading.

#### 8. `skills/feature/SKILL.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: Vocabulary; "never merge into `main` without signed-off" becomes "into its base branch"; entry-table rows "deliver `<branch>`", "status on `<branch>`", "adopt `<file>`"; the description gains "deliver"; the router's done definition; the router runs `reconcile -Repo <repo>` (repo-wide checks only) when no feature is selected and reports any contradiction first; active-feature selection wording.
*   **Why**: the router states the rules every stage relies on.

#### 9. `skills/feature/stages/deliver.md` (Create)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: When it applies, the `deliver` call, host-run approval on a sandbox-limit failure, what to report (merge, tested SHA, features still mid-build, hook state), never push.
*   **Why**: one stage file per request, as for sign-off.

#### 10. `skills/feature/stages/design.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: the lead runs `resolve-base` and announces the base before `new`; brief discovery reads `<base>:docs/briefs/<name>.md` and copies only pre-change briefs; adoption lists candidate review files and moves the named ones to `reviews/adopted/`; for an unadopted row the lead offers both routes.
*   **Why**: the design stage is where `new` runs and the brief is found.

#### 11. `skills/feature/stages/build.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: Phase-boundary merge of the base branch, never `main`.
*   **Why**: the phase-boundary merge must never bring `main` into a base feature.

#### 12. `skills/feature/stages/signoff.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: Drift range `<base>...feature/<name>`; `finish` merges into the base branch; as-built fold and post-merge fixes on the base branch; the report says "done on `<base>`, not yet delivered" for base features.
*   **Why**: sign-off is where the drift range, the merge target and the as-built fold are named.

#### 13. `skills/feature/stages/status.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: How to report the `base` block and the `bases` summary, `base-missing`, hook state, and the next step for each row kind.
*   **Why**: the status report must use the new vocabulary and rows.

#### 14. `skills/brainstorm/SKILL.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: Step 4: resolve the brief's base branch with `feature.ps1 resolve-base` (announced in one line, no question), write `Base:` (and `Source:`), commit with `feature.ps1 commit-file` on any branch, and report where it went; drop "commit nothing on other branches". New section "Starting from an existing doc": seed `r1/concept.md` from the doc (summarised when long), ask only its gaps.
*   **Why**: G4 and G6.

#### 15. `skills/light-cycle/SKILL.md` (Modify)

*   **Type / Scope**: Skill instructions (prose).
*   **Proposed Changes**: Start on `main` or a base branch; merge target is the cycle's `target`.
*   **Why**: the light-cycle prose names `main` as its only target.

#### 16. `skills/feature/tests/WorkGuard.Tests.ps1` (Modify)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: Unit tests for each new function: base resolution, `base-missing`, done on base vs shipped, recorded-base discovery, claims (each claim rule, folder limits), undelivered detection (fast-forward, `--no-ff` hand merge, delivered, partially delivered, `finish` and cycle merges not flagged), `Add-FilesToBranch` (current checkout, other worktree refusal, temporary worktree path, moved ref, leftover cleanup; the caller's index and working tree byte-identical before and after).

#### 17. `skills/feature/tests/feature.Tests.ps1` (Modify)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: `new` (each resolution source, `-Base`, mismatch refusal, name collision on a base branch, doc found on base branch), `finish` into a base branch (and the other-worktree refusal keeping `signed-off`), abandon target, reconcile kinds, status `base` and `bases`, `resolve-base` (each source, the feature-checkout case, the mismatch refusal), `deliver` (each refusal, red suite, moved SHA, unadopted docs listed not refused, trailer read back with `%(trailers:key=Xagent-Delivery)`, hook install/replace/skip), hook install at `new`, `Get-RecordedBaseBranches` (a brief-only base branch, a base whose finished feature branch was deleted), a phase-boundary merge of the base branch not adding sibling task ids, `check-push` exit codes, `commit-file`. A parallel fixture set builds a repo with a base branch. The `main`-literal test from Risks.

#### 18. `skills/feature/tests/TestHelpers.ps1` (Modify)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: A helper that builds a repo with a base branch, a delivered base and a hand-merged base.

#### 19. `skills/light-cycle/tests/light-cycle.Tests.ps1` (Modify)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: Start and merge on a base branch; an old `cycle.json` without `target`.

#### 20. `skills/light-cycle/tests/Routing.Tests.ps1` (Modify)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: Phrase rows for "deliver `<branch>`" (feature) and "small fix" on a base branch (light-cycle).

#### 21. `skills/feature/tests/hooks.Tests.ps1` (Create)

*   **Type / Scope**: Pester tests.
*   **Proposed Changes**: Runs the hook under Git for Windows' `sh` with sample stdin: non-`main` push exits 0 without `pwsh`, a clean `main` push passes, an undelivered one fails, a missing script fails open.

#### 22. `docs/test-plan.md` (Modify)

*   **Type / Scope**: Project docs.
*   **Proposed Changes**: A `base-branch` section: automated suites, live trials of CUJ 1–6, and the delivery of a real base branch.

#### 23. `CHANGELOG.md` (Modify)

*   **Type / Scope**: Project docs.
*   **Proposed Changes**: Under `[Unreleased]`: base branches, `deliver`, `commit-file`, the hook, `brainstorm` adoption, light-cycle on a base branch.

#### 24. `README.md` (Modify)

*   **Type / Scope**: Project docs.
*   **Proposed Changes**: A short "Large work on a base branch" section with the branch diagram and the five-word vocabulary.

#### 25. `docs/HANDOFF.md` (Modify)

*   **Type / Scope**: Project docs.
*   **Proposed Changes**: State after the build.

### Verification Plan

*   **Automated.** `pwsh -NoProfile -File scripts/test.ps1` passes on the host, with every existing test unchanged and the new tests in files 16–21. The sandbox run follows the existing host-run rules for tests that need `D:\`.
*   **Live trials** (recorded in `docs/test-plan.md`): CUJ 1 in a scratch repo; CUJ 2 with a real build in progress; CUJ 3 on a real base branch; CUJ 4 with a fast-forward hand merge and `git push` to a local bare remote; CUJ 5 by deleting a scratch base branch; CUJ 6 with a real light cycle.
*   **Compatibility check.** Status, reconcile and `new` on this repo before and after the change produce the same output for the six existing features (apart from new empty fields).

*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*
