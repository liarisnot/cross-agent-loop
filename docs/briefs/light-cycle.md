# light-cycle

Name: light-cycle
Status: Approved

* **Author:** liarisnot
* **Date:** 2026-12-05 (round 2: 2026-12-06)

## Overview

`light-cycle` is a new skill beside `feature` for bug fixes and refactors that need some design but not a design doc. The flow, as decided after round 1:

1. The lead (Claude) writes a short checklist: which files change and why, the test command, and any risks.
2. At least one goldfish from a model family other than Claude reviews the checklist through `delegate.ps1` (at most 2 rounds).
3. The user approves the checklist, with the reviewer's findings shown beside it. This is the only planned touchpoint.
4. A Cursor worker carries out the checklist in the sandbox on `fix/<name>`.
5. A non-Claude goldfish reviews the diff against the approved checklist. The lead checks compliance. Tests run through `delegate.ps1 -SandboxRun`.
6. Findings inside the checklist's scope go back to the worker without a new approval (at most 2 fix-up rounds).
7. One script command checks everything before the merge and refuses otherwise. If it passes, `fix/<name>` merges into `main` with `--no-ff`, a trailer and a CHANGELOG entry.

The cycle stops and asks the user on an unexpected error, a hit cap, a scope change, or a finding that matches the shared "really a feature" list. It refuses to start while a feature is in progress. The brainstorm brief also suggests light cycle or feature, from the same list.

The target user is the repo owner, who wants fewer human touchpoints than `feature` without lowering the quality bar. The trigger was the cost of the full flow on small changes: on 2026-11-12, step 6 took two two-line functions through three review rounds, a council and three gates.

## Analysis

### Round 1 (resolved)

Six lenses ran. Their four main issues (who reviews the diff, how much machinery, collision with a feature in progress, rules for loops and size) and six open items were answered by the user. The answers are under "Decided" in [Key Decisions](#key-decisions--staging-for-next-steps).

### Round 2

Four lenses ran on the decided concept (`zoom_out`, `design_critic`, `inventive_catalyst`, `structural`). None of them questions the goal. Their common point is that the round-1 decisions are right in intent, but most of them are still enforced only by the lead remembering to do them. They converge on six issues.

**1. The merge guard checks the wrong things.** Raised by `structural` (blocker, twice) and `design_critic` (blocker).
- The decided guard checks file list, clean tree, tests and conflicts. It does not check the gates that make an automatic merge safe: that the checklist review ran, that the user approved *this* checklist, that the diff review ran on the *final* commit and found nothing, and that the round caps held. Those sit in skill prose. `feature.ps1 finish` works the other way: it refuses unless recorded gates exist.
- **The checklist can change after approval.** It lives under `.xagent/`, which git ignores. The lead could add a file to its list during a fix-up round, and the guard would accept the worker's out-of-scope edit.
- **The file list is scraped from prose.** `egm-lite` checklists are markdown task items with links, line ranges and commands. A parser on that text breaks when the wording moves. `feature` stopped scraping markdown for the same reason and uses JSON schemas.
- **Test and review results go stale.** A fix-up commit after the last test run or diff review could merge with an old pass.
- Mitigation both lenses give: a small **cycle record** written only by script commands, holding the approved checklist's hash, a structured file list (JSON or one fenced block), each review's run id, agent and the commit it saw, the `-SandboxRun` result with its commit, and the round counters. The merge command reads the record and the `delegate.ps1` run summaries and refuses if anything is missing, failed, or bound to an older commit.
- This partly reverses round 1's "no phase record" alternative. `structural` also asks for a committed phase (`checklist` … `merged`, `stopped`) so a crashed session leaves something a later session can report, even without resume.

**2. Repair and the file list pull against each other.** Raised by `inventive_catalyst` and `design_critic`.
- A real repair often needs a file the checklist did not list: a test helper, a fixture, an adjacent module.
- Every repo fix also edits `CHANGELOG.md`, which no checklist lists. It is also the file most likely to conflict when `main` moves during a cycle.
- So the strict file-list check turns routine repairs into stops, against the touchpoint goal.
- Resolution (`inventive_catalyst`): at approval the file list has a **primary set** plus a **pre-approved envelope**: `CHANGELOG.md`, test files beside listed files, fixtures, under a size cap. Repairs inside the envelope proceed. Anything outside is a scope change and stops.

**3. "Another model family" cannot be checked today.** Raised by `design_critic` and `structural`.
- `models.json` has no family field. Several roles share a family: `worker-hard` is Grok and so are `judge-a` and the fallback of `judge-b`. A `-From 2` fallback or `agy: busy` could put the diff review on the same family as the worker with no check catching it.
- Mitigation: add a `family` field to `models.json` candidates. The merge command compares the families of the runs that actually happened (after fallbacks) and refuses on a match. If no legal reviewer is available, the cycle stops instead of falling back.

**4. Process edits can change their own guard.** Raised by `design_critic`, `zoom_out` and `structural`, all three independently. This reopens the round-2 decision that `skills/**` edits are allowed.
- The merge command, `feature.ps1` and `delegate.ps1` live under `skills/`. A cycle whose checklist lists them can weaken the guard and pass the file-list check, because those files were listed.
- Skill prose regressions (a weakened trigger, a dropped rule) are invisible to the test suite.
- The three lenses' fixes, lightest first:
  - `zoom_out`: if the file list contains anything under `skills/**`, the merge command refuses and the user merges;
  - `structural`: only the merge command, `feature.ps1`, `delegate.ps1` and the light cycle's own gate text count as a "public process interface" and stop; plain wording fixes in other skill files stay on the light path;
  - `design_critic`: either refuse, or add lint tests for skill invariants before an automatic merge.

**5. Concurrency needs a lock both ways.** Raised by `structural`, `zoom_out` and `design_critic`.
- The light cycle refuses to start during a feature, but `feature.ps1 new` does not look at `fix/*`, and nothing stops two light cycles (from two sessions) both merging into `main`.
- Mitigation: one repo-level query used by both. Light-cycle start refuses when a feature is in progress or another `fix/*` cycle is open. `feature.ps1 new` and `finish` refuse when a light cycle is open (a few lines in `Invoke-NewFeature`, per `zoom_out`). The skill calls `feature.ps1 status` instead of scanning branches, because `done` is derived and abandoned features keep their branches.
- Light-cycle runs do not pass `-Feature`, so they stay outside `feature`'s two-run cap. Inside a cycle, runs are strictly one at a time. `sandbox: no free slot` and `agy: busy` follow the brainstorm skill's rules and are not "unexpected errors".

**6. A capped cycle can cost more than a small feature.** Raised by `design_critic`, with numbers from `benchmarks/REPORT.md`.
- Best case: 3 model runs and 1 sandbox test (about 0.35–0.6M tokens without cache, 7–12 minutes).
- Worst case under the decided caps: 8 model runs and 3 sandbox tests (about 1.4–2.1M tokens, 25–45 minutes). `power-and-mean` (11 runs, 0.49M) and `subtract-divide` (18 runs, 0.70M) cost less as full features.
- Mitigation: the `code` worker profile only (`code-hard` stops and asks), one lens per review round, a worker timeout of about 20 minutes with a stop on timeout, `-Resume` on fix-up rounds, and a hard cap of about 10 `delegate.ps1` runs per cycle, retries included.

**Smaller points:**
- **Resume.** `zoom_out` notes that "no resume" costs more than it saves: `egm-lite` already resumes by reading the checklist on the branch, and a dead session otherwise loses the round counts. `inventive_catalyst` calls the current choice an accepted trade-off. `structural` wants at least a status report on restart. With a cycle record (issue 1), "report the phase and wait for the user" is cheap.
- **Run ids.** `delegate.ps1` caps `-TaskId` at 49 characters. Cap `<name>` (about 24) and use short fixed suffixes (`-c1`, `-w`, `-d1` …).
- **Cleanup on stops.** Every stop path cleans up its `delegate.ps1` runs and reports which branch and worktrees remain and which branch the checkout is on.
- **Sandbox environment.** Run `delegate.ps1 -SandboxEnv` (read-only) before the user approves the checklist, so an environment build is approved at the same touchpoint instead of stopping the cycle later.
- **Splitting the two diff reviews** (`inventive_catalyst`). The lead's compliance check is mechanical and two-way: every checklist item has diff evidence and every changed file has a checklist item. The goldfish checks technical correctness with `egm-lite`'s Section 4B rubric. No overlap, no gap.
- **Inheriting `egm-lite` by reference** (`structural`). "Follow `egm-lite` with differences" picks up upstream changes silently: an optional spec review, command aliases, an extra halt. `structural` wants the skill to state its own phases and rules, name `egm-lite` only as the ancestor, and copy the `delegate.ps1` failure rules it needs instead of linking to headings in `feature`. This differs from how `brainstorm` wraps `egm-brainstorm`.
- **One criteria file.** The "really a feature" list lives in one file that `light-cycle` and `brainstorm` both reference. The mechanical items (public-interface or format paths, diff size, round counts) are script refusals. A goldfish's "this is a feature" flag is written into the cycle record and blocks the merge.
- **Routing rows.** Each must-not-fire row names its sibling skill. A test checks that the three skill descriptions do not claim the same trigger phrases.

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * A skill beside `feature`, started in plain words, for bug fixes and refactors.
  * A checklist with a structured file list, reviewed by at least one goldfish from another family before anything runs, at most 2 rounds.
  * User approval of that exact checklist after its review.
  * A Cursor worker in the sandbox; a goldfish diff review against the checklist; the lead's compliance check; tests through `-SandboxRun`; in-scope repairs without re-approval, at most 2 rounds.
  * One guarded merge command: an automatic `--no-ff` merge of `fix/<name>` with a trailer and a CHANGELOG entry, only when every check passes.
  * A stop and question to the user on unexpected errors, caps, scope changes and feature-sized findings, judged against one shared list.
  * Refusing to start while a feature is in progress.
  * A one-line "light cycle or feature" suggestion in the brainstorm brief, from the same list.
  * Run ids `lc-<name>-…`, counted by `bench.py`.
* **Out-of-Scope Non-Goals:**
  * Resuming a cycle across sessions (a restart only reports the stopped phase and waits).
  * Gates beyond checklist approval, councils, design docs.
  * `feature` and `light-cycle` starting each other.
  * Running beside an in-progress feature or another light cycle.
  * Edits to vendored `egm-lite`, and routing `egm-lite` directly.
  * New `delegate.ps1` modes or new model roles (a `family` field on existing candidates is in scope).

## Alternatives Weighed

Round 1:
* **Use `delegate` alone with no new skill.** Rejected by the author: `delegate` has no mandatory pre-execution review, no approval point and no merge policy.
* **Route upstream `egm-lite` unchanged.** Rejected by the author: its spec review is optional, the user drives every phase with commands, and its checklist lives at the repo root.
* **Skip the checklist review on routine changes** (adaptive gating). Rejected by the author in Step 1.
* **No user approval of routine checklists.** Rejected by the author in Step 1.
* **Stay on the current branch, with no `fix/` namespace.** Rejected by the author in Step 1.
* **A merge queue through an `integration/<name>` branch.** Not taken: the guarded merge command gives the same "no single reviewer merges alone" property more cheaply.
* **A separate scope-triage lens.** Not taken: one shared criteria list given to the checklist reviewer.
* **A persisted phase record per cycle.** Not taken in round 1. Reopened in round 2 as the cycle record (issue 1).

Round 2:
* **A self-healing merge reconciler** (`inventive_catalyst`): auto-stash a dirty tree, drop conflicting hunks outside the checklist, and escalate only unrecoverable classes. Not taken: each recovery is an unattended change to `main`'s input, and it can hide the drift the guard exists to catch. Kept: a failed test goes back to a repair round, as decided.
* **A shared library or lock service between `feature.ps1` and the merge command.** Not taken: `zoom_out` and `structural` agree that a few lines in `Invoke-NewFeature` plus calling `feature.ps1 status` is enough.

## Key Decisions & Staging for Next Steps

Decided (Step 1 and round 1):
- the skill sits beside `feature`;
- the checklist review is mandatory and cross-family, at most 2 rounds;
- the user approves the checklist;
- one `fix/<name>` branch per cycle; it must not exist yet, the start needs a clean tree on `main`, it is deleted after a clean merge and kept on a stop;
- a non-Claude goldfish reviews the diff against the approved checklist; the lead checks compliance;
- in-scope repairs need no new approval, at most 2 fix-up rounds; a scope change, cap or unexpected error stops;
- the skill is prose plus one script command that checks everything before the merge and refuses otherwise; a conflict aborts and stops;
- the light cycle refuses to start while a feature is in progress;
- light cycles may edit `skills/**` (narrowed in round 2, item 4);
- "really a feature" list: a public interface or stored format changes; more than one worker-sized task (about 600 lines or 20 worker minutes); an unresolved design trade-off;
- checklist under `.xagent/light-cycle/<name>/`; `--no-ff` merge with a trailer and a CHANGELOG `[Unreleased]` entry; run ids `lc-<name>-…`; tests through `-SandboxRun` with no host fallback; must-not-fire rows in `feature` and `brainstorm`; one progress line before each automatic step; the brainstorm brief's light-or-feature suggestion is in v1;
- no resume (said at the start).

Decided in round 2 (the user took the lead's suggestions, 2026-12-06):
1. **Cycle record.** The merge command checks evidence, not the lead's word. A cycle record under `.xagent/light-cycle/<name>/` (out of the merged diff), written only by script commands, holds: the approved checklist's hash; a structured file list (JSON or one fenced block, the script's only path input); each review's run id, agent, model, family and the commit it saw; the `-SandboxRun` result and its commit; the round and run counters; any goldfish "this is a feature" flag. The merge refuses if anything is missing, failed, flagged, or bound to an older commit than `fix/<name>` HEAD.
2. **Scope envelope.** At approval the file list has a primary set plus a pre-approved envelope: `CHANGELOG.md`, test files beside listed files, and fixtures, under a size cap. Repairs inside the envelope go ahead; anything else is a scope change and stops.
3. **Family check.** `models.json` candidates get a `family` field. The merge command compares the families of the runs that actually ran (after fallbacks) and refuses when the diff reviewer's family matches the worker's. With no legal reviewer, the cycle stops.
4. **`skills/**` edits (narrow version).** Allowed, except that a diff touching the merge command, `feature.ps1`, `delegate.ps1` or the light cycle's own gate text stops for the user. Other skill wording fixes stay on the light path.
5. **Cost caps.** The `code` worker profile only (`code-hard` stops and asks); one lens per review round; a worker timeout of about 20 minutes, with a stop on timeout; `-Resume` on fix-up rounds; at most about 10 `delegate.ps1` runs per cycle, retries included.
6. **Restart.** No resume. A new session that finds an open cycle reads the cycle record, reports which phase it stopped in and what remains (branch, worktrees), and waits for the user.
7. **Own phases.** The skill writes out its own phases and rules, names `egm-lite` only as its ancestor, and copies the `delegate.ps1` failure rules it needs instead of linking to headings in `feature`.

Also accepted from round 2: a two-way lock (light-cycle start refuses during a feature or another open cycle; `feature.ps1 new` and `finish` refuse while a light cycle is open; the skill uses `feature.ps1 status`, not branch scans); runs one at a time inside a cycle, no `-Feature`, `no free slot` and `agy: busy` handled as in `brainstorm`; `<name>` capped at about 24 characters with short run-id suffixes; cleanup and a state report on every stop; a read-only `-SandboxEnv` check before checklist approval; the lead's compliance check is a two-way checklist-to-diff mapping and the goldfish checks correctness with `egm-lite`'s Section 4B rubric; one criteria file referenced by `light-cycle` and `brainstorm`, with its mechanical items enforced by the script; must-not-fire rows name the sibling skill, and a test checks the three descriptions don't share trigger phrases.

Next step: approve this brief and design `light-cycle` as a feature, or run a round 3 on the decided concept.

## Lens Runs

| Round | Lens | Agent/model | Status | Note |
|---|---|---|---|---|
| 1 | zoom_out | cursor/grok-4.7-medium | done | |
| 1 | design_critic | agy/gemini-4-neon-medium | done | |
| 1 | inventive_catalyst | cursor/glm-5.2-high | done | |
| 1 | comprehension | cursor/composer-2.5 | done | |
| 1 | structural | cursor/grok-4.7-medium | done | |
| 1 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | done | |
| 2 | design_critic | agy/gemini-4-neon-medium | done | |
| 2 | zoom_out | cursor/grok-4.7-medium | done | |
| 2 | inventive_catalyst | cursor/glm-5.2-high | done | |
| 2 | structural | cursor/grok-4.7-medium | done | |

## Dropped Findings

- r1 zoom_out: "no user gate on routine checklists" — contradicts the user's Step 1 decision (checklist approval is the one touchpoint); listed under Alternatives Weighed.
- r1 zoom_out: "no `fix/` namespace, stay on the current branch" — contradicts the user's Step 1 decision; listed under Alternatives Weighed.
- r1 zoom_out: "mandatory review on every fix reintroduces fixed cost" — contradicts the user's Step 1 decision; the cost concern is kept as a cheap single-lens default in open item 5.
- r1 inventive_catalyst: "run the checklist review in parallel with the user's approval" — the user wants to approve after the review; the review's findings are part of what is approved.
- r1 inventive_catalyst: "integration branch plus merge queue" — heavier than a guarded merge command with the same property; listed under Alternatives Weighed.
- r1 inventive_catalyst: "separate scope-triage lens" — covered more cheaply by the shared criteria list; listed under Alternatives Weighed.
- r1 inventive_catalyst: "council profile for high-risk checklists" — councils are out of scope for v1.
- r1 structural: "persist a phase enum on the fix branch" — contradicts the no-resume decision; the double-merge risk is covered by the guarded merge.
- r1 structural: "the checklist is committed on `fix/<name>` with a content hash" — conflicts with `implementation_readiness` and `design_critic` (keep cycle files out of the merged diff); kept as "approval is tied to the exact checklist reviewed", with the checklist under `.xagent/`.
- r1 structural: "every repair needs a new goldfish pass and a new user approval" — would add touchpoints against the stated goal; open item 6 asks the user.
- r1 design_critic: "single-session Claude context saturation" — a real risk but covered by the size cap (one worker-sized task) rather than new machinery.
- r2 inventive_catalyst: "tiered self-healing reconciler at merge (auto-stash, abort conflicting hunks outside the checklist)" — unattended changes that can hide drift; listed under Alternatives Weighed.
- r2 design_critic: "Python sandbox environment cold start" (nit) — kept in reduced form as the read-only `-SandboxEnv` check before approval; the multi-GB download detail dropped as specific to Python repos with large environments.
