---
name: create-multi-repo-workspace
description: "Initializes a multi-repo workspace in one run, by executing in order the scripts of the other multi-repo skills: sub-repo symlinks, merged memory, memory symlinks, MCP config and skills."
disable-model-invocation: true
---

# Create Multi-Repo Workspace

Initialize a multi-repo workspace in one run: assemble the sub-repo symlinks, then merge
memory, MCP configuration and skills into the workspace root.

## Run

`scripts/create-multi-repo-workspace.sh` does the whole job, by running the script of each
sibling skill in order. Pass the folder paths to assemble, relative or absolute, exactly as
the user gave them, including any `=<link-name>` suffix that names a link other than the
folder's basename (see `create-multi-repo-symlinks`). Ask the user for the paths; without them the first step is skipped and
the workspace is taken to be already assembled. Run it from the workspace root, never from
the skill's own directory:

```bash
bash <skill-dir>/scripts/create-multi-repo-workspace.sh ../my-backend ../my-frontend
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not do the work by hand, do not
run the sibling scripts yourself, and do not reimplement any of it in the chat: the script
is the specification.

## Steps

| Step | Sibling skill | Runs |
|---|---|---|
| `symlinks` | `create-multi-repo-symlinks` | only when folder paths are given |
| `memory` | `create-multi-repo-memory` | always |
| `agent-memory-symlinks` | `create-agent-memory-symlinks` | only when the workspace root holds a real `AGENTS.md` |
| `mcp-config` | `create-multi-repo-mcp-config` | always |
| `skills` | `create-multi-repo-skills` | always |

Re-run one step alone with `--only <step>`, using the names in the first column:

```bash
bash <skill-dir>/scripts/create-multi-repo-workspace.sh --only mcp-config
```

## What the script guarantees

- Every script the run needs is checked before anything is written. A sibling skill that is
  not installed, or a missing `node`, ends the run with `status: blocked` and exit 1, with
  nothing written — a partial initialization is never passed off as a complete one. Siblings
  are looked up next to this skill's own folder; `MULTI_REPO_SKILLS_ROOT` overrides that
  directory for non-standard installations.
- What each step does to the workspace is unchanged, and is described in that sibling's own
  `SKILL.md`, not repeated here.
- The chain stops when a step exits non-zero, and when the `symlinks` step reports anything
  other than `status: ok` — the merge steps rebuild their files from the sub-repos that step
  assembles. The steps not reached are reported as skipped. Attention in any other step does
  not stop the run.
- `agent-memory-symlinks` is skipped when the workspace root has no real `AGENTS.md`, which
  is otherwise the one case where that script creates links it reports as broken.
- Every `[warning]` and `[error]` from every step is repeated under `action-required:`, each
  line prefixed with the step it came from.
- Exit codes: 0 when the run completed — read the `status:` line to tell `ok` from
  `attention` — 1 on a usage or preflight error, before anything is written, and 2 when the
  chain stopped part-way. A stopped run leaves the steps that already ran applied; re-running
  is safe.

## Every step keeps its own instructions

Each step has its own `SKILL.md` in `<skill-dir>/../<sibling-skill>/`, and the report names
it. **Read that file** — reading it is not invoking the skill — and follow it whenever its
step reports a `[warning]` or an `[error]`.

## After the run

1. Quote every line under `action-required:` as it is. Those are the ones that need a
   decision.
2. On a permission failure — `EACCES`, `EPERM`, `EROFS` — re-run **that step alone** with
   `--only <step>`, following the permission recovery in its own `SKILL.md`. Never create or
   edit the generated files by hand as a workaround.
3. Whenever the `mcp-config` step ran, including on a clean run, follow the *Report* section
   of `../create-multi-repo-mcp-config/SKILL.md`: list, per MCP server written, the sub-repo
   it came from and the command it runs. The user is being asked to trust those commands.
   Follow its *Environment variables* section too.
4. On `status: stopped at <step>`, report what stopped it and what was left unapplied. Do not
   work around it by running the remaining steps another way.

## Report

The script prints a `== step: <name>` header per step with that step's own report below it,
then `action-required:`, a `summary:` line and a `status:` line. Turn that into a short
summary for the user: which steps ran, which were skipped and why, and what needs attention.
If the script exits non-zero, report the failure instead of working around it.
