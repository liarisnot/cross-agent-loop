<!-- persona: style | agent: cursor | model: glm-5.2-high -->
## Style Goldfish Review — `docs/designs/model-roles.md` (lines 1–244)

Mode: REVIEW. Persona: Technical Copy Editor (clarity, precision, brevity, objective framing). Findings below.

---

### Blocker

**B1. Uncalibrated claim contradicted by the document's own evidence**
- **Affected scope:** "The Problem", line ~17 ("`agy` support in `delegate.ps1` is stale" bullet): "our AppContainer cannot read `~\.gemini\oauth_creds.json`, where `agy` keeps its login".
- **Style rationale:** Probe P5 (and the Alternatives section) establishes that `agy` keeps its login in the Windows credential store, and that `~\.gemini\oauth_creds.json` is "a September file from the old Gemini CLI and is not used." The Problem statement presents an inactive file as the live login location. A claim about existing behavior must match its evidence.
- **Recommended action:** `CALIBRATE` — rewrite to: "our AppContainer cannot read the Windows credential store, where `agy` keeps its login," and drop the `oauth_creds.json` reference here (or move it to P5 where it is correctly characterized).

---

### Major

**M1. Internally inconsistent seat count (D1)**
- **Affected scope:** D1, line ~163: "Three seats instead of two: the Claude lead plus three other families."
- **Style rationale:** The colon equates "three seats" with "the Claude lead plus three other families" — four entities. The `council` array lists three non-lead seats (`council-a/b/c`), so the lead is separate; "three other families" then reads as excluding the lead while counting to three, which is the contradiction. The arithmetic does not close.
- **Recommended action:** `CALIBRATE` — pick one reading and make it consistent, e.g. "Three seats instead of two (the lead is separate): Grok, GLM, and Gemini."

---

### Nits

**N1. Synonym redundancy**
- **Affected scope:** "The Problem", line ~16: "Gemini 4 Neon is now available at no extra cost, on a quota we already pay for."
- **Style rationale:** "at no extra cost" and "on a quota we already pay for" state the same fact twice.
- **Recommended action:** Drop one clause; keep "on a quota we already pay for" (more specific).

**N2. Informal word choice**
- **Affected scope:** "The Problem", line ~18: "Two of our habits would break this:"
- **Style rationale:** "habits" is conversational for a design doc.
- **Recommended action:** Use "practices" or "conventions."

**N3. Informal phrasing**
- **Affected scope:** "The Problem", line ~15: "treats vendor diversity in review as the point."
- **Style rationale:** "as the point" is colloquial and imprecise.
- **Recommended action:** "as the central design goal" or "as the primary purpose."

**N4. Vague referent**
- **Affected scope:** D5, line ~205: "the floor keeps runs away from the edge."
- **Style rationale:** "the edge" is undefined; the reader must infer "quota limit."
- **Recommended action:** "the floor keeps runs below the quota limit."

**N5. Speculative caveat without a concrete trigger**
- **Affected scope:** D-B, line ~57: "If Google ever says otherwise, the fallback is one sign-in per task (D-B is then a config switch, not a redesign)."
- **Style rationale:** The trigger ("Google ever says otherwise") is not a concrete, reachable operator decision; no test, signal, or date is attached. The fallback is real, but the guard is hedging against an unspecified future event.
- **Recommended action:** `CALIBRATE` — tie the trigger to a concrete signal (e.g. "if the T0 terms check fails on a future date") or `RELOCATE` to the T0/Verification step where a terms change would actually be detected.

**N6. Mild redundancy in justification**
- **Affected scope:** D3, line ~187: "`agy`'s own `--sandbox` is not used (P3: it adds nothing the container does not already do…)"
- **Style rationale:** "not used" and "adds nothing the container does not already do" overlap; the parenthetical is the reason, so the lead clause could be tighter.
- **Recommended action:** Acceptable as-is; optionally "`agy`'s `--sandbox` is omitted (P3: it adds nothing the container does not already do)."

---

### Items reviewed and kept (no finding)

- Probes P1–P6b: all claims tied to measured results with token counts and timings.
- CUJs 1–4: concrete Given/When/Then, no subjective framing.
- D4 terms guard: flag list is exhaustive and test-asserted; no hedging.
- Alternatives Considered: each rejection cites a probe, decision, or user ruling; no unattributed opinion.
- D5 quota fallback rules: concrete floors, reasons, and fallback semantics; no speculative disclaimer.
- G1–G6: measurable ("one edit," "one or two worker tasks," "tokens and time recorded in `runs.jsonl`").
