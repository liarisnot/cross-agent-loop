# base-branch

Name: base-branch
Status: Approved

* **Author:** Eugene Chin
* **Date:** 2026-12-08 (round 2: 2026-12-10)

## Overview

Some work is too large for one feature. It gets broken into several features, and none of them is working software on its own. Today `feature` always branches from `main` and merges back into `main`, so those pieces either reach `main` half-done or sit on hand-managed branches the skills cannot see.

This change lets `feature` and `brainstorm` work against a **base branch** other than `main`, for example `auto-reviewer`. Features that are pieces of a larger whole branch from the base branch and merge back into it. Approved briefs for those pieces are committed to it. When the base branch holds a working increment, the user asks for a **delivery**, which tests the base branch and merges it into `main`. That can happen several times over the base branch's life. A status call scoped to the base branch lists every brief and feature that belongs to it, with its stage and next step. The user can then resume after time away without keeping a list by hand.

The base branch is only for pieces that are not working software on their own. A feature that works by itself still branches from `main`, as today. No epic skill and no epic record are added: the branch is the grouping. Only what the skills have recorded in git is tracked. An idea that has not been brainstormed does not exist for the skills.

## Analysis

### Membership must be recorded, not inferred from git history

Every lens found the same core problem. Git does not remember which branch a feature was cut from. "Is the base branch tip an ancestor of `feature/x`?" is true only at the moment of branching. Once the base branch is delivered into `main`, every feature in it is also an ancestor of `main`. Each merge between `main` and the base branch moves the merge-base again. Any rule that rebuilds membership from history gives wrong answers after the first delivery.

The fix is to record the base branch once, when the skill creates the record:

- `feature new` writes `base` into `docs/features/<name>/feature.json`. The field is optional, and an absent field means `main`, so every existing record keeps working without a rewrite. There is no backfill.
- `brainstorm` writes a `Base: <branch>` line into each approved brief. After `feature new`, `feature.json`'s `base` is the authoritative value; the brief's line only seeds it.
- Status filters records on that value. It does not walk commit graphs.

This keeps tracking systematic, since the skills write the field and the user never does. It also survives merges in both directions.

**Schema (round 2).** `base` is added to `feature.schema.json` before any writer emits it, with a local branch-name pattern. One resolver function is the only place that decides "absent means `main`"; every reader calls it. The same holds for the stored start SHA (see the site table).

### "Done" splits into two facts

Today a feature is `done` when `signed-off` is recorded and `feature/<name>` is an ancestor of `main`. This rule does two jobs:

- it marks the feature finished;
- it frees the repo-wide one-active-feature lock.

If `done` still meant "in `main`", the first feature merged into a base branch would stay in progress until the user delivered the base branch. That blocks every later piece. The rule becomes: `done` means `signed-off` plus an ancestor of the feature's **own base branch**. A separate derived fact, "shipped to `main`", is reported in status but is not a stage.

Three edge cases need rules:

- **The base branch is missing** (deleted, renamed, or not fetched on this machine). **Changed in round 2.** Round 1 said "fall back to `main`". Three lenses showed that this wedges the repo: a piece merged into the base branch but never delivered is not an ancestor of `main`, so it becomes in progress again and holds the one-active-feature lock forever. Instead, a `signed-off` feature whose recorded base branch does not exist gets a named state, **base missing**. It is reported in status and in reconcile, and it does **not** count as in progress. The user's way out is to restore the branch, or to deliver it first. Retargeting a feature to another base is not automatic.
- **Squash or rebase of the base branch into `main`.** This destroys the ancestry the rule reads, so deliveries are always `--no-ff` merges.
- **A delivery is reverted on `main`.** The skill reports a `signed-off` feature that is no longer an ancestor of `main` when its record says it shipped. It does not repair this silently.

### About 20 `main` literals, and not all of them become "the base branch"

`feature.ps1` has about 20 hardcoded `main` sites, and five stage files repeat `main` in prose. Most become the feature's stored base branch:

- branch point in `new`;
- merge target in `finish`, including its `git switch` (a base branch checked out in another worktree is a named refusal, and `signed-off` is kept so the user can retry);
- the `done` rule;
- the drift range in sign-off (`<base>...feature/<name>`, so sibling features and fixes already on the base branch do not show up as drift);
- the rule-file diff (`diffTouchesRuleFiles` means "relative to this feature's base");
- the return target when abandoning;
- reconcile's merge-in-progress check (today it fires only when the checkout is `main`) and merged-without-signoff check;
- the done-feature listing;
- next-step text ("Run finish to merge into `auto-reviewer`");
- the test fixtures.

Some do not simply retarget:

- **Merging upstream in during a build.** Features merge their **base branch** in at a phase boundary, never `main` directly. Bringing `main` into the base branch is a merge the user does by hand, once for all features. Otherwise each feature resolves the same conflicts on its own, and the history becomes a diamond.
- **After sign-off.** The as-built note is folded into the design on the base branch, not on `main`. Post-merge fixes also go on the base branch.
- **The task-trailer range.** Today it is found by matching the `feature(<name>): start` commit subject. It is stored in `feature.json` at `new` as a start SHA, written once and never rewritten. Reader rule: use the start SHA when present and an ancestor of `feature/<name>`; when absent, the existing subject scan; when present but not an ancestor (the branch was rewritten), reconcile reports it and does not guess.

**`light-cycle` is in the site table (round 2).** Changing `done` changes `light-cycle`'s "a feature is in progress" gate too, because both read the same helper in `WorkGuard.psm1`. `light-cycle` also has three `main` literals of its own (start's checkout check, `fix/<name>` cut from `main`, merge's checkout check). They move to the same resolved merge target in this increment, so a small fix on a base branch is cut from it and merged back into it. This is what round 1's order already implied: `light-cycle` ships first unchanged, then this change makes the merge target one resolved value used by both scripts.

The design needs an explicit table of these sites: site, new ref, and the rule when `base` is absent. A plain "replace `main`" would miss the abandon path, the `switch` calls and the prose in the stage files.

### Writing to the base branch while the checkout is on a feature

The user wants to brainstorm the next piece while a feature on the same base branch is building. The checkout is then on `feature/<name>`. Switching branches mid-build breaks `feature`'s rules (clean tree, reconcile's wrong-branch check). Committing the brief to the feature branch puts it in the wrong place and makes an add/add conflict when the feature merges.

**Decided in round 1:** an approved brief is committed to its base branch at approval. It never waits in `.xagent/`. The brief is committed once; `feature new` from that branch must not copy it to `docs/briefs/<name>.md` again. The old copy path stays only for briefs that were approved before this change.

**Mechanism: a temporary worktree (decided by the user in round 2).** Round 1 chose git plumbing with a temporary index (`GIT_INDEX_FILE`, `commit-tree`, `update-ref <base> <new> <old>`), because a temporary worktree leaves a folder behind if interrupted. Round 2 found that plumbing on Windows needs about six fixes that a normal `git commit` gets for free:

- the blob must be hashed with `--path=<repo path>`, or `core.autocrlf` is skipped and the same brief gets a different blob than a normal commit would give (the repo has no `.gitattributes`);
- the file mode must be read from the base branch's tree, not hardcoded;
- a path that differs only in case from an existing one must be refused (NTFS);
- `commit.gpgsign` and `commit-msg` hooks are skipped, so there would be two kinds of record commit;
- the temporary index needs an absolute path that does not exist yet, set only for the child process and removed in `finally`;
- `commit-tree` fails with a raw plumbing error when `user.name` or `user.email` is missing.

The zoom-out and inventive lenses both pointed out that the off-checkout path only runs when the base branch is checked out **nowhere** (round 1 already refuses when another worktree holds it, and commits normally when it is the current checkout). In exactly that case a temporary detached worktree (`git worktree add --detach <tmp> <base>`, `git add`, `git commit`, `update-ref`, remove) is free to create, and every filter, mode rule, hook and signature applies as in a normal commit. A folder left by an interrupted run is removed on the next run, as `delegate.ps1 -Cleanup` already does for its own worktrees. The user chose this over plumbing.

Either way:

- **It is one operation, "add files to a branch without checking it out".** It does not merge. A merge into a branch that is not checked out (what `light-cycle` or `finish` would need) is a different operation and is not part of this change. Round 1's "reusable by `light-cycle` later" means reuse for record commits only.
- **Locking contract.** `Enter-WorkLock` is not re-entrant: a second acquisition in the same process reports "another session is working in this repo". So the helper never takes the repo lock itself. Its callers do. `brainstorm`'s approval takes the lock around the call. `new`, `finish`, `light-cycle start` and `light-cycle merge` already hold it and call the helper inside. The ref update keeps its compare-and-swap (`update-ref <base> <new> <old>`), retried a small bounded number of times on a moved ref or a Windows ref-lock error, re-reading the old SHA each time, then it fails with a clear message.
- **What the user sees.** "Committed `docs/briefs/<name>.md` to `<base>` at `<short sha>`; your checkout stays on `<branch>`." Fixed messages for the three refusals: base checked out in another worktree (name the path), ref kept moving, lock held.

Reads follow the same rule. While the checkout is on `feature/A`, a brief or design committed to the base branch after A branched is not in the working tree. The design stage's brief discovery, and `new`'s "design doc already exists" check, read from the base branch's ref (`git cat-file -e <base>:<path>`, `git show <base>:<path>`), not from the disk. A doc found there without `-DesignDoc` is an adoption prompt (adopt it, or pick another name), never a silent second file.

### Base-scoped status

Status for a base branch is a read over records:

- **Feature rows.** Features whose `feature.json` names this base branch, from `feature/*` branch tips and from the base branch's own `docs/features/`. Stage and next step come from the existing per-feature rules.
- **Brief rows.** Briefs on the base branch whose `Base:` line names it and that have no `feature.json` yet. Next step: design it as a feature.
- **Unadopted rows** (see Adopting docs).
- **What adds no row.** Drafts under `.xagent/brainstorm/`, and commits from `light-cycle`.
- **Rows stay compact** (name, kind, stage, shipped to `main`, next step). Full task, review and token detail stays in single-feature status.

**Scope comes from the checkout.** On `feature/<name>` it is that feature's stored base branch. On any other branch except `main` it is that branch. No "current base branch" is remembered in `.xagent/`.

**On `main` (round 2).** The comprehension lens showed that a user back on `main` after time away would see no base-branch rollup. On `main`, status adds one summary line per recorded base branch: its name, counts of briefs, features in progress, done-not-delivered, and its next step. The user can also ask for status on a named base branch in plain words without checking it out (`status -Base <branch>`). A recorded base branch that does not exist locally says so ("branch `<b>` not found locally") instead of showing an empty list.

Three cheap signals belong in the same output:

- **Distance from `main`.** How far the base branch is behind and ahead of `main`. When it is behind, the next step says to merge `main` into the base branch (a delivery needs it; see below). Advice only.
- **Whether every piece is finished.** "Every feature on this base branch is done; nothing is in progress", or the opposite. Only the user can judge whether the increment is working software.
- **Hook state.** Installed, absent, foreign hook, or `core.hooksPath` set, read live from `git config` and the hook file. No `.xagent/` memory.

The design keeps status fast on Windows: object reads are batched (`git cat-file --batch`) rather than one `git show` per record.

### Delivery to `main` gets its own light gate

Today `finish` is the only path into `main`. With base branches, merging the base branch into `main` would otherwise be done by hand with nothing checking it. Decided in round 1: a light **deliver** step. Round 2 tightened it.

**What deliver does:**

1. Takes the repo lock, like `finish`.
2. **Refuses unless `main` is already an ancestor of the base branch** (round 2). Otherwise the suite would test the base tip, and the merge would produce a different, untested tree. The refusal says: merge `main` into `<base>` first. With this rule the tested tree and the merged tree are the same.
3. Refuses while a light cycle is open. It does **not** refuse while a feature on the base branch is mid-build (decided by the user in round 2): that feature's commits are on `feature/<name>`, not on the base branch, so only finished pieces ship. Deliver lists the features still in progress in its output, using the retargeted `done` helper (today's helper would count every done-but-undelivered piece as in progress).
4. Refuses while the base branch has unadopted rows (see Adopting docs), so they cannot vanish into `main` unrecorded.
5. Runs the full suite on the base branch tip in the sandbox, with `delegate.ps1 -SandboxRun -Base <base>` as phase tests do. When the failing lines look like a sandbox limit, it asks the user for a host run and records the approval, exactly like the phase-test and `verify -OnHost -Quote` path. This repo's own suite needs that today. A `sandbox: no free slot` error is reported, not treated as a test failure.
6. Merges only when the suite exited 0 and the base ref still points at the tested SHA. A red suite never merges; the user's request chooses to deliver, the suite is a precondition, as `signed-off` is for `finish`.
7. Merges with the existing `Invoke-MergeNoFfOrAbort`, extended with a trailer `Xagent-Delivery: base=<branch> sha=<40-hex tested tip>`. The trailer form is pinned and a test checks `%(trailers:key=Xagent-Delivery)` returns it exactly. Existing callers are unchanged.
8. Never pushes.

**Detecting a merge that skipped deliver (round 2).** Every lens rejected round 1's wording "any merge of a recorded base branch into `main` without the trailer". A plain `git merge <base>` fast-forwards whenever `main` is an ancestor of the base branch, which is exactly the state deliver requires, so there is often no merge commit at all to carry or lack a trailer. And merges from `finish` and `light-cycle` must never be flagged.

The rule that survives, decided by the lead, keeps the trailer as the durable record and judges commits, not merge commits:

- A base branch's **own commits** are its first-parent chain: every brief commit, every feature finish merge, every `main`-into-base merge made on it.
- A delivery **covers** every commit up to the SHA in its trailer.
- A base branch is **delivered unchecked** when a commit of its first-parent chain is an ancestor of `main` and no `Xagent-Delivery` trailer on `main` covers it.

This catches fast-forwards and `--no-ff` merges, ignores `finish` and `light-cycle` merges (they are not on the base branch's first-parent chain), and is bounded: only chain commits since the last covering delivery are checked. Reconcile reports it like today's "merged without sign-off". Residual gap, accepted: once a base branch is deleted, an unchecked merge of it can no longer be told apart. Server-side protection is out of scope.

**The `pre-push` hook (kept by the user in round 2, with these limits).** Round 1 chose a hook as a speed bump. Round 2 found the costs and how to bound them:

- Git for Windows runs hooks with `sh`. The hook is a short `sh` script tracked in the skills folder; deliver copies it into `.git/hooks/pre-push` with a marker line, so re-installing is a no-op and a newer copy can replace its own older one.
- It exits at once, without starting PowerShell, unless a stdin line updates `refs/heads/main`. Pushes of `feature/*`, `fix/*` and the base branch cost nothing.
- For a push of `main` it checks only the pushed range, `<remote sha>..<local sha>`, with the same rule as reconcile.
- It **fails open** with a printed warning when the skill or the records it needs are missing, so a rolled-back skill cannot block pushes.
- It is not installed over a foreign hook or when `core.hooksPath` is set, as decided; status then shows the hook as absent on every call, rather than staying silent.

The zoom-out lens argued for dropping the hook: for one developer it adds nothing reconcile does not already report, and it is the only per-clone, untracked piece of the design. The user kept it, because it stops a bad push before it leaves the machine, while reconcile only reports afterwards.

### Adopting docs that no skill wrote

The motivating base branch already holds designs and review docs written outside the skills. Decided in round 1: they are adopted, not ignored. Round 2 replaced how the rows are found.

**Round 1's row rule did not hold.** `git diff --name-only <merge-base with main>..<base>` lists every changed file, so edits to standing docs such as `docs/test-plan.md` became rows, and so did a feature's own `plan.md` and reviews. Worse, the list empties itself: once the base branch is delivered or `main` is merged in, the merge-base moves past the unadopted docs and they vanish with no record.

**One claim function** (round 2), used by status, by `brainstorm`'s adoption step and by `feature new`. It reads the base branch's tree, never the working tree. A path is claimed when:

- it is `docs/briefs/<name>.md` of a brief with a `Base:` line;
- a `feature.json` names it as `designDoc`;
- it is under `docs/features/<name>/` of a feature whose `feature.json` exists in that tree;
- a brief or `feature.json` lists it in a `Source:` / `source` field, written by the adoption step (so the original rough doc is claimed once it has been brainstormed).

Rows come from the base branch's tree, not from a diff, so they do not move with merges. The scan reads only `docs/designs/` and `docs/briefs/` (decided by the user in round 2), the folders the skills themselves write designs and briefs to. Anything elsewhere under `docs/` is never a row, so no "dismiss" record is needed.

**How a doc is adopted:**

- **A rough idea or partial concept:** `brainstorm` takes it as the round-1 starting point. The concept file quotes it, and the user is asked only what it leaves open. The result is reformatted into the standard brief sections, gets `Base:` and `Source:` lines, and is committed. **This is new work**: today `brainstorm` has no adoption path. This change adds a "Starting from an existing doc" step to `brainstorm`, mirroring `feature`'s section in `stages/design.md`. A large seed doc is summarised in the concept file rather than pasted whole, so every lens does not receive it in full.
- **A design that is mostly complete:** `feature new -DesignDoc <path>` adopts it in place, which exists today. The existing gap check drafts only the missing standard sections. `base` is recorded as usual.
- The lead suggests the route from the existing gap check and says which in one line; the user can pick the other.

**Review docs (round 2).** No "likeliest doc" guessing and no "asked once": guessing needs a content matcher the repo does not have, and "asked once" needs a stored answer, which would be a new hand-kept record. Instead, at adoption of a design the lead lists the review docs the base branch added near it and asks which belong to it. The ones the user names are moved, under the repo lock, to `docs/features/<name>/reviews/adopted/`, so they cannot collide with the numbering of `design-N.md` and `plan-N.md` rounds. The move is the record. Review docs nobody names stay where they are and add no row.

### Choosing the base branch at `new`

Decided in round 1: automatic. The brief's `Base:` line; otherwise the checked-out branch when it is not `main` and not `feature/*`; otherwise `main`.

Round 2 additions, decided by the lead (no extra question to the user):

- The chosen base branch is announced in one line **before** `new` writes anything, with the merge target it implies.
- `new` accepts `-Base <branch>` to override the choice.
- When the brief's `Base:` line and a non-`main` checkout disagree, `new` refuses: "brief says `<x>`, checkout is `<y>`; pass `-Base`".

### Words and messages

The comprehension lens rated the vocabulary a blocker: `done` no longer means "in `main`". The design fixes one glossary and uses it in status, script output and stage prose:

- **done**: signed off and merged into its base branch;
- **delivered**: the base branch was merged into `main` by deliver; a feature in it is then **shipped to `main`**;
- **finish** merges a feature into its base branch; **deliver** merges a base branch into `main`.

Every combination gets a one-line next step (finish, deliver, merge `main` into the base branch, adopt a doc). The design includes a small branch diagram and one end-to-end example: brief on the base branch, feature build, sign-off and finish, deliver, push by the user. Phase boundaries remind the lead to merge the base branch in, never `main`.

### Names are global

Every namespace is keyed by `<name>` alone: `feature/<name>`, `docs/features/<name>/`, `docs/briefs/<name>.md`, `.xagent/` folders and run ids. Names stay globally unique. `new` and brief approval check `main`, every recorded base branch and every `feature/*` branch before writing anything, and fail with "name already used as `<kind>` on `<ref>`".

### Machine limits

Brainstorming alongside a building feature means lens runs and build workers compete for two slots and one `agy` lock. Deliver's suite run takes a slot too. The existing handling covers it (wait 60 seconds, pause, report). This change does not add a cross-skill slot budget.

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * `feature new` accepts a base branch and records it in `feature.json`, with a schema field and one resolver; absent means `main`. No backfill.
  * The base branch is chosen automatically, announced before `new` writes anything, and can be overridden with `-Base`.
  * Every `feature` and `light-cycle` rule that names `main` reads the resolved merge target, following an explicit site table (branch point, finish target and its `switch`, `done`, drift range, rule-file diff, abandon target, reconcile checks, done listing, next-step text, merging upstream in during a build, as-built fold, `light-cycle`'s three literals, fixtures).
  * `done` means merged into the base branch with `signed-off`. "Shipped to `main`" is a separate derived fact. A missing base branch is a named `base missing` state that does not hold the lock.
  * The task-trailer range uses a start SHA stored once at `new`, with a stated reader rule for old records and rewritten branches.
  * `brainstorm` commits an approved brief, with a `Base:` line, to its base branch at approval, including while the checkout is on a feature branch, using one "add files to a branch without checking it out" operation, a temporary detached worktree with a normal `git commit`. Its callers hold the repo lock. The brief is committed once.
  * Brief discovery and the "design doc already exists" check read the base branch's ref.
  * Base-scoped status: compact rows for briefs, features and unadopted docs; distance from `main`; whether every piece is finished; hook state. On `main`, one summary line per recorded base branch; status on a named base branch without checking it out.
  * One claim function decides which docs in `docs/designs/` and `docs/briefs/` on the base branch are adopted. Docs are adopted through `brainstorm` (new "Starting from an existing doc" step) or `feature new -DesignDoc`; named review docs move to `reviews/adopted/`.
  * A deliver step: repo lock; `main` must already be in the base branch; no open light cycle, no unadopted rows; features still mid-build are listed, not a refusal; full suite on the base tip in the sandbox with the approved host-run escape; merge `--no-ff` only on a green run of the unchanged SHA, with a pinned `Xagent-Delivery` trailer; never push.
  * Reconcile reports a base branch whose own commits reached `main` without a covering delivery trailer, including fast-forwards. Deliver installs a `pre-push` hook with the same rule, limited to pushes of `main` and failing open.
  * One glossary (done, delivered, shipped, finish, deliver) used everywhere, with a branch diagram and an end-to-end example in the design.
  * Names are globally unique across `main`, base branches and feature branches.
* **Out-of-Scope Non-Goals:**
  * An epic skill, epic record, backlog file, or any hand-edited list.
  * Tracking ideas that have not been brainstormed.
  * Sprints, estimates, epic-level gates, an epic-wide drift check.
  * Judging whether an increment is working software. Deliver checks that tests pass; the user decides to deliver.
  * More than one active feature in the checkout. The lock stays repo-wide.
  * Merging into a branch that is not checked out.
  * A machine-wide slot or quota budget across skills.
  * Base branches that exist only on a remote. A local branch is required.
  * Server-side enforcement (branch protection, required CI checks).
  * Detecting an unchecked merge of a base branch that has since been deleted.

## Alternatives Weighed

* **An epic skill with its own record and piece list.** Rejected by author: the branch already groups the work, and an epic record is a second, hand-kept source of truth.
* **A hand-edited backlog file for ideas not yet brainstormed.** Rejected by author: tracking must be systematic.
* **Inferring membership from git ancestry or merge-base.** Rejected: it breaks after the first merge between `main` and the base branch (all lenses).
* **A tracked marker file or ref namespace that declares a branch a base branch.** Rejected: a branch is a base branch because a record names it.
* **A remembered "current base branch" in `.xagent/`.** Rejected: it goes stale and is not in git. Scope comes from the checkout, or from a named branch on request.
* **A per-base-branch active-feature lock.** Rejected: two in-progress features would need two checkouts.
* **Merging `main` straight into features.** Rejected: every feature would resolve the same conflicts.
* **Making `base` a required field.** Rejected: it would break every existing `feature.json`.
* **Switching the user's checkout to the base branch to commit a brief.** Rejected: it breaks the clean-tree and wrong-branch rules mid-build.
* **Keeping a brief approved during a build in `.xagent/` until the checkout returns.** Rejected by author: it is how pieces fall through the cracks.
* **A fully manual merge of the base branch into `main`.** Rejected by author: nothing would check that `main` receives working software.
* **A `pre-merge-commit` hook.** Rejected: fast-forward merges skip it.
* **Ignoring docs on a base branch that no skill wrote.** Rejected by author: they are adopted and tracked.
* **Adopting every doc through `feature new -DesignDoc` only.** Rejected: rough ideas would skip the lens critique.
* **Falling back to `main` when a base branch is missing.** Rejected in round 2: it turns undelivered done pieces back into in-progress work and wedges the one-active-feature lock.
* **Detecting unchecked deliveries from merge commits only, or from "second parent equals a recorded tip".** Rejected in round 2: a fast-forward has no merge commit, and an equality registry needs a new stored list.
* **Unadopted rows from `git diff <merge-base>..<base>`.** Rejected in round 2: it lists edited standing docs and empties itself after a delivery.
* **"Likeliest doc" matching and "ask once" for stray review docs.** Rejected in round 2: needs a content matcher and a stored answer. Reviews are moved only when the user names them at adoption.
* **Testing the base tip while `main` has moved on.** Rejected in round 2: the merged tree would be untested. Deliver requires `main` to be merged into the base branch first.
* **A durable queue that retries brief commits for ever.** Rejected in round 2: a bounded compare-and-swap retry and a clear failure are enough for one developer.
* **A `refs/xagent/main-verified` marker for the hook.** Rejected in round 2: `pre-push` already receives the pushed range.
* **A per-base test-command field for deliver.** Rejected in round 2: the suite is already named by the repo's existing full-suite command; a third place to name it would drift.
* **Git plumbing with a temporary index for the off-checkout commit.** Chosen in round 1, rejected by the user in round 2: about six Windows fixes, and a different kind of commit from every other record commit. A temporary worktree is used instead.
* **Dropping the `pre-push` hook.** Rejected by the user in round 2: reconcile reports only after the fact; the hook stops the push.
* **Deliver refusing while a feature on the base branch is mid-build.** Rejected by the user in round 2: unfinished work is not on the base branch, so the refusal protects nothing.
* **Scanning all of `docs/` for unadopted docs.** Rejected by the user in round 2: every ordinary note would need a "dismiss" record.

## Key Decisions & Staging for Next Steps

- Route: feature — interface

**Decided in round 1**

* The base branch is only for features that are not working software on their own. Standalone features keep branching from `main`.
* `base` is an optional field in `feature.json`, written once by `new`, defaulting to `main`. Briefs carry a `Base:` line. Membership comes from these records only.
* `done` means merged into the feature's own base branch with `signed-off`. "Shipped to `main`" is derived and reported separately.
* Features merge their base branch in, never `main`. The as-built fold and post-merge fixes land on the base branch.
* The task-trailer range is stored as a start SHA in `feature.json`.
* Brief and design discovery reads from the base branch's ref, not from the disk.
* Names stay globally unique. One active feature, repo-wide, as today.
* Order: `light-cycle` ships first, unchanged. `base-branch` then makes the merge target one resolved value used by both.

**Decided by the user after round 1**

1. A brief approved during a build is committed to its base branch at approval. It never waits in `.xagent/`. (Mechanism changed in round 2.)
2. A light deliver step gates the merge of a base branch into `main`; reconcile detects merges that skipped it; a `pre-push` hook acts as a speed bump. (Hook confirmed in round 2.)
3. The base branch is chosen automatically at `new` and shown.
4. Docs already on a base branch are adopted.

**Decided by the lead in round 2** (follow from the lenses; no trade-off left open)

1. A missing base branch gives a `base missing` state that does not hold the lock, replacing round 1's fallback to `main`.
2. `light-cycle`'s three `main` literals and its in-progress gate move with this change, through the same resolved merge target.
3. Deliver refuses unless `main` is already in the base branch, refuses with unadopted rows or an open light cycle, has the approved host-run escape, and merges only a green, unchanged SHA. Pinned trailer `Xagent-Delivery: base=<branch> sha=<40-hex>`.
4. Undelivered detection judges the base branch's first-parent commits against delivery trailers, so fast-forwards are caught and `finish` and `light-cycle` merges are never flagged.
5. The off-checkout commit helper adds files only, never merges, and never takes the repo lock itself; its callers do.
6. One claim function, reading the base branch's tree; adopted sources are claimed by a `Source:` line; review docs move only when named at adoption, into `reviews/adopted/`.
7. `new` announces the base before writing, accepts `-Base`, and refuses a brief/checkout mismatch.
8. Status on `main` summarises every recorded base branch, and can be asked for a named base branch; it shows hook state.
9. One glossary, a branch diagram and an end-to-end example in the design.

**Decided by the user after round 2** (the lead's recommendations, all accepted)

1. **The off-checkout commit uses a temporary detached worktree**, not plumbing. It runs only when the base branch is checked out nowhere, gets line endings, file modes, hooks and signing from a normal `git commit`, and a folder left by an interrupted run is removed on the next run.
2. **The `pre-push` hook stays**, with the round 2 limits: `sh` only until a push of `main`, checks only the pushed range, fails open, not installed over a foreign hook or with `core.hooksPath`, state shown in status.
3. **Deliver does not refuse while a feature on the base branch is mid-build.** It lists those features in its output.
4. **The unadopted-doc scan reads only `docs/designs/` and `docs/briefs/`** on the base branch.

## Lens Runs

| Round | Lens | Agent/model | Status | Note |
|---|---|---|---|---|
| 1 | zoom_out | cursor/grok-4.7-medium | done | |
| 1 | design_critic | agy/gemini-4-neon-medium | done | first launch hit `sandbox: no free slot` (another session held a slot); rerun alone |
| 1 | inventive_catalyst | cursor/glm-5.2-high | done | |
| 1 | comprehension | cursor/composer-2.5 | done | first launch hit `sandbox: no free slot`; rerun alone |
| 1 | structural | cursor/grok-4.7-medium | done | |
| 1 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | done | |
| 2 | zoom_out | cursor/grok-4.7-medium | done | |
| 2 | design_critic | agy/gemini-4-neon-medium | done | |
| 2 | inventive_catalyst | cursor/glm-5.2-high | done | |
| 2 | comprehension | cursor/composer-2.5 | done | |
| 2 | structural | cursor/grok-4.7-medium | done | |
| 2 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | done | |

## Dropped Findings

- r1 design_critic: "machine-wide slot budget across `feature` and `brainstorm`, `agy` serialization against build councils, base-wide token aggregation": outside scope. Existing no-free-slot handling pauses and reports, and usage stays per feature. Noted under Machine limits.
- r1 design_critic: "`git cat-file --batch` instead of per-entry `git show` in status": implementation detail for the design. Compact rows are kept. (Round 2 raised it again with base-wide scans; now noted in Base-scoped status.)
- r1 design_critic: "`final.diff` size guard before the drift check": unrelated to base branches. Scoping the range to `<base>...feature/<name>` already removes the main source of bloat.
- r1 design_critic: "SandboxEnv cache keys may follow the base branch's head SHA and rebuild on every brief commit": not shown to be true. Leave for the design's code check.
- r1 design_critic: "read-only conflict pre-check with `git merge-tree` at the start of sign-off": deferred to design as an optional improvement. It applies to `main` today as well.
- r1 implementation_readiness #3: "tracked marker of a base branch so a fresh session can tell `auto-reviewer` is a base branch": conflicts with the decision that a record naming the branch is the marker.
- r1 implementation_readiness #3: "version sentinel so a rolled-back script fails loudly instead of dropping `base` on rewrite": low likelihood. Left to design as a schema note.
- r1 implementation_readiness #8: "`new`'s one-in-progress rule blocks the second feature on a base branch": does not hold once `done` means "merged into its base branch".
- r1 implementation_readiness #14: "usage rows should carry the base branch": global name uniqueness keeps per-feature usage unambiguous.
- r1 implementation_readiness #11: "how a base branch is created from a remote-only ref": out of scope. A local branch is required.
- r1 comprehension #3: "persisted current base branch per session or program": conflicts with scope coming from the checkout.
- r1 comprehension #10: "pick a term other than 'base branch'": kept. Messages always say "base branch `<name>`".
- r1 comprehension #11 and zoom_out #7: "a routing row for `light-cycle` on a base branch": deferred until `light-cycle` ships. Covered by the ordering decision.
- r2 inventive_catalyst #1: "a durable, ordered queue of pending ref mutations behind one intermediary": more machinery than one developer needs; a bounded retry and a clear failure are kept.
- r2 inventive_catalyst #2: "`refs/xagent/main-verified` marker so the hook re-walks nothing": `pre-push` already receives the pushed range.
- r2 inventive_catalyst #3: "registry of recorded base-tip SHAs; a merge is a delivery iff its second parent equals one": misses fast-forwards and needs a stored list; replaced by the first-parent-chain rule.
- r2 inventive_catalyst #5 and comprehension #9: "persist the one-time review-doc mapping": replaced by moving named reviews at adoption; nothing to persist.
- r2 design_critic #1: "classify first-parent steps on `main` by whether they add `feature.json` or briefs with a non-`main` base": breaks once those files are on `main`; the first-parent-chain rule covers the same cases with less.
- r2 design_critic #2 (case collisions, gpgsign, temp index path, mode from tree) and implementation_readiness #15: kept only as the cost list behind the worktree decision; they apply to plumbing, which was not chosen.
- r2 design_critic #4: "record the delivery test command in repo config": rejected, a third place to name the suite (zoom_out #3).
- r2 design_critic #8: "per-feature model-run cost multiplies across pieces of a base branch": the user's chosen workflow; route small follow-ups to `light-cycle` as today. Seed-doc size cap kept (Adopting docs).
- r2 structural #6: "always use plumbing, even when the base branch is the current checkout": the current checkout commits normally, as decided in round 1.
- r2 structural #6 and implementation_readiness #14: "move the repo lock to `git-common-dir` so worktrees share it": the skills run from the main checkout; a lock change touches every script. Left to the design's code check.
- r2 implementation_readiness #16: "add `.gitattributes` (`*.md text eol=lf`) as a deliverable": with a temporary worktree the normal filters apply, so it is not needed for this change. Left to design.
- r2 implementation_readiness #4: "`startSha` written once; reader rule": kept, in the site table.
- r2 implementation_readiness #9: "reconcile reports a delivery trailer naming a SHA not in `main`": kept implicitly; left to design as one more reconcile kind.
- r2 implementation_readiness #10: "one consolidated line when a docs-only base branch is delivered with N unadopted docs": not needed; deliver refuses while unadopted rows exist.
- r2 implementation_readiness #12: "review moves under an in-flight feature's `reviews/raw/`": reviews move only into `reviews/adopted/` of the feature being adopted, which has not started building.
- r2 comprehension #12: "`Base:` and `base` can disagree": `feature.json` is authoritative after `new`; the brief line only seeds it.
- r2 zoom_out #6: "hook has no removal story": covered by the marker line and fail-open rule; the hook is kept.
