---
name: create-agent-memory-symlinks
description: Creates CLAUDE.md and GEMINI.md symlinks pointing to AGENTS.md in the project root, for agents that do not yet follow the AGENTS.md standard.
disable-model-invocation: true
---

# Create Agent Memory Symlinks

Create the `CLAUDE.md` and `GEMINI.md` symlinks pointing to `AGENTS.md`, for agents that do
not yet follow the AGENTS.md standard.

## Run

`scripts/create-agent-memory-symlinks.sh` does the whole job. Run it from the project root
— the folder that holds `AGENTS.md` — never from the skill's own directory:

```bash
bash <skill-dir>/scripts/create-agent-memory-symlinks.sh
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not do the work by hand and do
not reimplement it in the chat: the script is the specification.

## What the script guarantees

- Safe to re-run: an existing link is repointed, and a `CLAUDE.md` or `GEMINI.md` that
  exists and is not a symlink is hand-written memory, left untouched and reported.
- Each link is verified after creation, since `ln` creates broken links with exit 0.
- A missing `AGENTS.md` is reported rather than papered over.

## Report

The script prints one `[tag] target — detail` line per action, then a `summary:` line and a
`status:` line. Turn that into a short summary for the user: what was linked, what was
skipped and why. Quote every `[warning]` and `[error]` line as it is — those are the ones
that need a decision. If the script exits non-zero, report the failure instead of working
around it.
