#!/bin/bash
# tests/run.sh: gate-b.sh (including parity with the AI harness's body_sha),
# codex-review.sh's failure path, the manifests and the command files.
# The checks are strings eval'd later, on purpose.
# shellcheck disable=SC2016,SC2034
set -u
cd "$(dirname "$0")/.." || exit 1
S=plugins/sdlc/scripts
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT

# The harness's body_sha (lib/harness/engine.py), the reference.
ref() { /usr/bin/python3 - "$1" <<'PY'
import hashlib, sys
body = open(sys.argv[1], encoding="utf-8", newline="").read()
lines = body.replace("\r", "").split("\n")
kept = "\n".join(l for l in lines if not l.startswith("<!-- gate-b-signed-off: ")).rstrip("\n")
print(hashlib.sha256(kept.encode("utf-8")).hexdigest()[:12])
PY
}

printf '## Problem\nThing é.\n\n### Story 1: x\n**Story 1:** acceptance criteria\n- [ ] y\n\n\n' >"$t/a"
printf 'no trailing newline' >"$t/b"
printf 'crlf\r\nbody\r\n' >"$t/c"
printf 'ends with spaces  \n \n' >"$t/d"
for f in a b c d; do
  check "sha matches the harness ($f)" '[ "$($S/gate-b.sh sha "$t/$f")" = "$(ref "$t/$f")" ]'
  "$S/gate-b.sh" mark "$t/$f" >"$t/$f.signed"
  check "mark then verify ($f)" '"$S/gate-b.sh" verify "$t/$f.signed" >/dev/null'
  check "the harness accepts the signed body ($f)" '[ "$(ref "$t/$f.signed")" = "$(sed -n "s/^<!-- gate-b-signed-off: \([0-9a-f]*\) -->$/\1/p" "$t/$f.signed")" ]'
done
sed 's/$/\r/' "$t/a.signed" >"$t/crlf.signed"
check "a CRLF copy still verifies" '"$S/gate-b.sh" verify "$t/crlf.signed" >/dev/null'
sed 's/Thing/Other thing/' "$t/a.signed" >"$t/edited"
check "an edited body doesn't verify" '! "$S/gate-b.sh" verify "$t/edited" >/dev/null'
{ cat "$t/a.signed"; printf '\n- [ ] appended\n'; } >"$t/appended"
check "an appended story doesn't verify" '! "$S/gate-b.sh" verify "$t/appended" >/dev/null'
check "no marker doesn't verify" '! "$S/gate-b.sh" verify "$t/a" >/dev/null'
"$S/gate-b.sh" mark "$t/a.signed" >"$t/remarked"
check "re-marking keeps one marker" '[ "$(grep -c "^<!-- gate-b-signed-off: " "$t/remarked")" = 1 ] && "$S/gate-b.sh" verify "$t/remarked" >/dev/null'
cat "$t/a.signed" "$t/a.signed" >"$t/two"
check "two markers don't verify" '! "$S/gate-b.sh" verify "$t/two" >/dev/null'

# codex-review.sh: a fake codex that fails, one that hangs, one that answers.
mkdir "$t/bin"; echo x >"$t/prompt"
printf '#!/bin/sh\necho "ERROR: usage limit reached" >&2\nexit 1\n' >"$t/bin/codex"; chmod +x "$t/bin/codex"
PATH="$t/bin:$PATH" "$S/codex-review.sh" "$t/prompt" "$t/out" 2>"$t/err"; rc=$?
check "codex failing exits 75 with the reason" '[ $rc = 75 ] && grep -q "usage limit" "$t/err"'
printf '#!/bin/sh\nsleep 30\n' >"$t/bin/codex"
SDLC_CODEX_TIMEOUT=1 PATH="$t/bin:$PATH" "$S/codex-review.sh" "$t/prompt" "$t/out" 2>"$t/err"; rc=$?
check "codex hanging times out with 75" '[ $rc = 75 ] && grep -q "timed out" "$t/err"'
cat >"$t/bin/codex" <<'SH'
#!/bin/bash
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
{ cat; env | grep -c '^GH_TOKEN='; } >"$out"
exit 0
SH
GH_TOKEN=secret PATH="$t/bin:$PATH" "$S/codex-review.sh" "$t/prompt" "$t/out" >/dev/null 2>&1; rc=$?
check "codex answering exits 0, prompt on stdin, GH_TOKEN stripped" '[ $rc = 0 ] && [ "$(cat "$t/out")" = "x
0" ]'

# Manifests and command files.
for j in .claude-plugin/marketplace.json plugins/sdlc/.claude-plugin/plugin.json plugins/sdlc/templates/settings.json; do
  check "valid JSON: $j" '/usr/bin/python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$j"'
done
for f in plugins/sdlc/commands/*.md plugins/sdlc/agents/*.md; do
  check "frontmatter with a description: $f" '[ "$(head -1 "$f")" = "---" ] && sed -n "2,/^---$/p" "$f" | grep -q "^description: "'
done
for f in plugins/sdlc/commands/*.md; do
  check "step markers name the command: $f" '! grep "^: harness-step" "$f" | grep -v "^: harness-step .\/sdlc:$(basename "$f" .md)" | grep -q .'
done
if command -v shellcheck >/dev/null 2>&1; then
  check "shellcheck" 'shellcheck $S/*.sh tests/run.sh'
else
  echo "skip shellcheck (not installed)"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
