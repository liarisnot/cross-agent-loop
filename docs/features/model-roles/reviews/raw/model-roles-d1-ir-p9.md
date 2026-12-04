<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

## Review: `model-roles.md`, Detailed Implementation Plan (lines 245–314)

**Verdict: not ready.** Twelve of the findings below stop an implementer cold; several are contradictions inside the plan rather than missing polish. The design work (D1–D8) is largely decisive; the file-and-step layer that this review covers has not caught up with it.

---

### 1. Blocker — the v2 config has no home for `readOnly`, and its `profiles` keys contradict D2

**Affected scope:** line 128–164 (`models.json` v2 shape), line 251, D1/D2; `skills/delegate/scripts/delegate.ps1:488-499`.

`delegate.ps1` derives the whole shape of a run from two v1 fields: `$prof = $cfg.profiles.$Profile`, `$readOnly = [bool]$prof.readOnly` (line 491). With the v2 example, `$cfg.profiles.code` does not exist (the keys are `worker` and `code-hard`), and `profiles.code-hard` is the string `"worker-hard"`, so `$prof.readOnly` is not a property at all. Nothing in lines 119–165 or 251 says where read-only lives now. D2 (line 168) says `-Profile` "still means the kind of run (write access, mode, schema)", which implies it is hard-coded in the script — but the plan never says that, and it also keeps a `profiles` map that now means "profile → role", a second and different sense of the same word.

The key mismatch is concrete: D2 line 169 says `code` → `worker`, but the JSON says `"worker": "worker"`. `-Profile code` would look up `profiles.code` and find nothing.

**Guidance:** state the final rule in one place: `-Profile` ∈ {code, code-hard, review, council} is a hard-coded behaviour tier carrying `readOnly`, mode, schema and prompt; `-Role` names the candidate list. Then either delete `profiles` from `models.json` or make it `{"code": "worker", "code-hard": "worker-hard", "review": "<default role>", "council": null}` with the review/council cases resolved by `lenses`/`-Seat` spelled out. Give the exact resolution order for `-Role`, `-Profile`, `-Persona`, `-Seat` together.

### 2. Blocker — `-Seat council-a` breaks the parameter validator, the worktree suffix, and `-Cleanup`

**Affected scope:** line 169, D1 line 165; `delegate.ps1:92` (`[ValidatePattern('^[a-z0-9]+$')] [string]$Seat`), `:493` (`$suffix`), `:510-525` (the cleanup glob).

D2 turns `-Seat` into a role name, and D1 names the seats `council-a`, `council-b`, `council-c`. The current validator rejects a hyphen outright. The worktree becomes `<TaskId>-council-a`, and the `-Cleanup` loop matches read-only worktrees with `$_.Name -match "^$prefix-[a-z0-9]+$"`, documented at line 510 as relying on "the label has no '-'". A hyphenated seat is silently never cleaned: worktrees, env links and AppContainer grants leak. This is the same class of defect the `worker-sandbox` review already recorded as CD5.

A second, quieter part of the same line: `$suffix = if ($Seat) { $Seat } elseif ($Agent) { $Agent } else { 'cursor' }`. Once stage commands stop passing `-Agent` (D7), every read-only run is labelled `-cursor` in its worktree and log names, including `agy` runs.

**Guidance:** pick one and write it down — either seat names without hyphens (`council_a`, which contradicts D1's ids) or an explicit instruction to change the `ValidatePattern`, the `<TaskId>-<Seat>` naming, and the cleanup regex (plus its comment) to `^$prefix-[a-z0-9-]+$`, with the ambiguity that `<TaskId>` may itself contain hyphens called out and solved (match on the *last* label, or keep an explicit registry). Also say which value labels the run when `-Agent` and `-Seat` are absent.

### 3. Blocker — `agy --json-schema <file>` names a path the container cannot read

**Affected scope:** line 179–184 (Prompts), line 275; `Sandbox.psm1:1265-1355` (`Get-SandboxGrantList`).

`delegate.ps1` passes `$schema = Join-Path $skillDir 'review.schema.json'` — a file in the *host main checkout*, e.g. `D:\proj\skills\delegate\review.schema.json`. The container is granted the worktree, that repo's `.git`, the run home, Windows/Program Files and read-list entries; the main checkout root is not among them. An `agy -p --json-schema D:\proj\skills\...` run fails to open the schema. The task file avoids this only because it is copied into `<worktree>\.xagent\`; the schema has no such treatment.

**Guidance:** say exactly where the schema is written and what path `agy` receives — the natural fix is copying the schema into `<worktree>\.xagent\` beside the task file and passing it slot-relative (`X:\.xagent\review.schema.json`) or relative to the cwd (`Start-SandboxProcess` starts in `$run.cwd` = `X:\`). The same paragraph should state that the prompt names `.xagent\task-<stamp>.md` relatively, since `--workspace` is not on D4's flag list and the cwd is what makes the relative path work.

### 4. Blocker — the phase order ships a `models.json` that every existing reader misparses

**Affected scope:** lines 307–314; `delegate.ps1:490`; `feature.ps1:391-409`, `:1800-1810`, `:3179-3204`, `:3355-3384`; `skills/delegate/tests/DelegateLaunch.Tests.ps1:940`; `skills/feature/tests/feature.Tests.ps1:1446, 2770, 2998`.

Step 1 writes `models.json` v2 "with no behaviour change yet: nothing calls it". That is not true. `delegate.ps1` reads `profiles.<p>.model` on every run; `feature.ps1` reads `seats.judgement`, `seats.readiness` and `profiles.*.model` for `status`, `schedule` and `doctor`; the delegate tests pass `-Model composer-2.5` against the real file; the feature tests read the real file and assert `'composer-2.5'`. The moment step 1 lands, `delegate` cannot launch, `status` throws on an unknown persona model, `schedule` throws `unknown profile`, and both test suites go red — until step 2. The standard's "each phase must leave the codebase stable, buildable and testable" is violated by the plan's own first step.

**Guidance:** split differently: (a) add `Roles.psm1` + `Roles.Tests.ps1` with the v2 fixture written by the *test*, not the live config; (b) land v2 `models.json` in the same step as every reader (`delegate.ps1`, `feature.ps1`, the test fixtures) — or keep a v1-compatible read path for one step and delete it in the next. State which functions stop reading the file directly: `Get-StatusPersonaModel`, `Get-DelegateModelsMap`, `Get-DoctorRequiredModelNames` all currently parse `models.json` themselves; `Roles.psm1` is supposed to be the single reader (line 270), so name their replacements.

### 5. Blocker — `-AgyLogin` cannot deliver the code to `agy`, and the code-file path is undefined

**Affected scope:** line 181–182, CUJ 2 at line 79–83, P6 at line 68; `SandboxNative.cs:269` (`stdin = OpenInheritable(@"\\.\NUL", ...)`).

The plan says `-AgyLogin` "waits up to 10 minutes for the code file, passes the code to `agy`". Through `Start-SandboxProcess` / `XagentSandbox.Start`, stdin is a handle on `\\.\NUL` — there is no way to write to `agy`'s stdin from the host. P6 solved this with a *helper script inside the container* that read the code from a file and fed it; the plan does not carry that mechanism forward. Nor does it say how the URL is captured: `agy acp --login`'s stdout/stderr are redirected to files under `<repo>\.xagent\runs\...`, so the JSON line `{"status":"waiting","url":...}` has to be scraped from those files, which is a different thing from "writes the login URL to stdout".

`"codeFile":"<path>"` is also ambiguous: the user pastes into a file from the *host*, and the container sees the worktree only through the slot letter. A host path is meaningless to the helper; a slot path is meaningless to the user.

**Guidance:** specify the mechanism, not the intent: a `Sandbox.psm1` helper function (name it) that starts a generated `.ps1` inside the container with `Start-SandboxProcess`; that script reads `<home>\code.txt` (or the worktree copy), pipes it to `agy acp --login`, writes the URL to `<worktree>\.xagent\agy-login.url.txt`, and the host polls that file, parses the URL, and emits the JSON line. State which path is printed in `codeFile` (a host path that maps to a granted folder), who creates/deletes it, what happens on the 10-minute timeout, and which mutex/slot it holds while waiting.

### 6. Major — "the existing usage-limit detection" does not exist in `delegate.ps1`

**Affected scope:** line 200 (D5), line 259; `delegate.ps1` (no `limit`/`429`/`usage limit` handling anywhere today; `grep` over the script returns nothing), `skills/feature/stages/build.md:91`, `SKILL.md:237`.

D5 promotes Cursor's usage-limit detection from "a problem stop the lead notices in `stderrTail`" to "a candidate fallback". That detection is prose for the *lead*, not code: there is no matcher in `delegate.ps1` to convert. The plan does not say what text is matched, in which stream, on which exit codes, or how a match is distinguished from an ordinary failure. Worse, D5's second branch — "Otherwise it is an ordinary failed run (the existing retry rules apply)" — is also stage prose: the script has no retry. So the implementer cannot tell whether a non-quota failure of candidate 1 advances to candidate 2 or stops the run, and the two readings produce different behaviour for `-From` and for the lead's ladder.

**Guidance:** either write the matcher down (exact regexes, stream, a `Test-CursorUsageLimit` function in `Roles.psm1` or a new module, with the test case named in the offline test list) or keep the Cursor path as today and say so. Then state the candidate-loop rule in one sentence: "candidate N+1 runs only when candidate N was skipped or classified as a quota stop; any other failure ends the loop with `ok:false`", or the opposite, plus what `fallbacks` records in each case.

### 7. Major — role resolution has no contract

**Affected scope:** line 270 (`Roles.psm1`), line 256, D2 at 166–173; tests at line 294.

`Resolve-RoleCandidates -Role -From` has no stated return type (array of objects with `agent`/`model`? plus index?), no behaviour for `-From` greater than the candidate count, no behaviour for an unknown role name, and no validation range. `Get-DefaultRole -Profile -Persona -Seat` is undefined for `-Profile council` without `-Seat`, for `-Profile review` with an unknown persona, and for `-Role` combined with `-Persona` or `-Profile`. Each of these is a design decision an implementer will otherwise make silently, and none appears in `Roles.Tests.ps1`'s list.

**Guidance:** give the two function signatures with return shapes, the precedence order, the exact error strings for the refusal cases (`-Role` + `-Model`, unknown role, `-From` out of range), and add those cases to the test bullet. A one-line JSON example of a resolved candidate list would remove most of the doubt.

### 8. Major — `doctor` output mapping and the `-SandboxCheck` sentence are undefined

**Affected scope:** line 206 (D6), line 282; `feature.ps1:3147-3508` (the `{ready, checks[{name, ok, required, detail}], permissionRules}` contract), `:275-282` (the `-SandboxCheck` early dispatch, before `$Repo` is resolved).

D6 asks for "one line per problem, naming the role" and "a role with at least one usable candidate is `warn`; a role with none is `fail`". The existing doctor shape has no `warn` and no per-role row; `ready` is computed as "every `required` check is `ok`". The plan does not say whether role checks are one `check` per role, one per candidate, whether any of them is `required`, or whether a failed role makes `ready` false — and CUJ 1 depends on the answer. Separately, "(and `delegate.ps1 -SandboxCheck`)" cannot be implemented: `-SandboxCheck` runs before the repo is resolved, prints `{ok, support, runtime, canary}`, and is about AppContainer support, not models. `feature.ps1 doctor` calls `Test-SandboxSupport` directly, not `-SandboxCheck`.

There is also a missing check: every `agy` candidate pre-check calls `agy usage` **on the host**, using the host keyring login (D5 line 198). `doctor` only checks that a token exists in the login folder. On a machine where the host is not signed in, `doctor` says ready and every `agy` candidate is skipped forever with `quota: unknown`.

**Guidance:** give the literal `checks[]` rows the plan expects (name, `required`, `ok` rule) and the `ready` rule, and drop or define the `-SandboxCheck` part. Add one doctor row for `agy usage` on the host.

### 9. Major — `Sandbox.psm1` changes are named but not specified

**Affected scope:** lines 263–268; `Sandbox.psm1:1881-2030` (`New-SandboxRun`), `:1265-1355` (`Get-SandboxGrantList`), `:839-908` (`Get-SandboxEnvironment`), `:2081-2087` (`Stop-SandboxRun`), `:918-980` (`Test-SandboxSupport`), `:218` (`Set-SandboxJsPatch`).

Five decisions are left open:

* `Stop-SandboxRun -Run -Slot -Handle` has no idea which agent ran, so "copy the token back when newer, delete the run's copy" cannot be conditioned on `agy`. Does the agent go in the run object, the ledger, or a new parameter?
* `Get-SandboxGrantList` takes `RuntimeRoot`/`RuntimeVersion` and derives the runtime rows from them. Where does the `agy` install root enter — a new `-AgentRoot`/`-ExtraRoot` argument, a read-list entry with `addToPath`, or a hard-coded row? And is the ancestor chain (`RA`) needed for `%LOCALAPPDATA%\agy\bin`?
* "That folder is added to `PATH`" — `Get-SandboxEnvironment` builds `PATH` from read-list `addToPath` entries plus `-PathSuffix`; which one, and what does `delegate.ps1` pass?
* `New-SandboxRun` and `Test-SandboxSupport` hard-require a Cursor install (`Get-CursorVersionName`, libuv patch check). For `-Agent agy` this is dead weight at best; the plan does not say whether an `agy`-only run still fails the support check. It also does not say whether `Get-SandboxRuntime` is still called.
* Line 179 says the token comes "from the login folder" to `<run home>\.gemini\antigravity-cli\antigravity-oauth-token`. P6 says `agy` writes it to `.gemini\antigravity-cli\antigravity-oauth-token` *under* that home, so the source must be `<login folder>\.gemini\antigravity-cli\antigravity-oauth-token`. Two plausible readings, differing by one path segment, and the copy is the one thing D4 forbids getting wrong.

**Guidance:** write each as a sentence with the function name and the signature change. "New optional `-Agent` on `New-SandboxRun` and `Stop-SandboxRun`; `Get-SandboxGrantList -AgentRoot`; `Test-SandboxSupport -SkipCursor` when the role has no cursor candidate" is the level of precision the standard asks for.

### 10. Major — `AgyUsage.psm1`'s contract is looser than the text it must parse

**Affected scope:** line 269, D5 at 198–199, P4 at line 66.

`{ fiveHour, weekly, resetFiveHour, resetWeekly }` gives no types and no units (percent remaining as int? string with `%`?), and P4 is a prose description of the output, not a captured sample. "Parses the two `Gemini Models` lines" is not implementable against an unquoted format: the plan does not say what identifies a line (the literal `Gemini Models` header, the two following lines?), the number's position, or the reset-time format. It also does not say whether `Test-AgyQuotaFloor` reads `models.json` itself or takes the floor as a parameter, nor how the `fiveHour`/`weekly` field names become the reason text `quota: five-hour 1%` used in CUJ 3 and D5.

**Guidance:** paste the probe's actual `agy usage` output (P4 already ran it) into the plan as the fixture, and give the record shape with types, the mapping from field to window label, `Test-AgyQuotaFloor`'s signature, and the exact reason strings. That also fixes the fact that the offline test bullet says "parsing of `agy usage` output" without a sample to parse.

### 11. Major — Target Scope omits contract files the change requires, and `status.reviewRuns.model` is left ambiguous

**Affected scope:** lines 279–289, D6 at 207; `skills/feature/schemas/schedule.schema.json:24` (`"required": [... "model" ...]`), `skills/feature/schemas/status.schema.json:101` (same for `reviewRuns`), `skills/feature/tests/fixtures/samples/schedule.json:11`, `skills/feature/stages/plan.md:41`, `skills/feature/stages/design-review.md:15,24`.

`schedule` "drops `model`" while `schedule.schema.json` requires it and the sample carries it; neither file is in the list. `status.reviewRuns` "gains `role`" while `status.schema.json` is not listed. The list is otherwise explicit, so an implementer or an allowlist will treat these as out of scope and leave the documented contract contradicting the code.

The `model` semantics need one sentence more than they have: D6 keeps it "as candidate 1, for display", but `design-review.md:24` and `plan.md:41` consume that field as the value for `-Agent cursor -Model <model>`. For `codebase_details` and `design_critic`, candidate 1 is `agy/gemini-4-neon-medium`, so the plan-stage and design-review commands would ask Cursor for a Gemini model. `plan.md` is not in the file list at all.

**Guidance:** add `skills/feature/schemas/schedule.schema.json`, `status.schema.json`, `skills/feature/tests/fixtures/samples/schedule.json`, and `skills/feature/stages/plan.md` to the list; say whether `schedule` keeps `model` as a display field (simplest, keeps the schema) or the schema changes; and replace the "model from status" instruction in `design-review.md` and `plan.md` with "rely on the default role for `-Persona`, and use `role` for logging".

### 12. Major — two file bullets instruct changes to text that does not exist

**Affected scope:** line 289 (`stages/status.md`), line 298 (`TestHelpers.ps1`); `skills/feature/stages/status.md` (never mentions `reviewRuns` or models), `skills/feature/tests/TestHelpers.ps1` (has no models.json fixture writer).

`stages/status.md` reads `stage, phase, tasks, waitingOn, tokens, lastDecisions, nextAction`; it lists review runs nowhere, so "report roles next to models where it lists review runs" has no site. `TestHelpers.ps1` has `Test-Schema`, `New-FeatureAtStage` and fixture helpers, but nothing that writes `models.json`; the feature tests load the real `../../delegate/models.json` (lines 1446, 2770, 2998). So "fixtures write a version 2 `models.json`" describes a mechanism that has to be *created*, and the bullets around it read as if it exists.

**Guidance:** either drop `status.md` from the list, or state precisely what to add (e.g. "in `## Report`, add a bullet: 'when `reviewRuns` is non-empty, list `id`, `role` and `done`'"). For the tests, say either "add a `New-ModelsFixture` helper that writes a v2 file and point `$script:ModelsPath` at it" or "update the three assertions that read `seats.judgement[0]` to the real file's `roles.drift[0].model`".

### 13. Major — `maxLive` is dead config and the mutex ownership is unresolved

**Affected scope:** line 128 (`"maxLive": 1`), D3 and D-C at lines 54, 185; `Sandbox.psm1:1596-1620` (`Open-SandboxSlotMutex`/`Close-SandboxMutex`, `:2160`).

`agents.agy.maxLive: 1` appears once in the schema and is never referenced by any step, decision or test — an implementer cannot tell whether it is documentation for D-C or a knob the code must read and enforce. Meanwhile the `xagent.agy` mutex has two candidate owners: `delegate.ps1` "holds it for the run" (line 259), and `Stop-SandboxRun` takes it again "[under] the `xagent.agy` mutex" (line 265) to copy the token back — from inside `delegate.ps1`'s `finally`, i.e. on the same thread, where a re-entrant `WaitOne` succeeds and the release count silently diverges. Nothing says who opens it, who releases it, or how `AbandonedMutexException` (a crashed run) is handled — and a leaked abandoned mutex means every later `agy` candidate is skipped with `busy`.

**Guidance:** delete `maxLive` or make it the mutex's documented source. Name the owning function (e.g. "`delegate.ps1` opens `xagent.agy` with `Open-SandboxSlotMutex`-style ownership after the pre-checks, passes ownership to `Stop-SandboxRun` so the copy-back runs under the same hold, and releases in its `finally`; `-AgyLogin` takes it for its whole lifetime"), and say that an abandoned mutex is treated as acquired (`$true` return from `WaitOne`) and logged.

### 14. Nit — the `fake-agy` fixture contradicts the launch path

**Affected scope:** line 293 (`agy.cmd`), line 259 and `AgyUsage.psm1` bullet at 269.

The fixture is `agy.cmd`; the production launch names `agy.exe` from the install folder, and `XagentSandbox.Start` uses `CreateProcessAsUser`, which cannot start a `.cmd` without `cmd.exe /c`. The unsandboxed test path (`Start-Process -FilePath`) would work, the sandboxed one would not, and the D4 flag test therefore could not observe the real command line. Also, `XAGENT_AGY_ROOT` is named only for `AgyUsage.psm1`; the launch path in `delegate.ps1` still hard-codes `Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe'`.

**Guidance:** make the fixture `agy.exe` (a copied `pwsh.exe` is too heavy; a small `.exe` wrapper or `cmd.exe` invoked as the exe with `/c` is the usual trick) or state that the fixture is a `.cmd` reached through `cmd.exe` and adjust the launcher accordingly; and state that `XAGENT_AGY_ROOT` is read by both the launch path and `AgyUsage.psm1`.

### 15. Nit — leftover surface details

**Affected scope:** lines 181 (`-AgyLogout`), 259 (`-NoSandbox` for `agy`), 256 (pre-check list).

`-AgyLogout` has no parameter-set story: `delegate.ps1` makes `-Repo` mandatory in every set, and a logout needs no repo. `-Agent agy -NoSandbox` was the only legal agy invocation yesterday and the plan only says the `-NoSandbox`-only rule is dropped — kept as a debug path, or now refused? And the run-time pre-check list has no "model is offered by the agent" check, so a stale model id is an ordinary failure whose handling is exactly the ambiguity in finding 6.

**Guidance:** one sentence each: which parameter set `-AgyLogin`/`-AgyLogout` use and whether `-Repo` is required; whether `-NoSandbox` with `agy` is allowed; whether the pre-check includes a cached `--list-models`/`agy models` membership test (recommended, if only to give CUJ 1 a run-time counterpart to `doctor`).
