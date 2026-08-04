---
name: create-multi-repo-skills
description: Merges the agent skills of every first-level sub-repo into a unified root-level .agents/skills folder and creates matching .claude/skills symlinks, in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Skills

Scan all first-level sub-folders and merge their `.agents/skills/` contents into a
unified root-level folder, then create `.claude/skills/` symlinks pointing into it.

Use `mkdir -p .agents/skills .claude/skills` before starting.
Do not overwrite existing entries.

## Step 1 – Discover skills

For each first-level subfolder, list all entries under `.agents/skills/`.
Skip silently any subfolder that does not contain `.agents/skills/`.
Process sub-folders in alphabetical order.

## Step 2 – Conflict resolution

Group discovered skills by `<skill-name>` across all sub-folders.

- Same name, **identical content**: deduplicate — keep only the alphabetically-first source.
- Same name, **different content**: include all variants, renaming each to `<subfolder-name>_<skill-name>`.

## Step 3 – Copy skills to root

For each resolved skill, copy the **entire folder** and all its contents into the root
`.agents/skills/` folder by executing:

```
cp -r <subfolder>/.agents/skills/<skill-name> .agents/skills/<skill-name>
```

## Step 4 – Create .claude/skills symlinks

For each skill now present in root `.agents/skills/`, create a **directory-level
symlink** inside `.claude/skills/` pointing to the corresponding folder in
`.agents/skills/`. The symlink replaces the folder itself — do not create a folder and
then symlink files inside it. Run from the repo root:

```
ln -s ../../.agents/skills/<skill-name> .claude/skills/<skill-name>
```

Expected result: `.claude/skills/<skill-name>` is a symlink that resolves to
`.agents/skills/<skill-name>/`.

## Rules

- After completion, print a short summary listing which sub-folders contributed skills.
