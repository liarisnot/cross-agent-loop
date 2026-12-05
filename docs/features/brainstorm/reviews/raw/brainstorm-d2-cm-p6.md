<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
## Paraphrase

### What this proposes

The document specifies a new standalone Claude Code skill, `brainstorm`, that sits before formal feature design. It guides the user with questions until a short confirmed hypothesis exists, then runs read-only “lens” critiques through `delegate.ps1` in a new `brainstorm` mode (non-Claude models, BRAINSTORM persona sections). The lead synthesizes lens output into a concepts brief (upstream’s five-part structure plus name, status, lens-run table, and dropped findings), iterates with the user, and on approval can commit the brief to `docs/briefs/<name>.md` on `main`. Later, `feature` can pick up that brief as context for `egm-draft` instead of re-asking for problem and goals. The design rejects folding brainstorm into `feature` as a stage, rejects Claude subagents for lenses, and adds `-Mode brainstorm` to `delegate.ps1` plus routing and design-stage hooks in `feature`.

### How the existing system works, per this document

`feature` is the skill that moves a named feature from design through to `main`, with `feature.ps1` as the sole writer of feature state; its design stage follows vendored `egm-draft` and assumes the problem and approach are already clear. Design review and similar work use `delegate.ps1` with `-Profile review`, which runs Cursor or `agy` in a read-only sandbox worktree, wraps a task file with a persona and `Mode: REVIEW`, and returns JSON including a `reviewFile` path. Personas and model roles come from `models.json`; today brainstorm mode cannot run because the script always writes `Mode: REVIEW`. The repo vendors EGM byte-identically (decision 001) and adapts only via local skills and stages. The installed plugin’s `/egm:egm-brainstorm` is a poor fit here because it requires a slash command and uses Claude subagents for lenses.

---

## Findings

### 1
**Severity:** Major  
**Affected scope:** Technical Plan → “Changes to `feature`” (lines 195–199) vs Detailed Implementation Plan → item 6 `stages/design.md` (lines 354–360)  
**Discrepancy:** The technical plan only describes brief lookup, “Starting from a brief,” and `SKILL.md` routing. The implementation plan adds an unrelated “Draft” change: replace the template’s `*Drafted with EGM*` footer with a fixed cross-agent-loop project mark. That footer change is not in goals, CUJs, or the technical plan’s feature section, so a reader following only the spec (lines 1–295) would miss a committed behavior change to every new design doc.

### 2
**Severity:** Major  
**Affected scope:** Throughout (`egm-draft` Step 1, Step 4, Step 6.1; Terms → `egm-draft`; Goals G4)  
**Discrepancy:** The brief’s integration depends heavily on `egm-draft` steps (confirm from context file, alternatives from brief, reconcile draft vs brief), but those steps are never summarized inline—only step numbers and short phrases. A fresh reader cannot tell what Step 6.1 actually requires the lead to do (diff headings, narrative check, gate, etc.) without opening the vendored skill, so the handoff contract from brief → design is under-specified in this document alone.

### 3
**Severity:** Major  
**Affected scope:** Lenses and runs (line 171); Failed delegate runs (line 171); CUJ 4 (lines 93–97)  
**Discrepancy:** Failure handling is delegated to `skills/feature/SKILL.md` “Failed delegate.ps1 runs” and `stages/design-review.md` “Failed reviewers” without summarizing that ladder here (beyond brainstorm-specific twists). The doc states brainstorm uses `.not-run.md` instead of `feature.ps1 decision`, but `feature.ps1 decision` is not defined in the Terms section, so a naive reader cannot understand what was intentionally avoided or how design-review failures normally work.

### 4
**Severity:** Major  
**Affected scope:** `delegate.ps1 -Mode brainstorm` (lines 130–141); Verification / Pester (lines 207, 326–327)  
**Discrepancy:** `standards.json` and “Target Standard” are central to review mode (including tests that `zoom_out` has a default standard that brainstorm must skip), but neither `standards.json` nor what a “standard” document is (path, role in grading) is defined in Terms or overview. The text says standards “grade documents, not ideas,” which helps, but an implementer reading only this doc still lacks a minimal definition of the standard mechanism being disabled.

### 5
**Severity:** Major  
**Affected scope:** Goals G2; Technical Plan architecture (lines 107–108); Implementation Plan item 5 (lines 344–348)  
**Discrepancy:** G2 requires following vendored `egm-brainstorm` steps in order with departures listed in the new skill file. This design doc lists difference bullets at a high level but does not state upstream’s step list or phase names. Self-containment relies on opening `skills/feature/egm/skills/egm-brainstorm/SKILL.md`, which contradicts the instruction to treat this document as the audit target; “Step 2” / “Step 4” references are opaque without that file.

### 6
**Severity:** Major  
**Affected scope:** Terms → GoldfishContext (line 31); The concept file (lines 147–155)  
**Discrepancy:** GoldfishContext is defined only as a headed list of repo paths and “format as in `stages/design-review.md`.” No example line or rules (optional sections, paths relative to repo root, etc.) appear in this document. Because the lead may omit GoldfishContext entirely, lenses are told to search the repo themselves—but any lead that does add context has no self-contained format spec here.

### 7
**Severity:** Nit  
**Affected scope:** Resume (line 187)  
**Discrepancy:** Resume says to read the brief and the “latest `r<k>/` folder” but does not define how to choose latest (highest numeric `k`, modification time, or incomplete round only). A careful implementer may guess, but the rule is unstated.

### 8
**Severity:** Nit  
**Affected scope:** CUJ 2 (lines 81–85)  
**Discrepancy:** The **Then** clause says the brief is committed to `docs/briefs/<name>.md` on `main`, while the **Given** does not say the user is on `main`. The parenthetical about other branches clarifies later, but the CUJ reads as if approval always implies that commit, which conflicts with Finalize and handoff (no commit off `main`).

### 9
**Severity:** Nit  
**Affected scope:** The Problem (line 40); Alternatives B (line 226)  
**Discrepancy:** `scratch/` is where the plugin brief may land, but `scratch/` is not defined (directory convention, gitignored or not). Minor for repo outsiders inferring why `feature` does not look there.

### 10
**Severity:** Nit  
**Affected scope:** Lenses and runs (line 171); Risks table (line 283)  
**Discrepancy:** `quota stop:` is treated as a retryable condition like design review, with no inline explanation of what delegate emits or what “quota stop” means for the user. Fair as operational detail if the referenced sections define it, but this doc alone does not.

### 11
**Severity:** Nit  
**Affected scope:** Installation (lines 201–203); Implementation Plan item 5 (lines 341–342)  
**Discrepancy:** Path resolution lists `${CLAUDE_PLUGIN_ROOT}/`, `~/.gemini/config/plugins/egm/`, etc., without defining when each applies or what “plugin root” is in a junction-only install. The junction paragraph helps for the author’s setup; multi-layout resolution remains assume knowledge carried from `feature`’s skill file.

### 12
**Severity:** Nit  
**Affected scope:** Overview (line 11); `stages/design.md` (many references)  
**Discrepancy:** `stages/design.md` is never glossed as “the `feature` skill’s design-stage playbook.” Context makes it inferable, but the first mention could use a half-sentence for zero-context readers.

---

**Summary:** The document is strong on terms (`delegate`, lens, brief, D1–D5, CUJs, delegate brainstorm behavior) and on architecture. The largest comprehension gaps are **split spec vs implementation plan** (design-doc footer), **vendored `egm-brainstorm` / `egm-draft` steps referenced by number without inline summary**, and **failure/standard machinery defined only by pointer** to other repo files. No section blocked a full paraphrase of intent; issues are linkage and self-containment, not incoherence of the overall proposal.
