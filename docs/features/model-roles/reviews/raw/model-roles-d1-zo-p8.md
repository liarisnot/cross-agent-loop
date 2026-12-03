<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The review is a document audit. I'll read the design and the cited code so findings are grounded in what already exists.The design is long and specific. I'll check the current model config, sandbox, and feature scripts against the pieces it wants to add.The objective is clear, and the role map is the right fix for a one-file model swap. `models.json` version 2, the `lenses` table, and `doctor` checking candidates are in proportion to that problem. `Roles.psm1` replaces three private readers in `feature.ps1` (`Get-StatusPersonaModel`, `Get-DelegateModelsMap`, `Get-DoctorRequiredModelNames`) plus the profile block in `delegate.ps1`. The `agy` launch reuses the existing sandbox (`New-SandboxRun`, `Add-SandboxProtectedFolders`, per-worktree `USERPROFILE`) and correctly refuses `Set-SandboxJsPatch`. The findings below are the parts that fight that simplicity.

## Findings

### 1. Blocker — D1 sample versus D1/D2 prose

**Affected scope:** D1, the version-2 JSON (about lines 119–157), and D2 (lines 166–168). D6 says the plan schema stays `code` / `code-hard`.

**Simplicity rationale:** G1 is one config object whose shape a later edit cannot get wrong. The prose and the sample are two different objects.

The prose removes `profiles.*.model`, `profiles.council.seats`, `seats.*`, and `agy.enabled`, and keeps `-Profile` as the run kind: `code`, `code-hard`, `review`, `council`, including write access, mode, and schema. Today that kind is `profiles.<name>.readOnly`. `delegate.ps1` reads it before launch and uses it for the detached worktree, `--mode ask` / `plan` versus `--force`, and which schema is passed.

The sample replaces `profiles` with `{ "worker": "worker", "code-hard": "worker-hard" }`. Those keys are not the plan’s profile names (`code` is missing; `worker` is not a profile). The values are role aliases, which D2 already assigns in `Get-DefaultRole` (`code` → `worker`, `code-hard` → `worker-hard`, `review` → `lenses[<persona>]`, `council` → `-Seat`). `readOnly` appears nowhere in the sample.

Implemented as written, a `review` or `council` run has no profile object to read, so the read-only boundary in `delegate.ps1` disappears. Drop the alias map. Keep `profiles` as the four run kinds with `readOnly` only, and let `Get-DefaultRole` be the only profile-to-role mapping.

### 2. Major — quota pre-check uses the host keyring login

**Affected scope:** D5, “Before an `agy` candidate runs” (lines 196–198), tied to P4 and P5.

**Simplicity rationale:** P5 shows the host `agy` login is the Windows credential store (`ChainedAuth: authenticated via keyring`). P6 shows the login this design actually creates is `antigravity-oauth-token` under a redirected home. D5 still runs `agy usage` “on the host (the host login, P4)”.

That is a second identity. If the keyring login is missing or stale, D5 skips the candidate with `quota: unknown` and Gemini never starts, including when the sandbox login file is valid. Point `agy usage` at the same home as `-AgyLogin` (`USERPROFILE` / `HOME` / `APPDATA` / `LOCALAPPDATA` set to the login folder). One login, no host keyring step.

### 3. Major — copying the token back invents a path the sandbox already refused

**Affected scope:** D3 “After the run” (lines 179–180) and the `Stop-SandboxRun` bullet (lines 263–265). Q5 (line 47) is still open.

**Simplicity rationale:** `Copy-SandboxLoginFile` already copies a login file in. `Stop-SandboxRun` already deletes the run home’s `auth.json` and does not write it back. `docs/designs/worker-sandbox.md` (“Cursor login and git config”) states that nothing is copied back, so a worker-altered copy dies with the run.

D3 adds the reverse copy: if the run’s `antigravity-oauth-token` is newer, write it into the machine login folder under the `xagent.agy` mutex. That file is writable by the sandboxed `agy`. Q5 says a refresh after the one-hour access token has not been observed. The analogy with Cursor’s `auth.json` covers the inbound copy only.

Copy in with `Copy-SandboxLoginFile`, and delete the run’s copy in the same `Stop-SandboxRun` step that deletes `auth.json`. If the access token dies, `-AgyLogin` (CUJ 2) is the recovery. Add copy-back only after a live run shows that `agy` rewrites this file and that the rewrite has to be kept.

### 4. Major — plan-stage launches still pass `-Model`

**Affected scope:** D7 (lines 211–213 and the file list at lines 277–289). The command that stays behind is `skills/feature/stages/plan.md` (the `done: false` launch) and the “How to run a review lens” command in `docs/HANDOFF.md`.

**Simplicity rationale:** G1 and G2 say stage text names roles, and the lens and its fallback list come from `models.json`. D2 keeps `-Model` as a manual override, and refuses it when `-Role` is set. Passing `-Model` therefore skips `lenses` and the candidate list.

`plan.md` still tells the lead to run `delegate.ps1 -Agent cursor -Profile review -Persona <persona> -Model <model>`. The HANDOFF how-to does the same. D7 updates `build.md`, `design-review.md`, `signoff.md`, `status.md`, and both SKILL files, and it closes the HANDOFF open item, without changing those two commands. Plan reviews would keep taking a model id from the lead, and a one-file swap would not apply to them. The same root problem the design opens with. Drop `-Agent` / `-Model` there and use the review default role, as D2 already specifies.

### 5. Nit — `gpt` added to the block list

**Affected scope:** D1 `blockedModelPatterns` (lines 156 and 163) and the non-goals (line 39).

**Simplicity rationale:** Today’s list is `claude` and `^auto$`, and the non-goals extend that Claude ban to `agy`. The sample also adds `gpt`. The test plan records that `agy models` lists GPT models. A block pattern is a family the one-file swap cannot select. Leave the list as the two patterns already in `models.json` until there is a decision to ban GPT.

### 6. Nit — temporary `worker-gemini` role

**Affected scope:** D8 (lines 216–220).

**Simplicity rationale:** D1 says role names are jobs. `worker-gemini` exists for two tasks during this feature’s own build, then has to be removed. D2 already allows `-Agent` and `-Model` on a manual run, which is enough to record time and tokens for those two tasks. The HANDOFF swappable-models item already defers benchmarking to a later step. Keep `roles` limited to the standing jobs.
