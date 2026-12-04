# Decisions: model-roles

Append-only. One line per entry: `- <ISO time> [<kind>] <text>`. Written only by feature.ps1.

- 2026-12-03T05:06:31Z [stage] design -> design-review
- 2026-12-03T20:32:19Z [decision] design review 1: Gemini candidate 1 from day one (first features' reviews are the trial); gpt block dropped; P7 showed agy shell blocked in container (CreateDesktop) so agy is read-only roles only, desktop investigation in a separate session; P8 resume across slots works; all FIX items applied
- 2026-12-03T20:34:04Z [decision] review design-2: declined by the user
- 2026-12-03T20:34:06Z [gate] design-locked: "we can lock the design now and move on"
- 2026-12-03T20:34:07Z [stage] design-review -> plan
- 2026-12-03T20:51:16Z [dismiss] comprehension: Profile column undefined — it is the task's -Profile (code/code-hard), stated in each generated task file; plan format shared by all features
- 2026-12-03T20:51:17Z [dismiss] comprehension: lead notes in plan summary may confuse workers — the summary is the lead's; task files carry only the brief
- 2026-12-03T21:11:14Z [gate] plan-approved: "approve the plan and build it"
- 2026-12-03T21:11:14Z [decision] checkin: on-problems
- 2026-12-03T21:11:15Z [stage] plan -> build
- 2026-12-03T21:16:08Z [fix-up] roles-module: 1 file, 1 line — parenthesize the two Test-RolesDictHasKey calls joined by -or
- 2026-12-03T21:16:08Z [fix-up] agy-usage: 1 file, about 10 lines — read agy output asynchronously before waiting, kill tree on timeout, guard short usage lines
- 2026-12-03T21:31:57Z [decision] models-v2: preflight (readiness 2 blockers, 7 majors) resolved in the task file: first cursor candidate until agy launch, -Agent agy refused, doctor rows/counts 20 and 21, XAGENT_CURSOR_ROOT for doctor, New-ModelsFixture contract
- 2026-12-03T21:36:15Z [decision] host run: phase 1, approved: yes run the tests on host and continue
- 2026-12-03T22:15:57Z [decision] role-loop: readiness preflight (1 blocker, 5 majors) resolved in the task file: -Model needs -Agent, refusal texts/placement, Fail extra fields, notes hoisted, launcher as run path, own Describe with fixture roles
- 2026-12-03T22:28:54Z [decision] host runs: standing approval for this build, approved: yes you can have my standing approve for this build to run tasks and tests on the host
- 2026-12-03T22:29:01Z [decision] host run: role-loop, approved: yes you can have my standing approve for this build to run tasks and tests on the host
- 2026-12-03T22:29:50Z [decision] host run: phase 2, approved: standing approval for this build
- 2026-12-03T22:33:28Z [decision] agy-launch: split into agy-launch and agy-quota-stop — seam: pre-launch checks, lock and launch vs the per-candidate relaunch after a quota stop (readiness finding 3, the largest structural change)
- 2026-12-03T22:34:02Z [decision] agy-launch: readiness preflight (2 blockers, 8 majors) resolved in the task file: check order, existing test update, manual path read-only only, mutex in a try/finally, ProcessStartInfo child env, fake agy contract, test strategy with an all-agy role
- 2026-12-03T23:26:00Z [decision] host run: agy-launch, approved: yes you can have my standing approve for this build to run tasks and tests on the host
- 2026-12-03T23:36:04Z [stop] agy-quota-stop: relaunching the next candidate inside one run after a post-launch quota stop needs a large restructure of delegate.ps1 (readiness: 3 blockers, 11 majors); proposing a simpler design (classify and fail, the retry falls back via the pre-check) for the author's decision
- 2026-12-04T06:53:44Z [resume] agy-quota-stop: author chose option (a): a post-launch quota stop ends the run (ok:false, quota stop error, fallback recorded); the lead's retry falls back via the pre-check; amend D5 via go back to the design
- 2026-12-04T06:53:45Z [stage] build -> design-review: author chose simpler post-launch quota stop (option a); amend D5
- 2026-12-04T06:58:56Z [decision] review design-3: declined by the user (one-line D5 amendment)
- 2026-12-04T06:58:57Z [gate] design-locked: "yes lock the design"
- 2026-12-04T06:58:58Z [stage] design-review -> plan
- 2026-12-04T08:15:19Z [decision] review plan-3: declined by the user
- 2026-12-04T08:15:20Z [gate] plan-approved: "yes plan aproved"
- 2026-12-04T08:15:20Z [decision] checkin: on-problems
- 2026-12-04T08:15:21Z [stage] plan -> build
- 2026-12-04T08:17:00Z [decision] agy-quota-stop: preflight (comprehension only; brief had plan-2 readiness) fits, 1 major fixed (two-candidate test role), nits pinned in task Decisions
- 2026-12-04T08:21:55Z [decision] host run: agy-quota-stop, approved: yes you can have my standing approve for this build to run tasks and tests on the host
- 2026-12-04T08:24:29Z [decision] host run: phase 3, approved: yes you can have my standing approve for this build to run tasks and tests on the host
- 2026-12-04T08:37:56Z [decision] agy-sandbox: split into agy-sbx-module, agy-sbx-launch — seam: Sandbox.psm1 -Agent agy functions are the interface delegate.ps1 calls; readiness preflight found 4 blockers and 9 majors, resolved in the two task files
- 2026-12-04T08:40:15Z [decision] agy-sbx-module: kept whole despite split verdict — the halves (signatures vs New-SandboxRun agy) are one interface proven together by the run lifecycle test; size only
