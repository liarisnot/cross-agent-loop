<!-- persona: style | agent: cursor | model: glm-5.2-high -->
## Style Goldfish Review — `docs/designs/light-cycle.md`

Scope: lines 1–486, full document. Mode: REVIEW. Standard: egm-style (clarity, precision, brevity, objective framing, no fluff). No style standard file was supplied beyond the persona, so the audit runs against the persona's audit vectors.

The document is, on the whole, dry and well-calibrated: claims are bound to file paths, commits, or test outcomes, and every Goal carries a `Pass:` test. The findings below are localised. No Blockers.

---

### Major

**M1 — Terminology drift for the sandbox-environment artifact**
Affected scope: G2 (line 48), CUJ 1 (line 93), SKILL.md "Approval" (line 382).
The same artifact is named three ways: "sandbox environment build it needs" (G2), "the sandbox environment check" (CUJ 1), and "the environment proposal" / "builds the environment if one was proposed" (SKILL.md Approval). A fresh reader cannot tell whether these are one step, two steps, or a check plus a build. Precision requirement: pick one term (`-SandboxEnv` proposal, or environment proposal) and use it in all three places, including the verb (show / build / approve).

**M2 — Uncalibrated "about" against an exact cap**
Affected scope: `criteria.md` item (line 402).
"more than one worker-sized task (about 600 changed lines or 20 worker minutes)". The whole-diff cap is exactly 600 lines (Caps table, line 218) and the worker timeout is exactly `-TimeoutSec 1200` (line 213). "about" outruns the verified numbers. Recommended action: **CALIBRATE** — drop "about" and cite the cap, e.g. "(600 changed lines, the whole-diff cap, or 20 worker minutes, the `-TimeoutSec 1200` cap)".

**M3 — Subjective quality judgment "heavy"**
Affected scope: Alternative K, Cons (line 304).
"It brings back the pid files, killed-run handling and `reconcile` logic that made `feature.ps1` heavy, for a cycle meant to take minutes." "heavy" is an opinionated critique of the legacy script. Recommended action: **CALIBRATE** — name a measurable property, e.g. "that added N pid files and the `reconcile` command to `feature.ps1`".

**M4 — Subjective "tangle" used twice**
Affected scope: D1 (line 79) and Alternative I, Cons (line 292).
"the two flows' merge code tangles" (D1) and "tangle two merge flows" (Alternative I). "tangle" is a subjective judgment of code structure. The surrounding claims are already calibrated ("grows by 400–600 lines", "an extra process per call"). Recommended action: **CALIBRATE** — replace with the concrete effect, e.g. "the two flows share one merge function whose error paths diverge".

---

### Nit

**N1 — Filler "anyway"**
Affected scope: Alternative C, Cons (line 256).
"The difference list grows until it is a rewrite anyway, and the cycle then depends on upstream section numbers." "anyway" adds no signal. Drop it.

**N2 — Metaphor "quality floor"**
Affected scope: Problem statement heading (line 41).
"`delegate` alone has no quality floor." The body of the bullet is precise and objective; the heading's metaphor is the only soft spot. Optional: "`delegate` alone enforces no pre-merge checks."

**N3 — Wordy phrasing in Problem bullet 1**
Affected scope: line 40.
"The open product question there names a light path for small and medium work as its main answer." "names … as its main answer" is filler. Tighten to "the open product question there suggests a light path for small and medium work."

**N4 — "about" hedges against exact caps in G5**
Affected scope: G5 (line 58).
"capped at 2 checklist-review rounds, 2 fix-up rounds and about 10 `delegate.ps1` runs including retries. A worker run times out at about 20 minutes." The Caps table fixes these at 10 runs and `-TimeoutSec 1200`. Recommended action: **CALIBRATE** — "10 `delegate.ps1` runs including retries" and "20 minutes (`-TimeoutSec 1200`)".

Note (not a finding): the two "about" uses on line 40 ("about 30 Cursor runs", "about an hour of the user's time") are historical approximations of a past event, not claims about current caps. **KEEP** — they are appropriately hedged to their evidence.

---

### Defensive Caveats — summary

No blanket disclaimers for inactive failure modes were found. The two candidate sentences were checked and classified **KEEP**:

- D6 (line 82): "The cost, accepted by the author: even a typo fix in `skills/light-cycle/SKILL.md` stops for a hand edit or `feature`." Names a concrete reader/operator decision and an accepted trade-off. **KEEP**.
- Trust (line 236): "D4 guards against the lead forgetting or drifting, not against a lead that fakes a summary file. A faked file would need run logs on disk under `.xagent/runs/<id>/` to pass." Bound to a concrete attack and the verification surface. **KEEP**.

No `DROP` or `RELOCATE` actions recommended.

---

### Net

No Blockers. Four Majors (one terminology drift, three uncalibrated/subjective claims) and four Nits. All Majors are localised and fixable without restructuring; none changes the design's claims about existing or tested behavior beyond narrowing words to their evidence.
