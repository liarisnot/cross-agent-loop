<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and following the reviewer persona instructions.


Reading the plan, round-1 review, and design doc for context.
Spot-checking plan references against the repo for accuracy and worker-facing gaps.
Checking a few more plan references for worker-facing gaps.
## What this proposes

The plan implements the locked `light-cycle` design in four phases: extract shared git, path, lock, in-progress, open-cycle, sandbox-test, and merge-abort helpers from `feature.ps1` into `WorkGuard.psm1`, then add refusal wiring in `feature.ps1` for open cycles and repo work locks; add JSON schemas, `light-cycle.ps1` (cycle state, record/approve/test/merge/stop/status), and an extra doctor permission rule; add criteria, two review standards, `SKILL.md`, templates, and routing tests plus edits to `feature` and `brainstorm` skills; finally extend `bench.py` grouping and update README, CHANGELOG, and the manual test plan. Work is split into thirteen delegate tasks with explicit dependencies, `files` lists, profiles, timeouts, and filtered Pester (or one-liner) acceptance commands. The lead—not workers—handles live-skill rollback after merges that touch junctioned skills, phase gates via sandboxed `scripts/test.ps1`, the host-only delegate suite at sign-off, HANDOFF, and CUJ live trials.

## How the existing system works, per this document

Today `feature.ps1` owns feature state, git helpers, scope/path matching, per-feature locks, in-progress detection, sandbox test wrapping, and the primary merge-into-`main` path for features; `delegate.ps1` runs sandboxed workers and reviews and appends structured lines to `runs.jsonl` outside the repo. `feature` is gate-heavy; bare `delegate` does not enforce review-before-work, recorded user approval, or a scripted merge policy. Light-cycle adds a third skill: a checklist and `files.json`, up to two cross-family goldfish review rounds, one user approval, a worker on `fix/<name>` in a separate worktree while the user stays on `main`, evidence in `.xagent/light-cycle/<name>/cycle.json`, sandbox-only tests, then a guarded `--no-ff` merge. Collisions are handled with `.xagent/work.lock`, per-cycle locks, `Get-OpenCycles`, and mutual refusal between open cycles and `feature.ps1 new`/`finish`.

### Round 1 fix check (plan-1.md)

The prior comprehension and implementation-readiness findings appear addressed in the current plan: `Resolve-Repository` / `Test-CachePath` deviations are explicit; `bench-groups` builds backticks with `chr(96)`; UTC `yyyy-MM-dd-ddTHH:mm:ssZ` is pinned on cycle tasks; D10 title rule, `nextRunId`, `Test-PrimaryPath` / `Test-GuardPath`, exact `files` paths, phase gates without `-Fast`, sign-off split (sandboxed feature + light-cycle suites plus host delegate run), `workguard-lock` split, worker/phase timeouts, CreateNew lock semantics, `New-FakeRun` placement and `runs.jsonl` field hints, schema `..` / trailing `/`, export-only-listed-functions, `$PSScriptRoot`-resolved imports, and the other listed nits are reflected in task briefs or the intro. I did not treat re-verification of each fix as new findings.

---

### Findings

**1.**  
**Severity:** Major  
**Affected Scope:** Plan introduction (`plan.md` line 3); deviations from locked design  
**Discrepancy Description & Rationale:** The intro says all three design deviations belong in “the as-built notes” but never names where that lives (for example `docs/features/light-cycle/as-built.md`, as `skills/feature/stages/signoff.md` describes for feature builds). A worker on `workguard-move` or the lead folding notes at sign-off must infer the repo convention or ask; the plan does not point to signoff or a path.

**2.**  
**Severity:** Major  
**Affected Scope:** Task `cycle-core` (`plan.md` line 43); subcommands `test` and `merge` before `cycle-test-merge`  
**Discrepancy Description & Rationale:** The brief tells the worker to ship `start`, `record`, `approve`, `status`, and `stop` while `test` and `merge` only “refuse `not implemented`.” It does not say which JSON envelope or exit code that refusal uses (the rest of the script uses exit 0 / 1 with `{ok: …}` per the design’s Output fields). A reasonable implementation could throw, return `ok: false` with varying `error` strings, or omit the subcommands from the dispatcher; `cycle-test-merge` tests assume consistent script behavior but this interim contract is unstated.

**3.**  
**Severity:** Nit  
**Affected Scope:** Plan introduction (`plan.md` line 3); live-skill rollback parenthetical  
**Discrepancy Description & Rationale:** The sentence tying rollback reruns to merges that touch `skills/feature` or `skills/brainstorm` lists “phase 1” alongside `doctor-rule` and `skill-routing`, but phase 1 tasks only change `skills/feature` (not `brainstorm`). A careful reader may wonder whether phase 1 also requires a brainstorm junction check; the intent is “any listed phase that edits those skill trees,” but the grouping is slightly misleading.

**4.**  
**Severity:** Nit  
**Affected Scope:** Plan introduction (`plan.md` lines 3–4); “asked of the user as in model-roles”  
**Discrepancy Description & Rationale:** Sign-off’s host delegate run is deferred to “model-roles” without a path (`docs/features/model-roles/plan.md`, `docs/test-plan.md` live checks, etc.). The design doc and repo contain that context; the plan alone does not link it, so a reader who has only `plan.md` may not know what “as in model-roles” entails beyond “host run once.”

**5.**  
**Severity:** Nit  
**Affected Scope:** Plan header (`plan.md` line 5); `Check-in mode: on-problems`  
**Discrepancy Description & Rationale:** Check-in mode is stated without defining it in the plan. It is recorded on the feature in `docs/features/light-cycle/feature.json` and explained in `skills/feature/SKILL.md` / `feature.ps1` schemas, not in this document. Harmless for workers who receive `feature.json`; slightly opaque for someone reading only the plan.

**6.**  
**Severity:** Nit  
**Affected Scope:** Task `doctor-rule` (`plan.md` line 47); `Get-DoctorPermissionRules` pattern  
**Discrepancy Description & Rationale:** The brief specifies the new rule’s text shape and existence check beside `feature`, and says “same style as the existing two rules,” but does not spell out that today’s rules are built from `$PSScriptRoot` → `../` (feature) and `../../delegate` with forward-slash script paths (see `feature.ps1` `Get-DoctorPermissionRules`). A worker can copy that function; the plan does not name the lookup pattern, only the outcome.

---

**Summary:** Round 2 does not surface new blockers: with `docs/designs/light-cycle.md`, the repo, and `feature.json`, each task brief is dense enough to implement, dependencies and per-task tests align with the intended build order, and round 1 gaps (export list, `runs.jsonl` hints, import resolution, doctor count 3 in worktree, etc.) are present in the current text. The remaining gaps are a missing path for as-built deviation notes, and an unstated interim contract for stub `test`/`merge` in `cycle-core`; everything else is minor wording or cross-doc pointers.
