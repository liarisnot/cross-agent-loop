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
*   **Unadopted doc:** a design or brief file under `docs/designs/` or `docs/briefs/` on a base branch that no record claims.
*   **Off-checkout commit:** a commit of one or more files onto a branch that is not checked out in the user's folder, made in a temporary worktree.
*   **Lead, goldfish, lens, `feature.ps1`, `light-cycle.ps1`, `delegate.ps1`, `WorkGuard.psm1`:** as in [`light-cycle`](light-cycle.md#terms). `WorkGuard.psm1` holds the in-progress check, the repo lock and the merge helper that `feature.ps1` and `light-cycle.ps1` share.

## The Problem

*   **Large work has no home between `main` and a feature.** A piece that is not working software on its own cannot merge into `main`, because `main` only receives working software. Today the only alternative is a branch the user manages by hand, outside every skill rule.
*   **Hand-managed branches are invisible to the skills.** Status, reconcile and the one-active-feature lock all read `main`. Briefs approved for later pieces are committed only when the checkout is on `main`. A user returning after a week to such a branch has to rebuild from memory which pieces are briefed, designed, built or merged.
*   **Git history cannot answer "which feature belongs to which branch".** Git does not record where a branch was cut from. Once the base branch and `main` merge into each other, ancestry and merge-base give wrong answers. Every brainstorm lens found this; membership has to be written down when a record is created.
*   **`main` has one gate today, and a base branch would bypass it.** `finish` refuses to merge into `main` without sign-off. A base branch merged into `main` by hand passes no check at all: no test run, no record. `light-cycle` adds a second path into `main`, also hardcoded.
*   **Existing branches hold docs no skill wrote.** A branch that becomes a base branch may already hold design docs written outside the skills. A design that ignores them leaves that branch partly untracked.

## Goals

*   **G1. One recorded base branch per feature.** `feature new` writes `base` into `feature.json` (schema field, local branch-name pattern). An absent `base` means `main`; existing records are not rewritten. The base branch is chosen automatically by one resolver that `new` and `brainstorm` both call (see [Choosing the base branch](#choosing-the-base-branch)), announced in one line before anything is written, and can be overridden with `-Base`. A brief that disagrees with a non-`main` checkout is a refusal. Pass: tests for each choice, the override and the refusal; old records still load.
*   **G2. Every `main` rule reads the resolved merge target.** Branch point, `finish` target, `done`, drift range, rule-file diff, abandon target, reconcile checks, done listing, next-step text, the phase-boundary merge, the as-built fold, and `light-cycle`'s three literals, as listed in one site table. Pass: the existing suites pass unchanged for features without `base`, and a parallel set of fixtures with a base branch passes.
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
*   **Then**: status shows two **unadopted** rows, one per design file, each with a suggested route ("design it as a feature" for the one with an implementation section, "brainstorm it" for the other) and nothing for the review files (they are outside the scanned folders). The user says "adopt auto-reviewer.md": `feature new -DesignDoc docs/designs/auto-reviewer.md` adopts it in place; the lead lists the review files and asks which belong to it; the named ones move to `docs/features/auto-reviewer/reviews/adopted/`. The user then says "brainstorm scoring-rules": brainstorm's new step seeds round 1 from the file and asks only its gaps; the approved brief carries `Source: docs/designs/scoring-rules.md`. Status shows no unadopted rows.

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
| `skills/feature/scripts/feature.ps1` | `new` gains `-Base` and `-DryRun` and records `base`. Every site in the [site table](#site-table) reads the resolved target. New subcommands `resolve-base`, `commit-file`, `deliver` and `check-push`. `status` gains `-Base`, base-scoped rows and the `main` summary. `reconcile` gains the `undelivered-base` contradiction. |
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
2.  The brief's `Base:` line, when a brief of that name exists (read from `.xagent/brainstorm/<name>/` or from a candidate branch, see [Reading from the base branch](#reading-from-the-base-branch)).
3.  When the checkout is `feature/<f>`: that feature's recorded base (`Get-FeatureBase`). This is the case of a brief approved while a feature builds (CUJ 2).
4.  The checked-out branch, when it is not `main`, `feature/*` or `fix/*`.
5.  `main`.

When 2 and 4 both apply and differ, it refuses: "brief says `<x>`, checkout is `<y>`; pass -Base". Two callers, no second copy of the order:

*   `feature.ps1 resolve-base -Repo <repo> -Name <name> [-Base <b>]` is read-only and prints the result. `brainstorm` calls it at approval and writes the result into the brief's `Base:` line. It works while a feature is in progress.
*   `feature.ps1 new` calls the same function. With `-DryRun` it prints the result and writes nothing, so the lead can state the base in chat before creating the feature.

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

`base-missing` is a derived stage like `done`: never stored, not counted by `Get-InProgressFeatures`. Status adds `shippedToMain` (feature branch is an ancestor of `main`) to each done row.

`Get-FeatureList` also reads `docs/features/` from every recorded base branch, not only from `main`, so a feature whose branch was deleted after `finish` is still listed as done on its base branch.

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
| 7 | Abandon: `switch main` (~922) | feature's base when it exists, else `main` |
| 8 | Reconcile: merge in progress only when on `main` (~2045) | when on `main` or on the feature's base |
| 9 | Reconcile: `merged-without-signoff` against `main` (~2055) | against the feature's base, and against `main` |
| 10 | Next-step strings "merged into main", "Run finish to merge into main" (~577, ~610) | "done on `<base>`", "Run finish to merge into `<base>`"; `main` features keep "main" |
| 11 | Task-trailer range, `feature(<name>): start` subject scan (~1250) unchanged. The scan follows first parents of `feature/<name>` only, so a merge of the base branch into the feature (a second parent) never brings a sibling feature's task trailers into the range. |
| 12 | Phase-boundary merge of `main` into the feature (`stages/build.md`) | merge the feature's base into it, never `main` |
| 13 | As-built fold and post-merge fixes after sign-off (`stages/signoff.md`) | on the feature's base |
| 14 | `light-cycle start`: `not on main` check (~272) | checkout must be the resolved target: `main` or a recorded base branch |
| 15 | `light-cycle start`: `branch fix/<name> main` (~308) | the checked-out target; recorded in `cycle.json` as `target` |
| 16 | `light-cycle merge`: `not on main` check (~1284) | `cycle.json` `target` |
| 17 | Test fixtures in `feature.Tests.ps1`, `WorkGuard.Tests.ps1`, `light-cycle.Tests.ps1` | unchanged, plus a parallel base-branch fixture set |
| 18 | Prose: `SKILL.md` (9), `stages/signoff.md` (6), `stages/build.md` (3), `stages/design.md`, `stages/status.md`, `skills/brainstorm/SKILL.md`, `skills/light-cycle/SKILL.md` (4) | the resolved target and the [vocabulary](#terms); each occurrence checked by hand |

A **recorded base branch** is a local branch other than `main`, `feature/*` and `fix/*` that is named as a base by a record, where the records are read from these trees: every `feature/*` tip (its `feature.json` `base`), and every candidate branch itself (the `Base:` lines of `docs/briefs/*.md` and the `base` of `docs/features/*/feature.json` in that branch's own tree). So a branch whose only record is a brief committed onto it, or a feature whose branch was deleted after `finish`, still makes it a base branch. `main`'s tree is read too, so a base branch whose records were delivered stays recorded while it exists. `Get-RecordedBaseBranches` computes the set with `git ls-tree` and `git show <ref>:<path>` (as `Get-FeatureJsonFromRef` does); it is the only list status, reconcile, `light-cycle` and the hook read.

### Reading from the base branch

Reads that today use the working tree read the base branch's ref when the checkout is not on it:

*   `new`'s "design doc already exists" check: `git cat-file -e <base>:<path>`. A file found there without `-DesignDoc` is an adoption prompt (adopt it, or pick another name).
*   Brief discovery in `stages/design.md`: `docs/briefs/<name>.md` is read with `git show <base>:docs/briefs/<name>.md`. The copy step (from `.xagent/brainstorm/` into `docs/briefs/`) runs only when the brief is not yet on the base branch, which after this change means a brief approved before it.

### The off-checkout commit

New subcommand `feature.ps1 commit-file -Repo <repo> -Branch <b> -Path <repo path> -From <file> -Message <m>` (repeatable `-Path`/`-From` pairs). It calls `Add-FilesToBranch`:

1.  The caller holds the repo lock. `commit-file` takes it itself (it is a top-level command); `Add-FilesToBranch` never does, so `new`, `finish` and `light-cycle` can call it inside their own lock.
2.  If `<b>` is the current checkout: refuse unless the paths are clean, then copy the files and commit them with the existing `Invoke-FeatureCommit` (named paths only).
3.  If `<b>` is checked out in another worktree: refuse, naming the worktree path. The way out is to run the same request from that worktree, where step 2 applies.
4.  Otherwise: `git worktree add --detach <repo>/.xagent/tmp/commit-<guid> <b>`, copy the files in, `git add`, `git commit` (identity, hooks, signing, line endings and modes all as a normal commit), then `git update-ref refs/heads/<b> <new> <old>` with `-m "<message>"`. On a moved ref, remove the worktree and start again from step 2, at most 3 times. Remove the worktree in `finally`.
5.  At start, any `<repo>/.xagent/tmp/commit-*` folder left by an interrupted run is removed with `git worktree remove --force` and `git worktree prune`.

It prints `{ok, branch, commit, checkout}`, which the lead turns into "Committed `<path>` to `<b>` at `<short sha>`; your checkout stays on `<checkout>`." It never merges.

### Base-scoped status

`feature.ps1 status` gains `-Base <branch>`. Scope: `-Base` if given; else the selected feature's base; else the checked-out branch when it is a recorded base branch. When the scope is a base branch, the output adds `base` with:

*   `rows`: `{name, kind: feature|brief|unadopted, stage, shippedToMain, next}`. Feature rows come from `Get-FeatureList` filtered by base. Brief rows are files in `docs/briefs/` on the base branch whose `Base:` names it and which have no `feature.json`. Unadopted rows come from `Get-DocClaims`.
*   `behind`, `ahead`: `git rev-list --left-right --count main...<base>`.
*   `allFinished`: no feature row is in progress.
*   `hook`: `installed`, `absent`, `foreign` or `hooksPath`.

On `main` with no feature selected, `status` adds `bases`: one entry per recorded base branch with counts (`briefs`, `inProgress`, `doneNotDelivered`, `unadopted`), `exists`, and its next step. If a status test on the 30-record fixture misses the speed budget (Non-Functional Requirements), object reads move to one `git cat-file --batch` process; not before.

### Claims and adoption

`Get-DocClaims -Base <b>` lists `docs/designs/*.md` and `docs/briefs/*.md` in `<b>`'s tree (`git ls-tree`). A path is claimed when:

*   it is `docs/briefs/<n>.md` and the file has a `Base:` line;
*   a `feature.json` in `<b>`'s tree or on a `feature/*` tip names it as `designDoc`;
*   a brief or `feature.json` names it in `Source:` / `source`.

Every other listed path is an unadopted row, with suggested route `design` when it has an implementation section by the existing gap check headings, else `brainstorm`. The lead may suggest the other route; the user decides. Reviews are never scanned. At adoption through `feature new -DesignDoc`, the lead lists files the base branch added outside `docs/designs/` and `docs/briefs/` whose names contain the design's name and asks which are its reviews; `feature.ps1 commit-records` moves the named ones to `docs/features/<name>/reviews/adopted/` on the feature branch. `Get-ReviewNumber` counts only `reviews/design-*.md`, so the subfolder does not change review numbering.

### Deliver

`feature.ps1 deliver -Repo <repo> -Base <b> [-Command <test>] [-OnHost -Quote <words>]`. Default `-Command` is `pwsh -NoProfile -File scripts/test.ps1` when that file exists on `<b>`; otherwise `deliver` refuses with "pass -Command". The command used is part of the returned summary.

1.  Take the repo lock. Refuse unless the checkout is `main` with a clean tree.
2.  Refuse unless `<b>` is a recorded base branch and exists.
3.  Refuse unless `main` is an ancestor of `<b>` ("merge `main` into `<b>` first").
4.  Refuse when `Get-OpenCycles` is not empty. Unadopted docs do not refuse: rows come from the base branch's tree, so a doc delivered to `main` unadopted is still a row on the base branch afterwards.
5.  Record `<sha>` = `rev-parse <b>`. Without `-OnHost`, run `delegate.ps1 -SandboxRun -Repo <repo> -Base <sha> -Command <test> -TimeoutSec 3600`. With `-OnHost`, run the command in a temporary detached worktree at `<sha>` and log the quote in the summary. A `sandbox: no free slot` error is returned as `status: slot-busy`, not as a failure.
6.  On a non-zero exit, stop: `{ok: true, delivered: false, tail}`.
7.  Refuse when `rev-parse <b>` is no longer `<sha>`.
8.  `Invoke-MergeNoFfOrAbort -Branch <sha> -Message "deliver(<b>)" -Trailer "Xagent-Delivery: base=<b> sha=<sha>"`.
9.  Install the hook if missing (below). Return `{ok, delivered: true, merge, sha, inProgress: [...features on <b> still mid-build], unadopted: [...paths], hook}`. Never push.

The lead follows a new `stages/deliver.md`: run without `-OnHost`; on a failure whose lines look like a sandbox limit, ask the user, quote the lines, and rerun with `-OnHost -Quote` on a clear yes, as phase tests do.

### Detecting a delivery that skipped deliver

`Get-UndeliveredBaseCommits -Base <b> [-Range <old>..<new>]`:

1.  `covered` := the highest `sha` from `Xagent-Delivery: base=<b>` trailers on `main`'s first-parent merges (read with `git log --first-parent --format=%(trailers:key=Xagent-Delivery,valueonly)`, stopping at the first match).
2.  `chain` := `git rev-list --first-parent <b> ^<covered>` (all of it when nothing is covered).
3.  Return the chain commits that are ancestors of `main` (or of `<new>`, in the hook). One `git merge-base --is-ancestor` on the newest such commit is enough: the chain is linear.

Reconcile runs it for every recorded base branch and reports kind `undelivered-base` with the base and the newest commit. `finish` merges and cycle merges are on the base branch's chain only as the merge commits made *on* the base branch, which deliveries cover; on `main` they never appear as chain commits of a base branch. A base branch deleted after an unchecked merge is not detected (non-goal).

### The `pre-push` hook

`skills/feature/hooks/pre-push`, about 25 lines of POSIX `sh`, with a marker line `# xagent-pre-push v1`:

*   It reads stdin lines `<local ref> <local sha> <remote ref> <remote sha>` and exits 0 unless a line has remote ref `refs/heads/main` and a non-zero local sha.
*   Only then it runs `<pwsh> -NoProfile -File <skill dir>/scripts/feature.ps1 check-push -Repo <repo> -Range <remote sha>..<local sha>`. The absolute paths of `pwsh` and `<skill dir>` are written into the hook at install, so it does not depend on the `PATH` Git gives `sh`.
*   It fails open: if `pwsh` or the script is missing, or the script exits with an error other than "undelivered", it prints a warning and exits 0.

`new` installs it when it records the first feature on a base branch, and `deliver` installs it if it is still missing, so the first hand merge is already guarded. Installing means: write it when `.git/hooks/pre-push` (in `--git-common-dir`) is absent and `core.hooksPath` is unset, or replace it when it carries an older marker. Otherwise the command reports the hook state (`foreign` or `hooksPath`) and goes on. Status reads the same state live on every call, so a missing guard is never silent.

### Failure handling

*   Every new refusal is one line of `{ok: false, error}` from the script, in the existing style.
*   `commit-file` failing at brief approval leaves the approved brief in `.xagent/brainstorm/<name>/` and reports the error; the lead does not retry beyond the script's own 3 attempts.
*   `deliver` never leaves a merge in progress: `Invoke-MergeNoFfOrAbort` aborts on conflict, and the conflict is reported.
*   A host-run temporary worktree for `deliver` is removed in `finally`; a leftover is removed at the next `deliver`.

## Alternatives Considered

### Alternative A: An epic skill with its own record and piece list

A new skill would keep a record per large piece of work, listing its features and briefs. Rejected by author: the branch already groups the work, and an epic record is a second, hand-kept source of truth that drifts from the branches it describes.

### Alternative B: A hand-edited backlog file

A file listing pieces not yet brainstormed. Rejected by author: tracking must be systematic. An idea the user has not discussed with the skills does not exist for them.

### Alternative C: Inferring membership from git ancestry or merge-base

Status would decide that a feature belongs to `auto-reviewer` because `auto-reviewer` is an ancestor of `feature/<name>`. Rejected: true only at the moment of branching. After the first merge between `main` and the base branch, every feature on either side looks like a member of both (all round 1 lenses).

### Alternative D: A tracked marker that declares a branch a base branch

A marker file or a `refs/xagent/bases/*` namespace. Rejected: an existing branch must be usable without an adoption commit. A branch is a base branch because a record names it.

### Alternative E: A remembered "current base branch" in `.xagent/`

Rejected: it goes stale, is not in git, and differs between checkouts. Scope comes from the checkout, or from a branch the user names.

### Alternative F: One active feature per base branch

Two features could then be in progress at once, on different base branches. Rejected: two in-progress features need two checkouts, and the skills assume one. With `done` meaning "merged into its base branch", the repo-wide lock frees as soon as a piece lands, which is what the user needed.

### Alternative G: Making `base` a required field

Rejected: every existing `feature.json` would fail validation, and old records would need a rewrite on their branches.

### Alternative H: Falling back to `main` when a base branch is missing

The round 1 rule. Rejected in round 2 (design_critic, structural, implementation_readiness): a piece finished into a base branch that was never delivered is not an ancestor of `main`, so it would turn back into in-progress work and hold the one-active-feature lock for ever. Replaced by the derived `base-missing` stage.

### Alternative I: Merging `main` straight into features

Rejected: every feature would resolve the same conflicts on its own, and history would form diamonds. Features merge their base branch in; the user merges `main` into the base branch once.

### Alternative J: Keeping a brief approved during a build in `.xagent/` until the checkout returns

Rejected by author: it is how pieces fall through the cracks, which is the case that started this design. The brief is committed to its base branch at approval.

### Alternative K: Switching the user's checkout to the base branch to commit a brief

Rejected: it breaks the clean-tree and wrong-branch rules in the middle of a build.

### Alternative L: Git plumbing with a temporary index for the off-checkout commit

`GIT_INDEX_FILE`, `hash-object`, `write-tree`, `commit-tree`, `update-ref`. Chosen in round 1 because it leaves no folder behind. Rejected by author in round 2: on Windows it needs about six fixes a normal `git commit` gets for free (line endings, file modes, case-only path collisions, signing and commit hooks, temporary index handling, missing identity), and it makes a different kind of commit from every other record commit. The temporary worktree is only used when the base branch is checked out nowhere, so it cannot clash.

### Alternative M: A fully manual merge of the base branch into `main`

Rejected by author: nothing would check that `main` receives working software.

### Alternative N: Testing the base tip while `main` has moved on

Rejected in round 2 (design_critic): the merge would produce a tree nobody tested. `deliver` requires `main` to be merged into the base branch first, so the tested tree is the merged tree.

### Alternative O: A delivery test command stored per base branch

Rejected in round 2 (zoom_out): a third place to name the suite, beside phase tests and the repo's own `scripts/test.ps1`. `deliver` defaults to the repo's suite and takes `-Command` otherwise.

### Alternative P: Deliver refusing while a feature on the base branch is mid-build

The round 1 rule. Rejected by author in round 2: an unfinished feature's commits are on `feature/<name>`, not on the base branch, so the refusal protects nothing and only makes the user wait. `deliver` lists those features instead.

### Alternative Q: Detecting skipped deliveries from merge commits on `main`

Report any merge of a recorded base branch into `main` without the trailer, or any merge whose second parent equals a recorded base tip. Rejected in round 2 (every lens): a plain `git merge <base>` fast-forwards whenever `main` is an ancestor of the base branch, which is exactly the state `deliver` requires, so there is often no merge commit at all. The first-parent-chain rule judges commits instead.

### Alternative R: A `pre-merge-commit` hook

Rejected: fast-forward merges never run it. `pre-push` sees both kinds.

### Alternative S: No hook, reconcile only

Rejected by author in round 2 (zoom_out argued for it): reconcile reports a bad merge only at the next status call, possibly after the push. The hook stops the push before it leaves the machine, and with the round 2 limits it costs nothing on pushes of other branches.

### Alternative T: Unadopted rows from `git diff <merge-base>..<base>`

The round 1 rule. Rejected in round 2: it lists every edited standing doc, and it empties itself after a delivery, so unadopted docs vanish into `main` unrecorded. Rows now come from the base branch's tree, limited to `docs/designs/` and `docs/briefs/`.

### Alternative U: Scanning all of `docs/` for unadopted docs

Rejected by author in round 2: every ordinary note would need a "dismiss" record to stop being a row.

### Alternative V: Matching stray review docs to their likeliest design, and asking once

Rejected in round 2: it needs a content matcher the repo does not have, and "asked once" needs a stored answer, which would be a new hand-kept record. Review files move only when the user names them at adoption.

### Alternative W: Adopting every existing doc through `feature new -DesignDoc` only

Rejected: rough notes would skip the brainstorm lenses, and the gap check would draft most of the design from scratch. `brainstorm` gets a small "Starting from an existing doc" step instead.

### Alternative X: Storing a start SHA for the task-trailer range

Chosen in brainstorm round 1. Rejected in design review 1 (zoom_out): `Get-XagentMergedTaskIds` already walks only first parents of `feature/<name>` back to `feature(<name>): start`, so merging the base branch in never adds a sibling's trailers. A stored copy would add a field to every record and a reconcile kind for when it goes stale.

### Alternative Y: Reporting a reverted delivery

Rejected in design review 1: `git revert` keeps the reverted commits as ancestors of `main`, so "no longer an ancestor of `main`" never happens after a revert; the check could only catch a reset. Listed as a non-goal.

### Alternative Z: Deliver refusing while unadopted docs exist

Decided by the lead in brainstorm round 2, to stop unadopted docs vanishing into `main`. Rejected in design review 1 (zoom_out): rows now come from the base branch's tree, so an unadopted doc stays a row after a delivery, and the refusal would block shipping a finished increment over an unrelated draft. `deliver` lists them instead.

### Alternative AA: Installing the hook only at the first `deliver`

Rejected in design review 1 (zoom_out): the first hand merge, before any delivery, would be unguarded. `new` installs it with the first feature on a base branch.

### Alternative AB: Writing the hook into a `core.hooksPath` folder, or refusing when a foreign hook exists

Raised in design review 1 (inventive_catalyst). Rejected by author's round 2 decision not to install over another tool's hooks: tools such as Husky regenerate that folder, and refusing would block deliveries over a local speed bump. Status reports `foreign` or `hooksPath` on every call instead.

## Open Questions

None. Every question from the two brainstorm rounds was decided by the author or by the lead from the lenses (brief, Key Decisions).

## Non-Functional Requirements

*   **Compatibility.** A repo with no base branch behaves exactly as today: no `base` field is written for a `main` feature, every existing test passes unchanged, and status output gains only fields that are absent or empty. Old `feature.json` files load without a rewrite.
*   **Speed of status.** Status on a base branch with 30 records stays under 2 s on Windows: object reads go through one `git cat-file --batch` process, and ancestry checks run once per feature.
*   **Hook cost.** A push that does not update `main` starts no PowerShell process. A push of `main` checks only the pushed range.
*   **No silent repair.** `undelivered-base` and `base-missing` are reported and change nothing.
*   **Plain language.** "Deliver `auto-reviewer`", "status on `auto-reviewer`" and "adopt `<file>`" are spoken requests; the user never types a script flag.

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| A wrong automatic base choice sends a feature's merges to the wrong branch. | `new -DryRun` lets the lead announce the base before anything is written; `-Base` overrides; a brief/checkout disagreement refuses. |
| The user merges `main` the wrong way (into a feature, or the base branch into a feature's `main`). | Phase-boundary prose names the base branch; status's next step says "merge `main` into `<base>`" whenever it is behind. |
| A temporary commit worktree is left behind after a crash. | `commit-file` and `deliver` remove `.xagent/tmp/commit-*` and their own host-run worktrees at start. |
| The hook blocks pushes after the skill is rolled back. | It fails open when the script or its records are missing, and it carries a versioned marker that `deliver` replaces. |
| A base branch is deleted after an unchecked merge into `main`. | Not detected (non-goal). Status reports `base-missing` for its features, which prompts the question. |
| The 18-site change misses a literal. | Site table (Technical Plan) plus a test that greps the scripts and stage files for `main` outside an allow-list. |

## Detailed Implementation Plan

### Target Files to Create/Modify

**Scripts and schemas**

1.  `skills/feature/scripts/WorkGuard.psm1` (modify). New functions:
    *   `Get-FeatureBase` (record → base, `main` when absent), `Resolve-BaseBranch` (the order in [Choosing the base branch](#choosing-the-base-branch)) and `Resolve-MergeTarget` (feature name or checkout → target). The only readers of `base`.
    *   `Get-RecordedBaseBranches`: the definition under the [site table](#site-table).
    *   `Get-EffectiveStage`: the pseudocode in [Done, shipped and base missing](#done-shipped-and-base-missing); returns `base-missing`. `Get-InProgressFeatures` excludes `done`, `abandoned` and `base-missing`.
    *   `Get-FeatureList`: also reads `docs/features/` on every recorded base branch; rows gain `base` and `shippedToMain`.
    *   `Add-FilesToBranch`: [The off-checkout commit](#the-off-checkout-commit); never takes the lock; uses `Invoke-FeatureCommit` (moved into the module) on the checkout path.
    *   `Get-DocClaims`: [Claims and adoption](#claims-and-adoption).
    *   `Get-UndeliveredBaseCommits`: [Detecting a delivery that skipped deliver](#detecting-a-delivery-that-skipped-deliver).
    *   Why: these rules are shared by `feature.ps1`, `light-cycle.ps1` and the hook check; one copy each.
2.  `skills/feature/scripts/feature.ps1` (modify).
    *   `new`: `-Base`, `-DryRun`, `Resolve-BaseBranch`; writes `base` (non-`main` only); installs the hook with the first feature on a base branch; design-doc existence check reads `<base>:<path>`; global name check against `main`, recorded bases and `feature/*`.
    *   Sites 1, 2, 5–10 of the site table.
    *   `status`: `-Base`, the `base` block and the `bases` summary in [Base-scoped status](#base-scoped-status); next-step strings in the new vocabulary.
    *   `reconcile`: kind `undelivered-base`; merge-in-progress on the feature's base.
    *   New subcommands `resolve-base` (read-only), `commit-file`, `deliver`, `check-push` (the hook's entry point: exit 0 clean, exit 3 undelivered with a one-line message, other exits are errors the hook ignores).
    *   `new` and `deliver` install `skills/feature/hooks/pre-push` per [The `pre-push` hook](#the-pre-push-hook).
    *   Why: `feature.ps1` is the only writer of feature records and today's only path into `main`.
3.  `skills/feature/hooks/pre-push` (create). The `sh` hook; `<skill dir>` placeholder filled in at install. Why: Git for Windows runs hooks with `sh`; a short wrapper keeps non-`main` pushes free.
4.  `skills/feature/schemas/feature.schema.json` (modify). Optional `base` (string, `^(?!main$)(?!feature/)(?!fix/)[A-Za-z0-9._/-]{1,100}$`, no `..`, no trailing `/` or `.lock`). Why: `Write-FeatureJsonFile` validates every write; the schema must land before any writer emits the fields.
5.  `skills/feature/schemas/status.schema.json` (modify). Optional `base` block, `bases` list, `base-missing` stage, `shippedToMain`, hook state. Why: status output is schema-checked in tests.
6.  `skills/light-cycle/scripts/light-cycle.ps1` (modify). Sites 14–16: `start` accepts a checkout on `main` or on a recorded base branch, cuts `fix/<name>` from it, records `target` in `cycle.json`; `merge` checks the checkout against `target`. Why: small fixes on a base branch land on it and are covered by its next delivery.
7.  `skills/light-cycle/schemas/cycle.schema.json` (modify). Optional `target`, absent meaning `main`. Why: old open cycles keep loading.

**Skill and stage prose**

8.  `skills/feature/SKILL.md` (modify). Vocabulary; "never merge into `main` without signed-off" becomes "into its base branch"; entry-table rows "deliver `<branch>`", "status on `<branch>`", "adopt `<file>`"; the description gains "deliver"; the router's done definition; active-feature selection wording. Why: the router states the rules every stage relies on.
9.  `skills/feature/stages/deliver.md` (create). When it applies, the `deliver` call, host-run approval on a sandbox-limit failure, what to report (merge, tested SHA, features still mid-build, hook state), never push. Why: one stage file per request, as for sign-off.
10. `skills/feature/stages/design.md` (modify). `new` announces the base (`-DryRun`) before creating; brief discovery reads `<base>:docs/briefs/<name>.md` and copies only pre-change briefs; adoption lists candidate review files and moves the named ones to `reviews/adopted/`; an unadopted row's route suggestion.
11. `skills/feature/stages/build.md` (modify). Phase-boundary merge of the base branch, never `main`.
12. `skills/feature/stages/signoff.md` (modify). Drift range `<base>...feature/<name>`; `finish` merges into the base branch; as-built fold and post-merge fixes on the base branch; the report says "done on `<base>`, not yet delivered" for base features.
13. `skills/feature/stages/status.md` (modify). How to report the `base` block and the `bases` summary, `base-missing`, hook state, and the next step for each row kind.
14. `skills/brainstorm/SKILL.md` (modify). Step 4: resolve the brief's base branch with `feature.ps1 resolve-base` (announced in one line, no question), write `Base:` (and `Source:`), commit with `feature.ps1 commit-file` on any branch, and report where it went; drop "commit nothing on other branches". New section "Starting from an existing doc": seed `r1/concept.md` from the doc (summarised when long), ask only its gaps. Why: G4 and G6.
15. `skills/light-cycle/SKILL.md` (modify). Start on `main` or a base branch; merge target is the cycle's `target`.

**Tests**

16. `skills/feature/tests/WorkGuard.Tests.ps1` (modify). Unit tests for each new function: base resolution, `base-missing`, done on base vs shipped, recorded-base discovery, claims (each claim rule, folder limits), undelivered detection (fast-forward, `--no-ff` hand merge, delivered, partially delivered, `finish` and cycle merges not flagged), `Add-FilesToBranch` (current checkout, other worktree refusal, temporary worktree path, moved ref, leftover cleanup; the caller's index and working tree byte-identical before and after).
17. `skills/feature/tests/feature.Tests.ps1` (modify). `new` (each resolution source, `-DryRun`, `-Base`, mismatch refusal, name collision on a base branch, doc found on base branch), `finish` into a base branch (and the other-worktree refusal keeping `signed-off`), abandon target, reconcile kinds, status `base` and `bases`, `resolve-base` (each source, the feature-checkout case, the mismatch refusal), `deliver` (each refusal, red suite, moved SHA, unadopted docs listed not refused, trailer read back with `%(trailers:key=Xagent-Delivery)`, hook install/replace/skip), hook install at `new`, `Get-RecordedBaseBranches` (a brief-only base branch, a base whose finished feature branch was deleted), a phase-boundary merge of the base branch not adding sibling task ids, `check-push` exit codes, `commit-file`. A parallel fixture set builds a repo with a base branch. The `main`-literal test from Risks.
18. `skills/feature/tests/TestHelpers.ps1` (modify). A helper that builds a repo with a base branch, a delivered base and a hand-merged base.
19. `skills/light-cycle/tests/light-cycle.Tests.ps1` (modify). Start and merge on a base branch; an old `cycle.json` without `target`.
20. `skills/light-cycle/tests/Routing.Tests.ps1` (modify). Phrase rows for "deliver `<branch>`" (feature) and "small fix" on a base branch (light-cycle).
21. `skills/feature/tests/hooks.Tests.ps1` (create). Runs the hook under Git for Windows' `sh` with sample stdin: non-`main` push exits 0 without `pwsh`, a clean `main` push passes, an undelivered one fails, a missing script fails open.

**Docs**

22. `docs/test-plan.md` (modify). A `base-branch` section: automated suites, live trials of CUJ 1–6, and the delivery of a real base branch.
23. `CHANGELOG.md` (modify). Under `[Unreleased]`: base branches, `deliver`, `commit-file`, the hook, `brainstorm` adoption, light-cycle on a base branch.
24. `README.md` (modify). A short "Large work on a base branch" section with the branch diagram and the five-word vocabulary.
25. `docs/HANDOFF.md` (modify). State after the build.

### Verification Plan

*   **Automated.** `pwsh -NoProfile -File scripts/test.ps1` passes on the host, with every existing test unchanged and the new tests in files 16–21. The sandbox run follows the existing host-run rules for tests that need `D:\`.
*   **Live trials** (recorded in `docs/test-plan.md`): CUJ 1 in a scratch repo; CUJ 2 with a real build in progress; CUJ 3 on a real base branch; CUJ 4 with a fast-forward hand merge and `git push` to a local bare remote; CUJ 5 by deleting a scratch base branch; CUJ 6 with a real light cycle.
*   **Compatibility check.** Status, reconcile and `new` on this repo before and after the change produce the same output for the six existing features (apart from new empty fields).

*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*
