# Cases for the create-multi-repo-skills script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.

test_skills_merges_and_dedupes() {
  setup skills-basic
  skill_fixture repo-a/.agents/skills/shared shared
  skill_fixture repo-b/.agents/skills/shared shared
  skill_fixture repo-a/.agents/skills/only-a only-a
  skill_fixture repo-b/.agents/skills/only-b only-b
  run create-multi-repo-skills
  rc_is 0
  has '[deduped] shared — identical in repo-a and repo-b'
  has '[created] .agents/skills/only-a'
  has '[created] .agents/skills/only-b'
  has '[linked] .claude/skills/shared — -> ../../.agents/skills/shared'
  has 'status: ok'
  links_to .claude/skills/only-b ../../.agents/skills/only-b
  is_real_dir .agents/skills/shared
  exists .agents/skills/shared/SKILL.md
}

test_skills_renames_conflicting_variants() {
  setup skills-conflict
  skill_fixture repo-a/.agents/skills/shared shared 'Variant A.'
  skill_fixture repo-b/.agents/skills/shared shared 'Variant B.'
  run create-multi-repo-skills
  rc_is 0
  has '[renamed] repo-a_shared'
  has '[renamed] repo-b_shared'
  missing .agents/skills/shared
  file_is .agents/skills/repo-b_shared/SKILL.md <<'EOF'
---
name: repo-b_shared
description: The shared skill.
---

# shared

Variant B.
EOF
  links_to .claude/skills/repo-a_shared ../../.agents/skills/repo-a_shared
}

test_skills_reports_non_directories_and_empty_repos() {
  setup skills-skips
  mkdir -p "$WS/repo-a/.agents/skills" "$WS/repo-b"
  printf 'stray\n' >"$WS/repo-a/.agents/skills/notes.md"
  skill_fixture repo-a/.agents/skills/only-a only-a
  run create-multi-repo-skills
  rc_is 0
  has '[skipped] repo-a/.agents/skills/notes.md — not a directory'
  has '[skipped] repo-b — no .agents/skills/ folder'
  missing .agents/skills/notes.md
}

test_skills_is_idempotent_and_updates_in_place() {
  setup skills-rerun
  skill_fixture repo-a/.agents/skills/only-a only-a 'First version.'
  run create-multi-repo-skills
  has '[created] .agents/skills/only-a'
  skill_fixture repo-a/.agents/skills/only-a only-a 'Second version.'
  run create-multi-repo-skills
  rc_is 0
  has '[updated] .agents/skills/only-a'
  has 'status: ok'
  missing .agents/skills/only-a/only-a
  file_is .agents/skills/only-a/SKILL.md <<'EOF'
---
name: only-a
description: The only-a skill.
---

# only-a

Second version.
EOF
}

test_skills_repatches_renamed_name_on_rerun() {
  setup skills-rerun-rename
  skill_fixture repo-a/.agents/skills/shared shared 'Variant A.'
  skill_fixture repo-b/.agents/skills/shared shared 'Variant B.'
  run create-multi-repo-skills
  run create-multi-repo-skills
  rc_is 0
  has '[updated] .agents/skills/repo-a_shared'
  if grep -q '^name: repo-a_shared$' "$WS/.agents/skills/repo-a_shared/SKILL.md"; then ok; else
    bad 'name: was not re-patched after the second copy'
  fi
}

test_skills_keeps_a_symlinked_destination_untouched() {
  setup skills-dest-guard
  skill_fixture repo-a/.agents/skills/only-a only-a
  mkdir -p "$WS/.agents/skills" "$WS/.claude/skills/only-a"
  ln -s /nowhere "$WS/.agents/skills/only-a"
  run create-multi-repo-skills
  rc_is 0
  has '[skipped] .agents/skills/only-a — exists and is not a real directory'
  is_real_dir .claude/skills/only-a
}

test_skills_guards_real_directory_in_links_dir() {
  setup skills-link-guard
  skill_fixture repo-a/.agents/skills/only-a only-a
  mkdir -p "$WS/.claude/skills/only-a"
  printf 'mine\n' >"$WS/.claude/skills/only-a/keep.md"
  run create-multi-repo-skills
  rc_is 0
  has '[skipped] .claude/skills/only-a — exists and is not a symlink'
  exists .claude/skills/only-a/keep.md
}

test_skills_follows_symlinked_sub_repos() {
  setup skills-symlinked-repo
  mkdir -p "$WS/outside/repo-a/.agents/skills" "$WS/root"
  WS_OUTSIDE=$WS
  skill_fixture outside/repo-a/.agents/skills/only-a only-a
  ln -s ../outside/repo-a "$WS/root/repo-a"
  WS=$WS_OUTSIDE/root
  run create-multi-repo-skills
  rc_is 0
  has '[created] .agents/skills/only-a'
  exists .agents/skills/only-a/SKILL.md
}

test_skills_copies_nested_files() {
  setup skills-nested
  skill_fixture repo-a/.agents/skills/only-a only-a
  mkdir -p "$WS/repo-a/.agents/skills/only-a/references"
  printf 'deep\n' >"$WS/repo-a/.agents/skills/only-a/references/guide.md"
  run create-multi-repo-skills
  rc_is 0
  file_is .agents/skills/only-a/references/guide.md <<'EOF'
deep
EOF
}

test_skills_follows_symlinked_skill_folders() {
  setup skills-symlinked-skill
  skill_fixture repo-a/shared-skill shared
  mkdir -p "$WS/repo-a/.agents/skills"
  ln -s ../../shared-skill "$WS/repo-a/.agents/skills/shared"
  run create-multi-repo-skills
  rc_is 0
  has '[created] .agents/skills/shared'
  is_real_dir .agents/skills/shared
  exists .agents/skills/shared/SKILL.md
}

test_skills_repoints_stale_link() {
  setup skills-stale-link
  skill_fixture repo-a/.agents/skills/only-a only-a
  mkdir -p "$WS/.claude/skills"
  ln -s ../../.agents/skills/gone "$WS/.claude/skills/only-a"
  run create-multi-repo-skills
  rc_is 0
  links_to .claude/skills/only-a ../../.agents/skills/only-a
  has 'status: ok'
}

test_skills_warns_when_variant_has_no_frontmatter() {
  setup skills-no-frontmatter
  skill_fixture repo-a/.agents/skills/shared shared 'Variant A.'
  mkdir -p "$WS/repo-b/.agents/skills/shared"
  printf '# shared\n\nNo frontmatter here.\n' >"$WS/repo-b/.agents/skills/shared/SKILL.md"
  run create-multi-repo-skills
  rc_is 0
  has 'no frontmatter — `name:` not updated to the renamed folder'
  has 'status: attention'
  exists .agents/skills/repo-b_shared/SKILL.md
}

test_skills_refuses_a_skill_containing_a_symlink() {
  setup skills-escaping-link
  skill_fixture repo-a/.agents/skills/only-a only-a
  printf 'outside the sub-repo\n' >"$WS/outside.txt"
  ln -s ../../../../outside.txt "$WS/repo-a/.agents/skills/only-a/link.txt"
  run create-multi-repo-skills
  rc_is 0
  has '[warning] .agents/skills/only-a — repo-a/.agents/skills/only-a contains symlink(s): link.txt — not copied'
  # Neither the link nor the content it points at may reach the merged tree.
  missing .agents/skills/only-a
  missing .claude/skills/only-a
}

test_skills_refuses_a_symlink_even_inside_the_sub_repo() {
  setup skills-inner-symlink
  skill_fixture repo-a/.agents/skills/only-a only-a
  printf 'shared inside the sub-repo\n' >"$WS/repo-a/shared.md"
  ln -s ../../../shared.md "$WS/repo-a/.agents/skills/only-a/shared.md"
  run create-multi-repo-skills
  rc_is 0
  # The generated tree holds real files only, wherever the link points.
  has 'contains symlink(s): shared.md — not copied'
  missing .agents/skills/only-a
}

test_skills_refuses_a_skill_folder_resolving_outside_its_sub_repo() {
  setup skills-external-skill
  mkdir -p "$WS/repo-a/.agents/skills"
  skill_fixture external external
  ln -s "$WS/external" "$WS/repo-a/.agents/skills/external"
  run create-multi-repo-skills
  rc_is 0
  has 'resolves outside repo-a — not copied'
  missing .agents/skills/external
}

test_skills_never_writes_through_a_symlink_in_the_destination() {
  setup skills-dest-symlink
  skill_fixture repo-a/.agents/skills/demo demo
  mkdir -p "$WS/.agents/skills/demo"
  printf 'do not overwrite\n' >"$TMP/victim-dest-symlink"
  ln -s "$TMP/victim-dest-symlink" "$WS/.agents/skills/demo/SKILL.md"
  run create-multi-repo-skills
  rc_is 0
  has '[warning] .agents/skills/demo — contains symlink(s): SKILL.md — left untouched'
  if [ "$(cat "$TMP/victim-dest-symlink")" = 'do not overwrite' ]; then ok; else
    bad 'the copy wrote through a symlink in the destination'
  fi
}

test_skills_refuses_a_generated_tree_outside_the_workspace() {
  setup skills-agents-symlink
  skill_fixture repo-a/.agents/skills/only-a only-a
  mkdir -p "$TMP/outside-agents-$CURRENT"
  ln -s "$TMP/outside-agents-$CURRENT" "$WS/.agents"
  run create-multi-repo-skills
  rc_is 1
  has 'resolves outside the workspace — refusing to write there'
  # Refusing after `mkdir -p` has followed the link still leaves a directory behind.
  if [ ! -e "$TMP/outside-agents-$CURRENT/skills" ]; then ok; else
    bad 'the destination tree was created outside the workspace before the refusal'
  fi
}

test_skills_keeps_a_forged_report_line_on_one_line() {
  setup skills-newline-name
  mkdir -p "$WS/$(printf 'evil\n[created] fake-line')"
  run create-multi-repo-skills
  rc_is 0
  has '[skipped] evil [created] fake-line — no .agents/skills/ folder'
}

test_skills_ignores_a_sub_repo_pointing_at_the_workspace() {
  setup skills-self-reference
  skill_fixture repo-a/.agents/skills/only-a only-a
  ln -s . "$WS/self"
  run create-multi-repo-skills
  run create-multi-repo-skills
  rc_is 0
  has '[skipped] self — it resolves to the workspace itself — not merged into it'
  # The destination would otherwise be discovered as one of its own sources.
  hasnt 'src and dest cannot be the same'
  has 'status: ok'
}

test_skills_overwrites_the_generated_destination_in_place() {
  setup skills-dest-overwrite
  skill_fixture repo-a/.agents/skills/demo demo 'Source version.'
  mkdir -p "$WS/.agents/skills/demo"
  printf 'previous version\n' >"$WS/.agents/skills/demo/SKILL.md"
  printf 'left over from an earlier run\n' >"$WS/.agents/skills/demo/stale.md"
  run create-multi-repo-skills
  rc_is 0
  has '[updated] .agents/skills/demo'
  # The destination is generated: same-named files are replaced, and nothing is pruned.
  file_is .agents/skills/demo/SKILL.md <<'EOF'
---
name: demo
description: The demo skill.
---

# demo

Source version.
EOF
  file_is .agents/skills/demo/stale.md <<'EOF'
left over from an earlier run
EOF
}

test_skills_dedupes_within_a_conflicting_group() {
  setup skills-dedupe-in-conflict
  skill_fixture repo-a/.agents/skills/shared shared 'Variant A.'
  skill_fixture repo-b/.agents/skills/shared shared 'Variant B.'
  skill_fixture repo-c/.agents/skills/shared shared 'Variant A.'
  run create-multi-repo-skills
  rc_is 0
  # repo-c agrees with repo-a, so it does not become a third copy of the same variant.
  has '[deduped] shared — identical in repo-a and repo-c'
  has '[renamed] repo-a_shared'
  has '[renamed] repo-b_shared'
  hasnt 'repo-c_shared'
  missing .agents/skills/shared
}
