# AGENTS.md

A small Claude Code plugin that takes a personal project from idea to verified deploy.
`README.md` describes the commands; this file is what to know before changing them.

## Layout

- `plugins/sdlc/`: the plugin. `commands/` and `agents/` are prompts, `scripts/` and `hooks/` are shell.
- `plugins/sdlc/templates/`: starter files for the projects that install the plugin. They don't describe this repo.
- `install.sh`: run by users through `curl | bash`, straight from `main`.

## Check

Run `tests/run.sh` before every commit, with `shellcheck` installed (it is skipped when missing).
It needs no network and no Codex login.
There is no CI, so nothing else catches a miss.
After changing a script, run it on Linux too, in an Ubuntu container with `git`, `python3`, `perl` and `shellcheck`.

## Rules

- **Keep it small.** It is for one developer per project. Prefer changing a command to adding one.
- **Public and MIT.** Never copy text or code from a proprietary repo, and never put private names, URLs or figures here.
- **Portable shell.** Scripts run on macOS's bash 3.2 and on Linux, with stock tools only (no `timeout`, no GNU-only flags). Files with a `#!/bin/sh` line stay plain `sh`.
- **The harness reads some of our output.** The sign-off marker, step markers and review line are listed in `docs/harness-contract.md`. Change one only together with the harness.
- **Codex gets its input from us.** Never let it fetch or compute a diff. Add a variable to `KEEP` in `codex-review.sh` only when Codex can't work without it.
- **Fail loudly.** A review, check or deploy that didn't run is reported as such, never as passed.
- **Tests must be able to fail.** Break the behavior a new test covers and see it fail before you commit it.
- **Versions.** When the plugin's behavior changes, bump `version` in `plugins/sdlc/.claude-plugin/plugin.json`, or installed copies don't update. Update `README.md` in the same PR.

## Writing

Plain words, one sentence per line in the prompts and docs.
Say what to do and, when it isn't obvious, why.
