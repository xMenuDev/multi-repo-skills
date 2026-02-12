---
agent: 'agent'
model: GPT-4.1 (copilot)
description: 'Generate a unified memory for AI agents in a multi-repo workspace'
---
Create or update the following file (used as memory for the GitHub Copilot agent) in the root of the current working directory: `AGENTS.md`.
If the file already contains any text, ignore it completely and clear the file before proceeding.

Then, for each first-level subfolder that contains a AGENTS.md file, append its content to the root-level file using the following template:

# `{folder-name-x}`

{folder-name-x/AGENTS.md content}


- Please do not add any additional titles; include the original content exactly as is, without any wrappers.
- If the copied content already contains headings using #, add one extra # to each to shift them one level deeper.
- If the copied content contains relative paths to files or folders, adjust the paths to reflect the new location in the root file.
- If the copied content contains `docker` commands, ensure they are prefixed with `cd {folder-name-x} &&` to change to the correct directory before running the command.
- Process folders in alphabetical order.
