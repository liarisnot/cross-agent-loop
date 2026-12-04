# Goldfish Review Report: design round 1

**Target:** `docs/designs/model-roles.md` (lines 1–314; feature spec 1–244, implementation plan 245–314), at commit `beb3330`.

**Mode:** consolidated, all rubrics (author's choice, 2026-12-02).

## Reviewer status

| Run | Lens | Model | Range | Status |
| --- | --- | --- | --- | --- |
| `model-roles-d1-zo-p5` | zoom out (initial) | grok-4.7-medium | full | completed |
| `model-roles-d1-ic-p5` | inventive catalyst | glm-5.2-high | full | completed |
| `model-roles-d1-cm-p6` | comprehension | composer-2.5 | full, no context | completed |
| `model-roles-d1-dc-p7` | design critic | glm-5.2-high | 1–244 | completed |
| `model-roles-d1-st-p7` | structural | grok-4.7-medium | 1–244 | completed |
| `model-roles-d1-sy-p7` | style | glm-5.2-high | 1–244 | completed |
| `model-roles-d1-zo-p8` | zoom out (intermediate) | grok-4.7-medium | full | completed |
| `model-roles-d1-ir-p9` | implementation readiness | deepseek-v41-flash-1017-medium | 245–314 | completed |
| `model-roles-d1-cd-p9` | codebase details | grok-4.7-medium | 245–314 | completed |
| `model-roles-d1-sy-p9` | style | glm-5.2-high | 245–314 | completed |

Raw reports: `docs/features/model-roles/reviews/raw/<run>.md`. Every finding in them appears below, merged where several lenses raised the same point. Severity is the highest any lens gave.

**Lead verification of disputed facts** (checked in the code before triage): `Get-ReviewRunModel` does not exist; the lens switch is `Get-StatusPersonaModel` (`feature.ps1:391`), and two more readers parse `models.json` directly (`Get-DelegateModelsMap:1800`, `Get-DoctorRequiredModelNames:3179`). `delegate.ps1` has no usage-limit matcher (the rule is lead-facing prose). `-Seat` is `[ValidatePattern('^[a-z0-9]+$')]` (`delegate.ps1:92`). All three reviewers were right.

Suggestion key: **FIX** = valid, edit proposed; **ESC** = needs the author's decision; **CONTEST** = reviewer wrong, evidence cited; **DECLINE** = nit, recorded, not fixed.

---

## Blockers

### B1. Version-2 `profiles` breaks every run: no home for `readOnly`, keys do not match `-Profile` — FIX
*   **Lenses:** zo-p8 (Blocker), ir-p9 #1, cd-p9, zo-p5 #2.
*   **Scope:** D1 JSON, D2.
*   **Problem:** `delegate.ps1` reads `$cfg.profiles.$Profile.readOnly` to pick worktree kind, mode and schema. The sample's `profiles` is `{"worker":"worker","code-hard":"worker-hard"}`: no `code`, string values, no `readOnly`. Strict mode throws on every run, and the read-only boundary for review and council is lost.
*   **Edit:** D1 keeps `profiles` as the four run kinds with behaviour only: `"profiles": {"code": {"readOnly": false, "role": "worker"}, "code-hard": {"readOnly": false, "role": "worker-hard"}, "review": {"readOnly": true}, "council": {"readOnly": true}}`. D2 states one resolution order: explicit `-Role`; else `profiles.<p>.role`; else for `review` `lenses[<persona>]`; else for `council` the `-Seat` role. `Get-DefaultRole` reads that, nothing else.

### B2. Build step 1 ships a `models.json` every existing reader misparses — FIX
*   **Lenses:** ir-p9 #4, cd-p9.
*   **Scope:** Order and seams.
*   **Problem:** "No behaviour change yet: nothing calls it" is false: `delegate.ps1`, `Get-StatusPersonaModel`, `Get-DelegateModelsMap`, `Get-DoctorRequiredModelNames` and both test suites read the live file.
*   **Edit:** Step 1: `Roles.psm1` and its tests against a v2 fixture the test writes; the live file stays v1. Step 2: v2 `models.json` lands together with every reader switched to `Roles.psm1` (the three `feature.ps1` functions replaced, named) and the test fixtures, in one task. No step leaves a reader of the old shape.

### B3. `-Seat council-a` is rejected by the validator and escapes `-Cleanup` — FIX
*   **Lenses:** ir-p9 #2, cd-p9.
*   **Scope:** D1 role names, D2 `-Seat`.
*   **Problem:** `-Seat` allows `^[a-z0-9]+$`; cleanup matches `^<TaskId>-[a-z0-9]+$` and relies on the label having no hyphen. Also the worktree label falls back to `-Agent`, which stage commands will stop passing, so `agy` runs get labelled `cursor`.
*   **Edit:** `-Seat` stays a short label matching `^[a-z0-9]+$` (`a`, `b`, `c`), and `models.json` maps it: `"council": {"a": "council-a", "b": "council-b", "c": "council-c"}`. The cleanup pattern is unchanged. Worktree and log label: `-Seat` when given, else the resolved candidate's agent (`cursor` or `agy`).

### B4. The `agy` sandbox path is attached to the wrong functions; Cursor runtime, patch and login would still run — FIX
*   **Lenses:** cd-p9 (Blocker), ir-p9 #9, zo-p5 #5.
*   **Scope:** D3 Launch, `Sandbox.psm1` bullet.
*   **Problem:** The runtime copy and `Set-SandboxJsPatch` happen in `Get-SandboxRuntime`, called by `delegate.ps1` whenever `$sandboxed` (`$Agent -eq 'cursor' -and -not $NoSandbox`). `Get-SandboxGrantList` always grants the Cursor runtime; `New-SandboxRun` always copies Cursor's `cli-config.json`, `auth.json` and `.gitconfig`; `Test-SandboxSupport` requires a Cursor install; `Stop-SandboxRun` does not know the agent.
*   **Edit:** Name each change: `$sandboxed` true for both agents unless `-NoSandbox`; `Get-SandboxRuntime` called only for Cursor; `Get-SandboxGrantList -Agent agy -AgentRoot <agy bin>` grants RX on that folder (plus ancestor `RA` rows as for read-list entries) and no runtime rows; `New-SandboxRun -Agent` skips the Cursor login copies for `agy` (keeps `.gitconfig`) and copies only the `agy` token; the `agy` folder goes on `PATH` through `-PathSuffix`; the run object records `agent`, which `Stop-SandboxRun` reads; `Test-SandboxSupport -SkipCursor` when no Cursor candidate is involved.

### B5. The quota pre-check uses a second identity (the host keyring login) — FIX
*   **Lenses:** zo-p8 #2, cd-p9 (Blocker), ir-p9 #8.
*   **Scope:** D5, `AgyUsage.psm1`, D6.
*   **Problem:** P5 showed host `agy` authenticates from the Windows credential store. On a machine whose only Gemini login is the sandbox login folder, host `agy usage` fails and every `agy` candidate is skipped forever.
*   **Edit:** `agy usage` and `agy models` run with `USERPROFILE`, `HOME`, `APPDATA`, `LOCALAPPDATA` pointed at the login folder, as `-AgyLogin` does, on the host (no container needed: the login file is readable there). One login for everything. `doctor` gets a row that runs `agy usage` that way.

### B6. The Cursor usage-limit fallback needs a matcher that does not exist — FIX
*   **Lenses:** zo-p5 #1, ir-p9 #6, cd-p9 (Blocker).
*   **Scope:** D5 "Cursor", implementation bullet, test list.
*   **Problem:** No Cursor usage-limit message has ever been seen (`feature-skill.md`, "Models and usage pools"); a guessed string can misfire into the other pool. The script also has no retry, so "the existing retry rules apply" is undefined at script level.
*   **Edit:** Cursor keeps today's behaviour: a usage-limit message is the lead's problem stop. Automatic next-candidate happens only on signals the script decides before launch (agent disabled, blocked model, model not offered, `agy` not signed in, quota floor, `agy` busy) and on an `agy` run that failed while `agy usage` now reports a window at the floor. Candidate-loop rule, one sentence in D2: "candidate N+1 runs only when candidate N was skipped before launch or classified as an `agy` quota stop; any other failure ends the run with `ok: false` and the lead's existing retry rules apply." `fallbacks` records each skip with its reason.

### B7. `-AgyLogin` cannot deliver the code: container stdin is `NUL` — FIX
*   **Lenses:** ir-p9 #5.
*   **Scope:** D3 `-AgyLogin`, CUJ 2.
*   **Problem:** `XagentSandbox.Start` opens stdin on `\\.\NUL` (`SandboxNative.cs:269`). P6 worked only because a helper script inside the container fed the code. The URL is in redirected output files, not `delegate.ps1`'s stdout. A host path for the code file is meaningless inside the container.
*   **Edit:** Specify P6's mechanism: `Invoke-SandboxAgyLogin` (new, `Sandbox.psm1`) writes a helper `.ps1` into the login run's home, starts it in a slot container; the helper starts `agy acp --login` with redirected stdin, writes the URL to `<login folder>\login-url.txt`, polls `<login folder>\login-code.txt`, writes the code to `agy`'s stdin, and exits with `agy`'s exit code. The host polls the URL file and prints `{"status":"waiting","url":...,"codeFile":"<host path of login-code.txt>"}`; on exit it deletes both files and prints `signed-in` or `failed`. Timeout 10 minutes, then the process tree is stopped and `failed` is printed. It holds one slot and the `xagent.agy` mutex for its lifetime.

### B8. `--json-schema` and the task file name host paths the container cannot read — FIX
*   **Lenses:** ir-p9 #3, cd-p9.
*   **Scope:** D3 Prompts.
*   **Problem:** The schema lives in the skill folder of the main checkout, which is not granted.
*   **Edit:** The schema is copied into `<worktree>\.xagent\` beside the task file; both are passed relative to the working directory (`X:\`, the slot root), and the `-p` text is the same prompt template as Cursor's, naming `.xagent/<task file>` relatively. `--workspace` is not used.

### B9. No Risks & Mitigations section — FIX
*   **Lenses:** st-p7 (Blocker), dc-p7 N4 and B1.
*   **Edit:** Add `## Risks and Mitigations` before the implementation plan: a table with terms reading (consequence: suspension of Antigravity access, not the Google account; mitigation: the D-B reading is recorded, T0 is rechecked monthly with the EGM check, and the fallback is one sign-in per task), quota exhaustion, token refresh in the container (Q5), resume across slots (Q6), `agy usage` format change, a sandboxed `agy` needing paths we did not grant, and review diversity lost to fallback (see M4).

### B10. The plan names a function that does not exist and misses two readers — FIX
*   **Lenses:** zo-p5 #8, cd-p9 (Blocker), zo-p8, cm-p6.
*   **Edit:** Replace `Get-ReviewRunModel` with `Get-StatusPersonaModel` everywhere (The Problem, D6, file list) and name `Get-DelegateModelsMap` and `Get-DoctorRequiredModelNames` as replaced by `Roles.psm1` calls. (The name came from `docs/HANDOFF.md`, which is wrong too; fix it there.)

### B11. `stages/status.md` has no review-run list to extend — FIX
*   **Lenses:** cd-p9 (Blocker), ir-p9 #12.
*   **Edit:** Drop `status.md` from the file list. `status.reviewRuns.role` is for the stage files, not the status report.

### B12. The D-B terms reading is load-bearing and should not be "decided" — CONTEST, with B9's edit
*   **Lens:** dc-p7 B1.
*   **Evidence:** D-B records that the author made this decision on 2026-12-02 after the options were laid out with the terms text, which is what the reviewer asks for. What was missing is the consequence in writing; B9 adds it (suspension of Antigravity access with an appeal path, no effect on the Google account, per section 6).

---

## Majors

### M1. Gemini becomes the default on two lenses and a council seat before the trial — ESC
*   **Lenses:** zo-p5 #3, dc-p7 M1; related: zo-p8 #6, cm-p6 #10, cd-p9 (the temporary `worker-gemini` role).
*   **Problem:** G5 says a trial decides where Gemini goes; D1 and D8 place it first. The `worker-gemini` role is a second mechanism for what `-Agent agy -Model ...` already does.
*   **Options:** (a) keep Gemini as candidate 1 for `design_critic`, `codebase_details` and the third council seat from day one, and call that the lens trial (the quota cost is a few lenses a feature); (b) ship with all lenses on Cursor and Gemini as a fallback-only candidate, run the trial by manual override, and move lenses after the author decides. Either way `worker-gemini` is dropped and the worker trial uses `-Agent agy -Model gemini-4-neon-medium`.

### M2. Copying the token back to the login folder is untested and unnecessary for now — FIX
*   **Lenses:** zo-p5 #4, zo-p8 #3; ic-p5 F3 proposes a host-side token keeper instead.
*   **Problem:** A newer run copy is promoted to the only login on no evidence that a refresh happens or must be kept. Google desktop OAuth refresh tokens are normally long-lived and not rotated on use, so each run can refresh its own access token from the master copy's refresh token.
*   **Edit:** No copy-back. Each run gets a copy; the run's copy is deleted in `Stop-SandboxRun` like `auth.json`. V2 checks that a run more than an hour after login still works with the master file unchanged. If V2 shows the refresh token rotates, copy-back is added then, as a decision. The token keeper (ic-p5 F3) is declined: a background credential process is more surface than the problem warrants.

### M3. The one-run mutex: ownership, waiting, abandoned mutex, and its effect on the trial — FIX (scope kept)
*   **Lenses:** ir-p9 #13, dc-p7 M2, ic-p5 F1 (argues for a narrower lock), zo-p5 #6, dc-p7 N2, cd-p9 (`maxLive`).
*   **Contest of ic-p5 F1:** one `agy` run at a time is the author's decision D-C (2026-12-02), made for quota predictability; it stays.
*   **Edit:** `delegate.ps1` opens `xagent.agy` after the pre-checks and holds it until its `finally`; `Stop-SandboxRun` does not take it (no copy-back, M2). An abandoned mutex counts as acquired and adds a `sandboxNotes` line. A worker waiting for it writes `waitingForAgySec` to the summary. Drop `maxLive` and `agents.cursor.enabled`; the limit is fixed at one. D8's trial runs the Gemini worker tasks and the Gemini lenses at different times so the lenses are not measured on GLM.

### M4. Fallback quietly returns review to two vendors — FIX
*   **Lens:** ic-p5 F2.
*   **Edit:** The review synthesis's Reviewer Status table lists the model each lens actually ran on and any fallback reason (it does today in this report), and the design-review stage says to tell the user when a lens meant for a third family fell back. No windowed `doctor` report (more machinery than the signal needs).

### M5. `agy usage` parsing: fail closed, quote the format, retry once — FIX
*   **Lenses:** dc-p7 M3, ir-p9 #10, cd-p9, ic-p5 F4, dc-p7 N6.
*   **Edit:** Paste P4's exact output into the design as the fixture. Grammar: tab-separated lines; a line counts only if field 1 is `Gemini Models`, field 2 is `Weekly Limit Remaining` or `Five Hour Limit Remaining`, field 3 matches `^\d{1,3}%$` and field 4 parses as an ISO time. Both lines must be present, or the result is `unknown`. `unknown` retries once after 5 seconds, then skips the candidate with `quota: unknown (<reason>)`. Record shape: `{fiveHourPercent:int, weeklyPercent:int, fiveHourReset:datetime, weeklyReset:datetime}`. `Test-AgyQuotaFloor -Usage -FloorPercent`. Reason strings `quota: five-hour <n>%`, `quota: weekly <n>%`. No cache: one `delegate.ps1` call runs at most two `agy usage` calls.

### M6. A write-capable `agy` inside the container is unprobed — ESC
*   **Lens:** dc-p7 M4.
*   **Problem:** P5 and P6 ran plan-mode reads. Whether `agy` with `--dangerously-skip-permissions` inside the container can write in its worktree and is denied outside, and whether it needs any path besides `bin`, is unknown.
*   **Proposal:** probe P7 before the lock: one more sign-in inside a throwaway container (as P6), then the P3 matrix inside it. Combine with M7.

### M7. Resume across slots (Q6) has no designed fallback — ESC (with M6)
*   **Lens:** dc-p7 M5.
*   **Proposal:** probe P8 in the same session as P7: run in slot X, `--conversation <id>` in slot Y. If it fails, D3 says: `agy` review rounds start a fresh session (no `-Resume`), the stage files say so, and workers resume only on the same slot or start fresh.

### M8. The 5 % quota floor is not calibrated — FIX
*   **Lens:** dc-p7 M6.
*   **Edit:** Keep a percentage (the only number `agy usage` gives) and state the calibration: P1–P6 measured about 16–18k tokens per short run and 1 % of a 5-hour window for five runs, so 1 % is on the order of 100k tokens; a worker task (1–3M) needs about 10–30 %. Floors: `fiveHourFloorPercent: 5` for read-only roles, `workerFiveHourFloorPercent: 30` for worker roles, `weeklyFloorPercent: 5`. Recheck after the D8 trial.

### M9. The candidate loop after a launch is undefined — FIX (resolved by B6)
*   **Lens:** cd-p9.
*   **Edit:** With B6, a fallback after launch happens only for an `agy` quota stop. The fallback reuses the same worktree, keeps a worker's partial edits (the lead reviews the diff anyway), does not pass `-Resume`, and releases the first candidate's container before starting the next.

### M10. `Roles.psm1` has no contract — FIX
*   **Lens:** ir-p9 #7.
*   **Edit:** Signatures and returns: `Resolve-RoleCandidates -Config -Role -From` returns `[ordered]@{agent; model; index}` objects; unknown role, `-From` below 1 or above the count, and empty role throw `models.json: <message>`. `Get-DefaultRole -Config -Profile -Persona -Seat` per B1's order; `council` without `-Seat` and `review` with an unknown persona throw. Refusals: `-Role` with `-Agent` or `-Model`. Each in the test list.

### M11. `doctor` output mapping, and the stray `-SandboxCheck` — FIX
*   **Lenses:** ir-p9 #8, cd-p9.
*   **Edit:** One `checks[]` row per role: `name: "role <name>"`, `required: true`, `ok: true` when at least one candidate passes, `detail` lists each failing candidate and why. `ready` stays "every required check ok". The old single `models` row is replaced by these. Plus one row `agy login` (required only when an enabled role has an `agy` candidate). Remove "(and `delegate.ps1 -SandboxCheck`)". Tests that count exactly 10 checks are updated.

### M12. Files and commands the plan misses — FIX
*   **Lenses:** zo-p8 #4, ir-p9 #11, cd-p9 (two).
*   **Edit:** Add to the file list: `skills/feature/stages/plan.md` (its lens command), the launch line in `design-review.md` (not only its ladder), `skills/feature/schemas/schedule.schema.json` and `status.schema.json`, `skills/feature/tests/fixtures/samples/schedule.json`. Decision: `schedule` and `status.reviewRuns` keep `model` as a display field (candidate 1) and add `role`; stage commands pass `-Persona` and the role, never `-Model`. README: the introduction and the T0 status line too. HANDOFF: lines 6 and 13–14 and the "How to run a review lens" command.

### M13. Test fixtures: no `models.json` writer exists — FIX
*   **Lens:** ir-p9 #12.
*   **Edit:** New helper `New-ModelsFixture` in `TestHelpers.ps1` writing a v2 file; `delegate.ps1` and `feature.ps1` read `XAGENT_MODELS_PATH` when set (test-only, like `XAGENT_DELEGATE_SCRIPT`); the three assertions reading `seats.judgement[0]` move to the fixture.

### M14. Parameter sets and loose ends — FIX
*   **Lenses:** ir-p9 #15, cd-p9.
*   **Edit:** `-AgyLogin` and `-AgyLogout` are their own parameter sets with no `-Repo`; the login container uses a scratch folder under the login folder as its worktree stand-in. `-Agent agy -NoSandbox` stays allowed as a manual debug path, refused when `-Role` is used. The pre-check includes "model offered" from a list read once per call.

### M15. The fake `agy` is a `.cmd`; the launch starts `agy.exe` — FIX
*   **Lenses:** ir-p9 #14, cd-p9.
*   **Edit:** `fake-cursor` is an `index.js` run by the real `node.exe`, so there is no exe to copy. The fake `agy` is a small C# stub compiled by the test setup (`Add-Type -OutputAssembly agy.exe`) that runs `pwsh -NoProfile -File fake-agy.ps1` with its arguments and passes the exit code through. `XAGENT_AGY_ROOT` is read by the launch path and `AgyUsage.psm1`.

### M16. Terms a fresh reader cannot resolve — FIX
*   **Lens:** cm-p6 #1–8, #12.
*   **Edit:** A short "Terms" list after the Overview: lead, goldfish lens, readiness preflight, council seat, slot (two sandbox drive letters, X and Y), `runs.jsonl` (per-run usage log in `%LOCALAPPDATA%\xagent\`), T0 (the Antigravity policy entry in `docs/test-plan.md`), run kind (`-Profile`: write access, mode, schema). Fix the dangling "Answers Q2" by restoring the resolved Q1, Q2 and Q4 under Decided with their answers.

### M17. File-action labels — DECLINE
*   **Lens:** cd-p9. "(rewrite)/(modify)/(new)" carry the same information as Create/Modify/Delete; the standard's wording is not a format rule.

### M18. Style majors — FIX
*   **Lenses:** sy-p7 B1, M1; sy-p9 #1, #2.
*   **Edit:** The Problem: `agy` keeps its login in the Windows credential store (P5), not `oauth_creds.json`. Council: "three seats instead of two (the lead is separate): Grok, GLM and Gemini". Step 2: "Old `-Model` paths keep working, covered by the unchanged `DelegateLaunch.Tests.ps1` cases." `status.md` is dropped (B11).

---

## Nits

*   **N1. `gpt` in the block list** (zo-p5 #7, zo-p8 #5, dc-p7 N1) — ESC: block lists per agent (`agents.agy.blockedModelPatterns: ["claude","gpt"]`, Cursor keeps `["claude","^auto$"]`), or drop `gpt`.
*   **N2. `-From 2` may stay in one family** (dc-p7 N3) — FIX: `doctor` warns when a lens role's candidates 1 and 2 are the same vendor family (by id prefix).
*   **N3. No success bar for the trial** (dc-p7 N5) — FIX: a coarse bar in D8 (within 1.5× Composer's time and tokens on a comparable task, no more lead fixes).
*   **N4. Duplicate "Overview" heading; alternatives not headings** (st-p7 #3, #4) — FIX the first (rename to "Architecture"); DECLINE the second.
*   **N5. Q numbering** (st-p7 #2) — FIX with M16.
*   **N6. Style nits** (sy-p7 N1–N6, sy-p9 #3–#5) — FIX N1, N4, N5, sy-p9 #3, #4; DECLINE sy-p7 N2, N3, N6 and sy-p9 #5 (wording preferences).
*   **N7. `doctor` warn wording** (cm-p6 #9) — resolved by M11.
*   **N8. `oauth_creds.json` vs `antigravity-oauth-token`** (cm-p6 #11) — resolved by M18.
