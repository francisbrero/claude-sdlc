---
description: Take a GitHub issue to a reviewed PR with green checks in one session: plan, plan review, build, code review, PR, post-PR review, CI. Resumable.
argument-hint: <issue number>
---

# Fix issue #$ARGUMENTS

Take GitHub issue #$ARGUMENTS to an open PR with green checks, in this session.

Rules for the whole run:

- Every question to the user goes through `AskUserQuestion`: one decision per question, 2 to 4 options, your recommendation first.
  Never end a turn with a plain-text question.
- At the start of each step, run its marker as its own Bash call (`: harness-step ...`, shown under each step).
  It is a no-op; the AI harness reads it to show where the session is.
- The repo's `CLAUDE.md` says how to build, test and deploy.
  When it doesn't, use `package.json` scripts (`lint`, `typecheck`, `test`, `build`) or the language's usual tools, and say what you chose.
- Keep the state in `.sdlc/issue-$ARGUMENTS/`: `plan.md` and `notes.md` (decisions, review rounds, what's done, what's next).
  Update `notes.md` at the end of every step: it is how a resumed or compacted session knows where it is.

## 1. Worktree and resume

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'worktree'
```

Work in the issue's own worktree, never in the checkout the session started in: several sessions can start from the same checkout.
If `git rev-parse --show-toplevel` already ends in `.claude/worktrees/issue-$ARGUMENTS-<slug>`, stay.
Otherwise `git fetch origin`, then use Claude Code's `EnterWorktree` tool to create or enter `.claude/worktrees/issue-$ARGUMENTS-<slug>` on branch `<type>/issue-$ARGUMENTS-<slug>` (`feat`, `fix`, `chore`) from the fresh remote default branch.
It moves the session, so the reviewer runs there too.

Make sure `.sdlc/` is ignored: add it to `$(git rev-parse --git-path info/exclude)` if it isn't there.

If `.sdlc/issue-$ARGUMENTS/notes.md` exists, this is a resumed run: read it and `plan.md`, compare with `git log origin/HEAD..HEAD` and `gh pr view --json url,headRefOid`, and continue from the first step not done.
Don't redo finished work.

## 2. Read the issue

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'read the issue'
```

`gh issue view $ARGUMENTS --json title,body,labels,comments`.
Check the sign-off: `"${CLAUDE_PLUGIN_ROOT}/scripts/gate-b.sh" verify-issue $ARGUMENTS`.
The issue is **signed off** when it prints `GATE_B_VERIFIED` or the issue has the `harness-approved` label.
Record which in `notes.md`.

If the acceptance criteria are missing or ambiguous, ask now (one question per gap), and record the answers in `notes.md`.
An issue with no testable criteria at all: suggest `/sdlc:grill-me $ARGUMENTS` and stop.

## 3. Plan

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'plan'
```

Read the code the issue touches, then write `plan.md`:

- the goal, and each acceptance criterion mapped to the change and the test that proves it;
- the files to change, in order;
- the tests to add (unit where the logic is, one end-to-end check per story where the repo has them), each with the breakage it would catch;
  look for an existing test that already catches it first, and name that one instead of adding another;
- **stack impact**: Neon schema changes and their migration (it must run on a non-empty database, and the old code must keep working while Railway rolls over), new env vars (which service: Vercel, Railway, both; server-only values never in `NEXT_PUBLIC_`), deploy order (backend before frontend when the frontend needs the new API);
- risks, and any decision the issue didn't settle.

## 4. Plan review

At the start of each round N (at most 3):

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'plan review' --round N/3
```

Spawn the `sdlc:reviewer` agent with `MODE: plan`, `PLAN: <absolute path to plan.md>`, `ISSUE: $ARGUMENTS`, and from round 2 `PREVIOUS: <absolute path to notes.md>`.
Fix every `[critical]`/`[high]` finding in the plan; fix, accept or defer each `[major]`/`[minor]` with a one-line reason.
Record each round in `notes.md`: every finding, and `fixed`, `accepted`, `declined` or `deferred` with the reason.
Stop at `MATERIAL_FINDINGS: false` or after round 3.
When two rounds find variants of the same problem, stop patching and ask the user about the underlying design.

## 5. Approval

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'plan approval'
```

Go on without asking when the issue is signed off (step 2) and the plan makes no product or architecture decision the issue didn't settle.
Otherwise show the plan's summary and the open decisions and ask for approval with `AskUserQuestion`.
Also ask when material findings remain after round 3.

## 6. Build

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'build'
```

Implement the plan step by step, with its tests.
Commit in small, conventional commits (`feat: …`, `fix: …`) as you go; never commit `.env*` or secrets.
Run the repo's lint, typecheck, tests and build until they pass.

**Prove each new test can fail.**
Commit, break the behavior the test covers (for a bug fix, take the fix out), and run that test: it must fail on the assertion you meant.
Undo the break, check `git diff` is empty, and record `<test>: fails when <the break>` in `notes.md`.
Rewrite a test that stays green, or delete it.
Delete one that repeats an existing test: the same inputs and assertions, not just a test that fails on the same break.
When a break isn't practical, record why.

Check every acceptance criterion and note in `notes.md` how you checked it.
If the plan turns out wrong, update `plan.md` and say why in `notes.md`; ask the user only when the change is a new product decision.

**Then simplify**, before anyone reviews it:

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'simplify'
```

Run the `simplify` skill on the branch's diff; without it, reread the diff yourself for code the repo already has, dead code and needless layers.
Behavior and the acceptance criteria stay the same.
The skill ends with a report that looks like the end of the job, and it isn't: in the same turn, rerun the checks, commit, update `notes.md` and go on to step 7.

## 7. Code review

At the start of each round N (at most 3):

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'code review' --round N/3
```

Spawn `sdlc:reviewer` with `MODE: code`, `BASE: origin/<default branch>`, `ISSUE: $ARGUMENTS`.
Record `git rev-parse HEAD` and the `REVIEWER:` line of each round in `notes.md`.
Triage and record as in step 4; after fixes, rerun the checks and commit, so the next round sees them.
A test added for a finding must be shown to fail too (step 6).

From round 2, add `PREVIOUS: <absolute path to notes.md>`, and `SINCE: <sha>` with the head of the last `external` round.
Leave `SINCE` out when no round was external yet: Codex hasn't read the code, so it reviews all of it.

Stop at `MATERIAL_FINDINGS: false` or after round 3; tell the user about any material finding left.

## 8. Open the PR

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'open the PR'
```

Follow `${CLAUDE_PLUGIN_ROOT}/commands/create-pr.md` with issue $ARGUMENTS.
Its review line records the last code review round: its head, and `external` or `in-model reason=<reason>`.

## 9. Post-PR review

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'post-PR review'
```

**Skip it** when the PR head is the commit the last code review saw, and that review was `external` and clean: record `post-PR review: skipped, head <sha> already reviewed` in `notes.md`.
Otherwise spawn `sdlc:reviewer` with `MODE: code` and `PR: <number>`, triage and fix as in step 7 (at most 3 rounds, with `PREVIOUS` and `SINCE` as there, from the first one), push, and after each round rewrite the PR body's `<!-- harness-review: ... -->` line for the head it reviewed (`gh pr view --json body`, replace the line, `gh pr edit --body-file`).

**A Codex rerun.**
When this session is resumed with "Run /sdlc:fix-issue's post-PR code review for PR #<P> on Codex …" (the AI harness does this after an in-model review, once Codex has room), skip the other steps: spawn `sdlc:reviewer` with `MODE: code`, `PR: <P>` and `EXTERNAL_ONLY: true` (no `SINCE`: this is a full review).
On `REVIEWER: unavailable`, stop without editing anything.
Otherwise set the review line to `reviewer=external` for the head reviewed, fix the findings as in any round, and go on to step 10.

## 10. Checks

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'CI checks' --waiting 'checks on PR #<P>'
```

`gh pr checks <P> --watch`.
With no checks configured, say so: never report checks as passed when none ran.
A red check (tests, the Vercel preview build, a Railway PR environment): read its log, fix, push, and watch again.
When the PR has a Vercel preview, open its URL (the `Preview` deployment in `gh api repos/{owner}/{repo}/deployments?ref=<branch>`, then its latest status's `environment_url`) and check the changed pages load: `curl -fsS -o /dev/null -w '%{http_code}' <url>`.
A preview behind Vercel's deployment protection answers 401: say so and skip it.

## 11. Hand off

```bash
: harness-step '/sdlc:fix-issue $ARGUMENTS' 'hand off'
```

Update `notes.md`, then report in a few lines: the PR URL, each review's `REVIEWER:` (say plainly if every round ran in-model: there was no second reviewer), findings accepted or deferred, the checks, and the deploy notes (env vars, migrations).
Don't merge.
Next for the user: review and merge, then `/sdlc:deploy-check <PR number>`.
