# `brainstorm`: shape a rough idea into a concepts brief before design

*   **Author:** Eugene Chin
*   **Status:** Approved
*   **Date:** 2026-12-04
*   **Amended:** 2026-12-05, as-built notes from the build (marked "(as built)")

--------------------------------------------------------------------------------

## Overview

`feature` starts at drafting a design doc (`stages/design.md` follows the vendored `egm-draft`). It assumes the problem, goals and main approach are already clear. When they are not, nothing in this repo helps get them clear first.

This design adds a standalone skill, `brainstorm`, alongside `feature` and `delegate`, built around the vendored EGM `egm-brainstorm` (`skills/feature/egm/skills/egm-brainstorm/SKILL.md`). It does the following:

1. It questions the user about the idea until the problem statement and boundaries are clear.
2. It runs goldfish lenses on the idea in `Mode: BRAINSTORM`, on non-Claude models through `delegate.ps1`.
3. It writes the result to a concepts brief and refines it with the user over rounds.
4. It hands the brief to `feature`, whose design stage drafts from it.

The user starts it in plain language ("let's brainstorm X") and can use it alone: a brief does not have to become a feature. `feature` keeps working without it.

### Terms

*   **Concepts brief:** the brainstorm's output file, in upstream's `concepts_brief.md` format: Overview, Analysis, Goals vs. Non-Goals, Alternatives Weighed, Key Decisions & Staging for Next Steps.
*   **Hypothesis:** the 2–3 sentence summary of the idea that the user confirms before any lens runs (upstream's readiness gate).
*   **Lens:** one read-only `delegate.ps1 -Profile review -Persona <name>` run. In this feature it runs in `Mode: BRAINSTORM` and reads the hypothesis, not a design doc.
*   **`feature` and `feature.ps1`:** `feature` is the Claude Code skill (router and stage files) that takes a feature from design to `main`; `feature.ps1` is its PowerShell script, the only writer of a feature's state. `feature.ps1 new` creates a feature and its branch from `main`; `feature.ps1 commit-records` commits the files under `docs/features/<name>/` on the feature branch.
*   **`delegate.ps1`:** the script that runs one non-Claude agent (Cursor CLI, or Google's `agy` CLI for Gemini) in a sandboxed git worktree of the repo, read-only for review runs, and prints one JSON summary. For a review run the summary's `reviewFile` is the path of the report it saved under `.xagent/runs/<task id>/`. `-TaskFile` is the lead's input file; `delegate.ps1` wraps it with the persona text and the mode into its own `.xagent/task-*.md` in the worktree. Roles and their ordered model candidates come from `skills/delegate/models.json` (`lenses` maps each persona to a role; `-From 2` starts at the role's second candidate).
*   **`egm-draft` and its Context File:** the vendored EGM skill that `feature`'s design stage follows to draft a design doc section by section. Its optional Context File is a predecessor document (normally a concepts brief) that Step 1 reads instead of asking for the problem, Step 4 takes rejected alternatives from, and Step 6.1 compares the finished draft against.
*   **Decision 001:** `docs/decisions/001-vendor-egm-workflow.md`, which vendors EGM's files byte-identical to upstream and adapts them only through this repo's own skill and stage files.
*   **GoldfishContext:** a plain-text list headed `GoldfishContext (read-only):`, one repo path per line, relative to the repo root, optionally followed by a note in parentheses, that tells a lens which files to read besides its target. Example: `GoldfishContext (read-only):` then `- skills/delegate/SKILL.md`.
*   **`egm-brainstorm`'s steps:** Step 1 asks open-ended questions until the problem is clear and ends with a readiness gate on the hypothesis; Step 2 runs the lenses and synthesizes their findings into the brief; Step 3 loops with the user over the objections; Step 4 finalizes the brief and offers the next step.
*   **`egm-draft` Step 6.1:** before the design is final, the lead re-reads the brief, lists every question the brief decided that the draft decides differently (and any new architecture, interface or dependency the brief did not raise), and asks the user to settle each one.
*   **Standard:** a document-grading checklist in `skills/delegate/personas/` (for example `zoom-out-standard.md`) appended to a review lens's prompt as its "Target Standard"; `personas/standards.json` names each persona's default.
*   **`feature.ps1 decision`:** the command that appends one line (a dismissed finding, a decision, a stop) to the feature's committed `decisions.md`. Brainstorm has no feature, so it records lens failures in files instead.
*   **`quota stop:`:** the error `delegate.ps1` returns when an `agy` run stopped because the Gemini quota ran out after launch; a retry then skips `agy` and runs the role's next candidate.
*   **`stages/design.md`:** the `feature` skill's design-stage instructions.
*   **`FeatureConcept`:** the label upstream's synthesizer uses for the idea it passes to brainstorm lenses; the personas' BRAINSTORM sections evaluate "the raw feature concept". The heading names it so the persona knows what it is reading.
*   **Council:** `delegate`'s procedure for a contested decision: three read-only models answer the same neutral question file, up to three rounds, and the lead synthesizes their answers or writes an escalation brief for the user. It costs three runs per round.
*   **Round:** one pass of lenses plus the lead's synthesis into the brief.
*   **Lead:** the Claude Code session running the skill. It asks the questions, synthesizes and writes the brief.

## The Problem

*   **`feature` has no front end for unclear ideas.** Its design stage drafts section by section from a problem statement given in chat. When the idea is still rough, the drafting turns into the brainstorm. Lens critique then arrives only in design review, after a full doc is written. Rejected alternatives live only in the chat, and `egm-draft` Step 4 says it has "no other source for them" than the brief's Alternatives Weighed section.
*   **The installed plugin's `/egm:egm-brainstorm` does not fit this repo's loop.** All EGM skills set `disable-model-invocation: true`, so it needs a typed slash command (against the plain-language rule, `docs/designs/feature-skill.md` G1). Its lenses are Claude subagents, so they spend Claude quota and give no second model family. Its brief lands in the working folder or `scratch/`, and nothing in `feature` looks there.
*   **The pieces exist but are not wired.** The vendored copy is in the repo but unrouted (`docs/HANDOFF.md`). Eight of the nine personas in `skills/delegate/personas/` (all but `drift_report`) already have an `IF Mode: BRAINSTORM` section. But `delegate.ps1` always writes `Mode: REVIEW` into a lens prompt (`skills/delegate/scripts/delegate.ps1:1105`), so no lens can run in brainstorm mode today.
*   **A stage would tie it to `feature`.** The deferred plan (`docs/designs/feature-skill.md` Future Improvements) put brainstorming in front of `design` as a stage. That makes every brainstorm start a feature branch and state, even for an idea that ends up dropped or handled with `delegate` alone. The author prefers a separate skill (2026-12-04) so each user can pick the parts they want: a brainstorm needs no feature branch, no `feature.ps1` state and no free feature slot. (Installing it still needs `feature` and `delegate` beside it; see Installation.)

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

## Decisions

No questions are open. The five raised while drafting the overview were decided by the author on 2026-12-04.

*   **D1. Brief location (Q1).** The brief is drafted in `<repo>/.xagent/brainstorm/<name>/concepts_brief.md` (local, gitignored) and, when the user approves it on `main`, saved to `docs/briefs/<name>.md` and committed. On any other branch it stays in `.xagent/` until `feature` picks it up (see "Finalize and handoff"). Rejected: a local-only brief (lost with the clone, not on record) and writing it straight to `docs/designs/<name>.md` (its headings would become the design's, and `egm-draft` Step 6.1's brief-versus-draft check would have nothing to compare).
*   **D2. State is files only (Q2).** A round's intended lenses are listed in its `lenses.txt` before any starts; a lens is done when its report file exists. No JSON state file.
*   **D3. Three core lenses, more by topic (Q3).** Every round runs `zoom_out`, `design_critic` and `inventive_catalyst`. The lead adds any of the other four when the idea touches its theme, and says which before launching. "Run all lenses" runs all seven.
*   **D4. No new script (Q4).** The skill text calls `delegate.ps1` directly. `delegate.ps1` gains `-Mode brainstorm`.
*   **D5. Council on request only (Q5).** The skill points at `delegate`'s Council section; it never starts one unasked.

## Critical User Journeys (CUJs)

### CUJ 1: A rough idea becomes a brief, then a feature

*   **Given**: A repo on `main`, with the `brainstorm`, `feature` and `delegate` skills installed and no feature in progress.
*   **When**: The user says "let's brainstorm a light path for small changes". The lead asks open-ended questions over several turns, then states a 2–3 sentence hypothesis and asks whether to run the lenses. The user says yes.
*   **Then**: The lead names the lenses and models (three runs) and starts them, two at a time. When they finish, it writes `.xagent/brainstorm/light-path/concepts_brief.md` and names the two or three highest-severity objections. The user answers them, and after one more round approves the brief. The lead saves it to `docs/briefs/light-path.md` and commits it on `main`. The user says "design a feature for it". `feature` proposes the name `light-path`, creates the feature, reads the brief, confirms the context in one message and drafts the overview without asking the problem again.

### CUJ 2: Brainstorm without a feature

*   **Given**: An idea the user is not sure is worth building; the repo is on `main`.
*   **When**: The user brainstorms it, reads the brief and says "keep it for later".
*   **Then**: On `main`, the brief is committed to `docs/briefs/<name>.md`. (Approved on another branch, it stays in `.xagent/brainstorm/<name>/` in this clone until a feature uses it; the lead says so at approval.) No feature branch or `feature.ps1` state exists. Months later "design a feature for <name>" finds the brief.

### CUJ 3: The session closes mid-round

*   **Given**: Round 2 listed four lenses in `r2/lenses.txt` (the three core lenses and `comprehension`); one report was written, then the session closed.
*   **When**: In a new session the user says "continue the brainstorm on <name>".
*   **Then**: The lead reads `concepts_brief.md` and the `r2/` folder, compares `lenses.txt` with the reports, sees one report and three missing, and reruns only the three missing lenses (their runs from the old session are gone). It does not repeat the questions.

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
  |                   -Repo <repo> -TaskId bs-<name>-r<k>-<code>  -TaskFile <work dir>/r<k>/concept.md
  |        --> reviewFile copied to .xagent/brainstorm/<name>/r<k>/<persona>.md
  |      lead synthesizes (synthesizer.md, BRAINSTORM) --> concepts_brief.md
  |
  |-- Step 3: user answers objections --> next round, or approve
  |
  `-- Step 4: approve --> docs/briefs/<name>.md, committed on main
                         (other branch: stays in .xagent/brainstorm/<name>/)
                              |
                              v
             feature: "design a feature for <name>"
             stages/design.md "Starting from a brief" --> egm-draft Context File
```

The skill has one file, `skills/brainstorm/SKILL.md`. It owns no personas, models or EGM text: it reads the vendored EGM copy under `skills/feature/egm/` and runs lenses through `delegate`, the same way `feature` depends on `delegate` today. Packaging the three skills as one plugin is the existing plugin-packaging item in `docs/HANDOFF.md`.

### `delegate.ps1 -Mode brainstorm`

A new parameter, `-Mode`, with values `review` (default) and `brainstorm`. It is valid only with `-Profile review`; any other profile with `-Mode brainstorm` fails with one JSON error line. With `brainstorm`, the prompt `delegate.ps1` builds (today line 1105) changes in these places:

*   `Mode: BRAINSTORM` instead of `Mode: REVIEW`.
*   No Target Standard: the `standards.json` default is skipped, and an explicit `-Standard` is refused (one JSON error line). Upstream's brainstorm passes none, and the standards grade documents, not ideas.
*   No worker-contract "Harness context" paragraph, and the target heading becomes `# Feature concept (FeatureConcept: brainstorm this; the repository is available read-only for context)`.
*   The outer prompt (today near line 1130) says the task file holds a feature concept, not a target document, and asks for the full brainstorm report as the final message.
*   For an `agy` run, `--json-schema` names a new `brainstorm.schema.json` with one required string, `report`, instead of `review.schema.json`. A schema is required: probe P1 (`docs/designs/model-roles.md`) showed that `agy -p --mode plan` without one writes a plan file and asks for approval instead of answering. `review.schema.json` does not fit either: it requires a document `verdict` and review-shaped findings, and the BRAINSTORM output formats (for example `inventive_catalyst`'s contradiction fields, or "No false compromise detected") have neither. The `report` string becomes the `reviewFile` body, and the review-format rewrite (`## Verdict:`) is skipped in brainstorm mode; an empty `report` fails the run. `design_critic` is a core lens and its role (`judge-c`) puts `agy` first, so this path runs every round.

Everything else is unchanged: the read-only worktree at `-Base` (default `HEAD`), the sandbox, the role from `models.json` `lenses`, `-From`, the result schema and `reviewFile`. The lens role table is shared with design review, so a model swap in `models.json` applies to both.

### The concept file

Before writing anything under `.xagent/`, the lead makes sure git ignores it: if `git check-ignore -q .xagent/x` fails, it appends `.xagent/` to `.git/info/exclude`, as `delegate.ps1` does on its first run. In a repo where `delegate` never ran, the concept file is otherwise untracked and one `git add .` away from a public commit.

For round `<k>` the lead writes `<repo>/.xagent/brainstorm/<name>/r<k>/concept.md`:

*   the confirmed hypothesis;
*   the constraints and boundaries the user gave;
*   from round 2 on, a "Decided so far" list: each earlier objection and the user's answer, one line each;
*   a GoldfishContext list only of repo files the user named. The lead does not guess which files an idea touches: the BRAINSTORM personas search the code themselves, and a guessed list would narrow that search.

It is the whole of what a lens is told about the idea, in this shape: `# <name>`, `## Hypothesis`, `## Constraints and boundaries`, `## Decided so far` (round 2 on), then the GoldfishContext list if any. It does not include the brief or earlier lens reports, so each lens stays a goldfish. Beside it, before any lens starts, the lead writes `r<k>/lenses.txt`: the round's lens codes on one line (for example `zo, dc, ic, cm`), so resume knows what the round meant to run. It is a separate file so the lenses do not read the lead's bookkeeping.

Lenses read the repo at `HEAD` (each runs in a worktree of it). When the user names a file with uncommitted changes, or an untracked file, the lead passes it with `-TargetFile` (copied beside the task file) and says so; the repo needs at least one commit.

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

*   **Run id:** `bs-<name>-r<k>-<code>`, with the full `<name>`. `<name>` follows `feature`'s pattern `^[a-z0-9][a-z0-9-]{0,30}$` (at most 31 characters), so a brief name is always a valid feature name, and the id is at most 41 characters (3 + 31 + 4 for `-r10` + 3), within `delegate.ps1`'s 49. `feature`'s 12-character cut is not used: many briefs can exist at once, and two names sharing a 12-character prefix would share run folders and worktrees.
*   **Waves:** at most two runs at once (the two sandbox slots), and at most one `agy`-first lens in a wave. A lens is `agy`-first when the first candidate of its role (`models.json` `lenses`, then `roles`) has `agent: agy`; today `design_critic` and `codebase_details` share `judge-c`. Two `agy`-first lenses never share a wave, even if one may fall back, and `-From 2` reruns are launched one at a time. `agy` allows one run per machine: a second `agy` run waits 30 seconds for the lock and then, when its role has another candidate, runs on that candidate instead (`agy: busy`). Spacing them keeps both on Gemini.
*   **No free slot:** a `sandbox: no free slot` error is not a failed lens: `delegate.ps1` already waited 60 seconds for a slot (`Get-SandboxSlot`). If one of this round's own runs is live, start the next lens when it finishes. Otherwise another session holds the slots: pause the round and tell the user.
*   **Failures:** failed runs follow `skills/feature/SKILL.md` "Failed delegate.ps1 runs" and `stages/design-review.md` "Failed reviewers" (one retry; `-From 2` if the role has a second candidate; `quota stop:` retried once; other `sandbox:` errors and a Cursor usage limit stop the round), with three differences: `sandbox: no free slot` is not a failed lens (above); a lens that still fails is recorded by writing `r<k>/<persona>.not-run.md` (plain lines `lens: <persona>`, `run id: <id>`, `reason: <the summary's error, or the lead's one-line reason>`), not with `feature.ps1 decision`, so resume does not launch it again; and a lens that did not run is listed in `## Lens Runs` but does not block approving the brief.
*   **Fallbacks:** when a lens whose role puts `agy` first ran on another candidate, the lead tells the user in one line that Gemini was not used for it, and the `## Lens Runs` note gives the fallback reason from the run summary.
*   **Cleanup:** after copying each `reviewFile`, and after writing a `.not-run.md`, the lead runs `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>`.

Before a round starts, the lead says in one line which lenses run, on which models, and how many runs that is.

### The brief

The lead does the synthesizer's job (`skills/feature/egm/agents/synthesizer.md`, BRAINSTORM): deduplicate, rank by severity, and write `concepts_brief.md` in upstream's format, with these additions:

*   two plain lines right under the `#` title, before upstream's metadata bullets: `Name: <name>` (the kebab-case name `feature` uses to find it) and `Status: Draft` or `Status: Approved`. Readers match the line prefixes `Name: ` and `Status: ` exactly;
*   a `## Lens Runs` table of what was launched, five columns: round, lens, `agent`/`model` that ran, status (`done` or `not run`), note (for `not run`, the `reason:` value of the `.not-run.md`; for a fallback, its reason). Only synthesis writes rows: a round's rows are appended together with its findings, and earlier rounds' rows are kept as they are, so a round with no rows has not been synthesized. Example row: `| 1 | design_critic | agy/gemini-4-neon-medium | done | |`;
*   a final `## Dropped Findings` list: one line per finding the lead left out of the brief, with round, lens, the finding and the reason, for example `- r1 zoom_out: "rewrite in Rust" — outside the stated constraints`.

Nothing is dropped silently: every finding is in the brief or in `## Dropped Findings`.

### Resume

"Continue the brainstorm" (on `<name>`, or the only folder under `.xagent/brainstorm/` whose `concepts_brief.md` is missing or says `Status: Draft`; with several, the lead asks which) reads the brief and the round folder `r<k>/` with the largest integer `<k>` (folders matching `^r\d+$`). Round `<k>` is complete when every code in `lenses.txt` has a report or a `.not-run.md`.

*   Not complete: for each code with neither file, the lead first runs `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <that run id>` (a run that died leaves its worktree, and `delegate.ps1` would reuse it at its old commit), then relaunches it. If `-Cleanup` refuses, the lead reports that and stops.
*   Complete, and the brief has no `## Lens Runs` rows for round `<k>`: synthesize, listing `.not-run.md` lenses as `not run`.
*   Complete and synthesized: continue at Step 3.
*   `r<k>/` exists without `lenses.txt` (the session closed before it was written): the round never started; the lead asks the user whether to rerun it.

### Finalize and handoff

When the user approves the brief, the lead sets its `Status:` to `Approved`. On `main` (the branch `feature.ps1 new` creates features from), it copies the brief to `docs/briefs/<name>.md` and commits that path only (`git commit -m "docs: brief <name>" -- docs/briefs/<name>.md`), so nothing else staged is published. If `docs/briefs/<name>.md` already exists, the lead asks whether to replace it or pick another name. If `git add` or `git commit` fails, the lead shows the error and leaves the brief in `.xagent/`, as off `main`. On any other branch it commits nothing: `feature new` branches from `main`, so a brief committed elsewhere would not reach the feature. The approved brief stays at `.xagent/brainstorm/<name>/concepts_brief.md`, the lead tells the user where it is, and `feature` commits it to `docs/briefs/<name>.md` on the feature branch when it uses it, so it reaches `main` with the feature. The handoff question offers, in plain words: design it as a feature now, keep refining, or keep the brief for later. Upstream's RFC option is dropped (Non-Goals).

"Design it as a feature now" starts `feature` with `<name>` as the proposed feature name. If `feature.ps1 new` refuses (uncommitted changes, or another feature in progress), the lead shows its error and stops; the brief is already saved, so the user can start the feature later.

### Changes to `feature`

*   **`stages/design.md`, new section "Starting from a brief".** After `new` has succeeded on a clean tree, look for the brief in this order: a brief the user names; `docs/briefs/<name>.md` on the feature branch; `.xagent/brainstorm/<name>/concepts_brief.md`, only if it says `Status: Approved` (a draft is never committed; the lead tells the user to finish or approve it first). For that local copy of a brief approved off `main`, the lead copies it to `docs/briefs/<name>.md` and commits that path only, `git commit -m "docs: brief <name>" -- docs/briefs/<name>.md`, on the feature branch). A failed `git add` or `git commit` is shown, and the local copy is used uncommitted. When `docs/briefs/<name>.md` exists and an approved local copy differs from it, the lead asks which one to use (the local one is a newer brainstorm of the same name) and, for the local one, replaces the committed file. Pass the brief to `egm-draft` as its Context File. Step 1's confirmation then quotes the brief's Overview and Goals instead of asking for them. Step 6.1 compares the draft against it. A brief and an existing design doc are not combined: an adopted design doc wins, and the brief is not used. It is not given to the review lenses either: comparing the design with the brief is the lead's Step 6.1 check, not a goldfish's.
*   **`stages/design.md` "Name and create".** Before proposing a name, the lead lists `docs/briefs/` and `.xagent/brainstorm/`; if one brief matches the request, it proposes that brief's `Name:`, so CUJ 2's "months later" finds it.
*   **`stages/design.md` "Draft".** The finished design ends with the project mark (file 6 quotes it) in place of the template's `*Drafted with EGM*` line. The author asked for it during this design (option (c)); it applies to every new design, not only to designs from a brief.
*   **`SKILL.md` routing.** "Let's brainstorm X" goes to the `Must not fire` row, and the frontmatter description states the same exclusion, so `feature` does not start on a brainstorm request.

### Installation

A junction `~/.claude/skills/brainstorm` to `skills/brainstorm`, like `feature` and `delegate`. `brainstorm` needs both installed beside it: `delegate` for the lens runs and `feature` for the vendored EGM text under `skills/feature/egm/`. So picking `brainstorm` alone is not possible yet; one plugin (Future Improvements) would remove that. The existing `delegate.ps1` allow rule covers the lens runs. The brief commit is a plain `git add` and `git commit` on one path, like the `git` merges `feature`'s build stage already runs; no allow rule is added for it, so outside auto mode Claude Code asks once before the commit, which is the user's check before anything reaches the public repo.

### Verification

*   **Pester (`skills/delegate/tests/DelegateLaunch.Tests.ps1`):** `-Mode brainstorm` writes `Mode: BRAINSTORM`, no Target Standard and the concept heading into the task file; `-Mode brainstorm` with `-Profile code` fails with one JSON line; the default stays `Mode: REVIEW`; an `agy` brainstorm run passes `brainstorm.schema.json` and its `report` becomes the `reviewFile` body.
*   **Live trial:** brainstorm the next feature (the `egm-lite` light path) end to end with the new skill, then start its design with `feature` and check CUJ 1's "Then". Record findings in `docs/test-plan.md`.
*   **Routing check:** "let's brainstorm X" in a fresh session starts `brainstorm`, not `feature`; "design a feature for X" still starts `feature`.

## Alternatives Considered

### Alternative A: A brainstorm stage inside `feature`

The plan in `docs/designs/feature-skill.md` Future Improvements: a stage before `design`, with the brief kept in `docs/features/<name>/`.

*   **Pros**: One skill, one entry point. The brief is on the feature branch from the start, and `feature.ps1 status` could report the brainstorm.
*   **Cons**: Every brainstorm creates a feature branch and state, and blocks starting any other feature while it runs (`new` refuses when another feature is in progress). An idea that is dropped, or turns out small enough for `delegate` alone, leaves an abandoned feature behind. `feature.ps1` needs a new stage, a schema change and tests.
*   **Reason for Rejection**: Rejected by author (2026-12-04): a separate skill lets each user pick the parts they want, and a brief should not need a feature.

### Alternative B: Use the installed plugin's `/egm:egm-brainstorm` as it is

The user types the plugin's command and copies the brief where `feature` looks.

*   **Pros**: No code. Upstream maintains it.
*   **Cons**: It needs a typed slash command (`disable-model-invocation: true`). Its lenses are Claude subagents, which spend Claude quota and add no second model family. Its brief lands in the working folder or `scratch/`, where `feature` does not look.
*   **Reason for Rejection**: Rejected by author: it breaks the plain-language rule and G3 here and the rule "Never use a Claude model for a worker or a goldfish" (`skills/feature/SKILL.md`); also `docs/designs/feature-skill.md` G1.

### Alternative C: Claude subagents for the lenses, inside the new skill

The new skill would spawn the personas with Claude Code's `Agent` tool (as the `egm:*` agent types), not through `delegate.ps1`.

*   **Pros**: No change to `delegate.ps1`. Faster: no worktree, no sandbox, no Cursor start-up.
*   **Cons**: Spends Claude quota, and every lens is Claude, the same family as the lead, so the critique shares the lead's blind spots. The repo rule "never use a Claude model for a worker or a goldfish" (`skills/feature/SKILL.md`) would need an exception.
*   **Reason for Rejection**: Rejected by author: other model families are the point of the goldfish lenses in this repo.

### Alternative D: The brief stays local, or goes straight to `docs/designs/`

Two other homes for the approved brief.

*   **Pros**: Local only: nothing is committed. `docs/designs/`: `feature` adopts it with `new -DesignDoc` and no new section in `stages/design.md`.
*   **Cons**: Local only: lost with the clone and not on record, so CUJ 2 breaks. `docs/designs/`: the brief's five headings become the design's headings, `stages/design.md` then runs a gap check instead of a draft, and `egm-draft` Step 6.1 has no brief to compare against.
*   **Reason for Rejection**: Rejected by author (D1): a local-only brief is lost with the clone, and a brief in `docs/designs/` would replace the design's structure and remove the brief-versus-draft check.

### Alternative E: All seven lenses every round

Upstream's behaviour.

*   **Pros**: No judgement call about which lenses apply. Matches the vendored text.
*   **Cons**: Seven runs, two at a time, is four waves per round (the last runs one lens), more with two `agy`-first lenses. Three of the seven lenses target themes (observability for on-call, schema migration, team-facing user experience) that rarely apply to a local developer tool, so most of their findings would end up in `## Dropped Findings`.
*   **Reason for Rejection**: Rejected by author (D3): four waves per round, partly spent on themes that rarely apply to a local tool. "Run all lenses" keeps it available.

### Alternative F: A `brainstorm.ps1` helper script

It would compute paths and run ids, list missing lens reports on resume, and commit the brief.

*   **Pros**: Resume and naming would be tested code, not skill text the lead follows.
*   **Cons**: A new script needs its own allow rule, tests and maintenance. The skill's state is a handful of files whose presence answers every resume question.
*   **Reason for Rejection**: Rejected by author (D4): a script, its allow rule and its tests cost more than the few file checks it would replace. Revisit if the live trial shows the lead getting resume wrong.

### Alternative G: Structured output for `agy` brainstorm runs

The chosen path is a one-field schema (`report`). Two others were weighed: no schema at all (plain Markdown `response`), and reusing `review.schema.json`; a full per-persona brainstorm schema is a third.

*   **Pros**: No schema: nothing new to maintain. `review.schema.json`: no new file. A full schema: parsed fields per persona.
*   **Cons**: No schema: probe P1 showed `agy -p --mode plan` then writes a plan file and asks for approval instead of answering. `review.schema.json`: forces a document verdict and drops persona-specific fields. A full schema: seven personas' different formats to encode, while the lead reads the reports as text anyway.
*   **Reason for Rejection**: Rejected by the lead during design review (phase 9 found the P1 problem with the no-schema path, which phase 7 had chosen): one string field keeps each persona's own format and still gives `agy` the schema it needs.

## Non-Functional Requirements

*   **Cost.** A round of three lenses is three Cursor (or `agy`) review runs from the shared allowance, the same run kind as a design-review lens. A full seven-lens round is seven. The lead states the count before each round (G3). No Claude subagents are spawned.
*   **Time.** Two runs at a time, and at most one `agy`-first lens per wave: a three-lens round is two waves; a round with both `agy`-first lenses (`design_critic` and `codebase_details`) takes one wave more. The lead's one-line launch statement names the models, so the user sees this before the round starts.
*   **Privacy.** The concept file and lens reports stay in `.xagent/` (gitignored). Only the approved brief is committed, so the user reads what goes into the repo before it does (the repo is public).

--------------------------------------------------------------------------------

## Risks & Mitigations

| Risk | Mitigation | What remains |
|---|---|---|
| Concept files or lens reports committed to the public repo | `.xagent/` is excluded before the first write; the brief commit names its one path | A user who force-adds `.xagent/` |
| Two sessions work on the same brainstorm | None: one developer, one session per idea is assumed | The later write wins; the reports are still on disk |
| Slots or the `agy` lock held by another session (a `feature` review, another brainstorm) | `delegate.ps1`'s own 60-second slot wait absorbs short holds; if it expires, the round pauses and the user is told. An `agy` run that finds the machine-wide `xagent.agy` lock held for 30 seconds runs on its role's next candidate; the lead reports that Gemini was not used | A slow round; brainstorm runs pass no `-Feature`, so `feature`'s cap of 2 does not count them, and the two sandbox slots are the shared limit |
| Rounds go on without end | Each round states its run count first (G3); the user decides when to approve | Cost is the user's call |
| Resume picks the wrong round state | `lenses.txt`, `.not-run.md` stubs, brief `Status:` | Skill text, not tested code (Alternative F) |
| Lenses read committed code only (a worktree at `HEAD`) | Uncommitted or untracked files the user names go in with `-TargetFile` | Changes the user does not name are not seen |
| A lens model is poor at ideation | `## Lens Runs` shows who ran; trigger in Future Improvements | Until a note is written, the shared map is used |

## Future Improvements

*   **`brainstorm.ps1`** (Alternative F), if the live trial shows resume or run naming going wrong in skill text.
*   **Brainstorm lenses on their own roles.** If a live-trial or later note in `docs/test-plan.md` records that a lens produced no finding the lead adopted into a brief (all of them in `## Dropped Findings`), add a `brainstormLenses` map to `models.json` for that lens. Today both modes share `lenses`.
*   **Plugin packaging.** `brainstorm` reads the vendored EGM copy under `skills/feature/egm/` and runs lenses through `delegate`; one plugin would remove the sibling-folder assumption, as for `feature` (`docs/HANDOFF.md`).

--------------------------------------------------------------------------------

## Detailed Implementation Plan

This plan does not edit the vendored EGM files or the personas (G2, decision 001).

### Target Files to Create/Modify

#### 1. `skills/delegate/scripts/delegate.ps1` (Modify)

*   **Type / Scope**: PowerShell script, `Run` parameter set.
*   **Proposed Changes**:
    *   New parameter `[ValidateSet('review','brainstorm')] [string]$Mode = 'review'` in the `Run` set. Non-review profiles ignore `-Mode` (the default `review` changes nothing for them).
    *   Validation in the early parameter checks (the block before `-TaskFile` is resolved, today lines 866–877, before `-TaskFile` is resolved and before any role, model list or `agy` check runs): `-Mode brainstorm` with any profile other than `review` fails with `Fail "-Mode brainstorm requires -Profile review"` (one JSON line, exit 1, no agent started).
    *   Standard lookup (the `if ($isReview)` block that resolves `$stdFile`, today lines 1003–1012): skipped when `$Mode -eq 'brainstorm'`, and `-Standard` passed with `-Mode brainstorm` fails in the early checks, after the profile check, with `Fail "-Standard does not apply to -Mode brainstorm"`, since standards grade documents.
    *   Review prompt build (the `$parts` array that starts with the persona file, today lines 1104–1112), when `$Mode -eq 'brainstorm'`: write `Mode: BRAINSTORM`; no `Target Standard` part; no `Harness context` paragraph; the heading `# Feature concept (FeatureConcept: brainstorm this; the repository is available read-only for context)` before the task file's text.
    *   Outer prompt (the `$prompt = if ($isReview)` assignment, today near line 1130), in brainstorm mode: "Read .xagent/<task>. It starts with your reviewer persona and instructions, followed by the caller parameters and a feature concept.$targetNote Follow the persona's BRAINSTORM instructions exactly. This is READ-ONLY: do not create, modify or delete files. Reply with your full brainstorm report as your final message." `$targetNote` is the existing `-TargetFile` sentence, and the `agy` file-tools sentence is still appended after it.
    *   `agy` launch branch (where `review.schema.json` is copied, today near line 1174), in brainstorm mode: copy and pass the new `brainstorm.schema.json` (file 2) instead of `review.schema.json`.
    *   Result handling (the `$reviewFile` block, today lines 1394–1410, and the `$agyNoOutputError` check, today lines 1435–1440), in brainstorm mode: the report text is `$result.report` when `$result` has a `report` property (checked with `$result.PSObject.Properties['report']`, as for `findings`, since the script runs under strict mode), otherwise the final text; the `findings`/`## Verdict:` rewrite is skipped. When that text is empty or whitespace, no `reviewFile` is written (`reviewFile: null`, no fallback to the final text), and the run fails: `ok: false`, `error: "brainstorm: empty report"`, for `agy` and Cursor alike. A lens is never left with `ok: true` and no report. (as built) When an `agy` run ends `SUCCESS` with no JSON result and no text at all, the error is the existing `agy: no output` (or `agy: no output (denied: …)`), which names the tools plan mode denied; `brainstorm: empty report` covers an empty `report` field and every Cursor run with no text. Both fail with `reviewFile: null`.
    *   Summary JSON: `mode` (`review` or `brainstorm`) is added after the `$summaryOut` literal, only for `-Profile review` runs, like `waitingForAgySec` (`if ($isReview) { $summaryOut['mode'] = $Mode }`); other runs have no `mode` key, not `mode: null`. No test in `DelegateLaunch.Tests.ps1` asserts the exact summary key set (checked 2026-12-04). `runs.jsonl` is unchanged.
    *   Comment-based help: one `-Mode` line and one example.
    *   With `-Mode review` (the default), the task file, outer prompt, `agy` arguments and report rewrite are unchanged; the regression test in file 3 checks the task file and the `agy` arguments.

#### 2. `skills/delegate/brainstorm.schema.json` (Create)

*   **Type / Scope**: JSON schema for `agy` brainstorm runs, beside `review.schema.json`.
*   **Proposed Changes**: `{"type":"object","properties":{"report":{"type":"string","description":"Your full brainstorm report in Markdown, in the output format your persona's BRAINSTORM section gives"}},"required":["report"]}`. Probe P1 (`docs/designs/model-roles.md`) showed that `agy -p --mode plan` without a schema writes a plan file and asks for approval instead of answering, so every `agy` run needs one; this one keeps each persona's own format inside a single string.

#### 3. `skills/delegate/tests/DelegateLaunch.Tests.ps1` and `skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1` (Modify)

*   **Type / Scope**: Pester tests, using the existing fake-Cursor and fake-`agy` harnesses (`Invoke-AgyCase`).
*   **Proposed Changes**:
    *   `fake-agy.ps1`: when the `--json-schema` argument names `brainstorm.schema.json`, print `structured_output` as `{"report":"## Fake brainstorm report"}` instead of the review shape; with `FAKE_AGY_RESULT=empty-report`, print `{"report":"  "}` and an empty `response`.
    *   Test: a Cursor review run with `-Mode brainstorm` (persona `zoom_out`, whose default standard in `standards.json` is skipped) writes a `.xagent/task-*.md` containing `Mode: BRAINSTORM` and the concept heading, and neither `Target Standard` nor `Harness context`. The summary has `mode: brainstorm`.
    *   Test: an `agy` run with `-Mode brainstorm` passes `--json-schema .xagent/brainstorm.schema.json`; its `reviewFile` body is `## Fake brainstorm report` with no `## Verdict:` line. With `FAKE_AGY_RESULT=empty-report` the summary has `ok: false`, `error: "brainstorm: empty report"` and `reviewFile: null`, and no `.review.md` exists.
    *   Test: a Cursor run with `-Mode brainstorm` whose reply is plain Markdown writes that text as the `reviewFile` body, with no `## Verdict:` line; a Cursor brainstorm run with an empty reply has `ok: false` and the same error.
    *   Test: `-Profile code -Mode brainstorm`, and `-Profile review -Mode brainstorm -Standard zoom-out-standard.md`, each print one JSON line with `ok: false` and their error, and the fake Cursor log shows no launch.
    *   Regression test: a review run without `-Mode` still writes `Mode: REVIEW`, its standard and the `Harness context` paragraph, an `agy` review run still passes `review.schema.json`, and the summary has `mode: review`; a `code` run's and a `council` run's summaries have no `mode` key.

#### 4. `skills/delegate/SKILL.md` (Modify)

*   **Type / Scope**: Skill documentation.
*   **Proposed Changes**: A `-Mode` row in the parameter table after `-Standard` ("with `-Profile review`: `review` (default) or `brainstorm`; `brainstorm` sends `Mode: BRAINSTORM`, a feature concept instead of a document, and no standard"). Add `mode` to the summary key list (today line 72). One sentence pointing to the `brainstorm` skill as its caller.

#### 5. `skills/brainstorm/SKILL.md` (Create)

*   **Type / Scope**: Claude Code skill: the new skill.
*   **Proposed Changes**:
    *   **Frontmatter**: exactly two keys, `name: brainstorm` and `description:`. No `disable-model-invocation` (that key is what makes the vendored skill need a slash command) and no `metadata`. The description, verbatim: `"Use when the user asks to brainstorm an idea, shape a rough idea before designing it, continue a brainstorm, or approve a brainstorm brief. Examples: 'let's brainstorm X', 'brainstorm an idea for X', 'help me think through X before we design it', 'continue the brainstorm', 'approve the brief'. Do not fire on 'design a feature for X' (that is the feature skill) or on a sentence that only mentions brainstorming."`
    *   **Paths and names**: `<skill dir>`, `<delegate dir>` (`<skill dir>/../delegate`), `<egm dir>` (`<skill dir>/../feature/egm`), `<repo>`, `<name>` (kebab-case, `^[a-z0-9][a-z0-9-]{0,30}$`, proposed by the lead and confirmed by the user), `<work dir>` (`<repo>/.xagent/brainstorm/<name>`). The path paragraph from `skills/feature/SKILL.md` adapted as follows: keep the prefix list (`${CLAUDE_PLUGIN_ROOT}/`, `../../`, `<plugin-root>/`, `~/.gemini/config/plugins/egm/`); `agents/<persona>.md` is `<delegate dir>/personas/<persona>.md`, except `agents/synthesizer.md`, which is `<egm dir>/agents/synthesizer.md`; `resources/execution_instructions.md` is `<egm dir>/resources/execution_instructions.md`; skip the `docs/claude.md`, Codex preflight and `docs/harnesses.md` lines; leave out the document-standard, schema and template clauses (brainstorm uses none). The `delegate.ps1` command form as in `skills/feature/SKILL.md`.
    *   **Lens launch line**, verbatim: `delegate.ps1 -Profile review -Mode brainstorm -Persona <persona> -Repo <repo> -TaskId bs-<name>-r<k>-<code> -TaskFile <work dir>/r<k>/concept.md` (`<work dir>` written out from `<repo>`, an absolute path; `delegate.ps1` resolves it at line 880).
    *   **Follow `<egm dir>/skills/egm-brainstorm/SKILL.md`, with these differences**, one bullet each:
        *   Delegation: no subagents. Lenses are `delegate.ps1` runs as in "Lenses and runs"; the lead does the synthesizer's job.
        *   Step 1 is unchanged (open-ended questions, no structured question tool, readiness gate in plain words). The lead proposes `<name>` at the readiness gate.
        *   Step 2: implements the Technical Plan's "The concept file", "Lenses and runs" and "The brief" in full (exclude check, concept skeleton and `lenses.txt`, `-TargetFile`, the lens table and the `style` note, launch statement, run ids, waves, no free slot, failures with the `.not-run.md` format, fallbacks, cleanup, `## Lens Runs`, dropped findings). For failed runs it cites `skills/feature/SKILL.md` and `stages/design-review.md` and states only the three differences, rather than restating the failed-run handling.
        *   Brief location: `<work dir>/concepts_brief.md`; the `Name: <name>` and `Status: Draft|Approved` lines, written literally as in "The brief".
        *   Step 4: approve and set `Status: Approved`; on `main`, create `docs/briefs/` if missing, copy the brief to `docs/briefs/<name>.md` (asking first if it exists), then `git -C <repo> add -- docs/briefs/<name>.md` and `git -C <repo> commit -m "docs: brief <name>" -- docs/briefs/<name>.md` (on failure, show the error and keep the brief local); elsewhere, commit nothing and tell the user where the brief is; then the three handoff options in plain words. No RFC option.
    *   **Resume**: the Technical Plan's "Resume" in full: the largest numeric round, the completeness rule, `-Cleanup` before each relaunch, synthesis only when the round has no `## Lens Runs` rows.
    *   **Council on request**: follow `<delegate dir>/SKILL.md` "Council" with run id `bs-<name>-c<k>`, question file in `<work dir>`; only when the user asks.
    *   **Rules**: never a Claude model for a lens; no slash commands asked of the user; every `-Cleanup` passes `-Repo`; a usage-limit message stops the round and is reported; `sandbox:` errors other than no free slot are reported, not retried.

#### 6. `skills/feature/stages/design.md` (Modify)

*   **Type / Scope**: Stage text.
*   **Proposed Changes**:
    *   In "Name and create": before proposing a name, list `docs/briefs/` and `.xagent/brainstorm/`; when a brief matches the request or the user names one, propose its `Name:` as the feature name.
    *   A new section "Starting from a brief", between "Starting from an existing doc" and "Draft", implementing the Technical Plan's "Changes to `feature`" first bullet in full. After `new` has succeeded, find the brief in this order: a brief the user names; `docs/briefs/<name>.md` on the feature branch; `.xagent/brainstorm/<name>/concepts_brief.md`, only when it contains the line `Status: Approved` (otherwise tell the user to finish or approve the brainstorm first). A local copy is copied to `docs/briefs/<name>.md` (creating `docs/briefs/` if missing) and committed with `git -C <repo> add -- docs/briefs/<name>.md` and `git -C <repo> commit -m "docs: brief <name>" -- docs/briefs/<name>.md`; on failure, show the error and use the local copy uncommitted. When both exist and differ, ask which to use; for the local one, replace the committed file the same way. Tell the user in one line which brief is used and pass it to `egm-draft` as its Context File: Step 1 confirms from the brief instead of asking, Step 4 takes Alternatives Weighed from it, Step 6.1 compares the draft with it. With an adopted existing doc, the doc takes precedence and the brief is not used, in drafting or in review.
    *   Under "Draft", a new difference: end the design doc with the project mark, in place of the template's `*Drafted with EGM*` line and its provenance comment. The mark is the last line of this document: ``*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*``

#### 7. `skills/feature/SKILL.md` (Modify)

*   **Type / Scope**: Router.
*   **Proposed Changes**: Add "let's brainstorm X", "brainstorm an idea for X" to the `Must not fire` row of the entry-point table, with "(that is the `brainstorm` skill)". In the frontmatter description, after "Do not fire on 'this feature is slow', 'what features does X have?', or 'add a feature flag'", add the sentence: `Do not fire on 'let's brainstorm X' or 'brainstorm an idea for X' (that is the brainstorm skill).`

#### 8. `docs/designs/feature-skill.md` (Modify)

*   **Type / Scope**: Design doc of `feature`.
*   **Proposed Changes**: Future Improvements "Brainstorm stage" becomes "Brainstorm: built as the separate `brainstorm` skill, see `brainstorm.md`". The Non-Goals "Brainstorm stage" bullet gets the same pointer.

#### 9. `README.md` (Modify)

*   **Type / Scope**: Project docs.
*   **Proposed Changes**: The full README refresh is a separate item in `docs/HANDOFF.md`, done with the version bump after sign-off; this feature adds only its own rows. Layout table rows for `skills/brainstorm/` and `docs/briefs/` (approved concepts briefs). A short "The `brainstorm` skill" section after "The `feature` skill": what it does, that it is optional, where the brief goes. Installation step 2 lists `skills/brainstorm` with the other two and says it needs both beside it. "What we use unchanged" adds `egm-brainstorm`.

#### 10. `CHANGELOG.md` (Modify)

*   **Proposed Changes**: Under `[Unreleased]`, `### Added`: the `brainstorm` skill and `delegate.ps1 -Mode brainstorm`; `### Changed`: `feature`'s design stage drafts from a brief when one exists.

#### 11. `docs/test-plan.md` (Modify)

*   **Proposed Changes**: A section "brainstorm" with the routing check, the live-trial checklist (CUJ 1–4) and, after the trial, its results and findings.

#### 12. `docs/HANDOFF.md` (Modify)

*   **Proposed Changes**: The README-refresh item already says to backfill the project mark onto the five existing design docs (added during this design); keep it, and note there that `feature-skill.md` replaces its `*Drafted with EGM*` line and provenance comment while the others have no footer. Replace the "Next feature: a brainstorm stage" entry with the done state and the machine setup (junction). The `egm-lite` entry becomes the next item and says to brainstorm it with the new skill.

#### 13. `benchmarks/bench.py` (Modify)

*   **Type / Scope**: Python script, the `usage` report (`python benchmarks/bench.py usage`, which writes `benchmarks/REPORT.md`).
*   **Proposed Changes**:
    *   "By feature" table: a run with no `feature` whose `taskId` starts with `bs-` is grouped as `(brainstorm skill)`, not as "no feature". Brainstorm lens runs pass no `-Feature` on purpose (so `feature`'s cap of 2 does not count them), and without this they would be mixed in with direct `delegate` use.
    *   No other change to `bench.py`. Showing the agent in the model table and correcting the report's `agy` note change every historical row, so they belong to the report regeneration in the `docs/HANDOFF.md` README-refresh item.
    *   `REPORT.md` itself is regenerated with the release, not in this feature (`docs/HANDOFF.md` README-refresh item).

### Verification Plan

*   **Unit tests**: `Invoke-Pester skills/delegate/tests/DelegateLaunch.Tests.ps1` (the new tests and the existing review tests). The full `delegate` and `feature` suites still pass. Pester is the only executable gate; the skill and stage text are checked by the manual steps below. (as built) The phase tests ran on the host, not through `-SandboxRun`: `SandboxEnv` command tests fail in the sandbox ("Access to the path 'D:' is denied") and the Cursor-launch tests skip themselves in the AppContainer.
*   **Static checks**: none beyond Pester (the repo has no linter).
*   **Report check (manual)**: `python benchmarks/bench.py usage` runs without error on this machine's log; the "By feature" table has a `(brainstorm skill)` row once a brainstorm has run. The regenerated `REPORT.md` is not committed in this feature.
*   **Routing check (manual)**: in a fresh session, "let's brainstorm X" starts `brainstorm`; "design a feature for X" starts `feature`; "this brainstorm was useful" starts nothing.
*   **Live trial (manual)**: brainstorm the `egm-lite` light path end to end, with at least one `agy` lens (`design_critic`), interrupt it once mid-round and resume (CUJ 3), approve the brief, then start its design with `feature` and check that the overview is drafted from the brief without re-asking (CUJ 1). Record in `docs/test-plan.md`.

### Order and integration boundaries (for the plan stage)

1. **`delegate.ps1 -Mode`, its schema, tests and `SKILL.md` rows** (files 1–4). File 1 is the only script change; files 2–4 are its schema, tests and documentation. Done when `Invoke-Pester skills/delegate/tests/DelegateLaunch.Tests.ps1` passes, new and existing tests.
2. **`skills/brainstorm/SKILL.md`** (file 5). Depends on 1 for the command line. Done when the frontmatter has only `name` and `description` (no `disable-model-invocation`), the lens launch line is as quoted in file 5, and each difference bullet in file 5 is present; CUJs 1–4 are checked step by step at sign-off.
3. **`feature` changes** (files 6–7). Independent of 1–2; the brief format they read is fixed by this design. Done when "Starting from a brief" sits between "Starting from an existing doc" and "Draft", and `skills/feature/SKILL.md`'s description contains the brainstorm exclusion; the full `feature` suite still passes.
4. **Docs and report script** (files 8–13), after 1–3. Done when the full `delegate` and `feature` suites pass on the branch.
5. **Junction, routing check and live trial**, at sign-off.

--------------------------------------------------------------------------------

*Drafted with the `feature` skill from [cross-agent-loop](https://github.com/liarisnot/cross-agent-loop), which builds on Google's [Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model).*
