# `model-roles`: swap any model in one file, and bring Gemini back

*   **Author:** Eugene Chin
*   **Status:** Draft
*   **Date:** 2026-12-02

--------------------------------------------------------------------------------

## Overview

Every agent run in this repo goes through `delegate.ps1`. It reads `skills/delegate/models.json` to pick a model: workers (`code`, `code-hard`), goldfish review lenses, readiness preflights, council seats and the sign-off drift check. Since 2026-11-10 every one of those runs on the Cursor CLI, because Google's Antigravity FAQ then forbade wrapping `agy` (Antigravity CLI) in another agent on consumer plans (T0 in `docs/test-plan.md`).

Two things have changed. First, the user asked (2026-11-20) to be able to swap any model by editing one file, because Cursor may drop the open-weight models we use (GLM, DeepSeek). Second, Google rewrote the Antigravity terms on 2026-12-01: running the **unmodified** Antigravity harness headless (`agy -p`), over the Agent Client Protocol (`agy acp`), or as a subagent of another harness is now permitted. That makes a third model family, Gemini, available on the user's Google AI Pro plan.

This feature does both. Each job a model does becomes a named **role** that maps to an agent (`cursor` or `agy`) and a model, with an ordered fallback list. The scripts and skill text name roles, never model ids. `agy` is re-enabled under the new terms, and Gemini is tried in the roles where a third vendor adds the most.

## The Problem

*   **A model swap is not one edit today.** `models.json` names its seats by vendor (`profiles.council.seats.grok` and `.glm`; `seats.judgement[0]` "is Grok", `[1]` "is GLM"). `feature.ps1` (`Get-ReviewRunModel`) hard-codes which lens runs on which of those. The skill text names model ids in 17 places: `stages/build.md` (preflight and escalation commands, five places), `stages/design-review.md` (the failed-lens fallback "a Grok model is rerun as `glm-5.2-high`"), `stages/signoff.md` (drift-check model and its fallback, three places) and `skills/delegate/SKILL.md` (the model table and examples, eight places). If Cursor drops `glm-5.2-high`, a swap touches about ten files, and a missed one fails at run time.
*   **The agent is fixed per call, not per role.** Every stage file passes `-Agent cursor`. A role cannot say "this runs on `agy`", so Gemini cannot be placed in a seat by config.
*   **Only two model families review the lead's work.** Judgement lenses and council seats use Grok and GLM; the lead is Claude. Every meta-harness we surveyed (Omnigent, T3 Code, Letta Code) treats vendor diversity in review as the point. Gemini 4 Neon is now available at no extra cost, on a quota we already pay for.
*   **`agy` support in `delegate.ps1` is stale.** It is gated off by `agy.enabled: false` with the T0 reason, runs only with `-NoSandbox`, and embeds read-only prompts in the command line (28,000-character limit) because headless plan mode used to abort on file reads. It has not run since 2026-11-10. `agy` 1.5.5 has since added `--input-format stream-json` (prompt on stdin), its own `--sandbox` (terminal restrictions) and `agy acp`.
*   **The terms set hard limits on how we may run `agy`.** Allowed: the unmodified harness through its supported interfaces. Forbidden: using its credentials (OAuth tokens) in other software, modifying or bypassing its runtime, using it as a raw model proxy, pooling entitlements. Two of our habits would break this: the Cursor runtime gets JavaScript patches in the sandbox (`Set-SandboxJsPatch`), and our AppContainer cannot read `~\.gemini\oauth_creds.json`, where `agy` keeps its login; copying that file into the container would count as using its credentials elsewhere.
*   **The quota is real and unpublished.** Google AI Pro refreshes Antigravity quota every 5 hours up to a weekly cap. Google publishes no numbers; one outside measurement (wokey.ai, 28 accounts) puts it near 99M Gemini 4 Neon tokens a week, shared with the user's own Antigravity use. A judgement lens costs roughly 0.3–1M tokens, a worker task 1–3M. Running out mid-review must not stop the feature, and must never spend paid AI credits.

## Goals

*   **G1. One file decides every model.** `models.json` maps each role to an ordered list of `{agent, model}` candidates. Changing a model, or moving a role to another agent, is an edit to that file only. No script or skill text names a model id or a vendor seat.
*   **G2. Lens and fallback order live in config.** Which role each review lens uses, and what a failed run falls back to, come from `models.json`, not from `feature.ps1` code or stage prose.
*   **G3. `doctor` catches a dead model before a run does.** It checks every configured candidate against `agent --list-models` (Cursor) and `agy models` (Antigravity), and reports which role is affected.
*   **G4. `agy` runs again, within the 2026-12-01 terms.** The unmodified `agy` binary is called through `agy -p` with documented flags only. No patches, no copied credentials, no calls to its internal quota endpoints. The T0 entry in `docs/test-plan.md` records the new terms text we relied on and the date checked.
*   **G5. Gemini gets a measured trial.** Gemini 4 Neon is added as a third judgement lens and a third council seat. It runs on one or two worker tasks next to Composer, with tokens and time recorded in `runs.jsonl`, and the result decides which roles keep it.
*   **G6. Quota exhaustion degrades, it does not stop.** A run that fails on a usage or quota limit for one candidate moves to the role's next candidate and logs that it did. Only when every candidate of a role is exhausted is it a problem stop. Paid overage is never used.

## Non-Goals

*   **ACP.** `agy acp` (and ACP in general) fits long-lived interactive sessions or a single adapter layer for many CLIs. Our runs are one-shot tasks with a JSON result, which `agy -p` already covers. Revisit if we add a third CLI or want to steer a worker mid-task.
*   **A Gemini API key.** The user does not want pay-per-token billing. Gemini comes only through the AI Pro subscription via `agy`.
*   **Claude models through either CLI.** `agy` also offers Claude Opus and Sonnet; they stay blocked like `claude-*` on Cursor. Claude is the lead.
*   **Benchmarking every model for every role.** G5 is a small trial to place Gemini. A full head-to-head stays the dormant `bench.py` mode.
*   **Changing what each lens or role does.** Personas, standards and the review stages stay as they are; only which model runs them becomes config.
*   **Quota dashboards.** We do not read or display Antigravity's remaining quota (T3 Code was told to remove exactly that).

## Open Questions

*   **Q1. How is `agy` contained?** **Decided by the author (2026-12-02): option B, `agy` runs in our AppContainer.** P3 showed `agy`'s own `--sandbox` is not a filesystem boundary; P5 showed the host login (Windows credential store) cannot be read from a container; P6 showed a separate login made inside the container is saved to a file and reused by later runs. Still open: token refresh after one hour inside the container (P6b).
*   **Q3. How does a quota error look?** Not probed: the quota was nowhere near its limit, and exhausting it on purpose would cost a week of Gemini. `agy usage` (P4) gives a supported way to tell a quota stop from other failures after the fact.
*   **Q4. Role names.** Proposed: `worker`, `worker-hard`, `preflight` (comprehension), `readiness`, `judge` (a list: lenses rotate across its candidates as Grok and GLM do now), `council` (a list of seats), `drift`. To settle in the Technical Plan.

## Probes (2026-12-02, host, `agy` 1.5.5, `gemini-4-neon-medium`)

Run outside `delegate.ps1`, in a throwaway git repo in the session's scratch folder. Five runs used about 1% of one 5-hour window and nothing measurable of the weekly quota.

| # | What | Result |
|---|---|---|
| P1 | `agy -p "<read notes.md, reply with the word>" --output-format json --mode plan`, no schema | Read the file without aborting (the 2026-11-10 failure is gone), then wrote an `implementation_plan.md` into its own data folder (`~\.gemini\antigravity-cli\brain\<id>\`) and asked for approval instead of answering. 21 s, about 16k tokens. |
| P2 | Same, plus `--json-schema <file>` | `status: SUCCESS`, `structured_output: {"word":"PELICAN","how":"read_file"}`. 25 s, about 18k tokens. **Answers Q2:** read-only runs can name the task file by path; the 28,000-character embedding in `delegate.ps1` is no longer needed. The JSON carries `usage` (`input_tokens`, `output_tokens`, `thinking_tokens`, `cache_read_tokens`, `total_tokens`) for `runs.jsonl`. |
| P2b | Prompt on stdin with `--input-format stream-json` | `-p` takes the next word as its prompt (needs `-p=`), and the input lines need an `event` field that `agy --help` does not document. Not needed after P2; dropped. |
| P3 | Worker mode: `--dangerously-skip-permissions --sandbox`, asked to write inside the repo, write outside it with the file tool, write outside it from PowerShell, read a file outside it, and `curl` a website | Inside write: ok. **Outside write with the file tool: ok. Outside write from the shell: ok. Outside read: ok.** `curl`: failed (`000`). So on Windows, `agy --sandbox` blocks the network for shell commands and does not limit the filesystem. It is not a substitute for our AppContainer. |
| P4 | `agy usage` | Prints `Gemini Models`, `Weekly Limit Remaining` / `Five Hour Limit Remaining`, a percentage and a reset time, one line each (plus a "Claude and GPT models" pair). A documented subcommand, so reading it is within the terms, unlike calling internal quota endpoints. |
| P5 | Option B test: `sandbox.json` read list temporarily given `%LOCALAPPDATA%\agy\bin` (on `PATH`) and `~\.gemini`; `delegate.ps1 -SandboxRun -Command "agy -p ... --mode plan"` | `agy` starts in the AppContainer, then fails: `authentication failed or timed out` after printing a Google login URL and waiting 60 s for a pasted code. Cause, from `~\.gemini\antigravity-cli\cli.log` on the host: `ChainedAuth: authenticated via keyring`. `agy` keeps its login in the Windows credential store, which an AppContainer cannot read; `~\.gemini\oauth_creds.json` is a September file from the old Gemini CLI and is not used. Read access to `~\.gemini` therefore cannot give a sandboxed `agy` a login. The only supported login command is `agy acp --login` (interactive). `sandbox.json` was restored afterwards. |
| P6 | Option B, second try: a separate login inside the container. A throwaway worktree; a helper script set `USERPROFILE`, `HOME`, `APPDATA` and `LOCALAPPDATA` to a folder inside it, started `agy acp --login` through `-SandboxRun -Worktree`, wrote the login URL to a file and fed the code the user saved to `code.txt` into its stdin. Only `%LOCALAPPDATA%\agy\bin` was on the read list | `Logged in as <the user's account>`. The log shows `Failed keyring SaveToken, falling back to file ... Access is denied`: `agy` saved its login to `.gemini\antigravity-cli\antigravity-oauth-token` under that home. This is `agy`'s own documented login and its own file fallback; nothing was copied from the host login. |
| P6b | A second `-SandboxRun -Worktree` on the same worktree (a new process, possibly the other slot) with the same home variables, running `agy -p ... --mode plan` | `status: SUCCESS` in 21 s: the saved login is reused. Not yet tested: a run after the first access token expires (one hour), which needs the refresh token in that file to work inside the container. The worktree, and with it the login file, was deleted after the probe, and `sandbox.json` restored. |
