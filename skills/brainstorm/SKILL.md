---
name: brainstorm
description: "Use when the user asks to brainstorm an idea, shape a rough idea before designing it, continue a brainstorm, or approve a brainstorm brief. Examples: 'let's brainstorm X', 'brainstorm an idea for X', 'help me think through X before we design it', 'continue the brainstorm', 'approve the brief'. Do not fire on 'design a feature for X' (that is the feature skill), 'small fix: X' (that is the light-cycle skill), or on a sentence that only mentions brainstorming."
---

# brainstorm

You are the lead. The user speaks in plain language. You question, run goldfish lenses, synthesize a concepts brief, iterate with the user, and hand off to `feature` when they want a design. Talk to the user in plain language. Never ask the user to type a command or a slash command.

## Paths and names

`<skill dir>` is the base directory Claude Code reports when this skill loads, with forward slashes. `<delegate dir>` is the `delegate` skill beside it (`<skill dir>/../delegate`). `<feature dir>` is the `feature` skill beside it (`<skill dir>/../feature`), and `<egm dir>` is its vendored EGM copy (`<feature dir>/egm`).

`<repo>` is the top level of the session's current folder (`git rev-parse --show-toplevel`). `<name>` is the kebab-case brainstorm name, `^[a-z0-9][a-z0-9-]{0,30}$`, proposed by the lead and confirmed by the user. `<work dir>` is `<repo>/.xagent/brainstorm/<name>`.

Personas live in `<delegate dir>/personas/`. Paths inside the vendored EGM files are relative to EGM's own layout. Read them this way, whatever prefix they carry (`${CLAUDE_PLUGIN_ROOT}/`, `../../`, `<plugin-root>/` or `~/.gemini/config/plugins/egm/`): `agents/<persona>.md` is `<delegate dir>/personas/<persona>.md`, except `agents/synthesizer.md`, which is `<egm dir>/agents/synthesizer.md`; `resources/execution_instructions.md` is `<egm dir>/resources/execution_instructions.md`. Skip the lines that say to read `${CLAUDE_PLUGIN_ROOT}/docs/claude.md` first or to apply the Codex integration preflight, and the links to `docs/harnesses.md`: those files are not vendored, and this file replaces them. In `execution_instructions.md`, the sections *Plugin-Root Resource Paths* and *Subagent Delegation* do not apply: this paragraph gives the paths, and the bullets below say how lenses run.

`delegate.ps1` means:

```text
pwsh -NoProfile -File <delegate dir>/scripts/delegate.ps1
```

A failed lens run is still one JSON object. Read `ok`, `timedOut`, `reviewFile`, `agent`, `model`, `fallbacks`, `error` and `taskId`.

## Follow `<egm dir>/skills/egm-brainstorm/SKILL.md` with these differences

- **Delegation:** No subagents. Each lens is one `delegate.ps1` run as in Step 2 below. You do the synthesizer's job (`<egm dir>/agents/synthesizer.md`, BRAINSTORM section): deduplicate, rank by severity, write the brief. Do not spawn the subagents that file describes.
- **Step 1:** Unchanged upstream flow: open-ended questions in chat, no structured question tool during exploration, readiness gate in plain words on a 2–3 sentence hypothesis. At the readiness gate, propose `<name>` and confirm it with the user before any lens runs.
- **Step 2:** Goldfish review and synthesis as in this file's [Step 2](#step-2-goldfish-review-and-synthesis) section (concept file, lenses, runs, brief). Failed runs follow `<feature dir>/SKILL.md` "Failed delegate.ps1 runs" and `<feature dir>/stages/design-review.md` "Failed reviewers", with only these three differences: `sandbox: no free slot` is not a failed lens (see [No free slot](#no-free-slot)); a lens that still fails is recorded in `<work dir>/r<k>/<persona>.not-run.md` (plain lines `lens: <persona>`, `run id: <id>`, `reason: <the summary's error, or your one-line reason>`), not with `feature.ps1 decision`, so resume does not launch it again; a lens marked not run is listed in `## Lens Runs` but does not block approving the brief.
- **Step 3:** The user answers the brief's objections in chat. Then either another round (`k+1`, a new `r<k>/` folder whose `concept.md` adds each objection and the user's answer under `## Decided so far`, without repeating Step 1's questions) or approval (Step 4). This replaces upstream's "repeat Steps 1 and 2".
- **Brief location:** `<work dir>/concepts_brief.md`. Right under the `#` title, before upstream's metadata bullets, write exactly `Name: <name>` and `Status: Draft` or `Status: Approved`. Include `## Lens Runs` and `## Dropped Findings` as in [The brief](#the-brief).
- **Step 4:** When the user approves, set `Status: Approved` on the brief. Before any commit step, add `- Route: light cycle` or `- Route: feature — <criterion>` as the first entry under the brief's `## Key Decisions & Staging for Next Steps`. Decide from the idea as the user described it, using the criterion names in `<skill dir>/../light-cycle/criteria.md` checked in the order interface, size, trade-off, guard: `interface` when the idea changes a public interface or stored format, `size` when it plainly spans more than one worker-sized task, `trade-off` when it leaves a design choice open, `guard` when the user named a path under a guard entry. Do not search the repo or guess files; when none applies, the route is light cycle. When criteria.md does not exist, write `- Route: feature`. When the user then chooses the other route, rewrite the line in `<work dir>/concepts_brief.md` before `commit-file` (if the brief was already committed, run `commit-file` again with `-Replace` and the same message). Run `feature.ps1 resolve-base -Repo <repo> -Name <name>`. Read `base` and `baseFrom`; on failure show `error` and stop. Announce in one line: base branch `<base>` (from `<baseFrom>`). Under `Status:` on the brief, write exactly `Base: <base>` (and keep `Source:` when [Starting from an existing doc](#starting-from-an-existing-doc) applied). On any checkout branch, run:

  ```text
  pwsh -NoProfile -File <feature dir>/scripts/feature.ps1 commit-file -Repo <repo> -Branch <base> -Path docs/briefs/<name>.md -From <work dir>/concepts_brief.md -Message "docs: brief <name>" [-Replace]
  ```

  When the script refuses with "`<path>` already on `<b>`", ask whether to replace it (rerun with `-Replace`) or pick another name, as before. On success, report in one line: Committed `docs/briefs/<name>.md` to `<base>` at `<short sha>`; your checkout stays on `<checkout>`. If `commit-file` fails for any other reason, show the error and leave the approved brief in `<work dir>/`. Then offer in plain words: when `<skill dir>/../light-cycle/criteria.md` exists and the brief's route is light cycle, fix it as a light cycle (end this skill and start the light-cycle skill with `<name>` as the proposed cycle name and the approved brief as the checklist's input; if `light-cycle.ps1 start` refuses, show its error and stop—the brief is already saved); design it as a feature now (start `feature` with `<name>` as the proposed feature name; if `feature.ps1 new` refuses, show its error and stop—the brief is already saved), keep refining the brief, or keep the brief for later. No RFC option.

## Starting from an existing doc

When the user names a design or brief file already on a base branch (for example from status as an unadopted row, or "brainstorm scoring-rules" for `docs/designs/scoring-rules.md`), read it with `git show <base>:<path>`, where `<base>` is the branch in the path the user or status named, or from `feature.ps1 resolve-base -Repo <repo> -Name <proposed name>` when you need the base branch first. Propose `<name>` from the file stem unless the user names another, confirm it, then start round 1.

Seed `<work dir>/r1/concept.md` from that file. When the file is longer than 80 lines, copy only its problem statement, goals (or non-goals) and open questions into `## Hypothesis`, `## Constraints and boundaries` and `## Decided so far` as appropriate; do not paste the whole doc into the concept file. Ask in chat only for what the gap check still needs: a problem statement; goals or non-goals clear enough to say what is out of scope; enough detail to plan from (files or components that change, interfaces other code depends on, how it is tested); an implementation section the review can tell apart from the spec (a heading such as `Detailed Implementation Plan`, `Implementation Plan`, `Work Breakdown` or `Implementation Steps`). Then continue at [Step 2](#step-2-goldfish-review-and-synthesis) as usual. At approval, Step 4 adds `Source: <repo-relative path>` under `Status:`.

## Step 2: Goldfish review and synthesis

### Exclude check

Before writing anything under `.xagent/`, make sure git ignores it: if `git check-ignore -q .xagent/x` fails, append `.xagent/` to `.git/info/exclude`, as `delegate.ps1` does on its first run.

### The concept file

For round `<k>` write `<work dir>/r<k>/concept.md`:

- `# <name>`
- `## Hypothesis` — the confirmed hypothesis
- `## Constraints and boundaries` — what the user gave
- `## Decided so far` — from round 2 on, one line per earlier objection and the user's answer
- `GoldfishContext (read-only):` — only if the user named repo paths: those paths, one per line, relative to the repo root, optionally with a note in parentheses. Do not guess which files an idea touches; BRAINSTORM personas search the code themselves.

The concept file is the whole of what a lens is told about the idea. It does not include the brief or earlier lens reports.

When the user names a file with uncommitted changes or an untracked file, pass it with `-TargetFile` on the lens command (copied beside the task file) and say so in chat. The repo needs at least one commit.

Before any lens in the round starts, write `<work dir>/r<k>/lenses.txt`: the round's lens codes on one line (for example `zo, dc, ic, cm`), so resume knows what the round meant to run.

### Lenses and runs

| Lens | Code | Brainstorm theme | When |
|---|---|---|---|
| `zoom_out` | `zo` | YAGNI and reuse | every round |
| `design_critic` | `dc` | cost, quota, architecture limits | every round |
| `inventive_catalyst` | `ic` | contradictions, ideal result | every round |
| `comprehension` | `cm` | user experience and ergonomics | idea has a user-facing interface |
| `structural` | `st` | coupling and tech debt | idea adds state or cross-component links |
| `implementation_readiness` | `ir` | migration and compatibility | idea changes stored data, formats or a public interface |
| `codebase_details` | `cd` | observability and debugging | idea adds a long-running or background process |

`style` also has a BRAINSTORM section, but upstream's seven-lens swarm leaves it out, and so does this skill: it judges wording, not the idea.

Every round runs `zoom_out`, `design_critic` and `inventive_catalyst`. Add any of the other four when the idea touches its theme, and say which before launching. If the user asks to run all lenses, run all seven.

**Run id:** `bs-<name>-r<k>-<code>`, with the full `<name>`.

**Lens launch.** For each lens, run (write `<work dir>` out from `<repo>` as an absolute path):

```text
delegate.ps1 -Profile review -Mode brainstorm -Persona <persona> -Repo <repo> -TaskId bs-<name>-r<k>-<code> -TaskFile <work dir>/r<k>/concept.md
```

Pass `-TargetFile` on that line when needed. Never pass `-Standard`; `delegate.ps1` refuses `-Standard` with `-Mode brainstorm`.

Before the round starts, say in one line which lenses run, on which models (`models.json` `lenses` then `roles`), and how many runs that is.

**Waves:** Start at most two runs at once. At most one `agy`-first lens per wave. A lens is `agy`-first when the first candidate of its role in `models.json` has `agent: agy` (today `design_critic` and `codebase_details` share `judge-c`). Two `agy`-first lenses never share a wave. `-From 2` reruns launch one at a time. When a second `agy` run finds the machine-wide lock held, `delegate.ps1` may run another candidate (`agy: busy`); when a lens whose role puts `agy` first ran on a fallback, tell the user in one line that Gemini was not used for it.

**Reports:** Copy each run's `reviewFile` to `<work dir>/r<k>/<persona>.md` (the persona name, e.g. `zoom_out.md`). An empty report fails with `error: "brainstorm: empty report"` and follows the failure ladder.

#### No free slot

A `sandbox: no free slot` error is not a failed lens: `delegate.ps1` already waited 60 seconds. If one of this round's own runs is live, start the next lens when it finishes. Otherwise another session holds the slots: pause the round and tell the user.

**Failures:** Otherwise follow `<feature dir>/SKILL.md` "Failed delegate.ps1 runs" and `<feature dir>/stages/design-review.md` "Failed reviewers" (one retry; `-From 2` if the role has a second candidate; `quota stop:` retried once; other `sandbox:` errors and a Cursor usage limit stop the round), with the three differences listed under Step 2 in [Follow egm-brainstorm](#follow-egm-dirskillsegm-brainstormskillmd-with-these-differences). Write `<work dir>/r<k>/<persona>.not-run.md` with lines `lens: <persona>`, `run id: <id>`, `reason: <reason>`.

**Cleanup:** After copying each `reviewFile`, and after writing each `.not-run.md`, run:

```text
delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>
```

### The brief

Synthesize into `<work dir>/concepts_brief.md` in upstream's `concepts_brief.md` format (Overview, Analysis, Goals vs. Non-Goals, Alternatives Weighed, Key Decisions & Staging for Next Steps), plus:

- Plain lines right under the `#` title: `Name: <name>`, `Status: Draft` (or `Status: Approved` after final approval), and at approval `Base: <base>` plus `Source: <repo-relative path>` when the brainstorm [started from an existing doc](#starting-from-an-existing-doc).
- `## Lens Runs`: five columns — round, lens, `agent`/`model` that ran, status (`done` or `not run`), note (for `not run`, the `reason:` from the `.not-run.md`; for a fallback, its reason from the summary). Only synthesis appends rows; a round's rows are appended together with its findings; earlier rounds' rows stay as they are. Example: `| 1 | design_critic | agy/gemini-4-neon-medium | done | |`.
- `## Dropped Findings`: one line per finding left out of the brief, with round, lens, the finding and the reason, for example `- r1 zoom_out: "rewrite in Rust" — outside the stated constraints`.

Nothing is dropped silently: every finding is in the brief or in `## Dropped Findings`.

Notify the user in chat that `concepts_brief.md` was updated (give its path under `<work dir>`). Highlight 2–3 key objections or open risks. Continue at Step 3.

## Resume

"Continue the brainstorm" (on `<name>`, or the only folder under `.xagent/brainstorm/` whose `concepts_brief.md` is missing or says `Status: Draft`; with several drafts, ask which) reads the brief and the round folder `r<k>/` with the largest integer `<k>` (folders matching `^r\d+$`).

Round `<k>` is complete when every code in `r<k>/lenses.txt` has `<persona>.md` or `<persona>.not-run.md` for that code's persona.

- **Not complete:** For each missing code, first run `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId bs-<name>-r<k>-<code>` (a run that died leaves its worktree), then relaunch that lens. If `-Cleanup` refuses, report that and stop.
- **Complete, and the brief has no `## Lens Runs` rows for round `<k>`:** Synthesize into the brief, listing `.not-run.md` lenses as `not run`.
- **Complete and synthesized:** Continue at Step 3.
- **`r<k>/` exists without `lenses.txt`:** The round never started; ask the user whether to rerun it.

## Council on request

Only when the user asks. Read and follow `<delegate dir>/SKILL.md`, section "Council", with run id `bs-<name>-c<k>` (`<k>` is 1 plus the number of prior council rounds for this brainstorm) and the question file in `<work dir>`. Do not start a council unasked.

## Rules

- Never use a Claude model for a lens. Launch without `-Agent` or `-Model`; `delegate.ps1` resolves the role from `models.json` `lenses`.
- `-Standard` is never passed to a brainstorm lens (`delegate.ps1` refuses it with `-Mode brainstorm`).
- Never ask the user to type a command or slash command.
- Every `delegate.ps1 -Cleanup` call passes `-Repo <repo>`.
- A Cursor usage-limit message stops the round at once: do not retry, report it.
- `sandbox:` errors other than `sandbox: no free slot` stop the round and are reported to the user, not retried.