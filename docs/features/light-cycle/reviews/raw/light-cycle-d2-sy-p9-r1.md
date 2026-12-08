<!-- persona: style | agent: cursor | model: glm-5.2-high -->
## Style Review — `docs/designs/light-cycle.md` (lines 1–717)

Mode: REVIEW. Persona: Technical Copy Editor. Six findings, ordered by severity. No Blockers.

---

### 1. Major — Risks, line 355 ("Environment build after approval")

> "A failed build is a stop, which is a second question in an otherwise clean cycle. It is rare: the proposal was already computed against the same commit."

**Style Rationale — Defensive Caveats → CALIBRATE.** "It is rare" is an unmeasured frequency claim. The justification that follows ("the proposal was already computed against the same commit") explains why the build *inputs* match the proposal, not why a build *failure* is rare — a build can still fail on environment drift, a missing dependency, or a transient sandbox error. No operator decision is reachable from "rare," and the sentence partially undercuts G2's measurable claim of exactly one user question. Recommend dropping "It is rare:" and stating the concrete reason, e.g. "The build runs against the same commit the proposal was computed on, so a failure points at the environment, not the proposal." `DROP` is also acceptable since the second-question possibility is already disclosed in the preceding clause.

---

### 2. Major — Goals G5, line 61

> "The hard cap is 12 model runs, counting retries and failed launches, so a few retries fit but a cycle never goes far past 8."

**Style Rationale — Defensive Caveats → CALIBRATE.** This sits in a Goals section that otherwise pairs each goal with a measurable `Pass:`. "A few retries" and "never goes far past 8" are imprecise, and the adjacent sentence already fixes the real bound at 12 — which is 50% above 8, so "far past" is itself a subjective gloss on a known number. Recommend calibrating to the concrete cap: "so retries fit within the 12-run cap" or "so the run count stays at or below 12."

---

### 3. Nit — Non-Functional Requirements, Cost, line 363

> "that is about 0.35–0.6M tokens without cache and 7–12 minutes."

**Style Rationale — Filler / Wordiness.** "about" is redundant before an explicit numeric range, which already conveys approximation. Drop "about."

---

### 4. Nit — The Problem, line 43

> "took two two-line functions through three design review rounds, about 30 Cursor runs, ten review lenses, a council and three gates, and about an hour of the user's time"

**Style Rationale — Filler / Wordiness.** Two "about" hedges in one sentence for figures cited from `docs/HANDOFF.md`. Acceptable for recalled estimates, but a single "about" scoping the sentence (or quoting HANDOFF's actual figures) would tighten it. Keep if HANDOFF only records approximations.

---

### 5. Nit — Overview, line 13

> "`feature` costs more than such a change is worth (see The Problem)."

**Style Rationale — Subjective framing.** "is worth" is a mild value judgment in an otherwise factual overview, and The Problem section quantifies the cost directly behind the link. Recommend stating the cost factually ("`feature`'s minimum cost exceeds what a small change requires") and letting The Problem carry the judgment.

---

### 6. Nit — Overview line 24 vs. Terms line 36 (terminology consistency)

> Line 24: "a finding that says the change is really a feature."
> Line 36: "**Really-a-feature criteria:** one shared list ..."

**Style Rationale — Terminology.** A fresh reader meets the plain phrase "really a feature" in the Overview before the hyphenated defined term `really-a-feature` is introduced in §Terms. The two denote the same concept. Use the defined term (or a forward reference) in the Overview so the reader can connect them.

---

### Items checked and kept (not findings)

- "D5's named-criterion rule makes its call auditable" (line 359) — **KEEP**: backed by D5's requirement of a named criterion plus a quoted checklist line; "auditable" maps to that verifiable artifact.
- "the only writer of `cycle.json`", "the only planned touchpoint", "the only command that merges into `main`" — factual uniqueness claims, not fluff.
- "Two sessions starting work in the same second could both pass" (line 352) — concrete race-condition description, not speculative hedging.
- "Taken from inventive_catalyst and implementation_readiness in review 1" (line 90) — named review-lens references, not jargon to obscure meaning.
- No hyperbole/marketing fluff ("flawless", "revolutionary", "fully eliminates") found.
- No synonym-redundancy pairs ("quick and rapid", "clean and elegant") found.
