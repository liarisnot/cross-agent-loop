# `light-cycle`: one reviewed checklist, one approval, one guarded merge for small changes

*   **Author:** Eugene Chin
*   **Status:** Approved
*   **Date:** 2026-12-06
*   **Amended:** 2026-12-08 and 2026-12-09, after design review 1 and its phase-9 re-check (`docs/features/light-cycle/reviews/design-1.md`, `design-2.md`); 2026-12-09, as-built notes from the build (see [As built](#as-built), marked "(as built)")
*   **Brief:** [`docs/briefs/light-cycle.md`](../briefs/light-cycle.md) (approved 2026-12-06, two lens rounds)

--------------------------------------------------------------------------------

## Overview

This repo has two ways to get code written by a non-Claude worker. `delegate` runs one worker on a task file and leaves review, testing and merging to the lead's judgment. `feature` takes a change from design doc to `main` through three recorded gates, multi-lens design review, a plan and phased build. Bug fixes and refactors that need some thought but no design doc fit neither. `delegate` has no mandatory review before the worker runs and no rule for when a merge is safe. `feature` took about 30 runs and an hour of the user's time for two two-line functions (see The Problem).

This design adds a third skill, `light-cycle`, beside `feature` and `delegate`. It descends from the vendored EGM `egm-lite` (`skills/feature/egm/skills/egm-lite/SKILL.md`) but writes out its own phases. One cycle runs as follows:

1. The lead writes a short checklist and a machine-readable file list.
2. A goldfish from another model family reviews them (at most 2 rounds).
3. The user approves the checklist, with the review's findings and any sandbox environment proposal beside it. This is the only planned touchpoint.
4. A Cursor worker carries out the checklist in the sandbox. The lead commits the worker's changes, and the script moves `fix/<name>` to that commit.
5. A goldfish from another family reviews the diff against the approved checklist, item by item, and the tests run in the sandbox. In-scope findings and failed tests go back to the worker without a new approval (at most 2 rounds).
6. One script command checks recorded evidence that every step happened on the final commit, and only then merges `fix/<name>` into `main`.

Anything outside the plan stops the cycle and asks the user: an unexpected error, a hit cap, a scope change, or a finding that meets the really-a-feature criteria.

### Terms

*   **Skill:** a Claude Code instruction file (`SKILL.md`) that the lead loads when the user's words match its description; see `README.md`.
*   **Lead:** the Claude Code session running the skill. It writes the checklist, launches runs, commits the worker's changes and talks to the user. It never runs as a worker or a goldfish.
*   **Cycle:** one run of `light-cycle` on one change, named `<name>`, on branch `fix/<name>`.
*   **Checklist:** the lead's plan for the change (`checklist.md`): what to change and why, the steps and the risks. Its shape follows `egm-lite`'s `egm_lite_checklist.md`.
*   **File list:** `files.json`, the script's only input for paths. `primary` lists the files the change may touch. The **envelope** is the set of files allowed without being listed: `CHANGELOG.md` when the flag is on, and new test files beside a `primary` file (D7). `test` is the sandbox test command.
*   **Cycle record:** `cycle.json` under `.xagent/light-cycle/<name>/`, written only by `light-cycle.ps1`. It holds the evidence the merge checks.
*   **Goldfish:** a read-only `delegate.ps1 -Profile review` run on a non-Claude model with no conversation history; it sees only its task file, the files handed to it and the repo.
*   **Family:** the vendor family of a model, the part of its name before the first `-` (`grok-4.7-high` → `grok`), as computed by `Get-RoleFamily`. Two runs are cross-family when their families differ.
*   **Verdict:** what `light-cycle.ps1` reads from a review file: `clean`, `findings` or `feature` (D5).
*   **Really-a-feature criteria:** one shared list (`skills/light-cycle/criteria.md`) that decides when a change is too big for a light cycle.
*   **`delegate.ps1`, `-SandboxRun`, `-SandboxEnv`, `models.json`:** the script that runs one non-Claude agent in a sandboxed git worktree and prints a JSON summary; its mode that runs one command (here, the tests) in the sandbox; its mode that reports, and with `-Apply` builds, the per-repo Python environments sandboxed runs need, returning a `proposal` with `needsApproval` and `text`; and the file mapping roles to ordered model candidates (`skills/delegate/models.json`). Every `delegate.ps1` run also appends one line to `runs.jsonl` in `%LOCALAPPDATA%\xagent\` (or `$env:XAGENT_LOG_DIR`).
*   **`feature.ps1`:** the `feature` skill's script and the only writer of feature state. `feature.ps1 new` creates a feature; `feature.ps1 finish` is today the only command that merges into `main`.

## The Problem

*   **Small changes pay the full `feature` price.** On 2026-11-12, step 6 of the `feature` build took two two-line functions through three design review rounds, about 30 Cursor runs, ten review lenses, a council and three gates, and about an hour of the user's time (`docs/HANDOFF.md`, "the `feature` skill is waterfall-shaped"). The open product question there suggests a light path for small and medium work.
*   **`delegate` alone enforces no checks before a merge.** It runs a worker, but nothing makes the lead get a second opinion on the plan before the worker starts, nothing records that the user agreed to the plan, and the merge into `main` is whatever the lead decides. The quality of a small change depends on what the lead remembered to do.
*   **Upstream `egm-lite` does not fit this repo as it is.** It is vendored but not routed. Its spec review is optional, every phase is triggered by a typed command (`checklist`, `exec`, `goldfish`), its checklist sits at the repo root, it has no build sandbox and no merge, and its goldfish is a subagent of the same harness (here, Claude). Each of these conflicts with a rule here: plain-language entry, non-Claude reviewers, sandboxed workers, and no merge into `main` without code-enforced checks.
*   **An automatic merge is only as safe as what it checks.** The brainstorm's second round found that a merge check over file list, clean tree, tests and conflicts misses what makes a change safe: that the reviews ran, that the user approved *this* checklist, and that the review and tests saw the *final* commit. If those facts live only in skill prose and the lead's memory, the light path has lower guarantees than `feature`, which refuses to merge without recorded gates.

## Goals

*   **G1. Plain-language entry.** "Small fix: X", "fix X with a light cycle", "light cycle for X" and close paraphrases start the skill. No slash command or parameter is typed. "Design a feature for X" still starts `feature`, and "let's brainstorm X" still starts `brainstorm`. Pass: each phrase in a fresh session starts the right skill, and `Routing.Tests.ps1` checks the phrase table against the three descriptions.
*   **G2. One planned touchpoint.** In a cycle with no problems the user is asked exactly once: to approve the checklist, shown with its review findings and the sandbox environment proposal, if there is one. Everything after approval, including the merge, runs without asking. Pass: a clean trial cycle shows one user question. (A failed environment build after approval is a stop; see Risks.)
*   **G3. Reviews from another family, enforced.** The checklist review runs on a non-Claude model (the lead is the author). The diff review runs on a family different from every worker run in the cycle. The script takes each run's model from `runs.jsonl`, after any fallback. Pass: `record` refuses a same-family diff review, and `merge` refuses a `cycle.json` edited to contain one.
*   **G4. The merge checks evidence, not memory.** The merge command refuses unless the cycle record shows:
    *   an approved checklist and file list whose hashes match the files;
    *   a checklist review on those hashes;
    *   a `clean` diff review of the current `fix/<name>` commit;
    *   passing sandbox tests on that commit;
    *   changed files inside `primary` and the envelope, and no guard path;
    *   counters inside the caps and no `feature` verdict.
    A merge conflict aborts the merge and stops the cycle. Pass: one test per refusal reason.
*   **G5. Bounded cost.** A cycle uses the `code` worker profile and one lens per review round. A clean cycle is 3 model runs. The worst cycle that stays within its rounds is 8 model runs: 2 checklist reviews, 3 worker runs and 3 diff reviews. The hard cap is 12 model runs, counting retries and failed launches, so retries fit within the 12-run cap. A worker run times out at 20 minutes (`-TimeoutSec 1200`). Hitting any cap stops and asks. Pass: the caps are script refusals, tested.
*   **G6. No collisions.** A cycle does not start while a feature is in progress or another cycle is open, and `feature.ps1 new` and `finish` refuse while a cycle is open. Pass: tests for both directions.
*   **G7. Stops are reportable.** Every stop cleans up the cycle's read-only review runs, keeps `fix/<name>` and the worker's worktree, writes the reason into the cycle record, and tells the user what remains. A new session that finds an open cycle reports its phase and waits. Pass: a killed session's cycle is reported correctly by the next one.
*   **G8. One size rule, two users.** The really-a-feature criteria live in one file. The checklist reviewer uses it to stop a cycle, and the brainstorm brief uses it to suggest a light cycle or a feature. The size limit and the guard paths are also script refusals.

## Non-Goals

*   **Resuming a cycle across sessions.** A new session reports where an open cycle stopped and waits (G7). The user then says "drop the cycle" or finishes by hand: commits on `fix/<name>` and merges it themselves, outside the skill. The cycle record makes a later resume possible; it is not in this version.
*   **Gates beyond checklist approval, councils and design docs.** Those are `feature`'s job.
*   **`feature` and `light-cycle` starting each other.** A cycle that hits the really-a-feature criteria stops and tells the user. It does not open a feature itself.
*   **Running beside a feature or another cycle.** One open piece of work per repo (G6).
*   **Changing or routing the vendored `egm-lite`.** It stays byte-identical to upstream (decision 001). `light-cycle` names it as its ancestor and writes out its own phases.
*   **New `delegate.ps1` modes, new model roles or a `family` field in `models.json`.** The cycle uses existing profiles, personas and roles. It adds two standard files to `skills/delegate/personas/` (D9) and takes a model's family from `Get-RoleFamily` (D2).
*   **Changing the guard through a light cycle.** A checklist or diff that touches a guard path stops for the user (D6).

## Decisions

Decided in the brainstorm ([brief](../briefs/light-cycle.md), Key Decisions) and carried over without change: the cycle steps above; `fix/<name>` must not already exist, and the start needs a clean tree on `main`; the branch is deleted after a clean merge and kept on a stop; the `--no-ff` merge with a trailer; tests only through `-SandboxRun`, with no fallback to running them on the host; run ids `lc-<name>-…`; one progress line before each automatic step.

Decided while drafting and in design review 1 (2026-12-07 and 2026-12-08):

*   **D1. A new script plus a shared module.** The cycle's commands live in a new `skills/light-cycle/scripts/light-cycle.ps1`. What it shares with `feature.ps1` moves into a new module, `skills/feature/scripts/WorkGuard.psm1`, which both scripts import: the in-progress check, the open-cycle check, the lock, the git wrapper and the merge that aborts on conflict. Rejected: subcommands in `feature.ps1`, which would grow by 400–600 lines and hold two merge flows with different follow-ups; and a separate script that runs `feature.ps1 status` as a subprocess, which costs an extra process per call and depends on that command's JSON output.
*   **D2. Family comes from `Get-RoleFamily`.** `skills/delegate/scripts/Roles.psm1` already derives a model's family from its name prefix, and `feature.ps1 doctor` uses it. This replaces the brief's `family` field in `models.json`: same check, no new config to keep in step.
*   **D3. The user's checkout stays on `main`.** `fix/<name>` is created without checking it out. The worker starts from it in its own worktree (`xagent/lc-<name>-w`). After the lead commits the worker's changes there, `record` moves `fix/<name>` forward to that commit with a compare-and-swap `git update-ref`, fast-forward only. A stop or a crash cannot leave the user's checkout on `fix/<name>`.
*   **D4. The script counts runs and reads models itself.** The lead launches each `delegate.ps1` run and passes its summary file to `light-cycle.ps1 record`, but the script does not trust the summary for what matters.
    *   It counts model runs by the `*.prompt.txt` files in every `.xagent/runs/lc-<name>-*` folder. `delegate.ps1` writes one per launch attempt, so a run the lead never recorded still counts.
    *   It takes agent and model from the newest `runs.jsonl` line with this repo and task id. It refuses if that line's model differs from the summary's.
    *   For reviews it reads the verdict from the review file under `.xagent/runs/<id>/`.
    *   Tests are not handed over: `light-cycle.ps1 test` runs `delegate.ps1 -SandboxRun` itself.
    Taken from inventive_catalyst and implementation_readiness in review 1; chosen by the author over having the script launch every run (Alternative M).
*   **D5. The verdict is read from what `delegate.ps1` writes.** A review file whose report came back as `review.schema.json` output (always for `agy`, sometimes for Cursor) holds a `## Verdict: ready|ready-with-fixes|not-ready` line, which `delegate.ps1` writes. A free-text report is asked, by its standard, to end with a line `VERDICT: clean` or `VERDICT: findings`. The script reads the verdict as follows:
    1.  **Feature.** Any line matching `^\s*REALLY-A-FEATURE:\s*(interface|size|trade-off|guard)\b` (case-sensitive criterion names from `criteria.md`) makes the verdict `feature`. The standard also asks for the quoted checklist line after the name; the script does not check the quote.
    2.  **Schema form.** Otherwise, the first line matching `^## Verdict:\s*(ready|ready-with-fixes|not-ready)\s*$` decides: `ready` is `clean`, anything else is `findings`.
    3.  **Text form.** Otherwise, the last line matching `^VERDICT:\s*(clean|findings)\s*$` decides.
    4.  **Neither.** Otherwise, the verdict is `findings`.
    5.  **Malformed feature line.** A line starting `REALLY-A-FEATURE:` without a valid criterion name turns a `clean` verdict into `findings`.

    Fixtures cover each case (file 12).
*   **D6. Guard paths are whole folders and files.**
    *   **What is guarded:**
        *   `skills/light-cycle/`;
        *   `skills/feature/scripts/` and `skills/delegate/scripts/`;
        *   `skills/delegate/models.json` and `skills/delegate/review.schema.json`;
        *   the two light-cycle standards in `skills/delegate/personas/` (D9).
    *   **Why:** a script cannot tell gate text in `SKILL.md` from other wording, and the approval rules live only in that prose.
    *   **Cost, accepted by the author:** even a typo fix in `skills/light-cycle/SKILL.md` stops for a hand edit or `feature`.
    *   **How it is checked:** only for paths that exist in the repo, case-insensitively, where a path matches when it equals the guard path or starts with it plus `/`.
*   **D7. Unlisted test files must sit beside a listed file.** The envelope accepts a new or changed file only when both hold:
    *   **Name:** it is a test file by name, matched on the file name, case-insensitively:
        *   starts with `test_` or `test-`;
        *   ends in `_test.<ext>`, `.test.<ext>` or `.spec.<ext>`;
        *   ends in `.Tests.ps1`, `Test.<ext>` or `Tests.<ext>`.
    *   **Place:** it sits in the folder of a `primary` file, or in that folder's `test`, `tests` or `fixtures` subfolder.

    Other fixtures go in `primary`. There is no glob list.
*   **D8. The diff reviewer checks compliance.** The diff review's standard asks for an item-by-item table: each checklist item `done` or `missing`, and each changed file tied to an item or marked `extra`. A `missing` or `extra` row makes the review a `findings` review. There is no separate lead `compliance` step: the lead wrote the checklist, so its own check would be the self-review Alternative E rejects. Chosen by the author in review 1 (inventive_catalyst, Major 2, option b).
*   **D9. Named personas and standards for the two reviews.**
    *   **Checklist review:** `-Persona implementation_readiness -Standard light-checklist-standard.md`. The `readiness` role (DeepSeek, then GLM) has no Claude candidate.
    *   **Diff review:** `-Persona codebase_details -Standard light-diff-standard.md`. The `judge-c` role (Gemini through `agy`, then GLM) shares no family with the `code` worker (`composer`).
    *   **Standards:** both are new files in `skills/delegate/personas/`, holding the rubrics adapted from `egm-lite`'s spec review and diff review, plus the verdict rules of D5. Passing `-Standard` replaces the persona's default standard.
    *   **If `models.json` changes:** when a resolved candidate breaks the family rule, `record` refuses and the cycle stops.
*   **D10. The lead commits the worker's changes.** Workers are told not to commit, and the sandbox blocks `git commit`. After each worker run, the lead stages in the worker worktree with the same cache excludes as `stages/build.md`. It commits with the message `fix(<name>): <title>`, or `fix(<name>): fix-up <k>` for round `k`. Then it runs `record -Step worker`. `<title>` is the first non-empty line of `checklist.md` with any leading `#` and spaces removed, cut by `Limit-CommitMessage`. `approve` refuses an empty title and prints the title, so the worker commit and the merge commit use the same string.
*   **D11. `CHANGELOG.md` is one switch.** `files.json` `changelog` defaults to `true` when the repo has a `CHANGELOG.md`. When it is `true`, `CHANGELOG.md` is in the envelope and must have changed. When it is `false`, `CHANGELOG.md` must not change unless it is in `primary`. The lead sets it to `false` only for a repo that does not log every fix. Whether the entry sits under `[Unreleased]` is the diff reviewer's check, not the script's.

## Critical User Journeys (CUJs)

### CUJ 1: A clean small fix

*   **Given**: The repo is on `main` with a clean tree. No feature is in progress and no cycle is open.
*   **When**: The user says "small fix: the status report drops the last task".
*   **Then**:
    1.  The lead proposes a name (`status-last-task`) and starts the cycle, which creates `fix/status-last-task` without leaving `main`.
    2.  The lead writes `checklist.md` and `files.json`, and one goldfish reviews them.
    3.  The lead shows the user the checklist, the review findings and the sandbox environment proposal, if there is one, and asks once for approval.
    4.  After "approve", the user sees only progress lines: worker, commit, diff review, tests, merge.
    5.  The cycle ends with one `--no-ff` merge commit on `main` with the trailer `Xagent-Cycle: status-last-task` and a CHANGELOG entry. `fix/status-last-task` is deleted and every run is cleaned up.

### CUJ 2: A repair inside scope

*   **Given**: CUJ 1 up to the first diff review.
*   **When**: The diff review comes back `findings` (a missing edge-case test, or a checklist item marked `missing`), or the sandbox tests fail.
*   **Then**: The lead resumes the worker with the findings (fix-up round 1), commits its changes, and runs a new diff review and a new test run on the new commit. The worker may touch only `primary` files and envelope files. The user is not asked. If a third worker round would be needed, the cycle stops and asks.

### CUJ 3: It turns out to be a feature

*   **Given**: The user started a cycle for "make status show token costs per phase".
*   **When**: The checklist review contains `REALLY-A-FEATURE: stored format — "add a costs field to state.json"`.
*   **Then**: `record` sets the cycle to `stopped` before any approval. The lead tells the user the criterion and suggests designing it as a feature. `fix/<name>` is kept with no commits on it. Nothing runs until the user decides.

### CUJ 4: A session dies mid-cycle

*   **Given**: A cycle in phase `executing`, and the Claude Code session is closed.
*   **When**: The user opens a new session and says "small fix: …" or "design a feature for …".
*   **Then**: `light-cycle.ps1 start` (or `feature.ps1 new`) refuses: a cycle is open. The lead runs `light-cycle.ps1 status` and reports the open cycle's name, phase and branch, and whether the worker's worktree still exists. The user either says "drop the cycle" or finishes it by hand. Dropping runs `light-cycle.ps1 stop`, which cleans up the review runs and keeps the branch and the worker worktree. The lead then gives the two commands that remove them, `git -C <repo> worktree remove <worker worktree>` and `git -C <repo> branch -D fix/<name> xagent/lc-<name>-w`, and says that the same name can be used again only after the cycle's folders under `.xagent/` are removed too.

### CUJ 5: A cycle tries to change its own guard

*   **Given**: This repo, and a `files.json` whose `primary` includes `skills/feature/scripts/WorkGuard.psm1`.
*   **When**: The lead runs `light-cycle.ps1 approve`.
*   **Then**: The script refuses: a guard path is listed. The lead tells the user that this change needs `feature` or a hand edit. If a guard path shows up only in the diff (the worker went out of scope), the merge refuses for the same reason.

## Technical Plan (Architecture)

### Components

```text
  user ── plain words ──> light-cycle skill (SKILL.md, prose, run by the lead)
                              │
            ┌─────────────────┼────────────────────────────┐
            v                 v                            v
   light-cycle.ps1      delegate.ps1                 criteria.md
   start / record /     -Profile review              (shared size rule,
   approve / test /       implementation_readiness    also read by
   merge / stop /         codebase_details            brainstorm)
   status               -Profile code (worker)
            │           -SandboxRun (called by light-cycle.ps1 test)
            v
   WorkGuard.psm1  <──── feature.ps1 (new, finish, merge)
   in-progress and open-cycle checks, lock,
   git wrapper, path matching, merge-or-abort
            │
            v
   .xagent/light-cycle/<name>/   checklist.md, files.json, cycle.json, task files, diffs
   refs/heads/fix/<name>         (never checked out by the user)
```

*   **`skills/light-cycle/SKILL.md`** — the skill the lead follows. It writes out the phases below in full and names `egm-lite` as its ancestor. It holds the literal `delegate.ps1` commands in [Run commands](#run-commands). It also copies, as its own text, the `delegate.ps1` failure rules it needs (see [Failure handling](#failure-handling)).
*   **`skills/light-cycle/scripts/light-cycle.ps1`** — the only writer of `cycle.json` and the only command that moves `fix/<name>` or merges into `main` for a cycle. It prints one JSON object per call: `ok: true` on exit 0 and `{ok: false, error}` on exit 1, like `feature.ps1`.
*   **`skills/feature/scripts/WorkGuard.psm1`** — shared by both scripts (file 1 lists its functions).
*   **`skills/light-cycle/criteria.md`** — the really-a-feature criteria (G8). The checklist reviewer gets it with `-TargetFile`. `brainstorm` reads it at Step 4.
*   **`skills/delegate/personas/light-checklist-standard.md` and `light-diff-standard.md`** — the two review rubrics (D9).
*   **`skills/light-cycle/schemas/`** — `cycle.schema.json` and `files.schema.json`, checked on every write and read.

### Cycle files

All under `.xagent/light-cycle/<name>/` (`<work>` below), git-ignored, never merged. `start` makes sure `.xagent/` is in `.git/info/exclude`.

*   **`checklist.md`** — prose: a title line, then items, rationale and risks. Only people and goldfish read it. The lead never edits it after `approve`.
*   **`files.json`**:

    ```json
    { "primary": ["src/status.ps1", "tests/status.Tests.ps1"], "test": "pwsh -NoProfile -File scripts/test.ps1 -Path tests", "changelog": true }
    ```

    All three properties are required and no others are allowed. `Test-Json` checks types; the script checks path rules in code (`Test-PrimaryPath`):
    *   repo-relative, forward slashes;
    *   no `*`, `?`, `[` or `]`;
    *   no `..` segment;
    *   no trailing `/`.
*   **`cycle.json`** (every property present; `null` where shown):

    ```json
    {
      "name": "status-last-task", "branch": "fix/status-last-task", "baseSha": "<40 hex> | null",
      "phase": "checklist | checklist-review | awaiting-approval | executing | diff-review | merged | stopped",
      "title": "<string> | null", "workerWorktree": "<absolute path> | null",
      "stop": { "reason": "<string>", "at": "<UTC ISO time>" } | null,
      "approved": { "checklistHash": "<64 hex>", "filesHash": "<64 hex>", "quote": "<string>", "at": "<time>" } | null,
      "counters": { "checklistReviews": 0, "workerRuns": 0, "diffReviews": 0, "tests": 0 },
      "runs": [ { "step": "checklist-review | worker | diff-review", "runId": "lc-<name>-c1", "ok": true,
                  "error": null, "agent": "cursor", "model": "deepseek-...", "family": "deepseek",
                  "commit": "<40 hex> | null", "verdict": "clean | findings | feature | null",
                  "checklistHash": "<64 hex> | null", "filesHash": "<64 hex> | null", "at": "<time>" } ],
      "tests": [ { "commit": "<40 hex>", "status": "ran | timeout", "exitCode": 0, "at": "<time>" } ]
    }
    ```

    *   **`runs[].commit`:**
        *   for a checklist review, the summary's `baseSha`;
        *   for a diff review, the summary's `baseSha`, which must be the `fix/<name>` tip;
        *   for a worker run, the worker worktree's `HEAD` after the lead's commit. It is not the summary's `baseSha`, which stays at the first commit across `-Resume` rounds.
    *   **Nullable fields:** `verdict` and the hashes are `null` on worker runs. `model`, `family`, `commit` and `verdict` are `null` on a failed run (`ok: false`).
    *   **`tests[].exitCode`** is `null` on `timeout`.
    *   **`workerWorktree`** is taken from the first worker summary's `worktree`.
    *   **A record that `stop` rebuilds** after a corrupt file has `baseSha`, `title`, `workerWorktree`, `approved` and `stop.reason` filled where known, and `null` otherwise. Its `runs` and `tests` are empty.
*   **Task files and diffs:** `c<k>.task.md`, `worker.task.md`, `fixup-<k>.task.md`, `d<k>.task.md` and `d<k>.diff`, written by the lead from the templates.

### Phases

```text
start ─> checklist ─(record c1)─> checklist-review ─(record c2)─┐
              │ clean c1                                         │ clean, or findings at round 2
              └──────────────> awaiting-approval <───────────────┘
                                   │ approve
                                   v
              ┌──────────────> executing ─(lead commits, record worker)─> diff-review
              │                                                          │
              └── findings or failed test, fix-up rounds left ───────────┤
                                                       clean review + passing test on the tip
                                                                         v
                                                                 merge ─> merged
any open phase ─(stop, cap, feature verdict, guard path, conflict, refused merge)─> stopped
```

| Command | Allowed in | On success | Refuses when |
|---|---|---|---|
| `start -Name` | no open cycle | creates `fix/<name>` at `main` (no checkout), `cycle.json` with phase `checklist` | tree not clean (tracked files) or not on `main`; `fix/<name>` exists; `.xagent/light-cycle/<name>/` or any of the six run folders for `<name>` exists; a feature is in progress; a cycle is open; name does not match `^[a-z0-9][a-z0-9-]{0,23}$` |
| `record -Step checklist-review -SummaryFile` | `checklist` (c1), `checklist-review` (c2) | stores the run with both file hashes. `feature` → `stopped`. `clean` → `awaiting-approval`. `findings` → `checklist-review` after c1, `awaiting-approval` after c2 | wrong phase; run id is not the next `c<k>`; any [record check](#record-checks) fails |
| `approve -Quote` | `awaiting-approval` | stores both hashes, the title and the quote, → `executing` | hashes differ from the last checklist review's; `files.json` fails its schema or path rules; a `primary` path is a guard path; the title is empty |
| `record -Step worker -SummaryFile` | `executing` | stores the run, moves `fix/<name>` to the worker branch head (D3), → `diff-review` | wrong phase; the worker worktree has changes `Test-MergeBlockingPorcelainLine` reports (tracked, or untracked files other than caches); worker head is not a strict descendant of `fix/<name>`; worker runs would exceed 3; any [record check](#record-checks) fails |
| `record -Step diff-review -SummaryFile` | `diff-review` | stores the run. `clean` stays in `diff-review`. `findings` → `executing` if worker runs < 3, else `stopped`. `feature` → `stopped` | wrong phase; the run's `baseSha` is not the `fix/<name>` tip; its family equals any worker run's; any [record check](#record-checks) fails |
| `test` | `diff-review` | runs the tests on the tip and handles the result as in [Test outcomes](#test-outcomes) | wrong phase; worker worktree missing, dirty, or not at the `fix/<name>` tip; a stored result for the tip already exists |
| `merge` | `diff-review` | the [guarded merge](#the-guarded-merge), deletes `fix/<name>`, → `merged` | any merge check fails: phase → `stopped` with the reason |
| `stop -Reason` | any phase but `merged` | → `stopped` with the reason; with a missing or unreadable `cycle.json`, writes a fresh record in `stopped` | — |
| `status` | always | lists cycles | — |

#### Record checks

`record` reads the summary JSON, then checks each of the following. Two kinds of failure skip the checks:

*   **A launch that never started.** Its summary has no `taskId`, it left no run folder and no `runs.jsonl` line, and it costs no run. The lead does not pass it to `record`: it follows [Failure handling](#failure-handling).
*   **A run that started and failed** (`ok: false` or `timedOut: true`). `record` stores it in `runs[]` with `ok: false`, its error, and the model from `runs.jsonl` if there is a line. It skips the verdict, review-file and worker checks and leaves the phase and `nextRunId` unchanged, because a retry reuses the id. Its prompt file already counts toward the cap.

For a run that succeeded:

*   The summary's `taskId` is the next expected id for the step (see [Run ids](#run-ids)).
*   `.xagent/runs/<taskId>/` exists.
*   The newest `runs.jsonl` line for this repo and task id names the same model, which `Test-ModelBlocked` (with `Read-ModelsConfig`) does not block.
*   For reviews, `reviewFile` exists under that folder, and the verdict is read from it (D5).
*   The total of `*.prompt.txt` files in the folders `.xagent/runs/lc-<name>-c1`, `-c2`, `-w`, `-d1`, `-d2` and `-d3` (exact names, not a prefix match) is at most 12 (D4). At 12, `record` stores the run and then sets the cycle to `stopped`.

#### Test outcomes

`test` wraps the command with `New-TaskTestWrapper` (UTF-8 output and the exit code, as `feature.ps1 verify` does). It reads the result with `ConvertFrom-DelegateSandboxResult`.

| `-SandboxRun` result | Stored in `tests[]` | Phase | `test` prints |
|---|---|---|---|
| `status: ran`, exit code 0 | yes, passed | stays `diff-review` | `ok: true` |
| `status: ran`, exit code ≠ 0, or `status: timeout` | yes, failed | `executing` if worker runs < 3, else `stopped` | `ok: true`, `passed: false`, the `tail` |
| `status: environment-missing` | no | unchanged | `ok: false`, `error: environment-missing`, and the `proposal` |
| `ok: false` (any `sandbox:` error, including `no free slot`) | no | unchanged | `ok: false` with the error |

For `environment-missing`, the skill runs `-SandboxEnv -Apply` when `proposal.needsApproval` is false and then reruns `test`. When `needsApproval` is true, it stops and shows `proposal.text`. `ok: false` follows [Failure handling](#failure-handling).

#### Output fields

Each command that addresses one cycle prints `ok`, `name` and `phase`. In addition:

*   `start` prints `branch` and `baseSha`.
*   `record` prints `step`, `runId`, `verdict`, `agent`, `model` and `nextRunId`.
*   `approve` prints `checklistHash` and `title`.
*   `test` prints `status`, `exitCode`, `commit` and the `tail` from `-SandboxRun`.
*   `merge` prints `mergeSha`.
*   `stop` prints `reason`.
*   `status` prints `cycles[]`, each with `name`, `phase`, `branch`, `fixSha`, `nextRunId`, `counters`, `runsLeft` (12 minus the prompt-file count), `stop`, and `workerWorktree` (its path, or `null` when it is gone). The skill reads `runsLeft` before each launch and stops at 0.

### Run ids

Ids are `lc-<name>-c1` and `lc-<name>-c2` for checklist reviews, `lc-<name>-w` for the worker, and `lc-<name>-d1` to `lc-<name>-d3` for diff reviews.

*   Fix-up rounds rerun the worker under the same id with `-Resume <sessionId>`. `skills/delegate/SKILL.md` documents that the same task id reuses its worktree and branch.
*   A retry of a failed launch reuses the id of the run it retries.
*   `record` and `status` print `nextRunId`, so the lead never picks an id itself.
*   With `<name>` at most 24 characters, the longest id is 30 characters, under `delegate.ps1`'s limit of 49.

### Run commands

`<repo>` is the output of `git rev-parse --show-toplevel`. `<work>` is `<repo>/.xagent/light-cycle/<name>`, written out as an absolute path. `delegate.ps1` is `pwsh -NoProfile -File <delegate dir>/scripts/delegate.ps1`. `light-cycle.ps1` is `pwsh -NoProfile -File <light dir>/scripts/light-cycle.ps1`. Every `light-cycle.ps1` call passes `-Repo <repo>` and, except `status`, `-Name <name>`, for example `light-cycle.ps1 record -Repo <repo> -Name <name> -Step worker -SummaryFile <work>/w.summary.json`. The script resolves `-Repo` to a full path with `Resolve-Repository` before comparing it with `runs.jsonl`.

```text
checklist review  delegate.ps1 -Profile review -Persona implementation_readiness -Standard light-checklist-standard.md
                    -Repo <repo> -Base main -TaskId lc-<name>-c<k> -TaskFile <work>/c<k>.task.md
                    -TargetFile <work>/checklist.md,<work>/files.json,<light dir>/criteria.md
worker            delegate.ps1 -Profile code -Repo <repo> -Base fix/<name> -TaskId lc-<name>-w
                    -TaskFile <work>/worker.task.md -TargetFile <work>/checklist.md,<work>/files.json -TimeoutSec 1200
fix-up round k    the worker line with -TaskFile <work>/fixup-<k>.task.md -Resume <sessionId>
lead commit       git -C <worktree> add -A -- . <cache excludes from stages/build.md>
                  git -C <worktree> commit -m "fix(<name>): <title>"   (or "fix(<name>): fix-up <k>")
diff              git -C <repo> diff --output=<work>/d<k>.diff <baseSha>...fix/<name>
diff review       delegate.ps1 -Profile review -Persona codebase_details -Standard light-diff-standard.md
                    -Repo <repo> -Base fix/<name> -TaskId lc-<name>-d<k> -TaskFile <work>/d<k>.task.md
                    -TargetFile <work>/checklist.md,<work>/files.json,<work>/d<k>.diff
summaries        the lead saves each delegate.ps1 summary to <work>/<c1|w|d1|...>.summary.json for record
tests (by script) delegate.ps1 -SandboxRun -Repo <repo> -Worktree <worker worktree> -Command <files.test> -TimeoutSec 900
```

Each review run is cleaned up right after its `record`, with `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>`, as `stages/build.md` and `brainstorm` do. `git diff --output` avoids PowerShell's UTF-16 redirection, as `stages/signoff.md` does. The tests run in the worker's worktree after `test` has checked that its head is the `fix/<name>` tip and that it has no uncommitted tracked changes. This is the same `-Worktree` form `feature.ps1 verify` uses. The 900-second test timeout is separate from the worker's 1200 seconds: a test run that times out is a failed test.

### The guarded merge

`merge` takes the repo lock (`.xagent/work.lock`) and checks, in order:

1.  The phase is `diff-review`, `main` is checked out, no merge is in progress, and the tree has no uncommitted tracked changes.
2.  The SHA-256 hashes of `checklist.md` and `files.json` equal the approved ones.
3.  The last diff review is `clean`, its `baseSha` is the current `fix/<name>` tip, and its family differs from every worker run's.
4.  The last test result passed (`status: ran`, exit code 0) on the current tip.
5.  Every changed path in `git diff --numstat -M <baseSha>...fix/<name>` is in `primary` or the envelope (D7, D11). Paths are compared case-insensitively with forward slashes. A rename counts as both its old and its new path. A binary file must be in `primary`.
6.  Envelope files total at most 200 changed lines (added plus deleted, from `--numstat`).
7.  `CHANGELOG.md` changed, when `changelog` is `true`.
8.  No changed path is a guard path (D6).
9.  The whole diff is at most 600 changed lines.
10. No `feature` verdict was recorded, and no counter is over its cap.

Then `Invoke-MergeNoFfOrAbort` merges `fix/<name>` with the message `fix(<name>): <title>` (the stored `title`) and the trailer `Xagent-Cycle: <name>`. A conflict, or an untracked file in the way, aborts the merge and sets the cycle to `stopped` with the files named. `main` stays as it was. After a clean merge the skill runs `delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w`, which now succeeds because the worker branch is merged into `main`.

### Caps

| Cap | Value | On hit |
|---|---|---|
| Checklist-review rounds | 2 | after a second `findings`, approval shows the open findings; there is no third round |
| Worker runs (first run plus fix-up rounds) | 3 | stop and ask |
| Diff reviews | 3, one per worker commit | — |
| Model runs per cycle (`delegate.ps1` launches, retries and failed launches included; test runs not included) | 12; a cycle within its rounds needs at most 8 | stop and ask |
| Test runs | one result per worker commit | — |
| Worker run time | `-TimeoutSec 1200` | stop and ask; no cold retry |
| Test run time | `-TimeoutSec 900` | counts as a failed test |
| Worker profile | `code` only | `code-hard` stops and asks |
| Lenses per review round | 1 | — |
| Envelope lines | 200 | merge refuses |
| Whole diff | 600 lines | merge refuses |

### Collisions (G6)

`WorkGuard.psm1`'s repo lock (`.xagent/work.lock`) is taken by `feature.ps1 new`, `feature.ps1 finish`, `light-cycle.ps1 start` and `light-cycle.ps1 merge`, always before any feature lock. Under it:

*   `feature.ps1 new` and `finish` refuse when `Get-OpenCycles` is not empty.
*   `light-cycle.ps1 start` refuses when a feature is in progress or a cycle is open.

A cycle is open unless its phase is `merged` or `stopped`. Each command that writes `cycle.json` also takes the per-cycle lock (`<work>/.lock`):

*   `start` and `merge` take the repo lock, then the cycle lock, and release them in reverse order;
*   `record`, `approve`, `test` and `stop` take only the cycle lock;
*   `stop` creates `<work>` if it is missing.

In `feature.ps1 new` and `finish`, the repo lock is taken before the tree, in-progress and open-cycle checks, and released in a `finally` block. Cycle runs do not pass `-Feature`, so they stay outside a feature's run cap. Inside a cycle, the skill runs one `delegate.ps1` call at a time.

### Failure handling

`SKILL.md` states these as its own rules:

*   **A failed run** (`ok: false` or `timedOut: true`): retry once with the same command. A retry counts toward the 12-run cap.
*   **A worker timeout:** stop. A timed-out run loses its session, and a cold rerun would start the work over.
*   **`sandbox: no free slot`** (from a run or from `test`) is not a failure: `delegate.ps1` already waited 60 seconds. If another session holds both slots, pause and tell the user.
*   **`agy: busy`** lets `delegate.ps1` run the role's next candidate. Tell the user in one line that Gemini was not used.
*   **Other `sandbox:` errors and a Cursor usage limit:** stop at once. No retry.
*   **`quota stop:`:** retry once.

### Routing

`light-cycle`'s description lists its triggers ("small fix: X", "fix X with a light cycle", "light cycle for X") before a sentence starting `Do not fire on`. That sentence lists "design a feature for X", "let's brainstorm X" and a sentence that only mentions a fix. `feature` and `brainstorm` each add "small fix: X" to their own `Do not fire on` sentence. `Routing.Tests.ps1` holds a fixed table of phrase → owning skill. For each phrase it checks two things:

*   the phrase appears in the owner's description before `Do not fire on`;
*   in every other description, the phrase appears only after `Do not fire on`, or not at all.

When `feature.ps1 new` or `finish` refuses because a cycle is open, the `feature` skill runs `light-cycle.ps1 status` and reports the cycle the same way CUJ 4 does.

## Risks & Mitigations

*   **The lead fakes evidence.** D4 reads run counts and models from files `delegate.ps1` writes, inside and outside the repo. A lead that edits `runs.jsonl` or a review file could still pass the checks. The design guards against a lead that forgets or drifts, not one that forges. The `Xagent-Cycle` trailer and the kept run logs make a cycle auditable afterwards.
*   **Lock races.** `Enter-FeatureLock`'s test-then-write is not atomic. Two sessions starting work in the same second could both pass. The lock is taken by creating the file with `FileMode.CreateNew`; on failure, the existing liveness test decides whether to take over a stale lock. The repo lock is always taken first, then a feature or cycle lock, so two commands cannot wait on each other.
*   **Windows path case.** Git paths and guard paths are compared case-insensitively with `/` separators, so `Skills/Feature/Scripts/x` still matches a guard path.
*   **Untracked files.** `Test-TreeClean` ignores untracked files, as `feature.ps1` does today. An untracked file in the way of the merge makes `git merge` fail, and the merge is then aborted and the cycle stops with the file named.
*   **Environment build after approval.** The approval shows the `-SandboxEnv -Base fix/<name>` proposal. After "approve", the lead runs `-SandboxEnv -Base fix/<name> -Apply` when a build was proposed. A failed build is a stop, which is a second question in an otherwise clean cycle. The build runs against the same commit the proposal was computed on, so a failure points at the environment, not the proposal.
*   **Corrupt cycle record.** An unreadable `cycle.json` counts as open and blocks `feature.ps1 new`. `light-cycle.ps1 stop` overwrites it with a `stopped` record, so one bad file cannot block the other skill for long.
*   **Pester in the sandbox.** Pester's HKCU test registry is denied in the sandbox, so test commands use `scripts/test.ps1` (which turns it off) or set `TestRegistry.Enabled = $false` themselves.
*   **Test suites that need the host.** This repo's `skills/delegate/tests` read the host drive and need a host run (`README.md`). A light cycle in this repo cannot change those files anyway: they sit beside guard paths, and a light cycle whose `test` command needs the host fails in the sandbox and stops.
*   **Model list changes.** A `models.json` edit could put the worker's family into the diff reviewer's role. `record` refuses that run, so the cycle stops instead of merging. The fix is in `models.json`, which a light cycle cannot touch (D6).
*   **Judgment criteria.** Of the really-a-feature criteria, only the size limit and the guard paths are mechanical. The others (a public interface or stored format change, more than one worker-sized task, an unresolved trade-off) rest on the checklist reviewer. D5's named-criterion rule makes its call auditable.

## Non-Functional Requirements

*   **Cost.** A clean cycle is 3 model runs and 1 sandbox test run. From `benchmarks/REPORT.md` medians, that is 0.35–0.6M tokens without cache and 7–12 minutes. The worst cycle that stays within its rounds is 8 model runs, and the hard cap is 12.
*   **Rollback.** Each cycle is one merge commit with an `Xagent-Cycle` trailer, so `git revert -m 1 <sha>` undoes it.
*   **Permissions.** Claude Code asks before each shell command that is not allowed in `~/.claude/settings.json`. `README.md` and `feature.ps1 doctor` list the allow rule for `light-cycle.ps1` beside those for `feature.ps1` and `delegate.ps1`, so a cycle runs without prompts (G2).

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
*   **Cons**: Upstream edits change the cycle silently (an optional spec review, command aliases, an extra halt). The difference list grows until it is a rewrite, and the cycle then depends on upstream section numbers.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), round 2, item 7): the skill writes out its own phases and names `egm-lite` as its ancestor.

### Alternative D: Skip the checklist review or the user's approval on routine changes

*   **Pros**: Cheaper and faster for one-line fixes. `egm-lite`'s adaptive gating already does this.
*   **Cons**: A misunderstanding in the lead's checklist then passes the worker and the lead's own review unchecked.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), Step 1): at least one cross-family checklist review and one user approval are required in every cycle.

### Alternative E: The lead reviews the diff alone

*   **Pros**: One run fewer per round. The worker is already a non-Claude model.
*   **Cons**: The lead wrote the checklist, so a mistake baked into it passes the lead's diff review too.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), round 1): a goldfish from another family reviews the diff. Since review 1 it also checks compliance (D8).

### Alternative F: Merge on the lead's word (prose-only guard)

*   **Pros**: No script; the skill stays prose like `brainstorm`.
*   **Cons**: Nothing stops a merge after a skipped review, a changed checklist, or tests that ran on an older commit. This is a third merge policy into `main`, unlike `feature.ps1 finish`, which refuses without recorded gates.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), rounds 1 and 2): one script command checks recorded evidence and refuses otherwise.

### Alternative G: A self-healing merge

*   **Pros**: Fewer stops. Stash a dirty tree, drop conflicting hunks outside the checklist, and escalate only what cannot be fixed automatically.
*   **Cons**: Each recovery changes what goes into `main` with nobody watching, and it can hide the drift the guard exists to catch.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), round 2): a refusal stops the cycle. Failed tests still go back to a repair round, as decided.

### Alternative H: A `family` field in `models.json`

*   **Pros**: Families are explicit and do not depend on how models are named.
*   **Cons**: A second source of truth beside `Get-RoleFamily`, which `feature.ps1 doctor` already uses, and one more field to keep in step on every model change.
*   **Reason for Rejection**: Rejected by author while drafting (D2): the existing function gives the same check. If a model name ever breaks the prefix rule, the fix goes into `Get-RoleFamily` for both users.

### Alternative I: Subcommands in `feature.ps1`, or a separate script that runs `feature.ps1 status`

*   **Pros**: Subcommands reuse the in-progress check and the merge code with no refactor. A subprocess call needs no change to `feature.ps1` beyond a small check.
*   **Cons**: Subcommands grow `feature.ps1` by 400–600 lines and put two merge flows with different follow-ups in one script. A subprocess adds a process per call and depends on `status`'s JSON output.
*   **Reason for Rejection**: Rejected by author while drafting (D1): a new script plus the shared `WorkGuard.psm1` module.

### Alternative J: Check out `fix/<name>` in the user's checkout, as `feature` does

*   **Pros**: Same model as `feature`; the user can look at the branch directly.
*   **Cons**: A stop or crash leaves the checkout on `fix/<name>`, and there is no `reconcile` to bring it back.
*   **Reason for Rejection**: Rejected by author while drafting (D3): the branch is only moved by the script, and the checkout stays on `main`.

### Alternative K: Resume an interrupted cycle

*   **Pros**: A crash late in a cycle does not waste the reviews and worker runs already done.
*   **Cons**: It brings back the pid files, killed-run handling and `reconcile` logic that make up most of `feature.ps1`'s state handling, for a cycle meant to take minutes.
*   **Reason for Rejection**: Rejected by author ([brief](../briefs/light-cycle.md), round 2, item 6): a new session reports the open cycle's phase and waits. The cycle record keeps resume possible later.

### Alternative L: The lead checks compliance and records it

*   **Pros**: No extra rubric for the diff reviewer. The lead knows what each checklist item meant.
*   **Cons**: The lead wrote the checklist, so its "every item done, nothing else" check is a self-review. A `compliance -Result ok` command records the lead's word as if it were evidence.
*   **Reason for Rejection**: Rejected by author in design review 1 (D8): the diff reviewer's standard asks for the item-by-item table, at no extra run.

### Alternative M: The script launches every `delegate.ps1` run

*   **Pros**: The lead cannot skip or hide a run, because the script both runs and records it.
*   **Cons**: Retries, `agy: busy`, usage-limit stops, sandbox errors and the 20-minute worker wait all move into the script. That duplicates the failure handling the skills keep in prose, and a single script call could run for half an hour.
*   **Reason for Rejection**: Rejected by author in design review 1 (D4): the script counts every run folder and reads models from `runs.jsonl`, which catches a skipped or hidden run without taking over the launches.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Implementation phases

Each phase leaves the tree working, and its tests pass before the next starts.

| Phase | Files | Gate |
|---|---|---|
| P1. Shared module | 1, 2 (all but the doctor rule), 3, 4 (all but the doctor test), 20 | `scripts/test.ps1 -Path skills/feature/tests` passes in the sandbox |
| P2. Cycle script | 5, 6, 12, 2 and 4 (the doctor rule and its test) | `scripts/test.ps1 -Path skills/light-cycle/tests` and `-Path skills/feature/tests` pass; `feature.ps1 doctor` prints three permission rules |
| P3. Skill text and reviews | 7, 8, 9, 10, 11, 13, 14, 15 | `scripts/test.ps1 -Path skills/light-cycle/tests` passes (including `Routing.Tests.ps1`) |
| P4. Reporting and docs | 16, 17, 18, 19 | `python benchmarks/bench.py usage` runs; manual routing checks in `docs/test-plan.md` |

Every gate runs through `delegate.ps1 -SandboxRun`.

### Target Files to Create/Modify

#### 1. `skills/feature/scripts/WorkGuard.psm1` (Create)

*   **Type / Scope**: PowerShell module shared by `feature.ps1` and `light-cycle.ps1`.
*   **Proposed Changes**:
    *   **Moved from `feature.ps1` unchanged** (same names and parameters, exported, so `feature.ps1`'s call sites do not change):
        *   git and files: `Invoke-GitRepo`, `Ensure-XagentExclude`, `Test-TreeClean`;
        *   feature listing: `Get-FeatureBranchNames`, `Get-FeatureJsonFromRef`, `Test-MergeBaseIsAncestor`, `Get-EffectiveStage`, `Get-FeatureList`, `Get-InProgressFeatures`, `Test-FeatureName`;
        *   path matching: `Normalize-ScopePath`, `Convert-ScopeGlobToRegex`, `Test-PathInScope`;
        *   worktree and messages: `Test-MergeBlockingPorcelainLine`, `Limit-CommitMessage`, `Resolve-Repository`;
        *   sandbox tests: `New-TaskTestWrapper`, `ConvertFrom-DelegateSandboxResult`.
        Before moving, the implementer lists every private function these call with `Select-String`. Any that is not listed here moves too and is added to this list in the as-built notes.
    *   **`Enter-WorkLock -Path <file> -Busy <message>` / `Exit-WorkLock -Path <file>`:**
        *   the body of `Enter-FeatureLock`, with the lock path and error text as parameters;
        *   creates the file with `[IO.File]::Open(..., CreateNew)`; when the file exists, the existing pid and start-time liveness test decides whether to take it over;
        *   module-scoped state is a stack, so a repo lock and a feature lock can be held together and are released in reverse order.

        `feature.ps1`'s `Enter-FeatureLock` and `Exit-FeatureLock` become one-line wrappers.
    *   **`Get-OpenCycles -Repository <path>`:** returns `name`, `phase` and `branch` for each `.xagent/light-cycle/*/cycle.json` whose phase is not `merged` or `stopped`. A file that fails to parse counts as open, named by its folder, with `phase: unreadable`.
    *   **`Invoke-MergeNoFfOrAbort -Repository -Branch -Message [-Trailer]`:**
        *   runs `git merge --no-ff -m <Message> [-m <Trailer>] <Branch>`, with no second `-m` when `-Trailer` is empty;
        *   on failure, lists the conflicting files and runs `merge --abort` when `MERGE_HEAD` exists;
        *   returns `{ok: false, conflicts, output}` instead of throwing; on success returns `{ok: true, mergeSha}`.
    *   **`Test-CycleName`:** `^[a-z0-9][a-z0-9-]{0,23}$`, kept separate from `Test-FeatureName`, which allows 31 characters.

#### 2. `skills/feature/scripts/feature.ps1` (Modify)

*   **Type / Scope**: The `feature` skill's script.
*   **Proposed Changes**:
    *   Import `WorkGuard.psm1` next to `Roles.psm1`, and delete the moved functions.
    *   **`Invoke-NewFeature`:** take `Enter-WorkLock` on `.xagent/work.lock` before `Enter-FeatureLock`. After the in-progress check, throw `a light cycle is open: <name> (<phase>)` when `Get-OpenCycles` is not empty.
    *   **`Invoke-FinishFeature`:** the same lock order and check, before `switch main`. The merge calls `Invoke-MergeNoFfOrAbort` with no trailer. When `conflicts` is not empty, it keeps today's branch (clear `signed-off`, log, commit, throw). Any other failure keeps today's non-conflict branch.
    *   **`Invoke-MergeFeature`:** the merge calls `Invoke-MergeNoFfOrAbort` with the trailer `Xagent-Task: <id>`. Error texts stay the same.
    *   **`Get-DoctorPermissionRules`:** add `Bash(pwsh -NoProfile -File <skills dir>/light-cycle/scripts/light-cycle.ps1 *)` when that file exists beside `feature`.
    *   No other behaviour change.

#### 3. `skills/feature/tests/WorkGuard.Tests.ps1` (Create)

*   **Type / Scope**: Pester 5 unit tests, using `TestHelpers.ps1`'s `New-TestRepo`.
*   **Proposed Changes**:
    *   **`Get-OpenCycles`:** no folder gives an empty list; `merged` and `stopped` are excluded; `checklist`, `executing` and an unreadable file are included.
    *   **Locks:**
        *   a live holder refuses with the given message;
        *   a dead pid or a mismatched start time is taken over;
        *   two locks are held and released in reverse order.
    *   **`Invoke-MergeNoFfOrAbort`:**
        *   a clean merge returns `mergeSha`, with two parents and the trailer;
        *   an empty trailer gives a one-paragraph message;
        *   a conflict returns the file list and leaves no `MERGE_HEAD`.
    *   **Paths:** `Test-PathInScope` is case-insensitive on forward-slash paths.

#### 4. `skills/feature/tests/feature.Tests.ps1` (Modify)

*   **Type / Scope**: Pester tests for `feature.ps1`.
*   **Proposed Changes**:
    *   **Moved path functions.** The `path rules (unit)` block loads `Normalize-ScopePath`, `Convert-ScopeGlobToRegex` and `Test-PathInScope` with `Import-Module` on `WorkGuard.psm1`. It keeps `Get-FeatureFunctionScript` only for `Get-OverlapKey` and `Test-OverlapKeysOverlap`, because that helper parses `feature.ps1` alone. Any other test that loads a moved function the same way gets the same change.
    *   **New tests (P1):**
        *   `new` refuses while a fixture `cycle.json` with phase `executing` exists;
        *   `finish` refuses the same way;
        *   `new` succeeds when the only cycle is `merged`.
    *   **Doctor (P2):** the `reports prerequisites` test's `permissionRules` count becomes 3 when `skills/light-cycle/scripts/light-cycle.ps1` exists beside `feature`, otherwise 2. It reads that from the real tree, which has the file from P2 on.

#### 5. `skills/light-cycle/scripts/light-cycle.ps1` (Create)

*   **Type / Scope**: PowerShell 7.4 script; the light cycle's only state writer.
*   **Proposed Changes**:
    *   **Parameters:** positional `Subcommand` (`start`, `record`, `approve`, `test`, `merge`, `stop`, `status`), `-Repo`, `-Name`, `-Step`, `-SummaryFile`, `-Quote`, `-Reason`.
    *   **Imports:** `../../feature/scripts/WorkGuard.psm1`, and `../../delegate/scripts/Roles.psm1` for `Get-RoleFamily`, `Read-ModelsConfig` and `Test-ModelBlocked`.
    *   **Behaviour:** each subcommand follows the [Phases](#phases) table, [Record checks](#record-checks), [Output fields](#output-fields) and [The guarded merge](#the-guarded-merge). `cycle.json` is validated against `cycle.schema.json` with `Test-Json` before every write, and `files.json` at `approve` and `merge`. The caps are constants at the top of the file, with the values in [Caps](#caps).
    *   **`runs.jsonl`:** read from `$env:XAGENT_LOG_DIR`, else `%LOCALAPPDATA%\xagent\`. The newest line whose `repo` (compared as a full path, case-insensitively) and `taskId` match is the run's record.
    *   **Moving `fix/<name>`:** `git update-ref refs/heads/fix/<name> <new> <old>` after checking that `<old>` is an ancestor of `<new>`.
    *   **`test`:** resolves `delegate.ps1` the way `feature.ps1` does, honouring `XAGENT_DELEGATE_SCRIPT` for tests. It runs the `-SandboxRun -Worktree` command in [Run commands](#run-commands) and stores `status`, `exitCode` and the tested commit. Only `status: ran` with exit code 0 passes.
    *   **`merge`:** runs from `main`. After a clean merge it deletes `fix/<name>` with `git branch -d` (now merged) and does not touch `xagent/lc-<name>-w`; the skill's cleanup removes it.
    *   **`stop`:** works without a readable `cycle.json`.

#### 6. `skills/light-cycle/schemas/cycle.schema.json` and `skills/light-cycle/schemas/files.schema.json` (Create)

*   **Type / Scope**: JSON Schema (draft 2020-12, as the `feature` schemas).
*   **Proposed Changes**:
    *   **`cycle.json`:** the fields in [Cycle files](#cycle-files).
        *   `phase` is one of `checklist`, `checklist-review`, `awaiting-approval`, `executing`, `diff-review`, `merged`, `stopped`.
        *   `verdict` is `clean`, `findings` or `feature`; `step` is `checklist-review`, `worker` or `diff-review`.
        *   Commit fields are 40-character hex; hashes are 64-character hex.
    *   **`files.json`:**
        *   `primary`: a non-empty array of repo-relative file paths matching `^[^*?\[\]]+$`, with no `..` segment and no trailing `/`;
        *   `test`: a non-empty string;
        *   `changelog`: a boolean;
        *   no other properties.

#### 7. `skills/light-cycle/SKILL.md` (Create)

*   **Type / Scope**: Claude Code skill (prose).
*   **Proposed Changes**:
    *   **Frontmatter:** `name: light-cycle`, and a description in the [Routing](#routing) format.
    *   **Paths:** `<light dir>`, `<delegate dir>` and `<feature dir>` are defined from the skill's base directory, as in `brainstorm`.
    *   **Start:**
        *   say at the start that closing the session drops the cycle;
        *   propose a name and run `start`;
        *   show a refusal as is;
        *   when a cycle is open, run `status` and report it (CUJ 4).
    *   **Checklist:** write `checklist.md` (title line first) and `files.json`. Check the file list against `criteria.md` before any review.
    *   **Checklist review:** write `c<k>.task.md` from template 9, run the command in [Run commands](#run-commands), then `record`. A `feature` verdict ends the cycle with the criterion named (CUJ 3). At most 2 rounds.
    *   **Approval:**
        *   run `delegate.ps1 -SandboxEnv -Repo <repo> -Base fix/<name>` (read-only);
        *   show the checklist, the latest review's findings and `proposal.text`, and ask once;
        *   on a clear yes, run `approve`, then `-SandboxEnv ... -Apply` if a build was proposed;
        *   an unclear reply gets one confirming question.
    *   **Execute:** write `worker.task.md` from template 10, run the worker, commit (D10), then `record -Step worker`.
    *   **Diff review:** write `d<k>.diff` and `d<k>.task.md` from template 11, run the review, then `record`.
    *   **Test, then merge.** After the merge, run `delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w`.
    *   **Fix-up:** on `findings` or a failed test, write `fixup-<k>.task.md` with the findings or the test tail, resume the worker with `-Resume`, commit, and repeat from the diff review.
    *   **Stops:**
        *   run `stop`;
        *   run `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>` for each review id;
        *   keep the worker's worktree and branch;
        *   report `fix/<name>`, the worker worktree path and the stop reason.
    *   **Failure rules:** the rules in [Failure handling](#failure-handling), as local text. No `-Feature` on any run, one run at a time, and one progress line before each automatic step.
    *   **Invariants:**
        *   no worker before `approve`;
        *   no merge except through `light-cycle.ps1 merge`;
        *   never a Claude model for a goldfish or worker;
        *   never pass `-Agent` or `-Model`;
        *   the lead never edits `checklist.md` or `files.json` after `approve`.

#### 8. `skills/light-cycle/criteria.md` (Create)

*   **Type / Scope**: Shared reference text.
*   **Proposed Changes**: The really-a-feature criteria, each with a short name used in `REALLY-A-FEATURE:` lines and one example:
    *   `interface`: a public interface or stored format changes;
    *   `size`: more than one worker-sized task (over 600 changed lines, the whole-diff cap, or over 20 worker minutes, the worker timeout);
    *   `trade-off`: an unresolved design trade-off;
    *   `guard`: the change touches a guard path (D6).

    The first section says which are mechanical (`size` by lines, `guard`) and which are judgment.

#### 9. `skills/light-cycle/templates/checklist-review.md` (Create)

*   **Type / Scope**: Task-file template for the checklist goldfish.
*   **Proposed Changes**:
    *   names the three files handed over with `-TargetFile` and the repo as read-only context;
    *   states the round number;
    *   from round 2 on, includes the previous round's findings and what the lead changed.

#### 10. `skills/light-cycle/templates/worker.md` (Create)

*   **Type / Scope**: Task-file template for the worker.
*   **Proposed Changes**:
    *   **What to do:** carry out `checklist.md` exactly, touching only `primary` files and test files beside them.
    *   **Tests:** run the `files.json` test command while working, with a filtered command while iterating (see `skills/delegate/SKILL.md`, "The loop" step 2).
    *   **When finished:** write `.xagent/result.json`. Do not commit.
    *   **Fix-up variant:** lists the findings or the failing test tail.

#### 11. `skills/light-cycle/templates/diff-review.md` (Create)

*   **Type / Scope**: Task-file template for the diff goldfish.
*   **Proposed Changes**: Names the checklist as a fixed contract, `files.json`, and `d<k>.diff` (handed over with `-TargetFile`, so a reviewer without shell access can read it). Asks for the item table of D8.

#### 12. `skills/light-cycle/tests/light-cycle.Tests.ps1` and `skills/light-cycle/tests/fixtures/` (Create)

*   **Type / Scope**: Pester 5 tests.
*   **Setup:**
    *   They use `New-TestRepo` (dot-sourced from `skills/feature/tests/TestHelpers.ps1`), set `XAGENT_LOG_DIR` to a test folder, and use `skills/feature/tests/fixtures/fake-delegate.ps1` through `XAGENT_DELEGATE_SCRIPT` for `test` (the `-Worktree` form it already supports).
    *   A helper `New-FakeRun` writes `.xagent/runs/<id>/<stamp>-<agent>.prompt.txt`, an optional review file, a summary file and a `runs.jsonl` line.
*   **Fixtures:**
    *   `summary-review-ok.json` and `summary-worker-ok.json`;
    *   `summary-failed.json`;
    *   `review-clean-text.md`, `review-findings-text.md` and `review-feature.md`;
    *   `review-ready-schema.md` and `review-not-ready-schema.md`;
    *   `review-feature-schema.md` (the line inside a Blocker description) and `review-feature-bad-criterion.md`;
    *   `review-both-forms.md` (a `## Verdict:` and a `VERDICT:` line).
*   **Tests:** one per refusal in the [Phases](#phases) table and per merge check 1–10, plus:
    *   a clean end-to-end path (`start`, `record` ×3, `approve`, `test`, `merge`) whose merge commit has the trailer and two parents, and whose `fix/<name>` is deleted;
    *   D5 verdict parsing: each fixture, plus `REALLY-A-FEATURE:` with and without a criterion name;
    *   a fix-up round, and a fourth worker run that is refused;
    *   a run folder the lead never recorded, which still counts toward the cap;
    *   a `record` after the 12th launch, which stores the run and stops the cycle, and `status.runsLeft` counting down;
    *   `start` refusing when a run folder for the name already exists, and `lc-status` folders not counting for a cycle named `status-last-task`;
    *   a summary whose model differs from `runs.jsonl`, which is refused;
    *   a same-family diff review refused at `record`, and a `cycle.json` edited to hold one, refused at `merge`;
    *   a checklist edited after `approve`, refused at merge;
    *   a test result on an older commit, refused at merge;
    *   the envelope:
        *   a test file beside a `primary` file is accepted;
        *   one in an unrelated folder is refused;
        *   `greatest.ps1` is not a test file;
    *   an envelope over 200 lines, refused;
    *   a rename and a binary file;
    *   `CHANGELOG.md` with `changelog` `true` and `false`;
    *   `stop` on an unreadable `cycle.json`, writing a record that passes the schema;
    *   each row of [Test outcomes](#test-outcomes), using `XAGENT_FAKE_SANDBOX`;
    *   a failed run (`ok: false`) stored without changing the phase or `nextRunId`;
    *   a `status` listing one open cycle and one stopped cycle.

#### 13. `skills/light-cycle/tests/Routing.Tests.ps1` (Create)

*   **Type / Scope**: Pester test.
*   **Proposed Changes**: Reads the `description` frontmatter of `skills/{feature,brainstorm,light-cycle}/SKILL.md`. It checks the fixed phrase table in [Routing](#routing):
    *   for `light-cycle`: "small fix: X", "fix X with a light cycle", "light cycle for X";
    *   for `feature`: "design a feature for X";
    *   for `brainstorm`: "let's brainstorm X".

#### 14. `skills/delegate/personas/light-checklist-standard.md` and `skills/delegate/personas/light-diff-standard.md` (Create)

*   **Type / Scope**: Review standards (D9).
*   **Proposed Changes**:
    *   **Checklist standard:** missing steps, wrong or missing files in `primary`, an unclear test command, untested paths, and unverified assumptions, adapted from `egm-lite` Section 2B. Then the criteria check: a `REALLY-A-FEATURE: <criterion> — "<quoted checklist line>"` line for each criterion met.
    *   **Diff standard:** correctness, edge cases, test coverage, YAGNI, and drift from the checklist, adapted from `egm-lite` Section 4B. Then the D8 item table, and a check that a `CHANGELOG.md` entry sits under `[Unreleased]` when changed.
    *   **Both:** end a free-text report with `VERDICT: clean` or `VERDICT: findings`, and state that a JSON report's `verdict` of `ready` means clean.
    *   **JSON-schema reviewers** (always `agy`) put the D8 item table in the `paraphrase` field, so it shows even with `verdict: ready`. A `REALLY-A-FEATURE:` line goes first in a Blocker finding's `description`, where it starts its own line.

#### 15. `skills/feature/SKILL.md`, `skills/feature/stages/design.md`, `skills/feature/stages/signoff.md` and `skills/brainstorm/SKILL.md` (Modify)

*   **Type / Scope**: Skill prose.
*   **Proposed Changes**:
    *   **`feature/SKILL.md`:**
        *   add "small fix: X" to the description's `Do not fire on` sentence and to the entry-point table's must-not-fire row;
        *   add a router note: when `new` or `finish` refuses with `a light cycle is open`, run `light-cycle.ps1 status` and report it as in CUJ 4.
    *   **`stages/design.md`:** add the new refusal to `new`'s refusal list.
    *   **`stages/signoff.md`:** add it to `finish`'s refusal list.
    *   **`brainstorm/SKILL.md`:**
        *   add "small fix: X" to its `Do not fire on` sentence;
        *   in Step 4, when `<skill dir>/../light-cycle/criteria.md` exists and no criterion applies, offer "fix it as a light cycle";
        *   before Step 4 copies the brief to `docs/briefs/`, add one line to its Key Decisions: light cycle or feature, naming the criterion that applies.

#### 16. `benchmarks/bench.py` (Modify)

*   **Type / Scope**: Python reporting script.
*   **Proposed Changes**: In `by_feature`, a task id matching `^lc-(.+)-(?:c[12]|w|d[1-3])$` groups as `` `light-cycle: <group 1>` ``. Any other `lc-` id groups as `light-cycle (other)`. Update the paragraph that explains the groups.

#### 17. `README.md` (Modify)

*   **Type / Scope**: User documentation.
*   **Proposed Changes**:
    *   a `light-cycle` section with its example entry phrases, the one approval, the guarded merge and the caps;
    *   the `## Layout` table row for `skills/light-cycle`;
    *   in Installation, the junction line for `skills/light-cycle`, a note that it needs `feature` and `delegate` beside it, and its permission allow rule;
    *   the sentence that says `doctor` prints two permission rules now says three.

#### 18. `CHANGELOG.md` (Modify)

*   **Type / Scope**: Release notes.
*   **Proposed Changes**: An `[Unreleased]` entry: the `light-cycle` skill, `WorkGuard.psm1`, the two review standards, and `feature.ps1 new` and `finish` refusing while a cycle is open.

#### 19. `docs/test-plan.md` (Modify)

*   **Type / Scope**: Manual test plan.
*   **Proposed Changes**: A `light-cycle` section with:
    *   routing checks for the five phrases in file 13 and a mention-only sentence;
    *   live trials of CUJ 1–5 in a throwaway repo, with a result column.

#### 20. `scripts/test.ps1` (Modify)

*   **Type / Scope**: The repo's test runner.
*   **Proposed Changes**: Add `skills/light-cycle/tests` to the default `$candidates`, so a plain run includes the new suites.

### Verification Plan

*   **Unit tests**:
    *   `scripts/test.ps1 -Path skills/feature/tests` (the existing suite plus files 3 and 4);
    *   `scripts/test.ps1 -Path skills/light-cycle/tests`.

    Both run through `delegate.ps1 -SandboxRun`, as the `feature` build does. `skills/delegate/tests` is unchanged and needs a host run (`README.md`); it is run once on the host at sign-off as a regression check for `Roles.psm1` imports.
*   **Static checks**:
    *   every new or changed `.ps1` and `.psm1` parses with no errors (`[System.Management.Automation.Language.Parser]::ParseFile`);
    *   both schemas validate their fixture files.
*   **Manual / E2E**: the `docs/test-plan.md` light-cycle section.
    *   CUJ 1 must show exactly one user question.
    *   CUJ 4 is run by closing the session during `executing`.
*   **Report**: `python benchmarks/bench.py usage` shows a `light-cycle: <name>` row after the CUJ 1 trial.

### As built

What the build settled or changed, from `docs/features/light-cycle/as-built.md`. Each item names the section it amends; where it differs from the text above, this list wins.

1. (as built) **Target Files, file 1 (`WorkGuard.psm1`).** `Resolve-Repository` could not move unchanged: it read `feature.ps1`'s script-level `$Repo` and `$Cwd`. It now takes `-Repo` and `-Cwd`, and every caller passes them.
2. (as built) **Target Files, file 1.** `Test-CachePath` moved to WorkGuard too, because `Test-MergeBlockingPorcelainLine` calls it.
3. (as built) **Target Files, file 1; Test outcomes.** `Get-VerifySandboxProcessStartInfo` and `Get-DelegateSandboxJsonFromStdout` also moved to WorkGuard, so `light-cycle.ps1 test` runs the sandbox exactly as `feature.ps1 verify` does. The start-info function leaves out `-Feature` when the feature name is empty, which is how cycle runs stay outside a feature's run cap.
4. (as built) **Target Files, file 16 (`bench.py`).** The grouping moved from the nested `by_feature` to a module-level `feature_group(r)`, so it can be tested on its own.
5. (as built) **Implementation phases, P4 gate; Verification Plan, Report.** `python benchmarks/bench.py usage` is not a sandboxed phase test: it reads `%LOCALAPPDATA%`, which the sandbox denies, and it rewrites the tracked `benchmarks/REPORT.md`. The lead runs it on the host at sign-off, after the CUJ 1 trial. The sandbox also has no `python` on its PATH, so `bench-groups`' task test ran on the host with the user's approval.
6. (as built) **D7 (test-file names).** "Matched case-insensitively" was wrong both ways for the `Test.<ext>` and `Tests.<ext>` forms: it accepted `contests.py` and `greatest.ps1`, and a word-boundary fix rejected `UserTest.java`. As built, the camel-case suffix (`*Test.<ext>`, `*Tests.<ext>`) is case-sensitive (capital T), and a file named just `test.<ext>` or `tests.<ext>` matches in any case. The other forms stay case-insensitive.
7. (as built) **D7 (place).** A `primary` file at the repo root has the repo root as its folder, so a test file at the root or in the root `test/`, `tests/` or `fixtures/` is in the envelope. Paths are compared with backslashes turned into `/` and a leading `./` removed.
8. (as built) **CUJ 3.** Its example line `REALLY-A-FEATURE: stored format — …` does not use a criterion name. Only `interface`, `size`, `trade-off` and `guard` count (D5); an unknown name turns a clean review into `findings` and does not stop the cycle. A stored-format change is the `interface` criterion (`criteria.md`). The test plan's CUJ 3 row uses `interface`.
9. (as built) **The guarded merge, check 1; Phases table (merge row).** A `merge` refused because the phase is not `diff-review` leaves `cycle.json` unchanged, so a merged or stopped cycle is never rewritten. Every other failed check stops the cycle with the check text as the reason. When `git branch -d fix/<name>` fails after a clean merge, `merge` still succeeds (phase `merged`, `mergeSha`) and adds a `warning`.
10. (as built) **Test outcomes.** `test` checks `files.json` again before it runs: missing, failing its schema, or an empty test command each refuse. An empty command would otherwise run as a no-op and pass. On `environment-missing` the failure JSON carries `proposal`. A test run that hangs past the timeout plus grace is killed; that path has no unit test, because the fake delegate cannot be made to time out quickly.
11. (as built) **Run commands (diff review); file 14.** The diff reviewer is not given `criteria.md`, so `light-diff-standard.md` lists the four criterion names and the guard paths itself. No example `REALLY-A-FEATURE:` or `VERDICT:` line starts a line in any standard or in `criteria.md`, because the parser would read a copied example as a real verdict.
12. (as built) **File 17 (README); file 2 (`doctor`).** `doctor` prints the `light-cycle.ps1` permission rule only when `skills/light-cycle/scripts/light-cycle.ps1` exists beside `feature`, so the README says the third rule appears once `skills/light-cycle` is linked, rather than "three rules".
13. (as built) **File 15 (skill text).** `feature`'s and `brainstorm`'s text also name the work-lock refusal (`another session is working in this repo`) beside the open-cycle refusal. The brainstorm route line is decided from the idea as described, never by searching the repo, and is rewritten to the route the user chooses.
14. (as built) **The guarded merge, checks 2 and 5; file 5.** `merge` does not rerun `Test-Json` or the path rules on `files.json`, and does not look up the checklist review's stored hashes. `approve` ran all of those, and check 2's hash equality with the approved hashes proves both files are unchanged since. (Drift check: missing 2 and 3.)
15. (as built) **Phases table, `record -Step diff-review`.** A same-family diff review is refused and the phase stays `diff-review`; nothing is stored and no stop is written, as the table's "Refuses when" column says. Merge check 3 catches the same thing if `cycle.json` is edited by hand. (Drift check: missing 4.)
16. (as built) **Routing; file 7.** The description also names `drop the cycle` as a phrase for this skill, so a new session can drop an open cycle in plain words (CUJ 4).
17. (as built) **Phases table, `start`.** When `start` fails after creating `fix/<name>` or the cycle folder, it removes what it created, so a failed start does not block the name.
18. (as built) **Cycle files.** Every subcommand, not only `start`, makes sure `.xagent/` is in `.git/info/exclude`.
19. (as built) **Output fields, `status`.** A cycle whose `cycle.json` cannot be read is listed with phase `unreadable` (the same value `Get-OpenCycles` uses), so `status` reports it rather than failing.
20. (as built) **Cycle files, a record that `stop` rebuilds.** When `cycle.json` is missing or fails its schema, `stop` writes a record with `baseSha`, `title`, `workerWorktree` and `approved` all `null`; it does not salvage fields from a parseable but invalid file.
21. (as built) **D4; Record checks.** A failed run with no `runs.jsonl` line takes `agent` from the summary and leaves `model` `null`.
22. (as built) **File 14 (diff standard), `trade-off`.** The diff standard also counts a diff that settles a design choice the checklist left open, because that is the worker deciding a trade-off the lead never fixed.
23. (as built) **Sign-off fix-ups after the drift check** (`c2b94f2`): the worker template now lets the worker add the `CHANGELOG.md` entry when `changelog` is true (before, merge check 7 would have refused every such cycle); after approval the skill applies the proposed sandbox build whatever `needsApproval` says, because the user approved that proposal, and a failed build stops the cycle; the checklist-review template no longer calls the checklist a fixed contract; the test plan gained R7, a sentence that only mentions a fix.

--------------------------------------------------------------------------------

*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*
