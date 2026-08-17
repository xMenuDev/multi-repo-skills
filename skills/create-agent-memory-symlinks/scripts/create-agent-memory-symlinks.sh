#!/usr/bin/env bash
#
# Create the CLAUDE.md and GEMINI.md symlinks pointing to AGENTS.md, in the current
# directory, for agents that do not yet follow the AGENTS.md standard.
#
# Run from the project root. Safe to re-run: an existing link is repointed, and a path
# that exists and is not a symlink is hand-written memory, left untouched and reported.
#
# Output: one `[tag] target — detail` line per action, then a `summary:` line.
# Exit code: 0 when the run completed (even with skips), 1 on a fatal error.

set -uo pipefail

LINKS="CLAUDE.md GEMINI.md"
TARGET="AGENTS.md"

linked=0
skipped=0
problems=0

report() {
  if [ -n "${3-}" ]; then
    printf '[%s] %s — %s\n' "$1" "$2" "$3"
  else
    printf '[%s] %s\n' "$1" "$2"
  fi
}

if [ ! -f "$TARGET" ]; then
  report warning "$TARGET" "missing in $(pwd) — the links stay broken until it exists"
  problems=$((problems + 1))
fi

for link in $LINKS; do
  # `-e` is false on a broken symlink, so this matches real files only.
  if [ -e "$link" ] && [ ! -L "$link" ]; then
    report skipped "$link" "exists and is not a symlink — left untouched"
    skipped=$((skipped + 1))
    continue
  fi

  # -f repoints an existing link, -n keeps ln from writing inside a symlinked directory.
  if ! ln -sfn "$TARGET" "$link"; then
    report error "$link" "ln failed"
    problems=$((problems + 1))
    continue
  fi

  # ln creates broken links with exit 0, so the result has to be verified.
  if [ -f "$link" ]; then
    report linked "$link" "-> $TARGET"
    linked=$((linked + 1))
  else
    report warning "$link" "-> $TARGET (broken: $TARGET does not resolve to a file)"
    linked=$((linked + 1))
    problems=$((problems + 1))
  fi
done

printf 'summary: linked=%d skipped=%d problems=%d\n' "$linked" "$skipped" "$problems"
if [ "$problems" -gt 0 ]; then
  printf 'status: attention\n'
else
  printf 'status: ok\n'
fi
