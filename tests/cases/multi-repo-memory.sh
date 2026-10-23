# Cases for the create-multi-repo-memory script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.

test_memory_merges_and_shifts_headings() {
  setup memory-basic
  mkdir -p "$WS/repo-a" "$WS/repo-b"
  cat >"$WS/repo-a/AGENTS.md" <<'EOF'
# Repo A

Read `README.md` and [the docs](docs/overview.md).

## Build

```bash
# not a heading
docker compose up -d
```
EOF
  cat >"$WS/repo-b/AGENTS.md" <<'EOF'
# Repo B

Nothing special. See https://example.com/docs and `/etc/hosts`.
EOF
  run create-multi-repo-memory
  rc_is 0
  has '[merged] repo-a — AGENTS.md lines 3-'
  has '[created] AGENTS.md — 2 sub-repo block(s)'
  has 'status: ok'
  # Every block opens with its own rule, and its content is copied untouched: the path, the
  # link and the docker command are all left exactly as the sub-repo wrote them.
  file_is AGENTS.md <<'EOF'
This workspace groups related repositories, each in its own folder: a change in one can affect the others. Each top-level section below holds the instructions for the folder named in its heading. This file is generated from the AGENTS.md in each folder: to change a folder's instructions, edit that folder's AGENTS.md, never this file, then regenerate this file with the `create-multi-repo-memory` skill.

# `repo-a`

Everything in this section is relative to `repo-a/`: read every path as if it were prefixed with that folder, and run every command from inside it.

## Repo A

Read `README.md` and [the docs](docs/overview.md).

### Build

```bash
# not a heading
docker compose up -d
```

# `repo-b`

Everything in this section is relative to `repo-b/`: read every path as if it were prefixed with that folder, and run every command from inside it.

## Repo B

Nothing special. See https://example.com/docs and `/etc/hosts`.
EOF
}

test_memory_is_idempotent() {
  setup memory-rerun
  mkdir -p "$WS/repo-a"
  printf '# Repo A\n\nPlain.\n' >"$WS/repo-a/AGENTS.md"
  run create-multi-repo-memory
  cp "$WS/AGENTS.md" "$TMP/first"
  run create-multi-repo-memory
  rc_is 0
  has '[updated] AGENTS.md'
  has 'status: ok'
  if diff -q "$TMP/first" "$WS/AGENTS.md" >/dev/null; then ok; else bad 'second run changed AGENTS.md'; fi
}

test_memory_discards_previous_root_content() {
  setup memory-discard
  mkdir -p "$WS/repo-a"
  printf '# Repo A\n\nPlain.\n' >"$WS/repo-a/AGENTS.md"
  printf '# stale content\n\nwritten by hand\n' >"$WS/AGENTS.md"
  run create-multi-repo-memory
  rc_is 0
  hasnt 'stale content'
  file_is AGENTS.md <<'EOF'
This workspace groups related repositories, each in its own folder: a change in one can affect the others. Each top-level section below holds the instructions for the folder named in its heading. This file is generated from the AGENTS.md in each folder: to change a folder's instructions, edit that folder's AGENTS.md, never this file, then regenerate this file with the `create-multi-repo-memory` skill.

# `repo-a`

Everything in this section is relative to `repo-a/`: read every path as if it were prefixed with that folder, and run every command from inside it.

## Repo A

Plain.
EOF
}

test_memory_warns_on_level_six_headings() {
  setup memory-h6
  mkdir -p "$WS/repo-a"
  printf '###### Deepest\n\nText.\n' >"$WS/repo-a/AGENTS.md"
  run create-multi-repo-memory
  rc_is 0
  has 'is already at level 6 — not shifted deeper'
  has 'status: attention'
  file_is AGENTS.md <<'EOF'
This workspace groups related repositories, each in its own folder: a change in one can affect the others. Each top-level section below holds the instructions for the folder named in its heading. This file is generated from the AGENTS.md in each folder: to change a folder's instructions, edit that folder's AGENTS.md, never this file, then regenerate this file with the `create-multi-repo-memory` skill.

# `repo-a`

Everything in this section is relative to `repo-a/`: read every path as if it were prefixed with that folder, and run every command from inside it.

###### Deepest

Text.
EOF
}

test_memory_skips_repos_without_memory() {
  setup memory-skip
  mkdir -p "$WS/repo-a" "$WS/repo-b"
  printf '# Repo A\n' >"$WS/repo-a/AGENTS.md"
  run create-multi-repo-memory
  rc_is 0
  has '[skipped] repo-b — no AGENTS.md'
}

test_memory_writes_nothing_without_sources() {
  setup memory-none
  mkdir -p "$WS/repo-a"
  run create-multi-repo-memory
  rc_is 0
  has 'no sub-repo provides an AGENTS.md — nothing written'
  missing AGENTS.md
}

test_memory_normalizes_crlf_and_nested_fences() {
  setup memory-crlf
  mkdir -p "$WS/repo-a"
  printf '# Repo A\r\n\r\n~~~text\r\n# inside a tilde fence\r\n```\r\n# still inside\r\n```\r\n~~~\r\n' \
    >"$WS/repo-a/AGENTS.md"
  run create-multi-repo-memory
  rc_is 0
  file_is AGENTS.md <<'EOF'
This workspace groups related repositories, each in its own folder: a change in one can affect the others. Each top-level section below holds the instructions for the folder named in its heading. This file is generated from the AGENTS.md in each folder: to change a folder's instructions, edit that folder's AGENTS.md, never this file, then regenerate this file with the `create-multi-repo-memory` skill.

# `repo-a`

Everything in this section is relative to `repo-a/`: read every path as if it were prefixed with that folder, and run every command from inside it.

## Repo A

~~~text
# inside a tilde fence
```
# still inside
```
~~~
EOF
}

test_memory_never_writes_through_a_symlinked_root_file() {
  setup memory-root-symlink
  mkdir -p "$WS/repo-a"
  printf '# Repo A\n' >"$WS/repo-a/AGENTS.md"
  printf 'keep\n' >"$TMP/victim-memory-symlink"
  ln -s "$TMP/victim-memory-symlink" "$WS/AGENTS.md"
  run create-multi-repo-memory
  rc_is 0
  has '[warning] AGENTS.md — it is a symlink, and writing would follow it — left untouched'
  if [ "$(cat "$TMP/victim-memory-symlink")" = 'keep' ]; then ok; else
    bad 'the merge wrote through the symlink'
  fi
}

test_memory_ignores_a_sub_repo_pointing_at_the_workspace() {
  setup memory-self-reference
  mkdir -p "$WS/repo-a"
  printf '# Repo A\n\nPlain.\n' >"$WS/repo-a/AGENTS.md"
  ln -s . "$WS/self"
  run create-multi-repo-memory
  run create-multi-repo-memory
  rc_is 0
  has '[skipped] self — it resolves to the workspace itself — not merged into it'
  # Reading its own output would nest the file one level deeper on every run.
  file_is AGENTS.md <<'EOF'
This workspace groups related repositories, each in its own folder: a change in one can affect the others. Each top-level section below holds the instructions for the folder named in its heading. This file is generated from the AGENTS.md in each folder: to change a folder's instructions, edit that folder's AGENTS.md, never this file, then regenerate this file with the `create-multi-repo-memory` skill.

# `repo-a`

Everything in this section is relative to `repo-a/`: read every path as if it were prefixed with that folder, and run every command from inside it.

## Repo A

Plain.
EOF
}
