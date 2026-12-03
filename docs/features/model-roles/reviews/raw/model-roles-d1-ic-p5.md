<!-- persona: inventive_catalyst | agent: cursor | model: glm-5.2-high -->
# Inventive Catalyst Goldfish — REVIEW of `docs/designs/model-roles.md`

Audit vectors applied: Unexamined Compromises, Tight Architectural Coupling, Unhandled Failure Potential. The document is unusually thorough on alternatives (eight considered, each with a concrete rejection rationale), and most architectural seams are already well-decoupled (`Roles.psm1`, `AgyUsage.psm1`, the `lenses` map replacing the hard-coded switch). The findings below are the genuine unexamined trade-offs; everything else looked balanced.

---

## Finding 1 — Major

**Affected Scope:** D-C ("At most one `agy` run at a time") and D3's mutex paragraph; surfaces in V5.

**False Compromise:** The design presents machine-wide serialization of every `agy` run as the unavoidable price of (a) predictable quota use and (b) shared-login-file integrity. The mutex is held *for the life of each `agy` run*, so a second `judge-c` lens started in parallel falls back to `cursor/glm` (V5), and a Gemini worker blocks every other Gemini worker on the machine. But the only shared mutable state is the master login file, and it is only touched during two brief windows: copy-in (pre-launch) and copy-back (post-run, under the `xagent.agy` lock). The run itself holds no shared state — each run has its own per-worktree home (D-B). The "predictable quota use" rationale is a non-sequitur: the quota is a shared weekly / 5-hour cap whose consumption is invariant to concurrency; serializing runs delays consumption, it does not bound it. The real contradiction — *concurrent `agy` runs* versus *master login file write-back integrity* — is being resolved by surrendering the entirety of the concurrency dimension instead of just the write-back critical section.

**Proposed Resolution:** **Segmentation + Intermediary.** Keep the per-worktree homes (already done) and shrink the `xagent.agy` mutex to a short critical section around copy-in and copy-back only, so concurrent `agy` runs proceed with independent token copies. If the write-backContinuing from where the response was cut off.

---

## Finding 1 — Major (continued)

**Proposed Resolution:** **Segmentation + Intermediary.** Keep the per-worktree homes (already done) and shrink the `xagent.agy` mutex to a short critical section around copy-in and copy-back only, so concurrent `agy` runs proceed with independent token copies. If the write-back race is still uncomfortable, introduce a single-writer **login coordinator** (Intermediary) that owns the login folder: runs hand refreshed tokens to it via a queue, and it serializes only the master-file update. The coordinator, not the run, holds the lock.

**Secondary Liabilities:** A concurrent refresh could rotate the master token while another run still holds an older in-container copy; needs a monotonic token version or refresh-token serialization to avoid a double-refresh race. A coordinator process is an extra operational artifact and a new failure surface (what if it dies mid-queue?). More orchestration logic in `delegate.ps1` / `Sandbox.psm1`.

**IFR:** `agy` runs scale independently of the login file; the login is a single shared resource managed by one invisible coordinator, and concurrency is limited only by quota and CPU, not by a self-imposed global lock.

---

## Finding 2 — Major

**Affected Scope:** D1 `council` ("at least two seats") and D5 fallback; G5 / G6; CUJ 3.

**False Compromise:** The feature exists to add a third review vendor (the Problem: "Only two model families review the lead's work"). Yet when Gemini quota is exhausted, `judge-c` silently falls back to `cursor/glm-5.2-high` and `council-c` is dropped while the council "goes on with the seats that ran (at least two)". The review thereby reverts to *exactly* the two-vendor (Grok + GLM) state the feature was created to escape — and nothing surfaces this. The contradiction is *graceful degradation never stops the feature* (G6) versus *vendor diversity in review* (the Problem). G6 is allowed to win silently, every run, with the diversity loss visible only to someone reading `runs.jsonl` `fallbacks` entries after the fact. The "at least two seats" rule is the unexamined compromise: it treats vendor count as a binary pass/fail rather than as a quality signal worth reporting on its own.

**Proposed Resolution:** **Blessing in Disguise + Self-Service.** Turn the fallback stream into a diversity-health signal: `doctor` / `status` reports "role `judge-c` fell back to cursor in N of the last M review runs; Gemini unavailable — check `agy usage` or quota window." A reconciliation loop that surfaces diversity drift over a window, not just per-run pass/fail. Stale-while-revalidate on the diversity claim: keep Gemini as candidate 1 but make its absence legible.

**Secondary Liabilities:** Windowed reporting needs a bounded scan of `runs.jsonl` and a chosen window M; risks crying wolf when quota legitimately fluctuates within a 5-hour window. Extra reporting logic in `feature.ps1 doctor`/`status`.

**IFR:** The system reports its own diversity health continuously, so the user/lead learns that Gemini has been effectively absent for N runs without mining logs, and can act (raise quota floor, move Gemini to a less-contended role, or drop it) instead of silently regressing.

---

## Finding 3 — Major

**Affected Scope:** Q5 / V2 and the D-B fallback sentence ("If Google ever says otherwise, the fallback is one sign-in per task").

**False Compromise / Unhandled Failure Potential:** The entire `agy` worker and lens story depends on the refresh token working *inside the container* after the 1-hour access-token expiry — and this is explicitly unverified (Q5, V2). The documented fallback if V2 fails is "one sign-in per task (D-B is then a config switch, not a redesign)". But `agy acp --login` is *interactive* (P6: user pastes a code from a Google URL). For an automated lead running many worker tasks unattended, one interactive sign-in per task breaks the automation model that the rest of the harness assumes. The design treats this as a config switch, but it is a category change from unattended to attended operation. The contradiction — *unattended automated runs* versus *interactive OAuth refresh under isolation* — is not actually resolved; it is deferred behind an unverified probe.

**Proposed Resolution:** **Beforehand Cushioning.** Don't wait for V2 to fail inside a container. Pre-refresh proactively: a background login keeper (the same coordinator as Finding 1) refreshes the master token on the host on a schedule well under the 1-hour TTL, so every container always receives a freshly-refreshed access token at copy-in and the in-container refresh path is never the critical dependency. If in-container refresh later proves reliable (V2), the keeper becomes redundant safety; if it fails, runs still get a token good for an hour.

**Secondary Liabilities:** A background process that holds/refreshes credentials is itself an operational artifact and a security surface; Google refresh tokens can be revoked, at which point even the keeper needs re-`acp --login`. Extra moving part to document in `docs/HANDOFF.md`.

**IFR:** A run always finds a fresh token waiting, regardless of container isolation or the unverified in-container refresh path; automation never depends on a human pasting a code per task.

---

## Finding 4 — Nit

**Affected Scope:** D5 ("If `agy usage` itself fails, skip with reason `quota: unknown (<error>)`").

**False Compromise:** A transient `agy usage` failure (endpoint blip, parse glitch, `agy` crash) is classified as a quota event and skips the Gemini candidate for that run. This conflates *usage telemetry unavailable* with *quota exhausted*, sacrificing a Gemini run to a non-quota fault. The contradiction is *never start near the quota edge* versus *don't false-positive on a telemetry blip*.

**Proposed Resolution:** **Beforehand Cushioning.** On `agy usage` failure, retry once with a short backoff; if still failing, treat as `usage: unknown` and either proceed (bounded risk: cap the run, or proceed only if the role has a Cursor fallback already configured) rather than skip. Optionally cache the last successful `usage` reading with a TTL so a blip falls back to a recent value rather than to "unknown".

**Secondary Liabilities:** Proceeding on unknown could start a run near the real edge; cache staleness could mask a real exhaustion. Needs a bounded risk policy.

**IFR:** The usage check is best-effort and never *itself* the reason Gemini is unavailable for a run.

---

## What was *not* a false compromise (checked, no finding)

- **ACP rejection** — one-shot JSON-result runs genuinely don't need streaming; revisit trigger (third CLI / mid-task steering) is documented.
- **`agy --sandbox` not used (P3)** — the design uses its *stronger* existing AppContainer rather than accepting agy's weaker filesystem isolation; no compromise surrendered.
- **Worker fallbacks staying inside the same tier (D5)** — deliberate, with a stated rationale (no silent cost/tier change); the lead's escalation path is preserved.
- **D-B per-worktree home + login-file copy** — the terms reading is fragile but explicitly hedged ("If Google ever says otherwise…"); this is a legal risk the author flagged, not an unexamined technical compromise.
- **`Roles.psm1` / `AgyUsage.psm1` seams** — already Extraction/Intermediary applied; no tight coupling to flag.
- **Copy-back failure as `sandboxNotes`, not run failure** — self-heals next run via in-container refresh; acceptable.

---

**Summary:** Four findings, all advisory. The two that matter most are **Finding 1** (the D-C mutex is over-scoped — concurrency is being sacrificed to protect a critical section that is already lockable in isolation) and **Finding 2** (the diversity goal that motivates the whole feature is allowed to vanish silently under quota fallback). **Finding 3** is an unhandled-failure hedge: the Q5 fallback is not operationally viable for an automated lead and should be de-risked with a proactive token keeper before V2 is the only thing standing between the harness and interactive sign-ins. **Finding 4** is a minor telemetry-conflation nit.
