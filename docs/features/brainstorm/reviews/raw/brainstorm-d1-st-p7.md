<!-- persona: structural | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a structural review of the feature spec. I'll map its headings and formatting against the Feature Specification Standard.Structural review of `docs/designs/brainstorm.md` lines 1–266 (feature spec only). Compared with the Feature Specification Standard. Lines 267 onward were not audited.

## Outline

* H1, line 1: `` `brainstorm`: shape a rough idea into a concepts brief before design ``
* H2 Overview (9) → H3 Terms (22)
* H2 The Problem (37)
* H2 Goals (44)
* H2 Non-Goals (52)
* H2 Open Questions (62) → H3 Decided (66)
* H2 Critical User Journeys (CUJs) (74) → H3 CUJ 1–4 (76, 82, 88, 94)
* H2 Technical Plan (100) → H3 Architecture (102), `` `delegate.ps1 -Mode brainstorm` `` (131), The concept file (141), Lenses and runs (153), The brief (171), Resume (180), Finalize and handoff (184), Changes to `feature` (190), Installation (195), Verification (199)
* H2 Alternatives Considered (205) → H3 Alternative A–F (207, 215, 221, 229, 235, 243)
* H2 Non-Functional Requirements (251) → H3 Future Improvements (259)

Heading levels do not skip: every H3 sits under an H2. The fenced block at lines 104–127 is closed. The lens table at lines 155–163 has a four-column header and a matching separator. List markers in this range are `*` (the Overview steps at lines 15–18 are the only ordered list). These areas are present under recognizable headings: The Problem, Goals, Non-Goals, Architecture, Alternatives Considered. There are no Markdown links in lines 1–266.

## Findings

**1. Severity: Blocker**
**Affected scope:** After `## Non-Functional Requirements` (lines 251–255); the heading is absent from lines 1–266.
**Discrepancy:** The standard requires a Risks & Mitigations section whenever failure modes, security implications, or scalability limits apply, and it requires those to be named with their mitigations. This spec has no such heading. The words "risk" and "mitigation" do not appear. The H2 sequence follows the repo's other feature spec (`docs/designs/feature-skill.md`) through Non-Functional Requirements and then omits the `## Risks & Mitigations` section that spec places next. Cost, time, and privacy sit in the Non-Functional Requirements bullets (lines 253–255). Lens failure is a journey (CUJ 4, lines 94–98) and a retry procedure (lines 167–169), not a risk row with a mitigation and a remainder. The two-slot cap, public-repo commits, and resume-from-files behavior are the applicable limits, and they have no section that states the failure mode and the mitigation together.

**2. Severity: Major**
**Affected scope:** `### Future Improvements` (line 259), lines 257–264.
**Discrepancy:** Future Improvements is an H3, so the outline parents it under `## Non-Functional Requirements`. It is not a non-functional requirement. The thematic breaks at lines 257 and 265 treat it as its own section, and the next audited-out heading (`## Detailed Implementation Plan`, line 267) is an H2, which is the level this section needs if it is to sit with Overview, Goals, Alternatives Considered, and Non-Functional Requirements. The level is sequential (H2 then H3), and the parent is wrong. In `docs/designs/feature-skill.md` the same section is an H2 between Risks & Mitigations and the implementation plan.

**3. Severity: Major**
**Affected scope:** `## Alternatives Considered`, Reason for Rejection lines 213, 219, 227, 233, 241, and 249.
**Discrepancy:** Six alternatives are present, and each has Pros, Cons, and Reason for Rejection, so this is not a single-path spec. The standard still requires each rejection rationale to state a concrete trade-off and forbids attributing a rejection to a maintainer unless the rationale links their issue, discussion, or PR. Every Reason line says "Rejected by author" and none of them is a link. Lines 1–266 contain no Markdown links at all. Alternatives A–C do state a trade-off in the Reason line (lines 213, 219, 227). Alternatives D, E, and F do not: line 233 is only "Rejected by author (D1).", line 241 cites D3 and then notes that "Run all lenses" remains available, and line 249 cites D4 and a revisit condition. D1, D3, and D4 are plain text in `### Decided` (lines 68–72), not headings and not links, so the rationale does not point at a resolvable target. The trade-offs for D, E, and F exist only in the Cons bullets.

**4. Severity: Nit**
**Affected scope:** `## Open Questions` (lines 62–72).
**Discrepancy:** The H2 says the section is open questions. The body says none are open. The only child heading is `### Decided`, which holds D1–D5. Those are the identifiers the rejection lines cite, under a parent heading that describes unresolved questions. The outline label does not match the section.

**5. Severity: Nit**
**Affected scope:** Alternative B (line 215) and Alternative D (line 229).
**Discrepancy:** The six alternative subsections share the same three bullets. A (line 209), C (line 223), E (line 237), and F (line 245) each open with a lead sentence. B and D open directly on the Pros bullet. The subsection template is not symmetric.
