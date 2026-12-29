---
description: After a merge, check that the Vercel and Railway deploys of that commit succeeded and that production answers. Read-only.
argument-hint: [PR number | commit sha]
---

# Deploy check

Check that commit's production deploys and smoke-test production.
This command changes nothing: no redeploy, no rollback, no migration.

```bash
: harness-step '/sdlc:deploy-check' 'deploys'
```

## 1. The commit

`$ARGUMENTS`: a PR number (its `mergeCommit.oid` from `gh pr view <N> --json mergeCommit,state`; not merged yet: say so and stop), a sha, or nothing (the default branch's head: `git fetch origin && git rev-parse origin/HEAD`).

## 2. What should deploy

Read the repo's `CLAUDE.md` → `## Deploy`: the services, their production URLs and the backend's health path.
Without that section, assume a Vercel frontend and a Railway backend, find what you can from the deployments below, and suggest adding the section (the template is `${CLAUDE_PLUGIN_ROOT}/templates/CLAUDE.md`).
Skip a service the commit can't have changed only if `CLAUDE.md` says it deploys from a path the commit didn't touch.

## 3. The deploys

Vercel and Railway both report their deploys to GitHub as deployments on the commit.
Poll them in one Bash call, every 30 seconds for up to 10 minutes, until each is `success` or `failure`/`error`:

```bash
gh api "repos/{owner}/{repo}/deployments?sha=<sha>" --jq '.[] | [.id, .environment] | @tsv'
gh api "repos/{owner}/{repo}/deployments/<id>/statuses" --jq '.[0] | [.state, .environment_url, .log_url // .target_url] | @tsv'
```

Production is the environment named `Production` (Vercel) or ending in `production` (Railway).
No deployment for a service after 10 minutes: its GitHub integration isn't reporting, or the deploy never started.
Then, only if the CLI is installed and logged in, look with it (`vercel ls --prod`, `railway status`); otherwise report it as unknown, never as fine.

## 4. Smoke test

```bash
: harness-step '/sdlc:deploy-check' 'smoke test'
```

For each production URL: `curl -sS -o /dev/null -w '%{http_code} %{time_total}s' --max-time 30 <url>`, retried 3 times 10 seconds apart (a Railway service can be slow to come up).
The backend's health path should answer 200 and, if it checks the database as the template suggests, prove the Neon connection.
If the merged PR named pages or endpoints in its testing notes, request those too.
If the PR had a migration and `CLAUDE.md` names a status command for it, run it and report what it says.

## 5. Report

One line per service: deploy state, URL, HTTP code and time, the log link.
On a failure, read the deploy log or the failing response, say what broke and why if you can tell, and offer:
- the rollback (Vercel: promote the previous production deployment, `vercel rollback`; Railway: redeploy the previous deployment from its dashboard), which the user runs or tells you to run;
- a fix: an issue for `/sdlc:fix-issue`, or `/sdlc:grill-me` if the cause needs a decision.
