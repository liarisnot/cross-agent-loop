<!-- persona: style | agent: cursor | model: composer-2.5 -->
Reading the design document and cross-checking claims against referenced code where calibration requires it.
Verifying line-reference claims and counting `main` literals in light-cycle for calibration.
## Style review: `docs/designs/base-branch.md` (lines 1–665)

Overall, the draft is strong engineering prose: dry tone, defined vocabulary, measurable goals, and few filler phrases. Findings concentrate on internal count mismatches, a few subjective lines, Alternatives-section noise, and implementation-plan boilerplate.

---

### Findings

**1. Severity: Major**  
**Affected scope:** G2 (Goals, ~line 57) vs Components table (~line 132) vs Site table (rows 14–16)  
**Style rationale:** The document uses three different counts for the same `light-cycle` change set (“four `main` uses,” “three `main` literals,” three site rows). A reader cannot tell whether the unit is behavioral sites or string literals in code. Today `light-cycle.ps1` has four distinct `main` literals (e.g. ~272, ~307, ~308, ~1284) while the site table groups two of them into row 15. **CALIBRATE** to one scheme (e.g. “three sites (four literals)” or “three sites”) and use it in G2, the Components row, and the site table intro.

**2. Severity: Major**  
**Affected scope:** Non-Functional Requirements → Security (~lines 482–486)  
**Style rationale:** The lead-in says the design adds **three** bounded input surfaces, but the list has **four** top-level bullets (`commit-file`, hook, branch names, trailer). The trailer bullet is partly trust modeling, not a fourth write path. Either renumber (“three surfaces plus one non-enforcement note”) or fold the trailer into an existing bullet so the count matches the list.

**3. Severity: Major**  
**Affected scope:** Verification Plan → Compatibility check (~line 663)  
**Style rationale:** The claim “the six existing features” is not self-evident. The repo currently has seven `docs/features/*/feature.json` records (including `base-branch` in `design-review`). **CALIBRATE** to the exact set (e.g. “seven features” or “six features already on `main`, excluding in-progress `base-branch`”) so the verification step is falsifiable.

**4. Severity: Major**  
**Affected scope:** Site table row 18 (~line 208) vs Risks & Mitigations (~line 497)  
**Style rationale:** Row 18 says prose is “checked by hand”; the risk row says a **grep** test plus site table covers missed `main` literals. Those two verification statements conflict. **CALIBRATE** row 18 to match the risk mitigation (automated allow-list grep plus targeted manual spot-check), or drop “by hand” if grep is the pass criterion.

**5. Severity: Major**  
**Affected scope:** Alternatives Considered → Alternative F (~line 341)  
**Style rationale:** “which is what the user needed” is a subjective user-intent claim, not a testable rejection reason. State the mechanical consequence only (repo-wide lock frees when a piece lands on its base branch) and drop the user-need assertion.

**6. Severity: Major**  
**Affected scope:** Alternatives L (~line 377) and Alternative X (~line 449)  
**Style rationale:** Under **Reason for Rejection**, opening with “Chosen in brainstorm round 1; rejected …” inverts the section label and buries the actual rationale (worktree vs plumbing; task-trailer bound). Split history (one line: “Initially chosen in round 1; superseded in round 2”) from the rejection reason, or move history to a short “History” sub-bullet so “Reason for Rejection” stays a single factual cons.

**7. Severity: Nit**  
**Affected scope:** Alternatives Considered → Alternative S (~line 419)  
**Style rationale:** “costs nothing on pushes of other branches” is slightly promotional. Prefer the measurable mechanism already stated elsewhere: the hook exits 0 without starting PowerShell when the push does not update `refs/heads/main`.

**8. Severity: Nit**  
**Affected scope:** Alternatives Considered → Alternative J (~line 364)  
**Style rationale:** “fall through the cracks” is idiomatic filler. “The brief stays outside git until manually committed” states the same con without metaphor.

**9. Severity: Nit**  
**Affected scope:** Open Questions (~lines 80–82)  
**Style rationale:** “None.” plus a process sentence (“every question … was decided”) reads closed to external readers who lack the brief. One line is enough: “None open; decisions are recorded in the approved brief Key Decisions.” Drop “by the author or by the lead from the lenses” unless the brief is cited as the sole authority.

**10. Severity: Nit**  
**Affected scope:** Overview (~lines 12–22) vs The Problem (~lines 46–52)  
**Style rationale:** The invisible hand-managed branch and `main`-only skills narrative appears twice with little new information. Trim Problem to deltas (git cannot record branch membership, second unguarded path into `main`, orphan docs) and avoid repeating the Overview setup.

**11. Severity: Nit**  
**Affected scope:** Alternatives Considered (~lines 305–473)  
**Style rationale:** The A–AB block is long relative to the rest of the doc; several entries restate Non-Goals (epic skill, backlog, remote-only bases, server enforcement) with only minimal pros/cons. For readers skimming the Technical Plan, consider collapsing near-duplicates to a short “also considered and aligned with Non-Goals” list and keeping full write-ups only where the rejection reason is non-obvious (ancestry, undelivered detection, off-checkout commit, hook timing).

**12. Severity: Nit**  
**Affected scope:** Detailed Implementation Plan → items 1–25 (e.g. ~lines 505, 533, 563)  
**Style rationale:** Every item repeats `**Type / Scope**: Script or schema.` even for `SKILL.md`, stage markdown, `README.md`, and `CHANGELOG.md`. The label is wrong for half the list and adds noise without semantics. Use one plan-level note on artifact types, or vary the label (`PowerShell`, `hook script`, `skill prose`, `Pester`, `repo doc`).

**13. Severity: Nit**  
**Affected scope:** Alternative H (~line 352)  
**Style rationale:** “for ever” is inconsistent with US-style “forever” used elsewhere in the repo’s English. Pick one spelling for the document.

---

### Items reviewed and not flagged

- Defined terms (**finish** / **deliver**, **done**, delivery trailer) are repeated deliberately for G9; not synonym bloat.
- Non-goals on hook as “local speed bump,” fail-open hook behavior, and non-detection of deleted bases/reverts are tied to operator decisions or explicit scope limits (**KEEP**).
- Goal pass criteria (tests, fixtures, trailer format) are generally measurable and aligned with the Technical Plan.
- Tone stays factual; no marketing superlatives or code-quality praise detected in the audited vectors.

---

### Summary

No Blocker-level style issues. **Major** items are fixable consistency problems (light-cycle `main` count, security bullet count, feature count in verification, prose verification wording) plus a few subjective or structurally confusing Alternatives lines. **Nits** are trimming duplicate overview/problem material, shortening the Alternatives appendix, and cleaning implementation-plan templates. The core plan sections (CUJs, site table body, off-checkout commit, deliver, undelivered detection) read as precise and implementation-ready prose.
