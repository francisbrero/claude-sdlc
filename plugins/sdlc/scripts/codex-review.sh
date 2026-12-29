#!/bin/bash
# codex-review.sh <prompt-file> <out-file> [<changed-files>]: one read-only Codex review.
#
# Exit 0: the review is in <out-file>. Exit 75: there is no usable review (Codex
# not installed, not logged in, usage limit, timeout, an answer without a
# verdict or about other files); the reason is on stderr and the caller falls
# back to an in-model review.
#
# - The prompt goes in on stdin ('-'), so nothing else is ever appended to it.
# - Read-only sandbox, run from the caller's directory (the issue's worktree).
#   Never let Codex compute or fetch its own diff (codex exec review --base, PR
#   URLs): with several worktrees it reviews the wrong one. The caller inlines
#   the diff it materialized with git/gh.
# - Codex gets a short list of environment variables (KEEP) and nothing else, so
#   a new secret in the shell is hidden without anyone naming it here.
#   SDLC_CODEX_ENV adds names, space-separated, for a Codex setup that needs more.
# - An answer counts only with a "MATERIAL_FINDINGS: true|false" line. With
#   <changed-files> (one path per line), its "READ:" line must also name at least
#   one of them; the ones it leaves out are printed for the caller to report.
# - SDLC_CODEX_MODEL picks the model (default: Codex's own config);
#   SDLC_CODEX_TIMEOUT the limit in seconds (default 900).
set -u
{ [ $# -eq 2 ] || [ $# -eq 3 ]; } && [ -f "$1" ] && [ -f "${3:-$1}" ] ||
  { echo "usage: codex-review.sh <prompt-file> <out-file> [<changed-files>]" >&2; exit 2; }
prompt=$1 out=$2 changed=${3:-}

unusable() { echo "codex-review: $1" >&2; exit 75; }

command -v codex >/dev/null 2>&1 || unusable "codex is not installed"

KEEP='^(PATH|HOME|USER|LOGNAME|SHELL|TERM|TMPDIR|TZ|LANG|LC_[A-Z]+|XDG_[A-Z_]+|CODEX_[A-Z_]+|OPENAI_(API_KEY|BASE_URL|ORGANIZATION|PROJECT)|SSL_CERT_(FILE|DIR)|(HTTPS?|ALL|NO)_PROXY|(https?|all|no)_proxy)$'
vars=()
while IFS= read -r name; do
  if [[ $name =~ $KEEP || " ${SDLC_CODEX_ENV:-} " == *" $name "* ]]; then vars+=("$name=${!name}"); fi
done < <(compgen -e)

model=()
[ -n "${SDLC_CODEX_MODEL:-}" ] && model=(-m "$SDLC_CODEX_MODEL")

log=$(mktemp) || exit 75
trap 'rm -f "$log"' EXIT
rm -f "$out"

# perl's alarm is the timeout: stock on macOS and Ubuntu, unlike timeout(1).
env -i ${vars[@]+"${vars[@]}"} perl -e 'alarm shift; exec @ARGV or die "exec: $!\n"' "${SDLC_CODEX_TIMEOUT:-900}" \
  codex exec -s read-only --skip-git-repo-check --ephemeral -C "$PWD" ${model[@]+"${model[@]}"} -o "$out" - <"$prompt" >"$log" 2>&1
rc=$?

[ "$rc" -ne 142 ] || unusable "timed out after ${SDLC_CODEX_TIMEOUT:-900}s"
if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
  # Codex echoes the prompt into its log. Drop those lines, or a diff that talks
  # about rate limits is reported as one.
  own=$(awk 'FILENAME == ARGV[1] { sent[$0]; next } NF && !($0 in sent)' "$prompt" "$log" | tail -n 20)
  printf '%s\n' "$own" >&2
  # The last error line; a warning can follow it. Without one, the last line.
  reason=$(printf '%s\n' "$own" | grep -iE '^([^ ]+ +)?error\b' | tail -n 1)
  [ -n "$reason" ] || reason=${own##*$'\n'}
  unusable "codex exited $rc${reason:+: $reason}"
fi

# shellcheck disable=SC2016 # literal backticks: the line may be formatted
grep -qE '^[*` ]*MATERIAL_FINDINGS:[*` ]*(true|false)[*` ]*$' "$out" || unusable "the answer has no verdict"

if [ -n "$changed" ]; then
  [ -s "$changed" ] || unusable "the list of changed files is empty"
  # Look each path up between separators instead of splitting the line: a file
  # name may hold a comma.
  missed=$(awk '
    FILENAME == ARGV[1] {
      if ($0 !~ /^[*` ]*READ:/) next
      sub(/^[*` ]*READ:[* ]*/, ""); gsub(/[`\r]/, ""); sub(/[* \t]+$/, "")
      read = read ", " $0 ", "
      next
    }
    NF && !index(read, ", " $0 ", ")' "$out" "$changed")
  total=$(grep -c . "$changed")
  left=$(printf '%s' "$missed" | grep -c .)
  [ "$left" -lt "$total" ] || unusable "wrong target: the answer names none of the $total changed files as read"
  [ "$left" -eq 0 ] || printf 'codex-review: not read: %s\n' "${missed//$'\n'/, }"
fi
echo "codex-review: ok"
