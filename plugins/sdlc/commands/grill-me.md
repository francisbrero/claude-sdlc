---
description: Turn a rough idea into a GitHub issue with stories and acceptance criteria, by interviewing you one question at a time; you sign off the draft before it is created.
argument-hint: <idea, or an issue number to sharpen>
---

# Grill me

Turn this idea into a GitHub issue that `/sdlc:fix-issue` can deliver without asking you anything else: $ARGUMENTS

```bash
: harness-step '/sdlc:grill-me' 'interview'
```

## 1. Learn before asking

Read the repo's `CLAUDE.md` (its stack, commands, conventions) and skim the code the idea touches.
Look for open issues and PRs on the same thing (`gh issue list --search`, `gh pr list --search`): if one exists, say so and ask whether to extend it instead.
If `$ARGUMENTS` is an issue number, start from its body.
Never ask what the code or the docs already answer.

## 2. Interview

Ask with `AskUserQuestion`, **one decision per question**, each with 2 to 4 concrete options and your recommendation first.
Never end a turn with a plain-text question.
Go until you can write every story's acceptance criteria as checks someone could run.
Cover, as far as they apply:

- who it is for and what they can do afterwards that they can't now;
- what's out of scope;
- which layer changes: the Vercel frontend, the Railway backend, the Neon schema (a migration?), new env vars or third-party services;
- the free-tier limits it could hit (Neon storage and compute hours, Railway credit, Vercel function duration);
- how you'll know it works in production (a URL to open, a health check, a log line).

Stop asking when the answers stop changing the issue.

## 3. Draft

Write the draft to a temp file in this shape:

```markdown
## Problem
<why, in two or three sentences>

## Stories

### Story 1: <title>
<what changes, for whom>

**Story 1:** acceptance criteria
- [ ] <a check someone can run>

### Story 2: ...

## Out of scope
- ...

## Stack notes
<frontend / backend / database changes, migrations, env vars, free-tier concerns; "none" when none>
```

Keep the scope to what the idea needs, and file it as one issue, however many stories that takes: every extra issue pays again for its own plan, reviews and PR.
Propose a split only when a part stands alone: it ships or rolls back separately (a migration that must be live first), or it is useful before the rest is done.
Then say which part and why, and make each issue a result someone can see, never a layer ("the backend half").

## 4. Sign-off (Gate B)

```bash
: harness-step '/sdlc:grill-me' 'sign-off'
```

Show the full draft, then ask with `AskUserQuestion`: approve as is, or change something (and what).
Loop until approved.
Nothing is written to GitHub before that.

## 5. Create

Mark the approved draft and create the issue from exactly those bytes:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/gate-b.sh" mark <draft> > <signed>
gh issue create --title "<title>" --body-file <signed>
"${CLAUDE_PLUGIN_ROOT}/scripts/gate-b.sh" verify-issue <number>
```

When sharpening an existing issue, `gh issue edit <number> --body-file <signed>` instead.
If `verify-issue` doesn't print `GATE_B_VERIFIED`, say so: the body changed on the way in, and `/sdlc:fix-issue` will ask for plan approval.

Finish with the issue URL and `Next: /sdlc:fix-issue <number>`.
