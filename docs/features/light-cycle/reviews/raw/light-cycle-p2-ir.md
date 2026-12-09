<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
# Implementation-readiness review — `docs/features/light-cycle/plan.md` (round 2)

Read the full plan, the locked design (`docs/designs/light-cycle.md`), the round-1 record (`reviews/plan-1.md`), and the code the tasks touch: `skills/feature/scripts/feature.ps1`, `skills/feature/tests/feature.Tests.ps1`, `TestHelpers.ps1`, `fixtures/fake-delegate.ps1`, `skills/delegate/scripts/delegate.ps1`, `Roles.psm1`, `scripts/test.ps1`, `benchmarks/bench.py`, `README.md`.

The plan is in good shape: every task has exact repo-relative paths, a profile, a timeout, a dependency chain that matches the design's phase order, filtered acceptance commands that exclude only `Live`, and an explicit "no Slow/Live tag" rule. The round-1 fixes all landed (verified below). What remains is one subcommand whose plumbing is still unspecified, one fixture-ownership trap between two phase-2 tasks, and several acceptance commands that don't prove what their brief asks for.

---

## Blockers

None. Nothing in the plan is guaranteed to break a worker or the tree; the findings below are fixable in the briefs.

## Majors

**1. Severity: Major — `cycle-test-merge`: the `test` subcommand's plumbing has no home.**
Affected scope: `cycle-test-merge` (files `skills/light-cycle/scripts/light-cycle.ps1`), design "Test outcomes"; helpers at `feature.ps1:2683-2741`, `feature.ps1:2834-2881`.
The brief says "wraps the files.json test command with WorkGuard's `New-TaskTestWrapper` and reads the result with `ConvertFrom-DelegateSandboxResult`". `New-TaskTestWrapper` only returns a base64 blob; in `feature.ps1` the blob is embedded in a `-Command` prelude (`'[Console]::OutputEncoding = …; pwsh -NoProfile -NonInteractive -EncodedCommand ' + $encoded + '; exit $LASTEXITCODE'`, `feature.ps1:2692-2693`) and the result is read back from stdout by `Get-DelegateSandboxJsonFromStdout` (`feature.ps1:2724`). Neither the prelude nor the stdout parser is on `workguard-move`'s moved/exported set, and the brief never names them. A worker that passes the bare blob as `-Command` gets a run that exits non-zero for the wrong reason, which the fake sandbox's `ran` mode happily reports as `status: ran, exitCode ≠ 0`.
Guidance: name the three pieces and decide where they live — either (a) move `Get-VerifySandboxProcessStartInfo` / `Invoke-TaskTestCommandInSandbox` / `Get-DelegateSandboxJsonFromStdout` into `WorkGuard.psm1` (adds `skills/feature/scripts/WorkGuard.psm1` + `feature.ps1` to `workguard-move`'s scope, and a fourth as-built deviation), or (b) state that `light-cycle.ps1` builds the prelude inline exactly as `feature.ps1:2692-2693` does and parses the last non-empty stdout line with an `ok` property. Say which, and say it in `cycle-test-merge`, since the design only points at it with "as `feature.ps1 verify` does".

**2. Severity: Major — the D5 review fixtures are consumed by `cycle-core` but owned (and unverified) by `cycle-schemas`.**
Affected scope: `cycle-schemas` (test list, 11 fixture files), `cycle-core` (files: `light-cycle.ps1`, `light-cycle.Tests.ps1` only).
`cycle-core` must do "D5 parsing for every fixture", but the fixtures are created by `cycle-schemas` and are not in `cycle-core`'s `files`. Nothing in `cycle-schemas`' acceptance command (`light-cycle schemas*`) proves that a review fixture carries its decisive line — e.g. that `review-ready-schema.md` really has `^## Verdict: ready$`, that `review-both-forms.md` puts `## Verdict:` before `VERDICT:`, or that `review-feature-schema.md` puts the `REALLY-A-FEATURE:` line first in a Blocker description on its own line. If one is off, `cycle-core`'s worker gets a red test it cannot fix without leaving its allowlist, and burns a whole run on "stop and report".
Guidance: add to `cycle-schemas`' Describe 'light-cycle schemas' one assertion per review fixture that its decisive line matches the D5 regex (cheap, pure content checks), and/or add `skills/light-cycle/tests/fixtures/review-*.md` to `cycle-core`'s `files` with "fix a malformed fixture in place; change no test expectation". State plainly that the `summary-*.json` fixtures are shape examples only and that all dynamic values (repo, taskId, baseSha, worktree) come from `New-FakeRun` — right now a worker may try to reuse `summary-review-ok.json` with its fixed `baseSha` in a merge test.

**3. Severity: Major — `cycle-core` and `cycle-test-merge` are past the task-size budget, with clean seams available.**
Affected scope: `cycle-core` (5 subcommands + 6 Describes + `New-FakeRun`), `cycle-test-merge` (test + merge, 10 merge checks, 3 Describes).
`cycle-core` is realistically 600–900 lines of `light-cycle.ps1` plus 700–1,200 lines of tests; `cycle-test-merge` is comparable. Delegate's guidance is ~600 lines / ~20 worker minutes, and `docs/test-plan.md` records a 1,840-line `code-hard` task that took 44 minutes and hit its timeout — `-TimeoutSec 2400` leaves little margin.
Guidance: size alone is not a reason to split, but here the seams are real interfaces: (a) `start` + `status` + `stop` + state I/O + `nextRunId` (no review parsing), then (b) `record` (three steps, D5, caps) + `approve`; and for the merge task, (c) `test` (delegate sandbox plumbing + Test outcomes rows), then (d) `merge` (checks 1–10 + envelope). Each half has its own Describes and its own test filter.

**4. Severity: Major — `workguard-move`'s new `scripts/test.ps1` assertion has no stated implementation, and the obvious wrong one recurses.**
Affected scope: `workguard-move`, `skills/feature/tests/feature.Tests.ps1` Describe 'scripts/test.ps1' (line 4147).
"Add one assertion … that the candidate list names `skills/light-cycle/tests`" does not say how. The two natural readings are "read the runner's text" (correct) and "run the runner and inspect its output" — the latter, launched from inside the suite with no `-Path`, runs the whole suite recursively, and with `-Path skills/light-cycle/tests` at phase 1 it prints "no test folders" and proves nothing.
Guidance: state it: `Get-Content -Raw -LiteralPath $script:testRunner | Should -Match 'skills/light-cycle/tests'` (the literal appears because the candidate is built as `Join-Path $repoRoot 'skills/light-cycle/tests'`, `scripts/test.ps1:24-27`).

**5. Severity: Major — the design's P4 gate is dropped without being declared.**
Affected scope: Phase 4 (Test line), plan summary's deviation list, design P4 gate + Verification Plan.
The design's P4 gate is "`python benchmarks/bench.py usage` runs; manual routing checks in `docs/test-plan.md`", and its Verification Plan adds "`bench.py usage` shows a `light-cycle: <name>` row after the CUJ 1 trial". The plan replaces the gate with the two suites and tells `bench-groups` "do not run usage (it rewrites `benchmarks/REPORT.md`)". That decision is right — `usage()` reads `%LOCALAPPDATA%\xagent\runs.jsonl`, which the AppContainer blocks, and it rewrites a tracked file — but it is a fourth deviation, and it removes the only end-to-end check that `main(argv)` still reaches `feature_group`.
Guidance: add it to the summary's deviation list with the reason (profile read is sandbox-denied; `REPORT.md` rewrite is outside every task's `files`), and add "run `python benchmarks/bench.py usage` on the host after the CUJ 1 trial and fold the `light-cycle: <name>` row into `REPORT.md`" to the lead's sign-off steps, beside the CUJ 1–5 trials.

**6. Severity: Major — prose tasks' acceptance commands don't prove the prose exists.**
Affected scope: `light-skill` (SKILL.md + 3 templates unverified), `light-docs` (the five routing phrases in `docs/test-plan.md` unverified).
`light-skill`'s only test runs `Routing.Tests.ps1`, which reads the three `description` frontmatters. A worker could ship a `SKILL.md` with no body and three empty templates and pass. `light-docs`' test greps for `light-cycle` and `CUJ 5` but not for the five phrases design file 19 requires.
Guidance: for `light-skill`, add one small `Describe` (in `Routing.Tests.ps1` or a `light-cycle.Tests.ps1` addition — say which) asserting the three template paths exist and that each contains its required heading (`## What to do`, the D8 item-table request, the round number), plus that SKILL.md names `start, record, approve, test, merge, stop, status`. For `light-docs`, extend the grep to the five phrase strings (`small fix: X`, `fix X with a light cycle`, `light cycle for X`, `design a feature for X`, `let's brainstorm X`).

**7. Severity: Major — the routing test covers one exclusion case where design file 13 / Routing requires five.**
Affected scope: `light-skill` + `skill-routing`, `skills/light-cycle/tests/Routing.Tests.ps1`.
The design's Routing section says, for each phrase: it appears in the owner's description before `Do not fire on`, and in **every other** description only after `Do not fire on` or not at all. The plan writes fire checks for all five phrases and then adds only "`small fix: X` in feature and brainstorm" as an exclusion. Nothing checks that light-cycle's description keeps `design a feature for X` / `let's brainstorm X` after its `Do not fire on`, or that feature's keeps `let's brainstorm X` after it — which is exactly the regression this test exists to catch (design G1).
Guidance: build the table as phrase → owner and assert both directions for all five in `skill-routing` (the descriptions already satisfy it, so it should go green immediately).

## Nits

**8. Nit — `test`'s "dirty" rule is undefined.** Design Phases say `test` refuses when the worktree is "dirty"; `cycle-test-merge` repeats it without saying which helper decides. `feature.ps1`'s worktree rule is `Test-MergeBlockingPorcelainLine` over `status --porcelain --untracked-files=all` (`feature.ps1:3088-3092`). Say which, and note that `.xagent/` entries are ignored only because `delegate.ps1` appends `.xagent/` to the shared `info/exclude` — so a hand-built test worktree must do the same.

**9. Nit — pin `tests[].exitCode` nullability in `cycle-schemas`.** "every property required, null where shown" plus the example (`"exitCode": 0`) reads as non-nullable, while the design's bullet says it is `null` on `timeout`, and `cycle-test-merge` stores timeout rows. Write "`exitCode`: integer or null (null on `timeout`)" in the schema brief.

**10. Nit — "Add a TestHelpers.ps1 helper only if more than one block needs it" is a decision.** The answer is fixed: three blocks (`path rules (unit)`, `commit message (unit)`, `cache path (unit)`, at lines 172, 232, 271) now import from the module. Either say "add `Import-WorkGuard` to `TestHelpers.ps1` and use it in all three" or "inline `Import-Module` in each of the three blocks".

**11. Nit — the bench acceptance command should pin its env.** `import bench` evaluates `Path(os.environ["LOCALAPPDATA"]) / "xagent"` at module level (`bench.py:40`); in a sandbox whose env is trimmed this is a `KeyError` unrelated to the change. Prefix the command with `$env:XAGENT_LOG_DIR` set to a temp path (or `os.environ.setdefault`).

**12. Nit — merge/record refusal texts are unspecified.** `merge` must "→ `stopped` with the reason" (design), but neither the error string per check nor how `stop.reason` is shaped is written down, and `light-skill` later shows that text. One sentence fixes it: `{ok:false, error:"merge check <n>: <short reason>"}` and `stop.reason` = that error.

**13. Nit — `workguard-helpers` should point at the code to copy.** "runs `git merge --no-ff -m …`, on failure collects …, runs `merge --abort` when `MERGE_HEAD` exists" is exactly `feature.ps1:3095-3117`; naming those lines removes any question about how failures are captured (raw `& git`, not `Invoke-GitRepo`, which throws).

**14. Nit — `workguard-move`'s discovery step can be answered now.** The brief asks the worker to find "any other private function they call" with `Select-String`. I checked the set: every callee of the 19 listed functions is itself on the list (`Normalize-ScopePath`/`Convert-ScopeGlobToRegex` for `Test-PathInScope`, `Test-CachePath` for `Test-MergeBlockingPorcelainLine`, `Invoke-GitRepo`/`Test-FeatureName`/`Test-MergeBaseIsAncestor` for the listing helpers). State "the expected answer is none; report any you find" so the worker does not go hunting or invent one.

**15. Nit — `light-skill` lacks the no-Slow sentence** that the other test-creating tasks carry. Harmless today (the phase-3 gate doesn't pass `-Fast`), but `Routing.Tests.ps1` tagged `Slow` would silently vanish from `scripts/test.ps1 -Fast`.

---

## Round-1 fixes checked

All 23 items are present, and I verified the repo-dependent ones: the `Get-FeatureFunctionScript` survivor list matches reality (`path rules`, line 234 `Limit-CommitMessage` and line 273 `Test-CachePath` all load moved functions and must switch to the module; only line 3553 `Get-DoctorSandboxDetail` and line 4047 `Stop-ProcessTree` stay); `Test-CachePath` is both on the moved list and in the module import for the `cache path (unit)` block; `Resolve-Repository` has exactly one caller (`feature.ps1:3773`); the bench command really does build its backticks with `chr(96)`; the timestamp rule is repeated in all three `cycle.json`-writing tasks; `New-FakeRun`'s `runs.jsonl` field list matches `delegate.ps1:1407` exactly (`ts, repo, taskId, agent, profile, model, role`); every task carries exact paths, a profile, a timeout and the no-Slow/Live rule; the fake-delegate modes listed (`ran, timeout, environment-missing, error, slot-busy, nojson, hang`) are the modes that file actually implements.

One consequence of fix 12 worth stating in the summary: the phase gates run under `-SandboxRun` against a checkout, and `-Feature light-cycle` satisfies delegate's `^[a-z0-9][a-z0-9-]*$` — that part is fine; what is not fine is the P4 gate, finding 5.
