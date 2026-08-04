---
name: create-multi-repo-skills
description: Merges the agent skills of every first-level sub-repo into a unified root-level .agents/skills folder and creates matching .claude/skills symlinks, in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Skills

Scan all first-level subfolders and merge their `.agents/skills/` contents into a
unified root-level folder, then create `.claude/skills/` symlinks pointing into it.

Run from the workspace root — the folder containing the sub-repos; stop if it is not the
current directory. All paths are relative to it. Re-running must update entries in place,
never duplicate or nest them.

Use `mkdir -p .agents/skills .claude/skills` before starting.

## Step 1 – Discover skills

Enumerate the first-level subfolders with a `*/` glob: it follows the symlinks sub-repos
usually are, sorts, and skips both `.` — whose `.agents/skills/` is the merge destination —
and dot-directories. `find -type d` misses symlinked sub-repos.

In each, list all **directory** entries under `.agents/skills/`; skip and report anything
else. Note any subfolder without `.agents/skills/` as skipped.

## Step 2 – Conflict resolution

Group discovered skills by `<skill-name>` across all subfolders. For each group with more
than one source, compare every source against the alphabetically-first one with
`diff -r <a> <b>` — exit 0 means identical.

- **All sources identical**: deduplicate — keep only the alphabetically-first source.
- **Any source differs**: include all variants, renaming each to `<subfolder-name>_<skill-name>`.
  Keep the underscore — it separates the two kebab-case names unambiguously.

## Step 3 – Copy skills to root

For each resolved skill, first skip and report the destination unless it is absent or a real
directory — skip when `[ -L <dest> ] || ( [ -e <dest> ] && [ ! -d <dest> ] )`. `[ -d ]` alone
follows a symlink, and a symlink there makes `cp` write outside the generated tree.
Otherwise:

```
mkdir -p .agents/skills/<skill-name>
cp -r <subfolder>/.agents/skills/<skill-name>/. .agents/skills/<skill-name>/
```

Keep the trailing `/.` — without it `cp` nests the folder inside itself on re-runs.
Never `rm -rf` the destination; do not use `cp -T` (absent on BSD/macOS).

For a renamed variant, set `name:` in the copied `SKILL.md` to the new folder name, so the
listing does not show two entries with the same label. Re-apply this on every run — the
copy overwrites it.

Confirm each copy landed (`SKILL.md` present in the destination) before Step 4; a symlink
to a missing destination is a broken link.

## Step 4 – Create .claude/skills symlinks

For each skill copied in Step 3, create a **directory-level** symlink in
`.claude/skills/` — the symlink replaces the folder itself, rather than a folder
containing symlinked files.

Run only if the destination does not exist or is a symlink (`[ ! -e ] || [ -L ]`);
otherwise it is real content — skip and report it. Both flags are required: without
`-n`, `ln` writes the link *inside* an existing directory or symlinked directory.

```
ln -sfn ../../.agents/skills/<skill-name> .claude/skills/<skill-name>
```

Verify each link with `[ -e ]`; report broken ones.

## Rules

- Print a summary: subfolders examined and skipped, skills created and updated,
  destinations left untouched, broken links. Include zero counts.
