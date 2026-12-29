#!/bin/bash
# codex-review.sh <prompt-file> <out-file>: one read-only Codex review.
#
# Exit 0: the review is in <out-file>. Exit 75: Codex can't review now (not
# installed, not logged in, usage limit, timeout, empty answer); the reason is
# on stderr and the caller falls back to an in-model review.
#
# - The prompt goes in on stdin ('-'), so nothing else is ever appended to it.
# - Read-only sandbox, run from the caller's directory (the issue's worktree).
#   Never let Codex compute or fetch its own diff (codex exec review --base, PR
#   URLs): with several worktrees it reviews the wrong one. The caller inlines
#   the diff it materialized with git/gh.
# - Secrets are removed from Codex's environment; its own login (~/.codex) and
#   OPENAI_API_KEY stay.
# - SDLC_CODEX_MODEL picks the model (default: Codex's own config);
#   SDLC_CODEX_TIMEOUT the limit in seconds (default 900).
set -u
[ $# -eq 2 ] && [ -f "$1" ] || { echo "usage: codex-review.sh <prompt-file> <out-file>" >&2; exit 2; }
prompt=$1 out=$2

command -v codex >/dev/null 2>&1 || { echo "codex-review: codex is not installed" >&2; exit 75; }

strip=()
while IFS= read -r name; do
  case $name in
    OPENAI_API_KEY|CODEX_*) ;;
    *TOKEN*|*SECRET*|*PASSWORD*|*_KEY|*_KEY_*|DATABASE_URL*|*_DATABASE_URL|AWS_*|VERCEL_*|RAILWAY_*|NEON_*) strip+=(-u "$name") ;;
  esac
done < <(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p')

model=()
[ -n "${SDLC_CODEX_MODEL:-}" ] && model=(-m "$SDLC_CODEX_MODEL")

log=$(mktemp) || exit 75
trap 'rm -f "$log"' EXIT
rm -f "$out"

# perl's alarm is the timeout: stock on macOS and Ubuntu, unlike timeout(1).
env ${strip[@]+"${strip[@]}"} perl -e 'alarm shift; exec @ARGV or die "exec: $!\n"' "${SDLC_CODEX_TIMEOUT:-900}" \
  codex exec -s read-only --skip-git-repo-check --ephemeral -C "$PWD" ${model[@]+"${model[@]}"} -o "$out" - <"$prompt" >"$log" 2>&1
rc=$?

if [ "$rc" -eq 142 ]; then
  echo "codex-review: timed out after ${SDLC_CODEX_TIMEOUT:-900}s" >&2; exit 75
fi
if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
  reason=$(grep -iE 'limit|quota|429|401|403|unauthori|not logged|login|error' "$log" | tail -n 1)
  echo "codex-review: codex exited $rc${reason:+: $reason}" >&2
  tail -n 20 "$log" >&2
  exit 75
fi
echo "codex-review: ok"
