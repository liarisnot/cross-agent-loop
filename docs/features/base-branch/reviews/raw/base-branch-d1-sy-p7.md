<!-- persona: style | agent: cursor | model: glm-5.2-high -->
# Style Review Report — `docs/designs/base-branch.md` (lines 1–503)

## Summary

The document is on the whole dry, direct, and factual, and it clears the bar for a professional engineering design doc. The findings below are isolated editorial issues. No Blockers were found.

---

## Findings

### Major

**M1. Filler word "really" (line ~277, "Detecting a delivery that skipped deliver")**
- Severity: Major
- Affected Scope: Lines 277–278, section "Detecting a delivery that skipped deliver", first paragraph
- Style Rationale: "A base branch's first-parent chain runs back through the commit it was cut from into `main`'s own history, so 'chain commits that are in `main`' is true of every base branch from day one. The check therefore bounds the chain from below and looks only at the boundary between what `main` has and what it does not." — The phrase "from day one" is informal idiom that adds no information; the sentence is fully precise without it ("…is true of every base branch."). It reads as filler rather than signal. Recommend dropping "from day one".

### Nit

**N1. Informal "way out" (line ~235, "The off-checkout commit")**
- Severity: Nit
- Affected Scope: Line 235, step 3 of `commit-file`
- Style Rationale: "The way out is to run the same request from that worktree, where step 2 applies." — "way out" is conversational. Prefer a direct phrasing such as "To proceed, run the same request from that worktree, where step 2 applies." Minor, but it is the one colloquialism in an otherwise procedural spec.

**N2. "stale" hedging (line ~319, "Alternative E")**
- Severity: Nit
- Affected Scope: Line 319, "Alternative E: A remembered 'current base branch' in `.xagent/`"
- Style Rationale: "Rejected: it goes stale, is not in git, and differs between checkouts." — The three clauses are tight and objective; this is borderline. The verb "goes stale" is mildly colloquial versus "drifts" or "becomes inconsistent". Optional.

### Nit (Defensive Caveat — classify `KEEP`)

**N3. Round-2 provenance attributions (e.g., lines 333, 357, 369, 405, 413)**
- Severity: Nit (informational)
- Affected Scope: "Alternatives Considered" and a few body references, e.g., "Rejected in round 2 (design_critic, structural, implementation_readiness)" (line 333), "Rejected in round 2 (every lens)" (line 369), "Rejected in design review 1 (zoom_out)" (line 405), "Rejected in design review 1 (inventive_catalyst)" (line 413)
- Style Rationale: These are claims about the brainstorm/review process ("every lens found this", "every lens rejected it"). They are objective and verifiable against the brief's two lens rounds, so they are calibrated to evidence. Per the DROP|CALIBRATE|RELOCATE|KEEP scheme, these classify as `KEEP` — not reported as findings, only noted here for completeness. If the brief is ever removed as a citable artifact, these should narrow to "see brief, lens round 2".

### Nit

**N4. Synonym redundancy "first wins" (line ~185)**
- Severity: Nit
- Affected Scope: Line 185, "Done, shipped and base missing", last sentence
- Style Rationale: "When one feature appears in several places, the first wins: its `feature/<name>` tip, then a recorded base branch, then `main`." — Clear and not redundant. No change. (Reviewed for synonym redundancy; none found in this sentence.)

---

## Audit Vectors Summary

- **Hyperbole & Marketing Fluff:** None found. No "flawless", "revolutionary", "seamless" or unprovable capability claims.
- **Jargon & Buzzwords:** None found. All technical terms (`base branch`, `resolved merge target`, `off-checkout commit`, `recorded base branch`, `own commits`, `phase-boundary merge`, `as-built fold`, `gap check`) are explicitly defined in the Terms section or at first use.
- **Filler Words & Wordiness:** One instance — "from day one" (M1). The rest of the prose is consistently tight; even the dense parentheticals (e.g., site table rows 11, 15) carry load-bearing detail.
- **Subjective Quality Judgments:** None found. Design alternatives are rejected on objective grounds (drift, wrong answers, blocking, untracked state), not on taste.
- **Synonym Redundancy:** None found. Pairs like "behind and ahead", "briefs, features and unadopted docs" name distinct things, not restatements.
- **Defensive Caveats & Uncalibrated Claims:** The round/lens provenance attributions are calibrated to the documented two-round brief (`KEEP`). The explicit non-goals (lines 75–81) each name a concrete reader/operator decision (don't build an epic skill, don't track unbrainstormed ideas, don't detect reverted deliveries), so they are not blanket disclaimers. No `DROP`, `CALIBRATE`, or `RELOCATE` actions recommended.

---

## Verdict

One Major (`M1`, drop "from day one") and a handful of Nits. The document otherwise meets a Technical Copy Editor's standard for clarity, precision, brevity, and objective framing.
