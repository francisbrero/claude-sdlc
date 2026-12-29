---
description: Set this repo up for the sdlc plugin - settings, .gitignore, and a CLAUDE.md with its stack, commands and deploy URLs read from the code - then offer a PR.
argument-hint: (none)
---

# Onboard this repo

Make this repo ready for `/sdlc:fix-issue` and `/sdlc:deploy-check`.
Read before asking: every question must be one the code, the config and GitHub can't answer.
Ask with `AskUserQuestion`, one decision per question, your best guess first.

## 1. Mechanical setup

```bash
: harness-step '/sdlc:onboard' 'setup'
```

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/repo-setup.sh" --fix` and keep its output: it adds the plugin to `.claude/settings.json` and the `.sdlc/` and `.env` lines to `.gitignore`, and reports what's missing.
A `missing gh` line: stop and tell the user the command it names (`gh` is required).
A `warn secrets` line: tell the user first, plainly; don't remove the files yourself.

## 2. Read the stack

```bash
: harness-step '/sdlc:onboard' 'read the stack'
```

Start from the `info stack` line, then read what it points to:

- **Layout**: a single app, or `web/` + `api/` (or similar); which directory deploys where.
- **Commands**: `package.json` scripts (and the package manager, from the lockfile), `pyproject.toml`/`Makefile`, for install, lint, typecheck, test, build, run locally.
  Run the cheap ones (lint, typecheck, test) once, to know they work; note any that fail in the report, don't fix them.
- **Frontend**: Next.js or not; `vercel.json`; the Vercel project (`.vercel/project.json` if linked).
- **Backend**: framework, start command, `railway.json`/`railway.toml`/`Procfile`/`Dockerfile`; whether it has a health route, and whether that route touches the database.
- **Database**: Neon (a `neon.tech` host in `.env.example` or docs), the migration tool (`drizzle.config.*`, `prisma/schema.prisma`, `alembic.ini`) and its status command.
- **Env vars**: the names in `.env.example` and in the code (`process.env.X`, `os.environ`), and which service needs each. Never read or print a `.env` file's values.
- **Production URLs**: the latest successful production deployments' `environment_url`:
  `gh api "repos/{owner}/{repo}/deployments?per_page=30" --jq '.[] | [.id, .environment] | @tsv'`, then `gh api repos/{owner}/{repo}/deployments/<id>/statuses --jq '.[0] | [.state, .environment_url] | @tsv'`.
  A Vercel deployment URL is per deploy: prefer the project's production domain if the README, `vercel.json` or the code names one; otherwise ask.

## 3. Write CLAUDE.md

```bash
: harness-step '/sdlc:onboard' 'CLAUDE.md'
```

Follow `${CLAUDE_PLUGIN_ROOT}/templates/CLAUDE.md`: `## What this is`, `## Stack`, `## Commands` (a table), `## Deploy` (a table: service, platform, production URL, health path, deploys from; then the env var and free-tier notes), `## Conventions`.
With no `CLAUDE.md`, write it from the template with what you found.
With one, add only the missing sections and leave the rest as it is; if an existing section disagrees with the code, say so instead of rewriting it.
Fill only what you verified; ask for the rest (production URLs nothing names, a health path that doesn't exist yet).
`AGENTS.md`: if it exists and isn't a symlink to `CLAUDE.md`, ask whether to make it one, so Codex reads the same file.

## 4. Gaps

```bash
: harness-step '/sdlc:onboard' 'gaps'
```

List what the plugin works worse without, each with the fix, and offer to file the code changes as issues (`gh issue create`) for `/sdlc:fix-issue` later; don't make them now:

- no backend health route, or one that doesn't check the database;
- no tests, or a test command that fails;
- no GitHub deployments (`warn deploys`): connect the repo in Vercel and Railway;
- no CI checks on PRs (`/sdlc:fix-issue` then relies on the Vercel preview build and local runs);
- `codex` missing or logged out: reviews run in-model.

## 5. Commit

```bash
: harness-step '/sdlc:onboard' 'commit'
```

Show `git status --short` and `git diff --stat`, then ask: open a PR (recommended: `.claude/settings.json` must be committed for other machines and background sessions to load the plugin), commit on the current branch, or leave it uncommitted.
For a PR: branch `chore/sdlc-onboard` from the default branch, commit `chore: set up the sdlc plugin`, and follow `${CLAUDE_PLUGIN_ROOT}/commands/create-pr.md` (no review line: nothing was code-reviewed).

Finish with what's set up, the gaps, and the next step: `/sdlc:grill-me <idea>`.
