<!-- persona: style | agent: cursor | model: glm-5.2-high -->
# Style Goldfish Review — `docs/designs/brainstorm.md`, Detailed Implementation Plan (lines 295–389)

Scope audited: the "Detailed Implementation Plan" section only (lines 295–389). Lines 1–294 were read for context. Repository files (`delegate.ps1`, `models.json`, `README.md`, `docs/HANDOFF.md`, `docs/designs/*.md`) were checked read-only to verify claims.

## Summary

The plan is dense, factual, and largely free of fluff, hyperbole, or subjective judgment. No marketing language, no synonym redundancy, no speculative hedging. Claims are mostly calibrated and several were verified against the repo (the `b7d9e27`/`95a088f` README string, the `judge-c`→`agy` role ordering, the "five existing design docs" count and `feature-skill.md`'s `*Drafted with EGM*` footer, the HANDOFF "Next feature" entry). Findings below are minor.

## Findings

### 1. Major — Defensive Caveats (CALIBRATE): "byte-identical" outruns the named evidence
**Affected Scope:** Section 1, line 309 — "The `review` path stays byte-identical."

The regression guard described in Section 2 (line 319) only asserts that a review run without `-Mode` still writes `Mode: REVIEW` and its standard. It does not compare the task-file or prompt bytes between before and after. A brainstorm-only line that leaks into the review output would satisfy the named test yet break "byte-identical."

**Style Rationale:** The persona requires claims about tested behavior to match their evidence. "byte-identical" is a strong invariant the described verification does not enforce.
**Recommended action (CALIBRATE):** Narrow the claim to what the test guards (e.g., "the review task-file output and outer prompt stay unchanged; the regression test verifies `Mode: REVIEW` and the standard are still written"), or add a byte-level assertion to the regression test so the claim is backed.

### 2. Nit — Filler phrasing: "the whole of the new skill"
**Affected Scope:** Section 4, line 327 — "Claude Code skill, the whole of the new skill."

**Style Rationale:** "the whole of" adds no signal. The Type/Scope line already states it is the new skill; "the new skill in full" or simply "the new skill" carries the same meaning.
**Recommended action:** Drop "the whole of".

### 3. Nit — Ambiguous phrasing: "never unasked"
**Affected Scope:** Section 4, line 337 — "...question file in `<work dir>`; never unasked."

**Style Rationale:** "never unasked" is an unusual negation a fresh reader has to parse. The surrounding rules are concrete imperatives; this one is not.
**Recommended action:** "never started unless the user asks" or "only when the user asks."

### 4. Nit — Colloquial precedence verb: "the doc wins"
**Affected Scope:** Section 5, line 344 — "the doc wins and the brief is not used."

**Style Rationale:** "wins" is informal for a precedence rule in an engineering spec. The rest of the plan states precedence in operational terms.
**Recommended action:** "the doc takes precedence and the brief is not used."

### 5. Nit — Sentence length / compression
**Affected Scope:** Section 1 line 309, Section 4 line 333, Section 5 line 343.

**Style Rationale:** Each is a single long sentence chaining 5–7 distinct instructions with semicolons. No signal is lost (no filler), but a naive reader following one change at a time has to re-parse to isolate each. This is a clarity concern, not a fluff concern.
**Recommended action:** Optional — break into a short bulleted list per change so each modification is independently readable. Not required; the content is precise as written.

## Audit vectors not triggered

- **Hyperbole / marketing fluff:** None found (no "seamless," "revolutionary," "robust," etc.).
- **Jargon / buzzwords:** "backfill," "junction," "failed-lens ladder" are domain terms used precisely and consistent with the rest of the repo; not flagged.
- **Subjective quality judgments:** None (no praise or critique of code/design).
- **Synonym redundancy:** None.
- **DROP / RELOCATE:** No blanket disclaimers or operational caveats misplaced from their decision step in this scope. `KEEP` applies to the verified factual claims (the README stale-string correction, the `judge-c`→`agy` ordering, the design-doc footer state, and the HANDOFF entry replacement), so they are not reported as findings.

## Claims verified against the repository (kept, not findings)

- `README.md:125` does say "vendored it at commit `b7d9e27`"; `README.md:150` pins `95a088f` (v0.2.0). The Section 8 correction instruction is accurate.
- `models.json` maps `design_critic` → `judge-c` → `agy` first, so the Section 1 / Technical Plan claim that the `agy` brainstorm path runs every round is correct.
- `docs/designs/feature-skill.md:1271` ends with `*Drafted with EGM*`; the other four design docs have no such footer. The Section 11 backfill description is accurate.
- `docs/HANDOFF.md:67` contains the "Next feature: a brainstorm stage" entry the plan replaces; line 65 names `egm-lite` as the next item. Section 11 is accurate.

No Blockers.
