<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
## Paraphrase

### What this proposes

The design replaces vendor- and model-id-heavy configuration with **named roles** in a version-2 `skills/delegate/models.json`. Each role is an ordered list of `{agent, model}` candidates; scripts and skill text refer only to roles (and lenses that map review personas to roles), so swapping models or moving a role to Antigravity (`agy`) is meant to be a single-file change. `delegate.ps1` gains `-Role`, candidate fallbacks (including quota and usage limits), and restored `agy` execution inside the existing AppContainer sandbox under Google’s 2026-12-01 terms—no runtime patches, no credential misuse, token file copy pattern analogous to Cursor login. Gemini is trialed as a third judgement lens and council seat (and optionally on workers), with `doctor` preflight, `agy usage` quota floors, and at-most-one concurrent `agy` run via a mutex.

### How the existing system works, per this document

Every agent run goes through `delegate.ps1`, which today reads `models.json` to choose models for workers, review “goldfish” lenses, readiness checks, council seats, and sign-off drift. Since 2026-11-10 everything runs on the **Cursor** CLI because Antigravity could not be wrapped in another agent on the user’s plan. Model choice is fragmented: `models.json` uses vendor-named council/judgement seats, `feature.ps1` hard-codes which lens uses which seat (`Get-ReviewRunModel`), and stage/skill files embed model ids in many places; stages always pass `-Agent cursor`. Stale `agy` support remains disabled (`agy.enabled: false`), was `-NoSandbox`-only, and relied on huge inline prompts. The problem statement also cites AppContainer vs `agy` credential storage and unpublished Antigravity quotas as constraints the new role system and D3–D5 behavior must respect.

---

## Findings

### 1
**Severity:** Major  
**Affected Scope:** Open Questions (lines 44–47) vs Probes P2 (line 63)  
**Discrepancy Description & Rationale:** P2 states it “**Answers Q2:**”, but the Open Questions section lists only **Q3, Q5, and Q6**. A reader cannot tell what Q2 was, whether it was decided and removed, or whether the label is a typo. Cross-references that point at missing items break self-containment.

### 2
**Severity:** Major  
**Affected Scope:** Overview (line 11); Goals G5; CUJs; D8  
**Affected term:** `runs.jsonl`  
**Discrepancy Description & Rationale:** The document treats `runs.jsonl` as the canonical record for role, model, tokens, and trial metrics, but never defines what it is (path, who writes it, or minimal field semantics). CUJ 1 and D2 say runs are logged there without saying how a new teammate verifies or consumes that log.

### 3
**Severity:** Major  
**Affected Scope:** Overview (line 11)  
**Affected term:** goldfish review lenses  
**Discrepancy Description & Rationale:** “Goldfish review lenses” appear in the opening inventory of what `models.json` configures, but this document never defines “goldfish” as a review category (vs other lens types) or ties it to the `lenses` map / stage personas. Someone implementing or reviewing skills cannot tell whether that phrase is informal shorthand or a named subsystem.

### 4
**Severity:** Major  
**Affected Scope:** Technical Plan diagram (line 116); Verification V3 (line 228)  
**Affected terms:** slot X or Y; “other slot letter”  
**Discrepancy Description & Rationale:** Parallel sandbox execution is described in terms of **slot X or Y** and resuming on “the other slot letter,” without explaining what a slot is, how many exist, or how slot choice relates to worktrees and `-Resume`. V3’s pass/fail criteria assume that mental model.

### 5
**Severity:** Major  
**Affected Scope:** D2 (lines 168–169); D3 (line 178); Implementation Plan `delegate.ps1` (line 257)  
**Affected term:** `-Seat` / read-only worktree  
**Discrepancy Description & Rationale:** `-Seat` is said to name a **council role** and also to “still name the read-only worktree.” The doc does not explain how a single parameter serves both purposes, or what “read-only worktree” means in the council vs lens flow. A naive reader cannot reconstruct the call pattern for council vs design-review lenses from D2 and the implementation bullet alone.

### 6
**Severity:** Major  
**Affected Scope:** Overview (line 11); G4 (line 31)  
**Affected term:** T0  
**Discrepancy Description & Rationale:** **T0** is cited as the place in `docs/test-plan.md` that records Antigravity terms rationale, but the document does not say what T0 denotes (test tier, section id, etc.). The link helps only if the reader already knows the test-plan structure; inline one-line definition is missing.

### 7
**Severity:** Major  
**Affected Scope:** Throughout (e.g. lines 82–83, 101, 219)  
**Affected term:** the lead  
**Discrepancy Description & Rationale:** “The lead” drives runs, escalations, logging, and live verification, and is identified once as Claude, but the doc never defines **lead** as a role in this harness (which script/persona invokes `delegate.ps1`, vs worker, vs council). CUJs mix “user” and “lead” without crisp boundaries.

### 8
**Severity:** Major  
**Affected Scope:** Overview (line 11)  
**Affected term:** readiness preflights  
**Discrepancy Description & Rationale:** Listed alongside workers and council as something `models.json` selects models for, but never explained as a workflow step or tied to a role name (later `readiness` / `implementation_readiness` lens appear only in the D1 JSON). The opening sentence’s four buckets are asymmetric in clarity.

### 9
**Severity:** Nit  
**Affected Scope:** D6 (line 206)  
**Affected term:** doctor `warn` vs `fail`  
**Discrepancy Description & Rationale:** Output semantics say a role with **at least one usable candidate** is reported as `warn` while none usable is `fail`. Without an example line or contrast to “ready,” it is easy to read `warn` as “whole doctor run warned” rather than “this role is degraded but runnable.”

### 10
**Severity:** Nit  
**Affected Scope:** D8 (lines 219–220)  
**Affected term:** `worker-gemini`  
**Discrepancy Description & Rationale:** The trial instructs pointing tasks at a **temporary role `worker-gemini`**, but the canonical D1 `models.json` excerpt does not include that role. Implementers must infer it is added ad hoc for the trial; the doc does not say so explicitly in D8.

### 11
**Severity:** Nit  
**Affected Scope:** D3 (line 179); Decided D-B (line 53)  
**Affected term:** `antigravity-oauth-token` vs earlier `oauth_creds.json`  
**Discrepancy Description & Rationale:** Problem section discusses `~\.gemini\oauth_creds.json`; probes and D-B standardize on **`antigravity-oauth-token`**. A careful reader can reconcile via P5/P6, but the handoff from “oauth_creds” in the problem narrative to the implemented filename is easy to misread as two different login mechanisms without an explicit “ignore legacy file” sentence in D3.

### 12
**Severity:** Nit  
**Affected Scope:** D2 (line 168)  
**Affected term:** `-Profile` (`code`, `code-hard`, `review`, `council`)  
**Discrepancy Description & Rationale:** Profiles are described as controlling “write access, mode, schema” but those three axes are not enumerated per profile value. Defaults map profiles to roles, yet what changes between `review` and `council` at the `delegate.ps1` layer is left implicit.

---

**Paraphrase confidence:** The main technical arc (roles in config → `delegate.ps1` resolution → sandboxed `cursor`/`agy` → quota/mutex fallbacks → skill/doctor cleanup → verification) is coherent and paraphrasable end-to-end. No section forced a 🔴 Blocker on paraphrase alone; the findings above are gaps in definitions, cross-references, and operator concepts rather than a broken overall story.
