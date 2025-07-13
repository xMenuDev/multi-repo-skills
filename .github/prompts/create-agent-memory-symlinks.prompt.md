---
mode: 'agent'
model: GPT-4o
description: 'Create AI agent memories as symlink to Copilot custom instructions'
---
Create the following symlinks pointing to .github/copilot-instructions.md in the root of the project:
- CLAUDE.md
- AGENTS.md
- GEMINI.md

Use command: ln -s .github/copilot-instructions.md {filename}
Execute all commands in a single terminal run, separated by &&.
