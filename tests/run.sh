#!/bin/bash
# tests/run.sh: gate-b.sh (including parity with the AI harness's body_sha),
# codex-review.sh with a fake codex, repo-setup.sh, the SessionStart hook, the
# manifests and the command files.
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
# This one writes $CODEX_FAKE_ANSWER, and keeps its stdin and environment.
cat >"$t/bin/codex" <<'SH'
#!/bin/bash
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
cat "$CODEX_FAKE_ANSWER" >"$out"
cat >"$out.stdin"; env >"$out.env"
SH
answer() { printf '%s\n' "$@" >"$t/answer"; }
codex_review() { CODEX_FAKE_ANSWER="$t/answer" PATH="$t/bin:$PATH" "$S/codex-review.sh" "$t/prompt" "$t/out" "$@" >"$t/log" 2>&1; }
answer 'MATERIAL_FINDINGS: false' 'FINDINGS: none'
printf 'x\n\nlast line\n' >"$t/prompt"
OPENAI_ADMIN_KEY=s GH_TOKEN=s POSTGRES_URL=s DB_PASSWD=s STRIPE=s OPENAI_API_KEY=k EXTRA_ONE=e SDLC_CODEX_ENV="EXTRA_ONE" codex_review; rc=$?
check "codex answering exits 0, prompt on stdin" '[ $rc = 0 ] && cmp -s "$t/prompt" "$t/out.stdin"'
check "codex sees no variable that isn't listed" '! grep -qE "^(GH_TOKEN|OPENAI_ADMIN_KEY|POSTGRES_URL|DB_PASSWD|STRIPE)=" "$t/out.env"'
check "codex keeps its key, HOME and SDLC_CODEX_ENV's names" 'grep -Fqx "OPENAI_API_KEY=k" "$t/out.env" && grep -Fqx "EXTRA_ONE=e" "$t/out.env" && grep -Fqx "HOME=$HOME" "$t/out.env"'
answer 'Looks good to me.'
codex_review; rc=$?
check "an answer without a verdict exits 75" '[ $rc = 75 ] && grep -q "no verdict" "$t/log"'
printf 'src/a.ts\napp/[id]/page.tsx\n' >"$t/changed"
answer 'MATERIAL_FINDINGS: false' 'READ: `src/a.ts`, app/[id]/page.tsx' 'FINDINGS: none'
codex_review "$t/changed"; rc=$?
check "a clean review that read every changed file passes" '[ $rc = 0 ] && ! grep -q "not read" "$t/log"'
answer 'MATERIAL_FINDINGS: true' 'READ: src/a.ts, app/[id]/page.tsx' 'FINDINGS:' '- [high] src/a.ts:1: x. Fix: y.'
codex_review "$t/changed"; rc=$?
check "a review with material findings passes" '[ $rc = 0 ]'
printf 'docs/Hello, world.md\n' >"$t/comma"
answer 'MATERIAL_FINDINGS: false' 'READ: a.md, `docs/Hello, world.md`' 'FINDINGS: none'
codex_review "$t/comma"; rc=$?
check "a changed file with a comma in its name is found" '[ $rc = 0 ]'
: >"$t/none"
codex_review "$t/none"; rc=$?
check "an empty list of changed files exits 75" '[ $rc = 75 ] && grep -q "is empty" "$t/log"'
answer 'MATERIAL_FINDINGS: false' 'READ: src/a.ts' 'FINDINGS: none'
codex_review "$t/changed"; rc=$?
check "changed files it didn't read are named" '[ $rc = 0 ] && grep -q "not read: app/\[id\]/page.tsx$" "$t/log"'
answer 'MATERIAL_FINDINGS: false' 'READ: other/src/a.ts' 'FINDINGS: none'
codex_review "$t/changed"; rc=$?
check "a clean review of other files exits 75" '[ $rc = 75 ] && grep -q "wrong target" "$t/log"'
answer 'MATERIAL_FINDINGS: false' 'FINDINGS: none'
codex_review "$t/changed"; rc=$?
check "a review with no READ line exits 75" '[ $rc = 75 ]'
printf '#!/bin/sh\ncat\necho "stream disconnected"\nexit 1\n' >"$t/bin/codex"
echo '+ throw new Error("429 rate limit")' >"$t/prompt"
codex_review; rc=$?
check "the failure reason never comes from the echoed prompt" '[ $rc = 75 ] && grep -q "exited 1: stream disconnected" "$t/log" && ! grep -q 429 "$t/log"'
printf '#!/bin/sh\necho "ERROR: usage limit reached"\necho "Warning: no last agent message"\nexit 1\n' >"$t/bin/codex"
codex_review; rc=$?
check "a warning after the error doesn't hide it" '[ $rc = 75 ] && grep -q "exited 1: ERROR: usage limit reached" "$t/log"'

# repo-setup.sh in a scratch repo.
r="$t/repo"; mkdir -p "$r/.claude"; git -C "$r" init -q
printf '{"permissions": {"allow": ["Bash(npm test:*)"]}, "model": "opus"}\n' >"$r/.claude/settings.json"
printf 'node_modules' >"$r/.gitignore"
setup() { SDLC_SETUP_OFFLINE=1 bash "$S/repo-setup.sh" "$@" >"$t/setup.out" 2>&1; }
setup --check "$r"; rc=$?
check "check: reports what's missing, exit 1" '[ $rc = 1 ] && grep -q "^missing  settings" "$t/setup.out" && grep -q "^missing  claude-md" "$t/setup.out"'
check "check: changes nothing" '! grep -q sdlc "$r/.claude/settings.json" && [ "$(cat "$r/.gitignore")" = node_modules ]'
setup --fix "$r"
check "fix: keeps existing settings and adds the plugin" '/usr/bin/python3 -c "
import json,sys; d=json.load(open(sys.argv[1]))
assert d[\"model\"]==\"opus\" and d[\"enabledPlugins\"][\"sdlc@francisbrero\"] is True
assert d[\"permissions\"][\"allow\"]==[\"Bash(npm test:*)\",\"Bash(: harness-step:*)\"]
assert d[\"extraKnownMarketplaces\"][\"francisbrero\"][\"source\"][\"repo\"]==\"francisbrero/claude-sdlc\"" "$r/.claude/settings.json"'
check "fix: appends the gitignore lines on new lines" '[ "$(cat "$r/.gitignore")" = "node_modules
.sdlc/
.env
.env*.local" ]'
cp "$r/.claude/settings.json" "$t/s1"; cp "$r/.gitignore" "$t/g1"
setup --fix "$r"
check "fix twice: no change" 'cmp -s "$t/s1" "$r/.claude/settings.json" && cmp -s "$t/g1" "$r/.gitignore"'
printf '# x\n\n## Stack\n\n## Commands\n\n## Deploy\n' >"$r/CLAUDE.md"
setup --check "$r"; rc=$?
check "check: a set-up repo exits 0" '[ $rc = 0 ]'
printf '.env\n' >"$r/.env"; git -C "$r" add -f .env
setup --check "$r"
check "check: warns about a tracked .env" 'grep -q "^warn     secrets" "$t/setup.out"'
printf 'not json' >"$r/.claude/settings.json"
setup --fix "$r"; rc=$?
check "fix: leaves invalid settings alone, exit 1" '[ $rc = 1 ] && [ "$(cat "$r/.claude/settings.json")" = "not json" ]'
setup --check "$t"; rc=$?
check "outside a git repo: exit 2" '[ $rc = 2 ]'

# The SessionStart hook.
H=plugins/sdlc/hooks/session-start.sh
check "hook: silent in a set-up repo" '[ -z "$(CLAUDE_PROJECT_DIR="$r" sh "$H")" ]'
rm "$r/CLAUDE.md"
check "hook: suggests /sdlc:onboard without CLAUDE.md" 'CLAUDE_PROJECT_DIR="$r" sh "$H" | grep -q "/sdlc:onboard"'
printf '## Stack\n' >"$r/CLAUDE.md"
check "hook: names the missing sections" 'CLAUDE_PROJECT_DIR="$r" sh "$H" | grep -q "## Commands, ## Deploy)"'
check "hook: silent outside a git repo" '[ -z "$(CLAUDE_PROJECT_DIR="$t" sh "$H")" ]'

# Manifests and command files.
for j in .claude-plugin/marketplace.json plugins/sdlc/.claude-plugin/plugin.json plugins/sdlc/templates/settings.json plugins/sdlc/hooks/hooks.json; do
  check "valid JSON: $j" '/usr/bin/python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$j"'
done
for f in plugins/sdlc/commands/*.md plugins/sdlc/agents/*.md; do
  check "frontmatter with a description: $f" '[ "$(head -1 "$f")" = "---" ] && sed -n "2,/^---$/p" "$f" | grep -q "^description: "'
done
for f in plugins/sdlc/commands/*.md; do
  check "step markers name the command: $f" '! grep "^: harness-step" "$f" | grep -v "^: harness-step .\/sdlc:$(basename "$f" .md)" | grep -q .'
done
if command -v shellcheck >/dev/null 2>&1; then
  check "shellcheck" 'shellcheck $S/*.sh install.sh plugins/sdlc/hooks/*.sh tests/run.sh'
else
  echo "skip shellcheck (not installed)"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
