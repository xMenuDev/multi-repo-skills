#!/usr/bin/env bash
#
# Initialize a multi-repo workspace by running the scripts of the sibling skills in order:
# symlinks, memory, agent-memory-symlinks, mcp-config, skills.
#
# Usage: create-multi-repo-workspace.sh [--only <step>] [<folder-path>[=<link-name>] ...]
#
# Run from the workspace root. The sibling scripts are located next to this skill's own
# folder; MULTI_REPO_SKILLS_ROOT overrides that directory for non-standard installations.
# Every script the run needs is checked before anything is written, so a missing sibling
# stops the run instead of turning it into a partial initialization.
#
# Output: a `== step: <name>` header per step with that step's own report below it, then an
# `action-required:` section repeating every warning and error, a `summary:` line and a
# `status:` line.
# Exit code: 0 when the run completed (even with attention), 1 on a usage or preflight
# error, before anything is written, 2 when the chain stopped part-way.

set -uo pipefail

STEPS="symlinks memory agent-memory-symlinks mcp-config skills"

ran=0
skipped=0
attention=0
pending=""

usage() {
  printf 'usage: %s [--only <step>] [<folder-path>[=<link-name>] ...]\n' "$(basename -- "$0")" >&2
  printf 'steps: %s\n' "$STEPS" >&2
}

report() {
  if [ -n "${3-}" ]; then
    printf '[%s] %s — %s\n' "$1" "$2" "$3"
  else
    printf '[%s] %s\n' "$1" "$2"
  fi
}

# The sibling skill each step belongs to. Its folder and its script share that name.
skill_for() {
  case $1 in
  symlinks) printf 'create-multi-repo-symlinks\n' ;;
  memory) printf 'create-multi-repo-memory\n' ;;
  agent-memory-symlinks) printf 'create-agent-memory-symlinks\n' ;;
  mcp-config) printf 'create-multi-repo-mcp-config\n' ;;
  skills) printf 'create-multi-repo-skills\n' ;;
  *) return 1 ;;
  esac
}

# --- Arguments -------------------------------------------------------------------------

only=""
paths=()

while [ "$#" -gt 0 ]; do
  case $1 in
  --only)
    if [ "$#" -lt 2 ]; then
      printf '[error] --only needs a step name\n' >&2
      usage
      exit 1
    fi
    only=$2
    shift 2
    ;;
  --only=*)
    only=${1#--only=}
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    while [ "$#" -gt 0 ]; do
      paths+=("$1")
      shift
    done
    ;;
  -*)
    printf '[error] unknown option: %s\n' "$1" >&2
    usage
    exit 1
    ;;
  *)
    paths+=("$1")
    shift
    ;;
  esac
done

selected=$STEPS
if [ -n "$only" ]; then
  if ! skill_for "$only" >/dev/null; then
    printf '[error] unknown step: %s\n' "$only" >&2
    usage
    exit 1
  fi
  selected=$only
fi

# Only the symlinks step takes folder paths; anywhere else they would be silently ignored.
if [ "${#paths[@]}" -gt 0 ]; then
  case " $selected " in
  *" symlinks "*) ;;
  *)
    printf '[error] folder paths are only used by the symlinks step, not by %s\n' "$only" >&2
    exit 1
    ;;
  esac
fi

if [ "$only" = "symlinks" ] && [ "${#paths[@]}" -eq 0 ]; then
  printf '[error] the symlinks step needs at least one folder path\n' >&2
  usage
  exit 1
fi

# --- Preflight -------------------------------------------------------------------------

# Resolve this script's own directory, following the symlink an installer may have left.
self=$0
while [ -L "$self" ]; do
  target=$(readlink -- "$self")
  case $target in
  /*) self=$target ;;
  *) self=$(dirname -- "$self")/$target ;;
  esac
done
here=$(cd -- "$(dirname -- "$self")" && pwd -P)
root=${MULTI_REPO_SKILLS_ROOT:-$(dirname -- "$(dirname -- "$here")")}

if [ ! -d "$root" ]; then
  report error "$root" "skills root is not a directory — set MULTI_REPO_SKILLS_ROOT"
  printf 'status: blocked\n'
  exit 1
fi
root=$(cd -- "$root" && pwd -P)

# The steps the run will actually reach, and therefore the scripts it must find first.
planned=""
for step in $selected; do
  if [ "$step" = "symlinks" ] && [ "${#paths[@]}" -eq 0 ]; then continue; fi
  planned="$planned $step"
done

missing=0
needs_node=0
for step in $planned; do
  skill=$(skill_for "$step")
  if [ -f "$root/$skill/scripts/$skill.sh" ]; then
    continue
  fi
  if [ -f "$root/$skill/scripts/$skill.mjs" ]; then
    needs_node=1
    continue
  fi
  report error "$step" "no script at $root/$skill/scripts/ — install the $skill skill"
  missing=$((missing + 1))
done

if [ "$needs_node" -eq 1 ] && ! command -v node >/dev/null 2>&1; then
  report error node "not on PATH — the merge steps cannot run"
  missing=$((missing + 1))
fi

if [ "$missing" -gt 0 ]; then
  printf 'summary: preflight failed, nothing written\n'
  printf 'status: blocked\n'
  exit 1
fi

# --- Steps -----------------------------------------------------------------------------

stopped=""

# Run one sibling script, print its report under a header, and return its `status:` line.
step_status=""
step_flagged=0
run_step() {
  local step=$1
  shift
  local skill script out rc line
  skill=$(skill_for "$step")
  script=$root/$skill/scripts/$skill.sh
  printf '== step: %s\n' "$step"
  if [ -f "$script" ]; then
    out=$(bash "$script" "$@" 2>&1)
  else
    out=$(node "$root/$skill/scripts/$skill.mjs" "$@" 2>&1)
  fi
  rc=$?
  printf '%s\n' "$out"

  # Every warning and error is repeated at the end: in a long report they scroll away.
  step_flagged=0
  while IFS= read -r line; do
    case $line in
    "[warning]"* | "[error]"*)
      pending="$pending$step: $line"$'\n'
      step_flagged=1
      ;;
    esac
  done <<<"$out"

  step_status=$(printf '%s\n' "$out" | sed -n 's/^status: //p' | tail -1)
  [ -n "$step_status" ] || step_status=unknown
  return $rc
}

skip_step() {
  printf '== step: %s\n' "$1"
  report skipped "$1" "$2"
  skipped=$((skipped + 1))
}

for step in $selected; do
  if [ -n "$stopped" ]; then
    skip_step "$step" "not reached — the run stopped at $stopped"
    continue
  fi

  case $step in
  symlinks)
    if [ "${#paths[@]}" -eq 0 ]; then
      skip_step "$step" 'no folder paths given — the workspace is assumed to be assembled'
      continue
    fi
    run_step "$step" "${paths[@]}"
    ;;
  agent-memory-symlinks)
    # Without a real AGENTS.md the script would create links it reports as broken.
    if [ ! -f AGENTS.md ]; then
      skip_step "$step" 'no AGENTS.md in the workspace root — the links would be broken'
      pending="$pending$step: [warning] AGENTS.md — missing, so CLAUDE.md and GEMINI.md were not created"$'\n'
      attention=$((attention + 1))
      continue
    fi
    run_step "$step"
    ;;
  *)
    run_step "$step"
    ;;
  esac
  rc=$?
  ran=$((ran + 1))

  if [ "$rc" -ne 0 ]; then
    report error "$step" "exited $rc — see $(skill_for "$step")/SKILL.md"
    pending="$pending$step: [error] the step exited $rc"$'\n'
    attention=$((attention + 1))
    stopped=$step
    continue
  fi

  if [ "$step_status" != ok ]; then
    attention=$((attention + 1))
    # A step can report a problem with a counter alone, as `[skipped]` plus `problems=1`.
    if [ "$step_flagged" -eq 0 ]; then
      pending="$pending$step: [warning] reported status: $step_status — see $(skill_for "$step")/SKILL.md"$'\n'
    fi
    # The merge steps read the sub-repos the symlinks step was supposed to assemble, so a
    # problem there would be baked into every file they rebuild.
    if [ "$step" = symlinks ]; then
      report warning "$step" "reported $step_status — stopping before the merge steps"
      stopped=$step
    fi
  fi
done

# --- Summary ---------------------------------------------------------------------------

if [ -n "$pending" ]; then
  printf 'action-required:\n'
  printf '%s' "$pending"
fi

printf 'summary: run=%d skipped=%d attention=%d\n' "$ran" "$skipped" "$attention"

if [ -n "$stopped" ]; then
  printf 'status: stopped at %s\n' "$stopped"
  exit 2
fi
if [ "$attention" -gt 0 ]; then
  printf 'status: attention\n'
else
  printf 'status: ok\n'
fi
