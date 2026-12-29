#!/bin/bash
# install.sh: add the sdlc plugin to the git repo you are in.
#
#   curl -fsSL https://raw.githubusercontent.com/francisbrero/claude-sdlc/main/install.sh | bash
#   bash ~/src/claude-sdlc/install.sh            # from a clone
#
# 1. Declares the marketplace and installs sdlc@francisbrero at project scope
#    (both land in the repo's .claude/settings.json, so commit it).
# 2. Runs repo-setup.sh --fix: the step-marker permission, the .gitignore
#    lines, and a check of CLAUDE.md, gh, codex and deploy reporting.
# 3. Tells you to run /sdlc:onboard, which writes CLAUDE.md from the code.
#
# Safe to rerun. CLAUDE_CONFIG_DIR picks the Claude account, as for claude
# itself (the AI harness installs it once per account). SDLC_REF picks the
# branch or tag repo-setup.sh is fetched from when piped (default main).
set -u
REPO=francisbrero/claude-sdlc
die() { echo "install.sh: $*" >&2; exit 1; }

root=$(git rev-parse --show-toplevel 2>/dev/null) || die "run it inside the project's git repo"
cd "$root" || die "can't cd to $root"
command -v claude >/dev/null 2>&1 || die "claude is not installed: https://claude.com/claude-code"
command -v python3 >/dev/null 2>&1 || die "python3 is needed to edit .claude/settings.json"

echo "==> Plugin (project scope, in $root/.claude/settings.json)"
if ! claude plugin marketplace add "$REPO" --scope project; then
  claude plugin marketplace list 2>/dev/null | grep -q francisbrero || die "couldn't add the marketplace $REPO"
fi
claude plugin marketplace update francisbrero >/dev/null 2>&1 || true
if ! claude plugin install sdlc@francisbrero --scope project; then
  grep -q '"sdlc@francisbrero": *true' .claude/settings.json 2>/dev/null || die "couldn't install sdlc@francisbrero"
fi

echo "==> Repo setup"
here=$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd)
setup="$here/plugins/sdlc/scripts/repo-setup.sh"
if [ ! -f "$setup" ]; then
  tmp=$(mktemp) || die "mktemp failed"
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL "https://raw.githubusercontent.com/$REPO/${SDLC_REF:-main}/plugins/sdlc/scripts/repo-setup.sh" -o "$tmp" \
    || die "couldn't download repo-setup.sh"
  setup=$tmp
fi
bash "$setup" --fix
rc=$?
[ "$rc" -le 1 ] || exit "$rc"

echo
echo "Next: open Claude Code in $root and run /sdlc:onboard."
echo "It fills CLAUDE.md (stack, commands, deploy URLs) from the code and offers a PR with these changes."
