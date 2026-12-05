<!-- persona: style | agent: cursor | model: glm-5.2-high -->
Let me verify some factual claims against the repo context referenced.I have verified the key factual claims against the repo (the `Mode: REVIEW` write at `delegate.ps1:1105`, the `^[a-z0-9][a-z0-9-]{0,48}$` TaskId cap = 49 chars, the 8/9 personas with a BRAINSTORM section, `judge-c` putting `agy` first, the 12-character feature-name cut, probe P1's "writes a plan file and asks for approval" outcome, `disable-model-invocation: true` set in all six vendored EGM skills). Those claims are well calibrated and are not findings.

---

# Style Goldfish — REVIEW audit of `docs/designs/brainstorm.md` (lines 1–295)

Scope audited: the feature spec only (lines 1–295). The implementation plan (lines 296 onward) is out of scope and was not audited.

The document is, on the whole, dry and well-calibrated: claims about existing code are cited to file and line, goals carry measurable pass criteria, and the Alternatives section grounds each rejection in a concrete reason with a named decision and date. The findings below are minor. No Blockers.

## Findings

### 1. Major — Line 250–251 (Alternative E, Cons): uncalibrated quantifiers and a subjective quality claim in a rejection rationale

Affected scope: `### Alternative E: All seven lenses every round`, Cons bullet, lines 250–251.

> "Seven runs, two at a time, is about four waves per round. Three of the themes (observability for on-call, schema migration, team-facing user experience) rarely apply to a local developer tool, and their reports would be mostly noise to synthesize."

Three issues compound in one sentence:

- **"about four waves per round"** — `ceil(7/2)` is exactly 4 waves (the fourth wave runs a single lens). "about" is a hedge on an exact count. CALIBRATE to "four waves (the last runs a single lens)."
- **"mostly for themes that do not apply to a local tool"** — only 3 of the 7 lenses (≈43%, under half) target the named rarely-applying themes. "mostly" overstates the proportion and is unverified against the lens table at lines 159–167. CALIBRATE to the count: "three of the seven lenses target themes that rarely apply to a local developer tool."
- **"their reports would be mostly noise to synthesize"** — subjective output-quality judgment ("mostly noise") with no concrete reader/operator consequence. CALIBRATE to an observable effect: e.g., "their findings would mostly be dropped during synthesis as out of scope for the idea" (which is also checkable later against the brief's `## Dropped Findings` list).

Style rationale: this is a rejection rationale (Alternative E → D3), so the quantifiers and the cost claim are decision evidence, not background prose. Misstated proportions and unmeasurable quality judgments in a rationale can mislead a future reader re-evaluating the decision. Tighten the counts to the lens table and replace "noise" with the concrete synthesis consequence.

### 2. Nit — Line 271 (Non-Functional Requirements, Cost): vague/redundant cost anchor

Affected scope: `## Non-Functional Requirements`, Cost bullet, line 271.

> "A round of three lenses is three Cursor (or `agy`) review runs from the shared allowance, about thesize of three design-review lenses."

A three-lens brainstorm round is the same `delegate.ps1 -Profile review` run kind as a design-review lens, so the cost is the same, not "about." The "about the size of" anchor is both vague and redundant — the runs are the same mechanism, only the schema and prompt mode differ.

Style rationale: the comparison adds no signal once the reader knows (from line 140) that brainstorm and review share the lens role table and `delegate.ps1`. DROP the "about" hedge, or DROP the comparison entirely and keep only the concrete count ("three Cursor or `agy` review runs from the shared allowance"). Token cost may differ slightly between brainstorm and review reports, but if that variance matters it should be stated as a number, not hedged with "about."

### 3. Nit — Line 292 (Future Improvements): subjective trigger condition

Affected scope: `## Future Improvements`, "Brainstorm lenses on their own roles" bullet, line 292.

> "if a live-trial or later note in `docs/test-plan.md` records that a lens gave no usable ideas in brainstorm mode, add a `brainstormLenses` map to `models.json` for that lens."

"no usable ideas" is the lead's subjective read and is not observable from the artifacts the design itself defines. The brief (`concepts_brief.md`) and the `## Dropped Findings` list already give an observable signal.

Style rationale: a Future Improvements trigger should be checkable against recorded state, like the other trigger in this same section ("if the live trial shows resume or run naming going wrong in skill text," line 290). CALIBRATE to an observable condition, e.g., "a lens produced no findings the lead adopted into the brief," which is verifiable against the brief and the `## Dropped Findings` list.

---

## Summary

No Blockers, no Major hyperbole or marketing fluff, no subjective code-quality judgments of existing code, no synonym redundancy, and no defensive caveats for inactive failure modes (the Risk table's "What remains" column names a concrete residual for each row). The three findings are localized to quantifier/quality phrasing in one rejection rationale (Major), one cost anchor (Nit), and one trigger condition (Nit). Verified claims — `delegate.ps1:1105` writing `Mode: REVIEW`, the 49-char TaskId cap, 8/9 personas with a BRAINSTORM section, `judge-c` putting `agy` first, the 12-char feature-name cut, probe P1's outcome, and `disable-model-invocation: true` across all six vendored EGM skills — are correctly calibrated and are not reported as findings.
