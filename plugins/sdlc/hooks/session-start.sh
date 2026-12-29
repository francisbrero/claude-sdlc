#!/bin/sh
# session-start.sh: SessionStart hook. Silent in a repo that is set up; in one
# whose CLAUDE.md lacks what /sdlc:fix-issue and /sdlc:deploy-check read, it
# adds one line to the session's context suggesting /sdlc:onboard. Exits 0
# on every path.
root=$(git -C "${CLAUDE_PROJECT_DIR:-.}" rev-parse --show-toplevel 2>/dev/null) || exit 0
lacking=""
if [ -f "$root/CLAUDE.md" ]; then
  for s in Stack Commands Deploy; do
    grep -q "^## $s" "$root/CLAUDE.md" || lacking="$lacking ## $s,"
  done
else
  lacking=" CLAUDE.md,"
fi
[ -n "$lacking" ] || exit 0
echo "sdlc plugin: this repo isn't onboarded (missing:${lacking%,}). Before /sdlc:fix-issue or /sdlc:deploy-check, suggest the user run /sdlc:onboard."
exit 0
