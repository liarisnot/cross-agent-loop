<!-- persona: structural | agent: cursor | model: grok-4.7-medium -->
I'll read the review task file and follow its reviewer instructions.The task is a structural review of the design document against the feature specification standard. I'll map the document's layout and compare it to that standard.The standard names required sections. I'll compare those headings to this document and check the design-stage template for the expected layout.## Structural review: `docs/designs/base-branch.md` (lines 1–503)

Heading outline is one H1, then H2 sections, then H3 only. No level is skipped. Required areas from the Feature Specification Standard are present under the design-template headings the feature skill requires (`skills/feature/egm/skills/egm-draft/references/design_doc.md`, via `skills/feature/stages/design.md`):

| Standard area | Heading in this document |
|---|---|
| Problem statement | `## The Problem` |
| Goals and non-goals | `## Goals`, `## Non-Goals` |
| Proposed architecture | `## Technical Plan (Architecture)` |
| Alternatives considered | `## Alternatives Considered` (A–AB) |
| Risks and mitigations | `## Risks & Mitigations` |
| Implementation section | `## Detailed Implementation Plan` |

H2 order in the file: Overview, The Problem, Goals, Non-Goals, Critical User Journeys (CUJs), Technical Plan (Architecture), Alternatives Considered, Open Questions, Non-Functional Requirements, Risks & Mitigations, Detailed Implementation Plan. CUJs use Given / When / Then. Both fenced blocks are closed. List markers are asterisks throughout. Internal anchors (`#site-table`, `#terms`, `#choosing-the-base-branch`, `#done-shipped-and-base-missing`, `#the-off-checkout-commit`, `#claims-and-adoption`, `#base-scoped-status`, `#the-pre-push-hook`, `#detecting-a-delivery-that-skipped-deliver`) match headings. `light-cycle.md#terms`, `brainstorm.md`, and `../briefs/base-branch.md` resolve.

### Finding 1

**Severity:** Major

**Affected scope:** `### Site table`, line 197 (row 11)

**Discrepancy:** The header is three columns (`#`, `Site (today)`, `New reference`). Row 11 has two cells. The closing pipe ends the site cell, and there is no new-reference cell. “unchanged” and the first-parent rule sit inside the site cell. Rows 1–10 and 12–18 keep the third column, so this row is the only broken border in the table.

### Finding 2

**Severity:** Major

**Affected scope:** `## Open Questions` (line 415)

**Discrepancy:** The design-template H2 order places Open Questions immediately after Non-Goals and before Critical User Journeys. Here it sits after Alternatives Considered, following the technical plan. The heading is spelled correctly and the body is “None.” The section is out of order, not missing.

### Finding 3

**Severity:** Major

**Affected scope:** `### Target Files to Create/Modify` (lines 440–495)

**Discrepancy:** The template’s file list is one H4 per file (`#### N. path (Create|Modify)`) with **Type / Scope** and **Proposed Changes**. This document stops at H3. Twenty-five files are an ordered list under four bold labels (`Scripts and schemas`, `Skill and stage prose`, `Tests`, `Docs`). Those labels are not headings, so the file targets are absent from the outline, and each bold line splits the ordered list. The labeled Type / Scope and Proposed Changes fields are not used.

### Finding 4

**Severity:** Major

**Affected scope:** `## Alternatives Considered` (lines 301–413)

**Discrepancy:** The template requires each alternative to be three bullets: **Pros**, **Cons**, and **Reason for Rejection**. All 28 entries (A–AB) are a single prose paragraph under an H3. Rejection text is present and gives a technical or scope trade-off, and none attributes a rejection to a maintainer without a link, so the Feature Specification Standard’s alternatives rule is met. The required internal layout is not.

### Finding 5

**Severity:** Major

**Affected scope:** `## Risks & Mitigations` (lines 427–436) and `## Non-Functional Requirements` (lines 419–425)

**Discrepancy:** The standard requires the specification to identify security implications and how they are mitigated. The risks table has six rows (wrong base, wrong merge direction, leftover worktree, hook after rollback, deleted base, missed `main` literal). Non-functional requirements cover compatibility, status speed, hook cost, no silent repair, and plain language. Neither section has a security call-out. Failure modes are listed. A scalability bound is listed (status on 30 records under 2 seconds; one `git cat-file --batch` per call). Security is the missing required slice.

### Finding 6

**Severity:** Nit

**Affected scope:** `### Target Files to Create/Modify`, items 10–13, 15, and 16–25 (lines 474–495)

**Discrepancy:** Items 1–9 and 14 end with a `Why:` rationale label. Items 10–13 (`design.md`, `build.md`, `signoff.md`, `status.md`), item 15 (`skills/light-cycle/SKILL.md`), and the test and doc items (16–25) omit that label, so the same list uses two formats.
