---
name: create-multi-repo-symlinks
description: Creates symlinks in the current working directory pointing to folders specified by the user, to assemble a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Symlinks

Create symlinks in the current working directory pointing to folders provided by the user.

Folder paths (relative or absolute) may be passed as arguments when the skill is
invoked — for example `/create-multi-repo-symlinks ../my-backend ../my-frontend`.
Ask the user for the folder paths if none were provided.

Use command `ln -s`.
