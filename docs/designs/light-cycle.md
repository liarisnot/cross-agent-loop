# `light-cycle`: one reviewed checklist, one approval, one guarded merge for small changes

*   **Author:** Eugene Chin
*   **Status:** Draft
*   **Date:** 2026-12-06
*   **Brief:** [`docs/briefs/light-cycle.md`](../briefs/light-cycle.md) (approved 2026-12-06, two lens rounds)

--------------------------------------------------------------------------------

## Overview

This repo has two ways to get code written by a non-Claude worker. `delegate` runs one worker on a task file and leaves review, testing and merging to the lead's judgment. `feature` takes a change from design doc to `main` through three recorded gates, multi-lens design review, a plan and phased build. Bug fixes and refactors that need some thought but no design doc fit neither: `delegate` has no mandatory review before the worker runs and no rule for when a merge is safe, and `feature` costs far more than the change.

This design adds a third skill, `light-cycle`, beside `feature` and `delegate`. It descends from the vendored EGM `egm-lite` (`skills/feature/egm/skills/egm-lite/SKILL.md`) but writes out its own phases. One cycle runs as follows:

1. The lead writes a short checklist with a structured file list.
2. A goldfish from another model family reviews it (at most 2 rounds).
3. The user approves the checklist, with the review's findings beside it. This is the only planned touchpoint.
4. A Cursor worker carries it out in the sandbox on a `fix/<name>` branch.
5. A goldfish from another family reviews the diff against the approved checklist, the lead checks that every checklist item was done and nothing else, and the tests run in the sandbox. In-scope findings go back to the worker without a new approval (at most 2 rounds).
6. One script command checks recorded evidence that every step happened on the final commit, and only then merges `fix/<name>` into `main`.

Anything outside the plan (an unexpected error, a hit cap, a scope change, a finding that says the change is really a feature) stops the cycle and asks the user.

### Terms

*   **Lead:** the Claude Code session running the skill. It writes the checklist, checks compliance and talks to the user. It never runs as a worker or a goldfish.
*   **Cycle:** one run of `light-cycle` on one change, named `<name>`, on branch `fix/<name>`.
*   **Checklist:** the lead's plan for the change: what to change and why, a structured file list, the test command and risks. It descends from `egm-lite`'s `egm_lite_checklist.md` (Section 2A).
*   **File list:** the machine-readable part of the checklist: the paths the change may touch. It has a **primary set** (the files the checklist names) and an **envelope** (files allowed without being named: `CHANGELOG.md`, tests beside listed files and fixtures, under a size cap).
*   **Cycle record:** a small file under `.xagent/light-cycle/<name>/` written only by script commands. It holds the evidence the merge command checks: the approved checklist's hash, each review's and test run's id, model family and commit, round and run counters, and any stop.
*   **Goldfish:** a read-only `delegate.ps1 -Profile review` run on a non-Claude model with no conversation history; it sees only its task file and the repo.
*   **Family:** the vendor family of a model (for example Grok, GLM, Gemini, Composer). Two models are cross-family when their families differ. Today `models.json` does not record it.
*   **Really-a-feature criteria:** one shared list that decides when a change is too big for a light cycle. The checklist reviewer and the brainstorm brief both use it.
*   **`delegate.ps1`, `-SandboxRun`, `models.json`:** the script that runs one non-Claude agent in a sandboxed git worktree and prints a JSON summary; its mode that runs one command (here, the tests) in the sandbox; and the file mapping roles to ordered model candidates (`skills/delegate/models.json`).
*   **`feature.ps1`:** the `feature` skill's script and the only writer of feature state. `feature.ps1 status` lists features and their stages; `feature.ps1 new` creates one; `feature.ps1 finish` is today the only command that merges into `main`.

## The Problem

*   **Small changes pay the full `feature` price.** On 2026-11-12, step 6 of the `feature` build took two two-line functions through three design review rounds, about 30 Cursor runs, ten review lenses, a council and three gates, and about an hour of the user's time (`docs/HANDOFF.md`, "the `feature` skill is waterfall-shaped"). The open product question there names a light path for small and medium work as its main answer.
*   **`delegate` alone has no quality floor.** It runs a worker, but nothing makes the lead get a second opinion on the plan before the worker starts, nothing records that the user agreed to the plan, and the merge into `main` is whatever the lead decides. The quality of a small change depends on what the lead remembered to do.
*   **Upstream `egm-lite` does not fit this repo as it is.** It is vendored but not routed. Its spec review is optional, every phase is triggered by a typed command (`checklist`, `exec`, `goldfish`), its checklist sits at the repo root, it has no build sandbox and no merge, and its goldfish runs as a Claude subagent. Each of these conflicts with a rule here: plain-language entry, non-Claude reviewers, sandboxed workers, and no merge into `main` without code-enforced checks.
*   **An automatic merge is only as safe as what it checks.** The brainstorm's second round found that a merge check over file list, clean tree, tests and conflicts misses what actually makes a change safe: that the reviews ran, that the user approved *this* checklist, and that the review and tests saw the *final* commit. If those facts live only in skill prose and the lead's memory, the light path ends up with lower guarantees than `feature`, which refuses to merge without recorded gates.

## Goals

*   **G1. Plain-language entry.** "Fix X with a light cycle", "small fix: X" and close paraphrases start the skill. No slash command or parameter is typed. "Design a feature for X" still starts `feature`, and "let's brainstorm X" still starts `brainstorm`. Pass: each phrase in a fresh session starts the right skill, and a test checks that the three skills' descriptions do not claim the same trigger phrases.
*   **G2. One planned touchpoint.** In a cycle with no problems the user is asked exactly once: to approve the checklist, shown with its review findings and any sandbox environment build it needs. Everything after approval, including the merge, runs without asking. Pass: a clean trial cycle shows one user question.
*   **G3. Reviews from another family, enforced.** The checklist review and the diff review each run on a model whose family differs from the author's (the Claude lead for the checklist, the worker for the diff). The merge command checks the families of the runs that actually happened, after any fallback. Pass: a test where the diff reviewer falls back to the worker's family makes the merge refuse.
*   **G4. The merge checks evidence, not memory.** The merge command refuses unless the cycle record shows all of the following, each bound to the current `fix/<name>` commit where that applies:
    *   an approved checklist whose hash matches the file;
    *   a checklist review and a clean diff review;
    *   passing sandbox tests;
    *   changed files inside the file list and envelope;
    *   caps not exceeded and no "really a feature" flag;
    *   no conflict with `main`.
    Pass: a test per refusal reason.
*   **G5. Bounded cost.** A cycle uses the `code` worker profile only and one lens per review round. It is capped at 2 checklist-review rounds, 2 fix-up rounds and about 10 `delegate.ps1` runs including retries. A worker run times out at about 20 minutes. Hitting any cap stops and asks. Pass: the caps are script refusals, tested.
*   **G6. No collisions.** A cycle does not start while a feature is in progress or another cycle is open, and `feature.ps1 new` and `finish` refuse while a cycle is open. Pass: tests for both directions.
*   **G7. Stops are reportable.** Every stop cleans up its `delegate.ps1` runs, keeps `fix/<name>`, writes the reason into the cycle record and tells the user what remains. A new session that finds an open cycle reports its phase and waits. Pass: a killed session's cycle is reported correctly by the next one.
*   **G8. One size rule, two users.** The really-a-feature criteria live in one file. The checklist reviewer uses it to stop a cycle, and the brainstorm brief uses it to suggest a light cycle or a feature. Its mechanical items are also script refusals.

## Non-Goals

*   **Resuming a cycle across sessions.** A new session reports where an open cycle stopped and waits (G7). The user then starts over or finishes by hand. The cycle record makes a later resume possible; it is not in this version.
*   **Gates beyond checklist approval, councils and design docs.** Those are `feature`'s job.
*   **`feature` and `light-cycle` starting each other.** A cycle that hits the really-a-feature criteria stops and tells the user. It does not open a feature itself.
*   **Running beside a feature or another cycle.** One open piece of work per repo (G6).
*   **Changing or routing the vendored `egm-lite`.** It stays byte-identical to upstream (decision 001). `light-cycle` names it as its ancestor and writes out its own phases.
*   **New `delegate.ps1` modes or new model roles.** The cycle uses existing profiles and roles. Adding a `family` field to the existing candidates in `models.json` is in scope.
*   **Changing the guard through a light cycle.** A diff that touches the merge command, `feature.ps1`, `delegate.ps1` or the light cycle's own gate rules stops for the user. Other wording fixes in skill files stay on the light path.

## Decisions

Decided in the brainstorm (`docs/briefs/light-cycle.md`, Key Decisions) and carried over without change: the cycle steps above; `fix/<name>` must not already exist, the start needs a clean tree on `main`, and the branch is deleted after a clean merge and kept on a stop; the `--no-ff` merge with a trailer and a CHANGELOG `[Unreleased]` entry; tests only through `-SandboxRun`, with no fallback to running them on the host; run ids `lc-<name>-…` with `<name>` capped near 24 characters; one progress line before each automatic step.

## Open Questions

These need the author's choice in the Technical Plan:

*   **Q1. Where the merge command lives.** A new subcommand of `feature.ps1`, a new `light-cycle.ps1` beside it, or a `delegate.ps1` mode. This decides how the shared "anything in progress?" check (G6) is reused.
*   **Q2. Cycle record and file-list format.** JSON with a schema like `feature.json`, and the file list as a fenced JSON block inside the checklist or a separate file.
*   **Q3. Where the really-a-feature criteria live.** For example `skills/light-cycle/criteria.md`, read by both `light-cycle` and `brainstorm`.
*   **Q4. The concrete caps.** Envelope size cap, diff size cap, run cap and worker timeout values.
