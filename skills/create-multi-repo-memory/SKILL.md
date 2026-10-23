---
name: create-multi-repo-memory
description: Generates a unified root-level AGENTS.md memory file for AI agents in a multi-repo workspace by merging the AGENTS.md of every first-level sub-repo.
---

# Create Multi-Repo Memory

Merge the `AGENTS.md` of every first-level sub-repo into a unified root-level `AGENTS.md`,
used as memory by AI coding agents.

## Run

`scripts/create-multi-repo-memory.mjs` does the whole job. Run it from the workspace root —
the folder containing the sub-repos — never from the skill's own directory:

```bash
node <skill-dir>/scripts/create-multi-repo-memory.mjs
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not merge the files by hand, and
do not edit the merged file afterwards: the script is the specification.

## What the script guarantees

- Sub-repos are enumerated like a shell glob would: symlinked sub-repos are followed,
  dot-directories are skipped, and the order is sorted. A subfolder that resolves to the
  workspace itself, or to a folder containing it, is skipped: the merge would read its own
  output.
- The file opens with a fixed paragraph saying that the workspace groups related
  repositories, and that each top-level section holds the instructions for the folder named
  in its heading. It then says that the file is generated: a folder's instructions are
  changed in that folder's `AGENTS.md`, never in the merged file, which is then regenerated
  with this skill.
- Each sub-repo's content goes under a `` # `{folder-name}` `` heading, below a line saying
  that everything in the block is relative to that folder, and is copied **exactly as
  written** — nothing inside a block is rewritten. Every ATX heading is shifted one level
  deeper; a `#` inside a fenced code block is a comment, not a heading, and is left alone.
- The root file is rebuilt from the sub-repos on every run: whatever it contained before is
  discarded.
- A root `AGENTS.md` that is a symlink is reported and left untouched: writing would follow
  the link and land on a file this skill was never pointed at.

## Report

The script prints one `[tag] target — detail` line per action, then a `summary:` line and a
`status:` line. Turn that into a short summary for the user: which sub-repos were merged and
which were skipped, and why. Quote every `[warning]` and `[error]` line as it is — those are
the ones that need a decision. If the script exits non-zero, report the failure instead of
working around it.
