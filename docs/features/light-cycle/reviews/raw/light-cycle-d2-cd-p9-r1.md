<!-- persona: codebase_details | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Add a new light-cycle skill (light-cycle.ps1, shared WorkGuard.psm1 extracted from feature.ps1, JSON schemas, SKILL.md, criteria.md, task templates, two delegate review standards, Pester tests, routing tests, bench.py grouping, and docs) implementing a single-approval, cross-family-reviewed, sandbox-tested, evidence-gated merge workflow for small changes.

## Verdict: not-ready

### [Blocker] docs/designs/light-cycle.md (lines 457, 471, 490, 512-518); skills/feature/tests/feature.Tests.ps1 (lines 172-178); skills/feature/tests/TestHelpers.ps1 (lines 92-106)

File 1 (WorkGuard.psm1) moves Normalize-ScopePath, Convert-ScopeGlobToRegex, and Test-PathInScope out of feature.ps1, and File 2 deletes the moved functions from feature.ps1. However, Describe 'path rules (unit)' in skills/feature/tests/feature.Tests.ps1 (lines 172-178) loads those exact three functions via Get-FeatureFunctionScript (skills/feature/tests/TestHelpers.ps1 lines 92-106), which parses only ../scripts/feature.ps1 and throws 'function not found: Normalize-ScopePath'. File 4 omits updating Describe 'path rules (unit)', so the Phase P1 gate (Invoke-Pester skills/feature/tests) fails immediately.

**Recommendation:** In File 4 (skills/feature/tests/feature.Tests.ps1), update Describe 'path rules (unit)' to import WorkGuard.psm1 for Normalize-ScopePath, Convert-ScopeGlobToRegex, and Test-PathInScope, while keeping Get-FeatureFunctionScript only for Get-OverlapKey and Test-OverlapKeysOverlap.

### [Blocker] docs/designs/light-cycle.md (lines 457-458, 494, 518); skills/feature/tests/feature.Tests.ps1 (lines 3673-3675); skills/feature/scripts/feature.ps1 (lines 3164-3173)

File 2 (line 494) adds the light-cycle.ps1 permission rule to Get-DoctorPermissionRules only when light-cycle.ps1 exists beside feature, yet the Phase P1 gate (line 457) requires 'feature.ps1 doctor prints the three permission rules' before File 5 (light-cycle.ps1) is created in Phase P2. Additionally, It 'reports prerequisites' -Tag 'Slow' in skills/feature/tests/feature.Tests.ps1 (line 3673) asserts '@($r.Json.permissionRules).Count | Should -Be 2', which breaks in Phase P2 once light-cycle.ps1 exists; File 4 does not mention updating that assertion.

**Recommendation:** Move the 'doctor prints the three permission rules' gate check to Phase P2 (after File 5 is created), and update File 4 (feature.Tests.ps1 line 3673) so the permissionRules count assertion accounts for light-cycle.ps1 when present (or update it in P2).

### [Blocker] docs/designs/light-cycle.md (lines 225, 227-228, 236-242); skills/delegate/scripts/delegate.ps1 (lines 175-180, 973-977, 1172-1174, 1404-1447, 1488-1525)

Lines 236-242 state that a failed launch (ok: false) is stored by record with its error and counts toward the run cap, while listing unconditional record checks (summary.taskId matches next expected id, .xagent/runs/<taskId>/ exists, newest runs.jsonl line matches summary.model and passes Test-ModelBlocked, and reviewFile exists for reviews). In skills/delegate/scripts/delegate.ps1, pre-launch Fail exits (lines 175-180, 973-977, 1042, 1062) emit {ok: false, error: '...'} with no taskId, no model, no .xagent/runs/<taskId>/ folder, no *.prompt.txt, and no runs.jsonl line; and post-launch ok: false review runs (e.g. timedOut: true or agy: no output, lines 1425-1447, 1482-1525) leave reviewFile as null. The plan does not specify which record checks are skipped when ok: false, whether pre-launch Fail summaries are passed to record, or how runs[] populates absent model/family/verdict/commit fields.

**Recommendation:** Specify exact record behavior for both pre-launch Fail summaries (no taskId/model/runs.jsonl) and post-launch ok: false summaries (reviewFile null, worker dirty/no commit), including which checks are bypassed and which runs[] fields are nullable or omitted.

### [Major] docs/designs/light-cycle.md (lines 202, 229, 251, 335, 529, 537-540); skills/delegate/scripts/delegate.ps1 (lines 698-788); skills/feature/tests/fixtures/fake-delegate.ps1 (lines 45-87); skills/feature/scripts/feature.ps1 (lines 2612-2623, 2743-2832)

delegate.ps1 -SandboxRun (and skills/feature/tests/fixtures/fake-delegate.ps1 reused by File 12) returns four non-passing shapes: (1) ok: false with error ('sandbox: no free slot ...' or 'sandbox: ...') and no status/exitCode/tail; (2) ok: true, status: 'environment-missing', exitCode: null, no tail; (3) ok: true, status: 'timeout', exitCode: null, tail: [...]; (4) ok: true, status: 'ran', exitCode != 0. light-cycle.md (lines 229, 251, 529) treats any non-pass as a stored failure transitioning to executing/stopped and blocking re-runs on the same tip, contradicting line 335 ('sandbox: no free slot is not a failure'), omitting exitCode nullability in cycle.schema.json, and leaving unspecified whether light-cycle.ps1 test reuses feature.ps1's New-TaskTestWrapper (lines 2612-2623) for UTF-8 and $LASTEXITCODE handling.

**Recommendation:** Specify that setup errors (ok: false, slot-busy, environment-missing) return non-zero without recording a test result or changing phase (matching feature.ps1's ConvertFrom-DelegateSandboxResult), allow exitCode: null for timeout in cycle.schema.json, and state whether New-TaskTestWrapper moves to WorkGuard.psm1 or is reused.

### [Major] docs/designs/light-cycle.md (lines 322-325, 491); skills/feature/scripts/feature.ps1 (lines 1018-1059)

Lines 322-325 require feature.ps1 new to check Get-OpenCycles under .xagent/work.lock. In skills/feature/scripts/feature.ps1 (lines 1022-1031), Test-TreeClean and Get-InProgressFeatures currently run before Enter-FeatureLock (line 1031). File 2 (line 491) says 'take Enter-WorkLock on .xagent/work.lock before Enter-FeatureLock. After the in-progress check, throw ... when Get-OpenCycles is not empty.' Taking .xagent/work.lock at line 1031 while leaving the in-progress and open-cycle checks at line 1025 leaves both checks outside the repo lock and preserves the race window.

**Recommendation:** In File 2 (feature.ps1), explicitly state that Invoke-NewFeature acquires Enter-WorkLock on .xagent/work.lock before Test-TreeClean, Get-InProgressFeatures, and Get-OpenCycles, and releases it in a finally block.

### [Major] docs/designs/light-cycle.md (lines 457-459, 462-699, 702-706); scripts/test.ps1 (lines 23-26, 38); skills/delegate/SKILL.md (line 223); README.md (line 117)

Phase gates (lines 457-459) and the Verification Plan (lines 702-706) specify running bare Invoke-Pester commands through delegate.ps1 -SandboxRun. However, skills/delegate/SKILL.md (line 223) and README.md (line 117) document that Pester's HKCU test registry fails inside the AppContainer sandbox unless TestRegistry.Enabled = $false is set (as scripts/test.ps1 line 38 does). Additionally, scripts/test.ps1 (lines 23-26) hardcodes skills/feature/tests and skills/delegate/tests and is omitted from Target Files (1-19), so the repo's default test runner will silently skip skills/light-cycle/tests.

**Recommendation:** Add scripts/test.ps1 to Target Files to include skills/light-cycle/tests in $candidates, and use scripts/test.ps1 -Path <dir> (or New-PesterConfiguration with TestRegistry.Enabled = $false) in the Phase gates and Verification Plan.

### [Major] docs/designs/light-cycle.md (lines 133, 559, 566-573); skills/delegate/scripts/delegate.ps1 (lines 831-841)

CUJ 1 (line 133) states that after a clean merge 'every run is cleaned up', but File 7 (SKILL.md, line 567) only runs 'delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w' after merge and only specifies review cleanup ('-Cleanup -Profile review -TaskId <id>') under Stops (line 571). In delegate.ps1 (lines 831-840), -Cleanup -TaskId lc-<name>-w only removes lc-<name>-w and lc-<name>-w-<label>; it never removes detached review worktrees lc-<name>-c1-*, lc-<name>-c2-*, or lc-<name>-d1-*, leaking them on every clean cycle.

**Recommendation:** In File 7 (skills/light-cycle/SKILL.md), add 'delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>' either immediately after each review's record (matching stages/build.md, stages/signoff.md, and brainstorm/SKILL.md) or for all review ids after merge.

### [Major] docs/designs/light-cycle.md (lines 91-95, 113, 116, 658-660); skills/delegate/review.schema.json (lines 1-21); skills/delegate/scripts/delegate.ps1 (lines 1195-1203, 1435-1446)

Diff review uses -Persona codebase_details (role judge-c), whose primary candidate in models.json is agy/gemini-4-neon-medium. delegate.ps1 (lines 1197-1201) always passes --json-schema .xagent/review.schema.json to agy, restricting output to {paraphrase, findings[], verdict}, which delegate.ps1 (lines 1435-1446) renders as ## Paraphrase, ## Verdict, and ### [<severity>] <scope>\n\n<description>. File 14 (lines 658-660) does not tell a JSON-constrained reviewer where to put D8's item-by-item table (especially when verdict is ready and findings is empty) or where to place REALLY-A-FEATURE: <criterion> — "<quote>" so it appears at column 0 of a line for D5 parsing.

**Recommendation:** In File 14 (light-checklist-standard.md and light-diff-standard.md), specify that JSON-schema reviewers must put the D8 item-by-item table in the paraphrase field (so it appears even on verdict: ready) and put REALLY-A-FEATURE: <criterion> — "<quote>" as the first line of a Blocker finding's description field.

### [Major] docs/designs/light-cycle.md (lines 196-202, 227-229, 254, 526-545); skills/delegate/scripts/delegate.ps1 (lines 658, 796, 1101-1108); skills/feature/scripts/feature.ps1 (lines 2598-2610, 3087-3092)

Several cycle.json and worker-check details are left to the implementer: (1) record -Step worker, test, and status all need the worker worktree path, but cycle.json (lines 197-202) has no workerWorktree field and File 5 does not state whether light-cycle.ps1 stores summary.worktree or derives <repoParent>/<repoName>.xagent/lc-<name>-w; (2) nested properties in cycle.json (counters, approved, stop, runs[], tests[]) lack exact JSON property names and nullability rules (including which commit is recorded for worker runs, since delegate.ps1 keeps summary.baseSha pinned to the initial commit across -Resume fix-up rounds at lines 1101-1108); (3) line 227 checks only 'uncommitted tracked changes' in the worker worktree, whereas feature.ps1 (lines 2598-2610, 3087-3092) uses Test-MergeBlockingPorcelainLine to also catch uncommitted untracked non-cache files.

**Recommendation:** Specify exact cycle.json property names and nullability (including workerWorktree and worker runs[].commit = worktree HEAD), and state whether record -Step worker uses Test-MergeBlockingPorcelainLine (moved to WorkGuard.psm1) or Test-TreeClean.

### [Nit] docs/designs/light-cycle.md (line 606); skills/delegate/SKILL.md (line 98)

Line 606 cites '(see skills/delegate/SKILL.md, D13)' for filtered test commands. skills/delegate/SKILL.md (line 98) documents filtered test commands, but contains no 'D13' label (D13 is a dogfooding row in docs/test-plan.md).

**Recommendation:** Change the reference to '(see skills/delegate/SKILL.md, The loop step 2)' or cite docs/test-plan.md D13 accurately.

### [Nit] docs/designs/light-cycle.md (line 673); skills/brainstorm/SKILL.md (line 33)

File 15 (line 673) adds a Key Decisions line ('light cycle or feature, naming the criterion that applies') in brainstorm/SKILL.md Step 4, but does not specify that it must be written before Step 4 copies and commits docs/briefs/<name>.md on main (skills/brainstorm/SKILL.md line 33).

**Recommendation:** Clarify in File 15 that the Key Decisions line is added to concepts_brief.md before Step 4 copies and commits docs/briefs/<name>.md.

