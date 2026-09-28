#!/usr/bin/env bash
#
# Create one symlink per given folder in the current directory, named after the target
# folder's basename, to assemble a multi-repo workspace.
#
# Usage: create-multi-repo-symlinks.sh <folder-path>[=<link-name>] [...]
#
# `=<link-name>` names the link instead of the basename, e.g. to tell apart two folders
# with the same basename. The split is on the last `=`, and only when what follows it
# contains no `/`.
#
# Run from the workspace root. Safe to re-run: an existing link is repointed, and a path
# that exists and is not a symlink is real content, left untouched and reported.
#
# Output: one `[tag] target — detail` line per action, then a `summary:` line.
# Exit code: 0 when the run completed (even with skips), 1 on a fatal error.

set -uo pipefail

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

if [ "$#" -eq 0 ]; then
  printf '[error] no folder paths given — usage: %s <folder-path>[=<link-name>] [...]\n' \
    "$(basename -- "$0")" >&2
  exit 1
fi

cwd=$(pwd -P)

folders=()
names=()
renamed=()
for arg in "$@"; do
  folder=$arg
  name=$(basename -- "$arg")
  alias=0
  case $arg in
  *=*)
    case ${arg##*=} in
    */*) ;;
    *) folder=${arg%=*} name=${arg##*=} alias=1 ;;
    esac
    ;;
  esac
  folders+=("$folder")
  names+=("$name")
  renamed+=("$alias")
done

for i in "${!folders[@]}"; do
  folder=${folders[$i]}
  name=${names[$i]}

  if [ "${renamed[$i]}" -eq 1 ] && { [ -z "$name" ] || [ "$name" = . ] || [ "$name" = .. ]; }; then
    report skipped "$folder" "invalid link name '$name' — give a plain name after ="
    skipped=$((skipped + 1))
    problems=$((problems + 1))
    continue
  fi

  # Two arguments with the same link name would collide into one link: skip both.
  collisions=0
  for other in "${names[@]}"; do
    if [ "$other" = "$name" ]; then
      collisions=$((collisions + 1))
    fi
  done
  if [ "$collisions" -gt 1 ]; then
    report skipped "$name" "link name given $collisions times — would collide into one link ($folder); rename one with <folder-path>=<link-name>"
    skipped=$((skipped + 1))
    problems=$((problems + 1))
    continue
  fi

  if [ ! -d "$folder" ]; then
    report skipped "$name" "not an existing directory: $folder"
    skipped=$((skipped + 1))
    problems=$((problems + 1))
    continue
  fi

  # A folder that resolves to the workspace root itself would become a self-link.
  resolved=$(cd -- "$folder" 2>/dev/null && pwd -P)
  if [ "$resolved" = "$cwd" ]; then
    report skipped "$name" "$folder is the current directory — would be a self-link"
    skipped=$((skipped + 1))
    problems=$((problems + 1))
    continue
  fi

  # `-e` is false on a broken symlink, so this matches real content only.
  if [ -e "$name" ] && [ ! -L "$name" ]; then
    report skipped "$name" "exists and is not a symlink — left untouched"
    skipped=$((skipped + 1))
    continue
  fi

  # -f repoints an existing link, -n keeps ln from writing inside a symlinked directory.
  if ! ln -sfn -- "$folder" "$name"; then
    report error "$name" "ln failed for $folder"
    problems=$((problems + 1))
    continue
  fi

  # ln creates broken links with exit 0, so the result has to be verified.
  if [ -d "$name" ]; then
    report linked "$name" "-> $folder"
    linked=$((linked + 1))
  else
    report warning "$name" "-> $folder (broken: does not resolve to a directory)"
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
