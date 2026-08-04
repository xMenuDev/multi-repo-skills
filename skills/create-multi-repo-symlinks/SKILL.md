---
name: create-multi-repo-symlinks
description: Creates symlinks in the current working directory pointing to folders specified by the user, to assemble a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Symlinks

Create symlinks in the current working directory pointing to folders provided by the user,
each named after the target folder's basename.

Folder paths (relative or absolute) may be passed as arguments when the skill is
invoked — for example `/create-multi-repo-symlinks ../my-backend ../my-frontend`.
Ask the user for the folder paths if none were provided. Two paths with the same basename
would collide into one link — report them and skip both.

For each folder, skip and report the name if it exists and is not a symlink
(`[ -e <basename> ] && [ ! -L <basename> ]`) — it is real content. Otherwise:

```
ln -sfn <folder-path> <basename>
```

Both flags are required: `-f` repoints an existing link, and without `-n` `ln` writes the
link *inside* an existing directory or symlinked directory.

Then verify each link resolves to a directory (`[ -d ]`) — `ln` creates broken links with
exit 0 — and report those that do not.
