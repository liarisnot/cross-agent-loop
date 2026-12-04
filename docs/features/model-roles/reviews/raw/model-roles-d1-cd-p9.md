<!-- persona: codebase_details | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a REVIEW of the implementation plan in `docs/designs/model-roles.md`. I'll read that section and the cited source files to check them against the code.The plan covers lines 245–314. Next I’ll check those claims against `models.json`, `delegate.ps1`, the sandbox module, and `feature.ps1`.## Review

The Detailed Implementation Plan (lines 245–314), read against `delegate.ps1`, `Sandbox.psm1`, `feature.ps1`, and the stage and schema files it has to change, is not executable as written. Several statements describe current code that is not there, and several steps leave the implementer to invent behavior the checkpoint rule forbids.

### Blocker

**Severity:** Blocker  
**Affected scope:** `skills/delegate/models.json` shape in D1 (plan line 251); `skills/delegate/scripts/delegate.ps1` lines 491–492 and 568–574  
**Discrepancy:** The published version-2 document sets `profiles` to `{ "worker": "worker", "code-hard": "worker-hard" }` (string values, keys `worker` and `code-hard`). `delegate.ps1` loads `$cfg.profiles.$Profile` with `-Profile` restricted to `code`, `code-hard`, `review`, and `council`, then reads `$prof.readOnly` to choose the worktree, the prompt, the schema, and `--mode`. Under `Set-StrictMode -Version Latest`, a missing `profiles.code` makes that property access throw, so every current run breaks. D2 still says `-Profile` means the run kind (`code` maps to role `worker`). The plan never says to keep `readOnly`, mode, and schema as a hardcoded switch on `-Profile`, and the `profiles` keys do not match `-Profile code`.

**Severity:** Blocker  
**Affected scope:** Order and seams, lines 309–313  
**Discrepancy:** Step 1 rewrites the live `models.json` to version 2 and says nothing calls `Roles.psm1` yet. `delegate.ps1` and `feature.ps1` (`Get-DelegateModelsMap` at line 1800, `Get-StatusPersonaModel` at line 391, `Get-DoctorRequiredModelNames` at line 3179) still read `profiles.<name>.model`, `profiles.*.readOnly`, `profiles.council.seats`, and `seats.*`. After step 1, delegate, `schedule`, and `doctor` fail. Step 2 then drops `model` from `schedule` while `skills/feature/stages/build.md` lines 18 and 27 still require `tasks[].model` and pass `-Model`, and those stage edits are step 5. Neither checkpoint leaves the tree runnable.

**Severity:** Blocker  
**Affected scope:** `-Seat` (plan line 257); `delegate.ps1` line 92 and lines 509–518  
**Discrepancy:** The plan says `-Seat` names a council role such as `council-a` and still names the read-only worktree. The parameter is `[ValidatePattern('^[a-z0-9]+$')]`, so `council-a` is rejected before the script body. Cleanup only removes detached worktrees matching `^<TaskId>-[a-z0-9]+$`, and the comment there states the label has no hyphen so a longer task id is not removed by mistake. A worktree named `<TaskId>-council-a` survives `-Cleanup`. The plan does not change the pattern or the matcher.

**Severity:** Blocker  
**Affected scope:** Plan line 280; `skills/feature/scripts/feature.ps1` lines 391–408 and 1800–1809  
**Discrepancy:** The plan says to replace `Get-ReviewRunModel`'s switch. That function does not exist. The lens switch is `Get-StatusPersonaModel` (line 391), which reads `seats.judgement[0]`, `seats.judgement[1]`, `seats.readiness`, and `profiles.review.model`. `schedule` uses a second reader, `Get-DelegateModelsMap` (line 1800), which keeps only `profiles.<name>.model`. Replacing the name in the plan leaves both call sites unstated.

**Severity:** Blocker  
**Affected scope:** Plan lines 263–264 and 259; `delegate.ps1` lines 603–616 and 793–821; `Sandbox.psm1` `Get-SandboxRuntime` (line 1037 calls `Set-SandboxJsPatch`), `New-SandboxRun` (line 1881), `Get-SandboxGrantList` (lines 1265–1312)  
**Discrepancy:** The plan puts "no runtime copy and no `Set-SandboxJsPatch`" on `New-SandboxRun -Agent agy`. `New-SandboxRun` does not copy a runtime or call `Set-SandboxJsPatch`. The copy and the patch run in `Get-SandboxRuntime`, which `delegate.ps1` calls whenever `$sandboxed` is true. `$sandboxed` is `$Agent -eq 'cursor' -and -not $NoSandbox` (line 604). The sandboxed branch then rewrites `--workspace` to the slot letter and starts `<runtimeLetter>:\<version>\node.exe` on `index.js` (lines 813–821). `Get-SandboxGrantList` requires `RuntimeRoot` and `RuntimeVersion` and always grants that Cursor runtime `(OI)(CI)RX`. An edit limited to the functions the plan names still patches Cursor on an `agy` run, grants the Cursor runtime, and launches `node.exe`.

**Severity:** Blocker  
**Affected scope:** D5 as adopted at plan line 258; `AgyUsage.psm1` (plan line 269); probe P5  
**Discrepancy:** The pre-check runs `agy usage` on the host. P5 records that this host login is `ChainedAuth: authenticated via keyring` in the Windows credential store. `-AgyLogin` stores a different file, `antigravity-oauth-token`, under `%LOCALAPPDATA%\xagent\agy-login\`, and the container cannot read the keyring. `Get-AgyUsage` is specified with only `XAGENT_AGY_ROOT` as an override. On a machine whose only login is that file (CUJ 2), host `agy usage` fails authentication. D5 then skips every `agy` candidate with `quota: unknown`, so Gemini never starts.

**Severity:** Blocker  
**Affected scope:** Plan line 261; D5; `skills/feature/SKILL.md` line 237; `skills/feature/stages/build.md` line 91  
**Discrepancy:** `delegate.ps1` has no usage-limit classifier. The stop rule is lead-facing prose: a usage-limit message in `stderrTail`, `error`, or the summary is a problem stop, with no match strings. The plan tells the script to treat "Cursor usage-limit text" as a candidate fallback, and the Pester list includes "a Cursor usage-limit text", without the substrings, the fields to scan, or what happens when the CLI still exits 0.

**Severity:** Blocker  
**Affected scope:** Plan line 289; `skills/feature/stages/status.md`  
**Discrepancy:** The plan says to report roles next to models where `status.md` lists review runs. `status.md` never mentions `reviewRuns` or models. The report section prints `stage`, `phase`, `tasks`, `waitingOn`, `tokens`, `lastDecisions`, and `nextAction`. There is no existing list to extend.

### Major

**Severity:** Major  
**Affected scope:** File list, lines 249–305  
**Discrepancy:** Each path is marked `(rewrite)`, `(modify)`, `(new)`, or `(unchanged)`. None is marked `Create`, `Modify`, or `Delete`.

**Severity:** Major  
**Affected scope:** `skills/feature/stages/plan.md` line 41; `skills/feature/stages/design-review.md` line 24; `skills/feature/schemas/schedule.schema.json` lines 17–23; `skills/feature/tests/fixtures/samples/schedule.json`  
**Discrepancy:** `plan.md` is not in the file list. It launches every plan-stage lens with `-Agent cursor -Model <model>`. `design-review.md` is in the list, and the only edit specified is the failed-lens ladder; its launch line is the same `-Agent cursor -Model <model>` form. D2 refuses `-Agent` and `-Model` when `-Role` is set, and D7 says stage commands pass `-Role` or the default role. `schedule` is specified to drop `model`. `schedule.schema.json` still requires `model`, and `fixtures/samples/schedule.json` still carries it. The schema test validates that sample. Neither schema nor sample is in the file list, so a write allowlist would block the contract update.

**Severity:** Major  
**Affected scope:** Plan lines 258–261; `delegate.ps1` lines 602–868  
**Discrepancy:** The candidate loop is specified as summary fields (`role`, `candidate`, `fallbacks`) on top of a script that resolves one model, creates one worktree, calls `Get-SandboxRuntime` once, calls `New-SandboxRun` once, and exits through `Out-Summary`. Unspecified for a post-failure fallback: whether the worktree is reused, whether a different agent tears down and rebuilds the container, whether a worker's partial edits stay for candidate 2, and whether `-Resume` is passed to the fallback. Pre-check skips (quota, mutex, `enabled: false`) need different setup than a failure after `agy` or Cursor has already started.

**Severity:** Major  
**Affected scope:** D3 prompt bullet, adopted at plan line 259; `delegate.ps1` lines 710–723 and 748–768  
**Discrepancy:** Read-only `agy` today embeds the task body in `-p` because of the 28,000-character limit (lines 752–760). The plan says to pass the task file by path and delete that embedding. It does not say whether the four prompt templates (review, council, council resume, worker) stay as the `-p` text, with a path inside them, or whether `-p` becomes the raw path. P2's working call was a prompt sentence that named a file. Inside the container the visible worktree is the slot letter (`Get-SandboxEnvironment` sets `USERPROFILE` to `<slot>:\.xagent\sandbox\home`), and the Cursor path rewrites `--workspace` to that letter (line 813). The plan does not say which path string `agy` receives.

**Severity:** Major  
**Affected scope:** Plan lines 260 and 267; `delegate.ps1` parameter sets (lines 51–143) and `agy.exe` lookup (line 750); `Sandbox.psm1` line 2815  
**Discrepancy:** `-AgyLogin` and `-AgyLogout` are new switches with no parameter set. The `Run` set requires `-Repo` and `-TaskId`. D3 does not say login needs either. The code-file path inside `{"status":"waiting","codeFile":...}` is only `<path>`. The `-AgyLogin` helper has no name, and `Export-ModuleMember` (line 2815) is the list `delegate.ps1` can call. The new fixture is `agy.cmd`. The current lookup, and any resolver that keeps it, is `agy.exe` under `%LOCALAPPDATA%\agy\bin`.

**Severity:** Major  
**Affected scope:** `AgyUsage.psm1` (plan line 269); D5; P4  
**Discrepancy:** `Get-AgyUsage` must return `{ fiveHour, weekly, resetFiveHour, resetWeekly }` from the two `Gemini Models` lines. P4 only says each line has a percentage and a reset time. There is no sample line and no grammar, so the parser and the fixture's "scripted lines" have no specified input.

**Severity:** Major  
**Affected scope:** D6, adopted at plan line 282; `Invoke-DoctorFeature` lines 3501–3508; `feature.Tests.ps1` around line 3615  
**Discrepancy:** `doctor` returns JSON `{ ready, checks: [{ name, ok, required, detail }] }`. `ready` is false only when a `required` check has `ok: false`. There is no warn state. D6 says one line per problem, `warn` when a role still has a usable candidate, and `fail` when it has none. The tests assert exactly 10 checks. The plan does not say how `warn` and `fail` map onto `ok`, `required`, and `ready`, or whether role problems replace the single `models` check.

**Severity:** Major  
**Affected scope:** Plan lines 303–304; `README.md` lines 3–6 and 100; `docs/HANDOFF.md` lines 6 and 13–14  
**Discrepancy:** The README step names the "Workers in v1" paragraph and the unchecked roadmap box at line 105. The introduction (lines 3–6) and the checked Status item at line 100 still say every model goes through the Cursor CLI and that T0 forbids `agy`. The HANDOFF step closes the swappable-models bullet and records the login folder. Lines 6 and 13–14 still say `agy` routing must not be used. Those paragraphs stay in force for the next reader.

### Nit

**Severity:** Nit  
**Affected scope:** D1 `agents.agy.maxLive` (the version-2 sample); D-C mutex text  
**Discrepancy:** `maxLive: 1` is part of the required document. No step reads it. The one-run rule is a hardcoded mutex `xagent.agy`.

**Severity:** Nit  
**Affected scope:** D8, plan line 314  
**Discrepancy:** The Gemini worker trial uses `-Role` on a temporary role `worker-gemini`. That role is not in the version-2 document, and the sign-off step does not say to add it to `models.json` for those two tasks.
