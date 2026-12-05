<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file for reviewer persona, instructions, and the target document.


## Paraphrase

### What this proposes

The document proposes a new standalone Claude Code skill, `brainstorm`, for shaping rough ideas before the existing `feature` skill writes a design doc. The skill follows vendored upstream `egm-brainstorm` flow: open-ended questioning, a user-confirmed hypothesis, then read-only “lens” runs via `delegate.ps1` in a new `-Mode brainstorm` (non-Claude models, `Mode: BRAINSTORM` in the prompt). The lead synthesizes lens output into a concepts brief (upstream section layout plus `Name:` and a lens-runs table), iterates with the user, and on approval saves the brief to `docs/briefs/<name>.md` on `main`. Later, `feature` can load that brief (or a local `.xagent` copy) so design drafting and `egm-draft` Step 6.1 reuse problem, goals, and alternatives without redoing discovery in chat. State is files only (concept files, reports, brief)—no `feature`-style `state.json`. Implementation is mostly new `skills/brainstorm/SKILL.md`, a `delegate.ps1` mode switch, Pester tests, and `feature` routing/design-stage updates.

### How the existing system works, per this document

Today, `feature` assumes the problem and approach are already clear and starts at design drafting (`stages/design.md` / vendored `egm-draft`). Rough ideas get “brainstormed” implicitly during drafting; formal lens critique happens only in design review on a full doc, and alternatives often never reach the brief. The repo vendors `egm-brainstorm` but does not route it; the installed plugin’s `/egm:egm-brainstorm` needs a slash command, uses Claude subagents for lenses, and writes briefs where `feature` does not look. Eight personas already support `IF Mode: BRAINSTORM`, but `delegate.ps1` always injects `Mode: REVIEW`, so brainstorm mode cannot run. `delegate.ps1` already provides review-profile runs with worktree, sandbox, `models.json` lens roles, and copied review output; `feature` already depends on `delegate` for design review. A prior idea of a brainstorm *stage* inside `feature` was rejected in favor of a separate optional skill.

---

## Findings

1. **Severity:** Major  
   **Affected Scope:** Goals (G2, G4), Technical Plan, Changes to `feature`, Alternatives — term **`egm-draft`**  
   **Discrepancy Description & Rationale:** The handoff depends on `egm-draft` concepts (“Context File”, Step 4, Step 6.1, brief-vs-draft reconcile) but the Terms section does not define what `egm-draft` is (skill text, stage file, or upstream package) or what “Context File” means in that workflow. A new reader can follow the file paths yet not know what the design stage will actually do with the brief beyond “pass it in.”

2. **Severity:** Major  
   **Affected Scope:** G2, Detailed Implementation Plan §4 — **`decision 001`**  
   **Discrepancy Description & Rationale:** The doc requires vendored EGM files to stay byte-identical “(decision 001)” and repeats that in the implementation plan, but nowhere in this document defines or points to decision 001. That is a project-specific governance constraint presented as already known.

3. **Severity:** Major  
   **Affected Scope:** Technical Plan — `delegate.ps1 -Mode brainstorm`; Architecture diagram; Lenses and runs (cleanup / `reviewFile`)  
   **Discrepancy Description & Rationale:** The flow says each lens produces a `reviewFile` that is “copied” to `.xagent/brainstorm/<name>/r<k>/<persona>.md`, but the document never defines what `reviewFile` is (path, naming, who writes it), or how the lead obtains it from a `delegate.ps1` run. Resume and CUJ 3 hinge on “report file exists”; without that link, the file-based state machine is underspecified for someone who only reads this design.

4. **Severity:** Major  
   **Affected Scope:** The concept file — **`GoldfishContext`**  
   **Discrepancy Description & Rationale:** Round `concept.md` must include “a GoldfishContext list only of repo files the user named,” but the doc does not define the `GoldfishContext` label, syntax, or how it is consumed in the task/delegate prompt. The lead is told not to guess files, yet the writable format is unstated.

5. **Severity:** Major  
   **Affected Scope:** Non-Functional Requirements — Cost  
   **Discrepancy Description & Rationale:** **`agy`** is mentioned as an alternative to Cursor for review runs with no definition or link. For a cost/privacy NFR, an undefined execution backend leaves ambiguity about what is being spent and where runs execute.

6. **Severity:** Major  
   **Affected Scope:** Finalize and handoff; Changes to `feature`; CUJ 1  
   **Discrepancy Description & Rationale:** **`feature.ps1 commit-records`** is relied on to commit only `docs/features/<name>/` when copying a brief into the feature tree, but this document does not describe what `commit-records` is (subcommand behavior, prerequisites, or failure modes). Off-`main` handoff assumes the reader already knows that machinery.

7. **Severity:** Major  
   **Affected Scope:** D5, Finalize, Implementation Plan §4 — **Council**  
   **Discrepancy Description & Rationale:** Council runs are optional via “`delegate`'s Council section” with run id `bs-<name>-c<k>` and a question file, but Council is not summarized here (purpose, steps, cost, or how it differs from a lens). A standalone reader cannot judge D5 or the council-on-request journey without opening another skill doc.

8. **Severity:** Major  
   **Affected Scope:** `delegate.ps1 -Mode brainstorm` — target heading  
   **Discrepancy Description & Rationale:** The injected heading includes **`FeatureConcept: brainstorm this`** with no explanation of what `FeatureConcept` denotes (protocol marker, persona instruction, or delegate convention). Implementers must infer intent when editing prompt assembly at line ~1105.

9. **Severity:** Major  
   **Affected Scope:** Resume (Technical Plan); CUJ 3 continuation trigger  
   **Discrepancy Description & Rationale:** Resume can target “the only folder under `.xagent/brainstorm/` without a committed `docs/briefs/<name>.md`.” The doc does not say how the lead determines “committed” (e.g. `git` check on `main`, file existence only, or user-supplied name). Ambiguity can cause wrong folder selection or duplicate brainstorms.

10. **Severity:** Major  
    **Affected Scope:** Detailed Implementation Plan §5 (`stages/design.md`) — **project mark**  
    **Discrepancy Description & Rationale:** The plan adds ending the design doc with “the project mark below,” but this design document does not include that mark or describe it. Someone implementing from `brainstorm.md` alone cannot complete that bullet without another source.

11. **Severity:** Major  
    **Affected Scope:** Lenses and runs — failed runs; CUJ 4  
    **Discrepancy Description & Rationale:** Failure handling defers to **`stages/design-review.md` "Failed reviewers"** without summarizing the ladder (retries, `-From`, “not run”) in one place here. CUJ 4 partially covers it, but the cross-reference is the authoritative path; a naive reader may miss required behavior if they do not open design-review.

12. **Severity:** Nit  
    **Affected Scope:** Terms — **`feature`** vs **`feature.ps1`**  
    **Discrepancy Description & Rationale:** The narrative alternates between the `feature` skill and `feature.ps1` (state, `new`, gates) without a one-line distinction (router skill vs PowerShell driver). Context usually disambiguates, but the relationship is never stated explicitly in Terms.

13. **Severity:** Nit  
    **Affected Scope:** Goals G1; Changes to `feature` — routing  
    **Discrepancy Description & Rationale:** Routing relies on a **`Must not fire`** row and skill “firing” on phrases, but the document does not explain how Claude Code skill matching/fire works. Acceptable for repo veterans; slightly opaque for a fresh reader validating G1.

14. **Severity:** Nit  
    **Affected Scope:** The Problem — plain-language rule  
    **Discrepancy Description & Rationale:** The doc cites **`docs/designs/feature-skill.md` G1** for the plain-language rule without restating the rule inline. The link helps owners of that doc; others only learn “against the plain-language rule” from context.

15. **Severity:** Nit  
    **Affected Scope:** Lenses and runs — `models.json`  
    **Discrepancy Description & Rationale:** Lens roles and “second candidate” / `-From 2` (CUJ 4) assume a **`models.json`** schema (`lenses`, ordered candidates) that is not sketched here. Fair if delegate is documented elsewhere, but brainstorm-specific readers only get paths, not the minimum schema needed to reason about failures.

16. **Severity:** Nit  
    **Affected Scope:** Architecture / delegate section  
    **Discrepancy Description & Rationale:** **`-TaskFile r<k>/concept.md`** vs harness **`.xagent/task-*.md`** (Verification / Pester) is easy to misread as one file. The design describes `concept.md` content well but does not explicitly state that delegate still generates a separate harness task file wrapping persona + mode + embedded concept—minor clarity gap for implementers of resume/copy steps.

---

Overall, the document connects problem, goals, CUJs, architecture, and implementation plan coherently; the paraphrase above is consistent with author intent. The largest comprehension gaps cluster around delegate I/O (`reviewFile`, task file vs `concept.md`), EGM/feature vocabulary (`egm-draft`, Context File, decision 001), and a few project-specific mechanisms (`GoldfishContext`, `agy`, Council, `commit-records`, project mark) that are named but not self-contained in this file.
