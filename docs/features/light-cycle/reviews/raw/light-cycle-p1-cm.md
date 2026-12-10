<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and following the reviewer instructions.


Reading the implementation plan and design reference for context.
Continuing to read the design doc's implementation plan and spot-checking repository references workers need.
## What this proposes

The plan implements the approved `light-cycle` design in four phases: extract shared repo/git/lock/merge helpers from `feature.ps1` into `WorkGuard.psm1` and teach `feature.ps1` new/finish/merge to respect open light cycles; add JSON schemas, `light-cycle.ps1` (cycle state + guarded merge), and a doctor permission rule; add criteria, review standards, `SKILL.md`, templates, and skill routing tests; then extend `bench.py` grouping and update README, CHANGELOG, and the manual test plan. Work is split into delegate-sized tasks with explicit `files`, `depends on`, and filtered Pester (or one-liner) commands. The lead—not workers—handles live-skill rollback after phase‑1 merges, HANDOFF, CUJ live trials, and the full test suite including host-only delegate tests.

## How the existing system works, per this document

Today `feature.ps1` holds git helpers, scope/path rules, feature locks, in-progress detection, sandbox test wrapping, and the only merge-into-`main` flow for features; `delegate.ps1` runs sandboxed workers and reviews and appends run metadata to `runs.jsonl`. `feature` is heavy (design, gates, plan); bare `delegate` has no enforced review, approval, or merge policy. Light-cycle will be a third skill: checklist + `files.json`, cross-family goldfish reviews, one user approval, worker on `fix/<name>` in a separate worktree while the user stays on `main`, recorded evidence in `.xagent/light-cycle/<name>/cycle.json`, sandbox-only tests, then a script-driven `--no-ff` merge with checks. Shared collision rules use `.xagent/work.lock`, per-cycle locks, `Get-OpenCycles`, and mutual refusal between open cycles and `feature.ps1 new`/`finish`.

---

### Findings

**1.**  
**Severity:** Major  
**Affected Scope:** Task `cycle-core` (`plan.md`, Phase 2 brief); design file 12 (`New-FakeRun`)  
**Discrepancy Description & Rationale:** `record` must match delegate logging: newest line in `runs.jsonl` for the repo path (case-insensitive) and `taskId`, then compare `model` (and related fields) to the summary. File 12 only says `New-FakeRun` writes “a `runs.jsonl` line” without field names or shape. The shape lives in `delegate.ps1` (e.g. `repo`, `taskId`, `model`, `agent`, …), not in the plan brief. A worker who only reads the plan and design could build a fake log line that passes schema tests but fails real `record` logic or misses edge cases the Pester tests assume.

**2.**  
**Severity:** Major  
**Affected Scope:** Task `workguard-move` (`plan.md` line 19), design file 1  
**Discrepancy Description & Rationale:** The brief ends module setup with “Export every function.” Design file 1 distinguishes moved **exported** helpers from private functions that move but stay internal. Read literally, “export every function” could mean exporting privates that `feature.ps1` never exported, changing the module surface and risking name collisions. The intended rule (export the listed public API plus `Enter-WorkLock` / `Exit-WorkLock` only) is implied by design file 1, not stated in the task brief.

**3.**  
**Severity:** Major  
**Affected Scope:** Task `cycle-core` imports line; design file 5  
**Discrepancy Description & Rationale:** The brief gives import paths as `../../feature/scripts/WorkGuard.psm1` and `../../delegate/scripts/Roles.psm1` without saying to resolve them from `$PSScriptRoot` the way `feature.ps1` does for `Roles.psm1` (`GetFullPath` + `Join-Path`). Workers are often told to mirror `feature.ps1`, but this task only shows bare relative strings. Invoking `light-cycle.ps1` from another working directory is plausible in tests and automation; unresolved imports are a common failure mode the brief does not rule out.

**4.**  
**Severity:** Major  
**Affected Scope:** Plan introduction (phase tests / phase 4); phase-level `Test:` rows vs per-task `Test` column  
**Discrepancy Description & Rationale:** The intro says phase tests 1–3 use `scripts/test.ps1` through `-SandboxRun`, and phase 4 runs the full suite while delegate tests need a host run “as in model-roles.” Per-task commands mostly invoke Pester or small one-liners directly, not `SandboxRun`. A worker who treats the phase-level `Test:` line as their gate may think they must run the whole runner inside the sandbox or hit delegate host failures. The split between worker task tests and lead phase gates is stated in the intro but easy to misread against the phase headers alone.

**5.**  
**Severity:** Nit  
**Affected Scope:** Task `cycle-schemas`; design “Cycle files” vs `files.schema.json`  
**Discrepancy Description & Rationale:** The brief says schema `primary` paths match `^[^*?\[\]]+$` and that `..`, trailing `/`, and slash rules are the script’s job. That matches the design, but a reader might expect JSON Schema alone to reject `foo/../bar` or `src/`. The plan does not repeat the one-line split (“schema = types/pattern; script = path rules”) in the schema task, so the first invalid fixture set might look wrong until they read “Path rules beyond the pattern…”

**6.**  
**Severity:** Nit  
**Affected Scope:** Task `doctor-rule`; `feature.Tests.ps1` ~3673  
**Discrepancy Description & Rationale:** The doctor task says the permission rule count becomes 3 when `skills/light-cycle/scripts/light-cycle.ps1` exists “in the real tree beside skills/feature.” That is clear for sequencing after `cycle-core`, but the test is coupled to the worker’s actual checkout layout, not a fixture repo. A worker in a partial worktree without that file might set `else 2` while the human expects 3 on the merged branch—the brief does not say “after your task’s dependencies, the file will exist in this worktree.”

**7.**  
**Severity:** Nit  
**Affected Scope:** Task `light-standards`; `light-checklist-standard.md` / `egm-lite` Section 2B  
**Discrepancy Description & Rationale:** The brief points at `skills/feature/egm/skills/egm-lite/SKILL.md` for adapted checklist/diff rubric structure but does not name section anchors beyond “Section 2B” and “Section 4B” in the diff case. A worker without the GoldfishContext file list still has repo access; the task assumes they will open `egm-lite` and two existing `*-standard.md` personas without naming example files (e.g. which persona to copy for format). Minor extra discovery work, not a missing design decision.

**8.**  
**Severity:** Nit  
**Affected Scope:** Task `cycle-test-merge`; `fake-delegate.ps1`  
**Discrepancy Description & Rationale:** The stop-and-report rule if a new fake mode is needed is good, but the brief does not enumerate existing `XAGENT_FAKE_SANDBOX` modes (`ran`, `timeout`, `environment-missing`, etc.). The worker must read `skills/feature/tests/fixtures/fake-delegate.ps1` to map design “Test outcomes” rows to modes. That file is standard in this repo but is not linked in the task `files` column (by design, since it must not be edited).

---

**Summary:** The plan is dense and aligned with the locked design; dependencies (especially `cycle-schemas` → `cycle-core` → `cycle-test-merge` → `light-skill` → `skill-routing`, and P1 before `feature-guard` / doctor) support build order. The paraphrase above matches the document’s intent. The highest-impact gaps for workers are unstated `runs.jsonl` record shape for fakes, ambiguous “Export every function” on the module move, and import resolution for `light-cycle.ps1` relative to how `feature.ps1` loads `Roles.psm1`. No Blockers: a worker with the design doc and repo can execute each task, with some discovery cost on the items above.
