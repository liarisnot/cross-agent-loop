<!-- persona: inventive_catalyst | agent: cursor | model: glm-5.2-high -->
I've read the persona, the caller parameters (Mode: REVIEW, target standard = Feature Specification Standard), and the target document `docs/designs/brainstorm.md` (lines 1–359). Below is my audit.

---

## Inventive Catalyst Goldfish — REVIEW Findings

A genuine contradiction exists in the document, so I am not emitting "No false compromise detected." I reviewed the foundational architecture (the round/lens/resume model in Technical Plan, D2, D3, G5, and CUJ 3) against the three audit vectors. Theoretical invariants named in the background (two sandbox slots, single developer, public repo) are treated as immutable bounds and are *not* flagged below.

### Finding 1 — Major

* **Severity:** Major
* **Affected Scope:** `## Technical Plan` → "Resume"; `## Open Questions` → D2 ("State is files only"); `## Goals` → G5; `## Critical User Journeys` → CUJ 3.
* **False Compromise:** D2 declares "a lens is done when its report file exists" and "no JSON state file" as a law, and G5/CUJ 3 promise that a closed session resumes "from the files, not from memory." The document accepts "no state artifact" as unavoidable and claims file presence alone answers every resume question. It does not. The intended lens *set* for a round is spoken in chat ("the lead says in one line which lenses run … before a round starts") and is never persisted: `concept.md` holds the hypothesis, constraints, "Decided so far," and GoldfishContext — but not the round's lens list — and the brief's `## Lens Runs` table only records rounds that have already been *synthesized*. A mid-round close (CUJ 3's exact scenario: round 2 started three lenses, one report written, session closed) leaves a new lead staring at `r2/zoom_out.md` with no on-disk record of whether the round was the three core lenses or a topic-extended set of five. CUJ 3 asserts "sees one report and two missing" — but "two missing" is only derivable from the default-three heuristic in D3, which silently discards any topic lenses the user had requested for that round. The compromise accepted is: *resumability without a state artifact* — but resumability of the *intent* requires a state artifact, and the design provides none.
* **Proposed Resolution:** **Preliminary Action** (pre-declare the round's intent on disk the instant the round starts). Concretely, add one `Lenses:` line (or a `r<k>/manifest.md` listing the intended lens codes + models + run ids) written *before* any lens launches. Resume then reads the manifest and reruns only the entries whose `reviewFile` is absent — recovering the topic lenses CUJ 3 currently cannot see. Equivalently, write empty placeholder files per intended lens before launch, so "missing" = "placeholder still empty."
* **Secondary Liabilities:** One more write per round and a new ordering requirement (manifest must precede launches); the lead must keep the manifest in sync with what actually ran, or resume will trust a stale intent. A crashed lead that wrote the manifest but launched nothing will make resume believe a full round was intended.

### Finding 2 — Nit

* **Severity:** Nit
* **Affected Scope:** `## Technical Plan` → "Lenses and runs" (the `sandbox: no free slot` handling).
* **False Compromise:** Slot contention across concurrent sessions is handled passively: "wait for a run to finish and start again; it is not a failed lens." No backoff, no polling interval, and no coordination artifact are specified. The lead is told to "wait" with no mechanism to detect completion. This is the Unhandled Failure Potential vector — error treated as a passive instruction rather than active mitigation.
* **Proposed Resolution:** **Beforehand Cushioning** — a bounded retry with a small fixed backoff and a maximum attempt count, after which the round pauses and asks the user. Optionally a lock/claim file under `.xagent/brainstorm/<name>/` so two sessions do not both retry against the same two slots.
* **Secondary Liabilities:** Backoff adds latency and non-deterministic round duration; a lock file can go stale on a hard crash and must be cleaned up (or ignored by age), adding a small maintenance rule.

### Finding 3 — Nit

* **Severity:** Nit
* **Affected Scope:** `## Future Improvements` → "Brainstorm lenses on their own roles"; `## Technical Plan` → "Lenses and runs" (shared `models.json` `lenses` map).
* **False Compromise:** The design shares one `lenses` role map between design-review and brainstorm, and defers a `brainstormLenses` split behind the trigger "if design-review models turn out poor at ideation." The trigger is undefined — no metric for "poor at ideation," no threshold, no reviewer. The deferred split is reasonable, but the unexamined trigger means the compromise (one map for two different tasks) could persist silently.
* **Proposed Resolution:** **Dynamics** with a concrete trigger: name one signal (e.g., a lens whose `## Lens Runs` status is `not run` across two consecutive brainstorms, or a live-trial note in `docs/test-plan.md` that a lens produced no ideation findings), and state who/when evaluates it. Keep the shared map until the signal fires.
* **Secondary Liabilities:** A second map to maintain; model-role drift between the two modes if one map is updated and the other is forgotten.

---

### Summary

One Major (the resume manifest gap: "no state file" cannot deliver the resume intent reconstruction that G5/CUJ 3 promise) and two Nits (passive slot-contention handling, undefined trigger for the deferred `brainstormLenses` split). The Major is a true technical contradiction between D2 and G5, resolvable with a Preliminary-Action manifest whose secondary liability (a new ordering and sync rule) is small and bounded. The remaining architecture — standalone skill, non-Claude lenses via `delegate.ps1 -Mode brainstorm`, two-stage brief location, file-as-state for *completed* lenses, dropped-findings transparency — shows no false compromise; the named invariants (two slots, single developer, byte-identical vendored files) are correctly treated as immutable.
