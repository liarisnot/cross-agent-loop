<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and following the reviewer instructions.


Reading the build plan and related reviewer context.
Cross-checking the plan against the locked design and repo state for gaps workers could interpret differently.
## What this proposes

The plan implements the locked brainstorm design in three phases: Phase 1 adds `delegate.ps1 -Mode brainstorm` (schema, Pester harness, delegate SKILL.md rows, including a planned `fake-cursor/index.js` change) and, in parallel, updates the feature skill’s design stage and router (`design.md` + `SKILL.md`). Phase 2 adds `skills/brainstorm/SKILL.md`, which documents how the lead runs lens delegates, synthesizes a brief, resumes rounds, and hands off to feature. Phase 3 updates docs, HANDOFF, CHANGELOG, test-plan, feature-skill design pointer, and `bench.py` grouping for `bs-` task IDs. Lead-only work (junction, routing smoke test, host Pester for delegate-mode, full suite at sign-off, live CUJ trial) stays outside worker tasks. Check-in mode for the feature is `on-problems`.

## How the existing system works, per this document

Workers run in sandboxed git worktrees without network or `agy`; delegate launches review or code workers via `delegate.ps1`, with review mode building persona-driven task files and optional standards. Feature skill stages drive design → review → plan → build; delegate is shared infrastructure. Tests are mostly Pester (`DelegateLaunch.Tests.ps1`, `feature.Tests.ps1`) plus `scripts/test.ps1` (`-Fast` drops `Slow`). Cursor launch tests self-skip inside the sandbox, so delegate-mode’s Cursor cases need a one-time host verification before merge. Parallelism is limited to two concurrent runs on non-overlapping files. Each task’s acceptance command is meant to be narrow; phase rows run the broader suite.

---

### Findings

1. **Severity:** Major  
   **Affected Scope:** `feature-text` task test command (plan.md table, line 16) and brief (lines 20–21)  
   **Discrepancy Description & Rationale:** The locked design’s file 7 requires both `"let's brainstorm X"` and `"brainstorm an idea for X"` on the Must-not-fire row. The acceptance script only asserts `brainstorm an idea for X` and `(that is the brainstorm skill)`, not `let's brainstorm`. Two workers could satisfy the test with a single phrase or an incomplete row while diverging from the design and weakening routing.

2. **Severity:** Major  
   **Affected Scope:** `feature-text` brief — frontmatter description (line 20)  
   **Discrepancy Description & Rationale:** The brief says to append the design’s quoted sentence to the frontmatter description after the feature-flag sentence. The test never checks for `let's brainstorm` in the description, nor the full appended sentence. A worker could edit only the table row and still exit 0.

3. **Severity:** Major  
   **Affected Scope:** `feature-text` brief — project mark under Draft (line 20); acceptance uses `which builds on Google` only  
   **Discrepancy Description & Rationale:** The brief requires the exact last line of `docs/designs/brainstorm.md` as the design footer. The test only requires a substring. Two workers could use a truncated or altered mark (wrong link, missing provenance comment removal) and pass acceptance.

4. **Severity:** Major  
   **Affected Scope:** `brainstorm-skill` frontmatter (lines 30–32); design file 5  
   **Discrepancy Description & Rationale:** The design requires frontmatter with exactly `name` and `description` (no `metadata`, no `disable-model-invocation`). The test rejects `disable-model-invocation` but does not fail on an extra `metadata` key or verify the description is the design’s verbatim string. Two workers could add keys or paraphrase the description while hitting substring checks (`egm-brainstorm`, `-From 2`, etc.).

5. **Severity:** Major  
   **Affected Scope:** `brainstorm-skill` task overall; acceptance test (line 30)  
   **Discrepancy Description & Rationale:** The brief requires implementing the Technical Plan’s concept file, lenses, brief, resume, and handoff sections “in full” and design file 5 “bullet by bullet,” but acceptance is a long list of `Contains` checks. Two reasonable workers could produce different wave rules, resume completeness logic, or handoff wording while all substrings match. The plan correctly defers CUJs to sign-off, but the per-task gate does not prove the stated “in full” requirement—only that keywords appear.

6. **Severity:** Major  
   **Affected Scope:** `delegate-mode` brief (line 18) vs acceptance Pester filter (line 15)  
   **Discrepancy Description & Rationale:** The brief states “Existing Describes must still pass unchanged,” but the mandated acceptance command filters to `brainstorm mode*`, `delegate parameter sets*`, `unsandboxed delegate*`, and `agy candidates*`—not the full `DelegateLaunch.Tests.ps1` file. A worker who runs only the acceptance command cannot verify that obligation; breakage in sandbox-tagged or other describes could slip until the phase `-Fast` gate or manual review. The brief and acceptance criteria disagree on what “done” means for regressions.

7. **Severity:** Major  
   **Affected Scope:** Plan summary — host verification (lines 3–4)  
   **Discrepancy Description & Rationale:** The intro requires `feature.ps1 verify -OnHost` with user approval before merging `delegate-mode`, but no task row documents the task id, the exact test command to quote, or that `-Quote` is mandatory. A reader who only opens the phase table would not know how to run the host gate. This is lead workflow, but the plan positions itself as the resumable breakdown; the host step is easy to omit without cross-referencing `feature` skill docs.

8. **Severity:** Nit  
   **Affected Scope:** `Check-in mode: on-problems` (line 5)  
   **Discrepancy Description & Rationale:** The value matches `feature.json` but is not explained or linked to `feature.ps1 checkin` / plan stage behavior. A naive reader of the plan alone cannot tell what changes at build time.

9. **Severity:** Nit  
   **Affected Scope:** Plan intro — “Phase tests run through -SandboxRun” (line 3)  
   **Discrepancy Description & Rationale:** Workers are not told in task briefs that their phase-level suite runs differ from local runs (skip reasons, host-only paths). The intro states it once; task files do not repeat why Cursor tests skip in the worker environment.

10. **Severity:** Nit  
    **Affected Scope:** `docs-report` acceptance (line 42) vs brief HANDOFF changes (line 44)  
    **Discrepancy Description & Rationale:** The brief requires replacing the brainstorm HANDOFF entry with done state and junction setup. Tests assert `skills/brainstorm`, `egm-lite`, and absence of `Next feature: a brainstorm stage`, but not junction instructions. Two workers could satisfy tests with inconsistent junction prose.

11. **Severity:** Nit  
    **Affected Scope:** `docs-report` — `docs/test-plan.md` checks (line 42)  
    **Discrepancy Description & Rationale:** Acceptance only requires the substring `CUJ 4`. The brief calls for a brainstorm section with routing check and CUJ 1–4 live-trial checklist. A minimal section could mention CUJ 4 once without the routing check or other CUJs and still pass.

---

Round 1 blockers (fake-cursor fixture, Describe placement, error chain, host verify, stronger string checks, file 4 in delegate-mode, parallel `feature-text`) appear addressed in this import. Remaining gaps are mostly **acceptance tests weaker than task prose** (especially `feature-text` and `brainstorm-skill`) and the **narrow delegate-mode Pester filter** versus the “all Describes must pass” instruction. No new **Blocker** surfaced for file boundaries or phase order: Phase 1 parallel tasks are disjoint, Phase 2 depends only on `delegate-mode`, Phase 3 depends on both prior code paths and uses the full suite as the integration gate.
