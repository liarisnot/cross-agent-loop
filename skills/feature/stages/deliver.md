# Deliver

Test a recorded base branch and merge it into `main` with a delivery trailer. Make no push.

When this file applies: the user asked to deliver a base branch (for example "deliver auto-reviewer") and the router sent you here. Features still in progress on `<b>` do not block a delivery; they are listed in the report.

`feature.ps1 <subcommand>` means `pwsh -NoProfile -File <skill dir>/scripts/feature.ps1 <subcommand>`, and `delegate.ps1` means `pwsh -NoProfile -File <delegate dir>/scripts/delegate.ps1`. `<skill dir>`, `<delegate dir>` and `<repo>` are defined in SKILL.md. `<b>` is the base branch the user named.

## 1. Checkout on `main`

`deliver` itself never switches branches. If the checkout is `<b>` and the tree is clean, run `git -C <repo> switch main`. If the checkout is `<b>` and the tree is dirty, tell the user to commit or stash first and stop. If the checkout is already `main`, continue when the tree is clean; otherwise ask the user to clean it up first.

## 2. Run deliver

Run without `-OnHost`:

```text
feature.ps1 deliver -Repo <repo> -Base <b>
```

On failure (`ok: false`), show `error` and stop unless this file says to retry or recover.

When `delivered` is false and `status` is set, read `tail` when it is present.

## 3. environment-missing

When `status` is `environment-missing`, read `proposal`. When `proposal.needsApproval` is true, show `proposal.text` and ask once. Then run:

```text
delegate.ps1 -SandboxEnv -Repo <repo> -Base <b> -Apply
```

Report the result in one line, then run `feature.ps1 deliver -Repo <repo> -Base <b>` again (still without `-OnHost` first).

## 4. Sandbox limits and host run

When `status` is `failed`, `timeout`, `slot-busy` or `sandbox-error`, judge from `tail`. When the failing lines look like a sandbox limit (an access-denied error on a path outside the worktree, a tool the sandbox cannot reach), ask the user, quoting those lines from `tail`, whether to run the delivery test on the host. On a clear yes, run:

```text
feature.ps1 deliver -Repo <repo> -Base <b> -OnHost -Quote "<the user's words>"
```

Each host run needs its own approval. Never reuse an earlier yes.

## 5. Moved refs during the test

When `error` says `main` or `<b>` moved during the test, that is not a bug: something landed on `main` or `<b>` while the suite ran (for example a brief committed onto `<b>`). Tell the user in plain words and run `feature.ps1 deliver -Repo <repo> -Base <b>` again.

## 6. Report

When `delivered` is true, read `merge`, `sha`, `command`, `where`, `quote`, `inProgress`, `unadopted` and `hook`. Report in plain words:

- the merge commit on `main` and the tested tip SHA on `<b>`;
- whether the suite ran in the sandbox or on the host (`where`; include `quote` when the host was used);
- any feature names still mid-build on `<b>` (`inProgress`);
- any unadopted design or brief paths the delivery carried into `main` (`unadopted`);
- the `pre-push` hook state (`hook`: installed, absent, foreign, or hooksPath).

Never push. `deliver` does not push, and this stage does not either.
