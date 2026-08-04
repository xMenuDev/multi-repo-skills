---
name: create-agent-memory-symlinks
description: Creates CLAUDE.md and GEMINI.md symlinks pointing to AGENTS.md in the project root, for agents that do not yet follow the AGENTS.md standard.
disable-model-invocation: true
---

# Create Agent Memory Symlinks

Create the following symlinks pointing to `AGENTS.md` in the root of the project:

- `CLAUDE.md`
- `GEMINI.md`

Use command: `ln -s AGENTS.md {filename}`

Execute all commands in a single terminal run, separated by `&&`.
