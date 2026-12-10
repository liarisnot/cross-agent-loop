<!-- persona: implementation_readiness | agent: cursor | model: grok-4.7-high -->
I'll read the task file and follow the reviewer persona exactly.I'll review `docs/designs/base-branch.md` against the implementation-readiness standard, using the listed scripts and schemas as read-only context.The design is long and specific. I'll check it against the scripts, schemas, and stage files it names so gaps are grounded in the current code.The design is not ready to implement. The file list and most git rules are specific enough to code from, but several behaviors the implementer must ship are either missing or stated two ways. A fresh session would have to invent them.

## Blocker

**Severity:** Blocker

**Affected scope:** Detailed Implementation Plan, lines 499–657. There is no phase split.

**Finding & Guidance:** The readiness standard requires phases that each leave the tree buildable and `scripts/test.ps1` green. The plan is a flat list of 25 files. `Get-EffectiveStage` and `Get-FeatureList` in `skills/feature/scripts/WorkGuard.psm1` are on the path of every current feature test. Landing file 1 before its callers and tests breaks the suite, and the plan does not say which files land together.

Partition at least like this, and state that each phase ends with `pwsh -NoProfile -File scripts/test.ps1` green:

1. Schemas and read-side helpers (`Get-FeatureBase` returns `main` when `base` is absent). Existing tests stay green with no `base` written.
2. `Resolve-BaseBranch`, `new -Base`, hook install, `commit-file`.
3. Retarget `finish`, abandon, reconcile, status, and light-cycle.
4. `deliver`, `Get-UndeliveredBaseCommits`, `check-push`.
5. Brainstorm adoption prose, stage files, README, CHANGELOG, test-plan, handoff.

## Blocker

**Severity:** Blocker

**Affected scope:** Done rule, lines 166–183. `Get-FeatureList` / `Get-EffectiveStage` in `skills/feature/scripts/WorkGuard.psm1` (about lines 85–143). Required outcome at lines 181–183: a feature whose branch was deleted after `finish` is still listed as done.

**Finding & Guidance:** The pseudocode marks done only when `refs/heads/feature/<name>` is an ancestor of the base. After that ref is deleted, the record is found on the base branch’s tree (or on `main`), and the ancestry check cannot use the ref. Today’s helper `Test-MergeBaseIsAncestor` throws when `git merge-base --is-ancestor` exits 128, so status, reconcile, and `Get-InProgressFeatures` crash instead of listing the feature. Today’s `main`-tree scan does not call `Get-EffectiveStage` at all: a signed-off `feature.json` on `main` with no feature branch is hardcoded `done` (about lines 132–135). Routing that scan through the new pseudocode drops those features.

State this rule in the pseudocode:

- If `refs/heads/feature/<name>` exists, keep the ancestry checks as written.
- If the ref is missing and `signed-off` is set, return `done`. Do not call `merge-base` on the missing ref. `shippedToMain` is whether `gates.signed-off.sha` is an ancestor of `main`. That covers a branch deleted after `finish` and today’s `main`-tree rows.
- If the ref is missing and `signed-off` is absent, skip the record.
- `base-missing` applies only when the feature ref still exists, `signed-off` is set, the base ref does not exist, and `signed-off.sha` is not an ancestor of `main`.

Also say what `Select-FeatureName` does with `base-missing`. The router (SKILL.md, active-feature selection) currently treats anything other than `done` or `abandoned` as selected. `Get-InProgressFeatures` will exclude `base-missing`. Those two have to match, including a checkout that is sitting on `feature/<name>` whose base is gone.

## Blocker

**Severity:** Blocker

**Affected scope:** Base-scoped status, lines 232–241. `status.schema.json` (lines 543–547). `Get-StatusNextAction` in `feature.ps1` (about lines 569–614). Site 10 (line 199). `stages/status.md` (lines 591–595).

**Finding & Guidance:** `feature.ps1 status` is schema-checked, and the selected-feature object does not use the effective stage. `done` is a warning plus `nextAction`; the `stage` field stays the stored stage (`signoff`). The plan adds `base-missing`, `shippedToMain`, a `base` block whose rows always have `stage`, and a `bases` summary with a next step, without the JSON that a test can assert.

The plan has to add a field table:

- `features[]` when nothing is selected: add `base` (string) and `shippedToMain` (boolean). Add `base-missing` to that array’s stage enum only. The selected-feature `stage` enum stays the stored stages.
- Selected feature: `shippedToMain` (boolean, present when effective stage is `done`) and the same warning pattern as done. The deleted-base note ("delivered; base branch `<b>` since deleted") needs a field, because that row’s stage is `done`, not `base-missing`, so the lead cannot see that the base ref is gone. Add `baseExists` (boolean) on done rows.
- `base.rows[]`: `kind` is `feature`, `brief`, or `unadopted`. For `brief` and `unadopted`, `stage` is null and `shippedToMain` is false. `next` is a single string. CUJ 2 fixes the brief string: "design it as a feature". CUJ 5 fixes base-missing: "base branch `<b>` not found locally; restore it to deliver". The unadopted string is still a choice (the lead offers two routes; the row still needs one line).
- `bases[]`: keys `name`, `briefs`, `inProgress`, `doneNotDelivered`, `unadopted`, `exists`, `next`. Write the `next` sentence for each combination the risks section already names (behind `main`, ready to deliver, missing ref, work in progress, unadopted docs).
- `contradictions[]` on every status: `{kind, message}` like reconcile. For `undelivered-base`, use the hook sentence at lines 107–108.
- Full `nextAction` sentences, not the site 10 fragments. Main features keep "Nothing to do: the feature is done and merged into main." and "Run finish to merge into main." Base features need the full done sentence (include "not yet delivered" until `shippedToMain`) and "Run finish to merge into `<base>`."
- New fields stay optional in `status.schema.json` so `skills/feature/tests/fixtures/samples/status-none.json` and `status-selected.json` still pass. Assert the new fields in the new tests.

## Blocker

**Severity:** Blocker

**Affected scope:** `deliver` test step, lines 262–266. `ConvertFrom-DelegateSandboxResult` in `WorkGuard.psm1` (about lines 327–415). Phase-test reading in `skills/feature/stages/build.md` (about line 172).

**Finding & Guidance:** The bullets branch on delegate’s raw JSON: `ok`, `status: ran`, `exitCode`, `environment-missing`, `timeout`, `error` starting `sandbox: no free slot`. The sentence above them says to read that result with `ConvertFrom-DelegateSandboxResult`. That function does not return those fields. It returns `{passed, exitCode, tail, setup}` and renames `sandbox: no free slot` to `setup.status = slot-busy`. Phase tests do not use the converter; they read delegate’s stdout directly. One of the two instructions has to go.

Keep the bullets and parse delegate stdout the way `stages/build.md` does. Map failures onto the vocabulary the lead already uses: `failed` (ran, non-zero exit, include `tail`), `environment-missing` (include `proposal`), `timeout`, `slot-busy`, `sandbox-error`. Put `tail` on the sandbox failures too, because `stages/deliver.md` has to quote the lines before `-OnHost`. Do not call `ConvertFrom-DelegateSandboxResult` for this command.

## Blocker

**Severity:** Blocker

**Affected scope:** CUJ 1, lines 86–90. `deliver` check 1, line 261. `finish` switches to the merge target (`feature.ps1` about line 3299). `stages/deliver.md` (lines 567–571).

**Finding & Guidance:** `finish` leaves the checkout on the base branch. CUJ 1 then says "deliver auto-reviewer". `deliver` refuses unless the checkout is `main` with a clean tree. Nobody is assigned the `git switch main`. The lead can switch, or `deliver` can switch, and those are different programs.

Put the step in `stages/deliver.md`: if the checkout is `<b>` and the tree is clean, the lead runs `git switch main`, then `deliver`. If the tree is dirty, stop and ask the user to commit or stash. `deliver` itself keeps the "checkout is main" refusal and does not switch.

## Major

**Severity:** Major

**Affected scope:** Choosing the base branch, lines 151–164, against G1 at line 56.

**Finding & Guidance:** G1 says a brief that disagrees with a non-`main` checkout is a refusal. The function only refuses when step 2 and step 4 both apply and differ. Step 3 (checkout is `feature/<f>`, use that feature’s recorded base) is not part of the refusal, so a brief whose `Base:` differs from the checked-out feature’s base is silently taken from the brief. A brief with no `Base:` line (every brief approved before this change) is also unspecified: fall through, or refuse.

Write one order and one refusal:

1. `-Base` (must exist; `feature/*` and `fix/*` refused; `-Base main` means no `base` field).
2. Load every copy: `.xagent/brainstorm/<name>/concepts_brief.md` if it exists, and `docs/briefs/<name>.md` on the checkout, on `main`, and on every recorded base. A `Base:` line is the whole line `Base: <branch>` (no bullet). No `Base:` line means that copy does not vote. If two copies vote different branches, refuse with `brief <name> says <x> on <place> and <y> on <place>`.
3. If the checkout is `feature/<f>`, use `Get-FeatureBase` of that feature. If step 2 voted and the vote differs, refuse with the same "pass -Base" error used for step 4.
4. Else the checkout, when it is a real branch and not `main`, `feature/*`, or `fix/*`.
5. Else `main`.

`resolve-base` prints `{ok, base, baseFrom}`. `new` adds the recorded `base` to its existing ok object (`main` reported as `main`, field omitted in `feature.json`).

## Major

**Severity:** Major

**Affected scope:** `Resolve-MergeTarget`, lines 149 and 551–553. Sites 14–16 (lines 203–205). `skills/light-cycle/SKILL.md` line 73.

**Finding & Guidance:** `Resolve-BaseBranch` has an order. `Resolve-MergeTarget` does not, but it is the only call that is allowed to turn a situation into a merge target. Give it this body: a feature name argument returns `Get-FeatureBase` of that feature; with no name, the checkout must be `main` or a recorded base branch and that branch is the target; any other checkout throws `not on main or a base branch`.

`skills/light-cycle/SKILL.md` has three `main` hits, not the four in site 18. The checklist review is launched with `-Base main` (line 73). That is the tree the reviewer reads, before `fix/<name>` exists. File 15 only says the merge target is the cycle’s `target`, which does not force this flag to change. Set that `-Base` to the cycle’s `target`. Leave the worker and diff-review `-Base fix/<name>` as they are. `start`’s error text becomes `not on main or a base branch: <checkout>`.

## Major

**Severity:** Major

**Affected scope:** `deliver`, lines 257–270. G7 "mid-build" (line 61). Result field `inProgress` (line 268).

**Finding & Guidance:** Three holes in an otherwise step-by-step command:

- "Mid-build" and `inProgress` are different sets. Define `inProgress` as `Get-FeatureList` rows whose `base` is `<b>` and whose effective stage is not `done`, `abandoned`, or `base-missing`, captured under the second lock, just before the merge.
- `-OnHost` has no timeout. `Invoke-TaskTestCommand` requires one. Use 3600, the same value as `-TimeoutSec` on the sandbox run. Add `quote` to the returned object when `-OnHost` was passed; the key list at line 268 has nowhere to put it.
- After three failed `update-ref` retries in `commit-file`, and after a deliver merge conflict, name the `{ok: false, error}` string. A conflict uses the existing `Invoke-MergeNoFfOrAbort` abort path and returns `merge conflict in <files>`.

The lock release during the test is coherent only if a brief committed onto `<b>` fails the SHA check and the lead runs `deliver` again. Say that in `stages/deliver.md` so a moved `<b>` is a retry, not a bug.

## Major

**Severity:** Major

**Affected scope:** `pre-push` hook, lines 287–296. `check-push`, line 527. File 21 (lines 634–637).

**Finding & Guidance:** The status values are `installed`, `absent`, `foreign`, and `hooksPath`, but the install rule’s "otherwise" only names `foreign` and `hooksPath`. A file that already contains `# xagent-pre-push v1` falls through that "otherwise" and is reported `foreign`.

Detect in this order, from `--git-common-dir`:

1. `core.hooksPath` is set → `hooksPath`. Do not write.
2. `hooks/pre-push` is absent → `absent`. Install writes it, then the state is `installed`.
3. The file contains the line `# xagent-pre-push v1` → `installed`. Do not rewrite.
4. The file contains `# xagent-pre-push v` with a lower version → replace, then `installed`.
5. Otherwise → `foreign`.

`check-push` loops every recorded base. On the first undelivered base it writes one plain line, the CUJ 4 sentence, to stdout and exits 3. It does not print JSON (`Out-FeatureFail` exits 1). The `sh` hook copies that stdout through and exits 3. Any other script exit prints a warning and exits 0. The hook test installs the hook into a fixture repo first; the tracked file still has the `<skill dir>` placeholder.

If several bases are undelivered, exit 3 on the first in `Get-RecordedBaseBranches` order and name that one branch. Reconcile still reports every branch.

## Major

**Severity:** Major

**Affected scope:** Site 7, line 196. Abandon in `feature.ps1` (about lines 911–925). `feature.schema.json` pattern, line 540.

**Finding & Guidance:** Abandon today switches to `main` only when `Test-TreeClean` is true. Site 7 does not mention a dirty tree. `git switch` with a dirty tree can fail or carry the changes onto the base. Keep the guard: switch only when the tree is clean, to the feature’s base when that ref exists and is not checked out in another worktree, otherwise to `main`. If the switch is skipped or refused, abandon still returns ok and the lead reports `branch --show-current`, which SKILL.md already does for the `main` case. Add the other-worktree path to that sentence.

The `base` pattern in the plan allows what the same sentence forbids. `^(?!main$)(?!feature/)(?!fix/)[A-Za-z0-9._/-]{1,100}$` accepts `foo/../bar`, `foo/`, and `foo.lock`. Put every constraint in the one pattern that `Write-FeatureJsonFile` and `Resolve-BaseBranch` both use, including no `..` sequence, no trailing `/`, and no trailing `.lock`. An invalid `base` on a record is a refusal (`invalid base <value>`), not a skip.

## Major

**Severity:** Major

**Affected scope:** `new`, line 521. Design-doc check, lines 215–217. `Resolve-NewFeatureDesignDoc` (`feature.ps1` about lines 112–117). `Test-TreeClean` (`WorkGuard.psm1` about lines 46–48). Claims and adoption, lines 244–255. Brainstorm file 14 (lines 597–601).

**Finding & Guidance:** Four adoption behaviors are named and not defined.

- The name-collision test (line 617) has no predicate. Collision means `refs/heads/feature/<name>` or `docs/features/<name>/feature.json` on `main`, on a recorded base, or on a `feature/*` tip. A brief of the same name is not a collision. A `docs/designs/<name>.md` on the base, with no `-DesignDoc`, keeps today’s adoption error: `design doc docs/designs/<name>.md already exists; pass -DesignDoc to adopt it, or choose another name`, checked with `git cat-file -e <base>:<path>`. Also keep the working-tree check. `Test-TreeClean` ignores untracked files, so an untracked `docs/designs/<name>.md` is invisible to `cat-file` and would be overwritten after `switch -c`.
- Review files at adoption: the set is `git diff --name-only --diff-filter=A main...<base>`, outside `docs/designs/` and `docs/briefs/`, whose path contains the design file’s stem. The lead asks which to pass as repeated `-AdoptReview`. `commit-records` today commits only `docs/features/<name>`. The source deletions must be in the same `git commit` path list, or the tree stays dirty. The commit message stays `feature(<name>): <Message>` with `-Message` required; `stages/design.md` tells the lead to pass `-Message "adopt reviews"`.
- `commit-file` of a brief whose path already exists on `<b>`: refuse with `docs/briefs/<name>.md already on <b>`. Do not overwrite. That replaces today’s "ask whether to replace".
- "Starting from an existing doc": read the doc with `git show <base>:<path>`. Seed `r1/concept.md` from it. When the doc is longer than 80 lines, the seed is only the problem statement, goals, and open questions. "Ask only its gaps" means the gap check already defined at line 44: missing problem statement, missing detail to plan from, or missing implementation section. `Source:` is one line, `Source: <repo-relative path>`.

A not-signed-off feature whose base ref is gone stays in progress under the pseudocode (`else -> stored stage`) and holds the one-active-feature lock. `finish` then fails at `git switch`. Give that case the next step `base branch <b> not found locally; restore it or abandon`, and a `finish` refusal `base branch <b> not found locally` before any switch.

## Major

**Severity:** Major

**Affected scope:** Risk row "18-site change", line 497. Site 18, line 207.

**Finding & Guidance:** The `main`-literal test has no allow-list, so the implementer chooses which remaining `main`s are bugs. Fix the list in the plan. Allowed: default when `base` is absent; `deliver`’s merge into `main`; `Base: main`; the schema rejecting the value `main`; `Get-StatusNextAction` strings that still say `main` for main features; fixture setup that creates `main`; `shippedToMain` and the undelivered check’s target. Every other `main` in `feature.ps1`, `WorkGuard.psm1`, `light-cycle.ps1`, and the stage and skill files named in site 18 fails the test.

## Nit

**Severity:** Nit

**Affected scope:** `Get-UndeliveredBaseCommits` step 2, lines 279–281. `cycle.json` `target`, lines 555–559. `docs/HANDOFF.md`, lines 653–657.

**Finding & Guidance:** `n = 0` means `K` is the tip (index 0 of `git rev-list --first-parent <b>`), which is the fully merged case. "No `K`" is only when index `n` does not exist. Treating `n = 0` as "nothing of `<b>` is in the target" marks every real delivery undelivered.

Write `target` on new cycles only when it is not `main`, matching the `feature.json` rule, so main cycles stay byte-identical and old cycles still load.

`docs/HANDOFF.md` needs a defined contents list: base branch in use, features done and not yet delivered, hook state, and the `deliver` command. "State after the build" is not a change the implementer can make.
