<!-- persona: design_critic | agent: cursor | model: glm-5.2-high -->
I have enough context. Here is my review.

---

# Design Critic review: `docs/designs/model-roles.md` (lines 1–244)

Mode: REVIEW. Persona: Design Critic Goldfish. Standard: Feature Specification Standard.

The document is well-structured and unusually honest about its own risks (terms, quota, shared-state leaks). The Alternatives section is strong and meets the Alternatives Rule: every rejected path has a concrete technical reason, several tied to probes (P2, P3, P5, P6). The Probes table is the best part of the spec — it converts claims about `agy` behavior into evidence. Below are the gaps I found.

---

## Blocker

### B1. The D-B terms reading is the document's load-bearing assumption, and it is not a safe reading.
- **Affected scope:** `docs/designs/model-roles.md` lines 50–58 (D-B), 188–194 (D3 login folder), 240 (Alternatives: "One shared `agy` home").
- **Finding & Recommendation:** The background you provided says section 6 of the Antigravity terms forbids using credentials "directly within third-party software, or in tools or services outside the official runtime." D-B's reading is that copying `antigravity-oauth-token` between `agy` homes is fine because "the file is only ever read by the unmodified `agy`; our script only moves it." But the harness is third-party software, and it is moving a credential file from the home where `agy` itself created it (during `-AgyLogin`) into a *different* `agy` home in a *different* worktree's container. That is the harness, not `agy`, handling the credential. The design's own fallback ("if Google ever says otherwise, the fallback is one sign-in per task") concedes the reading may be wrong, and the fallback is a major UX regression (interactive login for every `agy` run, which the design also rules out for lenses by making `-AgyLogin` a separate lead-driven flow). This is the one assumption that, if wrong, suspends the user's Antigravity access per the terms. The spec must not treat this as a "decided" item the author "accepted." It must be escalated to the user (Eugene) for an explicit sign-off before implementation, and the spec should record that escalation. At minimum, add a Risks row stating: "If Google's enforcement disagrees with the D-B reading, the user's Antigravity access may be suspended; mitigation is one-login-per-task, which makes `agy` lenses impractical." Right now the risk is named but its consequence (account suspension) is not in the document.

---

## Major

### M1. The `lenses` map silently reassigns two lenses to Gemini, contradicting the "measured trial" framing.
- **Affected scope:** `docs/designs/model-roles.md` lines 149–158 (D1 `lenses`), 218–221 (D8), 39–40 (Non-Goals).
- **Finding & Recommendation:** The current code (`skills/feature/scripts/feature.ps1` `Get-StatusPersonaModel`, lines 393–409) maps `design_critic` → GLM and `codebase_details` → Grok. The proposed `lenses` map in D1 assigns both `design_critic` and `codebase_details` to `judge-c`, whose candidate 1 is `agy/gemini-4-neon-medium`. So two of eight review lenses are moved to Gemini by the *default* config, not by the trial. D8 then says these lenses "run on Gemini for the rest of this feature's own review and every feature after it, until the author moves them" — that is a default placement, not a trial. This contradicts G5 ("a measured trial to place Gemini") and the Non-Goal "Changing what each lens or role does" (the persona is unchanged, but which model runs it is changed, which the design itself argues is the point). Either (a) keep `design_critic` and `codebase_details` on their current families in the default `lenses` map and run the Gemini trial through the temporary `worker-gemini` role only, or (b) explicitly justify in D1 why these two lenses (and not, say, `zoom_out` or `structural`) are the ones moved, and drop the "trial" language for them.

### M2. The "one `agy` run at a time" mutex (D-C) is a machine-global bottleneck whose interaction with the trial is unanalyzed.
- **Affected scope:** `docs/designs/model-roles.md` lines 58 (D-C), 184 (D3 mutex), 89–92 (CUJ 3), 228–229 (V5).
- **Finding & Recommendation:** D-C holds a machine-global `xagent.agy` mutex for the life of every `agy` run, including `-AgyLogin`. The delegate SKILL.md (line 121) says "Run at most 2 runs at once" because there are two sandbox slots. With D-C, only one of those can be `agy`, machine-wide, across unrelated features. The design says a second `agy` candidate that cannot take the mutex in 30 s is skipped with reason `busy` and the role falls back; for workers with no other candidate, they "wait for the mutex up to their `-TimeoutSec`" (default 900 s). Two problems: (1) D8 runs two Gemini worker tasks "beside Composer" during this feature's own sign-off, while `design_critic` and `codebase_details` lenses are also on Gemini — the lenses will fall back to GLM on `busy` every time a Gemini worker is live, so the trial measures lenses that never actually run on Gemini. (2) A worker waiting on the mutex for up to 900 s shows 0 agent seconds but a long wall-clock; the design does not say how this is reported in the summary or `runs.jsonl`. Specify: the `busy` skip reason for non-worker roles, a distinct `waiting` state for workers (so the lead can tell a hung worker from a running one), and reconcile D8's parallel worker+lens plan with D-C (e.g., run the Gemini worker trial and the Gemini lens trial in separate sign-off rounds, not concurrently).

### M3. `agy usage` parsing is fragile and the failure mode is not fail-closed.
- **Affected scope:** `docs/designs/model-roles.md` lines 196–199 (D5), 70 (P4).
- **Finding & Recommendation:** P4 shows `agy usage` prints human-readable lines ("Gemini Models", "Weekly Limit Remaining" / "Five Hour Limit Remaining", a percentage and a reset time). The design parses these. There is no JSON output mode mentioned. D5 says "If `agy usage` itself fails, skip with reason `quota: unknown (<error>)`" — but a wording change in a future `agy` version is not a process failure; it is a silent misparse. A misparse that reads `Remaining` as 0 % would skip every `agy` candidate forever; a misparse that reads it as 100 % would defeat the overage guard and let a run start at the edge. The spec must require a strict parse: if any expected field is missing or unparseable, treat the whole result as `unknown` and skip the candidate (fail closed). Add a Pester test that feeds `agy usage` output with a renamed field and asserts the candidate is skipped, not run.

### M4. A sandboxed `agy` worker is unprobed; the AppContainer grant set is asserted, not tested.
- **Affected scope:** `docs/designs/model-roles.md` lines 70 (P3), 178–184 (D3 launch), 226–230 (V3–V4).
- **Finding & Recommendation:** P3 tested `agy` worker mode (`--dangerously-skip-permissions --sandbox`) on the *host*, not inside the AppContainer. The design grants the container "read and execute on the `agy` install folder (`%LOCALAPPDATA%\agy\bin`)" and nothing else of `agy`'s, and claims `agy`'s own `--sandbox` "adds nothing the container does not already do." But P3 showed `agy --sandbox` on Windows blocks shell network and does *not* limit the filesystem — so the design is *not* using `agy --sandbox` for workers, and relies entirely on the AppContainer to confine a worker that has `--dangerously-skip-permissions`. The container grant list (D3) gives the worker read+execute on `agy\bin` and read/write on its worktree. Whether `agy.exe` needs to read or write anywhere else under `%LOCALAPPDATA%\agy\` (config, shared caches, telemetry, crash dumps) to function as a worker is unknown — P5/P6 only proved login and a plan run, not a write-capable worker. V3 is "a Gemini worker task with one `-Resume` round" but does not test filesystem confinement. Add a probe (P7) before lock: a sandboxed `agy` worker asked to write a file inside the repo, write outside the repo via the file tool, write outside via the shell, and read a file outside the worktree — the same matrix as P3, but inside the AppContainer. If `agy` needs a path outside `bin` to function, the grant list must be revised and the terms guard (D4, "No file of `agy`'s install folder is ever written by the harness") re-checked.

### M5. `agy` worker `-Resume` across slots is conditional on an unprobed property, and the fallback is not designed into the stage files.
- **Affected scope:** `docs/designs/model-roles.md` lines 48 (Q6), 178 (D3 `-Resume` maps to `--conversation`), 229 (V3), `skills/feature/stages/design-review.md` line 88, `skills/delegate/SKILL.md` `Move-SandboxChat`.
- **Finding & Recommendation:** Q6 asks whether `agy` keys a conversation to the workspace path. Cursor does, which is why `Move-SandboxChat` exists (it moves the chat folder to the current slot's hash). The design says "if it fails, resume is pinned to the slot of the first run or dropped for `agy` (a fresh session per round, as after a Cursor timeout)." But the implementation plan (lines 254–270) does not list a code path for pinning an `agy` run to a specific slot letter, and the stage files (`design-review.md`, `signoff.md`) are not updated to say "an `agy` lens that needs a second round starts fresh, no `-Resume`." If V3 fails, the build will discover at sign-off that `agy` resume is broken, with no designed fallback in the plan. Either probe Q6 before lock (a P8: run `agy -p` in slot X, then `--conversation <id>` in slot Y, report whether it finds the conversation), or design the slot-pinning/fresh-session fallback into D3 and the stage files now.

### M6. The quota floor (5 %) is unjustified and likely miscalibrated for the 5-hour window.
- **Affected scope:** `docs/designs/model-roles.md` lines 129 (`quotaFloorPercent: 5`), 196 (D5), 18 (Problem: "99M Gemini 4 Neon tokens a week").
- **Finding & Recommendation:** The floor applies to *both* the 5-hour and weekly windows. The design gives a weekly figure (~99M tokens, external measurement) but no 5-hour figure. A judgement lens is 0.3–1M tokens and a worker 1–3M. If the 5-hour window refreshes to, say, 15M tokens, 5 % = 750k tokens — below one worker task — so a worker could be blocked from starting even when 95 % of the window is unused. Conversely, near the weekly cap, 5 % of 99M ≈ 5M tokens is plenty for several runs, so the weekly floor is loose. The 5 % number is asserted, not justified. Recommend: state the 5-hour window size (probe it, or cite the source), and set the floor to "max(5 %, one worker task's worth of tokens)" so a worker is never blocked by a floor smaller than its own run. At minimum, document the calibration.

---

## Nit

### N1. `blockedModelPatterns` adds `gpt` globally, affecting Cursor too.
- **Affected scope:** line 158 (`blockedModelPatterns: ["claude", "^auto$", "gpt"]`), line 156 ("now applies to both agents").
- **Finding & Recommendation:** The existing list is `["claude", "^auto$"]` (`skills/delegate/models.json`). Adding `gpt` to the shared list means Cursor workers can no longer use any `gpt-*` model either, not just `agy`. The design's only justification is "agy models lists Claude and GPT models; both are blocked." If Cursor offers a GPT model the user might want later, it is now blocked with no documented reason. Either scope the blocklist per agent (e.g., `agents.cursor.blockedModelPatterns`, `agents.agy.blockedModelPatterns`) or explicitly justify in D1 that no Cursor GPT model is wanted.

### N2. `maxLive: 1` in config vs. a hardcoded mutex.
- **Affected scope:** line 129 (`"agy": { "enabled": true, "maxLive": 1, ... }`), line 184 (mutex `xagent.agy`).
- **Finding & Recommendation:** `maxLive` is in config but the mutex name is hardcoded and the design says "at most one `agy` run at a time" unconditionally. If a user sets `maxLive: 2`, nothing changes. Either make the mutex count respect `maxLive` (a semaphore), or drop `maxLive` from the config and state in D3 that the limit is fixed at 1.

### N3. `-From 2` assumes candidate 2 is a different family; the design drops the explicit cross-family guidance.
- **Affected scope:** lines 168 (D2 `-From`), 285 (D7 stage text), `skills/feature/stages/design-review.md` line 88.
- **Finding & Recommendation:** The current ladder (`design-review.md:88`) explicitly crosses families: Grok→GLM, GLM→Grok. The new ladder is "rerun once with `-From 2`." Today's proposed roles do cross families at candidate 2 (judge-a/b/c, drift, readiness), so it works. But if a future config has a role whose candidates are the same family (e.g., `[grok-4.7-medium, grok-4.7-high]`), `-From 2` no longer gives family diversity and the design's stated review-diversity goal is silently lost. Add a note in D1/D2 that a role used by a lens should have candidates from different families, or have `doctor` warn when a lens role's candidates are all one family.

### N4. No consolidated "Risks & Mitigations" section, though the content is present.
- **Affected scope:** whole document.
- **Finding & Recommendation:** The standard lists "Risks & Mitigations" as a required section. The design scatters risks across Problem, Goals, Probes, Decided, and Alternatives, and the content is largely there (terms, quota, shared-home leak, login-file copy). But there is no single section a fresh reader can scan for "what are this feature's failure modes and how are they mitigated." Consider a short consolidated table at the end, even if it duplicates one-line summaries of risks already discussed.

### N5. No success metric for the Gemini trial; the author "decides" subjectively.
- **Affected scope:** lines 39 (G5), 218–221 (D8).
- **Finding & Recommendation:** G5 says "the result decides which roles keep it," and D8 records "time, tokens, review rounds, findings the lead had to fix." But there is no threshold for keep-vs-remove. A "decision" with no criteria is a Non-Goal masquerading as a Goal. State a coarse bar: e.g., "Gemini stays in a role if its trial run completes within 1.5× the Composer run's wall-clock and tokens, and produces no more findings the lead had to fix than the Composer run on a comparable task."

### N6. `agy usage` is spawned before and after every `agy` candidate; no caching.
- **Affected scope:** lines 196–199 (D5), line 211 (D6 doctor caches `agy models` "for the call").
- **Finding & Recommendation:** `doctor` caches `agy models` per call, but the runtime path spawns `agy usage` before *and* after each `agy` candidate. A review with two `agy` lenses across two rounds is 4+ `agy usage` process spawns (each is a slow Windows process spawn). Consider a short TTL cache (e.g., 30 s) for `agy usage` results within a single `delegate.ps1` invocation, so a burst of lenses doesn't re-probe the quota repeatedly.

### N7. "Three seats instead of two: the Claude lead plus three other families" is slightly misleading.
- **Affected scope:** line 154.
- **Finding & Recommendation:** The `council` list has three entries (`council-a/b/c`), and the lead is separate. So the council is 3 non-lead seats + 1 lead = 4 members. The phrasing "the Claude lead plus three other families" reads as 4 voting members, which is correct, but "Three seats instead of two" refers only to non-lead seats. A fresh reader may briefly think the council shrank. Reword to "Three non-lead seats instead of two (plus the Claude lead, as today)."

---

## Standard compliance summary

- **Problem Statement:** present (lines 12–18).
- **Goals & Non-Goals:** present (lines 26–40); Non-Goals are crisp.
- **Proposed Architecture:** present (lines 100–211, D1–D8).
- **Alternatives Considered:** present and strong (lines 234–243); meets the Alternatives Rule — each rejection has a concrete technical reason, several probe-backed. No rejection is attributed to a maintainer without a link.
- **Risks & Mitigations:** content present but not consolidated (N4); the one risk whose consequence is account suspension (B1) is under-stated.
- **Open Questions:** present and honest (Q3, Q5, Q6), but two of them (Q5, Q6) gate behavior the implementation plan already commits to (MContinuing the standard compliance summary and final verdict.

- **Open Questions (continued):** Q5 (token refresh inside container) and Q6 (agy conversation keyed to workspace path) gate behavior the implementation plan already commits to. Q5 is deferred to V2 (live check) but D3's copy-back logic assumes it works; Q6 is deferred to V3 but D3's `-Resume → --conversation` mapping assumes it works. These should be probes before lock, not live checks after build (M4, M5).
- **Success metrics:** absent (N5).

## Verdict

The spec is strong on architecture, alternatives, and honest probing of `agy` behavior. It does **not** pass the standard as-is. The blockers to passage:

1. **B1** — the D-B terms reading is load-bearing and not safe; it must be escalated to the user for explicit sign-off and the consequence (account suspension) must be stated in the document.
2. **M1** — the `lenses` map silently reassigns two lenses to Gemini, contradicting the "measured trial" framing.
3. **M2** — the D-C mutex interaction with the D8 trial is unanalyzed and undermines the trial's validity.
4. **M3** — `agy usage` parsing is not fail-closed.
5. **M4** — a sandboxed `agy` worker is unprobed; the AppContainer grant set is asserted, not tested.
6. **M5** — `agy` worker `-Resume` across slots is conditional on an unprobed property with no designed fallback.
7. **M6** — the 5 % quota floor is unjustified and likely miscalibrated for the 5-hour window.

The Nits (N1–N7) are cleanup. With B1 escalated and M1–M6 addressed (mostly by adding probes before lock, tightening the parse, and reconciling D8 with D-C), this spec would pass.
