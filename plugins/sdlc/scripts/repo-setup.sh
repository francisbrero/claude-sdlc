#!/bin/bash
# repo-setup.sh [--check | --fix] [dir]: is this repo set up for the sdlc plugin?
#
# Prints one line per item: "ok", "fixed", "missing" (onboarding must fill
# it), "warn" (works without it, worse) or "info" (what the repo looks like),
# then the item and a detail. --fix (install.sh, /sdlc:onboard) repairs what a
# script can: the plugin entries in .claude/settings.json and the .gitignore
# lines. CLAUDE.md's sections need reading the code: /sdlc:onboard writes them.
#
# Exit 0 when nothing is missing, 1 when something is, 2 on a usage error or
# outside a git repo. SDLC_SETUP_OFFLINE=1 skips the gh and codex calls (tests).
set -u
mode=--check
case ${1:-} in --check|--fix) mode=$1; shift ;; esac
[ $# -le 1 ] || { echo "usage: repo-setup.sh [--check|--fix] [dir]" >&2; exit 2; }
root=$(git -C "${1:-.}" rev-parse --show-toplevel 2>/dev/null) || { echo "repo-setup: not inside a git repo" >&2; exit 2; }
cd "$root" || exit 2
missing=0
say() { printf '%-8s %-14s %s\n' "$1" "$2" "$3"; [ "$1" = missing ] && missing=1; return 0; }

# 1. .claude/settings.json: the marketplace, the plugin, the step-marker permission.
settings=.claude/settings.json
want=$(/usr/bin/env python3 - "$settings" "$mode" <<'PY'
import json, os, sys
path, mode = sys.argv[1], sys.argv[2]
data = {}
if os.path.exists(path):
    try:
        with open(path) as f:
            data = json.load(f)
    except ValueError:
        print("invalid"); sys.exit(0)
    if not isinstance(data, dict):
        print("invalid"); sys.exit(0)
need = []
mk = data.setdefault("extraKnownMarketplaces", {})
if "francisbrero" not in mk:
    mk["francisbrero"] = {"source": {"source": "github", "repo": "francisbrero/claude-sdlc"}}
    need.append("marketplace")
en = data.setdefault("enabledPlugins", {})
if en.get("sdlc@francisbrero") is not True:
    en["sdlc@francisbrero"] = True
    need.append("plugin")
allow = data.setdefault("permissions", {}).setdefault("allow", [])
if "Bash(: harness-step:*)" not in allow:
    allow.append("Bash(: harness-step:*)")
    need.append("step-permission")
if need and mode == "--fix":
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp, path)
    print("fixed " + " ".join(need))
else:
    print(("missing " + " ".join(need)) if need else "ok")
PY
)
case $want in
  ok) say ok settings "$settings enables sdlc@francisbrero" ;;
  invalid) say missing settings "$settings is not a JSON object: fix it by hand, then rerun" ;;
  fixed*) say fixed settings "$settings: added ${want#fixed }" ;;
  *) say missing settings "$settings lacks: ${want#missing }" ;;
esac

# 2. .gitignore: the state folder and local env files.
for line in .sdlc/ .env .env*.local; do
  probe=$line; [ "$line" = .sdlc/ ] && probe=.sdlc/x
  [ "$line" = '.env*.local' ] && probe=.env.local
  if git check-ignore -q --no-index "$probe" 2>/dev/null; then
    say ok gitignore "$line is ignored"
  elif [ "$mode" = --fix ]; then
    [ -s .gitignore ] && [ -n "$(tail -c 1 .gitignore)" ] && echo >>.gitignore
    echo "$line" >>.gitignore
    say fixed gitignore "added $line to .gitignore"
  else
    say missing gitignore "$line is not ignored"
  fi
done
tracked=$(git ls-files -- .env '.env.*' | grep -v -e '\.example$' -e '\.sample$' -e '\.template$')
[ -z "$tracked" ] || say warn secrets "tracked env files (remove them from git and rotate what they hold): $(echo "$tracked" | tr '\n' ' ')"

# 3. CLAUDE.md: what /sdlc:fix-issue and /sdlc:deploy-check read.
if [ ! -f CLAUDE.md ]; then
  say missing claude-md "no CLAUDE.md: run /sdlc:onboard"
else
  for section in Stack Commands Deploy; do
    if grep -q "^## $section" CLAUDE.md; then say ok claude-md "## $section"
    else say missing claude-md "no ## $section section: run /sdlc:onboard"; fi
  done
fi

# 4. What the stack looks like, for /sdlc:onboard.
found=""
for f in vercel.json .vercel next.config.js next.config.mjs next.config.ts railway.json railway.toml nixpacks.toml Procfile Dockerfile \
         drizzle.config.ts drizzle.config.js prisma/schema.prisma alembic.ini .env.example; do
  [ -e "$f" ] && found="$found $f"
done
for f in */package.json */pyproject.toml */vercel.json */railway.json */railway.toml */next.config.* */drizzle.config.* */prisma/schema.prisma; do
  [ -e "$f" ] && found="$found $f"
done
say info stack "${found:- nothing recognized}"

# 5. Tools and deploy reporting.
if [ "${SDLC_SETUP_OFFLINE:-}" != 1 ]; then
  if ! command -v gh >/dev/null 2>&1; then say missing gh "gh is not installed: brew install gh (or apt install gh)"
  elif ! gh auth status >/dev/null 2>&1; then say missing gh "gh is not logged in: gh auth login"
  else
    say ok gh "logged in"
    envs=$(gh api "repos/{owner}/{repo}/deployments?per_page=30" --jq '[.[].environment] | unique | join(", ")' 2>/dev/null)
    if [ -n "$envs" ]; then say ok deploys "GitHub sees deployments to: $envs"
    else say warn deploys "no GitHub deployments yet: connect the repo in Vercel and Railway (their GitHub integrations report deploys), or /sdlc:deploy-check can't see them"; fi
  fi
  if ! command -v codex >/dev/null 2>&1; then say warn codex "codex is not installed: reviews will run in-model (npm i -g @openai/codex, then codex login)"
  elif ! codex login status >/dev/null 2>&1; then say warn codex "codex is not logged in: reviews will run in-model (codex login)"
  else say ok codex "logged in"; fi
fi

exit $missing
