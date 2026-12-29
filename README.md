# claude-sdlc

A small AI SDLC for Claude Code, for personal projects.
Four commands and one reviewer:

| Command | What it does |
| --- | --- |
| `/sdlc:grill-me <idea>` | Interviews you one question at a time, drafts a GitHub issue with stories and acceptance criteria, and creates it once you sign off. |
| `/sdlc:fix-issue <N>` | Worktree → plan → plan review → build with tests → code review → PR → post-PR review → green checks. Resumable from `.sdlc/issue-<N>/notes.md`. Asks for plan approval only when the plan makes a decision the issue didn't. |
| `/sdlc:create-pr [N]` | Pushes and opens a PR with a conventional title and a body with testing and deploy notes. |
| `/sdlc:deploy-check [PR or sha]` | After a merge: waits for the commit's Vercel and Railway production deploys, then smoke-tests the production URLs and the health check. Read-only. |

The `sdlc:reviewer` agent reviews plans and code with [Codex](https://github.com/openai/codex) first (read-only, the diff inlined, never fetched by Codex), and reviews in-model when Codex can't run.
Only `[critical]`/`[high]` findings block; a loop stops after 3 rounds.

## Default stack

Next.js on Vercel, a backend on Railway, Postgres on Neon, all from GitHub integrations: PRs get Vercel previews, `main` deploys to production.
A repo says what it actually uses in its `CLAUDE.md`; start from [`plugins/sdlc/templates/CLAUDE.md`](plugins/sdlc/templates/CLAUDE.md).

## Install

In a project, commit [`plugins/sdlc/templates/settings.json`](plugins/sdlc/templates/settings.json) as `.claude/settings.json` (or merge it into yours), then:

```bash
claude plugin marketplace add francisbrero/claude-sdlc
claude plugin install sdlc@francisbrero --scope project
```

Needs `gh` (logged in) and, for external reviews, `codex` (logged in).
`SDLC_CODEX_MODEL` picks the Codex model, `SDLC_CODEX_TIMEOUT` its time limit in seconds (default 900).

## Flow

```
/sdlc:grill-me "idea"  →  issue #N (signed off)
/sdlc:fix-issue N      →  PR, reviewed, checks green
you merge
/sdlc:deploy-check N   →  production verified
```

It also runs under an orchestrator that starts these commands in background sessions: see [docs/harness-contract.md](docs/harness-contract.md).

## Tests

`tests/run.sh`: the scripts and manifests, no network.
