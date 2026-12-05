<!-- persona: structural | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a structural review of the feature spec. I'll map its heading hierarchy and compare it to the specification standard.Cited section titles are part of the layout check. I'll verify the ones this spec treats as existing headings.The feature specification in `docs/designs/brainstorm.md` (lines 1–295) conforms to the Feature Specification Standard. There are no blockers and no majors. Heading levels nest in order, the mandatory areas are present, and the tables and code fence are well formed.

## Structure

The outline is one H1, then H2 sections, with H3 subsections only. No level is skipped.

| Lines | Heading |
|---|---|
| 1 | `# `brainstorm`: shape a rough idea into a concepts brief before design` |
| 9, 22 | `## Overview` / `### Terms` |
| 37 | `## The Problem` |
| 44, 52 | `## Goals`, `## Non-Goals` |
| 62 | `## Decisions` |
| 73–93 | `## Critical User Journeys (CUJs)` / `### CUJ 1`–`### CUJ 4` |
| 99–205 | `## Technical Plan` / `### Architecture` through `### Verification` |
| 211–261 | `## Alternatives Considered` / `### Alternative A`–`### Alternative G` |
| 269 | `## Non-Functional Requirements` |
| 277 | `## Risks and Mitigations` |
| 288 | `## Future Improvements` |

Against the standard’s required areas: the problem is `## The Problem`; goals and non-goals are two H2s; architecture is `### Architecture` under `## Technical Plan`; alternatives are `## Alternatives Considered` (A–G, each with Pros, Cons, and Reason for Rejection); risks are `## Risks and Mitigations`. Rejection lines name the author or the lead and state a technical or scope trade-off. They do not attribute a rejection to a maintainer, so the rule that requires an issue, discussion, or PR link is not triggered. There are no Markdown links in this range. Both tables have matching column counts, and the `text` fence at lines 103–126 is closed. The rule at line 294 is the boundary before `## Detailed Implementation Plan` (line 296), which is outside this review.

## Findings

**1. Severity:** Nit  
**Affected scope:** `## Technical Plan` (line 99) and `### Architecture` (line 101)  
**Discrepancy:** The standard treats Proposed Architecture as a primary area, peer to the problem, goals, alternatives, and risks. Here that area is the first H3 under `## Technical Plan`, at the same rank as `### Installation` and `### Verification`. The H2 does not say Architecture. Nesting is still H2 then H3, and the diagram plus the component paragraph at lines 103–128 are there. This is title and rank, not a missing section.

**2. Severity:** Nit  
**Affected scope:** `## Risks and Mitigations` (line 277)  
**Discrepancy:** The standard’s label is `Risks & Mitigations`. This heading spells out “and”. The section is present and the table is valid (Risk, Mitigation, What remains). Nothing in lines 1–295 links to the heading, so the conjunction does not break an anchor. A search or link written to the standard’s wording will not match this title.

**3. Severity:** Nit  
**Affected scope:** Lines 275 and 288–294, between `## Non-Functional Requirements` and `## Future Improvements`  
**Discrepancy:** The only horizontal rule inside the specification body sits directly above `## Risks and Mitigations`. The other in-scope H2s are not separated that way. The next rule is after `## Future Improvements`, at the implementation-plan boundary. Risks, a required section, is visually grouped with Future Improvements and split off from the problem, goals, technical plan, and alternatives.

**4. Severity:** Nit  
**Affected scope:** `### Alternative D` (lines 237–243) and `### Alternative G` (lines 261–267)  
**Discrepancy:** Alternatives A–C, E, and F are one rejected option per H3, with one Pros, Cons, and Reason set. D puts two rejected homes (local only, and `docs/designs/`) in one H3, and the Pros and Cons have to label which home they mean. G’s title is the whole schema decision, including the path that was accepted (one `report` field). The three weighed shapes are inline labels, not subheadings, so the outline does not list the rejected options. The first sentence of G does say which path was chosen.

**5. Severity:** Nit  
**Affected scope:** `### Lenses and runs`, line 171  
**Discrepancy:** The lens catalog above this line is a four-column table, and the launch announcement below it is a single sentence. Between them, run-id grammar, the name-length rule, the two-slot rule, slot-wait behavior, retry and `not run` recording, and cleanup are one paragraph. Those are separate rules. The paragraph is closed and the backticks balance. It does not match the list and table layout used for the same kind of rules elsewhere in the technical plan.

**6. Severity:** Nit  
**Affected scope:** `## Decisions` (lines 64–66) and `### delegate.ps1 -Mode brainstorm` (lines 134–138)  
**Discrepancy:** The Decisions intro is followed by two blank lines, then the D1–D5 list. The `-Mode brainstorm` change list has a blank line between the third bullet (line 136) and the fourth (line 138). Markers stay `*`, and both lists still parse as lists. The extra blanks are the only breaks in list spacing in this range.
