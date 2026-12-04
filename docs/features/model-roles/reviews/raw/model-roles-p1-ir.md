<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

## Review: `docs/features/model-roles/plan.md` (whole file)

Mode REVIEW. I read the plan against `docs/designs/model-roles.md` (D1–D8, Detailed Implementation Plan) and against the files it cites (`delegate.ps1`, `Sandbox.psm1`, `feature.ps1`, `TestHelpers.ps1`, both test suites, the sample fixtures, `scripts/test.ps1`). The plan is unusually specific for the agy launch path — D3/D4/D5/D6 translate into concrete flags, file paths, grammar and stop rules — and the phase order (pure modules → one v2 reader switch → agy → sandbox → docs) matches the design's Order section. What follows are the places where a worker would still have to guess.

---

### 1. Severity: Blocker
**Affected Scope:** `role-loop` (plan line 35), `models-v2` (lines 30, 33); `skills/delegate/scripts/delegate.ps1:559`, `:604-635`, `:797-812`

**Finding & Guidance:** The sandbox setup is a single, candidate-independent step today: `Test-SandboxSupport`, `Initialize-SandboxLetters`, `Get-SandboxRuntime` and the `-SandboxEnv` gate all run once, *before* the worktree and before any launch, and the resulting `$runtime` object is consumed later by `New-SandboxRun` (`Sandbox.psm1:1881-2030`, where `Runtime` is mandatory and supplies `runtimeLetter`, `runtimeVersion`, the version directory and its `.running` grant). Phase 4 then requires `Get-SandboxRuntime` "only for Cursor" and `Test-SandboxSupport -SkipCursor` "when the resolved candidate is agy" — but a role is an ordered list whose candidates can differ in agent: `judge-c` is `agy → cursor`, `council-c` is `agy → cursor`. The plan never says whether the support check and the runtime are established per candidate, at the first candidate only, or lazily inside the loop. Worse, the fallback case is the one that needs Cursor: candidate 1 (agy) is skipped on quota, candidate 2 (cursor) launches — with what runtime? Same question for `New-SandboxRun`: for an agy run there is no runtime, no version dir, no `.running`, and the summary's `sandbox.runtimeLetter`/`runtimeVersion`/`patched` are all derived from it. Decide and write down: (a) the support/runtime block moves inside the candidate loop and runs on first need per agent; (b) `New-SandboxRun -Agent agy` takes no `-Runtime` and returns `runtimeLetter = $null`, `runtimeVersion = $null`, `patched = $false`; (c) what the summary prints for an agy run.

---

### 2. Severity: Blocker
**Affected Scope:** `role-loop` (plan line 35); `skills/delegate/tests/fixtures/fake-cursor/index.js` (not in the Files list)

**Finding & Guidance:** role-loop adds the skip "it is a Cursor model not offered by `agent --list-models` (read once per call)". The existing fake Cursor (`index.js`, 22 lines) writes whatever arguments it gets and always prints one Cursor result line; it cannot answer `--list-models`. If the offered check is applied to any run in the delegate suite, every existing case that asserts `ok: true` (`unsandboxed delegate`, `sandboxed delegate runs`) would either be skipped as "not offered" or depend on the real Cursor CLI installed on the machine. The task's Files list is only `delegate.ps1` + `DelegateLaunch.Tests.ps1`, so the worker cannot extend the fixture, and the standard's write allowlist will refuse the edit. Also unstated: (i) whether the offered check applies to manual `-Model` runs (they have no candidate list — the plan elsewhere promises "old `-Model` paths keep working … the existing DelegateLaunch.Tests.ps1 cases pass unchanged"); (ii) which launcher is used (`delegate.ps1` resolves the Cursor launcher from `XAGENT_CURSOR_ROOT`, doctor hard-codes `%LOCALAPPDATA%` — only the former is stubbable in tests); (iii) what happens when the list-models call times out, exits non-zero or returns unparseable text — fail open (run anyway) or fail closed (skip everything)? Specify all four, and add `skills/delegate/tests/fixtures/fake-cursor/index.js` to the Files list with the exact `--list-models` output the tests expect.

---

### 3. Severity: Blocker
**Affected Scope:** `models-v2` (plan line 30, Files list and line 33); `skills/feature/tests/fixtures/samples/`

**Finding & Guidance:** The Files list names `skills/feature/tests/fixtures/samples/status.json`, which does not exist. The real sample files are `status-selected.json`, `status-none.json`, `status-missing-stage.json`, `schedule.json` and `schedule-bad-cap.json`; three of them embed `"model"` inside `reviewRuns[]` or `tasks[]`, the exact objects that gain `role`. The task's own test command runs `schemas*` and `fixtures*`, and `Describe 'schemas'` validates every one of those samples both ways (`valid sample … passes`, `invalid sample … fails`). So the outcome depends on a decision the plan does not make: if `role` goes into `required` in `status.schema.json`/`schedule.schema.json`, `status-selected.json`, `status-missing-stage.json` and `schedule-bad-cap.json` all fail the same task's test — and the allowlist forbids fixing two of them. Fix the list (name the real files), and state that `role` is `required` in both schemas with `schedule-bad-cap.json` gaining `role` while still failing on `cap`.

---

### 4. Severity: Blocker
**Affected Scope:** `models-v2` (line 33), `doctor-agy` (line 65); `skills/feature/scripts/feature.ps1:50`, `:375-378`, `:3355-3385`

**Finding & Guidance:** `feature.ps1` holds its own config path, `$script:ModelsPath` (line 50), and four readers use it — `Get-StatusModelsRoot` (line 375), `Get-StatusPersonaModel` (391), `Get-DelegateModelsMap` (1800), `Get-DoctorRequiredModelNames` (3179). The plan names three of the four as replaced (`Get-StatusModelsRoot`, which the plan keeps feeding `New-StatusReviewRunRow`'s display `model`, is not mentioned at all) and never says how the module is called. That leaves the decisive question open: does `feature.ps1` call `Read-ModelsConfig -Path $script:ModelsPath` (which, per the plan's own precedence, **wins over `XAGENT_MODELS_PATH`**) or `Read-ModelsConfig` bare? Every test fixture in this feature — `New-ModelsFixture` in `TestHelpers.ps1`, and the `doctor-agy` rows that must be "offered and not offered" without the real Cursor/agy — depends on `XAGENT_MODELS_PATH` reaching `feature.ps1`. Get it wrong and the suite still passes (it silently reads the live v2 file) while the fixture mechanism is dead, and `doctor-agy` cannot express a failing candidate without editing the live config. Specify: `$script:ModelsPath` is replaced by an `XAGENT_MODELS_PATH`-aware resolution (or `Read-ModelsConfig` is always called without `-Path`), `Get-StatusModelsRoot` is deleted, and no `feature.ps1` function parses `models.json` itself.

---

### 5. Severity: Major
**Affected Scope:** `role-loop` (line 35); `delegate.ps1:559`, `:490-499`

**Finding & Guidance:** With `-Role` refused alongside `-Agent`, and the default role resolved from `-Profile`/`-Persona`/`-Seat`, the agent must come from the candidate — yet line 559 still fails hard with `-Agent is required (cursor)`. Nothing in role-loop says to relax it, nor how a run with no `-Role`, no `-Agent` and no `-Model` should behave, nor whether `-Agent cursor` alone stays allowed (the stage text keeps passing it until phase 5). State the rule explicitly, e.g. "-Agent is optional; when given it pins the agent for manual runs; a run with no -Role and no -Agent resolves the default role and takes the agent from the candidate", and name the resulting error text when neither path yields anything.

---

### 6. Severity: Major
**Affected Scope:** `agy-sandbox` (line 61); `Sandbox.psm1:1265-1355`, `:1318-1330`, `:695-706`

**Finding & Guidance:** "for agy it grants read and execute on AgentRoot (Get-AgyExePath's folder) with the same ancestor rows as read-list entries" is not implementable as written. Read-list entries get `(OI)(CI)RX` on the entry and ancestor rows **only** through `Get-SandboxProfileGrantChain`, and only when the entry is under the profile. `Get-AgyExePath`'s folder is `%LOCALAPPDATA%\agy\bin` — under the profile — so the RA chain is mandatory (without it the container cannot traverse to the folder, which is exactly what the `worker-sandbox` design's `AppData\Roaming` handling exists for). Say which function to use (`Get-SandboxProfileGrantChain`), what happens when `XAGENT_AGY_ROOT` points outside the profile (ancestors not needed? still added?), and what `Get-SandboxGrantList` does with its still-mandatory `-RuntimeRoot`/`-RuntimeVersion` when `-Agent agy` (drop them to optional, or require the caller to pass `$null`), plus how existing callers and the `grant list and ledger` assertions change.

---

### 7. Severity: Major
**Affected Scope:** `agy-usage` (line 20), `agy-launch` (line 47), `agy-sandbox` (line 61), `agy-login` (line 63), `doctor-agy` (line 65)

**Finding & Guidance:** The login folder is resolved in five places with three different phrasings ("the login folder XAGENT_AGY_LOGIN or %LOCALAPPDATA%\xagent\agy-login", "the login folder", "Add-SandboxProtectedFolders adds the login folder"), and `AgyUsage.psm1`'s export list is never stated (only `Roles.psm1`'s is: "Export only these functions"). Today a divergence between the protected-folder rule and the token-copy rule would silently expose or hide the whole login. Pin one exported helper in `AgyUsage.psm1` (e.g. `Get-AgyLoginFolder`, honouring `XAGENT_AGY_LOGIN`, default `%LOCALAPPDATA%\xagent\agy-login`), state its exact return (normalized, trailing separator trimmed, created or not), and require all five sites to call it. Same for `Get-AgyExePath`: say which module exports it and that `delegate.ps1` must import `AgyUsage.psm1` (the phase-3 Files list contains neither).

---

### 8. Severity: Major
**Affected Scope:** `agy-sandbox` (line 57, new `Describe 'agy in the sandbox'`); `Sandbox.psm1:839-908` (`Get-SandboxEnvironment`)

**Finding & Guidance:** The container test for agy needs a fake `agy.exe` visible to the AppContainer, but the plan says only "running the fake agy in the container". Three things are unstated and each is a fork in the road: (i) where the fake lives — `<TestDrive>` is under `%USERPROFILE%`, while every other container test deliberately creates repos *outside* the profile; (ii) how `XAGENT_AGY_ROOT` reaches the child — `Get-SandboxEnvironment` builds a fixed environment list and takes extra variables only via `-ExtraEnv`; (iii) whether that folder must be granted (it would be, via `Get-SandboxGrantList -AgentRoot`, but only if `XAGENT_AGY_ROOT` is set for the *delegate process*, which is the same process that builds the grant list — so say so). Name the fake's location (a `-DriveRoot:‎xagent-tests-<hex>`-style folder like `$script:SbTestRoot`), that `XAGENT_AGY_ROOT` is passed through `Get-ChildEnv`, and that the test asserts the token copy in `<worktree>\.xagent\sandbox\home\.gemini\antigravity-cli\antigravity-oauth-token` and its absence after `Stop-SandboxRun`.

---

### 9. Severity: Major
**Affected Scope:** `skill-docs` (line 75, its `Test` column)

**Finding & Guidance:** The doc linter bans model ids (case-sensitive substrings) and `-Seat grok`/`-Seat glm`, and requires a handful of presence checks — but it never checks the requirement the brief states three times: **no `-Model`** in the stage files, the delegate `SKILL.md` examples, or `docs/HANDOFF.md`'s "How to run a review lens". `stages/plan.md:41`, `stages/design-review.md:24`, `stages/signoff.md:55` and `stages/build.md:27,39,40` all currently carry `-Model <model>` / `-Model composer-2.5`, none of which the linter catches, so a worker can leave every one of them and still get a green gate. `docs/HANDOFF.md` is only checked for the string `Get-ReviewRunModel`. Add `-Model` to the banned list for the six named files (the prose in `SKILL.md` that says "never pass `-Model claude-*`" needs an explicit carve-out, or a narrow assertion that no line matching `-Model ` appears in a code block).

---

### 10. Severity: Major
**Affected Scope:** all phases (each `Test:` line), `agy-usage` (line 20), `agy-sandbox` (line 57); `scripts/test.ps1:40-45`

**Finding & Guidance:** Every phase check is `pwsh -NoProfile -File scripts/test.ps1 -Fast`, which excludes `Live` and `Slow` but **not** `Sandbox`. From phase 4 on, the phase test therefore contains the new `agy in the sandbox` Describe, which self-skips inside a container (`Get-LaunchSkipReason` → "already inside an AppContainer") and only really runs on the host. So the phase can go green without ever exercising CUJ 4, and the plan gives no `-TimeoutSec`/host guidance for the runs that must be host-only (the repo's own `docs/HANDOFF.md` already records that "this repo's full suite still needs the host"). State per phase whether the check is host-only, and add the `-TimeoutSec` and `feature.ps1 verify` sizing guidance the earlier plans in this repo carry.

---

### 11. Severity: Nit
**Affected Scope:** `roles-module` (line 18), `role-loop` (line 35)

**Finding & Guidance:** Every new throw is specified as `'models.json: <message>'` with `<message>` left to the implementer, except the version-2 text. That is self-consistent (the same task writes the tests), but it silently retires today's user-facing wording — `-Profile council needs -Seat (one of: grok, glm)` and `No council seat '<s>' in models.json` (`delegate.ps1:570-571`) — which the stage text and the lead's own muscle memory still assume. Either pin the strings in the brief or say explicitly that they may change and that nothing outside `Roles.Tests.ps1` asserts on them.

---

### 12. Severity: Nit
**Affected Scope:** `roles-module` (line 18), `role-loop` (line 35), `models-v2` (line 33)

**Finding & Guidance:** Three small contract holes: (a) `-From` is unspecified for a `-Model` run (`-From 2 -Model X`: refused? ignored?) and for a role with one candidate (`Resolve-RoleCandidates` throws "above the count", so the design-review ladder `-From 2` explodes on `council-a`/`worker` — say the stage text only uses it where a second candidate exists); (b) `Test-ModelBlocked` takes `-Config` but `Get-RoleFamily` does not — worth one clause so nobody wires `Get-RoleFamily` to a config object; (c) "missing `agents.agy` means disabled" leaves `agents.agy` present without `enabled` undefined.

---

### 13. Severity: Nit
**Affected Scope:** `models-v2` (line 33)

**Finding & Guidance:** "the existing `DelegateLaunch.Tests.ps1` cases pass unchanged except where they wrote a version 1 file or used `-Seat grok`/`glm`" — that file contains no `-Seat` and no `models.json` fixture at all (the only `-Model` values are `composer-2.5`, and the only fixture writes are `fixtures/fake-cursor` and `fixtures/sandbox-env`). The `-Seat grok/glm` sites are `stages/build.md:125-126`, `skills/feature/SKILL.md:196-197`, `delegate.ps1:41` and `SKILL.md`. Correct the claim so the worker does not hunt for a fixture that isn't there, and so it knows the `-Seat a|b|c` edit for those files lands in `skill-docs`, not here.

---

**Verdict: not-ready.** The agy behaviour (D3/D4/D5) and the module contracts are specified well enough to code; the phase-2 seam (every reader on v2, including the test fixtures) and the phase-4 sandbox seam are not. Findings 1–4 each stop a worker at the first test run with a decision it cannot read off the plan; 5–10 will produce a green build that does not match the design or does not prove it.
