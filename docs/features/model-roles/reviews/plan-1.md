# Goldfish Review Report: plan round 1

**Target:** `docs/features/model-roles/plan.md` as first imported (9 tasks, 5 phases).

| Run | Lens | Model | Status |
| --- | --- | --- | --- |
| `model-roles-p1-cm` | comprehension | composer-2.5 | completed (93 s) |
| `model-roles-p1-ir` | implementation readiness | deepseek-v41-flash-1017-medium | completed (663 s), verdict not-ready |

Raw reports: `reviews/raw/model-roles-p1-cm.md`, `reviews/raw/model-roles-p1-ir.md`. The lead checked each disputed fact in the code (sample file names, `$script:ModelsPath`, `Get-SandboxProfileGrantChain`, the fake Cursor, `agent --list-models` output, `-Agent is required` at `delegate.ps1:559`); the reviewers were right on all of them. All fixes below are applied in the re-imported plan.

## Fixed

| Finding | Fix in the plan |
| --- | --- |
| ir 1 (Blocker): sandbox support and runtime are set up once, before the candidate loop; an agy candidate then a Cursor fallback has no runtime | agy-sandbox: support check per agent and `Get-SandboxRuntime` on the first Cursor launch inside the loop; letters and environment gate stay before it; agy summary `runtimeLetter`/`runtimeVersion` null, `patched` false |
| ir 2 (Blocker): fake Cursor cannot answer `--list-models`; offered-check scope and failure undefined | role-loop: `fake-cursor/index.js` added with `FAKE_CURSOR_MODELS`/`_FAIL`; check only for role candidates, never `-Model`; same launcher; fails open with a note |
| ir 3 (Blocker): `samples/status.json` does not exist; `role` required or not | models-v2: real sample files named; `role` required; `schedule-bad-cap.json` still fails on cap |
| ir 4 (Blocker): `$script:ModelsPath` would defeat `XAGENT_MODELS_PATH`; `Get-StatusModelsRoot` not named | models-v2: delete both; every reader calls `Read-ModelsConfig` without `-Path` |
| ir 5: `-Agent is required` contradicts `-Role` | role-loop: `-Agent` optional, pinned-agent and `-From`-with-`-Model` rules |
| ir 6: agy grant chain and optional runtime parameters | agy-sandbox: `Get-SandboxProfileGrantChain` under the profile, none outside; `-RuntimeRoot`/`-RuntimeVersion`/`-Runtime` optional for agy |
| ir 7: login folder resolved in five places | agy-usage exports `Get-AgyLoginFolder` and `Get-AgyExePath` (export list pinned); every later task uses them |
| ir 8: container test for the fake agy underspecified | agy-sandbox: fake outside the profile like `$script:SbTestRoot`, env set in the delegate process, token asserted present then gone |
| ir 9: docs test does not catch `-Model` | skill-docs test: no line passes `-Model <id or placeholder>` except claude/auto prose; HANDOFF lens command checked |
| ir 10: Sandbox-tagged tests self-skip in the container | summary: from phase 4 the lead asks for a host run of the phase test; `-TimeoutSec 3600` |
| ir 11, 12, 13; cm 5, 6: error wording, `-From` holes, `agents.agy` without `enabled`, `Get-RoleFamily` has no config, wrong `-Seat`/`seats.judgement` claims | summary and briefs corrected (`Get-AgentEnabled`; `-From 2` on a one-candidate role throws and the ladder records the lens as not run) |
| cm 2: doctor test shape after models-v2 | models-v2: fixed checks plus one required `role <name>` row per role (11) |
| cm 3: schema source files not named | agy-launch names `review.schema.json` and `council.schema.json` |
| cm 4: container stdin is `\\.\NUL` | agy-login states it and that the helper starts agy inside the container, as P6 did |
| cm 8: HANDOFF line numbers | skill-docs describes the lines by content |

## Not changed

*   **cm 1, Profile column undefined.** The column is the task's `-Profile` (`code` / `code-hard`), and the generated task file states it; the plan format is shared by every feature.
*   **cm 7, lead notes in the summary.** The summary is the lead's; task files carry only the brief.
