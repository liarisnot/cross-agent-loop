<!-- persona: design_critic | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

The document proposes a new 'light-cycle' skill and PowerShell script (light-cycle.ps1) plus a shared WorkGuard.psm1 module (extracted from feature.ps1) to execute small bug fixes and refactors through a single cross-family checklist review, one user approval, a sandboxed Cursor worker on a fix/<name> branch, a cross-family diff review, lead compliance check, sandboxed test run, and an evidence-checked --no-ff merge into main, with bounded caps and collision prevention against active features or other cycles.

## Verdict: not-ready

### [Blocker] docs/designs/light-cycle.md (lines 70, 83, 358, 381-384); skills/delegate/scripts/delegate.ps1 (lines 1012-1028, 1195-1200, 1431-1447); skills/delegate/review.schema.json

D5 and light-cycle.ps1 record require every goldfish reviewFile to end with a trailing line 'VERDICT: clean|findings|feature', treating missing/malformed lines as 'findings'. Under delegate.ps1 -Profile review (Mode review), agy (Gemini) runs with --json-schema review.schema.json ({findings, verdict: ready|ready-with-fixes|not-ready}), and delegate.ps1 rewrites reviewFile from structured_output into '## Verdict: ...' followed by '### [severity] ...' blocks. Consequently, no 'VERDICT: clean|findings|feature' line can ever appear at the end of an agy reviewFile, breaking clean and feature verdicts on agy. Furthermore, delegate.ps1 requires -Persona for -Profile review and appends the persona's default standard from personas/standards.json, but the design never specifies which -Persona (and thus which models.json role/family) checklist and diff reviews use.

**Recommendation:** Specify the exact -Persona (or -Role) for checklist review and diff review, verify its candidates cannot collide with the code worker family (composer), and either extend delegate.ps1 / review.schema.json for light-cycle verdicts (revising the Non-Goal on line 70) or map review.schema.json structured verdicts consistently across both Cursor and agy instead of parsing a trailing text line that delegate.ps1 overwrites.

### [Blocker] docs/designs/light-cycle.md (lines 81, 179, 359, 383-384); skills/delegate/scripts/delegate.ps1 (line 1110); skills/delegate/SKILL.md (lines 193, 221)

D3 and record -Step worker assume the worker commits onto xagent/lc-<name>-w and that record fast-forwards fix/<name> to xagent/lc-<name>-w before diff review and light-cycle.ps1 test (-Base fix/<name>). However, delegate.ps1 injects 'Do NOT git commit or git push' into every worker prompt, and the AppContainer sandbox blocks git add and git commit. When a worker finishes, all edits are uncommitted in the worktree and xagent/lc-<name>-w remains at baseSha, so fix/<name> never advances, diff review sees an empty diff, and test runs against unmodified main.

**Recommendation:** Add an explicit commit step (in light-cycle.ps1 record -Step worker or a dedicated subcommand operating on the worker worktree, excluding .xagent/ and .venv) that commits the worker's uncommitted changes onto xagent/lc-<name>-w before fast-forwarding fix/<name>, launching diff review, or running tests. Also verify no uncommitted tracked changes remain in the worktree before merge.

### [Blocker] docs/designs/light-cycle.md (lines 183-184, 362, 388); skills/delegate/scripts/delegate.ps1 (lines 842-870)

Line 362 specifies that light-cycle.ps1 merge deletes both fix/<name> and xagent/lc-<name>-w, which fails in git because xagent/lc-<name>-w is still checked out in the worker worktree (and delegate.ps1 -Cleanup cannot run before merge because line 863 refuses unmerged worker branches). On a stop, line 388 tells the lead to run delegate.ps1 -Cleanup for every lc-<name>-* id, which fails on the unmerged worker branch lc-<name>-w without -Discard, and review ids require -Profile review.

**Recommendation:** Remove xagent/lc-<name>-w deletion from light-cycle.ps1 merge and let post-merge delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w remove the worktree and merged branch (or invoke it from merge after the merge succeeds). On stop, specify -Cleanup -Profile review for review ids and -Cleanup -Discard for lc-<name>-w while preserving fix/<name>.

### [Blocker] docs/designs/light-cycle.md (missing Risks & Mitigations section; lines 75, 187-205, 233-237, 319, 479)

The document omits the mandatory Risks & Mitigations / Risks & Limits section required by the Feature Specification Standard. Concrete unmitigated risks include: (1) Enter-WorkLock copies Enter-FeatureLock's non-atomic Test-Path + WriteAllText race, cycle.json mutations in record/approve/test/compliance/stop take no lock, and feature.ps1 finish holds nested locks without ordering; (2) envelope.fixtures allows arbitrary globs (e.g. **/*), guard-path checks need case-insensitive/normalized matching on Windows, and guard paths omit skills/delegate/personas/, review.schema.json, and delegate/feature SKILL.md; (3) Verification Plan (line 479) requires running skills/delegate/tests via -SandboxRun, contradicting docs/HANDOFF.md line 71 and README.md line 118 which state delegate tests require host execution; (4) diff line caps (200/600) omit binary-file and rename handling.

**Recommendation:** Add a dedicated Risks & Mitigations section covering these failure modes and limits: use atomic lock creation, lock cycle.json mutations and define lock ordering, normalize/case-fold guard and scope paths on Windows, constrain envelope.fixtures globs, define binary/rename line-count rules, and reconcile Verification Plan with the known -SandboxRun limit for skills/delegate/tests.

### [Major] docs/designs/light-cycle.md (lines 156-186, 214, 354-360, 384)

State-machine and evidence-binding definitions have gaps and contradictions: (1) approve checks for a clean checklist review on the current hashes, but cycle.json runs[] and record do not store checklistHash/filesHash; (2) the command table omits phase transitions for checklist -> checklist-review -> awaiting-approval, executing -> diff-review, and diff-review -> executing on fix-up rounds; (3) line 356 says record requires ok: true while line 360 says it counts ok: false summaries against the cap; (4) SKILL.md line 384 does not pass -Base fix/<name> to diff review, so delegate.ps1 defaults baseSha to main; (5) test (line 181) does not specify whether -SandboxRun increments totalRuns or enforces the 10-run cap.

**Recommendation:** Record checklistHash and filesHash on checklist-review runs; add an explicit state-transition table covering all phases and fix-up loops; clarify exit code and persistence for ok: false summaries in record; require -Base fix/<name> for diff review; and specify whether light-cycle.ps1 test counts toward the 10-run cap.

### [Major] docs/designs/light-cycle.md (lines 361, 425); skills/feature/tests/fixtures/fake-delegate.ps1 (lines 1-14)

light-cycle.ps1 test invokes delegate.ps1 -SandboxRun -Repo <repo> -Base fix/<name> -Command <files.test> -TimeoutSec 900, and light-cycle.Tests.ps1 plans to reuse skills/feature/tests/fixtures/fake-delegate.ps1 via XAGENT_DELEGATE_SCRIPT. However, fake-delegate.ps1 has no -Base parameter and unconditionally calls [IO.Path]::GetFullPath($Worktree), causing immediate parameter/null errors.

**Recommendation:** Add skills/feature/tests/fixtures/fake-delegate.ps1 to Target Files to Modify to support -Base, or provide a dedicated fake-delegate fixture under skills/light-cycle/tests/fixtures/.

### [Major] docs/designs/light-cycle.md (lines 49, 179, 193, 430)

Line 179 says record refuses a diff review whose family equals the worker's family, contradicting G3 (line 49) and line 430 which expect a same-family diff review to be recorded and then refused by merge. Additionally, merge check 3 only checks against the last worker's family rather than all worker runs in the cycle.

**Recommendation:** Align lines 49, 179, and 430 on whether same-family is rejected at record (with a fixture-edited cycle.json test for merge defense-in-depth) or recorded and rejected at merge, and compare the diff reviewer's family against all worker families recorded in the cycle.

### [Major] docs/designs/light-cycle.md (lines 239-306)

All 11 Alternatives Considered (A-K) attribute rejection to 'Rejected by author...' with unlinked brainstorm/draft citations, violating the Feature Specification Standard's Alternatives Rule ('must state concrete technical or scope trade-offs and must not attribute a rejection to a maintainer without linking their issue, discussion, or PR').

**Recommendation:** Rewrite rejection rationales in Alternatives A-K to state concrete technical, cost, complexity, or scope trade-offs without unlinked author attributions.

### [Major] docs/designs/light-cycle.md (lines 79, 313-320, 351, 460); docs/HANDOFF.md (line 78)

Placing WorkGuard.psm1 inside skills/feature/scripts/ creates a hard sibling-directory runtime dependency from light-cycle to feature (in addition to delegate), compounding the packaging fragility noted in docs/HANDOFF.md line 78. Unlike feature.ps1 doctor, light-cycle defines no readiness check for missing sibling modules, sandbox letters, or ~/.claude/settings.json allow-rules for light-cycle.ps1.

**Recommendation:** Document the ~/.claude/settings.json allow-rule requirement in Installation/README, add a lightweight readiness check (or extend doctor / status), and record the sibling-path coupling as an explicit constraint to be resolved with plugin packaging.

### [Major] docs/designs/light-cycle.md (lines 227, 450-453); benchmarks/bench.py (lines 195-202)

Line 227 says bench.py usage 'counts the lc- prefix as its own group' (singular, like bs-), while line 453 says it groups as 'light-cycle: <name>' (per cycle). Because <name> may contain hyphens, extracting <name> from lc-<name>-c1/-w/-d1 requires stripping a suffix regex rather than splitting on hyphens, and no fallback is defined for non-matching lc- ids.

**Recommendation:** Reconcile lines 227 and 453 and specify the exact suffix-stripping regex and fallback group label for bench.py by_feature.

### [Nit] docs/designs/light-cycle.md (lines 75, 155, 197, 201)

Merge check 6 allows CHANGELOG.md in the envelope only when envelope.changelog is true, whereas merge check 7 requires CHANGELOG.md to have changed whenever the repo has one. If envelope.changelog is false and CHANGELOG.md is not in primary, checks 6 and 7 are mutually exclusive. Check 7 also does not verify placement under [Unreleased] as stated on line 75.

**Recommendation:** Clarify that check 7 applies when CHANGELOG.md exists and envelope.changelog is true (or refuse envelope.changelog: false at approve when CHANGELOG.md exists), and clarify whether [Unreleased] placement is verified by the lead/reviewer rather than the script.

### [Nit] docs/designs/light-cycle.md (lines 180, 382)

Line 180 defines light-cycle.ps1 approve as storing hashes/quote and transitioning to executing, while line 382 says 'run approve; it also builds the environment if one was proposed,' leaving unclear whether approve itself invokes delegate.ps1 -SandboxEnv -Apply and what happens to cycle.json if that build fails.

**Recommendation:** Clarify in line 382 that the lead runs light-cycle.ps1 approve and then separately runs delegate.ps1 -SandboxEnv -Repo <repo> -Base fix/<name> -Apply if proposed, stopping the cycle on build failure.

