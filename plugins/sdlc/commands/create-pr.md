---
description: Push the current branch and open a PR with a conventional title, a body that follows the repo's template, and the review record line.
argument-hint: [issue number]
---

# Create PR

```bash
: harness-step '/sdlc:create-pr' 'open the PR'
```

1. **Check the branch.**
   Refuse on the default branch (`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`).
   Commit or ask about anything uncommitted (`git status --porcelain`); never commit `.env*` files or anything holding a secret.
   If a PR already exists for the branch (`gh pr view --json url`), update its body as below instead of creating one.

2. **Find the issue**: `$ARGUMENTS`, else the `issue-<N>` in the branch name, else none.

3. **Push**: `git push -u origin HEAD`.

4. **Title**: conventional commit style, under 70 characters: `feat: …`, `fix: …`, `chore: …`, `docs: …`, `refactor: …`, `test: …`.

5. **Body**, written to a file.
   If `.github/pull_request_template.md` exists, reproduce its sections (`--body` overrides GitHub's auto-fill).
   Otherwise:

   ```markdown
   ## Summary
   <what and why, two or three sentences>

   ## Changes
   - ...

   ## Testing
   <what you ran and saw; the acceptance criteria, each checked or explained>

   ## Deploy notes
   <env vars to set in Vercel or Railway, migrations to run on Neon, order of deploys; "none" when none>

   Closes #<N>
   ```

   End the body with the review record, one line on its own, for the commit the last code review saw (`git rev-parse HEAD` when it ran):

   ```
   <!-- harness-review: head=<sha> reviewer=external -->
   ```

   or `reviewer=in-model reason=<reason>` when that review ran in-model, with no `-->` in the reason.
   Leave the line out when no code review ran.

6. **Create**: `gh pr create --title "<title>" --body-file <file>` (add `--draft` if asked).
   Print the PR URL.
