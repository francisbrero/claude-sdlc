# CLAUDE.md

<!-- The project template for the sdlc plugin: copy it to the repo root and fill it in.
     /sdlc:fix-issue reads Commands; /sdlc:deploy-check reads Deploy. -->

## What this is

<one paragraph: what the app does and for whom>

## Stack

- **Frontend**: Next.js (TypeScript) in `web/`, deployed by Vercel's GitHub integration: every PR gets a preview, `main` goes to production.
- **Backend**: <Node/Hono, Python/FastAPI, …> in `api/`, deployed by Railway's GitHub integration from `main`.
- **Database**: Neon Postgres. Migrations with <Drizzle, Prisma, Alembic, …> in `<path>`.
  A migration must run on a non-empty database, and the running code must keep working while Railway rolls over (add first, remove in a later PR).

## Commands

| What | Command |
| --- | --- |
| Install | `<npm ci>` |
| Lint | `<npm run lint>` |
| Typecheck | `<npm run typecheck>` |
| Test | `<npm test>` |
| Build | `<npm run build>` |
| Run locally | `<npm run dev>` |
| Migration status | `<npx drizzle-kit check>` |

## Deploy

| Service | Platform | Production URL | Health path | Deploys from |
| --- | --- | --- | --- | --- |
| web | Vercel | https://<app>.vercel.app | / | `web/` |
| api | Railway | https://<api>.up.railway.app | /health | `api/` |

- `/health` answers 200 only when the service can run `SELECT 1` on Neon.
- Secrets live in the Vercel and Railway dashboards and in a local `.env` (gitignored), never in the repo.
  Only values safe in a browser go in `NEXT_PUBLIC_` variables.
- Free tiers: <the limits that matter for this app>.

## Conventions

<anything a reviewer should hold the code to that the code itself doesn't show>
