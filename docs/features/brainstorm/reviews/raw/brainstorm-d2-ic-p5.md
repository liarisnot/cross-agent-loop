<!-- persona: inventive_catalyst | agent: cursor | model: glm-5.2-high -->
Review report follows.

---

## Inventive Catalyst Goldfish — REVIEW of `docs/designs/brainstorm.md`

**Verdict: No false compromise detected** at the foundational-architecture level.

The design explicitly examines its major trade-offs rather than presenting them as unavoidable laws: the brief-location decision (D1) weighs three homes and rejects two with concrete reasons; the "no state file" choice (D2) is paired with an admitted residual risk and a documented revisit trigger (Alternative F); the concept-file isolation ("each lens stays a goldfish") is reconciled with the need for prior-round context via the extracted "Decided so far" list — a clean application of the **Extraction** pattern that preserves lens isolation without starving round-2+ lenses of decisions; failed lenses become `.not-run.md` stubs and dropped findings become `dropped` rows, which is a sound **Blessing in Disguise / Cheap Dispensables** treatment of failure signals. The shared `lenses` role table is a conscious coupling with a named Future-Improvements exit ramp (`brainstormLenses`). None of these read as premature surrenders.

Two advisory findings are worth recording, neither rising to a false compromise.

---

### Finding 1

1. **Severity:** Nit
2. **Affected Scope:** Non-Functional Requirements → "Time"; CUJ 1 ("starts them, two at a time"); "Lenses and runs" → "At most two runs at a time".
3. **False Compromise:** The document asserts a three-lens round is "two waves" because two sandbox slots allow two concurrent runs. This treats the two slots as the only serialization point. But the Risks table also states `agy` runs "queue on the machine-wide `xagent.agy` lock," and `design_critic` — a core lens every round — "puts `agy` first, so this path runs every round." When more than one core lens resolves to an `agy` candidate, the machine-wide lock serializes them regardless of slot availability, so a three-lens round can be three waves, not two. The "two waves" figure is presented as a law but is actually conditional on model selection in `models.json`.
4. **Proposed Resolution:** No architectural change needed. State the time bound conditional on the lock: e.g., "a three-lens round is two waves when at most one lens is `agy`, three when two or more are." Alternatively, when launching a round, have the lead name which lenses will contend on the `agy` lock and quote the realistic wave count, not the slot count.
5. **Secondary Liabilities:** None beyond a one-line precision fix; the lead's pre-round statement already names models, so extending it to name lock contention adds no new mechanism.

---

### Finding 2

1. **Severity:** Nit
2. **Affected Scope:** Risks and Mitigations → "Slots or the `agy` lock held by another session"; "Lenses and runs" → "the two sandbox slots are the shared limit".
3. **False Compromise:** The design treats "two sandbox slots are the shared limit" as an immutable law and chooses to *opt out* of `feature`'s cap of 2 (brainstorm runs pass no `-Feature`) while remaining bound by the slot pool. The interaction is acknowledged ("a `feature` review, another brainstorm" can hold the slots) but the only mitigation is pause-and-tell-the-user. The partial backpressure that *does* exist — `delegate.ps1`'s 60-second `Get-SandboxSlot` wait, which the document itself cites as why a no-free-slot result is "not a failed lens" — is not connected to the cross-skill contention story. So the design both relies on the 60-second wait (to call no-slot non-fatal) and ignores it (to call cross-skill contention an unrecoverable pause). That is an unexamined inconsistency, not a contradiction requiring a new component.
4. **Proposed Resolution:** Treat the 60-second `Get-SandboxSlot` wait as the first-tier backpressure for cross-skill contention too: a brainstorm lens that finds both slots held by a `feature` review should let `delegate.ps1`'s existing 60-second wait absorb short holds, and only escalate to "pause and tell the user" if the wait expires. This is a **Beforehand Cushioning** pattern already present in the system, just not named in the contention row.
5. **Secondary Liabilities:** A lens may block the lead for up to 60 seconds before the user is told; the lead should say "waiting for a slot (up to 60s)" so the pause is not silent. No new artifact is introduced.

---

No Major or Blocker findings. The architecture does not prematurely surrender to a technical contradiction; the two items above are precision/consistency gaps in how already-present mechanisms (the `agy` lock, the slot wait) are described, not missing inventive transforms.
