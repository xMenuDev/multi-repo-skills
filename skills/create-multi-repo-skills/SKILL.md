---
name: create-multi-repo-skills
description: Merges the agent skills of every first-level sub-repo into a unified root-level .agents/skills folder and creates matching .claude/skills symlinks, in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo Skills

Merge the `.agents/skills/` folders of every first-level sub-repo into a unified root-level
`.agents/skills/`, then create matching `.claude/skills/` symlinks pointing into it.

## Run

`scripts/create-multi-repo-skills.mjs` does the whole job. Run it from the workspace root —
the folder containing the sub-repos — never from the skill's own directory:

```bash
node <skill-dir>/scripts/create-multi-repo-skills.mjs
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not do the work by hand and do
not reimplement it in the chat: the script is the specification.

If the script reports that `.agents/skills` or `.claude/skills` is not writable (for
example `EROFS` in a sandbox), request filesystem access that permits writes there and rerun
the exact command once. Do not manually copy the skills as a workaround.

## What the script guarantees

- Sub-repos are enumerated like a shell glob would: symlinked sub-repos are followed,
  dot-directories are skipped — including the root's own `.agents/skills/`, the merge
  destination — and the order is sorted. A subfolder that resolves to the workspace itself,
  or to a folder containing it, is skipped: the merge would read its own output.
- Same-name skills are compared byte for byte across sub-repos, except that Markdown files
  ignore CRLF/LF line-ending differences and whitespace on otherwise empty lines: identical
  copies collapse into one, and if what remains still disagrees, every variant is renamed to
  `<subfolder-name>_<skill-name>` and **none keeps the plain name**, with `name:` in the
  copied `SKILL.md` rewritten to match. A listing showing one `shared` would otherwise hide
  that the sub-repos mean different things by it.
- Safe to re-run: entries are updated in place, never duplicated or nested, and nothing is
  deleted. `.agents/skills/` is generated, so a same-named file already there is replaced by
  the sub-repo's copy — keep your own skills in a sub-repo, not in the merged folder. What
  the script does leave untouched, reporting it, is a destination that is not a real
  directory: a symlink, or a file where the folder should be.
- `.claude/skills/` entries are directory-level symlinks, verified after creation.
- The generated tree holds real files only. A sub-repo may be one you merely cloned, so a
  skill is reported and left out when it contains a symlink anywhere, or when its folder
  resolves outside its own sub-repo; a destination that already contains a symlink is left
  untouched rather than copied over, since the copy would write *through* the link. If
  `.agents` or `.claude` itself resolves outside the workspace, the script refuses to run.

## Report

The script prints one `[tag] target — detail` line per action, then a `summary:` line and a
`status:` line. Turn that into a short summary for the user: skills created, updated,
deduplicated and renamed, sub-repos skipped, destinations left untouched. Quote every
`[warning]` and `[error]` line as it is — those are the ones that need a decision. If the
script exits non-zero, report the failure instead of working around it.
