<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions.The task is a design review. I'll read the design and the related skill, sandbox, and policy files it depends on.The design adds new modules and an `agy` path. I'll check what `delegate` and `feature` already do so I can tell reuse from new machinery.The role map is the right fix for a one-file model swap, and it should land on its own. The Gemini path is a second project, and four parts of it add machinery the repo does not have and this design does not need yet.

Context is sufficient. The objective is clear: name jobs instead of model ids, and run unmodified `agy` under the 2026-12-01 terms. That matches the roadmap line in `README.md` and the current split between `skills/delegate/models.json`, `Get-StatusPersonaModel`, and `Get-DelegateModelsMap`. Rejecting ACP, a Gemini API key, cross-tier worker fallback, and quota dashboards is the right cut. `Copy-SandboxLoginFile`, `Add-SandboxProtectedFolders`, `Get-DoctorRequiredModelNames`, and `tests/fixtures/fake-cursor` are the pieces to extend. Ordered roles shared by several lenses are a real simplification. Seams 1–2 already let the Cursor swap ship before any `agy` launch code.

## Findings

### 1. Cursor usage-limit fallback invents a matcher this repo refused to write

**Severity:** Major

**Affected scope:** D5 "Cursor"; `delegate.ps1` bullet "Cursor usage-limit text"; Verification, the Pester line "fallback on a Cursor usage-limit text"

**Simplicity rationale:** There is no usage-limit detector to retarget. `delegate.ps1` never classifies one. The locked feature design (`docs/designs/feature-skill.md`, "Models and usage pools") says no Cursor usage-limit error has been seen, so v1 has no matcher and no automatic model fallback, and the matcher is added only after a real error is seen. The stop lives in skill prose (`skills/feature/SKILL.md`, `stages/build.md`). D5 tells the implementer to classify "usage-limit text" and the test plan requires that path, which means guessing a string. A false match silently spends the other Cursor pool (Composer/Grok spill into GLM/DeepSeek, then on-demand). A miss never falls back. Antigravity already has a real signal: `agy usage` (P4). Automatic next-candidate should be limited to signals the script can already decide: quota floor, agent disabled, blocked pattern, missing login, mutex busy. A Cursor failure stays on the lead's existing problem-stop until a real message is on record.

### 2. `profiles` is a second naming scheme, and it does not match the keys schedule already uses

**Severity:** Major

**Affected scope:** D1 JSON `profiles`; D2 "Default role when `-Role` is omitted"; D6 `schedule`

**Simplicity rationale:** D2 already states the only default map: `code` to `worker`, `code-hard` to `worker-hard`, `review` via `lenses`, `council` via `-Seat`. The JSON then adds `"profiles": { "worker": "worker", "code-hard": "worker-hard" }`. Those keys are not `-Profile` values, and `"worker": "worker"` does nothing. `Invoke-ScheduleFeature` already resolves a plan profile through `Get-DelegateModelsMap` (`skills/feature/scripts/feature.ps1`, about 1800 and 1910), which reads `profiles.code` and `profiles.code-hard` as model strings. A v2 object with different keys and role-name values leaves that function and the new `Roles.psm1` as two readers. One map should feed both `Get-DefaultRole` and `schedule`: `code` to `worker`, `code-hard` to `worker-hard`. Drop the identity entries.

### 3. Gemini is installed as the permanent default before the trial that is supposed to decide that

**Severity:** Major

**Affected scope:** G5; D1 `judge-c`, `council-c`, `lenses`; D8

**Simplicity rationale:** G5 says a small trial decides which roles keep Gemini. D8 does the opposite: `design_critic`, `codebase_details`, and a new third council seat run on Gemini for this feature's own review and every feature after it, until someone edits them back. That spends the unpublished quota, and changes every council, before the two worker tasks exist. The schema can express an `agy` candidate without making it candidate 1. D2 already keeps `-Agent` and `-Model` for a manual run when `-Role` is omitted, so the temporary `worker-gemini` role is a second way to do the same two tasks. Run the measured trial through that override. Change the default lenses and the council list after the author decides.

### 4. Token copy-back treats a newer file as a good login, and the refresh it depends on is still an open question

**Severity:** Major

**Affected scope:** D3 "After the run, in `Stop-SandboxRun`"; Q5; D-B; D-C

**Simplicity rationale:** Q5 is explicit that a refresh after the one-hour access token has not been tested. The plan still copies the run's `antigravity-oauth-token` back over the login folder whenever the run copy is newer, and a failed copy-back is only a `sandboxNotes` line. `Stop-SandboxRun` today deletes the run's `auth.json`. It does not promote a run file to the source of truth. A partial or bad write becomes the only login that unattended runs can use. Copy in for the run, delete the run copy afterward, and leave the login folder for `-AgyLogin` until V2 shows that a refresh inside the container works. The shared write is also why the machine-wide `xagent.agy` mutex is load-bearing. D-C's quota throttle can stay. Correctness of the login file should not depend on it before the refresh is known.

### 5. An `agy` sandbox run must not inherit the Cursor runtime or the Cursor login copies

**Severity:** Major

**Affected scope:** D3 "Launch"; Technical Plan diagram; `Sandbox.psm1` file bullet

**Simplicity rationale:** `New-SandboxRun` always copies `.cursor\cli-config.json`, `Cursor\auth.json`, and `.gitconfig` (`Sandbox.psm1` around 1999–2001), and it takes a mandatory Cursor runtime. The diagram says an `agy` run gets no patches and a copy of `antigravity-oauth-token`. It never says to skip the Cursor copies. Leaving those calls in place puts the Cursor login into a container that is only supposed to run unmodified `agy`, which is extra credential surface and extra data flow. The `agy` branch should grant read-execute on the `agy` install folder, put that folder on `PATH`, and copy the one token with the existing `Copy-SandboxLoginFile`. It should not call `Get-SandboxRuntime`, `Set-SandboxJsPatch`, or the three Cursor login copies.

### 6. `maxLive` and `cursor.enabled` are knobs with no behavior

**Severity:** Nit

**Affected scope:** D1 `agents`

**Simplicity rationale:** `agents.agy.enabled` is the real switch, and it matches today's `agy.enabled`. `maxLive: 1` implies a pool size, while D-C and D3 hard-code a single mutex named `xagent.agy`. Nothing reads a larger value. `agents.cursor.enabled` exists only so both agents have the same fields. Leave those two out of the file.

### 7. The new `"gpt"` ban is a policy the roles already enforce

**Severity:** Nit

**Affected scope:** D1 `blockedModelPatterns`

**Simplicity rationale:** Claude and `auto` stay blocked because Claude is the lead and Cursor's default is `auto`. GPT is blocked because `agy models` lists it. A role that does not name GPT already keeps it out. A substring pattern `"gpt"` is a new ban, and it will also hit any later id that merely contains those letters. The existing list is `claude` and `^auto$`. Extending it is not required for the swap or for the terms guard.

### 8. D6 names a function that is not in the tree, and schedule already has its reader

**Severity:** Nit

**Affected scope:** The Problem, first bullet; D6; `feature.ps1` file bullets

**Simplicity rationale:** The hard-coded lens switch is `Get-StatusPersonaModel` (`feature.ps1` line 391). There is no `Get-ReviewRunModel`. The models walk doctor already uses is `Get-DoctorRequiredModelNames` (line 3179), called once per `doctor` run against `agent --list-models`. `schedule` gets its model from `Get-DelegateModelsMap`, not from the lens switch. `Roles.psm1` should replace those two functions. A new lookup beside them leaves the old model ids in force.
