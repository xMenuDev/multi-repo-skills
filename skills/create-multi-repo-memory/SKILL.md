---
name: create-multi-repo-memory
description: Generates a unified root-level AGENTS.md memory file for AI agents in a multi-repo workspace by merging the AGENTS.md of every first-level sub-repo.
disable-model-invocation: true
---

# Create Multi-Repo Memory

Create or update the following file (used as memory for AI coding agents) in the root
of the current working directory: `AGENTS.md`.

If the file already contains any text, ignore it completely and clear the file before
proceeding.

Then, for each first-level subfolder that contains an `AGENTS.md` file, append its
content to the root-level file using the following template:

```
# `{folder-name-x}`

{folder-name-x/AGENTS.md content}
```

## Rules

- Do not add any additional titles; include the original content exactly as is, without any wrappers.
- If the copied content already contains headings using `#`, add one extra `#` to each to shift them one level deeper.
- If the copied content contains relative paths to files or folders, adjust the paths to reflect the new location in the root file.
- If the copied content contains `docker` commands, ensure they are prefixed with `cd {folder-name-x} &&` to change to the correct directory before running the command.
- Enumerate the subfolders with a `*/` glob and process them in that order: it follows the
  symlinks sub-repos usually are, sorts, and skips dot-directories. `find -type d` misses
  symlinked sub-repos, which would silently produce a partial file — and the previous one
  has already been cleared by then.
