<!-- persona: style | agent: cursor | model: glm-5.2-high -->
# Style Goldfish — REVIEW Report

**Target:** `docs/designs/light-cycle.md` (lines 1–486)
**Standard supplied:** none (persona default: dry, direct, factual engineering prose)

The document is, on the whole, tightly written: claims are usually hedged with `about` and tied to a citation (`docs/HANDOFF.md`, `benchmarks/REPORT.md`), and the Defensive Caveats are concrete and named (D4's trust limitation, the resume non-goal). Findings below are calibration and word-choice issues, not structural ones. No blockers.

---

## Findings

### 1. Major — Uncalibrated claim about existing `bench.py` behavior
**Affected Scope:** "Run ids", lines 227–228.
**Text:** "`benchmarks/bench.py usage` counts the `lc-` prefix as its own group."
**Style Rationale:** Presented in the present tense as existing behavior. `bench.py`'s `by_feature` (bench.py:195) currently groups only the `bs-` prefix; the `lc-` rule is a *proposed* change listed in file 14 (Detailed Implementation Plan). A reader checking the repo will not find the behavior the sentence asserts. Per the claim-calibration rule, a claim about existing behavior must match its evidence.
**Recommended action (CALIBRATE):** Move the sentence to future tense ("`bench.py usage` will count the `lc-` prefix as its own group") or fold it into file 14's description rather than the "Run ids" section, so it reads as a planned change rather than an existing one.

### 2. Nit — Subjective judgment of legacy code
**Affected Scope:** Alternative K, line 298.
**Text:** "the pid files, killed-run handling and `reconcile` logic that made `feature.ps1` heavy"
**Style Rationale:** "heavy" is an opinionated quality judgment of `feature.ps1`. The concrete items in the same clause already carry the point, so the adjective adds subjective framing without signal.
**Recommended action (CALIBRATE):** Drop "heavy", or replace it with a measurable property — e.g., "the pid files, killed-run handling and `reconcile` logic `feature.ps1` already carries".

### 3. Nit — Figurative verb "tangles"
**Affected Scope:** D1 (line 78) and Alternative I (line 288).
**Text:** "the two flows' merge code tangles" / "tangle two merge flows"
**Style Rationale:** "tangles" is figurative and slightly subjective; it obscures the concrete concern (two merge flows sharing state and conflict handling in one script).
**Recommended action (CALIBRATE):** Replace with a concrete description, e.g., "interleaves the two flows' merge state and conflict handling in one script".

### 4. Nit — Unquantified comparative "far more"
**Affected Scope:** Overview, line 12.
**Text:** "`feature` costs far more than the change."
**Style Rationale:** "far more" is an unquantified comparative in the Overview. The Problem section (line 40) does quantify it (30 Cursor runs, ~1 hour, cited to `docs/HANDOFF.md`), but a reader of the Overview alone gets an uncalibrated claim.
**Recommended action (CALIBRATE):** Drop "far", or add a pointer — e.g., "`feature` costs more than the change is worth (see The Problem)".

### 5. Nit — Over-absolute claim about `egm-lite`
**Affected Scope:** "The Problem", line 45.
**Text:** "its goldfish runs as a Claude subagent"
**Style Rationale:** The vendored `egm-lite` SKILL.md (Section 2B / Section 4A) specifies a "fresh-context subagent" via the harness's subagent tool and is harness-agnostic; it does not name Claude. In this repo's Claude Code context it would be a Claude subagent, but the sentence states it as an upstream property. Per the claim-calibration rule, the claim slightly outruns the evidence about upstream behavior.
**Recommended action (CALIBRATE):** Narrow to the contextual reading — e.g., "its goldfish runs as a same-harness subagent (Claude, in this repo)" — so the conflict with the non-Claude-reviewer rule is stated against the actual repo context, not against the upstream spec.

---

## Vectors checked and cleared (no findings)

- **Hyperbole & marketing fluff:** No "flawless", "revolutionary", "fully eliminates". The Overview's "the only planned touchpoint" and "only writer" are factual invariants, not fluff.
- **Jargon & buzzwords:** No "leverage", "synergy", "seamless". "Waterfall-shaped" (line 41) is an attributed quote from `docs/HANDOFF.md`.
- **Filler & wordiness:** No "essentially", "simply", "it is important to note". Caps, tables, and the guarded-merge list are terse.
- **Synonym redundancy:** No adjacent duplicates ("clean and elegant", "quick and rapid" are absent). The Terms definition "what to change and why, a structured file list, the test command and risks" lists distinct items.
- **Defensive caveats (DROP/CALIBRATE/RELOCATE/KEEP):** The following are backed by concrete mechanisms or citations and are **KEEP** (not reported as findings):
  - "D4 guards against the lead forgetting or drifting, not against a lead that fakes a summary file. A faked file would need run logs on disk under `.xagent/runs/<id>/` to pass." (lines 236–237) — names the concrete limitation and its bound.
  - "The cycle record makes a later resume possible; it is not in this version." (line 64) — names scope precisely.
  - "Today `models.json` does not record it [family]." (line 36) — verified: `skills/delegate/models.json` has no `family` field.
  - "`feature.ps1 finish` is today the only command that merges into `main`." (line 38) — verified: `Invoke-MergeFeature` (feature.ps1:3057) merges the agent branch into the *feature* branch (`Assert-OnFeatureBranch`), not `main`; only `Invoke-FinishFeature` switches to `main`.
  - "about 0.35–0.6M tokens without cache and 7–12 minutes" (line 234) — hedged and sourced to `benchmarks/REPORT.md` medians.
  - The 2026-11-12 `feature` build figures (line 40) — hedged with `about` and cited to `docs/HANDOFF.md`.
