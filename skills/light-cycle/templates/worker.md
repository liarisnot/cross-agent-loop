# Worker: {{NAME}}

## Goal

Carry out `.xagent/checklist.md` exactly for light cycle `{{NAME}}`.

## Scope

Touch only:

- paths listed in `.xagent/files.json` `primary`, and
- test files beside a `primary` file (same folder or its `test`, `tests`, or `fixtures` subfolder), named as test files: `test_*`, `test-*`, `*_test.<ext>`, `*.test.<ext>`, `*.spec.<ext>`, `*.Tests.ps1`, `*Test.<ext>` or `*Tests.<ext>`. Any other file must be in `primary`, or the merge refuses it.
- `CHANGELOG.md` at the repo root when `.xagent/files.json` has `"changelog": true`: add one entry for this fix under `## [Unreleased]` (the merge refuses the cycle if it did not change).

Do not edit any other path. **Do not commit** or push; the lead commits in your worktree after you finish.

## Tests

Read the test command from `.xagent/files.json` `test`. Run it from the repository root while you work. While iterating, you may run a narrower form of that command (one test file or one test name), then run the full command once before you finish.

## When finished

Write `.xagent/result.json` with keys: `status` (done|blocked|partial), `summary`, `files_changed`, `tests_run` (command and pass/fail), `open_questions`. Reply with that same JSON object as your final message.

## Fix-up round {{ROUND}}

The diff review or sandbox test reported:

{{FINDINGS}}

Address these findings within scope, re-run tests, and write `.xagent/result.json` again. **Do not commit.**