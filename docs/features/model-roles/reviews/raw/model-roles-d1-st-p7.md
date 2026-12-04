<!-- persona: structural | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer persona for a read-only review.The task is a structural review of the feature spec. I'll map its headings and formatting against the specification standard.## Structural review: `docs/designs/model-roles.md` (lines 1–244)

Heading outline of the feature spec: one H1, then H2s Overview, The Problem, Goals, Non-Goals, Open Questions (H3 Decided), Probes, Critical User Journeys (H3 CUJ 1–4), Technical Plan (H3 Overview, H3 D1–D8, H3 Verification), Alternatives Considered. Levels step H1 to H2 to H3 with no skips. The probe table is a complete three-column table. The `text` and `json` fences both close. Lists use one bullet marker. There are no Markdown links in this range.

Mapped to the Feature Specification Standard: Problem Statement is The Problem; Goals and Non-Goals are the two H2s; Proposed Architecture is Technical Plan; Alternatives Considered is present, with a rejection rationale on each option. Those names match the other design specs in this repo. The remaining mandatory area is not present under either name.

### 1. Missing Risks & Mitigations

**Severity:** Blocker

**Affected scope:** Feature spec seam, after Alternatives Considered (line 243) and before Detailed Implementation Plan (line 245). No such heading exists anywhere in the file.

**Discrepancy:** The standard requires a Risks & Mitigations section so a reader can confirm failure modes, security implications, scalability limits, and mitigations. This spec has no H2 for that area (neither "Risks & Mitigations" nor "Risks and Mitigations"). The words "risk" and "mitigation" do not appear. Related material is scattered through The Problem (terms limits, quota), D-B (credential-file reading), D4 (terms guard), D5 and G6 (quota fallback), and Q3, Q5, and Q6. Those are design subsections and open items, not a register a reader can check against the standard. The pass bar for this standard includes confirming that major risks were addressed. This outline has nowhere to do that.

### 2. Open-question labels do not form a sequence

**Severity:** Nit

**Affected scope:** Open Questions, lines 46–48; probe P2, line 63.

**Discrepancy:** The section lists Q3, Q5, and Q6 only. P2 says "Answers Q2", and Q2 is not an item under Open Questions or Decided. Q1 and Q4 never appear. The answer text is in the table cell, but the question id it points at is not in the document.

### 3. Second heading titled Overview

**Severity:** Nit

**Affected scope:** `## Overview` (line 9) and `### Overview` (line 99).

**Discrepancy:** The H3 under Technical Plan is the architecture diagram, and it reuses the H2 title. The outline shows two sections named Overview.

### 4. Alternatives are not in the heading hierarchy

**Severity:** Nit

**Affected scope:** Alternatives Considered, lines 233–243.

**Discrepancy:** The section is one H2 and nine bullets. CUJ 1–4 and D1–D8 are each an H3, so they show up in the outline and can be cited by heading. The nine rejected options cannot. The mandatory section itself is present, and each bullet states a rejection rationale.
