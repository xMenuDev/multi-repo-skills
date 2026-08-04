---
name: create-agent-memory-symlinks
description: Creates CLAUDE.md and GEMINI.md symlinks pointing to AGENTS.md in the project root, for agents that do not yet follow the AGENTS.md standard.
disable-model-invocation: true
---

# Create Agent Memory Symlinks

Create the following symlinks pointing to `AGENTS.md` in the root of the project:

- `CLAUDE.md`
- `GEMINI.md`

For each, skip and report it if it exists and is not a symlink
(`[ -e <filename> ] && [ ! -L <filename> ]`) — it is hand-written memory that `-f` would
delete. Otherwise:

```
ln -sfn AGENTS.md <filename>
```

Execute all commands in a single terminal run, but independently — a skipped file must not
stop the other one.

Then verify each link resolves to a file (`[ -f ]`) — `ln` creates broken links with exit
0. A broken link means `AGENTS.md` does not exist yet; report it.
