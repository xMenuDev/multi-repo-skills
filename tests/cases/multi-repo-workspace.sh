# Cases for the create-multi-repo-workspace script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.
#
# The sub-repos to assemble live next to the workspace, in $TMP/$CURRENT-src, so the paths
# given to the script are the relative ones a user would type.

workspace_src() { # <repo-name> [...] — create sub-repos next to the workspace
  SRC=$TMP/$CURRENT-src
  rm -rf "$SRC"
  for repo in "$@"; do
    mkdir -p "$SRC/$repo"
    printf '# %s\n\nRun it from %s.\n' "$repo" "$repo" >"$SRC/$repo/AGENTS.md"
  done
}

test_workspace_full_run() {
  setup workspace-full
  workspace_src backend frontend
  skill_fixture "../$CURRENT-src/backend/.agents/skills/deploy" deploy
  mcp_json_fixture "../$CURRENT-src/backend/.mcp.json" mcpServers \
    '    "db": { "command": "npx", "args": ["db-mcp"] }'
  run create-multi-repo-workspace ../"$CURRENT"-src/backend ../"$CURRENT"-src/frontend
  rc_is 0
  has '== step: symlinks'
  has '== step: memory'
  has '== step: agent-memory-symlinks'
  has '== step: mcp-config'
  has '== step: skills'
  has 'summary: run=5 skipped=0 attention=0'
  has 'status: ok'
  hasnt 'action-required:'
  exists AGENTS.md
  links_to CLAUDE.md AGENTS.md
  is_real_dir .agents/skills/deploy
  exists .mcp.json
}

test_workspace_rerun() {
  setup workspace-rerun
  workspace_src backend
  run create-multi-repo-workspace ../"$CURRENT"-src/backend
  run create-multi-repo-workspace ../"$CURRENT"-src/backend
  rc_is 0
  has 'summary: run=5 skipped=0 attention=0'
  has 'status: ok'
  links_to backend ../workspace-rerun-src/backend
}

test_workspace_without_paths() {
  setup workspace-no-paths
  mkdir -p "$WS/backend"
  printf '# backend\n' >"$WS/backend/AGENTS.md"
  run create-multi-repo-workspace
  rc_is 0
  has '[skipped] symlinks — no folder paths given'
  has 'summary: run=4 skipped=1 attention=0'
  has 'status: ok'
  exists AGENTS.md
}

test_workspace_only_one_step() {
  setup workspace-only
  mkdir -p "$WS/backend"
  printf '# backend\n' >"$WS/backend/AGENTS.md"
  run create-multi-repo-workspace --only memory
  rc_is 0
  has '== step: memory'
  hasnt '== step: skills'
  hasnt '== step: mcp-config'
  exists AGENTS.md
  missing CLAUDE.md
}

test_workspace_only_rejects_unknown_step() {
  setup workspace-only-unknown
  run create-multi-repo-workspace --only bogus
  rc_is 1
  has '[error] unknown step: bogus'
  has 'steps: symlinks memory agent-memory-symlinks mcp-config skills'
}

test_workspace_only_rejects_paths() {
  setup workspace-only-paths
  workspace_src backend
  run create-multi-repo-workspace --only mcp-config ../"$CURRENT"-src/backend
  rc_is 1
  has '[error] folder paths are only used by the symlinks step'
  missing .mcp.json
}

test_workspace_only_symlinks_needs_paths() {
  setup workspace-only-symlinks
  run create-multi-repo-workspace --only symlinks
  rc_is 1
  has '[error] the symlinks step needs at least one folder path'
}

test_workspace_preflight_blocks_on_missing_sibling() {
  setup workspace-preflight
  mkdir -p "$WS/backend" "$TMP/empty-skills-root"
  printf '# backend\n' >"$WS/backend/AGENTS.md"
  export MULTI_REPO_SKILLS_ROOT=$TMP/empty-skills-root
  run create-multi-repo-workspace
  unset MULTI_REPO_SKILLS_ROOT
  rc_is 1
  has 'install the create-multi-repo-memory skill'
  has 'summary: preflight failed, nothing written'
  has 'status: blocked'
  missing AGENTS.md
}

test_workspace_stops_after_symlink_problem() {
  setup workspace-stop
  workspace_src backend
  run create-multi-repo-workspace ../"$CURRENT"-src/backend ../"$CURRENT"-src/absent
  rc_is 2
  has '[skipped] absent — not an existing directory'
  has '[warning] symlinks — reported attention — stopping before the merge steps'
  has '[skipped] memory — not reached — the run stopped at symlinks'
  has 'action-required:'
  has 'symlinks: [warning] reported status: attention'
  has 'status: stopped at symlinks'
  missing AGENTS.md
}

test_workspace_skips_memory_symlinks_without_agents_md() {
  setup workspace-no-memory
  SRC=$TMP/$CURRENT-src
  rm -rf "$SRC"
  mkdir -p "$SRC/lib"
  printf 'no memory here\n' >"$SRC/lib/README.md"
  run create-multi-repo-workspace ../"$CURRENT"-src/lib
  rc_is 0
  has '[skipped] agent-memory-symlinks — no AGENTS.md in the workspace root'
  has 'agent-memory-symlinks: [warning] AGENTS.md — missing'
  has 'status: attention'
  missing CLAUDE.md
  exists .mcp.json
}
