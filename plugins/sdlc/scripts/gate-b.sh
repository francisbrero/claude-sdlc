#!/bin/sh
# gate-b.sh: the sign-off marker on a GitHub issue body ("Gate B").
#
#   gate-b.sh sha <file>                 print the body's sha12
#   gate-b.sh mark <file>                print the body followed by its marker line
#   gate-b.sh verify <file>              exit 0 if the marker matches the body, else 1
#   gate-b.sh verify-issue <number> [owner/repo]
#                                        the same, on the body GitHub stored (3 if gh failed)
#
# /sdlc:grill-me marks the draft the user approved; /sdlc:fix-issue verifies it
# before skipping plan approval. A hand-written or later-edited issue looks the
# same, so formatting alone proves nothing.
#
# The hash is the AI harness's body_sha (lib/harness/engine.py), so the
# harness reads these markers natively: the body with CRs removed (GitHub's web
# editor saves CRLF), minus every line starting with the marker prefix,
# trailing newlines stripped, sha256, first 12 hex chars. Exactly one marker
# line: the harness compares the hash with all marker lines joined.
set -u
PREFIX='<!-- gate-b-signed-off: '

usage() { echo "usage: gate-b.sh sha|mark|verify <file> | verify-issue <number> [owner/repo]" >&2; exit 2; }

sha256() { if command -v shasum >/dev/null 2>&1; then shasum -a 256; else sha256sum; fi; }

# The signed content; $(...) strips the trailing newlines.
signed() { tr -d '\r' <"$1" | grep -v "^$PREFIX" || true; }
sha() { printf '%s' "$(signed "$1")" | sha256 | cut -c1-12; }

verify() {
  recorded=$(tr -d '\r' <"$1" | sed -n 's/^<!-- gate-b-signed-off: \([0-9a-f]*\) -->$/\1/p')
  [ -n "$recorded" ] || { echo "GATE_B_NOT_VERIFIED (no marker)"; return 1; }
  [ "$(printf '%s\n' "$recorded" | wc -l | tr -d ' ')" = 1 ] || { echo "GATE_B_NOT_VERIFIED (several markers)"; return 1; }
  actual=$(sha "$1")
  if [ "$actual" = "$recorded" ]; then echo "GATE_B_VERIFIED $actual"; return 0; fi
  echo "GATE_B_NOT_VERIFIED (body edited since sign-off: marker $recorded, body $actual)"; return 1
}

case ${1:-} in
  sha|mark|verify)
    [ $# -eq 2 ] && [ -f "$2" ] || usage ;;
  verify-issue)
    [ $# -ge 2 ] || usage ;;
  *) usage ;;
esac

case $1 in
  sha) sha "$2" ;;
  mark)
    printf '%s\n\n%s%s -->\n' "$(signed "$2")" "$PREFIX" "$(sha "$2")" ;;
  verify) verify "$2" ;;
  verify-issue)
    tmp=$(mktemp) || exit 3
    trap 'rm -f "$tmp"' EXIT
    if [ -n "${3:-}" ]; then
      gh issue view "$2" --repo "$3" --json body --jq .body >"$tmp" || exit 3
    else
      gh issue view "$2" --json body --jq .body >"$tmp" || exit 3
    fi
    verify "$tmp" ;;
esac
