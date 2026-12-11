<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and following the reviewer instructions.


Cross-checking the locked design and plan structure for undefined references and worker-determinism gaps.
## What this proposes

The plan implements the locked **base-branch** design in five phases: extend schemas and read paths without writing `base` yet; add base resolution, off-checkout commits, `new -Base`, `resolve-base`, and the pre-push hook; retarget `finish`, `abandon`, status, reconcile, doc claims, and light-cycle to the resolved merge target; add undelivered detection, `deliver`, and `check-push`; then update skill prose, README/CHANGELOG, and a **main-literal** grep test (moved from design phase 3 to phase 5). Workers run scoped Pester filters per task; the lead runs broader phase gates via `delegate.ps1 -SandboxRun` and owns test-plan, HANDOFF, live CUJ trials, and a sign-off delegate suite run.

## How the existing system works, per this document

Today `feature` branches from and merges into `main`, so large multi-piece work has no first-class home. The design keeps `main` for shippable increments and introduces **base branches** where features are cut, finished, and status-scoped; only **`deliver`** merges a tested base tip into `main` with a trailer. Records gain optional `base` / cycle `target`; shared logic lives in **WorkGuard.psm1** (`Get-FeatureBase`, resolver, off-checkout commits, claims, undelivered detection); **feature.ps1** and **light-cycle.ps1** stop hardcoding `main` for merge targets. Phase 1 only adds fields and readers so legacy tests stay green until writers land in later phases.

---

### Findings

1. **Severity:** Major  
   **Affected Scope:** Phase 2 task **resolver** (`**resolver.**` brief); phrase “brief vote from `.xagent` copy”  
   **Discrepancy Description & Rationale:** The locked design names one brief copy explicitly: `.xagent/brainstorm/<name>/concepts_brief.md`, plus `docs/briefs/<name>.md` on checkout, `main`, and each recorded base tree. The plan says “`.xagent` copy” without that path or naming rule. Two workers could implement different vote sources (wrong subdirectory, wrong filename, or “copy” meaning a git tree) and still believe they matched the plan. The design is authoritative only if every worker opens it; the task brief alone is not enough to converge.

2. **Severity:** Major  
   **Affected Scope:** Phase 5 tasks **feature-prose** and **docs**; acceptance tests vs prose file lists  
   **Discrepancy Description & Rationale:** **feature-prose** edits multiple `SKILL.md` and `stages/*.md` files but its acceptance command only runs `scripts/test.ps1` over `skills/feature/tests` and `skills/light-cycle/tests`—nothing in that suite asserts that listed prose edits exist or match design files 8–13. **docs** changes `README.md` and `CHANGELOG.md` but is gated only by the full `scripts/test.ps1`, which does not validate changelog wording or README section content. Wrong or missing prose can pass task acceptance until **main-literal** or **cycle-prose** (Routing.Tests.ps1 only) catch a subset. A worker can mark **feature-prose** or **docs** done without the task test proving the task’s primary deliverable.

3. **Severity:** Major  
   **Affected Scope:** Phase 5 task **docs**; `Depends on` vs task `Test`  
   **Discrepancy Description & Rationale:** **docs** depends only on **feature-prose** and **cycle-prose**, not on **main-literal**, but its acceptance test is the full repository suite. After **main-literal** lands, that suite includes the main-literal Describe; if **docs** runs in parallel with **main-literal**, the docs worker hits failures unrelated to README/CHANGELOG. The plan does not state that **docs** should run after **main-literal** (or narrow the docs test to docs-only checks), so scheduling two workers “by the table” can block or confuse without a dependency edge that matches the test command.

4. **Severity:** Major  
   **Affected Scope:** Phase 3; parallel tasks **finish-abandon** and **doc-claims**  
   **Discrepancy Description & Rationale:** Both depend only on **new-base**, both modify `skills/feature/scripts/feature.ps1` and `feature.Tests.ps1`, and the plan allows two concurrent workers. The plan does not say to serialize them or assign non-overlapping regions. That is an orchestration/readability gap: the dependency graph suggests they can run together, but the file overlap guarantees merge conflicts unless the lead always runs one at a time (unstated in the plan).

5. **Severity:** Major  
   **Affected Scope:** Phase 4 task **undelivered** and **check-push**; “CUJ 4 sentence” / “CUJ 4 line”  
   **Discrepancy Description & Rationale:** **undelivered** requires status `contradictions` messages to use “the CUJ 4 sentence”; **check-push** requires stdout “with the CUJ 4 line” without quoting either string in the plan. The exact wording lives only in the design’s CUJ 4 narrative and hook section. Workers must copy text from elsewhere; paraphrasing would still pass filtered unit tests if assertions are loose. Inlining the exact string (or “match design §CUJ 4 Then / pre-push”) in the task brief would make two implementations byte-identical.

6. **Severity:** Major  
   **Affected Scope:** Plan-wide; “file N”, “site table row N”, “site 18”  
   **Discrepancy Description & Rationale:** Task briefs repeatedly say “per docs/designs/base-branch.md files 4, 5 and 7”, “file 1”, “site table rows 5–10”, “prose files of site 18”. The plan never states that **file N** means the numbered entries under the design’s “Target Files to Create/Modify” section, or that **site N** means the site table in the Technical Plan. A reader with only `plan.md` cannot map those pointers without opening the design and learning its numbering—fine for insiders, but not self-contained for the stated “expanded at build time” worker who might treat the task brief as complete spec.

7. **Severity:** Nit  
   **Affected Scope:** Line 5; `Check-in mode: on-problems`  
   **Discrepancy Description & Rationale:** The mode is recorded in the plan header but not defined (stop after each phase only on problems vs mandatory phase check-ins). Meaning lives in the feature skill/schema elsewhere; workers are unlikely to change behavior based on this line, but a plan-only reader cannot tell what it commits the lead to during the build.

8. **Severity:** Nit  
   **Affected Scope:** Opening paragraph; `delegate.ps1 -SandboxRun -Feature base-branch`  
   **Discrepancy Description & Rationale:** Phase gates are delegated to a script by name and flags only. What `delegate.ps1` is, where it lives, and what `-SandboxRun -Feature` implies are not defined in the plan. Acceptable as lead-only context per the same paragraph, but a naive reader cannot tell how phase tests differ from task Pester commands without external docs.

9. **Severity:** Nit  
   **Affected Scope:** Phase 3 task **finish-abandon**; Pester filter `feature.ps1 stage and gate*`  
   **Discrepancy Description & Rationale:** The task title and brief cover **finish** and **abandon** only (design site rows 2 and 7). The acceptance filter also runs Describe `feature.ps1 stage and gate`, which the brief does not assign work to. That is harmless as regression coverage but adds noise: a failing stage/gate test after unrelated changes could block this task without the brief explaining why that scope is included.

10. **Severity:** Nit  
    **Affected Scope:** Phase 2 task **deliver** (forward reference in Phase 4); `Invoke-DeliverSandboxRun` `-Base <sha>`  
    **Discrepancy Description & Rationale:** The deliver brief passes `-SandboxRun ... -Base <sha>` without noting that sandbox `-Base` is the **commit under test**, not the branch name used by `deliver -Base <b>`. The design disambiguates; the plan one-liner alone is easy to misread when implementing the delegate call signature.

---

**Overall:** Phase order and most task dependencies align with the design (including the documented main-literal move to phase 5). Code tasks tie behavior to design sections, export-list tests, and named Describes strongly enough that two careful workers with the design open should converge. The largest comprehension risks are shorthand (`.xagent` copy, file/site numbers), prose/docs tasks whose tests do not primarily prove prose, parallel edits to `feature.ps1`, and hook/contradiction copy that is referenced but not inlined in the plan.
