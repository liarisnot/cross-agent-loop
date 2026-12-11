# Status

Report where the feature stands. Make no changes.

When this file applies: the user asked where a feature stands ("where are we?", "status"), asked for status on a base branch ("status on auto-reviewer"), including a read-only question while plan mode is on.

## Run only status

Run only `feature.ps1 status`. That means `pwsh -NoProfile -File <skill dir>/scripts/feature.ps1 status`. `<skill dir>`, `<repo>` and `<name>` are defined in SKILL.md.

When no feature is selected yet:

```text
feature.ps1 status -Repo <repo> -Cwd <current folder>
```

When the user names a base branch for a scoped report, add `-Base <that branch>` (same call; do not check out the branch).

When a feature is selected, also pass `-Name <name>`:

```text
feature.ps1 status -Repo <repo> -Name <name> -Cwd <current folder>
```

Do not run any other command. Do not run `feature.ps1 reconcile`, `feature.ps1 schedule`, or `delegate.ps1`. Do not edit files or commit.

Read `ok`, `selected`, `features`, `warnings`, `contradictions`, `bases` (when present), `base` (when scoped to a base branch), and, when a feature is selected, `stage`, `phase`, `tasks`, `waitingOn`, `tokens`, `lastDecisions`, `nextAction`, `shippedToMain`, and `baseExists` when they are present.

## Contradictions

When `contradictions` is not empty, list each `kind` and `message` first. Contradictions change nothing. An `undelivered-base` row names a base branch whose own commits reached `main` without a delivery through `deliver`; the next step is to run `deliver` on that branch or reset `main`.

## No active feature

If `selected` is null and the user did not ask for status on a base branch, list the features in progress: each entry in `features` whose stage is not `done`, `abandoned` or `base-missing`, by name and stage. Include `base` on each row when it is not `main`. When `bases` is present (the checkout is `main`), add one line per recorded base branch: its name, counts (`briefs`, `inProgress`, `doneNotDelivered`, `unadopted`), whether it exists locally, and `next`. If the in-progress list is empty and there is nothing else to report, say there is no feature in progress and offer to design one. Stop.

## Base-scoped report

When `base` is present, report `base.name`, how far it is behind and ahead of `main` (`behind`, `ahead`), whether every feature on it is finished (`allFinished`), and the `pre-push` hook state (`hook`: installed, absent, foreign, or hooksPath). For each row in `base.rows`:

| kind | report |
|---|---|
| `feature` | name, `stage`, `shippedToMain`, `next` |
| `brief` | name; next is always to design it as a feature |
| `unadopted` | the doc path (`name`); next is to adopt it (design as a feature, or brainstorm it) |

## Report

Print the status as a short report:

- the stage (`stage`) and the phase (`phase.current` of `phase.total`). When `phase` is null, say there is no phase yet.
- tasks by status (each `tasks` entry: `id` and `status`; include `rounds`, `councils` and `failures` when they are not zero)
- what the flow is waiting on (`waitingOn`: a `gate`, a `stop`, the `running` ids, or nothing)
- the token use so far, including cache reads (`tokens.input`, `tokens.output`, `tokens.reasoning`, `tokens.cacheRead`, `tokens.total`). If `tokens` is null, say the usage log could not be read and include `warnings`. Do not invent a number.
- the last 3 decisions (`lastDecisions`)
- the action "continue" would take (`nextAction`)

When the effective stage is `base-missing`, say the recorded base branch was not found locally and give `nextAction` (restore it to deliver, or abandon).

When `warnings` or `nextAction` says the feature is done: for a `main` feature, say it is done and merged into `main`. For a base feature, use the vocabulary from `nextAction` — done on the base branch, shipped to `main` only when `shippedToMain` is true.
