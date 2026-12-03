<!-- persona: style | agent: cursor | model: glm-5.2-high -->
I have enough context. Here is my review.

---

# Style Goldfish Review — `docs/designs/model-roles.md` (Detailed Implementation Plan, lines 245–314)

## Summary

The plan is dry, terse, and largely free of marketing fluff, hyperbole, and subjective praise. Most "Why:" tags correctly cite goal/decision IDs rather than restating opinion. Findings below are concentrated in a few vague qualifiers, one subjective size label, one uncalibrated backward-compat claim, and minor elliptical phrasing.

## Findings

### 1. Major — Defensive Caveats / Uncalibrated Claim — line 312
**Affected Scope:** "Order and seams", step 2, line 312: `Old \`-Model\` paths keep working.`

**Style Rationale:** This reads as a verified claim about behavior preservation, but at plan stage it is an intent, not a tested result. Nothing in the plan ties it to evidence. Per the audit vector, a claim about existing or tested behavior must match its evidence.

**Recommended action:** `CALIBRATE` — narrow to the verification scope, e.g. "Old `-Model` paths keep working (covered by existing `DelegateLaunch.Tests.ps1` cases, unchanged in step 2)."

### 2. Major — Subjective Quality Judgment — line 287
**Affected Scope:** `skills/feature/stages/status.md` entry: `(modify, small)`.

**Style Rationale:** "small" is an opinionated size judgment with no concrete scope. Other entries in the same list use precise scopes ("Status line only", "one paragraph", enumerated bullets). The label is inconsistent and uncalibrated.

**Recommended action:** `CALIBRATE` — replace with the concrete scope, e.g. `(modify; one report paragraph)` or name the exact lines changed.

### 3. Nit — Filler / Vague Enumeration — line 253
**Affected Scope:** `delegate.ps1` bullet, line 253: `(\`council-a\` and so on)`.

**Style Rationale:** "and so on" is filler that defers precision to the reader. The council roles are a closed, enumerable set defined in D1 (`council-a`, `council-b`, `council-c`). The phrase adds noise without signal.

**Recommended action:** `CALIBRATE` — either list the set `(`council-a`, `council-b`, `council-c`)` or reference it `(the \`council\` list from D1)`.

### 4. Nit — Elliptical Phrasing — line 249
**Affected Scope:** `models.json` entry, "Why" tag: `Why: G1, G2; the single file a swap edits.`

**Style Rationale:** The clause after the semicolon is elliptical — "the single file a swap edits" omits its subject and reads as a restatement of G1 rather than a rationale. A fresh reader has to infer "this is the single file a model swap touches."

**Recommended action:** `CALIBRATE` — expand to a full clause, e.g. `Why: G1, G2 — this is the only file a model swap touches.`

### 5. Nit — Jargon — line 309
**Affected Scope:** Section heading: `### Order and seams (for the plan stage)`.

**Style Rationale:** "seams" is jargon (Feathers' seam-in-legacy-code sense). The body clarifies it (ordered delivery steps with behavior-preserving boundaries), but the heading term alone obscures intent for a naive reader.

**Recommended action:** `CALIBRATE` — consider `### Order and integration boundaries (for the plan stage)` or keep "seams" only if the term is established elsewhere in the repo's vocabulary.

## Items reviewed and not flagged (KEEP)

- Line 277: `(unchanged; listed because \`agy\` now receives them by \`--json-schema\`, as P2 tested)` — claim tied to named probe evidence. KEEP.
- Line 311: `(no behaviour change yet: nothing calls it)` — calibrated with the reason it is safe. KEEP.
- Line 285: `failed-seat handling unchanged otherwise` — "otherwise" correctly scopes the unchanged region to the named change. KEEP.
- Line 271: `A separate module so the parsing is tested alone and \`doctor\` can import it without \`delegate.ps1\`.` — factual rationale, not fluff. KEEP.
- Line 273: `Shared by \`delegate.ps1\` and \`feature.ps1\`, so the lens map and defaults have one implementation.` — factual rationale. KEEP.
- All "Why: <goal/decision IDs>" tags — terse, traceable, no opinion. KEEP.
- No hyperbole, marketing fluff, synonym redundancy, or opinionated praise/critique of code detected in the target range.

## Editorial verdict

No Blockers. Two Major findings (one uncalibrated backward-compat claim, one subjective size label) should be tightened before lock; the three Nits are clarity refinements. The section otherwise meets the dry, direct, factual standard.
