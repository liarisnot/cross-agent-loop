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
*   **The motivating base branch already exists.** It holds design and review docs written outside the skills and no code. Any design that ignores such docs leaves the first real base branch untracked.

## Goals

*   **G1. One recorded base branch per feature.** `feature new` writes `base` into `feature.json` (schema field, local branch-name pattern) and a start SHA. An absent `base` means `main`; existing records are not rewritten. The base branch is chosen automatically (the brief's `Base:` line, else a checked-out branch that is not `main` or `feature/*`, else `main`), announced in one line before anything is written, and can be overridden with `-Base`. A brief that disagrees with a non-`main` checkout is a refusal. Pass: tests for each choice, the override and the refusal; old records still load.
*   **G2. Every `main` rule reads the resolved merge target.** Branch point, `finish` target, `done`, drift range, rule-file diff, abandon target, reconcile checks, done listing, next-step text, the phase-boundary merge, the as-built fold, and `light-cycle`'s three literals, as listed in one site table. Pass: the existing suites pass unchanged for features without `base`, and a parallel set of fixtures with a base branch passes.
*   **G3. Done frees the lock when a piece lands on its base branch.** A signed-off feature merged into its base branch is done and no longer blocks `new` or `light-cycle start`. A signed-off feature whose recorded base branch does not exist is **base missing**: reported, not in progress. Pass: tests for done-on-base, shipped-to-`main` and base-missing.
*   **G4. Briefs reach their base branch at approval.** `brainstorm` commits an approved brief, with `Base:` (and `Source:` when adopted from a doc) lines, to its base branch at approval, also while the checkout is on a feature branch, through the off-checkout commit. The brief is committed once; `feature new` reads it from the base branch and never copies it. Pass: a brief approved while `feature/x` is checked out lands on the base branch, and the user's index, working tree and branch are unchanged.
*   **G5. Base-scoped status.** Compact rows for briefs, features and unadopted docs on a base branch; how far it is behind and ahead of `main`; whether every piece is finished; the hook state. On `main`, one summary line per recorded base branch. Status on a named base branch without checking it out. Pass: fixture repos with each row kind and each summary line.
*   **G6. Existing docs can be adopted.** One claim function decides which files in `docs/designs/` and `docs/briefs/` on a base branch are claimed. Unclaimed ones are unadopted rows. A rough doc is adopted by `brainstorm`'s new "Starting from an existing doc" step; a mostly complete design by `feature new -DesignDoc`. Review docs the user names at adoption move to `docs/features/<name>/reviews/adopted/`. Pass: tests of the claim function, and a trial on the motivating branch with no unadopted row left.
*   **G7. `main` receives a base branch only through a tested delivery.** `deliver` holds the repo lock, requires `main` to be merged into the base branch already, refuses with an open light cycle or unadopted rows, lists features still mid-build, runs the full suite on the base tip (sandbox first, approved host run as the fallback), and merges `--no-ff` with the trailer only on a green run of an unchanged SHA. It never pushes. Pass: one test per refusal, and the trailer read back exactly with `%(trailers:key=Xagent-Delivery)`.
*   **G8. A delivery that skipped `deliver` is visible.** Reconcile reports a base branch whose own commits (its first-parent chain) reached `main` without a covering delivery trailer, including fast-forwards, and never flags `finish` or `light-cycle` merges. A `pre-push` hook applies the same rule to pushes of `main` only, fails open, and its state shows in status. Pass: tests for a fast-forward, a `--no-ff` hand merge, a delivered base, and ordinary `finish` and cycle merges.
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
