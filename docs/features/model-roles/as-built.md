# model-roles: as built

Findings from the build and sign-off that the locked design does not say. Each item names the design section it affects. They are folded into the design after the merge, marked "(as built)".

## Platform facts

- **D3, D5: agy's token store (found in sign-off, 2026-12-04).** agy keeps its token in a composite store: the Windows Credential Manager (`gemini:antigravity`) first, the file as fallback. Inside the AppContainer the Credential Manager is denied, so `-AgyLogin` writes the file. On the host it is not denied, so the first host pre-check (`agy usage`, `agy models`) loaded an older Credential Manager login instead of the login folder's token, refreshed it, and then deleted the token file as a leftover fallback copy. Redirecting `USERPROFILE` and the other home variables does not reach the Credential Manager, so "the host keyring login is never used" did not hold. Fix: every agy call (host pre-check, `-NoSandbox` debug path, sandboxed runs, the `-AgyLogin` helper) sets `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1`, which agy 1.5.x reads (checked in the installed binary). Commit 603e205.

- **D3, Q2: plan mode and file reads (found in sign-off V1, 2026-12-04).** Q2's "no longer aborts on a file read" holds only when the model uses its file tools. `gemini-4-neon-medium` tried to read the task file with a shell command; plan mode denied it and agy ended with `status: SUCCESS`, an empty `response` and `denied_actions`. Read-only agy prompts now say to read files with file tools only, and an empty answer is a failed run with `error: agy: no output (denied: <actions>)`, so the lens ladder's retry and `-From 2` apply. Commit b3c058d.
- **CUJ 4 (V3):** a Gemini lens asked to list another run's home is stopped first by agy's own headless permissions (`read_file` outside the workspace is denied), before the container's ACLs are reached.

- **Q5, V2:** a lens 61 minutes after sign-in ran on Gemini. The login folder's token file was not unchanged: the host pre-check found the one-hour access token expired, refreshed it and, with file storage forced, wrote it back to the same file (12:34:01). No token is copied back from the container; the host refresh keeps later runs signed in.

- **D6, council (added in sign-off at the user's request, 2026-12-04):** a council seat that fails twice is rerun once with `-From 2`, like a review lens, without `-Resume`; round 2 passes `-From <candidate>` from the seat's last summary with `-Resume`, so a seat that fell back before launch stays on the model holding its conversation. Skill text only (`skills/feature/SKILL.md`, `stages/build.md`, `skills/delegate/SKILL.md`).

## Accepted additions (from the drift check)

- **D2:** `-Agent` without `-Model` resolves the profile's role and skips candidates of another agent (`agent pinned`).
- **D2:** a failed Cursor `--list-models` fails open: the Cursor candidate still runs, with a `sandboxNotes` line. A failed `agy models` skips the agy candidate (`agy: models unknown (...)`).
- **D3, D5:** the manual debug path `-Agent agy -Model ... -NoSandbox` skips the offered-model check and the quota floor; it takes only the `xagent.agy` lock. Its run home is `<worktree>\.xagent\agy-home`.
- **D3, D5:** `XAGENT_AGY_RETRY_SEC` and `XAGENT_AGY_LOCK_WAIT_SEC` override the 5-second usage retry and the 30-second busy wait (used by tests).
- **D3:** `-AgyLogin` ignores a code file shorter than 20 characters, and `-AgyLogin`/`-AgyLogout` refuse a login folder that is a drive root, the user profile or a parent of it.
- **D3:** `-AgyLogin` reports `signed-in` only when agy exits 0 and the token file was written after the login started.
- **D3, D5:** the host pre-check sets `APPDATA` and `LOCALAPPDATA` to `<login>\AppData\Roaming` and `<login>\AppData\Local`, not to the login folder itself; the login container's own home is the slot home, and only the `agy acp --login` child points at the login folder.
- **D5:** a Gemini usage percent above 100 is treated as malformed.

## Accepted limits

- **D6:** `status.reviewRuns` and `schedule` show the first Cursor candidate's model, not candidate 1, so a `judge-c` row shows the Cursor fallback. The run itself resolves the role normally. A role with no Cursor candidate makes these rows fail; none exists today.
- **D6, CUJ 1:** `doctor` words a missing model as `<model>: not offered`. When the Cursor CLI itself fails (missing, not logged in, `--list-models` timeout), every role row fails with that one detail and agy candidates are not checked separately.
