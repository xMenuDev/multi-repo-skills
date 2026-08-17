#!/usr/bin/env bash
#
# Test suite for the scripts behind the skills.
#
# Usage: tests/run-tests.sh [name-filter]
#
# Every test builds a throwaway workspace under a temp directory, runs one script in it
# and asserts on both the printed report and the resulting files. Nothing is written
# inside the repository.

set -uo pipefail

REPO=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
TMP=$(mktemp -d)
FILTER=${1-}

PASSED=0
FAILED=0
CURRENT=""
WS=""
OUT=""
RC=0

trap 'rm -rf "$TMP"' EXIT

# --- Framework -------------------------------------------------------------------------

setup() {
  CURRENT=$1
  WS=$TMP/$CURRENT
  rm -rf "$WS"
  mkdir -p "$WS"
}

run() {
  local skill=$1
  shift
  local script="$REPO/skills/$skill/scripts/$skill"
  if [ -f "$script.sh" ]; then
    (cd "$WS" && bash "$script.sh" "$@") >"$TMP/out" 2>&1
  else
    (cd "$WS" && node "$script.mjs" "$@") >"$TMP/out" 2>&1
  fi
  RC=$?
  OUT=$(cat "$TMP/out")
}

ok() { PASSED=$((PASSED + 1)); }

bad() {
  FAILED=$((FAILED + 1))
  printf '  FAIL [%s] %s\n' "$CURRENT" "$1"
}

has() {
  case "$OUT" in
  *"$1"*) ok ;;
  *) bad "report should contain: $1" ;;
  esac
}

hasnt() {
  case "$OUT" in
  *"$1"*) bad "report should not contain: $1" ;;
  *) ok ;;
  esac
}

rc_is() {
  if [ "$RC" = "$1" ]; then ok; else bad "exit code $RC, expected $1"; fi
}

# Compare a workspace file against the expected content on stdin.
file_is() {
  cat >"$TMP/expected"
  if [ ! -f "$WS/$1" ]; then
    bad "$1 does not exist"
    return
  fi
  if diff -u "$TMP/expected" "$WS/$1" >"$TMP/diff" 2>&1; then
    ok
  else
    bad "$1 differs from the expected content:"
    sed 's/^/      /' "$TMP/diff"
  fi
}

links_to() {
  local actual
  actual=$(readlink "$WS/$1" 2>/dev/null)
  if [ "$actual" = "$2" ]; then ok; else bad "$1 links to '$actual', expected '$2'"; fi
}

exists() {
  if [ -e "$WS/$1" ]; then ok; else bad "$1 should exist"; fi
}

missing() {
  if [ ! -e "$WS/$1" ]; then ok; else bad "$1 should not exist"; fi
}

is_real_dir() {
  if [ -d "$WS/$1" ] && [ ! -L "$WS/$1" ]; then ok; else bad "$1 should be a real directory"; fi
}

# --- Fixtures --------------------------------------------------------------------------

skill_fixture() { # <path> <name> [extra-line]
  mkdir -p "$WS/$1"
  {
    printf -- '---\nname: %s\ndescription: The %s skill.\n---\n\n# %s\n' "$2" "$2" "$2"
    if [ -n "${3-}" ]; then printf '\n%s\n' "$3"; fi
  } >"$WS/$1/SKILL.md"
}

mcp_json_fixture() { # <path> <servers-key> <body>
  mkdir -p "$(dirname -- "$WS/$1")"
  printf '{\n  "%s": {\n%s\n  }\n}\n' "$2" "$3" >"$WS/$1"
}

# --- Cases -----------------------------------------------------------------------------

# One file per skill, each defining test_* functions against the assertions above.
for cases in "$REPO"/tests/cases/*.sh; do
  # shellcheck source=/dev/null
  . "$cases"
done

# --- Driver ----------------------------------------------------------------------------

TESTS=$(declare -F | sed -n 's/^declare -f \(test_.*\)$/\1/p' | sort)

for name in $TESTS; do
  if [ -n "$FILTER" ]; then
    case "$name" in
    *"$FILTER"*) ;;
    *) continue ;;
    esac
  fi
  "$name"
done

printf '\n%d assertions passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
