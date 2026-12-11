<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and target document to produce the review report.


Checking cross-referenced terms in `light-cycle.md` and scanning for project-specific concepts the design assumes without definition.
**What this proposes**

The design adds **base branches**: long-lived local branches (for example `auto-reviewer`) where related features and approved briefs live without each piece needing to be shippable on its own. The `feature`, `brainstorm`, and `light-cycle` skills stop hard-coding `main` as the only integration point: new features record an optional `base` in `feature.json`, branch from that base, and `finish` merges back into it. `brainstorm` commits approved briefs onto the chosen base even when the user’s checkout is a feature branch, using a temporary worktree (**off-checkout commit**). **Base-scoped status** lists briefs, features, and unadopted design/brief files on that branch. When an increment is ready, **`deliver`** runs the test suite on the base tip and merges the base into `main` with an `Xagent-Delivery` trailer; hand merges that skip that path are reported by reconcile and blocked on push by a **pre-push** hook. Features that stand alone still use `main` as today.

**How the existing system works, per this document**

Today every **feature** is cut from `main` and **`finish`** is the path into `main`, with sign-off required and skills (**status**, **reconcile**, the **one-active-feature lock**) treating `main` as the canonical place for briefs and `docs/features/`. **Large multi-piece work** has no first-class home: pieces either land on `main` unfinished or sit on hand-managed branches the skills do not see. **`light-cycle`** already provides a second guarded path into `main` for small fixes. Git ancestry is unreliable for “which feature belongs on which integration branch,” so membership must be **recorded** (`base`, brief `Base:` lines). Shared behavior lives in **`WorkGuard.psm1`** (lock, in-progress checks, merge helper) used by **`feature.ps1`** and **`light-cycle.ps1`**.

---

### Findings

1. **Severity:** Blocker  
   **Affected Scope:** Site table — “recorded base branch” / `Get-RecordedBaseBranches` (lines ~195); term **candidate branch** (lines ~141, ~195)  
   **Discrepancy Description & Rationale:** The doc defines which *records* to read on a branch (feature tips’ `base`, brief `Base:`, `feature.json` on each branch) but never defines how to **enumerate the branches to scan**. “Every candidate branch itself” is circular with “recorded base branch,” and **candidate branch** is not defined anywhere. A brief-only base (called out in tests) has no `feature.json` on a `feature/*` tip yet, so a reader cannot derive a unique algorithm (for example: all `refs/heads` except `main` / `feature/*` / `fix/*`, closure over `base` fields, etc.) without guessing.

2. **Severity:** Major  
   **Affected Scope:** Choosing the base branch, step 2 (line ~141); cross-link to [Reading from the base branch](#reading-from-the-base-branch)  
   **Discrepancy Description & Rationale:** Step 2 says the brief’s `Base:` line may be read from `.xagent/brainstorm/<name>/` or “from a candidate branch” and points at **Reading from the base branch**. That section only covers design-doc existence checks and design-stage brief reads via `git show <base>:…`; it does **not** explain how `resolve-base` discovers or reads a brief’s `Base:` line from a branch. The link sends the reader to the wrong place.

3. **Severity:** Major  
   **Affected Scope:** Terms — delegation to `light-cycle.md#terms` for **lens** (line ~33)  
   **Discrepancy Description & Rationale:** **Lens** is listed alongside terms defined in `light-cycle`’s Terms section, but **`light-cycle.md` Terms do not define “lens”** (only casual uses elsewhere). A fresh reader following the link still lacks a definition for a word used in adoption and alternatives (for example “brainstorm lenses”).

4. **Severity:** Major  
   **Affected Scope:** Throughout — **`brainstorm`** skill; **`reconcile`**  
   **Discrepancy Description & Rationale:** The design centers **`brainstorm`** (brief approval, `Base:` / `Source:`, off-checkout commit, adoption step) and **`reconcile`** (undelivered-base, merge-in-progress, sign-off checks) but neither is briefly defined nor linked (unlike `light-cycle` Terms). Software engineers know “reconcile” in general, but here it is a specific **`feature.ps1` subcommand** with contradiction kinds; without SKILL.md or a one-line gloss, prerequisites are assumed.

5. **Severity:** Major  
   **Affected Scope:** Goals G2 (line ~46); site table rows 5, 6, 12, 13; implementation plan items for `build.md` / `signoff.md`  
   **Discrepancy Description & Rationale:** **Phase-boundary merge**, **drift range**, **rule-file diff**, and **as-built fold** are load-bearing for G2 and the site table but are never sketched in this document (only named). Meaning lives in existing stage files; the design does not link to them or give a one-sentence definition each, so the doc does not stand alone for someone who has not read those stages.

6. **Severity:** Major  
   **Affected Scope:** Site table row 11 (~186); tests mentioning task-trailer / phase-boundary behavior (~460)  
   **Discrepancy Description & Rationale:** Row 11 argues that merging the base branch into a feature does not pollute **`Get-XagentMergedTaskIds`** because the scan follows first parents of `feature/<name>`. **`Get-XagentMergedTaskIds`**, **`feature(<name>): start`**, and “task trailers” are not defined or linked here. The safety property is important but opaque without the existing task-trailer machinery.

7. **Severity:** Major  
   **Affected Scope:** Claims and adoption (lines ~233–235)  
   **Discrepancy Description & Rationale:** Unadopted routing uses “**implementation section by the existing gap check headings**” but this design does not state what those headings are (or point to `stages/design.md`, where they are listed). Adoption behavior is specified in terms of an external check the reader has not been given.

8. **Severity:** Major  
   **Affected Scope:** Site table row 8 (~183); implementation plan `reconcile` (~436)  
   **Discrepancy Description & Rationale:** Reconcile **merge-in-progress** today runs “only when on `main`”; the new rule is “when on `main` or on the feature’s base.” The doc does not say what merge-in-progress means in reconcile output or why the checkout branch matters. Implementers must infer from unstated `feature.ps1` behavior.

9. **Severity:** Nit  
   **Affected Scope:** Deliver step 5 (line ~245); `delegate.ps1 -Base`  
   **Discrepancy Description & Rationale:** The document uses **base branch** for integration branches throughout, but sandbox invocation uses `-Base <sha>` for a **commit SHA**. Correct technically, but easy to misread as branch name without an explicit “here `Base` is the tested commit, not the branch name.”

10. **Severity:** Nit  
    **Affected Scope:** Claims and adoption (line ~235); Technical Plan subcommands (lines ~114–115)  
    **Discrepancy Description & Rationale:** Adoption flow calls **`feature.ps1 commit-records`** to move review files, but **`commit-records` is not listed** among the new subcommands (`resolve-base`, `commit-file`, `deliver`, `check-push`). Readers may wonder whether it is new, renamed, or existing-only.

11. **Severity:** Nit  
    **Affected Scope:** Done rule when base is missing (lines ~158–161)  
    **Discrepancy Description & Rationale:** Signed-off + base missing + “branch is ancestor of **main**” ⇒ **done** is a subtle edge case (delivered then base deleted). One line of user-visible status wording or an example CUJ would reduce misread as “still deliverable from base.”

12. **Severity:** Nit  
    **Affected Scope:** Non-Functional Requirements — plain language (line ~404)  
    **Discrepancy Description & Rationale:** NFR says the user never types script flags, while the Technical Plan and CUJs are CLI-oriented (`feature.ps1 deliver`, `-DryRun`, etc.). The lead maps speech to commands; saying that once in Overview or NFR would align voice-first goals with the implementation surface.

---

**Overall:** The narrative (problem, goals, CUJs, deliver/hook/off-checkout commit) is strong and the local **Terms** block is helpful. The largest comprehension risk is **`Get-RecordedBaseBranches` / candidate branch enumeration** (Blocker). Several other gaps are fixable with short inline definitions, correct cross-links (`resolve-base` brief read, gap-check headings, phase-boundary / as-built), and a **`brainstorm` / `reconcile` / task-trailer** pointer or glossary line.
