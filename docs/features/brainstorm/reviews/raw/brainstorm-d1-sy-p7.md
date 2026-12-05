<!-- persona: style | agent: cursor | model: glm-5.2-high -->
# Style Goldfish Review — `docs/designs/brainstorm.md` (lines 1–266)

Mode: REVIEW. Standard: none supplied (so the style-standard audit vector is a no-op).

Overall the document is tight, factual, and well-calibrated. Spot-checks against the repo confirm the load-bearing claims: the `Mode: REVIEW` literal is at `delegate.ps1:1105`; the `-TaskId` pattern `^[a-z0-9][a-z0-9-]{0,48}$` (49-char cap) is at `delegate.ps1:66`; the "Never use a Claude model for a worker or a goldfish" rule is at `skills/feature/SKILL.md:225`; eight of nine personas (all but `drift_report`) carry an `IF Mode: BRAINSTORM` section; `feature.ps1`'s 12-char cut is at line 1309; `Invoke-CommitRecords` commits only `docs/features/$FeatureName`. No hyperbole, no jargon/buzzword filler, no synonym redundancy, no marketing fluff. Findings below are all Nits.

---

## Findings

### Nit 1 — Run-id name-length arithmetic is off by one
**Affected Scope:** "Lenses and runs", line 168 (`Run id: bs-<name>-r<k>-<code>, with the full <name> (at most 41 characters, within delegate.ps1's 49)`).

**Style Rationale (CALIBRATE):** The fixed overhead of `bs-<name>-r<k>-<code>` with a single-digit `<k>` and the 2-char lens codes used in the table (`zo`, `dc`, `ic`, `cm`, `st`, `ir`, `cd`) is 9 characters: `bs-` (3) + `-r1-` (4) + code (2). Within the verified 49-char `-TaskId` cap (`delegate.ps1:66`), that leaves 40 characters for `<name>`, not 41. A 41-char name would produce a 50-char id and fail the validator. Recommended action: **CALIBRATE** to "at most 40 characters" (or state the arithmetic so a reader can re-derive it).

### Nit 2 — "the two or three objections that matter most" is a subjective frame on a mechanical step
**Affected Scope:** CUJ 1, "Then" bullet, line 89.

**Style Rationale (CALIBRATE):** "matter most" reframes the synthesizer's documented job (`synthesizer.md`, BRAINSTORM: deduplicate and rank by severity) as an opinion. Severity ranking is mechanical, not a judgment of what "matters." Recommended action: **CALIBRATE** to "ranks the most severe objections" or "the highest-severity objections."

### Nit 3 — Goal referenced by a name that does not appear in the Goals section
**Affected Scope:** Alternative B, "Reason for Rejection", line 219 (`... the "no Claude quota on review" goal`).

**Style Rationale (CALIBRATE):** No goal is named "no Claude quota on review" in the Goals section. The verbatim goal is G3 ("Non-Claude lenses through `delegate.ps1`"), and the underlying rule is `skills/feature/SKILL.md:225` ("Never use a Claude model for a worker or a goldfish"), which Alternative C cites correctly two paragraphs later. The inconsistency weakens traceability. Recommended action: **CALIBRATE** the reference to G3 and/or the `SKILL.md` rule, matching the wording Alternative C uses.

### Nit 4 — "says so" used twice as conversational filler
**Affected Scope:** "Finalize and handoff", line 187 (`... the approved brief stays at .xagent/brainstorm/<name>/concepts_brief.md, the lead says so ...`); "Changes to feature" → "SKILL.md routing", line 194 (`... and the frontmatter description says so ...`).

**Style Rationale:** Both instances add noise without information; the surrounding sentences already state the action. Recommended action: drop both clauses, or replace with the concrete behavior ("the lead tells the user where it stays" / "the frontmatter description states this").

### Nit 5 — "a second, standalone skill" overloads "feature" and miscounts
**Affected Scope:** Overview, line 11 (`This feature adds a second, standalone skill, brainstorm, ...`).

**Style Rationale (CALIBRATE):** "This feature" refers to the brainstorm feature under design, while `feature` is also the name of an existing skill; the collision forces a re-read. "Second" is also ambiguous: the repo already has `delegate` and `feature` skills, so `brainstorm` is the third user-facing skill (or the second feature-flow skill if `delegate` is excluded — a distinction the doc does not draw here). Recommended action: **CALIBRATE** to remove the overloaded "feature" and either drop the ordinal or state what it is second to (e.g., "This design adds a standalone skill, `brainstorm`, alongside `feature`").

---

## Items explicitly not flagged (KEEP)

- Line 247, Alternative E — "their reports would be mostly noise to synthesize": this is the author's rejection rationale for a design alternative (a forward-looking judgment the author owns), not a disclaimer about an inactive failure mode or a capability claim about existing/tested behavior. It does not fit the defensive-caveat taxonomy; not reported.
- Line 41, "The pieces exist but are not wired": topic sentence summarizing the two bullets that follow; factual, not filler.
- All Pester/verification, run-count, and "about N waves" statements are correctly hedged against their arithmetic.
