# What the AI harness reads from this plugin

The plugin works on its own.
These are the formats the AI harness (a private orchestrator that runs these commands in background Claude Code sessions) reads.
Change one only together with the harness.

| What | Written by | Format |
| --- | --- | --- |
| Gate B sign-off | `/sdlc:grill-me` via `scripts/gate-b.sh mark` | A last line `<!-- gate-b-signed-off: <sha12> -->` on the issue body, exactly one. sha12 = the first 12 hex chars of sha256 over the body with CRs removed, every line starting with `<!-- gate-b-signed-off: ` removed, trailing newlines stripped. The `harness-approved` label counts as signed off too. |
| Step markers | every command | `: harness-step '<command> <arg>' '<step>' [--round N/M] [--waiting '<what>']`, one Bash call at the start of each step. A no-op (`:`) without the harness. |
| Review record | `/sdlc:create-pr`, `/sdlc:fix-issue` step 9 | One line in the PR body: `<!-- harness-review: head=<sha> reviewer=external -->` or `<!-- harness-review: head=<sha> reviewer=in-model reason=<reason> -->`. An in-model line for the PR's head makes the harness ask for a Codex rerun. |
| Codex rerun | the harness resumes the session | `Run /sdlc:fix-issue's post-PR code review for PR #<P> on Codex …`; handled in `fix-issue.md` step 9. |

## Using it from the harness

In the harness's `repos.conf`, set the repo's fix command: `fix=/sdlc:fix-issue`.
Onboard the repo once (`install.sh`, then `/sdlc:onboard`, and merge its PR so `.claude/settings.json` is on the default branch), then install the plugin for each harness account, from the checkout:

```bash
CLAUDE_CONFIG_DIR=<account dir> bash <(curl -fsSL https://raw.githubusercontent.com/francisbrero/claude-sdlc/main/install.sh)
```
