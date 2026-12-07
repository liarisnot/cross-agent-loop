# `model-roles`: swap any model in one file, and bring Gemini back

*   **Author:** Eugene Chin
*   **Status:** Approved
*   **Amended:** 2026-12-04, after sign-off. What the build and sign-off changed or found is written back into the sections below, each marked "(as built)". The note it came from is `docs/features/model-roles/as-built.md`; results (P9, V1–V6) are in `docs/test-plan.md`.
*   **Date:** 2026-12-02 (revised 2026-12-03 after design review round 1)

--------------------------------------------------------------------------------

## Overview

Every agent run in this repo goes through `delegate.ps1`. It reads `skills/delegate/models.json` to pick a model: workers (`code`, `code-hard`), goldfish review lenses, readiness preflights, council seats and the sign-off drift check. Since 2026-11-10 every one of those runs on the Cursor CLI, because Google's Antigravity FAQ then forbade wrapping `agy` (Antigravity CLI) in another agent on consumer plans (T0 in `docs/test-plan.md`).

Two things have changed. First, the user asked (2026-11-20) to be able to swap any model by editing one file, because Cursor may drop the open-weight models we use (GLM, DeepSeek). Second, Google rewrote the Antigravity terms on 2026-12-01: running the **unmodified** Antigravity harness headless (`agy -p`), over the Agent Client Protocol (`agy acp`), or as a subagent of another harness is now permitted. That makes a third model family, Gemini, available on the user's Google AI Pro plan.

This feature does both. Each job a model does becomes a named **role** that maps to an agent (`cursor` or `agy`) and a model, with an ordered fallback list. The scripts and skill text name roles, never model ids. `agy` is re-enabled under the new terms, inside our sandbox, for **read-only** roles: two review lenses and a third council seat. Gemini workers wait for a separate investigation (P7: shell commands do not yet run inside the container).

### Terms

*   **Lead:** the Claude Code session that plans, delegates, reviews and merges.
*   **Worker:** a write-capable run (`-Profile code` or `code-hard`) in its own git worktree.
*   **Goldfish lens:** a read-only review run with one persona (`-Profile review -Persona <name>`); it sees only the task file and the repo.
*   **Readiness preflight:** the `implementation_readiness` lens run on a task file before a worker starts.
*   **Council seat:** one read-only model answering a council question; the lead synthesizes the seats.
*   **Run kind:** `-Profile` (`code`, `code-hard`, `review`, `council`): write access, `agy`/Cursor mode and result schema.
*   **Slot:** one of the two sandbox drive letters (X and Y); each live sandboxed run holds one.
*   **`runs.jsonl`:** the per-run usage log in `%LOCALAPPDATA%\xagent\`.
*   **T0:** the Antigravity policy entry in `docs/test-plan.md`.

## The Problem

*   **A model swap is not one edit today.** `models.json` names its seats by vendor (`profiles.council.seats.grok` and `.glm`; `seats.judgement[0]` "is Grok", `[1]` "is GLM"). `feature.ps1` reads it in three private places: `Get-StatusPersonaModel` (line 391) hard-codes which lens runs on which seat, `Get-DelegateModelsMap` (line 1800) feeds `schedule`, and `Get-DoctorRequiredModelNames` (line 3179) feeds `doctor`. The skill text names model ids in 17 places: `stages/build.md` (preflight and escalation commands, five places), `stages/design-review.md` (the failed-lens fallback "a Grok model is rerun as `glm-5.2-high`"), `stages/signoff.md` (drift-check model and its fallback, three places) and `skills/delegate/SKILL.md` (the model table and examples, eight places); `stages/plan.md` and the `docs/HANDOFF.md` how-to pass `-Model` too. If Cursor drops `glm-5.2-high`, a swap touches about ten files, and a missed one fails at run time.
*   **The agent is fixed per call, not per role.** Every stage file passes `-Agent cursor`. A role cannot say "this runs on `agy`", so Gemini cannot be placed in a seat by config.
*   **Only two model families review the lead's work.** Judgement lenses and council seats use Grok and GLM; the lead is Claude. Every meta-harness we surveyed (Omnigent, T3 Code, Letta Code) uses models from several vendors for review. Gemini 4 Neon is now available on a quota we already pay for.
*   **`agy` support in `delegate.ps1` is stale.** It is gated off by `agy.enabled: false` with the T0 reason, runs only with `-NoSandbox`, and embeds read-only prompts in the command line (28,000-character limit) because headless plan mode used to abort on file reads. It has not run since 2026-11-10. `agy` 1.5.5 has since added `--input-format stream-json` (prompt on stdin), its own `--sandbox` (terminal restrictions) and `agy acp`.
*   **The terms set hard limits on how we may run `agy`.** Allowed: the unmodified harness through its supported interfaces. Forbidden: using its credentials (OAuth tokens) in other software, modifying or bypassing its runtime, using it as a raw model proxy, pooling entitlements. Two of our practices would break this: the Cursor runtime gets JavaScript patches in the sandbox (`Set-SandboxJsPatch`), and our AppContainer cannot read the Windows credential store, where `agy` keeps its host login (P5); copying that login into the container would count as using its credentials elsewhere.
*   **The quota is real and unpublished.** Google AI Pro refreshes Antigravity quota every 5 hours up to a weekly cap. Google publishes no numbers; one outside measurement (wokey.ai, 28 accounts) puts it near 99M Gemini 4 Neon tokens a week, shared with the user's own Antigravity use. A judgement lens costs roughly 0.3–1M tokens. Running out mid-review must not stop the feature, and must never spend paid AI credits.

## Goals

*   **G1. One file decides every model.** `models.json` maps each role to an ordered list of `{agent, model}` candidates. Changing a model, or moving a role to another agent, is an edit to that file only. No script or skill text names a model id or a vendor seat.
*   **G2. Lens and fallback order live in config.** Which role each review lens uses, and what a failed run falls back to, come from `models.json`, not from `feature.ps1` code or stage prose.
*   **G3. `doctor` catches a dead model before a run does.** It checks every configured candidate against `agent --list-models` (Cursor) and `agy models` (Antigravity), and reports which role is affected.
*   **G4. `agy` runs again, within the 2026-12-01 terms.** The unmodified `agy` binary is called through `agy -p` with documented flags only. No patches, no host credentials, no calls to its internal quota endpoints. The T0 entry in `docs/test-plan.md` records the new terms text we relied on and the date checked.
*   **G5. Gemini reviews from day one, and the first features measure it.** Gemini 4 Neon is candidate 1 for two judgement lenses and the third council seat. The reviews of the first features after this one are the trial: the author then decides which roles keep it (D8).
*   **G6. Gemini quota exhaustion degrades, it does not stop.** An `agy` candidate that is skipped before launch (quota floor, not signed in, busy) moves the run to the role's next candidate and logs why. An `agy` run that stops on quota after launch ends with a `quota stop` error, and the lead's retry then skips `agy` before launch (D5). Paid overage is never used.

## Non-Goals

*   **Gemini workers.** P7 showed `agy` cannot run shell commands inside our AppContainer (`CreateDesktop: Access is denied`), so a Gemini worker could not run tests or git. Investigating whether the container may safely be allowed to create a desktop is a separate session (author, 2026-12-03). Until then `agy` is refused for write-capable run kinds.
*   **ACP.** `agy acp` (and ACP in general) fits long-lived interactive sessions or a single adapter layer for many CLIs. Our runs are one-shot tasks with a JSON result, which `agy -p` already covers. Revisit if we add a third CLI or want to steer a worker mid-task.
*   **A Gemini API key.** The user does not want pay-per-token billing. Gemini comes only through the AI Pro subscription via `agy`.
*   **Using Claude models through either CLI.** `agy` also offers Claude Opus and Sonnet; they stay blocked like `claude-*` on Cursor. Claude is the lead.
*   **A ban on GPT models.** Our own `models.json` does not name one. Other users of the skills may configure one (author, 2026-12-03).
*   **Automatic fallback on a Cursor usage limit.** No Cursor usage-limit message has been observed (`docs/designs/feature-skill.md`, "Models and usage pools"), so there is nothing reliable to match. It stays the lead's problem stop.
*   **Benchmarking every model for every role.** D8 is a small trial to place Gemini. A full head-to-head stays the dormant `bench.py` mode.
*   **Changing what each lens or role does.** Personas, standards and the review stages stay as they are; only which model runs them becomes config.
*   **Quota dashboards.** We do not show or track Antigravity's remaining quota (T3 Code was told to remove exactly that, after scraping internal endpoints). `delegate.ps1` calls the documented `agy usage` subcommand only to decide whether a run may start and why one failed (D5).

## Open Questions

*   **Q3. How does a quota error look?** Not probed: the quota was nowhere near its limit, and exhausting it on purpose would cost a week of Gemini. D5 uses `agy usage` (P4) instead of matching an error text.
*   **Q5. Does the login survive a token refresh inside the container?** The access token lasts one hour. P9 (pending) runs the P7 login more than an hour after sign-in.
    *   **(as built)** Answered by P9 and V2: yes. The refresh token does not rotate. In practice the host pre-check (D5) finds the expired access token first, refreshes it and writes it back to the login folder's file, so later runs start with a fresh one. Nothing is copied back from a container.

### Decided

*   **Q1 / D-A. `agy` runs in our AppContainer (author, 2026-12-02, option B; narrowed 2026-12-03).** Not unsandboxed. Basis: P3 (`agy`'s own `--sandbox` is not a filesystem boundary), P5 (the host login cannot be read from a container), P6 (a separate login made inside the container works). After P7 the author limited `agy` to read-only run kinds until shell commands work in the container.
*   **Q2. `agy -p --mode plan` no longer aborts on a file read** (P1, P2). Read-only runs name the task file by path; the 28,000-character embedding is removed.
    *   **(as built)** This holds only when the model uses its file tools. In sign-off V1, `gemini-4-neon-medium` tried to read the task file with a shell command; plan mode denied it, and `agy` ended with `status: SUCCESS`, an empty `response` and `denied_actions`. Read-only `agy` prompts now say to read files with file tools only, and an empty answer is a failed run with `error: agy: no output (denied: <actions>)`, so the lens ladder's retry and `-From 2` apply (b3c058d).
*   **Q4. Role names** are jobs: `worker`, `worker-hard`, `preflight`, `readiness`, `judge-a`/`-b`/`-c`, `council-a`/`-b`/`-c`, `drift` (D1).
*   **Q6. Resume does not depend on the slot letter** (P8). `--conversation <id>` from slot X found a conversation started in slot Y, so council round 2 can resume an `agy` seat.
*   **D-B. Each run gets its own `agy` home, holding a copy of `agy`'s own login file (author, 2026-12-02).** The author does not want context to pass between tasks, even inside this repo. A shared home would leak every earlier run's transcript (`conversations\`, `brain\`, `conversation_summaries.db`), with or without parallel runs. The login is made once, inside a container, with `agy`'s own login command (P6), and stored in a login folder outside every worktree. Each run's home gets a copy of only the file `antigravity-oauth-token`. **Terms reading:** section 6 forbids using Antigravity credentials "directly within third-party software, or in tools or services outside the official runtime". Here the file is only ever read by the unmodified `agy`; our script only copies it between `agy` homes, as `Copy-SandboxLoginFile` already does for Cursor's `auth.json`. The author accepted this reading; its risk is in Risks and Mitigations.
*   **D-C. At most one `agy` run at a time (author, 2026-12-02).** Across the whole machine, not per feature. It keeps quota use predictable.
*   **D-D. Gemini is candidate 1 for its roles from the start (author, 2026-12-03).** The first features' reviews are the trial (G5, D8), not a manual-override trial first.

## Probes (2026-12-02 and 2026-12-03, `agy` 1.5.5, `gemini-4-neon-medium`)

P1–P4 ran on the host in a throwaway git repo in the session's scratch folder; P5–P8 ran in the sandbox through `delegate.ps1 -SandboxRun -Worktree` on a throwaway worktree, with `sandbox.json`'s read list temporarily holding `%LOCALAPPDATA%\agy\bin`. All probes together used a few percent of one 5-hour window.

| # | What | Result |
|---|---|---|
| P1 | `agy -p "<read notes.md, reply with the word>" --output-format json --mode plan`, no schema | Read the file without aborting (the 2026-11-10 failure is gone), then wrote an `implementation_plan.md` into its own data folder (`~\.gemini\antigravity-cli\brain\<id>\`) and asked for approval instead of answering. 21 s, about 16k tokens. |
| P2 | Same, plus `--json-schema <file>` | `status: SUCCESS`, `structured_output: {"word":"PELICAN","how":"read_file"}`. 25 s, about 18k tokens. Read-only runs can name the task file by path. The JSON carries `usage` (`input_tokens`, `output_tokens`, `thinking_tokens`, `cache_read_tokens`, `total_tokens`) for `runs.jsonl`. |
| P2b | Prompt on stdin with `--input-format stream-json` | `-p` takes the next word as its prompt (needs `-p=`), and the input lines need an `event` field that `agy --help` does not document. Not needed after P2; dropped. |
| P3 | Host, worker mode: `--dangerously-skip-permissions --sandbox`, asked to write inside the repo, write outside it with the file tool, write outside it from PowerShell, read a file outside it, and `curl` a website | Inside write: ok. **Outside write with the file tool: ok. Outside write from the shell: ok. Outside read: ok.** `curl`: failed (`000`). So on Windows, `agy --sandbox` blocks the network for shell commands and does not limit the filesystem. It is not a substitute for our AppContainer. |
| P4 | `agy usage` | Tab-separated lines: `Gemini Models`, `Weekly Limit Remaining` or `Five Hour Limit Remaining`, a percentage, a reset time; plus a "Claude and GPT models" pair. A documented subcommand, so reading it is within the terms, unlike calling internal quota endpoints. |
| P5 | `-SandboxRun -Command "agy -p ... --mode plan"`, read list also holding `~\.gemini` | Fails: `authentication failed or timed out` after printing a Google login URL. Host log: `ChainedAuth: authenticated via keyring`. `agy` keeps its host login in the Windows credential store, which an AppContainer cannot read. The only supported login command is `agy acp --login` (interactive). |
| P6 | A separate login inside the container: a helper script set `USERPROFILE`, `HOME`, `APPDATA` and `LOCALAPPDATA` to a folder in the worktree, started `agy acp --login`, wrote the login URL to a file and fed the code the user saved to a file into `agy`'s stdin | `Logged in as <the user's account>`. Log: `Failed keyring SaveToken, falling back to file ... Access is denied`: `agy` saved its login to `.gemini\antigravity-cli\antigravity-oauth-token` under that home. `agy`'s own login and its own file fallback; nothing copied from the host. |
| P6b | A second sandboxed run with the same home, `agy -p ... --mode plan` | `status: SUCCESS` in 21 s: the saved login is reused. |
| P6c | Sign-in usability (2026-12-03, five failed attempts before one success) | Each `agy acp --login` makes a new link, and only a code from that link is accepted (`invalid_grant: Invalid code verifier` otherwise). A code file read while the editor is still saving gives `Malformed auth code`. The failures came from the probe script showing the previous attempt's link and reading a half-saved file. `-AgyLogin` must clear the link file before each start, accept only a code file saved after the start, wait until the file is stable, and never delete the user's file (D3). |
| P7 | Sandboxed worker mode: `--dangerously-skip-permissions`, the P3 checks plus git, Python and PowerShell | In 24 s, about 15k tokens: write inside the worktree ok; **write outside with the file tool: `Access is denied`; read outside: `Access is denied`**. **Every shell command failed: `CreateDesktop: Access is denied`** (PowerShell write, `git status`, `curl`, `python --version`). `agy` starts commands on a separate desktop, which the AppContainer may not create. Its own terminal sandbox switched itself off (`CreateProcessSecurityEnvironment: There are no more endpoints available from the endpoint mapper`): the container blocks the system service it uses. The machine runs Windows 11 26H2; the log's "requires 24H2" text is `agy`'s generic hint. We do not use that sandbox (P3). |
| P8 | Resume across slots: P7 ran on slot Y; a dummy run held Y, and `agy -p "<what was the code word>" --conversation <P7 id>` ran on slot X | `MARMOT`, the word given in P7. Resume works across slot letters. |
| P9 | The P7 home more than one hour after sign-in (Q5) | **(as built)** Run during the build: 61 minutes after sign-in a sandboxed run from that home succeeded and refreshed the access token; a run from a copy taken before the refresh also succeeded, so the refresh token does not rotate. Details in `docs/test-plan.md`. |

## Critical User Journeys (CUJs)

### CUJ 1: Swap a model Cursor dropped

*   **Given**: Cursor removed `glm-5.2-high`; `feature.ps1 doctor` reports `role judge-b: candidate 1 cursor/glm-5.2-high not offered by agent --list-models`.
*   **When**: The user (or the lead, asked in plain words) edits `skills/delegate/models.json` and replaces that candidate with another model.
*   **Then**: `doctor` reports every role ready. No other file changes. The next review lens or council seat that used GLM runs on the new model, and `runs.jsonl` records the role and the model.
*   **(as built)** `doctor` words the missing model as `<model>: not offered` in the `role judge-b` row. When the Cursor CLI itself fails (missing, not logged in, `--list-models` timeout), every role row fails with that one detail, and `agy` candidates are not checked separately. Accepted.

### CUJ 2: First Gemini run on a new machine

*   **Given**: `models.json` has a role whose first candidate is `agy`, and no `agy` login exists for the sandbox.
*   **When**: The lead starts a lens in that role.
*   **Then**: `delegate.ps1` skips the `agy` candidate with reason `agy: not signed in; run delegate.ps1 -AgyLogin`, runs the next candidate, and reports the fallback. The lead tells the user, runs `delegate.ps1 -AgyLogin`, shows the user the Google URL it prints, and the user saves the code to the file it names. Later lenses in that role run on Gemini in the sandbox.

### CUJ 3: Gemini quota runs out during a design review

*   **Given**: A design review is running lenses; role `judge-c` lists `agy/gemini-4-neon-medium`, then `cursor/glm-5.2-high`; the Gemini 5-hour window is used up.
*   **When**: The lead starts a lens in `judge-c`.
*   **Then**: `delegate.ps1` reads `agy usage`, sees the window at or below the floor, skips that candidate without starting `agy`, runs the lens on `cursor/glm-5.2-high`, and reports `fallbacks: [{agent: agy, model: ..., reason: "quota: five-hour 1%"}]`. The review synthesis lists the model the lens ran on, and the lead tells the user the third family was not used. Nothing spends AI credits.

### CUJ 4: A Gemini lens cannot see another run's history

*   **Given**: A `design_critic` lens ran on Gemini; its detached worktree, with its `agy` home, still exists.
*   **When**: A `codebase_details` lens starts on Gemini.
*   **Then**: Its `agy` home is a fresh folder inside its own worktree holding only the login file; the first lens's home is not granted to its container. It cannot list or read the first lens's conversations.
*   **(as built)** In V3 the Gemini lens asked to list the other run's home was stopped first by `agy`'s own headless permissions (`read_file` outside the workspace is denied), before the container's access lists were reached.

## Technical Plan

### Architecture

```text
 lead (Claude Code)
   |  feature.ps1 / stage text name ROLES only (judge-a, worker, council ...)
   v
 delegate.ps1 [-Role <role>]  ------------------->  models.json
   |  Roles.psm1: role -> candidates [{agent, model}, ...]   roles, profiles, lenses, council, agents
   |  for each candidate: pre-check (enabled, offered, agy: read-only kind,
   |                      signed in, usage floor, one-run lock)
   |  launch; agy quota stop -> ok:false (retry skips agy)
   v
 Sandbox.psm1  New-SandboxRun -Agent cursor|agy
   |  cursor: runtime copy + JS patches + Cursor login copies (as today)
   |  agy:    read+execute grant on the agy install folder, NO patches,
   |          run home <worktree>\.xagent\sandbox\home gets a copy of
   |          antigravity-oauth-token from the agy login folder
   v
 AppContainer (slot X or Y)
```

### D1. Roles in `models.json`

`models.json` gets a new shape (version 2). The old keys (`profiles.*.model`, `profiles.council.seats`, `seats.*`, `agy`) are removed, and every reader refuses a file without `"version": 2` with a message that names the new shape.

```json
{
  "version": 2,
  "agents": {
    "agy": { "enabled": true,
             "fiveHourFloorPercent": 5, "weeklyFloorPercent": 5 }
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
    "council-c":   [ { "agent": "agy",    "model": "gemini-4-neon-high" },
                     { "agent": "cursor", "model": "deepseek-v41-flash-1017-medium" } ],
    "drift":       [ { "agent": "cursor", "model": "grok-4.7-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ]
  },
  "profiles": {
    "code":      { "readOnly": false, "role": "worker" },
    "code-hard": { "readOnly": false, "role": "worker-hard" },
    "review":    { "readOnly": true },
    "council":   { "readOnly": true }
  },
  "lenses": {
    "comprehension": "preflight", "implementation_readiness": "readiness",
    "zoom_out": "judge-a", "structural": "judge-a", "codebase_details": "judge-c",
    "inventive_catalyst": "judge-b", "design_critic": "judge-c", "style": "judge-b",
    "drift_report": "drift"
  },
  "council": { "a": "council-a", "b": "council-b", "c": "council-c" },
  "blockedModelPatterns": [ "claude", "^auto$" ]
}
```

*   **Role names are jobs, not vendors.** A role is an ordered list of candidates. Candidate 1 is used; later ones only on the skips and stops D5 lists.
*   **`profiles`** are the run kinds. They keep `readOnly` (worktree kind, mode, schema, as today) and name the default role for workers. They are not roles.
*   **`lenses`** replaces the hard-coded switch in `Get-StatusPersonaModel`. Gemini starts on `design_critic` and `codebase_details` (D-D); moving a lens is one edit.
*   **`council`** maps the short seat labels `-Seat` takes (`a`, `b`, `c`) to roles, in the order a council runs them. Three seats instead of two (the lead is separate): Grok, GLM and Gemini. A seat whose candidates all fail is reported, and the council goes on with the seats that ran (at least two; otherwise it is a failed council). `council-c` falls back to DeepSeek, a family the other seats do not use.
*   **`blockedModelPatterns`** applies to both agents and stays `claude` and `^auto$`.
*   **`agents.agy.enabled: false`** skips every `agy` candidate, so turning Gemini off is one edit, and every role still runs on its other candidates.
*   **`agy` only in read-only roles.** A role used by a `readOnly: false` profile (`worker`, `worker-hard`) may not list an `agy` candidate; `doctor` fails it and `delegate.ps1` skips such a candidate with reason `agy: read-only (P7)`.

### D2. `delegate.ps1 -Role`

*   New parameter `-Role <name>`: resolves the role's candidates and runs the first usable one. `-Profile` stays and still means the run kind. `-Agent` and `-Model` stay for manual runs; when `-Role` is given, `-Agent` and `-Model` are refused.
*   **One resolution order** (`Get-DefaultRole`): explicit `-Role`; else `profiles.<profile>.role`; else for `review`, `lenses[<persona>]`; else for `council`, `council[<seat>]`. `council` without `-Seat`, and `review` with a persona not in `lenses`, are errors.
*   **`-Seat`** stays a short label matching `^[a-z0-9]+$` (`a`, `b`, `c`), so `-Cleanup`'s `^<TaskId>-[a-z0-9]+$` pattern is unchanged. Worktree and log label: `-Seat` when given, else the resolved candidate's agent (`cursor` or `agy`).
*   `-From <n>` starts at candidate `n` (1-based). The stage files use it for the "lens ended without a report" ladder: rerun once with `-From 2` instead of naming a model.
*   **Candidate loop.** Candidate N+1 runs only when candidate N was skipped before launch (agent disabled, model blocked, model not offered, `agy` on a write-capable kind, `agy` not signed in, quota floor, `agy` busy). There is no fallback after launch: any failure after launch, an `agy` quota stop included (D5), ends the run with `ok: false`, and the lead's existing retry rules apply.
*   The summary JSON gains `role`, `candidate` (1-based index used), `fallbacks` (a list of `{agent, model, reason}`) and, when the run waited for the `agy` lock, `waitingForAgySec`. `agent` and `model` report the candidate that ran. `runs.jsonl` gets `role` too.
*   `-Agent agy -NoSandbox` stays allowed as a manual debug path; it is refused with `-Role`.
*   **(as built)** `-Agent` without `-Model` resolves the profile's default role and skips candidates of another agent with reason `agent pinned`.
*   **(as built)** A failed Cursor `--list-models` fails open: the Cursor candidate still runs, with a `sandboxNotes` line. A failed `agy models` skips the `agy` candidate with reason `agy: models unknown (...)`.
*   `-Status <taskId>` is **not** part of this feature (it is the plugin-packaging follow-up).

### D3. `agy` in the sandbox

*   **Launch.** For an `agy` candidate:
    *   `$sandboxed` is true for both agents unless `-NoSandbox`. `Get-SandboxRuntime` (runtime copy and `Set-SandboxJsPatch`) runs only for Cursor (G4).
    *   `Get-SandboxGrantList -Agent agy -AgentRoot <agy bin>` grants read and execute on the `agy` install folder (`%LOCALAPPDATA%\agy\bin`, overridable with `XAGENT_AGY_ROOT` for tests), with the same ancestor rows as read-list entries, and no runtime rows. That folder goes on `PATH` through `-PathSuffix`.
    *   `New-SandboxRun -Agent agy` skips Cursor's `cli-config.json` and `auth.json` copies (it keeps `.gitconfig`) and copies only `antigravity-oauth-token` from the login folder to `<run home>\.gemini\antigravity-cli\`. The run object records `agent`.
    *   The run home is the existing `<worktree>\.xagent\sandbox\home`. Read-only lenses and seats each get their own detached worktree, so each `agy` run has its own home (D-B), and a council round 2 reuses its seat's worktree.
    *   After the run, `Stop-SandboxRun` deletes the run's copy of the token (as `auth.json` is deleted today). Nothing is copied back to the login folder: each run refreshes its own access token from the copied refresh token. If P9 shows the refresh token rotates, copy-back becomes a new decision. **(as built)** P9 showed it does not rotate; the host pre-check keeps the login folder's access token fresh (Q5).
    *   `Test-SandboxSupport -SkipCursor` when no Cursor candidate is involved.
*   **Prompts.** `--mode plan`, `--output-format json`, `--json-schema`. The schema is copied into `<worktree>\.xagent\` beside the task file, and both are named relative to the working directory (the slot root); the `-p` text is the same prompt template as Cursor's. The 28,000-character embedding is removed. `-Resume` maps to `--conversation <id>` (P8). `agy`'s own `--sandbox` is not used (P3).
*   **Login folder.** `%LOCALAPPDATA%\xagent\agy-login\` (overridable with `XAGENT_AGY_LOGIN` for tests). It is added to the protected folders in `Add-SandboxProtectedFolders`, so no read-list entry can expose it, and it is granted to a container only during `-AgyLogin`.
*   **`delegate.ps1 -AgyLogin`** (own parameter set, no `-Repo`). The container's stdin is `\\.\NUL` (`SandboxNative.cs`), so the P6 mechanism is built in: `Invoke-SandboxAgyLogin` (new, `Sandbox.psm1`) deletes any old `login-url.txt` in the login folder, writes a helper script into a scratch folder under the login folder, and starts it in a slot container with the home variables set to the login folder. The helper starts `agy acp --login` with redirected stdin, writes the URL to `login-url.txt`, and waits for `login-code.txt` to be **saved after the start** and unchanged for 5 seconds (P6c). It accepts either the code or the full URL of the page the user lands on, decodes it, writes it to `agy`'s stdin once, and exits with `agy`'s exit code. It never deletes `login-code.txt` (an open editor would save it again). The host polls the URL file and prints `{"status":"waiting","url":"...","codeFile":"<host path of login-code.txt>"}`; at the end it prints `{"status":"signed-in"}` or `{"status":"failed","error":...}`. Timeout 15 minutes, then the process tree is stopped. It holds one slot and the `xagent.agy` mutex for its lifetime, and never prints or logs the token.
    *   **(as built)** `-AgyLogin` ignores a code file shorter than 20 characters, and reports `signed-in` only when `agy` exits 0 and the token file was written after the login started.
    *   **(as built)** The login container's own home is the slot home; only the `agy acp --login` child gets the home variables pointing at the login folder.
*   **`delegate.ps1 -AgyLogout`** (own parameter set). Deletes the login folder (the lead runs it only when the user asks).
    *   **(as built)** `-AgyLogin` and `-AgyLogout` refuse a login folder that is a drive root, the user profile or a parent of it.
*   **(as built) File token storage is forced.** `agy` keeps its token in a composite store: the Windows Credential Manager (`gemini:antigravity`) first, the file as fallback. Inside the AppContainer the Credential Manager is denied, so `-AgyLogin` writes the file (P6). On the host it is not denied: in sign-off the first host pre-check (`agy usage`, `agy models`) loaded an older Credential Manager login instead of the login folder's token, refreshed it, and then deleted the token file as a leftover fallback copy. Redirecting `USERPROFILE` and the other home variables does not reach the Credential Manager. Every `agy` call (host pre-check, the `-NoSandbox` debug path, sandboxed runs, the `-AgyLogin` helper) now sets `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1`, which `agy` 1.5.x reads (checked in the installed binary) (603e205).
*   **(as built) Debug path.** `-Agent agy -Model ... -NoSandbox` skips the offered-model check and the quota floor and takes only the `xagent.agy` lock. Its run home is `<worktree>\.xagent\agy-home`.
*   **One `agy` run at a time (D-C).** `delegate.ps1` opens the named mutex `xagent.agy` after the pre-checks and holds it until its `finally`. A candidate that cannot take it within 30 seconds is skipped with reason `agy: busy` if the role has another candidate; a role with no other candidate waits up to `-TimeoutSec` and reports `waitingForAgySec`. An abandoned mutex counts as acquired and adds a `sandboxNotes` line. **(as built)** `XAGENT_AGY_LOCK_WAIT_SEC` overrides the 30-second wait (tests).

### D4. The terms guard

Written into `delegate.ps1` and both SKILL.md files, and checked by tests:

*   `agy` is only ever started as `agy.exe` from its install folder, with flags from this list: `-p`, `--output-format json`, `--json-schema`, `--model`, `--mode plan`, `--conversation`, `acp --login`, `models`, `usage`. A test asserts the built command line uses no other flag.
*   No file of `agy`'s install folder is ever written by the harness.
*   The login file is only copied from the login folder into a run home (D-B); it is never read, parsed or sent anywhere by the harness. A test asserts the harness touches it only through a file copy and a delete.
*   No call to any Google endpoint other than through `agy` itself.

### D5. Quota fallback

*   **`agy usage` runs with one identity.** `AgyUsage.psm1` runs `agy usage` and `agy models` on the host with `USERPROFILE`, `HOME`, `APPDATA` and `LOCALAPPDATA` pointed at the login folder, as `-AgyLogin` does. The host keyring login is never used.
    *   **(as built)** Redirecting the home variables alone did not keep the host keyring out: `agy` still read the Windows Credential Manager. The guarantee now comes from `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1` (D3). `APPDATA` and `LOCALAPPDATA` point at `<login>\AppData\Roaming` and `<login>\AppData\Local`, not at the login folder itself.
*   **Format (P4).** Tab-separated lines. A line counts only if field 1 is `Gemini Models`, field 2 is `Weekly Limit Remaining` or `Five Hour Limit Remaining`, field 3 matches `^\d{1,3}%$` and field 4 parses as a time. Both lines must be present, or the result is `unknown`. **(as built)** A percent above 100 is malformed. Record: `{fiveHourPercent, weeklyPercent, fiveHourReset, weeklyReset}`. The exact P4 output is the test fixture.
*   **Before an `agy` candidate runs:** `Test-AgyQuotaFloor -Usage -FiveHourFloor -WeeklyFloor`. At or below a floor, skip with reason `quota: five-hour <n>%` or `quota: weekly <n>%`. `unknown` retries once after 5 seconds, then skips with `quota: unknown (<reason>)` (fail closed). This is also the overage guard. **(as built)** `XAGENT_AGY_RETRY_SEC` overrides the 5 seconds (tests).
*   **After an `agy` run fails** (`status` not `SUCCESS`, or a non-zero exit with no result): read `agy usage` again. If a window is now at or below its floor, the failure is a quota stop: the run ends with `ok: false`, `error` `quota stop: five-hour <n>%` (or `weekly`), and the stop recorded in `fallbacks`. The next candidate does not run in the same run: the lead's one retry runs the same command, and its pre-check skips `agy` at the floor, so the next candidate runs then. Otherwise it is an ordinary failed run. (Amended 2026-12-04: relaunching inside one run needed a large restructure of `delegate.ps1` for the same outcome; Gemini runs are read-only, so nothing carries over either way.)
*   **Floors.** Percent is the only number `agy usage` gives. P1–P6 measured 16–18k tokens per short run and about 1% of a 5-hour window for five runs, so 1% is on the order of 100k tokens, and a lens (0.3–1M) needs 3–10%. Defaults: five-hour 5%, weekly 5%; rechecked after the D8 trial.
*   **Cursor** keeps today's behaviour (Non-Goals).
*   The user's AI-credit setting is outside our control. The SKILL.md and README tell the user to keep AI credits from being spent automatically, and the floor keeps runs from starting when the quota is nearly used up.

### D6. `doctor` and `feature.ps1`

*   `feature.ps1 doctor` has one `checks[]` row per role: `name: "role <name>"`, `required: true`, `ok: true` when at least one candidate passes, `detail` listing each failing candidate and why (agent not enabled or not installed; model not offered by `agent --list-models` or `agy models`, each read once per call; model blocked; `agy` in a write role; not signed in). It warns when a lens role's candidates 1 and 2 share a family (by model-id prefix), because `-From 2` then keeps the same family. One more row, `agy login`, required only when an enabled role has an `agy` candidate, runs `agy usage` with the login folder's identity. These rows replace the single `models` row; `ready` stays "every required check ok".
*   `Get-StatusPersonaModel`, `Get-DelegateModelsMap` and `Get-DoctorRequiredModelNames` are replaced by `Roles.psm1` calls.
*   `schedule` tasks and `status.reviewRuns` gain `role` and keep `model` as a display field (candidate 1).
    *   **(as built)** The display `model` is the role's first Cursor candidate, not candidate 1, so a `judge-c` row shows the Cursor fallback. The run itself resolves the role normally. A role with no Cursor candidate would make these rows fail; none exists today. Accepted.
*   **(as built) Council seats fall back like lenses** (added in sign-off at the user's request). A seat that fails twice is rerun once with `-From 2`, without `-Resume`. Round 2 passes `-From <candidate>` from the seat's round-1 summary with `-Resume`, so a seat that fell back before launch stays on the model holding its conversation. Skill text only: `skills/feature/SKILL.md`, `stages/build.md`, `skills/delegate/SKILL.md` (c04bc43).
*   The plan schema is unchanged (`profile` stays `code` or `code-hard`).

### D7. Skill text

Every model id leaves the stage files, the delegate SKILL.md's instructions and the `docs/HANDOFF.md` how-to. Commands pass `-Persona` and rely on the default role (or pass `-Role`), never `-Model`, and the fallback ladders say "rerun once with `-From 2`". Council commands pass `-Seat a`, `b`, `c`. The delegate SKILL.md model table is replaced by a short explanation of roles and a pointer to `models.json`. The rule "Never use the Antigravity agent (`agy`) with `delegate.ps1`" is removed from the feature SKILL.md and replaced with D4's summary and "`agy` only in read-only roles". The design-review stage says to tell the user when a lens meant for Gemini fell back, and the synthesis's reviewer table lists the model each lens ran on with any fallback reason.

### D8. Gemini trial (G5)

*   From this feature's sign-off on, `design_critic`, `codebase_details` and council seat `c` run on Gemini in every feature's reviews (D-D).
*   After the first three features' design reviews (or the first that uses a council), the lead writes a short comparison into `docs/test-plan.md`: per Gemini lens, time, tokens, whether it finished with a report, and how many of its findings survived triage, beside the GLM or Grok lens of the same review. Coarse bar for keeping Gemini on a lens: it finishes as reliably as the Cursor lenses and at least as many of its findings survive. The author then decides.
*   Gemini workers are out of scope (Non-Goals).

### Verification

*   **Pester, offline:** a fake `agy` (M15 of the review): a small C# stub compiled by the test setup (`Add-Type -OutputAssembly agy.exe`) that runs `pwsh -NoProfile -File fake-agy.ps1` with its arguments and passes the exit code through; `fake-agy.ps1` answers `-p`, `usage`, `models` and `acp --login` from scripted files and logs every command line. Tests: role resolution and the default order; `-From` bounds; `-Role` with `-Agent` or `-Model` refused; version-1 `models.json` refused; `-Seat a` resolves `council-a`; skip reasons (quota floor, `unknown` after retry, not signed in, busy, read-only kind, disabled, blocked, not offered); quota stop after a failed run; no fallback on any other failure; the D4 flag list; the login-file copy in and delete, never parsed; `-AgyLogin` ignoring a code file older than its start; `doctor` role rows; `feature.ps1` lens lookup and `schedule` role.
*   **Live, on the host (the lead):**
    *   **V1** `-AgyLogin` from scratch, then a `judge-c` lens in the sandbox.
    *   **V2** (Q5) a `judge-c` lens more than one hour after the login, with the login folder's file unchanged.
    *   **V3** (CUJ 4) two Gemini lenses one after the other: the second's container cannot list the first's `agy` home.
    *   **V4** (D-C) two `judge-c` lenses started together: one runs on Gemini, the other falls back with reason `agy: busy`.
    *   **V5** a council with three seats, with a round 2 that resumes seat `c`.
    *   **V6** `doctor` with a model renamed in `models.json` to one that does not exist.

## Alternatives Considered

*   **Drive `agy` through ACP (`agy acp`) instead of `agy -p`.** ACP gives streaming, session resume and a model per session over a stdio JSON-RPC protocol, and it is how T3 Code drives about ten agents with one adapter. Rejected by author: our runs are one-shot tasks that end in one JSON result, which `agy -p --output-format json --json-schema` returns (P2). ACP would add a protocol client to `delegate.ps1` for one agent.
*   **Use the host login read-only in the container.** Rejected by author: P5 showed the host login lives in the Windows credential store, which an AppContainer cannot read.
*   **Gemini only in read-only roles, unsandboxed (option A).** Rejected by author (D-A): it rests on `agy`'s plan mode as the only guard. The read-only limit adopted after P7 keeps the container.
*   **Unsandboxed `agy` with its own `--sandbox` (option C).** Rejected by author: P3 showed `agy --sandbox` on Windows blocks only shell network access.
*   **Let the container create a desktop now, for Gemini workers.** Rejected for this feature by author (2026-12-03): it loosens the container's UI isolation and needs its own probe; a separate session investigates it.
*   **One shared `agy` home for all runs.** Rejected by author (D-B): every earlier run's transcripts stay readable to every later run.
*   **One shared home with each task's history folders swapped in before each run.** Rejected by author (D-B): it depends on knowing every place `agy` writes history.
*   **Copy a refreshed token back to the login folder after each run.** Rejected for now: nothing shows the refresh token rotates, and promoting a run's file to the only login widens what a bad run can break. Revisited if P9 or V2 shows rotation. **(as built)** Neither did; the host pre-check's own refresh writes the login folder's file in place (Q5).
*   **A host-side token keeper process.** Rejected: a background credential process is more surface than the problem needs.
*   **A Gemini API key from Google AI Studio.** Rejected by author: pay-per-token billing, ruled out on 2026-11-10.
*   **Keep vendor-named seats and add a `gemini` seat.** Rejected by author: it leaves the 17 hard-coded model ids and the vendor-to-lens switch in `feature.ps1`, so the next swap is still a ten-file edit.
*   **Ship with Gemini as a fallback only, and trial it by manual override first.** Rejected by author (D-D, 2026-12-03): the first features' reviews are the trial.
*   **Fallback across tiers** (a `worker` falling back to `worker-hard`). Rejected by author: it turns a quota event into a silent cost and model change.
*   **Automatic fallback on a Cursor usage limit.** Rejected: no such message has been observed, and a guessed match could spend the other Cursor pool.

## Risks and Mitigations

| Risk | Consequence | Mitigation |
|---|---|---|
| Google reads the D-B login copy as using credentials outside the official runtime | Suspension of Antigravity access, with an appeal path (terms section 6); the Google account is not affected | The reading and its basis are recorded in D-B and T0; T0 is rechecked monthly; the fallback is one sign-in per run, which needs no redesign (the login folder becomes per-run) |
| Quota runs out mid-review | The lens loses its third family | D5 floors and fallback; the synthesis and the lead say when Gemini was not used (D7) |
| The refresh token does not work, or rotates, inside the container (Q5) | Gemini runs fail with an auth error after the first hour | P9 before lock; V2 after build; `-AgyLogin` is the recovery; copy-back is the documented next step. **(as built)** P9 and V2 passed; no rotation |
| **(as built)** `agy` on the host prefers the Windows Credential Manager over the login file | The host pre-check uses an older host login and deletes the login folder's token | `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1` on every `agy` call (D3); a future `agy` that drops the variable would bring it back, which V1-style sign-in checks would show |
| **(as built)** A Gemini lens reads a file with a shell command, is denied, and returns an empty answer | The lens gives no report | Prompt says file tools only; an empty answer is a failed run, so the `-From 2` ladder runs (Q2) |
| `agy usage` changes format | Every `agy` candidate is skipped as `quota: unknown` | Strict grammar, fail closed, `doctor`'s `agy login` row shows the error |
| A sandboxed read-only `agy` needs a path or a shell command we did not grant | Lens fails or returns a thin report | Read-only roles need only file tools (P6b, P8); the failed-lens ladder (`-From 2`) runs the Cursor candidate |
| Fallback quietly returns review to two vendors | Less review diversity than the design intends | D7 reporting; `doctor` same-family warning |
| A new `agy` version adds flags we do not pass, or changes plan-mode output | Runs fail | `doctor` runs `agy models` and `agy usage`; the D4 test fixes the flag list |

## Detailed Implementation Plan

Every file this feature changes, creates or deletes. Paths are from the repo root.

### Config

*   **`skills/delegate/models.json`** (rewrite). Version 2 shape from D1. Why: G1, G2 — this is the only file a model swap touches.

### `delegate` scripts

*   **`skills/delegate/scripts/Roles.psm1`** (new). Shared by `delegate.ps1` and `feature.ps1`.
    *   `Read-ModelsConfig [-Path]` reads `models.json`, or `XAGENT_MODELS_PATH` when set (tests), and throws `models.json: version 2 required; see docs/designs/model-roles.md D1` otherwise.
    *   `Resolve-RoleCandidates -Config -Role -From` returns `[ordered]@{agent; model; index}` objects; unknown role, empty role, and `-From` below 1 or above the count throw `models.json: <message>`.
    *   `Get-DefaultRole -Config -Profile -Persona -Seat` applies D2's order and throws on `council` without `-Seat` or an unknown persona.
    *   `Test-ModelBlocked -Config -Model`; `Test-AgyAllowedForProfile -Config -Profile`.
    *   Why: G1, G2.
*   **`skills/delegate/scripts/AgyUsage.psm1`** (new). `Get-AgyUsage -LoginFolder` (D5 grammar and record; `{ error }` on failure), `Test-AgyQuotaFloor -Usage -FiveHourFloor -WeeklyFloor`, `Get-AgyModels -LoginFolder`. Reads `XAGENT_AGY_ROOT`. A separate module so the parsing is tested alone and `doctor` can import it without `delegate.ps1`. Why: D5, D6.
*   **`skills/delegate/scripts/delegate.ps1`** (modify).
    *   Read `models.json` through `Roles.psm1` (replaces the inline profile block); `XAGENT_MODELS_PATH` honoured.
    *   New parameters `-Role`, `-From`; new parameter sets `-AgyLogin`, `-AgyLogout` (no `-Repo`). `-Seat` keeps its pattern and is resolved through `council`.
    *   Candidate loop (D2) with the pre-checks and the `agy` quota stop (D5); summary fields `role`, `candidate`, `fallbacks`, `waitingForAgySec`; `runs.jsonl` gets `role`.
    *   `agy` launch (D3, D4): `$sandboxed` for both agents; `Get-SandboxRuntime` only for Cursor; schema copied into `.xagent\`; command line from the D4 list only; `--conversation` for `-Resume`; `usage` from the JSON into `runs.jsonl`; the `xagent.agy` mutex from the pre-checks to `finally`. Removes the `agy.enabled` gate, the `-NoSandbox`-only rule and the 28,000-character embedding.
    *   Why: G1, G4, G6, D-B, D-C.
*   **`skills/delegate/scripts/Sandbox.psm1`** (modify).
    *   `Get-SandboxGrantList -Agent cursor|agy -AgentRoot`: for `agy`, read and execute on the install folder plus ancestor rows; no runtime rows.
    *   `New-SandboxRun -Agent cursor|agy`: for `agy`, no Cursor login copies (keeps `.gitconfig`), the token copy, the run object's `agent`.
    *   `Stop-SandboxRun`: for `agy`, delete the run's token copy.
    *   `Add-SandboxProtectedFolders`: the login folder (`XAGENT_AGY_LOGIN`, default `%LOCALAPPDATA%\xagent\agy-login`).
    *   `Test-SandboxSupport -SkipCursor`.
    *   `Invoke-SandboxAgyLogin` (new, D3): helper script, URL and code files, 15-minute timeout.
    *   Why: D3, D-A, D-B.

### `delegate` skill text and schemas

*   **`skills/delegate/SKILL.md`** (modify). Replace the Antigravity paragraph with the D4 summary, the read-only limit and the 2026-12-01 terms reference; replace the model table with the role explanation and a pointer to `models.json`; examples without `-Model`; new rows for `-Role`, `-From`, `-AgyLogin`, `-AgyLogout`; council section with three seats (`-Seat a|b|c`); "First Gemini use" steps (CUJ 2); the AI-credit warning (D5). Why: D7.
*   **`skills/delegate/review.schema.json`, `council.schema.json`** (unchanged; listed because `agy` now receives them by `--json-schema`, as P2 tested).

### `feature` scripts and text

*   **`skills/feature/scripts/feature.ps1`** (modify).
    *   Import `Roles.psm1`; replace `Get-StatusPersonaModel`, `Get-DelegateModelsMap` and `Get-DoctorRequiredModelNames` with its calls; `status.reviewRuns` and `schedule` tasks gain `role`, keep `model` for display.
    *   `doctor`: per-role rows and the `agy login` row (D6), using `agent --list-models` and `Get-AgyModels`; the `models.json` validator rewritten for version 2.
    *   Why: G2, G3.
*   **`skills/feature/schemas/schedule.schema.json`**, **`status.schema.json`** (modify). `role` added.
*   **`skills/feature/SKILL.md`** (modify). Remove "Never use the Antigravity agent (`agy`) with `delegate.ps1`"; add D4's summary; council section runs the seats in `models.json`'s `council` map with `-Seat a|b|c`, with the "at least two seats" rule. Why: D1, D7.
*   **`skills/feature/stages/build.md`** (modify). Preflight commands without `-Model`; escalation `-Profile code-hard` without `-Model`; build council with three seats. Why: D7.
*   **`skills/feature/stages/plan.md`** (modify). Its lens command without `-Agent` and `-Model`. Why: D7.
*   **`skills/feature/stages/design-review.md`** (modify). The launch line without `-Model`; the failed-lens ladder "rerun once with `-From 2`; log a decision naming the model the summary reports"; tell the user when a Gemini lens fell back. Why: D7.
*   **`skills/feature/stages/signoff.md`** (modify). Drift check by role `drift`; its ladder uses `-From 2`. Why: D7.

### Tests

*   **`skills/delegate/tests/fixtures/fake-agy/`** (new). `fake-agy.ps1` and the C# stub source; the stub is compiled to `agy.exe` in the test setup.
*   **`skills/delegate/tests/Roles.Tests.ps1`** (new). Version check, resolution, defaults, `-From`, blocked patterns, `-Seat` map, `agy` refused for write profiles.
*   **`skills/delegate/tests/AgyUsage.Tests.ps1`** (new). Parsing of the P4 fixture and `agy models` output, floors, `unknown` paths.
*   **`skills/delegate/tests/DelegateLaunch.Tests.ps1`** (modify). Launch tests with fake Cursor and fake `agy`: skip reasons, the quota stop, no fallback on other failures, summary fields, D4 flag list, mutex skip, refusals, `-AgyLogin` JSON lines and its code-file rules; Sandbox-tagged: an `agy` run in the container with the token copied in and deleted, and a second run unable to list the first's home (CUJ 4).
*   **`skills/delegate/tests/Sandbox.Tests.ps1`** (modify). Grant list for `-Agent agy`, no Cursor copies, protected login folder.
*   **`skills/feature/tests/TestHelpers.ps1`** (modify). New `New-ModelsFixture` writing a version 2 file and setting `XAGENT_MODELS_PATH`.
*   **`skills/feature/tests/feature.Tests.ps1`** (modify). Fixtures through `New-ModelsFixture`; the three `seats.judgement[0]` assertions moved to it; lens lookup; `schedule` role; `doctor` role rows (the exact check count updated).
*   **`skills/feature/tests/fixtures/samples/schedule.json`** (modify). `role` added.

### Docs

*   **`docs/test-plan.md`** (modify). T0: the 2026-12-01 terms and FAQ wording checked on 2026-12-02, the D-B reading and its risk; P1–P9; live checks V1–V6; later, the D8 comparison.
*   **`README.md`** (modify). The introduction and the "Workers in v1" paragraph: `agy` runs again, under the new terms, in the sandbox, read-only roles only; the T0 status line; the roadmap line for swappable models checked; how to swap a model (one file).
*   **`docs/HANDOFF.md`** (modify). Lines 6 and 13–14 and the "How to run a review lens" command; the wrong function name `Get-ReviewRunModel` corrected; close the "swappable models" open item; record the `agy` login folder as machine state; add the open item "Gemini workers: let the container create a desktop (P7)".
*   **`docs/designs/model-roles.md`** (this file). Status line only, at lock.

### Order and integration boundaries (for the plan stage)

1.  `Roles.psm1` and `Roles.Tests.ps1`, tested against a version 2 fixture the test writes. The live `models.json` stays version 1; nothing calls the module yet.
2.  `models.json` version 2 together with every reader switched to `Roles.psm1` (`delegate.ps1`'s profile block, the three `feature.ps1` functions, `doctor`'s Cursor rows), `New-ModelsFixture`, the schemas and sample, in one task, Cursor candidates only. No step leaves a reader of the old shape. Old `-Model` paths keep working, covered by the unchanged `DelegateLaunch.Tests.ps1` cases.
3.  `AgyUsage.psm1`, fake `agy`, and the `agy` launch path in tests (D4 flags, quota, mutex, read-only refusal).
4.  `Sandbox.psm1` `-Agent agy`, `-AgyLogin`/`-AgyLogout`, token copy and delete; Sandbox-tagged tests; `doctor`'s `agy` rows.
5.  Skill text (D7), README, HANDOFF, test plan. Live checks V1–V6.

--------------------------------------------------------------------------------

*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*
