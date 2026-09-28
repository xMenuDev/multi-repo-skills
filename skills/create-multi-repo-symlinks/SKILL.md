---
name: create-multi-repo-symlinks
description: Creates symlinks in the current working directory pointing to folders specified by the user, to assemble a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Symlinks

Create one symlink per folder given by the user, named after the target folder's basename
unless the user gives another name, to assemble a multi-repo workspace.

## Run

`scripts/create-multi-repo-symlinks.sh` does the whole job. Pass the folder paths, relative
or absolute, exactly as the user gave them — for example
`/create-multi-repo-symlinks ../my-backend ../my-frontend`. Ask the user for the paths if
none were provided; the script cannot proceed without them. To give a link a name other
than the folder's basename, append `=<link-name>` to its path — for example
`../other/my-backend=my-backend-legacy`. Run it from the workspace root,
never from the skill's own directory:

```bash
bash <skill-dir>/scripts/create-multi-repo-symlinks.sh ../my-backend ../my-frontend
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not do the work by hand and do
not reimplement it in the chat: the script is the specification.

## What the script guarantees

- Safe to re-run: an existing link is repointed, and a path that exists and is not a
  symlink is real content, left untouched and reported.
- Two paths with the same link name would collide into one link: both are skipped. Suggest
  the user rename one of them with `=<link-name>`.
- The path is split on its last `=` only when what follows contains no `/`, so a folder
  path with `=` inside keeps working. A `=` followed by an empty name, `.` or `..` is
  skipped.
- A path that is not an existing directory, or that resolves to the workspace root itself,
  is skipped instead of leaving a broken or self-referential link.
- Each link is verified after creation, since `ln` creates broken links with exit 0.

## Report

The script prints one `[tag] target — detail` line per action, then a `summary:` line and a
`status:` line. Turn that into a short summary for the user: what was linked, what was
skipped and why. Quote every `[warning]` and `[error]` line as it is — those are the ones
that need a decision. If the script exits non-zero, report the failure instead of working
around it.
