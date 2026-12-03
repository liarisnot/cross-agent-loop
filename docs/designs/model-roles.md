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
*   **Quota dashboards.** We do not show or track Antigravity's remaining quota (T3 Code was told to remove exactly that, after scraping internal endpoints). `delegate.ps1` calls the documented `agy usage` subcommand only to decide whether a run may start and why one failed (D5).

## Open Questions

*   **Q3. How does a quota error look?** Not probed: the quota was nowhere near its limit, and exhausting it on purpose would cost a week of Gemini. D5 uses `agy usage` (P4) instead of matching an error text.
*   **Q5. Does the login survive a token refresh inside the container?** The access token lasts one hour (P6b). A run after that must refresh it with the refresh token in the run's copy of the login file. First live check of the build (Verification, V2).
*   **Q6. Does `agy` key a conversation to the workspace path?** Cursor does (`Move-SandboxChat` exists for that). If `agy` does too, `-Resume` on a different slot letter loses the conversation. Checked in V3; if it fails, resume is pinned to the slot of the first run or dropped for `agy` (a fresh session per round, as after a Cursor timeout).

### Decided

*   **D-A. `agy` runs in our AppContainer (author, 2026-12-02, option B).** Not unsandboxed, and not only in read-only roles. Basis: P3, P5, P6.
*   **D-B. Each task gets its own `agy` home, holding a copy of `agy`'s own login file (author, 2026-12-02).** The author does not want context to pass between tasks, even inside this repo. A shared home would leak every earlier run's transcript (`conversations\`, `brain\`, `conversation_summaries.db`), with or without parallel runs. The login is made once, inside a container, with `agy`'s own login command (P6), and stored in a login folder outside every worktree. Each run's home gets a copy of only the file `antigravity-oauth-token`. **Terms reading:** section 6 forbids using Antigravity credentials "directly within third-party software, or in tools or services outside the official runtime". Here the file is only ever read by the unmodified `agy`; our script only moves it between `agy` homes, as `Copy-SandboxLoginFile` already does for Cursor's `auth.json`. The author accepted this reading. If Google ever says otherwise, the fallback is one sign-in per task (D-B is then a config switch, not a redesign).
*   **D-C. At most one `agy` run at a time (author, 2026-12-02).** Across the whole machine, not per feature. It keeps quota use predictable and removes the remaining shared-state risks (the master login file being written back by two runs at once).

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

## Critical User Journeys (CUJs)

### CUJ 1: Swap a model Cursor dropped

*   **Given**: Cursor removed `glm-5.2-high`; `feature.ps1 doctor` reports `role judge-b: candidate 1 cursor/glm-5.2-high not offered by agent --list-models`.
*   **When**: The user (or the lead, asked in plain words) edits `skills/delegate/models.json` and replaces that candidate with another model.
*   **Then**: `doctor` reports every role ready. No other file changes. The next review lens or council seat that used GLM runs on the new model, and `runs.jsonl` records the role and the model.

### CUJ 2: First Gemini run on a new machine

*   **Given**: `models.json` has a role whose first candidate is `agy`, and no `agy` login exists for the sandbox.
*   **When**: The lead starts a run in that role.
*   **Then**: `delegate.ps1` fails with `sandbox: agy not signed in` and the one-line fix. The lead runs `delegate.ps1 -AgyLogin`, shows the user the Google URL it prints, the user saves the code to the file it names, and the login is stored. The lead retries the run, which succeeds in the sandbox.

### CUJ 3: Gemini quota runs out during a design review

*   **Given**: A design review is running lenses; role `judge-c` lists `agy/gemini-4-neon-medium`, then `cursor/glm-5.2-high`; the Gemini 5-hour window is used up.
*   **When**: The lead starts a lens in `judge-c`.
*   **Then**: `delegate.ps1` reads `agy usage`, sees the window at or below the floor, skips that candidate without starting `agy`, runs the lens on `cursor/glm-5.2-high`, and reports `fallbacks: [{agent: agy, model: ..., reason: "quota: five-hour 1%"}]`. The lead logs one decision line. Nothing spends AI credits.

### CUJ 4: A Gemini worker cannot see another task's history

*   **Given**: Task `t1` ran on Gemini and is in review (its worktree, with its `agy` home, still exists).
*   **When**: Task `t2` starts on Gemini.
*   **Then**: `t2`'s `agy` home is a fresh folder inside `t2`'s worktree holding only the login file; `t1`'s home is not granted to `t2`'s container. `t2` cannot list or read `t1`'s conversations.

## Technical Plan

### Overview

```text
 lead (Claude Code)
   |  feature.ps1 / stage text name ROLES only (judge-a, worker, council ...)
   v
 delegate.ps1 -Role <role>  ------------------->  models.json
   |  resolve role -> candidates [{agent, model}, ...]       roles, lenses, council, agents
   |  for each candidate: pre-check (agy: usage floor, one-run lock)
   |                      launch; on usage/quota failure -> next candidate
   v
 Sandbox.psm1  New-SandboxRun -Agent cursor|agy
   |  cursor: runtime copy + JS patches + Cursor login copies (as today)
   |  agy:    read grant on the agy install folder, NO patches,
   |          run home <worktree>\.xagent\sandbox\home gets a copy of
   |          antigravity-oauth-token from the agy login folder
   v
 AppContainer (slot X or Y)
```

### D1. Roles in `models.json`

`models.json` gets a new shape (version 2). The old keys (`profiles.*.model`, `profiles.council.seats`, `seats.*`, `agy.enabled`) are removed, and `delegate.ps1` refuses a file without `"version": 2` with a message that names the new shape.

```json
{
  "version": 2,
  "agents": {
    "cursor": { "enabled": true },
    "agy":    { "enabled": true, "maxLive": 1, "quotaFloorPercent": 5 }
  },
  "roles": {
    "worker":      [ { "agent": "cursor", "model": "composer-2.5" } ],
    "worker-hard": [ { "agent": "cursor", "model": "grok-4.7-high" } ],
    "preflight":   [ { "agent": "cursor", "model": "composer-2.5" } ],
    "readiness":   [ { "agent": "cursor", "model": "deepseek-v41-flash-1017-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "judge-a":     [ { "agent": "cursor", "model": "grok-4.7-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "judge-b":     [ { "agent": "cursor", "model": "glm-5.2-high" },
                     { "agent": "cursor", "model": "grok-4.7-medium" } ],
    "judge-c":     [ { "agent": "agy",    "model": "gemini-4-neon-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "council-a":   [ { "agent": "cursor", "model": "grok-4.7-high" } ],
    "council-b":   [ { "agent": "cursor", "model": "glm-5.2-high" } ],
    "council-c":   [ { "agent": "agy",    "model": "gemini-4-neon-high" } ],
    "drift":       [ { "agent": "cursor", "model": "grok-4.7-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ]
  },
  "profiles": { "worker": "worker", "code-hard": "worker-hard" },
  "lenses": {
    "comprehension": "preflight", "implementation_readiness": "readiness",
    "zoom_out": "judge-a", "structural": "judge-a", "codebase_details": "judge-c",
    "inventive_catalyst": "judge-b", "design_critic": "judge-c", "style": "judge-b",
    "drift_report": "drift"
  },
  "council": [ "council-a", "council-b", "council-c" ],
  "blockedModelPatterns": [ "claude", "^auto$", "gpt" ]
}
```

*   **Role names are jobs, not vendors.** A role is an ordered list of candidates. Candidate 1 is used; later ones only on the failures D5 lists.
*   **`lenses`** replaces `Get-ReviewRunModel`'s hard-coded switch. Gemini starts on `design_critic` and `codebase_details` (G5); moving a lens is one edit.
*   **`council`** lists the seats a council runs, in order. Three seats instead of two: the Claude lead plus three other families. A seat whose candidates all fail is reported, and the council goes on with the seats that ran (at least two; otherwise it is a failed council).
*   **`blockedModelPatterns`** now applies to both agents. `agy models` lists Claude and GPT models (P4's "Claude and GPT models" quota line); both are blocked.
*   **`agents.<name>.enabled: false`** skips every candidate of that agent, so turning Gemini off is one edit, and every role still runs on its other candidates.

### D2. `delegate.ps1 -Role`

*   New parameter `-Role <name>`: resolves the role's candidates and runs the first usable one. `-Profile` stays and still means the kind of run (`code`, `code-hard`, `review`, `council`: write access, mode, schema). `-Agent` and `-Model` stay for manual runs and override the role; when `-Role` is given, `-Agent` and `-Model` are refused.
*   Default role when `-Role` is omitted: `code` -> `worker`, `code-hard` -> `worker-hard`, `review` -> `lenses[<persona>]`, `council` -> the role named by `-Seat` (now a role name, for example `-Seat council-c`).
*   `-From <n>` starts at candidate `n` (1-based). The stage files use it for the "lens ended without a report" ladder: rerun once with `-From 2` instead of naming a model.
*   The summary JSON gains `role`, `candidate` (1-based index used) and `fallbacks` (a list of `{agent, model, reason}` for skipped or failed candidates). `agent` and `model` report the candidate that ran. `runs.jsonl` gets `role` too.
*   `-Status <taskId>` is **not** part of this feature (it is the plugin-packaging follow-up).

### D3. `agy` in the sandbox

*   **Launch.** `New-SandboxRun` gets `-Agent cursor|agy`. For `agy`:
    *   No runtime copy and no patch of any kind (G4). The container gets read and execute on the `agy` install folder (`%LOCALAPPDATA%\agy\bin`, overridable with `XAGENT_AGY_ROOT` for tests) and runs `agy.exe` from there. That folder is added to `PATH` inside the container.
    *   The run home is the existing `<worktree>\.xagent\sandbox\home` (`USERPROFILE`, `APPDATA` and `LOCALAPPDATA` already point there). So the `agy` home is per worktree: per task for workers (it survives review rounds, so `-Resume` can find the conversation), and per run for read-only lenses and council seats (each gets its own detached worktree). Removing the worktree removes the history (D-B).
    *   Before launch: copy `antigravity-oauth-token` from the login folder to `<run home>\.gemini\antigravity-cli\antigravity-oauth-token`. Nothing else from the login folder is copied.
    *   After the run, in `Stop-SandboxRun`: if the run's copy is newer than the login folder's, copy it back under the agy lock (so a refreshed or rotated token is kept), then delete the run's copy (as `auth.json` is deleted today). A failed copy-back is a `sandboxNotes` entry, never a run failure.
*   **Login folder.** `%LOCALAPPDATA%\xagent\agy-login\` (overridable with `XAGENT_AGY_LOGIN` for tests). It is added to the sandbox's protected folders, so no read-list entry can expose it, and it is granted to a container only during `-AgyLogin`.
*   **`delegate.ps1 -AgyLogin`.** Runs `agy acp --login` in a slot container with `USERPROFILE` (and the other home variables) set to the login folder. It writes the login URL to stdout as one JSON line `{"status":"waiting","url":"...","codeFile":"<path>"}`, waits up to 10 minutes for the code file, passes the code to `agy`, deletes the code file, and prints `{"status":"signed-in"}` or `{"status":"failed","error":...}`. It never prints or logs the token. The flow is the one P6 proved.
*   **`delegate.ps1 -AgyLogout`.** Deletes the login folder (asks nothing; the lead runs it only when the user asks).
*   **Prompts.** Read-only runs pass the task file by path, with `--mode plan` and `--json-schema` (P2); the 28,000-character embedding is removed. Workers run with `--dangerously-skip-permissions`; `agy`'s own `--sandbox` is not used (P3: it adds nothing the container does not already do, and it would block a worker's network, which Cursor workers have). `-Resume` maps to `--conversation <id>`.
*   **One `agy` run at a time (D-C).** A named mutex `xagent.agy` held for the life of each `agy` run (including `-AgyLogin`). A second `agy` candidate that cannot take the mutex within 30 seconds is skipped with reason `busy: another agy run is live` and the role moves to its next candidate. Workers whose role has no other candidate wait for the mutex up to their `-TimeoutSec`.

### D4. The terms guard

Written into `delegate.ps1` and the delegate SKILL.md, and checked by tests:

*   `agy` is only ever started as `agy.exe` from its install folder, with flags from this list: `-p`, `--output-format json`, `--json-schema`, `--model`, `--mode plan`, `--dangerously-skip-permissions`, `--conversation`, `acp --login`, `models`, `usage`. A test asserts the built command line uses no other flag.
*   No file of `agy`'s install folder is ever written by the harness.
*   The login file is only copied between `agy` homes (D-B); it is never read, parsed or sent anywhere by the harness. A test asserts the harness opens it only through a file copy.
*   No call to any Google endpoint other than through `agy` itself.

### D5. Quota and usage-limit fallback

*   **Before an `agy` candidate runs:** run `agy usage` on the host (the host login, P4) and parse the two `Gemini Models` lines. If either `Remaining` percentage is at or below `agents.agy.quotaFloorPercent` (default 5), skip the candidate with reason `quota: <window> <n>%`. If `agy usage` itself fails, skip with reason `quota: unknown (<error>)`. This is also the overage guard: a run never starts close to the end of the included quota.
*   **After an `agy` run fails** (`status` not `SUCCESS`, or a non-zero exit with no result): run `agy usage` again. If a window is now at or below the floor, the failure is a quota stop for that candidate: record it in `fallbacks` and run the next candidate. Otherwise it is an ordinary failed run (the existing retry rules apply).
*   **Cursor:** the existing usage-limit detection becomes a candidate fallback too, not an immediate stop. Only when every candidate of the role has been skipped or failed on usage is it the old "usage limit" problem stop.
*   **Worker fallbacks stay inside the same tier:** `worker` falls back only to candidates listed for `worker`. Moving a task to `code-hard` is still the lead's escalation, as today.
*   The user's AI-credit setting is outside our control. The SKILL.md and README tell the user to keep AI credits from being spent automatically, and the floor keeps runs away from the edge.

### D6. `doctor` and `feature.ps1`

*   `feature.ps1 doctor` (and `delegate.ps1 -SandboxCheck`) checks, for each role and candidate: the agent is enabled and installed; the model is offered (`agent --list-models` for Cursor, `agy models` for `agy`, each read once and cached for the call); the model does not match `blockedModelPatterns`; for `agy`, a login exists in the login folder. Output: one line per problem, naming the role (`role judge-c: candidate 1 agy/gemini-4-neon-medium: not signed in; run delegate.ps1 -AgyLogin`). A role with at least one usable candidate is `warn`; a role with none is `fail`.
*   `Get-ReviewRunModel` is replaced by a lookup in `lenses`; `status.reviewRuns` reports `role` (and keeps `model` as "candidate 1, for display").
*   `schedule` returns each task's `role` (`worker` or `worker-hard`) instead of a model.
*   The plan schema is unchanged (`profile` stays `code` or `code-hard`).

### D7. Skill text

Every model id leaves the stage files and the delegate SKILL.md's instructions. Commands pass `-Role` (or rely on the default role), and the fallback ladders say "rerun once with `-From 2`". The delegate SKILL.md model table is replaced by a short explanation of roles and a pointer to `models.json`. The rule "Never use the Antigravity agent (`agy`) with `delegate.ps1`" is removed from the feature SKILL.md and replaced with D4's summary.

### D8. Gemini trial (G5)

After the build, as part of sign-off's live check:

*   Review lenses `design_critic` and `codebase_details` and council seat `council-c` run on Gemini for the rest of this feature's own review and every feature after it, until the author moves them.
*   Two worker tasks from this feature's own build run on `agy/gemini-4-neon-medium` (set per task with `-Role` pointed at a temporary role `worker-gemini`), beside Composer on comparable tasks. Recorded in `docs/test-plan.md`: time, tokens, review rounds, findings the lead had to fix. The author then decides whether any role gets Gemini as candidate 1.

### Verification

*   **Pester, offline:** a fake `agy` in `skills/delegate/tests/fixtures/fake-agy` (like `fake-cursor`) that answers `-p`, `usage`, `models` and `acp --login` from scripted files. Tests: role resolution and defaults; `-From`; `-Role` with `-Model` refused; version-1 `models.json` refused; fallback on quota floor, on `agy usage` failure, on a failed run with the quota now low, on a Cursor usage-limit text; `agents.agy.enabled: false` skips; blocked patterns on both agents; the D4 flag list; the login-file copy in and out, never parsed; the mutex skip; `doctor` lines; `feature.ps1` lens lookup and `schedule` role.
*   **Live, on the host (the lead):**
    *   **V1** `-AgyLogin` from scratch, then a read-only lens on `judge-c` in the sandbox.
    *   **V2** (Q5) the same run more than one hour after the login: the token refreshes, and the login folder's file is updated by the copy-back.
    *   **V3** (Q6) a Gemini worker task with one `-Resume` round, landing on the other slot letter.
    *   **V4** (CUJ 4) two Gemini tasks one after the other: the second's container cannot list the first's `agy` home.
    *   **V5** (D-C) two `judge-c` lenses started together: one runs on Gemini, the other falls back to GLM with reason `busy`.
    *   **V6** `doctor` with a model renamed in `models.json` to one that does not exist.

## Alternatives Considered

*   **Drive `agy` through ACP (`agy acp`) instead of `agy -p`.** ACP gives streaming, session resume and a model per session over a stdio JSON-RPC protocol, and it is how T3 Code drives about ten agents with one adapter. Rejected by author: our runs are one-shot tasks that end in one JSON result, which `agy -p --output-format json --json-schema` returns (P2). ACP would add a protocol client to `delegate.ps1` for one agent, with no gain until we add a third CLI or want to steer a worker mid-task (Non-Goals).
*   **Use the host login read-only in the container.** Give the container read access to `agy`'s login. Rejected by author: P5 showed the host login lives in the Windows credential store, which an AppContainer cannot read; `~\.gemini\oauth_creds.json` is an old Gemini CLI file that `agy` does not use.
*   **Gemini only in read-only roles, unsandboxed (option A).** Plan mode on the host for judgement lenses and council seats; Cursor keeps every worker. Rejected by author (D-A): it rests on `agy`'s plan mode as the only guard, and it rules out Gemini as a worker before the trial can measure it.
*   **Unsandboxed `agy` with its own `--sandbox` (option C).** Rejected by author: P3 showed `agy --sandbox` on Windows blocks only shell network access; a worker wrote and read outside its folder with both its file tool and the shell.
*   **One shared `agy` home for all runs.** One login, resume on any slot, no login file copies. Rejected by author (D-B): every earlier run's transcripts, plans and summaries stay readable to every later run, so context leaks between tasks whether or not runs overlap. A one-run limit (D-C) does not fix that.
*   **One shared home with each task's history folders swapped in before each run.** No login copies. Rejected by author (D-B): it depends on knowing every place `agy` writes history; a new `agy` version that adds one would leak silently, and it only works one run at a time.
*   **A Gemini API key from Google AI Studio.** The FAQ's supported route for using Gemini inside another agent without the Antigravity harness. Rejected by author: pay-per-token billing, which the user ruled out on 2026-11-10; the AI Pro quota is already paid for.
*   **Keep vendor-named seats and add a `gemini` seat.** The smallest change: `seats.judgement[2]`, `council.seats.gemini`. Rejected by author: it leaves the 17 hard-coded model ids and the vendor-to-lens switch in `feature.ps1` (The Problem), so the next swap is still a ten-file edit, which is the request this feature answers (2026-11-20).
*   **Fallback across tiers** (a `worker` falling back to `worker-hard` when Composer is out). Rejected by author: it turns a quota event into a silent cost and model change; moving a task to `code-hard` stays the lead's escalation (D5).

## Detailed Implementation Plan

Every file this feature changes, creates or deletes. Paths are from the repo root.

### Config

*   **`skills/delegate/models.json`** (rewrite). Version 2 shape from D1: `agents`, `roles`, `profiles`, `lenses`, `council`, `blockedModelPatterns`. Removes `profiles.*.model`, `profiles.council.seats`, `seats.*` and `agy`. Why: G1, G2; the single file a swap edits.

### `delegate` scripts

*   **`skills/delegate/scripts/delegate.ps1`** (modify).
    *   Read `models.json` version 2; refuse any other version (`models.json: version 2 required; see docs/designs/model-roles.md D1`).
    *   New parameters `-Role`, `-From`, `-AgyLogin`, `-AgyLogout`. `-Seat` now names a council role (`council-a` and so on) and still names the read-only worktree. `-Role` with `-Agent` or `-Model` is refused.
    *   Role resolution (D2): default role per profile and persona; candidate loop from `-From`; per-candidate pre-check (agent enabled, blocked patterns, `agy` login exists, `agy` quota floor, `agy` mutex) and post-failure classification (D5); summary fields `role`, `candidate`, `fallbacks`; `runs.jsonl` gets `role`.
    *   `agy` launch (D3, D4): drops the `-NoSandbox`-only rule and the 28,000-character embedding; builds the command line from the D4 flag list only; task file by path; `--conversation` for `-Resume`; reads `usage` from the JSON for `runs.jsonl`; holds the `xagent.agy` mutex for the run.
    *   `-AgyLogin` and `-AgyLogout` (D3).
    *   Cursor usage-limit text: classified as a candidate fallback, not a final failure, until candidates run out.
    *   Why: G1, G4, G6, D-B, D-C.
*   **`skills/delegate/scripts/Sandbox.psm1`** (modify).
    *   `New-SandboxRun -Agent cursor|agy`. For `agy`: no runtime copy and no `Set-SandboxJsPatch`; read-and-execute grant on the `agy` install folder and that folder on `PATH`; copy `antigravity-oauth-token` from the login folder into the run home.
    *   `Stop-SandboxRun`: copy the run's token back when newer, under the `xagent.agy` mutex; delete the run's copy; failures go to `sandboxNotes`.
    *   Login folder (`XAGENT_AGY_LOGIN`, default `%LOCALAPPDATA%\xagent\agy-login`) added to the protected folders in `Add-SandboxProtectedFolders`.
    *   A helper for `-AgyLogin`: a slot container whose home variables point at the login folder, granted modify on it for that run only.
    *   Why: D3, D-A, D-B.
*   **`skills/delegate/scripts/AgyUsage.psm1`** (new). `Get-AgyUsage` runs `agy usage` (path overridable with `XAGENT_AGY_ROOT`) and returns `{ fiveHour, weekly, resetFiveHour, resetWeekly }` for the `Gemini Models` lines, or `{ error }`. `Test-AgyQuotaFloor` applies `quotaFloorPercent`. `Get-AgyModels` runs `agy models` and returns the ids. A separate module so the parsing is tested alone and `doctor` can import it without `delegate.ps1`. Why: D5, D6.
*   **`skills/delegate/scripts/Roles.psm1`** (new). `Read-ModelsConfig` (version check), `Resolve-RoleCandidates -Role -From`, `Get-DefaultRole -Profile -Persona -Seat`, `Test-ModelBlocked`. Shared by `delegate.ps1` and `feature.ps1`, so the lens map and defaults have one implementation. Why: G1, G2.

### `delegate` skill text and schemas

*   **`skills/delegate/SKILL.md`** (modify). Replace the Antigravity paragraph with the D4 summary and the 2026-12-01 terms reference; replace the model table with the role explanation and a pointer to `models.json`; examples use `-Role`; new rows for `-Role`, `-From`, `-AgyLogin`, `-AgyLogout`; council section with three seats; "First Gemini use" steps (CUJ 2); the AI-credit warning (D5). Remove every model id from instructions. Why: D7.
*   **`skills/delegate/review.schema.json`, `council.schema.json`, `result.schema.json`** (unchanged; listed because `agy` now receives them by `--json-schema`, as P2 tested).

### `feature` scripts and text

*   **`skills/feature/scripts/feature.ps1`** (modify).
    *   Import `Roles.psm1`; replace `Get-ReviewRunModel`'s switch with the `lenses` lookup; `status.reviewRuns` gains `role`.
    *   `schedule` tasks gain `role` and drop `model`.
    *   `doctor`: per-role, per-candidate checks (D6), using `agent --list-models` and `Get-AgyModels`; `agy` login check.
    *   The `models.json` validator around line 3190 rewritten for version 2.
    *   Why: G2, G3.
*   **`skills/feature/SKILL.md`** (modify). Remove "Never use the Antigravity agent (`agy`) with `delegate.ps1`"; council section runs the seats in `models.json`'s `council` list (each `-Seat <role>`), with the "at least two seats" rule; failed-seat handling unchanged otherwise. Why: D1, D7.
*   **`skills/feature/stages/build.md`** (modify). Preflight commands without `-Model` (default roles); escalation `-Profile code-hard` without `-Model`; build council with three seats; usage-limit paragraph rewritten for candidate fallback (D5). Why: D7.
*   **`skills/feature/stages/design-review.md`** (modify). The failed-lens ladder: "rerun once with `-From 2`; log a decision naming the model the summary reports". Why: D7.
*   **`skills/feature/stages/signoff.md`** (modify). Drift check by role `drift`; its ladder uses `-From 2`. Why: D7.
*   **`skills/feature/stages/status.md`** (modify, small). Report roles next to models where it lists review runs. Why: consistency with `status.reviewRuns`.

### Tests

*   **`skills/delegate/tests/fixtures/fake-agy/`** (new). `agy.cmd` plus a PowerShell script answering `-p` (scripted JSON result, scripted failure, scripted usage), `usage` (scripted lines), `models` (scripted list) and `acp --login` (prints a URL, reads a code from stdin, writes a fake token file). Logs every command line it receives, for the D4 flag test.
*   **`skills/delegate/tests/Roles.Tests.ps1`** (new). `Roles.psm1`: version check, resolution, defaults, `-From`, blocked patterns.
*   **`skills/delegate/tests/AgyUsage.Tests.ps1`** (new). Parsing of `agy usage` and `agy models` output, floor test, error paths.
*   **`skills/delegate/tests/DelegateLaunch.Tests.ps1`** (modify). Launch tests with fake Cursor and fake `agy`: fallback reasons, summary fields, D4 flag list, mutex skip, `-Role` and `-Model` refused, `-AgyLogin` JSON lines; Sandbox-tagged: an `agy` run in the container with the token copied in and back, and a second task unable to list the first's home (CUJ 4).
*   **`skills/delegate/tests/Sandbox.Tests.ps1`** (modify). Grant list for `-Agent agy` (install folder read, no runtime copy, no patch), protected login folder.
*   **`skills/feature/tests/feature.Tests.ps1`** and **`TestHelpers.ps1`** (modify). Fixtures write a version 2 `models.json`; lens lookup; `schedule` role; `doctor` role lines.

### Docs

*   **`docs/test-plan.md`** (modify). T0: the 2026-12-01 terms and FAQ wording checked on 2026-12-02 and the D-B reading; P1–P6b; live checks V1–V6; the D8 Gemini trial results.
*   **`README.md`** (modify). "Workers in v1" paragraph: `agy` runs again, under the new terms, in the sandbox; the roadmap line for swappable models checked; how to swap a model (one file).
*   **`docs/HANDOFF.md`** (modify). Close the "swappable models" open item; record the `agy` login folder as machine state.
*   **`docs/designs/model-roles.md`** (this file). Status line only, at lock.

### Order and seams (for the plan stage)

1.  `Roles.psm1` and `models.json` v2, with `Roles.Tests.ps1` (no behaviour change yet: nothing calls it).
2.  `delegate.ps1` role resolution and fallback for Cursor only, and `feature.ps1` lens lookup, `schedule` and `doctor` (Cursor checks). Old `-Model` paths keep working.
3.  `AgyUsage.psm1`, fake `agy`, and the `agy` launch path unsandboxed in tests (D4 flags, quota, mutex).
4.  `Sandbox.psm1` `-Agent agy`, `-AgyLogin`/`-AgyLogout`, token copy in and out; Sandbox-tagged tests.
5.  Skill text (D7), README, test plan. Live checks V1–V6.
6.  D8 trial during sign-off.
