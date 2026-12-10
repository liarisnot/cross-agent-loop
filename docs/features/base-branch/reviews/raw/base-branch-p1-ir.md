<!-- persona: implementation_readiness | agent: cursor | model: grok-4.7-high -->
I'll read the task file and follow its reviewer persona for a read-only review.The task is a REVIEW of the implementation plan. I'll read the plan, the locked design, and the referenced code so the findings stay grounded in what a worker would actually have to build.The plan points at a locked design and splits it into worker tasks. I'll check how those tasks are scheduled and whether the briefs, file lists, and tests actually pin one implementation.The plan is not ready to hand to workers. Two tasks will fail as written, and several others leave a choice that changes the behavior a second worker would ship.

## Blocker

**Severity:** Blocker
**Affected scope:** Phase 4 `deliver` (`docs/features/base-branch/plan.md` lines 70 and 75); `skills/feature/tests/fixtures/fake-delegate.ps1`

`deliver` must start `delegate.ps1 -SandboxRun` with `-Base <sha>` and without `-Worktree` or `-Feature`. The brief then says to add a mode or argument check to `fake-delegate.ps1` if the tests need one. That file is not in the task's file list, so the edit is out of scope for `verify`.

The fixture cannot stand in for that invocation today. Its `param` block has no `-Base`, and the script calls `[IO.Path]::GetFullPath($Worktree)` before it reads `XAGENT_FAKE_SANDBOX`. A call with `-Base` and no `-Worktree` dies before it records arguments or returns `ran`, `timeout`, `environment-missing`, `error`, or `slot-busy`.

Add `skills/feature/tests/fixtures/fake-delegate.ps1` to `deliver`'s files. The fixture must accept `-SandboxRun -Repo -Base <sha> -Command -TimeoutSec` with `-Worktree` absent, record that argument list, and only then return the existing modes.

## Blocker

**Severity:** Blocker
**Affected scope:** Phase 5 `cycle-prose` (lines 88 and 94) and `feature-prose` (lines 87 and 92); `skills/light-cycle/tests/Routing.Tests.ps1`; `skills/feature/SKILL.md`

`cycle-prose` adds the design file 20 phrase rows to `Routing.Tests.ps1`. The only phrase-row mechanism in that file is `$phraseTable` in `routing fire` and `routing exclusions`. A row is a phrase plus an owner, and the test requires that exact phrase in the owner's YAML `description`, before `Do not fire on`. The feature row is `deliver <branch>`. That string is not in `skills/feature/SKILL.md` today. The description ends at status, abandon, and the existing examples.

`cycle-prose` does not depend on `feature-prose` and its file list does not include `skills/feature/SKILL.md`. Both tasks are ready at the start of phase 5 and do not share files, so `schedule` runs them together. `cycle-prose` then fails a test it is not allowed to fix.

`feature-prose` does not close the gap even after it merges. Design file 8, which that task follows, says the description gains "deliver". The entry rows `deliver <branch>`, `status on <branch>`, and `adopt <file>` are body text. The routing table checks the description, not the body.

Make `cycle-prose` depend on `feature-prose`. Tell `feature-prose` to put the exact description phrases `deliver <branch>`, `status on <branch>`, and `adopt <file>` before `Do not fire on`, and to keep the phrases `Routing.Tests.ps1` already matches (`small fix: X`, `a light cycle is open`, the design.md and signoff.md refusal lines).

## Major

**Severity:** Major
**Affected scope:** `new-base` (line 38); `status-base` (line 57)

The same briefs both add fields and tell the worker the main-repo result is unchanged.

`new-base` says `new` adds `base` to its result, including `main`, and also says the test is "main feature byte-identical to today". The locked design freezes the `feature.json` record when the base is `main`. The command result gains `base`. Today's `new` result is `name`, `branch`, `designDoc`, `designDocExists`.

`status-base` adds `bases` and `contradictions` on every status call, and `shippedToMain` / `baseExists` on done rows, and also says "main repo output unchanged". The design's compatibility check is the same output for the six features already on `main`, apart from new empty fields.

Pin the bytes. For a `main` feature, `feature.json` is unchanged and `new`'s JSON gains `base: "main"`. For status with no base branch, `features[]` rows stay name and stage, `bases` is `[]`, `contradictions` is `[]`, and a selected done feature on `main` gains the two booleans. Assert those shapes. Do not assert full-document equality against today's output.

## Major

**Severity:** Major
**Affected scope:** `finish-abandon` (line 53); design site 7; `Invoke-StageFeature` in `skills/feature/scripts/feature.ps1` around lines 911–925

The brief says main features behave as today. Design site 7 says a skipped or refused switch still abandons successfully and the result gains `checkout` (the branch it stayed on). Today a clean abandon runs `git switch main` with no catch. A refused switch throws out of `Invoke-StageFeature` and the result has no `checkout`.

Those two sentences ask for different code. Specify this and test it:

- Clean tree, base exists, base not checked out elsewhere: switch to the base. A `main` feature still switches to `main`.
- Dirty tree: do not switch. Result is `ok` and `checkout` is the feature branch.
- Base missing, or base checked out in another worktree: do not switch, do not fail the abandon. `checkout` is the branch left checked out. Fall back to `main` only when the base is missing and `main` itself can be switched to.
- The other-worktree refusal for `finish` is separate and still fails `finish` before any switch, with `signed-off` left recorded. Give that error an exact string that includes the worktree path.

The brief never lists those assertions. "Tests in those two Describes using New-BaseBranchRepo" does not name them, so a single happy-path test satisfies the sentence. Require one assertion per case above, in `feature.ps1 finish` and `feature.ps1 stage and gate`.

## Major

**Severity:** Major
**Affected scope:** `status-base` (line 57), sites 5, 6, 8, and 9; `light-cycle-target` (line 59), site 16; `undelivered` (line 73); `check-push` (line 77)

Several user-visible strings and one result shape are still choices.

- Brief-vote and name-taken errors use `<place>` (`brief <name> says <x> on <place>…`, `feature <name> already exists on <place>`). Define `<place>`: `.xagent` for the brainstorm copy, the branch name for a tree (`main`, `auto-reviewer`, `feature/<name>`), and `checkout` for the working tree.
- Reconcile on a base with a merge in progress. Today's message is `a merge into main is in progress; finish or abort it`. Set the message to `a merge into <base> is in progress; finish or abort it`, and emit it when the checkout is `main` or the feature's base.
- `merged-without-signoff` names the first branch found. Use `<feature-branch> is merged into <branch> but signed-off is not recorded`, checking the base first and `main` only when the base is not `main`, one contradiction per feature.
- With nothing selected, `reconcile` returns `{ok: true, contradictions: []}` and omits `name`, `changes`, and `lost`. It does not throw `no feature selected`. `undelivered` then appends `{kind: "undelivered-base", message: ...}` to that array.
- `Get-RecordedBaseBranches` is a set, but `check-push` reports the first undelivered base. Sort the names with ordinal comparison and test two undelivered bases so the earlier name wins.
- Light-cycle `merge` currently fails with `merge check 1: not on main`. Set that message to `merge check 1: not on <target>: <checkout>` when `target` is absent (`main`) or present. The start refusal stays `not on main or a base branch: <checkout>`.

`status-base`'s test list does not mention the drift range, the rule-file diff, merge-in-progress, merged-without-signoff, or the no-feature reconcile result. Add those cases. The behavior paragraph already requires `<base>...feature/<name>` for sites 5 and 6.

## Major

**Severity:** Major
**Affected scope:** `deliver` (line 75); `Get-DocClaims`

`Get-DocClaims` drops every path that already exists on `main`. Design step 4 returns `unadopted` after the merge. A call after `Invoke-MergeNoFfOrAbort` returns an empty list, and a test that only checks the property exists still passes.

Snapshot `Get-DocClaims -Base <b>` before the merge, under the second lock, and return those paths as `unadopted`. Assert a base that contains `docs/designs/scoring-rules.md` absent from `main` returns that path after a green delivery.

## Major

**Severity:** Major
**Affected scope:** `base-readers` (line 20); later tasks that call `New-BaseBranchRepo` and do not list `skills/feature/tests/TestHelpers.ps1` (`resolver`, `finish-abandon`, `new-base`, `undelivered`, `deliver`)

`New-BaseBranchRepo` has no parameters or return value. Design file 18 also requires a hand-merged base. The plan's options are a finished feature with the branch kept or deleted, a brief-only base, and a delivered base. Later tasks cannot edit `TestHelpers.ps1`.

Pin this signature in `base-readers`:

`New-BaseBranchRepo [-FinishedFeature] [-KeepFeatureBranch] [-BriefOnly] [-Delivered] [-HandMerged] [-NoFf]` returns the repo path. It always creates `main` and `auto-reviewer` with `main` merged in. `-Delivered` merges `auto-reviewer` into `main` with `--no-ff` and trailer `Xagent-Delivery: base=auto-reviewer sha=<tip>`. `-HandMerged` merges `auto-reviewer` into `main` with no trailer (`-NoFf` selects `--no-ff`, otherwise fast-forward). `-BriefOnly` commits `docs/briefs/<name>.md` with `Base: auto-reviewer` and no `feature.json`. Callers add worktrees and dirty trees in their own test files.

## Major

**Severity:** Major
**Affected scope:** `schemas` (line 18); `skills/light-cycle/schemas/cycle.schema.json`; `skills/feature/schemas/status.schema.json`

`cycle.schema.json` has `additionalProperties: false`, so `target` must be declared or later `Write-Cycle` throws. The brief gives `target` the same pattern as `base`, then only requires that an old `cycle.json` without `target` validates. A missing pattern, or a pattern that rejects `auto-reviewer`, still passes that test.

Require `Test-Json` to accept `target: "auto-reviewer"`, reject `main`, `feature/x`, `fix/x`, and the same illegal forms as `base`, and accept a cycle that omits `target`.

The status sample is only "a sample with base, bases, and contradictions validates". Require one sample that includes every Status fields shape: `features[]` stage `base-missing` plus `base`, `shippedToMain`, and `baseExists`; a `base` object whose `hook` is `installed` and whose rows cover `feature`, `brief`, and `unadopted`; a `bases[]` entry; and a `contradictions[]` entry. Keep `base-missing` off the selected-feature `stage` enum. Keep `status-none.json` and `status-selected.json` valid unchanged.

## Major

**Severity:** Major
**Affected scope:** Every WorkGuard task's acceptance filter; `check-push` (line 77); `light-cycle-target` (line 59); `undelivered` (line 73); `main-literal` (line 96)

The task commands do not prove the behavior the briefs require.

- Each WorkGuard brief updates the exact list in `exports exactly the shared functions`, inside Describe `WorkGuard repository`. The filters (`WorkGuard base*`, `WorkGuard resolver*`, `WorkGuard temp*`, `WorkGuard add files*`, `WorkGuard claims*`, `WorkGuard undelivered*`) do not run that test. `commit-file` also moves `Invoke-FeatureCommit`, which `finish`, `plan`, `commit-records`, and `stage` call, and its filter does not run those Describes. Add `WorkGuard repository*` to every WorkGuard task filter. Add the existing commit Describes to the `commit-file` filter, or make that task's command the phase-2 suite.
- `check-push` runs FullName `hooks*` and never names the Describe. Pester with `Run.Exit` exits 0 when the filter matches nothing. Require Describe `hooks` in `hooks.Tests.ps1`, and require each case in the brief: non-main push exits 0 and does not start `pwsh`, a zero local sha exits 0, a clean main push exits 0, an undelivered push exits 3 with the CUJ 4 line, `git push origin <b>:main` is checked, and a missing script exits 0.
- `light-cycle-target` requires an old `cycle.json` without `target` and a main cycle that omits `target`, but the filter is only `light-cycle start*`, `status*`, and `merge*`. `light-cycle schemas` is outside it. Put those two cases in `light-cycle start` or `light-cycle status`, and assert `start` and `status` return `target` (`main` when the field is absent, the branch name when it was written).
- `undelivered` names the fast-forward, `--no-ff` hand merge, delivered, partially delivered, `n = 0`, finish and cycle merges, and a base with no record. It also requires an unresolvable `covered` sha to count as not covered, and no test covers that. Add that case: a trailer whose sha does not resolve is `undelivered-base`.
- `main-literal` says each allowed hit is a narrow pattern and a real leftover is reported rather than allow-listed, but it does not list the patterns. Two workers will allow different lines in `feature.ps1`, `WorkGuard.psm1`, `light-cycle.ps1`, and the site 18 prose. Put the allowed patterns in the brief, one per design category (the absent-base default, `deliver`'s merge into `main`, `Base: main`, the schema's `(?!main$)`, the `main` next-step strings, `shippedToMain`, and the undelivered check's target). Any other hit fails the test.

## Major

**Severity:** Major
**Affected scope:** `feature-prose` (lines 87 and 92); design files 8–13; design file 17; NFR "Speed of status"

`feature-prose`'s command is the feature and light-cycle suites. Nothing in those suites reads `skills/feature/stages/deliver.md` or the new entry rows. A worker who leaves the prose out still passes.

Design file 17 requires a test that a phase-boundary merge of the base into `feature/<name>` does not add a sibling feature's `Xagent-Task` ids. `Get-XagentMergedTaskIds` already walks `--first-parent` back to `feature(<name>): start`. No task adds the test. Put it on `finish-abandon` or `status-base`: merge `auto-reviewer` into `feature/<name>` with a second parent that carries another feature's trailer, and assert `Get-XagentMergedTaskIds` does not return that id.

The speed NFR requires a fixture of 30 records on a base branch, status under 2 seconds on Windows, ancestry once per feature, and a move to one `git cat-file --batch` process if the budget is missed. No task owns that fixture or the fallback. Add it to `status-base`, and state that missing the budget means the readers in `WorkGuard.psm1` switch to `git cat-file --batch` in that same task.

## Nit

**Severity:** Nit
**Affected scope:** `schemas` file list (line 15); phase 1 test (line 11); `resolver` (line 34); the intro (line 5)

Name the new status sample, for example `skills/feature/tests/fixtures/samples/status-base.json`, instead of the whole `samples/` directory.

Phase 1 edits `cycle.schema.json` and its gate runs only `skills/feature/tests`. Run the light-cycle schema tests in that same gate so a broken `cycle.schema.json` fails phase 1.

`resolver` says values pass the `base` pattern, which rejects `main`, and the tests require `-Base main` to return `main`. State the exception in the brief: `main` is accepted only as an explicit `-Base main` or a `Base: main` vote, and it is never written to `feature.json`.

Moving `hooks.Tests.ps1` from design phase 2 to plan phase 4 is the right split, because `check-push` does not exist until phase 4. The intro records the main-literal move and the lead-owned docs, and does not record this one. Add one sentence next to the recorded deviations.
