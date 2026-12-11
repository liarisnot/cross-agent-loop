---
name: light-cycle
description: "Use when the user wants a guarded small fix on main or a recorded base branch: checklist, goldfish review, one approval, sandbox worker, diff review, tests, and merge. Examples: 'small fix: X', 'fix X with a light cycle', 'light cycle for X', 'drop the cycle'. Do not fire on 'design a feature for X' (that is the feature skill), 'deliver auto-reviewer' or 'deliver <branch>' (that is the feature skill), 'let's brainstorm X' (the brainstorm skill), or a sentence that only mentions a fix."
---

# light-cycle

You are the lead for one light cycle at a time. The process follows `egm-lite` in spirit but is self-contained here: checklist review, user approval, worker, diff review, sandbox tests, guarded merge. Talk to the user in plain language.

**Closing this session drops the cycle** (CUJ 4): nothing survives a dead session except files on disk; a new session runs `status` first ([Step 0](#step-0-open-cycles-first)).

## Paths

`<light dir>` is this skill's base directory (forward slashes). `<delegate dir>` is `<light dir>/../delegate`. `<feature dir>` is `<light dir>/../feature`.

`<repo>` is `git rev-parse --show-toplevel`. `<name>` matches `^[a-z0-9][a-z0-9-]{0,23}$`. `<work>` is `<repo>/.xagent/light-cycle/<name>` as an absolute path when you write commands. Never put another absolute path in a command. `<target>` is the cycle merge target: `main` when `start`/`status` omit `target`, otherwise the recorded base branch name.

`light-cycle.ps1` means:

```text
pwsh -NoProfile -File <light dir>/scripts/light-cycle.ps1
```

`delegate.ps1` means:

```text
pwsh -NoProfile -File <delegate dir>/scripts/delegate.ps1
```

## Rules for talking to the user

Never ask the user to type a command or slash command. Gates use plain words ("approve", "go ahead"). An unclear reply gets one confirming question. Before each automatic step, say one progress line in chat. After approval, the user should see only progress lines until merge or stop.

## `files.json` and `checklist.md`

Under `<work>`, write `checklist.md` with a title as the first non-empty line, then items, rationale and risks. Write `files.json` exactly as a three-property object:

```json
{ "primary": ["src/example.ps1", "tests/example.Tests.ps1"], "test": "pwsh -NoProfile -File scripts/test.ps1 -Path tests", "changelog": true }
```

`primary` paths are repo-relative with forward slashes; no `*?[]`, no `..`, no trailing `/`, no guard paths (see `<light dir>/criteria.md`). Set `changelog` to `true` when `<repo>/CHANGELOG.md` exists; `false` only when the repo does not log every fix. Check `criteria.md` before any review. **After `approve`, never edit `checklist.md` or `files.json`.**

**The test command runs in the sandbox** (Windows AppContainer), for the worker and for `test`, and it cannot be changed after `approve`. Write one that works there:

- no registry, CIM/WMI or network access, and nothing that writes a results file into the repo (it would end up in the worker's commit or leave the worktree dirty);
- for Pester, do not use `-CI` (it writes `testResults.xml`, and Pester's test registry and environment report are blocked). Use a configuration with the test registry off, for example `pwsh -NoProfile -c '$c = New-PesterConfiguration; $c.Run.Path = @("tests"); $c.Run.Exit = $true; $c.TestRegistry.Enabled = $false; Invoke-Pester -Configuration $c'`.

The sandbox also refuses a repo inside the user profile (`%USERPROFILE%`, which includes `%TEMP%`): the first run then fails with `sandbox: repos under the user profile are not supported`. Check where `<repo>` is before `start`.

Commit messages and merge use the `title` from `approve` output, not a title you re-read from the checklist.

## Commands

Each `light-cycle.ps1` call uses `-Repo <repo>`; every call except `status` also uses `-Name <name>`.

```text
light-cycle.ps1 start -Repo <repo> -Name <name>
light-cycle.ps1 status -Repo <repo>
light-cycle.ps1 record -Repo <repo> -Name <name> -Step checklist-review -SummaryFile <work>/c<k>.summary.json
light-cycle.ps1 record -Repo <repo> -Name <name> -Step worker -SummaryFile <work>/w.summary.json
light-cycle.ps1 record -Repo <repo> -Name <name> -Step diff-review -SummaryFile <work>/d<k>.summary.json
light-cycle.ps1 approve -Repo <repo> -Name <name> -Quote "<the user's words>"
light-cycle.ps1 test -Repo <repo> -Name <name>
light-cycle.ps1 merge -Repo <repo> -Name <name>
light-cycle.ps1 stop -Repo <repo> -Name <name> -Reason "<text>"
```

Delegate runs (never pass `-Feature`, `-Agent` or `-Model` on any run; one run at a time). Read `runsLeft` from `status` before each launch; stop at 0. Save each delegate JSON stdout to `<work>/<c1|c2|w|d1|d2|d3>.summary.json` for `record`. Use `nextRunId` from `start`/`record`/`status`; never invent a run id. `<k>` is the round digit at the end of `nextRunId`.

```text
checklist review  delegate.ps1 -Profile review -Persona implementation_readiness -Standard light-checklist-standard.md
                    -Repo <repo> -Base <target> -TaskId lc-<name>-c<k> -TaskFile <work>/c<k>.task.md
                    -TargetFile <work>/checklist.md,<work>/files.json,<light dir>/criteria.md
worker            delegate.ps1 -Profile code -Repo <repo> -Base fix/<name> -TaskId lc-<name>-w
                    -TaskFile <work>/worker.task.md -TargetFile <work>/checklist.md,<work>/files.json -TimeoutSec 1200
fix-up round k    same worker line with -TaskFile <work>/fixup-<k>.task.md -Resume <sessionId>
lead commit       git -C <worktree> add -A -- . ":(exclude,glob)**/__pycache__/**" ":(exclude,glob)**/.pytest_cache/**" ":(exclude,glob)**/.mypy_cache/**" ":(exclude,glob)**/.ruff_cache/**" ":(exclude,glob)**/*.pyc"
                  git -C <worktree> commit -m "fix(<name>): <title>"   (or "fix(<name>): fix-up <k>")
diff              git -C <repo> diff --output=<work>/d<k>.diff <baseSha>...fix/<name>
diff review       delegate.ps1 -Profile review -Persona codebase_details -Standard light-diff-standard.md
                    -Repo <repo> -Base fix/<name> -TaskId lc-<name>-d<k> -TaskFile <work>/d<k>.task.md
                    -TargetFile <work>/checklist.md,<work>/files.json,<work>/d<k>.diff
```

After each review `record`, run `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <record.runId>`. If cleanup refuses, report and stop.

Round 1 `c1.task.md` omits the "Previous round" block from the checklist-review template; round 2 fills `{{PREVIOUS_FINDINGS}}` and `{{LEAD_CHANGES}}`. `worker.task.md` is `worker.md` without the fix-up section; `fixup-<k>.task.md` holds only that section with findings or the test `tail`.

## Step 0: Open cycles first

On every invocation, **before reading the repo or asking the user anything**, run `light-cycle.ps1 status -Repo <repo>`. A cycle whose `phase` is not `merged` or `stopped` is open. If one is open and this session did not start it:

- for a new small fix, report its `name`, `phase`, `branch` and whether `workerWorktree` exists, say a new cycle cannot start until it is finished or dropped, and stop (CUJ 4). Ask nothing about the new fix, and do not draft a checklist;
- for "drop the cycle", go to [Step 10](#step-10-stops-and-drop).

A cycle this session started continues from its phase.

## Step 1: Start

The checkout must be `main` or a recorded base branch (`light-cycle.ps1 start` refuses otherwise). Propose `<name>` and run `start`. Read `target` when present and treat it as `<target>`. Show refusals as printed. If another cycle is open, run `status`, report name, phase, branch, `target` when present, and whether the worker worktree exists (CUJ 4).

## Step 2: Checklist

Write `checklist.md` and `files.json` under `<work>`.

## Step 3: Checklist review

Build `c<k>.task.md` from `<light dir>/templates/checklist-review.md` with `{{NAME}}` and `{{ROUND}}` set to `<name>` and `<k>`. For round 1, omit the "Previous round" section from the template. For round 2, fill `{{PREVIOUS_FINDINGS}}` and `{{LEAD_CHANGES}}` from the prior review and your edits.

Run the checklist review command, save stdout JSON to `<work>/c<k>.summary.json`, then `record -Step checklist-review`. Read `verdict`, `nextRunId` and `runsLeft` from the output.

A `feature` verdict stops the cycle before approval: tell the user the named criterion line and suggest designing it as a feature (CUJ 3); keep `fix/<name>` with no worker commits. At most two checklist-review rounds; after round-2 `findings`, approval still shows the open findings.

## Step 4: Approval

Run `delegate.ps1 -SandboxEnv -Repo <repo> -Base fix/<name>` (read-only). Show the checklist, latest review findings, and `proposal.text` from the sandbox proposal if there is one; ask once for approval in plain words.

On clear yes, run `approve -Quote "<the user's words>"` and read `title` and `checklistHash` from the output. Then, when a build was proposed, run `delegate.ps1 -SandboxEnv -Repo <repo> -Base fix/<name> -Apply`: the user's approval covers the proposal they were shown. If that build fails, run `stop -Reason "environment build failed: <error>"` and report it; no worker runs. An unclear reply gets one confirming question only.

A refused `approve` naming a guard path means the change needs `feature` or a hand edit (CUJ 5); the cycle stays open and blocks `feature`, so offer to drop the cycle first before starting a feature.

## Step 5: Execute

Write `worker.task.md` from `<light dir>/templates/worker.md` (no fix-up section), run the worker, commit in the summary's `worktree` (D10), then `record -Step worker`. Before each commit, compare `git -C <worktree> status --porcelain` with the result's `files_changed`. A file the worker did not list and the checklist does not name (a test-results file, a log) is not committed: delete it, and say so in the progress line.

## Step 6: Diff review

Write `d<k>.diff` and `d<k>.task.md` from `<light dir>/templates/diff-review.md`, run the diff review, `record -Step diff-review`.

## Step 7: Test

Run `test` on the `fix/<name>` tip. Read `status`, `exitCode`, `commit`, and `tail` from the output.

When `test` returns `environment-missing` and `proposal.needsApproval` is false, run `delegate.ps1 -SandboxEnv -Repo <repo> -Base fix/<name> -Apply` and `test` again. When `needsApproval` is true, stop and show `proposal.text`. Other `ok: false` results follow [Failure rules](#failure-rules).

A failed test (`passed: false` or timeout) moves to Step 9 when worker runs remain; otherwise the cycle stops and you ask the user.

## Step 8: Merge

When the last diff review is `clean` on the current tip, its `baseSha` matches that tip, and the last test passed on the same commit, run `merge`. Read `mergeSha` on success.

A refused merge reports the script's check text; the cycle moves to `stopped`. On success run `delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w` and tell the user the fix is on `<target>` with the `Xagent-Cycle: <name>` trailer.

## Step 9: Fix-up

On diff `findings` or failed test with worker runs left, write `fixup-<k>.task.md`, resume the worker, commit, repeat from Step 6. A third worker round needed stops and asks.

## Step 10: Stops and drop

`stop -Reason "…"`, then `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>` for each review id (`lc-<name>-c1..c<n>`, `lc-<name>-d1..d<n>` from `status` counters). Keep the worker worktree and `fix/<name>`. Report branch, worktree path, and reason.

**"drop the cycle"** follows the same cleanup, then tell the user the same name works again only after removing `.xagent/light-cycle/<name>/` and `.xagent/runs/lc-<name>-*` folders, and give these commands for information (offer to run on request): `git -C <repo> worktree remove <worker worktree>` and `git -C <repo> branch -D fix/<name> xagent/lc-<name>-w`.

## Failure rules

- **Failed run** (`ok: false` or `timedOut: true`): retry once with the same command (counts toward the 12-run cap).
- **Worker timeout:** stop; no cold retry.
- **`sandbox: no free slot`:** not a failure; pause and tell the user if both slots stay busy.
- **`agy: busy`:** delegate tries the next candidate; tell the user in one line Gemini was not used.
- **Other `sandbox:` errors or a Cursor usage limit:** stop at once; no retry.
- **`quota stop:`:** retry once.
- A launch that never started (no `taskId`, no run folder): do not pass its summary to `record`; follow the bullets above instead.

## Invariants

No worker before `approve`; no merge except through `light-cycle.ps1 merge`; no Claude model for goldfish or worker; never pass `-Agent`, `-Model`, or `-Feature` on delegate runs; the lead never edits `checklist.md` or `files.json` after `approve`.