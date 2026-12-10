<!-- persona: codebase_details | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Design document proposing base-branch support across feature, brainstorm, and light-cycle skills: recording an optional base branch in feature.json, committing approved briefs off-checkout to their base branch, base-scoped status and doc adoption, a tested deliver command with Xagent-Delivery trailers, reconcile/pre-push detection of unchecked merges into main, and light-cycle support on recorded base branches.

## Verdict: not-ready

### [Blocker] docs/designs/base-branch.md#L262-L266; skills/feature/scripts/WorkGuard.psm1#L272-L306,L327-L416; skills/delegate/scripts/delegate.ps1#L75-L78,L668-L706

Three contradictions with the existing sandbox helpers and delegate.ps1: (1) Line 265 tells the lead to run `delegate.ps1 -SandboxEnv -Apply` without `-Base <b>`, but delegate.ps1 defaults `-Base` to `HEAD` (which is `main` during `deliver`), so it builds the environment for `main` instead of `<b>` and loops on `environment-missing`. (2) `ConvertFrom-DelegateSandboxResult` in WorkGuard.psm1 returns `{command, where, passed, exitCode, tail, setup}` and discards the `timeout` discriminator (returning `passed=$false, exitCode=-1, setup=$null`), so `deliver` cannot distinguish `timeout` from a `ran` failure without reading the raw JSON `$raw.status` as light-cycle.ps1 does. (3) `Get-VerifySandboxProcessStartInfo` hardcodes `-Worktree` (which delegate.ps1 rejects combining with `-Base`), and the plan omits how `deliver` invokes `-SandboxRun -Base <sha>` or honors `$env:XAGENT_DELEGATE_SCRIPT` for tests.

**Recommendation:** Pass `-Base <b>` (or `-Base <sha>`) to `delegate.ps1 -SandboxEnv -Apply`; read raw JSON `status` (or extend `ConvertFrom-DelegateSandboxResult`) so `timeout` is distinct from `ran`; specify a `-Base`-mode sandbox helper in WorkGuard.psm1 that honors `$env:XAGENT_DELEGATE_SCRIPT`.

### [Blocker] docs/designs/base-branch.md#L57,L477,L506-L514,L609-L612,L661; skills/feature/scripts/WorkGuard.psm1#L606; skills/feature/tests/WorkGuard.Tests.ps1#L57-L88

The design claims 'every existing test passes unchanged' (L57, L477, L661) and lists only new tests for WorkGuard.Tests.ps1 (L609-L612), but WorkGuard.Tests.ps1#L57-L88 ('exports exactly the shared functions') asserts exact equality against a hardcoded 26-function list. Exporting the new WorkGuard.psm1 functions (and moved Invoke-FeatureCommit) will immediately break that test.

**Recommendation:** Explicitly list updating `Export-ModuleMember` in WorkGuard.psm1#L606 and updating the exact export-list test in WorkGuard.Tests.ps1#L57-L88, and qualify the 'every existing test passes unchanged' claim accordingly.

### [Blocker] docs/designs/base-branch.md#L204-L208,L552,L603-L607,L629-L632; skills/light-cycle/SKILL.md#L72-L74; skills/light-cycle/tests/Routing.Tests.ps1#L170-L172; skills/light-cycle/scripts/light-cycle.ps1#L335-L340

skills/light-cycle/SKILL.md#L72-L74 hardcodes `-Base main` on the checklist-review delegate command, so a light cycle on a base branch would review `main`'s tree instead of the base branch. Furthermore, skills/light-cycle/tests/Routing.Tests.ps1#L170-L172 explicitly asserts `$script:SkillText | Should -Match '-Base main'`. Neither the `-Base` change (nor exposing `target` in `light-cycle.ps1 start`/`status`) nor updating Routing.Tests.ps1#L170-L172 is in the plan.

**Recommendation:** Expose `target` in `light-cycle.ps1 start` and `status`, update `skills/light-cycle/SKILL.md#L73` to `-Base <target>` (or `-Base fix/<name>`), and update the `-Base main` assertion in `skills/light-cycle/tests/Routing.Tests.ps1#L170-L172`.

### [Blocker] docs/designs/base-branch.md#L170-L183,L276-L282,L293; skills/feature/scripts/WorkGuard.psm1#L51-L63

`Test-MergeBaseIsAncestor` in WorkGuard.psm1#L51-L63 verifies `refs/heads/$Descendant` and returns `$null` when `$Descendant` is not a local branch name, and throws on exit 128 when `$Ancestor` does not exist. In `Get-UndeliveredBaseCommits` (L280-L281), `K` and `covered` are 40-char commit SHAs (and `check-push` passes `<local sha>` as `-Target`), so `Test-MergeBaseIsAncestor` will always return `$null`. In `Get-EffectiveStage`/`Get-FeatureList`, checking a deleted `feature/<name>` branch as `$Ancestor` will throw.

**Recommendation:** Specify a commit/ref-safe ancestry helper (using `git rev-parse --verify` for both commits) for `Get-UndeliveredBaseCommits` and `shippedToMain`, and specify how `Get-FeatureList` derives stage for features read from a recorded base branch tree when `feature/<name>` has been deleted.

### [Blocker] docs/designs/base-branch.md#L485,L540; skills/feature/schemas/feature.schema.json; skills/feature/scripts/feature.ps1#L155-L159

The schema regex specified at L540 (`^(?!main$)(?!feature/)(?!fix/)[A-Za-z0-9._/-]{1,100}$`) does not enforce the accompanying prose constraints ('no `..`, no trailing `/` or `.lock`') nor reject leading `/` or `//`. Since L485 relies on validating branch names against this schema pattern before passing them to git, the implementer must invent the real regex, violating the Zero-Decision Rule.

**Recommendation:** Provide the complete, self-contained regex in `feature.schema.json` (e.g. adding `(?!/)`, `(?!.*\.\.)`, `(?!.*//)`, `(?!.*/$)`, `(?!.*\.lock$)` lookaheads) and verify it with `Test-Json` in PowerShell 7.4.

### [Major] docs/designs/base-branch.md#L499-L664

`Detailed Implementation Plan` lists 25 files flatly with no phasing or incremental checkpoints, failing the Implementation Readiness Standard's Phasing & Checkpoints requirement.

**Recommendation:** Partition the 25 target files into logical incremental phases (e.g., schemas + WorkGuard.psm1, feature.ps1 + hook, light-cycle, skill prose + routing tests, docs) with a build/test checkpoint per phase.

### [Major] docs/designs/base-branch.md#L181,L285,L509,L524; skills/feature/scripts/feature.ps1#L186-L193,L2035-L2043,L3422-L3425

(1) `Select-FeatureName` (feature.ps1#L191) and `Invoke-ReconcileFeature` (feature.ps1#L2037) only exclude `done` and `abandoned`, not `base-missing`; the plan only mentions excluding `base-missing` in `Get-InProgressFeatures`. (2) L285 and L524 state `reconcile` without `-Name` runs only repo-wide checks, contradicting feature.ps1#L3422-L3425 where omitting `-Name` auto-selects the active feature via `Resolve-FeatureName`.

**Recommendation:** Exclude `base-missing` in `Select-FeatureName` and `Invoke-ReconcileFeature` (wrong-branch check), and specify that `reconcile` uses `Select-FeatureName` (running repo-wide checks only when no feature is selected) so existing auto-selection callers do not break.

### [Major] docs/designs/base-branch.md#L216,L521; skills/feature/scripts/feature.ps1#L97-L122,L857-L863

`Resolve-NewFeatureDesignDoc` (feature.ps1#L97-L122) runs before `git switch -c feature/$Name <base>` and performs two working-tree `Test-Path` checks: L115 (default doc collision) and L120 (`designDocExists`). L216 only updates the default collision check to `git cat-file -e <base>:<path>`, leaving L120 checking the current checkout (e.g. `main`) and returning `designDocExists: false` when adopting a doc on `-Base auto-reviewer` from `main`.

**Recommendation:** Update both L115 and L120 in `Resolve-NewFeatureDesignDoc` to check `<base>:<path>` via `git cat-file -e`.

### [Major] docs/designs/base-branch.md#L163,L259-L268,L294,L521,L527; skills/feature/scripts/feature.ps1#L57-L66,L2363-L2380,L3355-L3364

Several `feature.ps1` implementation details are underspecified: (1) L521 adds a 'global name check against `main`, recorded bases and `feature/*`' not described in the Technical Plan (path checked and error message unspecified); (2) `feature.ps1#L3361-L3363` runs `Assert-DelegateFiles` and `Ensure-XagentExclude` (which writes `.git/info/exclude`) before subcommand dispatch, conflicting with read-only `resolve-base` and hook-invoked `check-push` (which also needs exit code 3 outside `Out-FeatureOk`/`Out-FeatureFail`); (3) `deliver -OnHost` omits the `-TimeoutSec` argument required by `Invoke-TaskTestCommand` (which defaults to 0), omits `-OnHost`/`-Quote` pairing validation, and does not specify the JSON fields for logging the quote; (4) `deliver` checking `scripts/test.ps1` on `<b>` must use `git cat-file -e "<b>:scripts/test.ps1"` since the checkout is `main`.

**Recommendation:** Specify the global name check path and error message, bypass `Assert-DelegateFiles`/`Ensure-XagentExclude` and outer error formatting for `check-push` (and avoid writes in `resolve-base`), specify `deliver -OnHost` timeout (`3600`), `-Quote` validation, and summary fields, and specify `git cat-file -e` for default `-Command` detection.

### [Major] docs/designs/base-branch.md#L232-L241,L510,L543-L547; skills/feature/schemas/status.schema.json#L12-L25; skills/feature/scripts/feature.ps1#L678-L741

(1) L236 defines brief rows as briefs on the base branch 'which have no `feature.json`'; for an in-progress feature whose `feature.json` exists only on `feature/<name>` (not yet merged into the base branch), checking only the base branch tree will emit duplicate `feature` and `brief` rows. (2) L234 does not specify whether `status -Base <b>` suppresses `Select-FeatureName` or what it returns when `<b>` is missing, `main`, or not a recorded base branch. (3) Exact `status.schema.json` shapes are omitted for `rows[]` (`stage`/`shippedToMain` on brief/unadopted rows, `name` format for unadopted rows), `bases[]` property names, `contradictions[]` schema, and `features[]` additions.

**Recommendation:** Deduplicate brief rows against `Get-FeatureList` by name; specify `-Base` interaction with `Select-FeatureName` and invalid/non-recorded `-Base` handling; document the exact JSON schema additions for `status.schema.json`.

### [Major] docs/designs/base-branch.md#L183,L197-L199,L255,L281,L525-L526; skills/feature/scripts/WorkGuard.psm1#L118-L141; skills/feature/scripts/feature.ps1#L911-L926,L1108-L1124,L2045-L2066

Undocumented edge cases in existing functions: (1) `Get-FeatureList` scanning recorded base branches (L183) must filter to records whose `Get-FeatureBase($feat) -ceq $b` (and apply the `signed-off`/non-`abandoned` check from WorkGuard.psm1#L132-L135) because base branches inherit `main`'s `docs/features/` tree. (2) `commit-records -AdoptReview` (L255, L525) must pass both `docs/features/$FeatureName` and the removed source paths to `Invoke-FeatureCommit`, create `reviews/adopted/`, and define refusals for duplicate basenames, existing destinations, dirty/untracked sources, or `..` traversal. (3) Reconcile Site 9 (`merged-without-signoff`) does not specify deduplicating when `base` is `main` or when the feature is an ancestor of both `base` and `main`. (4) Abandon Site 7 says it 'reports where the checkout stayed', but `Invoke-StageFeature`#L925 currently returns only `{name, from, to}`. (5) `Get-UndeliveredBaseCommits` Step 4 must match `base=<b>` as an exact token and handle missing `<sha>` objects safely.

**Recommendation:** Document each of these five behaviors explicitly in the Technical Plan / Detailed Implementation Plan so the implementer makes zero design choices.

### [Nit] docs/designs/base-branch.md#L57,L132,L208; skills/feature/SKILL.md; skills/light-cycle/SKILL.md

Minor count discrepancies: L57 says `light-cycle`'s four `main` uses while L132 says three `main` literals (sites 14-16 span 3 sites / 4 literals); Site 18 cites `SKILL.md (9)` and `skills/light-cycle/SKILL.md (4)` whereas actual counts are 10 occurrences across 9 lines in `skills/feature/SKILL.md` and 3 occurrences in `skills/light-cycle/SKILL.md`.

**Recommendation:** Align the `main` occurrence counts in L57, L132, and Site 18.

### [Nit] docs/designs/base-branch.md#L224-L226

`Add-FilesToBranch` does not specify what happens if the file written to `<b>` is byte-identical to what is already committed at `-Path` on `<b>` (`git commit` exits 1 with 'nothing to commit').

**Recommendation:** Specify whether an identical file is a no-op returning the existing tip SHA or a refusal.

