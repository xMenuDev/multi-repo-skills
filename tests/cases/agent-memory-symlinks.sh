# Cases for the create-agent-memory-symlinks script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.

test_memory_symlinks_fresh() {
  setup memory-symlinks-fresh
  printf '# memory\n' >"$WS/AGENTS.md"
  run create-agent-memory-symlinks
  rc_is 0
  has '[linked] CLAUDE.md — -> AGENTS.md'
  has '[linked] GEMINI.md — -> AGENTS.md'
  has 'status: ok'
  links_to CLAUDE.md AGENTS.md
  links_to GEMINI.md AGENTS.md
}

test_memory_symlinks_rerun() {
  setup memory-symlinks-rerun
  printf '# memory\n' >"$WS/AGENTS.md"
  run create-agent-memory-symlinks
  run create-agent-memory-symlinks
  rc_is 0
  has 'summary: linked=2 skipped=0 problems=0'
  has 'status: ok'
  links_to CLAUDE.md AGENTS.md
}

test_memory_symlinks_keeps_real_file() {
  setup memory-symlinks-real-file
  printf '# memory\n' >"$WS/AGENTS.md"
  printf '# hand-written\n' >"$WS/CLAUDE.md"
  run create-agent-memory-symlinks
  rc_is 0
  has '[skipped] CLAUDE.md — exists and is not a symlink'
  has '[linked] GEMINI.md'
  file_is CLAUDE.md <<'EOF'
# hand-written
EOF
}

test_memory_symlinks_repoints_stale_link() {
  setup memory-symlinks-stale-link
  printf '# memory\n' >"$WS/AGENTS.md"
  ln -s elsewhere.md "$WS/CLAUDE.md"
  run create-agent-memory-symlinks
  rc_is 0
  links_to CLAUDE.md AGENTS.md
  has 'status: ok'
}

test_memory_symlinks_without_target() {
  setup memory-symlinks-no-target
  run create-agent-memory-symlinks
  rc_is 0
  has '[warning] AGENTS.md — missing in'
  has '(broken: AGENTS.md does not resolve to a file)'
  has 'status: attention'
}
