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
*   **New `delegate.ps1` modes, new model roles or a `family` field in `models.json`.** The cycle uses existing profiles and roles, and takes a model's family from the existing `Get-RoleFamily` (D2).
*   **Changing the guard through a light cycle.** A diff that touches the merge command, `feature.ps1`, `delegate.ps1` or the light cycle's own gate rules stops for the user. Other wording fixes in skill files stay on the light path.

## Decisions

Decided in the brainstorm (`docs/briefs/light-cycle.md`, Key Decisions) and carried over without change: the cycle steps above; `fix/<name>` must not already exist, the start needs a clean tree on `main`, and the branch is deleted after a clean merge and kept on a stop; the `--no-ff` merge with a trailer and a CHANGELOG `[Unreleased]` entry; tests only through `-SandboxRun`, with no fallback to running them on the host; run ids `lc-<name>-…`; one progress line before each automatic step.

Decided while drafting (2026-12-07):

*   **D1. A new script plus a shared module.** The cycle's commands live in a new `skills/light-cycle/scripts/light-cycle.ps1`. The checks it shares with `feature.ps1` (is a feature in progress, is a cycle open, the repo lock, the `--no-ff` merge that aborts on conflict) move into a new module, `skills/feature/scripts/WorkGuard.psm1`, which both scripts import. Rejected: subcommands in `feature.ps1` (it grows by 400–600 lines and the two flows' merge code tangles); a separate script that runs `feature.ps1 status` as a subprocess (an extra process per call and a dependency on that command's JSON output).
*   **D2. Family comes from `Get-RoleFamily`.** `skills/delegate/scripts/Roles.psm1` already derives a model's family from its name prefix (`grok-4.7-high` → `grok`), and `feature.ps1 doctor` uses it. The cycle uses the same function on the model each run summary reports. This replaces the brief's `family` field in `models.json`: same check, no new config to keep in step.
*   **D3. The user's checkout stays on `main`.** `fix/<name>` is created as a branch without checking it out. Workers start from it in their own worktrees, and the script moves `fix/<name>` forward to each accepted worker commit (fast-forward only). The user's checkout never sits on `fix/<name>`, so a stop or a crash cannot strand it there. This answers the brainstorm's "checkout stranding" risk.
*   **D4. The script records evidence; the lead hands it over.** `delegate.ps1` prints its summary only to the screen. The lead saves each summary to a file and passes it to `light-cycle.ps1 record`. The script checks that the summary's run logs exist under `.xagent/runs/<id>/`, that its review file exists, and that its model is not blocked. It then reads agent, model, family and verdict from those files, not from the lead's words. Tests are not handed over: `light-cycle.ps1 test` runs `delegate.ps1 -SandboxRun` itself and records the result against the commit it tested.
*   **D5. Reviewers end with a verdict line.** Each review's task file asks the goldfish to end its report with exactly one line: `VERDICT: clean`, `VERDICT: findings` or `VERDICT: feature` (meaning the change meets the really-a-feature criteria). The script reads that line from the review file. A missing or malformed line counts as `findings`.

## Critical User Journeys (CUJs)

### CUJ 1: A clean small fix

*   **Given**: The repo is on `main` with a clean tree. No feature is in progress and no cycle is open.
*   **When**: The user says "small fix: the status report drops the last task".
*   **Then**: The lead proposes a name (`status-last-task`) and starts the cycle, which creates `fix/status-last-task` without leaving `main`. The lead writes the checklist and file list. One goldfish reviews it. The lead shows the user the checklist, the review findings and the sandbox environment check, and asks once for approval. After "approve", the user sees only progress lines: worker, diff review, compliance, tests, merge. The cycle ends with one `--no-ff` merge commit on `main` with the trailer `Xagent-Cycle: status-last-task`, a CHANGELOG entry, `fix/status-last-task` deleted and every run cleaned up.

### CUJ 2: A repair inside scope

*   **Given**: CUJ 1 up to the first diff review.
*   **When**: The diff review ends `VERDICT: findings` (a missing edge-case test), or the sandbox tests fail.
*   **Then**: The lead resumes the worker with the findings (fix-up round 1). The worker may touch only listed files and envelope files. A new diff review and a new test run follow on the new commit. The user is not asked. If a third round would be needed, the cycle stops and asks.

### CUJ 3: It turns out to be a feature

*   **Given**: The user started a cycle for "make status show token costs per phase".
*   **When**: The checklist review ends `VERDICT: feature` because a stored format changes.
*   **Then**: The cycle stops before asking for approval. The lead tells the user which criterion was hit and suggests designing it as a feature. `fix/<name>` is kept with no commits on it. The cycle record says `stopped` with the reason. Nothing runs until the user decides.

### CUJ 4: A session dies mid-cycle

*   **Given**: A cycle in phase `executing`, and the Claude Code session is closed.
*   **When**: The user opens a new session and says "small fix: …" or "design a feature for …".
*   **Then**: `light-cycle.ps1 start` (or `feature.ps1 new`) refuses: a cycle is open. The lead reports the open cycle's name, phase and branch, and what is left (worker worktrees). The user either says "drop the cycle", which runs `light-cycle.ps1 stop`, cleans up its runs and keeps the branch, or finishes it by hand.

### CUJ 5: A cycle tries to change its own guard

*   **Given**: This repo, and a checklist whose file list includes `skills/feature/scripts/WorkGuard.psm1`.
*   **When**: The lead runs `light-cycle.ps1 approve`.
*   **Then**: The script refuses: guard paths are listed. The lead tells the user that this change needs `feature` or a hand edit. If a guard path shows up only in the diff (the worker went out of scope), the merge refuses for the same reason.

## Technical Plan (Architecture)

### Components

```text
  user ── plain words ──> light-cycle skill (SKILL.md, prose, run by the lead)
                              │
            ┌─────────────────┼───────────────────────────┐
            v                 v                           v
   light-cycle.ps1      delegate.ps1                criteria.md
   start / record /     -Profile review (goldfish)   (shared size rule,
   approve / test /     -Profile code   (worker)      also read by
   merge / stop /       -SandboxRun     (tests,       brainstorm)
   status               called by light-cycle.ps1 test)
            │
            v
   WorkGuard.psm1  <──── feature.ps1 (new, finish, merge)
   in-progress check, open-cycle check,
   repo lock, merge-or-abort
            │
            v
   .xagent/light-cycle/<name>/   checklist.md, files.json, cycle.json
   refs/heads/fix/<name>         (never checked out by the user)
```

*   **`skills/light-cycle/SKILL.md`** — the skill the lead follows. It writes out the phases below in full, with `egm-lite` named as its ancestor. Section 2A's checklist shape and Section 4B's diff-review rubric are copied in where the goldfish task files need them; the vendored file is not referenced by section number. It also copies the `delegate.ps1` failure rules it needs (one retry; `sandbox:` errors stop; a usage limit stops; `sandbox: no free slot` and `agy: busy` handled as in `brainstorm`). It does not link to headings in `feature`.
*   **`skills/light-cycle/scripts/light-cycle.ps1`** — the only writer of `cycle.json` and the only command in the cycle that moves `fix/<name>` or `main`. One JSON object out per call, `ok: true` on exit 0 and `{ok: false, error}` on exit 1, like `feature.ps1`.
*   **`skills/feature/scripts/WorkGuard.psm1`** — shared by both scripts. It holds `Get-InProgressFeatures` and the helpers it needs (moved out of `feature.ps1` unchanged), `Get-OpenCycles` (reads `.xagent/light-cycle/*/cycle.json`), a repo-level lock at `.xagent/work.lock`, and `Invoke-MergeNoFfOrAbort` (the merge, conflict-file listing and `merge --abort` that `Invoke-MergeFeature` and `Invoke-FinishFeature` each do today).
*   **`skills/light-cycle/criteria.md`** — the really-a-feature criteria (G8). The checklist reviewer's task file includes it. `brainstorm` reads it at Step 4 when it is installed beside it.
*   **`skills/light-cycle/schemas/`** — `cycle.schema.json` and `files.schema.json`, checked on every write.

### Cycle files

All under `.xagent/light-cycle/<name>/`, git-ignored, never merged.

*   **`checklist.md`** — prose in `egm-lite`'s Section 2A shape: items, rationale, risks. Only people and goldfish read it.
*   **`files.json`** — the script's only input for paths. `primary` is the list of repo paths the change may touch. `test` is the sandbox test command. `envelope` sets `changelog` (on or off) and `fixtures` (extra glob patterns). The script never parses `checklist.md`.
*   **`cycle.json`** — the cycle record:
    *   `name`, `branch` and `baseSha` (`main` at start);
    *   `phase` and `stop` (the reason and the time, when stopped);
    *   `approved`: the SHA-256 of `checklist.md` and of `files.json`, the user's words and the time;
    *   `counters`: checklist rounds, fix-up rounds and total runs;
    *   `runs[]`: step, run id, agent, model, family, the commit the run saw, verdict and review file;
    *   `tests[]`: commit, status, exit code and run id;
    *   `compliance`: the commit and the lead's result.

### Phases

```text
start ─> checklist ─> checklist-review ─(clean, ≤2 rounds)─> awaiting-approval
   ─(approve)─> executing ─> diff-review ─(findings, ≤2 fix-ups)─> executing
                              └─(clean + compliance + tests)─> merging ─> merged
any phase ─(stop, cap, feature verdict, guard path, conflict)─> stopped
```

`light-cycle.ps1` commands and what each checks:

| Command | Does | Refuses when |
|---|---|---|
| `start -Name` | Creates `fix/<name>` at `main` (no checkout), writes `cycle.json` in `checklist` | Tree not clean or not on `main`; `fix/<name>` exists; a feature is in progress; a cycle is open; the name does not match `^[a-z0-9][a-z0-9-]{0,23}$` |
| `record -Step <checklist-review\|worker\|diff-review> -SummaryFile` | Checks and records one `delegate.ps1` run (D4). For `worker`, fast-forwards `fix/<name>` to the worker's commit. Increments the counters | Logs or review file missing; family equals the author's (checklist: none may be Claude, already blocked; diff review: the family of the latest worker run); the run cap is reached; a round cap is exceeded; a worker commit is not a descendant of `fix/<name>` |
| `approve -Quote` | Stores the hashes and the user's words, and moves to `executing` | No clean checklist review on the current hashes; `VERDICT: feature` recorded; `files.json` lists a guard path |
| `test` | Runs `delegate.ps1 -SandboxRun` with the `files.json` test command on `fix/<name>`'s head, and records the result with that commit | Not in `diff-review` |
| `compliance -Result <ok\|missing>` | Records the lead's item-by-item check for the current commit | Not in `diff-review` |
| `merge` | The guarded merge into `main` (below), deletes `fix/<name>`, moves to `merged` | Any check fails; the cycle moves to `stopped` with that reason |
| `stop -Reason` | Moves to `stopped`, keeps `fix/<name>` | Already merged |
| `status` | Lists open cycles with phase, branch and what remains | Never |

### The guarded merge

`merge` takes the repo lock and checks, in order:

1.  The phase is `diff-review`, `main` is checked out and the tree is clean.
2.  The hashes of `checklist.md` and `files.json` equal the approved ones.
3.  The last diff review is `VERDICT: clean`, saw the current `fix/<name>` head, and its family differs from the last worker's.
4.  The last test run passed on the current head.
5.  A compliance result of `ok` was recorded on the current head.
6.  Every changed path (`baseSha...fix/<name>`) is in `primary` or the envelope. Envelope paths are:
    *   `CHANGELOG.md`, when `changelog` is on;
    *   a file whose name contains `test` (any case), or that sits under a `test`, `tests` or `fixtures` folder;
    *   anything matching a `fixtures` pattern.
    Envelope changes total at most 200 lines.
7.  When the repo has a `CHANGELOG.md`, it changed.
8.  No changed path is a guard path. Guard paths, checked only where they exist in the repo: `skills/light-cycle/`, `skills/feature/scripts/`, `skills/delegate/scripts/` and `skills/delegate/models.json`.
9.  The whole diff is at most 600 changed lines. This is the mechanical part of the criteria.
10. No `VERDICT: feature` was recorded, and no counter is over its cap.

Then `Invoke-MergeNoFfOrAbort` merges with the message `fix(<name>): <first checklist line>` and the trailer `Xagent-Cycle: <name>`. A conflict aborts, moves the cycle to `stopped` with the conflicting files, and leaves `main` as it was.

### Caps

| Cap | Value | On hit |
|---|---|---|
| Checklist-review rounds | 2 | stop and ask |
| Fix-up rounds (worker runs after the first) | 2 | stop and ask |
| `delegate.ps1` runs per cycle, retries and failed runs included | 10 | stop and ask |
| Worker run time | `-TimeoutSec 1200` | stop and ask, no cold retry |
| Worker profile | `code` only | `code-hard` stops and asks |
| Lenses per review round | 1 | — |
| Envelope lines | 200 | merge refuses |
| Whole diff | 600 lines | merge refuses |

### Collisions (G6)

`WorkGuard.psm1`'s repo lock is taken by `feature.ps1 new`, `feature.ps1 finish`, `light-cycle.ps1 start` and `light-cycle.ps1 merge`. Under it, `feature.ps1 new` and `finish` refuse when `Get-OpenCycles` is not empty, and `light-cycle.ps1 start` refuses when a feature is in progress or a cycle is open. A cycle is open unless its phase is `merged` or `stopped`. Cycle runs do not pass `-Feature`, so they stay outside a feature's run cap. Inside a cycle, the skill runs one `delegate.ps1` call at a time.

### Run ids

Ids are `lc-<name>-<step><n>`: `c1`, `c2` for checklist reviews, `w1`…`w3` for workers, `d1`…`d3` for diff reviews and `t1`… for tests. With `<name>` at most 24 characters, the longest id is 33 characters, under `delegate.ps1`'s 49-character limit. `benchmarks/bench.py usage` counts the `lc-` prefix as its own group.

### Routing

`light-cycle`'s description fires on "small fix: X", "fix X with a light cycle", "light cycle for X" and close paraphrases. It does not fire on "design a feature for X", "let's brainstorm X", or a sentence that only mentions a fix. `feature` and `brainstorm` each gain a must-not-fire row naming `light-cycle`. A test reads the three `SKILL.md` descriptions and fails when two skills claim the same phrase.

## Non-Functional Requirements

*   **Cost.** The happy path is 1 checklist review, 1 worker, 1 diff review and 1 sandbox test run. From `benchmarks/REPORT.md` medians, that is about 0.35–0.6M tokens without cache and 7–12 minutes. The caps bound the worst case at 10 runs.
*   **Rollback.** Each cycle is one merge commit with an `Xagent-Cycle` trailer, so `git revert -m 1 <sha>` undoes it.
*   **Trust.** D4 guards against the lead forgetting or drifting, not against a lead that fakes a summary file. A faked file would need run logs on disk under `.xagent/runs/<id>/` to pass.

## Alternatives Considered

### Alternative A: Use `delegate` alone, with no new skill

*   **Pros**: Nothing new to build or maintain. `delegate` already runs workers, preflight reviews and merges.
*   **Cons**: No mandatory review before the worker runs, no recorded approval and no rule for when a merge into `main` is safe. Quality depends on what the lead remembers.
*   **Reason for Rejection**: Rejected by author: a mandatory cross-family review, one approval and a guarded merge are the core requirements, and `delegate` has none of them.

### Alternative B: Route the vendored `egm-lite` unchanged

*   **Pros**: No new process text. Upstream fixes arrive with each EGM sync.
*   **Cons**: Its spec review is optional, every phase needs a typed command, its checklist sits at the repo root, its goldfish runs as a Claude subagent, and it has no sandbox, no branch and no merge.
*   **Reason for Rejection**: Rejected by author: each of those conflicts with a rule here (mandatory non-Claude review, plain-language entry, sandboxed workers, guarded merge).

### Alternative C: Follow `egm-lite` with a list of differences, as `brainstorm` does with `egm-brainstorm`

*   **Pros**: A short skill file; drift from upstream is visible as a diff.
*   **Cons**: Upstream edits change the cycle silently (an optional spec review, command aliases, an extra halt). The difference list grows until it is a rewrite anyway, and the cycle then depends on upstream section numbers.
*   **Reason for Rejection**: Rejected by author (brainstorm round 2, item 7): the skill writes out its own phases and names `egm-lite` as its ancestor.

### Alternative D: Skip the checklist review or the user's approval on routine changes

*   **Pros**: Cheaper and faster for one-line fixes. `egm-lite`'s adaptive gating already does this.
*   **Cons**: A misunderstanding in the lead's checklist then passes the worker and the lead's own review unchecked.
*   **Reason for Rejection**: Rejected by author (brainstorm Step 1): at least one cross-family checklist review and one user approval are required in every cycle.

### Alternative E: The lead reviews the diff alone

*   **Pros**: One run fewer per round. The worker is already a non-Claude model.
*   **Cons**: The lead wrote the checklist, so a mistake baked into it passes the lead's diff review too.
*   **Reason for Rejection**: Rejected by author (brainstorm round 1): a goldfish from another family reviews the diff, and the lead checks compliance.

### Alternative F: Merge on the lead's word (prose-only guard)

*   **Pros**: No script; the skill stays prose like `brainstorm`.
*   **Cons**: Nothing stops a merge after a skipped review, a changed checklist, or tests that ran on an older commit. This is a third merge policy into `main`, unlike `feature.ps1 finish`, which refuses without recorded gates.
*   **Reason for Rejection**: Rejected by author (brainstorm rounds 1 and 2): one script command checks recorded evidence and refuses otherwise.

### Alternative G: A self-healing merge

*   **Pros**: Fewer stops. Stash a dirty tree, drop conflicting hunks outside the checklist, and escalate only what cannot be fixed automatically.
*   **Cons**: Each recovery changes what goes into `main` with nobody watching, and it can hide the drift the guard exists to catch.
*   **Reason for Rejection**: Rejected by author (brainstorm round 2): a refusal stops the cycle. Failed tests still go back to a repair round, as decided.

### Alternative H: A `family` field in `models.json`

*   **Pros**: Families are explicit and do not depend on how models are named.
*   **Cons**: A second source of truth beside `Get-RoleFamily`, which `feature.ps1 doctor` already uses, and one more field to keep in step on every model change.
*   **Reason for Rejection**: Rejected by author while drafting (D2): the existing function gives the same check. If a model name ever breaks the prefix rule, the fix goes into `Get-RoleFamily` for both users.

### Alternative I: Subcommands in `feature.ps1`, or a separate script that runs `feature.ps1 status`

*   **Pros**: Subcommands reuse the in-progress check and the merge code with no refactor. A subprocess call needs no change to `feature.ps1` beyond a small check.
*   **Cons**: Subcommands grow `feature.ps1` by 400–600 lines and tangle two merge flows. A subprocess adds a process per call and depends on `status`'s JSON output.
*   **Reason for Rejection**: Rejected by author while drafting (D1): a new script plus the shared `WorkGuard.psm1` module.

### Alternative J: Check out `fix/<name>` in the user's checkout, as `feature` does

*   **Pros**: Same model as `feature`; the user can look at the branch directly.
*   **Cons**: A stop or crash leaves the checkout on `fix/<name>`, and there is no `reconcile` to bring it back.
*   **Reason for Rejection**: Rejected by author while drafting (D3): the branch is only moved by the script, and the checkout stays on `main`.

### Alternative K: Resume an interrupted cycle

*   **Pros**: A crash late in a cycle does not waste the reviews and worker runs already done.
*   **Cons**: It brings back the pid files, killed-run handling and `reconcile` logic that made `feature.ps1` heavy, for a cycle meant to take minutes.
*   **Reason for Rejection**: Rejected by author (brainstorm round 2, item 6): a new session reports the open cycle's phase and waits. The cycle record keeps resume possible later.
