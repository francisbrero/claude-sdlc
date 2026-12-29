# claude-sdlc

A small AI SDLC for Claude Code, for personal projects.
Five commands and one reviewer:

| Command | What it does |
| --- | --- |
| `/sdlc:onboard` | Sets a repo up: the plugin settings, `.gitignore`, and a `CLAUDE.md` with the stack, commands and deploy URLs read from the code. Lists the gaps (no health route, no tests, deploys not reported to GitHub) and offers a PR. |
| `/sdlc:grill-me <idea>` | Interviews you one question at a time, drafts a GitHub issue with stories and acceptance criteria, and creates it once you sign off. |
| `/sdlc:fix-issue <N>` | Worktree → plan → plan review → build with tests that are shown to fail → simplify → code review → PR → post-PR review → green checks. Resumable from `.sdlc/issue-<N>/notes.md`. Asks for plan approval only when the plan makes a decision the issue didn't. |
| `/sdlc:create-pr [N]` | Pushes and opens a PR with a conventional title and a body with testing and deploy notes. |
| `/sdlc:deploy-check [PR or sha]` | After a merge: waits for the commit's Vercel and Railway production deploys, then smoke-tests the production URLs and the health check. Read-only. |

The `sdlc:reviewer` agent reviews plans and code with [Codex](https://github.com/openai/codex) first (read-only, the diff inlined, never fetched by Codex), and reviews in-model when Codex can't run.
A Codex answer counts only when it gives a verdict and names changed files it read.
Later rounds check the fixes and the changes since the last one, and reopen code already reviewed only for serious problems.
Only `[critical]`/`[high]` findings block; a loop stops after 3 rounds.

## Default stack

Next.js on Vercel, a backend on Railway, Postgres on Neon, all from GitHub integrations: PRs get Vercel previews, `main` deploys to production.
A repo says what it actually uses in its `CLAUDE.md`; start from [`plugins/sdlc/templates/CLAUDE.md`](plugins/sdlc/templates/CLAUDE.md).

## Add it to a repo

From the project's root:

```bash
curl -fsSL https://raw.githubusercontent.com/francisbrero/claude-sdlc/main/install.sh | bash
```

then open Claude Code there and run `/sdlc:onboard`.

[`install.sh`](install.sh) installs the plugin at project scope (so it lands in the repo's `.claude/settings.json`, which you commit), adds the step-marker permission and the `.sdlc/` and `.env` lines to `.gitignore`, and checks `CLAUDE.md`, `gh`, `codex` and whether Vercel and Railway report deploys to GitHub.
It is safe to rerun; from a clone, `bash ~/src/claude-sdlc/install.sh` does the same.
`/sdlc:onboard` does the part a script can't: it reads the code and writes `CLAUDE.md`'s Stack, Commands and Deploy sections, asks only what it couldn't find, and offers a PR.

A Claude Code plugin can't run anything when it is installed, so the plugin's SessionStart hook does the next best thing: in a repo whose `CLAUDE.md` lacks those sections, it tells Claude to suggest `/sdlc:onboard`; once they're there it says nothing.
`plugins/sdlc/scripts/repo-setup.sh --check` shows the same checklist at any time.

By hand instead: merge [`plugins/sdlc/templates/settings.json`](plugins/sdlc/templates/settings.json) into `.claude/settings.json`, then `claude plugin marketplace add francisbrero/claude-sdlc` and `claude plugin install sdlc@francisbrero --scope project`.

Needs `claude`, `git`, `python3` and `gh` (logged in); `codex` (logged in) for external reviews, else they run in-model.
`SDLC_CODEX_MODEL` picks the Codex model, `SDLC_CODEX_TIMEOUT` its time limit in seconds (default 900).
Codex sees only a short list of environment variables (`KEEP` in `codex-review.sh`); `SDLC_CODEX_ENV="NAME OTHER"` lets more through.

## Flow

```
install.sh + /sdlc:onboard  →  repo ready (once)
/sdlc:grill-me "idea"  →  issue #N (signed off)
/sdlc:fix-issue N      →  PR, reviewed, checks green
you merge
/sdlc:deploy-check N   →  production verified
```

It also runs under an orchestrator that starts these commands in background sessions: see [docs/harness-contract.md](docs/harness-contract.md).

## Tests

`tests/run.sh`: the scripts, the hook and the manifests, no network.
