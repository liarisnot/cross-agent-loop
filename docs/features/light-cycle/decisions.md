# Decisions: light-cycle

Append-only. One line per entry: `- <ISO time> [<kind>] <text>`. Written only by feature.ps1.

- 2026-12-08T22:08:49Z [stage] design -> design-review
- 2026-12-08T22:35:23Z [dismiss] structural+design_critic: Alternatives say Rejected by author without links — standard targets maintainers; egm-draft prescribes Rejected by author; brief will be linked
- 2026-12-08T22:35:24Z [dismiss] structural: heading titles differ from standard labels — they follow the egm-draft template
- 2026-12-08T22:35:24Z [dismiss] inventive_catalyst Major 3: resume depends on undocumented delegate internals — xagent/<id> branch, worktree and same-TaskId -Resume are documented in skills/delegate/SKILL.md lines 27 and 106
- 2026-12-08T22:35:25Z [dismiss] zoom_out p5: narrow guard paths to five files — author decided the wider list (D6) knowing the cost
- 2026-12-08T22:35:26Z [dismiss] design_critic: guard all personas and sibling SKILL.md files — only light-cycle reviewer standards and review.schema.json gate a cycle merge; those are added
- 2026-12-08T22:35:27Z [dismiss] inventive_catalyst nit 2: a public-surface config list — another config to keep in step; naming the criterion is enough
- 2026-12-08T23:32:36Z [decision] review design-1: compliance moves into the diff review item table, no compliance command (D8), author choice
- 2026-12-08T23:32:37Z [decision] review design-1: script counts lc run folders and reads models from runs.jsonl, lead still launches runs (D4), author choice
- 2026-12-08T23:32:37Z [decision] review design-1: model-run cap 12 incl retries; worst cycle within rounds stays 8 (author: 8 is already high)
- 2026-12-08T23:49:25Z [reaudit] d2: phase 9
- 2026-12-08T23:58:25Z [dismiss] style d2 nit 4: two 'about' hedges in the 2026-11-12 cost sentence — HANDOFF records them as approximations
- 2026-12-09T04:28:09Z [gate] design-locked: "lock the design"
- 2026-12-09T04:28:10Z [stage] design-review -> plan
- 2026-12-09T19:57:00Z [decision] review plan-3: declined by the user
- 2026-12-09T19:57:01Z [gate] plan-approved: "approve the plan and start building"
- 2026-12-09T19:57:01Z [decision] checkin: on-problems
- 2026-12-09T19:57:02Z [stage] plan -> build
- 2026-12-09T20:03:15Z [decision] workguard-move: preflight fixes in task context - Resolve-Repository exported (21 names), module prologue, order and no-shadow check, 'WorkGuard sandbox' Describe, -Cwd test, regions, full feature suite part of done
- 2026-12-09T20:44:52Z [fix-up] workguard-move: 1 files, 1 lines - Import-WorkGuard silences the unapproved-verb warning like feature.ps1's import
- 2026-12-09T20:53:49Z [decision] workguard-lock: preflight fixes in task context - export test update, silent output and disposed stream, today's delete-error policy, parent-folder and out-of-order release tests, stack push timing
- 2026-12-09T21:14:37Z [decision] workguard-lock: worker timed out at 1200 s with the work in the worktree (likely during tests); retry once without -Resume, -TimeoutSec 2400, original task passed with -TargetFile
- 2026-12-09T21:40:06Z [decision] workguard-helpers: preflight fixes in task context - stale 3095 line ref, unreadable covers any read/parse/shape failure, fixtures exercise name/branch and phase-less records, signatures pinned; whole-file acceptance kept (the file is the task's own tests, ~10 s)
- 2026-12-09T21:47:48Z [decision] feature-guard: preflight fixes in task context - release-on-failure test in process, busy test on the child-process path, mergeSha from the helper, replaced merge code deleted, repo lock path kept local
- 2026-12-09T21:59:23Z [decision] cycle-schemas: preflight fixes in task context - exact primary pattern (accepts 1-char names), per-field nullability only, case-sensitive per-line D5 assertions per fixture, shared $script:ExpectedVerdict, more negative cases; comprehension preflight skipped (readiness covered it)
- 2026-12-09T22:27:22Z [decision] cycle-state: preflight fixes in task context - feature fixture back on main, timestamp normalisation, Read-Cycle validates, guard entries apply only when they exist in the repo (D6), helper tests under the filter, stop refusals, start cleanup on failure, New-FakeRun pinned
- 2026-12-09T22:35:04Z [decision] cycle-record: preflight fixes in task context - stop object on every stop, refuse when fix/<name> is missing, no stray cycle folders, verdict tests call Get-ReviewVerdict, New-FakeRun -LogModel/-NoLogLine, approve state recipe, per-Describe counts reported
- 2026-12-09T23:18:12Z [decision] cycle-record: worker timed out at 2400 s with the work complete (lead ran the acceptance command on the worktree: 123 passed, 0 failed); lead reviewed the diff instead of a retry, which last time (workguard-lock) cost 20 min and changed nothing
- 2026-12-09T23:24:35Z [decision] cycle-test: preflight fixes in task context - printed status/exitCode are the stored ones, files.json rechecked at test time, failure JSON with proposal, delegate-not-found refusal, argument test (no -Feature, -TimeoutSec 900), name/missing/lock refusals, hang case out of scope
- 2026-12-09T23:24:46Z [decision] cycle-test: launched with -TimeoutSec 1800, not the plan's 1200 for code: its acceptance command runs the whole light-cycle test file (about 2.5 min per run), and two earlier tasks timed out on test time
- 2026-12-09T23:39:22Z [decision] cycle-merge: preflight fixes in task context - branch -d failure is ok true with a warning, merge tests hand-build cycle.json over a real fix branch, root-level primary folder is the repo root, -z numstat read via Process, in-check order, explicit It list incl. conflict and lock cases, no fourth-run case
- 2026-12-10T00:20:25Z [decision] cycle-merge review: test-file name rule had false positives (contests.py) and false negatives (UserTest.java); fix 1 sent to the worker - camel-case Test/Tests suffix is case-sensitive, a bare test.<ext> name is case-insensitive (as-built deviation from D7's all-case-insensitive wording)
- 2026-12-10T00:37:08Z [decision] light-standards: preflight fixes in task context - diff standard self-contained with the four names, size split mechanical/judgment, guard paths spelled out, egm-lite 2B mapping, no example line may start a line (parser would catch it), extra self-checks; personas/README.md is a lead hand edit
- 2026-12-10T00:44:30Z [decision] light-skill: preflight fixes in task context - files.json/checklist contract, result.json contract line, .xagent/<leaf> target paths, all seven command lines, round and fix-up file mechanics, cleanup after every review record, title from approve output, guard refusal offers a drop first, command-line assertions in Routing tests
- 2026-12-10T00:47:10Z [fix-up] light-skill: 1 files, 2 lines - worker.md: no pointer to this repo's delegate SKILL.md (cycles run in other repos too); the scope line names the test-file name patterns the merge accepts
- 2026-12-10T00:51:09Z [decision] skill-routing: preflight fixes in task context - prose assertions for every edit, exclusion test fails without a Do not fire on sentence, brainstorm route decided from the idea only and rewritten to the user's choice, accepted light-cycle offer mirrors the feature option, refusal order
