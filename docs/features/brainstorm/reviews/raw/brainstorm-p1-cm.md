<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the build plan and referenced context for the review.


## Paraphrase

### What this proposes

The plan implements the locked brainstorm design in three phases. Phase 1 adds `delegate.ps1 -Mode brainstorm` (with `brainstorm.schema.json`, fake-agy behavior, and Pester coverage) as the only script change. Phase 2 adds the new `brainstorm` skill and delegate documentation, and updates `feature`’s design stage and router so approved concepts briefs under `docs/briefs/` feed into drafting; those two tasks can run in parallel after phase 1. Phase 3 updates cross-cutting docs, the test plan, HANDOFF, and `bench.py` so brainstorm lens runs group separately in usage reports. Junction setup, routing checks, bench usage on the host, and an end-to-end live trial stay with the lead at sign-off, not as worker tasks.

### How the existing system works, per this document

Today `delegate.ps1` runs read-only review lenses with `Mode: REVIEW`, document targets, standards, and `review.schema.json` for `agy`. The `feature` skill drafts design docs from chat via vendored `egm-draft` and does not read brainstorm output. The plan keeps that review path byte-for-byte while adding a parallel brainstorm path: concept task files, `Mode: BRAINSTORM`, no standard/harness paragraph, `brainstorm.schema.json`, and report handling without a `## Verdict:` rewrite. A separate `brainstorm` skill is meant to follow vendored `egm-brainstorm` with repo-specific delegation via `delegate.ps1`, write briefs locally then to `docs/briefs/` on approval, and hand off to `feature` when the user asks to design. Workers are Cursor agents in sandboxed worktrees; each task has a narrow PowerShell acceptance command; phase gates use `scripts/test.ps1` (`-Fast` in phases 1–2, full suite in phase 3).

---

## Findings

### 1

**Severity:** Major  
**Affected Scope:** Task `docs-report`, acceptance test vs task brief (`docs/HANDOFF.md`)  
**Discrepancy Description & Rationale:** The `docs-report` row lists `docs/HANDOFF.md` and the brief requires specific HANDOFF edits (README-refresh note about `feature-skill.md` footer, replacing “Next feature: a brainstorm stage” with done state plus junction, repointing `egm-lite`). The acceptance command only substring-checks README, CHANGELOG, test-plan, bench.py, and `feature-skill.md`. It never reads HANDOFF. Two workers could leave HANDOFF wrong or untouched while the task passes, which breaks the stated “files 8 to 13 exactly” outcome for file 12.

### 2

**Severity:** Major  
**Affected Scope:** Tasks `brainstorm-skill` and `feature-text`, acceptance tests vs task briefs  
**Discrepancy Description & Rationale:** Both phase-2 tasks say to implement design files “bullet by bullet” / full Technical Plan sections, but acceptance is a handful of `Contains(...)` checks on keywords (`lenses.txt`, `Status: Approved`, `Starting from a brief`, etc.). Those checks do not prove section order (e.g. “Starting from a brief” between “Starting from an existing doc” and “Draft”), lookup order, git one-path commit wording, resume/cleanup rules, council run ids, verbatim frontmatter description, or “three differences” for failed runs. Two reasonable workers could produce different skill/stage behavior that still passes tests, which conflicts with the review mandate to judge whether two workers would build the same thing.

### 3

**Severity:** Major  
**Affected Scope:** Task `feature-text`, acceptance test vs brief  
**Discrepancy Description & Rationale:** The brief requires “Name and create” to list `docs/briefs/` and `.xagent/brainstorm/` before proposing a name, plus “an adopted doc wins” in “Starting from a brief.” The test does not assert `.xagent/brainstorm/`, section placement, adopted-doc precedence, or the explicit `git -C <repo> add/commit` strings (only generic `docs/briefs/` and `Status: Approved`). A worker could omit resume/discovery behavior in “Name and create” or soften brief-vs-doc precedence and still exit 0.

### 4

**Severity:** Major  
**Affected Scope:** Task `docs-report`, acceptance test vs design file 8–10  
**Discrepancy Description & Rationale:** Design file 8 expects two specific “Brainstorm stage” → separate-skill pointer edits in `docs/designs/feature-skill.md`; the test only requires the substring `brainstorm.md`. Design file 10 expects distinct Added and Changed bullets under `[Unreleased]`; the test only requires `-Mode brainstorm` in CHANGELOG, which could be satisfied by a single line while other required lines are missing. The test does not prove design file 11’s “brainstorm” section includes routing check plus CUJ 1–4 checklist structure—only the word `brainstorm`.

### 5

**Severity:** Major  
**Affected Scope:** Plan intro vs design “Order and integration boundaries” (files 4 vs 1–3)  
**Discrepancy Description & Rationale:** The plan states “Deviations from the locked design: none intended,” but the design bundles `skills/delegate/SKILL.md` `-Mode` documentation (file 4) with the delegate script/schema/tests slice (step 1). This plan puts file 4 in phase 2 (`brainstorm-skill`) instead of phase 1. That is a deliberate reordering: after phase 1 merges, live delegate behavior can include `-Mode brainstorm` while the delegate skill table omits `-Mode` until phase 2 merges. Not necessarily wrong, but it contradicts “none intended” and the design’s numbered order; a lead following the design Order literally might split tasks differently.

### 6

**Severity:** Nit  
**Affected Scope:** Task `feature-text`, Depends on `delegate-mode`  
**Discrepancy Description & Rationale:** Design step 3 says `feature` changes (files 6–7) are independent of delegate/brainstorm skill work; brief format is fixed in the design. Making `feature-text` depend only on `delegate-mode` forces serialization without a file/interface dependency (feature edits do not call `-Mode brainstorm`). Parallelism is still valid with `brainstorm-skill` once phase 1 completes; the extra dependency only delays `feature-text` if phase 1 is slow, not a correctness bug.

### 7

**Severity:** Nit  
**Affected Scope:** Phase 1 intro, “files 2–5” wording  
**Discrepancy Description & Rationale:** Line 9 says “files 2–5” depend on phase 1’s command line. In the design numbering, file 2 (schema) is part of phase 1; files 4–5 are phase 2. A fresh reader may think five design files are blocked on phase 1, conflating design file numbers with phase 2’s files 4–5.

### 8

**Severity:** Nit  
**Affected Scope:** Task `delegate-mode`, worker brief density  
**Discrepancy Description & Rationale:** The `delegate-mode` brief is one long paragraph referencing design sections, line numbers (“today lines 866–877”), and “every test bullet of design file 3.” It is actionable if the worker reads `docs/designs/brainstorm.md`, but the Files column does not list that path—only implementation files. Repo read-only access makes the design reachable; the brief does cite it explicitly. Risk is inconsistent interpretation of ordering relative to “before `-TaskFile` is resolved” without re-reading the design, not a hard blocker given Pester is the real gate for phase 1.

### 9

**Severity:** Nit  
**Affected Scope:** Cross-cutting (plan intro, phase tests)  
**Discrepancy Description & Rationale:** The opening paragraph mentions `-SandboxRun`, Sandbox-tagged self-skip, and host full-suite approval. That context is not in the GoldfishContext block of this review task and is not explained in the plan body. For someone with only `plan.md`, *why* phase 3 uses the full `scripts/test.ps1` without `-Fast` is only implied by “as before.” The background in the review target paragraph supplies it; the plan alone slightly assumes harness knowledge.

---

## Summary judgment (orchestrator-facing)

**Order and file boundaries:** Phase boundaries match the main seams (script + tests → skills/feature text → docs/bench). Parallel `brainstorm-skill` / `feature-text` have no overlapping files. Phase 3 correctly depends on both phase-2 tasks. The file-4 ordering deviation from the design’s step 1 bundle should be acknowledged or reconciled with “none intended.”

**Tests vs tasks:** Phase 1 is well aligned: filtered Pester matches design file 3 and is a strong proof of `delegate-mode`. Phases 2–3 acceptance commands are weak relative to the briefs; they catch gross omissions but do not prove equivalence between two skilled implementations of the large skill/stage/doc edits.

**Same build from same briefs:** Phase 1 likely yes. Phases 2–3 likely no without relying on workers voluntarily following `docs/designs/brainstorm.md` beyond what strings the tests check.
