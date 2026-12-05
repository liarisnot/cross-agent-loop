# `brainstorm`: shape a rough idea into a concepts brief before design

*   **Author:** Eugene Chin
*   **Status:** Draft
*   **Date:** 2026-12-04

--------------------------------------------------------------------------------

## Overview

`feature` starts at drafting a design doc (`stages/design.md` follows the vendored `egm-draft`). It assumes the problem, goals and main approach are already clear. When they are not, nothing in this repo helps get them clear first.

This feature adds a second, standalone skill, `brainstorm`, built around the vendored EGM `egm-brainstorm` (`skills/feature/egm/skills/egm-brainstorm/SKILL.md`). It does the following:

1. It questions the user about the idea until the problem statement and boundaries are clear.
2. It runs goldfish lenses on the idea in `Mode: BRAINSTORM`, on non-Claude models through `delegate.ps1`.
3. It writes the result to a concepts brief and refines it with the user over rounds.
4. It hands the brief to `feature`, whose design stage drafts from it.

The user starts it in plain language ("let's brainstorm X") and can use it alone: a brief does not have to become a feature. `feature` keeps working without it.

### Terms

*   **Concepts brief:** the brainstorm's output file, in upstream's `concepts_brief.md` format: Overview, Analysis, Goals vs. Non-Goals, Alternatives Weighed, Key Decisions & Staging for Next Steps.
*   **Hypothesis:** the 2–3 sentence summary of the idea that the user confirms before any lens runs (upstream's readiness gate).
*   **Lens:** one read-only `delegate.ps1 -Profile review -Persona <name>` run. In this feature it runs in `Mode: BRAINSTORM` and reads the hypothesis, not a design doc.
*   **Round:** one pass of lenses plus the lead's synthesis into the brief.
*   **Lead:** the Claude Code session running the skill. It asks the questions, synthesizes and writes the brief.

## The Problem

*   **`feature` has no front end for unclear ideas.** Its design stage drafts section by section from a problem statement given in chat. When the idea is still rough, the drafting turns into the brainstorm. Lens critique then arrives only in design review, after a full doc is written. Rejected alternatives live only in the chat, and `egm-draft` Step 4 says it has "no other source for them" than the brief's Alternatives Weighed section.
*   **The installed plugin's `/egm:egm-brainstorm` does not fit this repo's loop.** All EGM skills set `disable-model-invocation: true`, so it needs a typed slash command (against the plain-language rule, `docs/designs/feature-skill.md` G1). Its lenses are Claude subagents, so they spend Claude quota and give no second model family. Its brief lands in the working folder or `scratch/`, and nothing in `feature` looks there.
*   **The pieces exist but are not wired.** The vendored copy is in the repo but unrouted (`docs/HANDOFF.md`). Eight of the nine personas in `skills/delegate/personas/` (all but `drift_report`) already have an `IF Mode: BRAINSTORM` section. But `delegate.ps1` always writes `Mode: REVIEW` into a lens prompt (`skills/delegate/scripts/delegate.ps1:1105`), so no lens can run in brainstorm mode today.
*   **A stage would tie it to `feature`.** The deferred plan (`docs/designs/feature-skill.md` Future Improvements) put brainstorming in front of `design` as a stage. That makes every brainstorm start a feature branch and state, even for an idea that ends up dropped or handled with `delegate` alone. The author prefers a separate skill (2026-12-04) so each user can pick the parts they want.

## Goals

*   **G1. Plain-language, standalone entry.** "Let's brainstorm X", "brainstorm an idea for X" and close paraphrases start the skill in any repo. No slash command or parameter is typed. No feature branch, `feature.ps1` state or feature in progress is needed. Pass: each phrase in a fresh session starts the skill, and "design a feature for X" still starts `feature`, not `brainstorm`.
*   **G2. Upstream's flow, with stated differences.** The skill follows the vendored `egm-brainstorm` steps in order: drill the problem in open-ended questions, readiness gate on the hypothesis, lenses and synthesis, iterate, finalize and hand off. Every place it departs from the vendored text is listed in its skill file, like `stages/design.md` does for `egm-draft`. The vendored file stays byte-identical to upstream (decision 001).
*   **G3. Non-Claude lenses through `delegate.ps1`.** Each lens is a `delegate.ps1 -Profile review` run in `Mode: BRAINSTORM`. The role comes from `models.json`, as for design review, so it is never a Claude model. No lens starts before the user confirms the hypothesis, and the lead says how many runs a round starts before starting them.
*   **G4. The brief is a file that `feature` finds.** The brief is saved at a fixed, documented path. When the user then asks `feature` to design that idea, the design stage reads the brief as its starting context: the problem, goals and alternatives come from it and are not asked again. `egm-draft` Step 6.1 (reconcile the draft against the brief) runs on it.
*   **G5. A new session can continue.** The brief and each round's lens reports are on disk, so a brainstorm interrupted by a closed session continues from the files, not from memory.

## Non-Goals

*   **`feature`-style state, gates and `reconcile`.** No `state.json`, recorded gates, locks or killed-run recovery. G5 asks only that the files survive. The waterfall question in `docs/HANDOFF.md` argues against adding more process weight.
*   **Changing the personas or the synthesizer.** The vendored files are used as they are. Which lenses run is a choice in the new skill, not an edit to them.
*   **Replacing `feature`'s design stage.** `feature` still drafts from chat when there is no brief.
*   **Publishing the brief as an RFC for a team.** Upstream's handoff option 0 writes the brief to `docs/designs/` for peer feedback. This is a one-developer setup with no team review step.
*   **A council inside the brainstorm by default.** One runs only when the user asks (D5). `feature` already offers councils on contested design choices.
*   **The `egm-lite` light path.** It is the next feature (`docs/HANDOFF.md`) and answers a different question: how small changes skip the full flow.
*   **Routing the installed plugin's `/egm:egm-brainstorm`.** It keeps working for anyone who types it. This skill does not call or change it.

## Open Questions

None open. The five questions raised while drafting the overview were decided by the author on 2026-12-04 and are recorded below.

### Decided

*   **D1. Brief location (Q1).** The brief is drafted in `<repo>/.xagent/brainstorm/<name>/concepts_brief.md` (local, gitignored) and, when the user approves it, saved to `docs/briefs/<name>.md` and committed. Rejected: a local-only brief (lost with the clone, not on record) and writing it straight to `docs/designs/<name>.md` (its headings would become the design's, and `egm-draft` Step 6.1's brief-versus-draft check would have nothing to compare).
*   **D2. State is files only (Q2).** A lens is done when its report file exists. No JSON state file.
*   **D3. Three core lenses, more by topic (Q3).** Every round runs `zoom_out`, `design_critic` and `inventive_catalyst`. The lead adds any of the other four when the idea touches its theme, and says which before launching. "Run all lenses" runs all seven.
*   **D4. No new script (Q4).** The skill text calls `delegate.ps1` directly. `delegate.ps1` gains `-Mode brainstorm`.
*   **D5. Council on request only (Q5).** The skill points at `delegate`'s Council section; it never starts one unasked.

## Critical User Journeys (CUJs)

### CUJ 1: A rough idea becomes a brief, then a feature

*   **Given**: A repo on `main`, with the `brainstorm`, `feature` and `delegate` skills installed and no feature in progress.
*   **When**: The user says "let's brainstorm a light path for small changes". The lead asks open-ended questions over several turns, then states a 2–3 sentence hypothesis and asks whether to run the lenses. The user says yes.
*   **Then**: The lead names the lenses and models (three runs) and starts them, two at a time. When they finish, it writes `.xagent/brainstorm/light-path/concepts_brief.md` and names the two or three objections that matter most. The user answers them, and after one more round approves the brief. The lead saves it to `docs/briefs/light-path.md` and commits it on `main`. The user says "design a feature for it". `feature` proposes the name `light-path`, creates the feature, reads the brief, confirms the context in one message and drafts the overview without asking the problem again.

### CUJ 2: Brainstorm without a feature

*   **Given**: An idea the user is not sure is worth building.
*   **When**: The user brainstorms it, reads the brief and says "keep it for later".
*   **Then**: The brief is committed to `docs/briefs/<name>.md`. No feature branch or `feature.ps1` state exists. Months later "design a feature for <name>" finds the brief.

### CUJ 3: The session closes mid-round

*   **Given**: Round 2 started three lenses; one report was written, then the session closed.
*   **When**: In a new session the user says "continue the brainstorm on <name>".
*   **Then**: The lead reads `concepts_brief.md` and the `r2/` folder, sees one report and two missing, and reruns only the two missing lenses (their runs from the old session are gone). It does not repeat the questions.

### CUJ 4: A lens fails

*   **Given**: `inventive_catalyst` fails twice on its first candidate.
*   **When**: The role has a second candidate in `models.json`.
*   **Then**: The lead reruns it once with `-From 2`. If that fails too, the brief's lens table lists it as **not run**, never as "no findings", and the lead tells the user before asking how to address the objections.

## Technical Plan

### Architecture

```text
user ("let's brainstorm X")
  |
  v
skills/brainstorm/SKILL.md  (lead: Claude Code)
  |  follows ../feature/egm/skills/egm-brainstorm/SKILL.md, with listed differences
  |
  |-- Step 1: questions in chat --> hypothesis --> user confirms
  |
  |-- Step 2: per lens (at most 2 at a time)
  |      delegate.ps1 -Profile review -Mode brainstorm -Persona <p>
  |                   -Repo <repo> -TaskId bs-<name12>-r<k>-<code> -TaskFile r<k>/concept.md
  |        --> reviewFile copied to .xagent/brainstorm/<name>/r<k>/<persona>.md
  |      lead synthesizes (synthesizer.md, BRAINSTORM) --> concepts_brief.md
  |
  |-- Step 3: user answers objections --> next round, or approve
  |
  `-- Step 4: approve --> docs/briefs/<name>.md, committed
                              |
                              v
             feature: "design a feature for <name>"
             stages/design.md "Starting from a brief" --> egm-draft Context File
```

The skill has one file, `skills/brainstorm/SKILL.md`. It owns no personas, models or EGM text: it reads the vendored EGM copy under `skills/feature/egm/` and runs lenses through `delegate`, the same way `feature` depends on `delegate` today. Packaging the three skills as one plugin is the existing plugin-packaging item in `docs/HANDOFF.md`.

### `delegate.ps1 -Mode brainstorm`

A new parameter, `-Mode`, with values `review` (default) and `brainstorm`. It is valid only with `-Profile review`; any other profile with `-Mode brainstorm` fails with one JSON error line. With `brainstorm`, the prompt `delegate.ps1` builds (today line 1105) changes in three places:

*   `Mode: BRAINSTORM` instead of `Mode: REVIEW`.
*   No Target Standard, even when `-Standard` is passed or `standards.json` names one: upstream's brainstorm passes none, and the standards grade documents, not ideas.
*   No worker-contract "Harness context" paragraph, and the target heading becomes `# Feature concept (FeatureConcept: brainstorm this; the repository is available read-only for context)`.

Everything else is unchanged: the read-only worktree at `-Base` (default `HEAD`), the sandbox, the role from `models.json` `lenses`, `-From`, the result schema and `reviewFile`. The lens role table is shared with design review, so a model swap in `models.json` applies to both.

### The concept file

For round `<k>` the lead writes `<repo>/.xagent/brainstorm/<name>/r<k>/concept.md`:

*   the confirmed hypothesis;
*   the constraints and boundaries the user gave;
*   from round 2 on, a "Decided so far" list: each earlier objection and the user's answer, one line each;
*   a GoldfishContext list of repo files the idea touches, as in `stages/design-review.md`.

It does not include the brief or earlier lens reports, so each lens stays a goldfish.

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

Run id: `bs-<name12>-r<k>-<code>`, where `<name12>` is `<name>` cut to 12 characters without a trailing `-`. At most two runs at once (the two sandbox slots). A `sandbox: no free slot` error means another session is using the slots: wait for a run to finish and start again; it is not a failed lens. Failed runs follow `stages/design-review.md` "Failed reviewers": retry once, then `-From 2` if the role has a second candidate, else **not run**. After copying each `reviewFile`, the lead runs `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>`.

Before a round starts, the lead says in one line which lenses run, on which models, and how many runs that is.

### The brief

The lead does the synthesizer's job (`skills/feature/egm/agents/synthesizer.md`, BRAINSTORM): deduplicate, rank by severity, and write `concepts_brief.md` in upstream's format, with two additions:

*   a `Name:` line under the title (the kebab-case `<name>`, used by `feature` to find it);
*   a final `## Lens Runs` table: round, lens, `agent`/`model` that ran, status (`done` or `not run`).

A finding the lead leaves out of the brief is listed under the round in `## Lens Runs` as "dropped: <one line reason>", so nothing is dropped silently.

### Resume

"Continue the brainstorm" (on `<name>`, or the only folder under `.xagent/brainstorm/` without a committed `docs/briefs/<name>.md`) reads the brief and the latest `r<k>/` folder. If `concept.md` exists and some lens reports are missing, it reruns only those. If all reports exist and the brief's `## Lens Runs` lacks round `<k>`, it synthesizes. Otherwise it continues at Step 3.

### Finalize and handoff

When the user approves the brief, the lead copies it to `docs/briefs/<name>.md` and commits it alone, with the message `docs: brief <name>`. On a branch other than the default branch, it asks once first, because `feature new` branches from `main` and will not see a brief committed elsewhere. The handoff question offers, in plain words: design it as a feature now, keep refining, or keep the brief for later. Upstream's RFC option is dropped (Non-Goals).

"Design it as a feature now" starts `feature` with `<name>` as the proposed feature name.

### Changes to `feature`

*   **`stages/design.md`, new section "Starting from a brief".** After `new`, if `docs/briefs/<name>.md` exists (or the user names a brief), pass it to `egm-draft` as its Context File. Step 1's confirmation then quotes the brief's Overview and Goals instead of asking for them. Step 6.1 compares the draft against it. A brief and an existing design doc are not combined: an adopted design doc wins, and the brief is GoldfishContext for review.
*   **`SKILL.md` routing.** "Let's brainstorm X" goes to the `Must not fire` row, and the frontmatter description says so, so `feature` does not start on a brainstorm request.

### Installation

A junction `~/.claude/skills/brainstorm` to `skills/brainstorm`, like `feature` and `delegate`. The existing `delegate.ps1` allow rule covers the lens runs. No new allow rule is needed, since the skill has no script.

### Verification

*   **Pester (`skills/delegate/tests/DelegateLaunch.Tests.ps1`):** `-Mode brainstorm` writes `Mode: BRAINSTORM`, no Target Standard and the concept heading into the task file; `-Mode brainstorm` with `-Profile code` fails with one JSON line; the default stays `Mode: REVIEW`.
*   **Live trial:** brainstorm the next feature (the `egm-lite` light path) end to end with the new skill, then start its design with `feature` and check CUJ 1's "Then". Record findings in `docs/test-plan.md`.
*   **Routing check:** "let's brainstorm X" in a fresh session starts `brainstorm`, not `feature`; "design a feature for X" still starts `feature`.

## Alternatives Considered

### Alternative A: A brainstorm stage inside `feature`

The plan in `docs/designs/feature-skill.md` Future Improvements: a stage before `design`, with the brief kept in `docs/features/<name>/`.

*   **Pros**: One skill, one entry point. The brief is on the feature branch from the start, and `feature.ps1 status` could report the brainstorm.
*   **Cons**: Every brainstorm creates a feature branch and state, and blocks starting any other feature while it runs (`new` refuses when another feature is in progress). An idea that is dropped, or turns out small enough for `delegate` alone, leaves an abandoned feature behind. `feature.ps1` needs a new stage, a schema change and tests.
*   **Reason for Rejection**: Rejected by author (2026-12-04): a separate skill lets each user pick the parts they want, and a brief should not need a feature.

### Alternative B: Use the installed plugin's `/egm:egm-brainstorm` as it is

*   **Pros**: No code. Upstream maintains it.
*   **Cons**: It needs a typed slash command (`disable-model-invocation: true`). Its lenses are Claude subagents, which spend Claude quota and add no second model family. Its brief lands in the working folder or `scratch/`, where `feature` does not look.
*   **Reason for Rejection**: Rejected by author: it breaks the plain-language rule and the "no Claude quota on review" goal (`docs/designs/feature-skill.md` G1 and The Problem).

### Alternative C: Claude subagents for the lenses, inside the new skill

The new skill would spawn the personas with Claude Code's `Agent` tool (as the `egm:*` agent types), not through `delegate.ps1`.

*   **Pros**: No change to `delegate.ps1`. Faster: no worktree, no sandbox, no Cursor start-up.
*   **Cons**: Spends Claude quota, and every lens is Claude, the same family as the lead, so the critique shares the lead's blind spots. The repo rule "never use a Claude model for a worker or a goldfish" (`skills/feature/SKILL.md`) would need an exception.
*   **Reason for Rejection**: Rejected by author: other model families are the point of the goldfish lenses in this repo.

### Alternative D: The brief stays local, or goes straight to `docs/designs/`

*   **Pros**: Local only: nothing is committed. `docs/designs/`: `feature` adopts it with `new -DesignDoc` and no new section in `stages/design.md`.
*   **Cons**: Local only: lost with the clone and not on record, so CUJ 2 breaks. `docs/designs/`: the brief's five headings become the design's headings, `stages/design.md` then runs a gap check instead of a draft, and `egm-draft` Step 6.1 has no brief to compare against.
*   **Reason for Rejection**: Rejected by author (D1).

### Alternative E: All seven lenses every round

Upstream's behaviour.

*   **Pros**: No judgement call about which lenses apply. Matches the vendored text.
*   **Cons**: Seven runs, two at a time, is about four waves per round. Three of the themes (observability for on-call, schema migration, team-facing user experience) rarely apply to a local developer tool, and their reports would be mostly noise to synthesize.
*   **Reason for Rejection**: Rejected by author (D3). "Run all lenses" keeps it available.

### Alternative F: A `brainstorm.ps1` helper script

It would compute paths and run ids, list missing lens reports on resume, and commit the brief.

*   **Pros**: Resume and naming would be tested code, not skill text the lead follows.
*   **Cons**: A new script needs its own allow rule, tests and maintenance. The skill's state is a handful of files whose presence answers every resume question.
*   **Reason for Rejection**: Rejected by author (D4). Revisit if the live trial shows the lead getting resume wrong.

## Non-Functional Requirements

*   **Cost.** A round of three lenses is three Cursor (or `agy`) review runs from the shared allowance, about the size of three design-review lenses. A full seven-lens round is seven. The lead states the count before each round (G3). No Claude subagents are spawned.
*   **Time.** Two runs at a time: a three-lens round is two waves.
*   **Privacy.** The concept file and lens reports stay in `.xagent/` (gitignored). Only the approved brief is committed, so the user reads what goes into the repo before it does (the repo is public).
