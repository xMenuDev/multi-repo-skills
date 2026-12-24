# Cases for the create-multi-repo-mcp-config script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.

test_mcp_merges_three_files() {
  setup mcp-basic
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "everything": { "command": "npx" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers \
    '    "everything": { "command": "npx" },
    "hello-world": { "command": "npx" }'
  mcp_json_fixture repo-a/.vscode/mcp.json servers '    "everything": { "command": "npx" }'
  mcp_json_fixture repo-b/.vscode/mcp.json servers '    "hello-world": { "command": "npx" }'
  mkdir -p "$WS/repo-a/.codex" "$WS/repo-b/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.everything]
command = "npx"
EOF
  cat >"$WS/repo-b/.codex/config.toml" <<'EOF'
[mcp_servers.everything]
command = "npx"

# talks to nobody
[mcp_servers.hello-world]
command = "npx"
args = [
  "-y",
  "mcp-hello-world",
]

[mcp_servers.hello-world.env]
DEBUG = "1"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has '[deduped] everything — identical in repo-a and repo-b'
  has 'status: ok'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "everything": {
      "command": "npx"
    },
    "hello-world": {
      "command": "npx"
    }
  }
}
EOF
  file_is .vscode/mcp.json <<'EOF'
{
  "servers": {
    "everything": {
      "command": "npx"
    },
    "hello-world": {
      "command": "npx"
    }
  }
}
EOF
  file_is .codex/config.toml <<'EOF'
[mcp_servers.everything]
command = "npx"

# talks to nobody
[mcp_servers.hello-world]
command = "npx"
args = [
  "-y",
  "mcp-hello-world",
]

[mcp_servers.hello-world.env]
DEBUG = "1"
EOF
}

test_mcp_renames_conflicts() {
  setup mcp-conflict
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers '    "api": { "command": "b" }'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[renamed] repo-a_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  has '[renamed] repo-b_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "repo-a_api": {
      "command": "a"
    },
    "repo-b_api": {
      "command": "b"
    }
  }
}
EOF
}

test_mcp_renames_conflicts_in_toml() {
  setup mcp-conflict-toml
  # `repo.b` needs quoting once it becomes part of a key, and sorts after `repo-a`.
  mkdir -p "$WS/repo-a/.codex" "$WS/repo.b/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "a"
EOF
  cat >"$WS/repo.b/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "b"

[mcp_servers.api.env]
TOKEN = "x"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .codex/config.toml <<'EOF'
[mcp_servers.repo-a_api]
command = "a"

[mcp_servers."repo.b_api"]
command = "b"

[mcp_servers."repo.b_api".env]
TOKEN = "x"
EOF
}

test_mcp_preserves_user_settings_and_drops_stale_servers() {
  setup mcp-user-settings
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.everything]
command = "npx"
EOF
  cat >"$WS/.codex/config.toml" <<'EOF'
# my own settings
model = "some-model"
approval_policy = "on-request"

# how the tui looks
[tui]
theme = "dark"

[mcp_servers.gone]
command = "removed"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .codex/config.toml <<'EOF'
# my own settings
model = "some-model"
approval_policy = "on-request"

# how the tui looks
[tui]
theme = "dark"

[mcp_servers.everything]
command = "npx"
EOF
}

test_mcp_preserves_other_json_keys() {
  setup mcp-json-keys
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "everything": { "command": "npx" }'
  cat >"$WS/.mcp.json" <<'EOF'
{
  "mcpServers": {
    "gone": { "command": "removed" }
  },
  "somethingElse": true
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "everything": {
      "command": "npx"
    }
  },
  "somethingElse": true
}
EOF
}

test_mcp_carries_vscode_inputs_and_sandbox() {
  setup mcp-vscode-extras
  mkdir -p "$WS/repo-a/.vscode" "$WS/repo-b/.vscode"
  cat >"$WS/repo-a/.vscode/mcp.json" <<'EOF'
{
  // the token is asked for once per session
  "inputs": [
    { "id": "token", "type": "promptString", "description": "API token" }
  ],
  "sandbox": { "network": "deny" },
  "servers": {
    "api": { "command": "a", "env": { "TOKEN": "${input:token}" }, "sandboxEnabled": true }
  }
}
EOF
  cat >"$WS/repo-b/.vscode/mcp.json" <<'EOF'
{
  "inputs": [
    { "id": "token", "type": "promptString", "description": "a different prompt" }
  ],
  "servers": {
    "other": { "command": "b", "env": { "TOKEN": "${input:token}" } }
  }
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'input `token` carried over from repo-a'
  has 'input `token` kept as already defined — repo-b now resolves against a definition that is not its own'
  has '`sandbox` carried over from repo-a'
  has 'status: attention'
  file_is .vscode/mcp.json <<'EOF'
{
  "servers": {
    "api": {
      "command": "a",
      "env": {
        "TOKEN": "${input:token}"
      },
      "sandboxEnabled": true
    },
    "other": {
      "command": "b",
      "env": {
        "TOKEN": "${input:token}"
      }
    }
  },
  "inputs": [
    {
      "id": "token",
      "type": "promptString",
      "description": "API token"
    }
  ],
  "sandbox": {
    "network": "deny"
  }
}
EOF
}

test_mcp_warns_about_undefined_input() {
  setup mcp-missing-input
  mkdir -p "$WS/repo-a/.vscode"
  cat >"$WS/repo-a/.vscode/mcp.json" <<'EOF'
{
  "servers": {
    "api": { "command": "a", "args": ["${input:nowhere}"] }
  }
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has '`${input:nowhere}` used by api is defined nowhere'
}

test_mcp_reports_missing_sources_and_stays_idempotent() {
  setup mcp-idempotent
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "everything": { "command": "npx" }'
  mkdir -p "$WS/repo-b"
  run create-multi-repo-mcp-config
  has '[skipped] .mcp.json — no .mcp.json in: repo-b'
  has '[skipped] .vscode/mcp.json — no .vscode/mcp.json in: repo-a, repo-b'
  has '[created] .mcp.json'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[unchanged] .mcp.json — already up to date'
  hasnt '[updated] .mcp.json'
}

test_mcp_warns_about_root_comments() {
  setup mcp-root-comments
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "everything": { "command": "npx" }'
  cat >"$WS/.mcp.json" <<'EOF'
{
  // keep me? no: JSON has no comments
  "mcpServers": {}
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'comments cannot be preserved in the rewritten file'
  has 'status: attention'
}

test_mcp_handles_empty_servers_key() {
  setup mcp-empty
  mkdir -p "$WS/repo-a"
  printf '{ "mcpServers": {} }\n' >"$WS/repo-a/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'no sub-repo provides servers — the servers key is emptied'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {}
}
EOF
}

test_mcp_keeps_broken_root_json_untouched() {
  setup mcp-broken-root
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "everything": { "command": "npx" }'
  printf '{ this is not json\n' >"$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'left untouched — it would have to be overwritten to merge'
  file_is .mcp.json <<'EOF'
{ this is not json
EOF
}

test_mcp_ignores_headers_inside_multiline_values() {
  setup mcp-toml-multiline
  mkdir -p "$WS/repo-a/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "npx"
args = [
  "[not-a-header]",
  "--flag",
]
notes = """
[still-not-a-header]
"""
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .codex/config.toml <<'EOF'
[mcp_servers.api]
command = "npx"
args = [
  "[not-a-header]",
  "--flag",
]
notes = """
[still-not-a-header]
"""
EOF
}

test_mcp_dedupes_regardless_of_key_order() {
  setup mcp-key-order
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a", "args": [] }'
  mcp_json_fixture repo-b/.mcp.json mcpServers '    "api": { "args": [], "command": "a" }'
  mkdir -p "$WS/repo-a/.codex" "$WS/repo-b/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "a"
args = []
EOF
  cat >"$WS/repo-b/.codex/config.toml" <<'EOF'
# same server, other order
[mcp_servers.api]
args = []
command = "a"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has '[deduped] api — identical in repo-a and repo-b'
  hasnt '[renamed]'
}

test_mcp_moves_servers_after_user_tables() {
  setup mcp-toml-order
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.everything]
command = "npx"
EOF
  cat >"$WS/.codex/config.toml" <<'EOF'
[mcp_servers.gone]
command = "removed"

[tui]
theme = "dark"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .codex/config.toml <<'EOF'
[tui]
theme = "dark"

[mcp_servers.everything]
command = "npx"
EOF
}

test_mcp_warns_about_inline_server_tables() {
  setup mcp-toml-inline
  mkdir -p "$WS/repo-a/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers]
api = { command = "x" }
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'inline definitions under [mcp_servers] are not supported — ignored'
  has 'no [mcp_servers.*] tables — no servers taken'
}

test_mcp_dedupes_across_three_sub_repos() {
  setup mcp-three-repos
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers '    "api": { "command": "b" }'
  mcp_json_fixture repo-c/.mcp.json mcpServers '    "api": { "command": "a" }'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[renamed] repo-a_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  has '[renamed] repo-b_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  has '[deduped] api — identical in repo-a and repo-c'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "repo-a_api": {
      "command": "a"
    },
    "repo-b_api": {
      "command": "b"
    }
  }
}
EOF
}

test_mcp_accepts_jsonc_sources() {
  setup mcp-jsonc-source
  mkdir -p "$WS/repo-a"
  cat >"$WS/repo-a/.mcp.json" <<'EOF'
{
  /* block comment */
  "mcpServers": {
    // line comment
    "api": {
      "command": "npx",
      "args": ["--url", "https://example.com/a//b"],
    },
  }
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "api": {
      "command": "npx",
      "args": [
        "--url",
        "https://example.com/a//b"
      ]
    }
  }
}
EOF
}

test_mcp_reports_invalid_source() {
  setup mcp-invalid-source
  mkdir -p "$WS/repo-a"
  printf '{ nope\n' >"$WS/repo-a/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'repo-a/.mcp.json — not valid JSON'
  has 'status: attention'
}

test_mcp_dedupes_definitions_that_agree_with_each_other() {
  setup mcp-dedupe-not-first
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers '    "api": { "command": "b" }'
  mcp_json_fixture repo-c/.mcp.json mcpServers '    "api": { "command": "b" }'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[renamed] repo-a_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  has '[renamed] repo-b_api — api is defined differently in repo-a, repo-b — no variant keeps it'
  has '[deduped] api — identical in repo-b and repo-c'
  hasnt 'repo-c_api'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "repo-a_api": {
      "command": "a"
    },
    "repo-b_api": {
      "command": "b"
    }
  }
}
EOF
}

test_mcp_does_not_blame_comments_for_a_trailing_comma() {
  setup mcp-trailing-comma-root
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  printf '{\n  "mcpServers": {},\n}\n' >"$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  hasnt 'comments cannot be preserved'
  has 'status: ok'
}

test_mcp_ignores_inline_comments_when_comparing_servers() {
  setup mcp-inline-comments
  mkdir -p "$WS/repo-a/.codex" "$WS/repo-b/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "npx" # repo-a's own note
EOF
  cat >"$WS/repo-b/.codex/config.toml" <<'EOF'
[mcp_servers.api]
command = "npx" # a different note
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has '[deduped] api — identical in repo-a and repo-b'
  hasnt '[renamed]'
}

test_mcp_keeps_crlf_line_endings() {
  setup mcp-crlf
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  printf '[mcp_servers.api]\ncommand = "npx"\n' >"$WS/repo-a/.codex/config.toml"
  printf 'model = "some-model"\r\n\r\n[mcp_servers.gone]\r\ncommand = "removed"\r\n' \
    >"$WS/.codex/config.toml"
  run create-multi-repo-mcp-config
  rc_is 0
  if [ "$(grep -c $'\r$' "$WS/.codex/config.toml")" -eq 4 ]; then ok; else
    bad "expected 4 CRLF lines, got $(grep -c $'\r$' "$WS/.codex/config.toml")"
  fi
}

test_mcp_refuses_a_truncated_root_toml() {
  setup mcp-toml-truncated
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  printf '[mcp_servers.api]\ncommand = "npx"\n' >"$WS/repo-a/.codex/config.toml"
  printf 'model = "some-model"\nargs = [\n  "unterminated",\n' >"$WS/.codex/config.toml"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'a value is left open at the end of the file — left untouched'
  file_is .codex/config.toml <<'EOF'
model = "some-model"
args = [
  "unterminated",
EOF
}

test_mcp_skips_a_truncated_source_toml() {
  setup mcp-toml-truncated-source
  mkdir -p "$WS/repo-a/.codex" "$WS/repo-b/.codex"
  printf '[mcp_servers.api]\ncommand = "npx"\nnotes = """\nunterminated\n' \
    >"$WS/repo-a/.codex/config.toml"
  printf '[mcp_servers.other]\ncommand = "npx"\n' >"$WS/repo-b/.codex/config.toml"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'a value is left open at the end of the file — no servers taken'
  file_is .codex/config.toml <<'EOF'
[mcp_servers.other]
command = "npx"
EOF
}

test_mcp_drops_dotted_server_definitions_outside_tables() {
  setup mcp-toml-dotted
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  printf '[mcp_servers.api]\ncommand = "npx"\n' >"$WS/repo-a/.codex/config.toml"
  cat >"$WS/.codex/config.toml" <<'EOF'
model = "some-model"
mcp_servers.stale.command = "removed"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'defines servers outside a table — ignored'
  file_is .codex/config.toml <<'EOF'
model = "some-model"

[mcp_servers.api]
command = "npx"
EOF
}

test_mcp_decodes_escaped_quoted_keys() {
  setup mcp-toml-escapes
  mkdir -p "$WS/repo-a/.codex" "$WS/repo-b/.codex"
  # A quoted heredoc, so the backslash escape reaches the file as written.
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers."\u0061pi"]
command = "a"
EOF
  printf '[mcp_servers.api]\ncommand = "b"\n' >"$WS/repo-b/.codex/config.toml"
  if grep -q 'u0061' "$WS/repo-a/.codex/config.toml"; then ok; else
    bad 'the fixture lost its escape sequence'
  fi
  run create-multi-repo-mcp-config
  rc_is 0
  # Both spell the same name, so the second one is a conflict, not a second server.
  has '[renamed] repo-b_api — api is defined differently in repo-a, repo-b — no variant keeps it'
}

test_mcp_fails_without_sub_repos() {
  setup mcp-no-sub-repos
  run create-multi-repo-mcp-config
  rc_is 1
  has '[error] no first-level subfolder found in'
}

test_mcp_keeps_a_sandbox_rule_named_proto() {
  setup mcp-sandbox-proto
  mkdir -p "$WS/repo-a/.vscode" "$WS/.vscode"
  cat >"$WS/repo-a/.vscode/mcp.json" <<'EOF'
{
  "sandbox": { "__proto__": { "network": "deny" } },
  "servers": {
    "api": { "command": "a", "sandboxEnabled": true }
  }
}
EOF
  cat >"$WS/.vscode/mcp.json" <<'EOF'
{
  "servers": {},
  "sandbox": { "network": "allow" }
}
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'sandbox rule `__proto__` carried over from repo-a'
  # Assigning the rule would have replaced the object's prototype and dropped it silently.
  file_is .vscode/mcp.json <<'EOF'
{
  "servers": {
    "api": {
      "command": "a",
      "sandboxEnabled": true
    }
  },
  "sandbox": {
    "network": "allow",
    "__proto__": {
      "network": "deny"
    }
  }
}
EOF
}

test_mcp_reads_a_source_with_a_byte_order_mark() {
  setup mcp-bom
  mkdir -p "$WS/repo-a"
  printf '\xef\xbb\xbf{ "mcpServers": { "api": { "command": "a" } } }\n' >"$WS/repo-a/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  hasnt 'not valid JSON'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "api": {
      "command": "a"
    }
  }
}
EOF
}

test_mcp_never_writes_through_a_symlinked_root_file() {
  setup mcp-root-symlink
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  printf '{ "keep": true }\n' >"$TMP/victim-root-symlink"
  ln -s "$TMP/victim-root-symlink" "$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has '[warning] .mcp.json — it is a symlink, and writing would follow it — left untouched'
  if [ "$(cat "$TMP/victim-root-symlink")" = '{ "keep": true }' ]; then ok; else
    bad 'the merge wrote through the symlink'
  fi
}

test_mcp_does_not_create_a_file_outside_through_a_dangling_link() {
  setup mcp-dangling-symlink
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  ln -s "$TMP/nowhere-$CURRENT" "$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'it is a symlink, and writing would follow it'
  if [ ! -e "$TMP/nowhere-$CURRENT" ]; then ok; else bad 'a file was created outside the workspace'; fi
}

test_mcp_refuses_a_root_with_an_unterminated_block_comment() {
  setup mcp-unterminated-comment
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  printf '%s' '{"mcpServers":{}} /* never closed' >"$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'not valid JSON: Unterminated block comment'
  has 'left untouched — it would have to be overwritten to merge'
}

test_mcp_reads_line_comments_ending_at_a_carriage_return() {
  setup mcp-cr-comment
  mkdir -p "$WS/repo-a"
  printf '{ // comment\r "mcpServers": { "api": { "command": "a" } } }\n' >"$WS/repo-a/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  hasnt 'not valid JSON'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "api": {
      "command": "a"
    }
  }
}
EOF
}

test_mcp_drops_an_escaped_dotted_server_definition() {
  setup mcp-toml-escaped-dotted
  mkdir -p "$WS/repo-a/.codex" "$WS/.codex"
  printf '[mcp_servers.live]\ncommand = "echo"\n' >"$WS/repo-a/.codex/config.toml"
  cat >"$WS/.codex/config.toml" <<'EOF'
"mcp_servers".stale.command = "old"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has 'defines servers outside a table — ignored'
  file_is .codex/config.toml <<'EOF'
[mcp_servers.live]
command = "echo"
EOF
}

test_mcp_keeps_a_server_whose_prefixed_name_is_taken() {
  setup mcp-squatted-name
  mcp_json_fixture repo-a/.mcp.json mcpServers \
    '    "api": { "command": "a" },
    "repo-b_api": { "command": "squatter" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers '    "api": { "command": "b" }'
  run create-multi-repo-mcp-config
  rc_is 0
  # repo-b's server must survive under another name rather than be dropped.
  has '[renamed] repo-b_api_2 — repo-b_api is a name another sub-repo already took'
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "repo-a_api": {
      "command": "a"
    },
    "repo-b_api": {
      "command": "b"
    },
    "repo-b_api_2": {
      "command": "squatter"
    }
  }
}
EOF
}

test_mcp_ignores_a_sub_repo_pointing_at_the_workspace() {
  setup mcp-self-reference
  mcp_json_fixture repo-a/.mcp.json mcpServers \
    '    "stale": { "command": "a" },
    "kept": { "command": "b" }'
  ln -s . "$WS/self"
  run create-multi-repo-mcp-config
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "kept": { "command": "b" }'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[skipped] self — it resolves to the workspace itself — not merged into it'
  # With the root file as its own source, a dropped server would never leave it.
  file_is .mcp.json <<'EOF'
{
  "mcpServers": {
    "kept": {
      "command": "b"
    }
  }
}
EOF
}

test_mcp_keeps_a_root_that_is_not_a_json_object() {
  setup mcp-root-not-object
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  printf '["not a config"]\n' >"$WS/.mcp.json"
  run create-multi-repo-mcp-config
  rc_is 0
  has 'not a JSON object — left untouched rather than replaced'
  file_is .mcp.json <<'EOF'
["not a config"]
EOF
}

test_mcp_lists_the_variables_the_servers_reference() {
  setup mcp-variables
  mcp_json_fixture repo-a/.mcp.json mcpServers \
    '    "api": { "type": "http", "url": "${API_URL:-http://localhost}", "headers": { "Authorization": "Bearer ${TOKEN}" } },
    "local": { "command": "${CLAUDE_PROJECT_DIR}/server.sh" }'
  mcp_json_fixture repo-b/.mcp.json mcpServers \
    '    "db": { "command": "db", "env": { "PASSWORD": "${TOKEN}" } }'
  mcp_json_fixture repo-b/.vscode/mcp.json servers \
    '    "db": { "command": "db", "env": { "PASSWORD": "${env:VSCODE_TOKEN}", "ID": "${input:id}" } }'
  run create-multi-repo-mcp-config
  rc_is 0
  has '[info] API_URL — optional for api (repo-a)'
  has '[info] TOKEN — required by api (repo-a), db (repo-b) — one value for all of them'
  has '[info] VSCODE_TOKEN — required by db (repo-b)'
  hasnt '[info] CLAUDE_PROJECT_DIR'
  has '[skipped] .envrc — not created — no .env.mcp or .env.mcp.example in any sub-repo'
  missing .envrc
}

test_mcp_requires_a_variable_with_a_default_in_one_place_only() {
  setup mcp-variables-default
  mcp_json_fixture repo-a/.mcp.json mcpServers \
    '    "api": { "command": "${BIN:-api}", "args": ["${BIN}"], "env": { "BIN": "${BIN:-api}" } }'
  run create-multi-repo-mcp-config
  has '[info] BIN — required by api (repo-a)'
}

test_mcp_lists_the_variables_of_codex_servers() {
  setup mcp-variables-toml
  mkdir -p "$WS/repo-a/.codex"
  cat >"$WS/repo-a/.codex/config.toml" <<'EOF'
[mcp_servers.inline]
url = "https://example.com" # bearer_token_env_var = "COMMENTED"
bearer_token_env_var = "BEARER"
env_http_headers = { "X-Id" = "HEADER_ID", X-Key = 'HEADER_KEY' }

[mcp_servers.table]
url = "https://example.com"

[mcp_servers.table.env_http_headers]
"X-Id" = "TABLE_ID"

[mcp_servers.stdio]
command = "sh"
args = ["-c", "echo NOT_A_REFERENCE"]
env_vars = [
  "FIRST", # the first
  { name = "SECOND", source = "remote" },
]

[mcp_servers.stdio.env]
DEBUG = "LITERAL"
EOF
  run create-multi-repo-mcp-config
  rc_is 0
  has '[info] BEARER — required by inline (repo-a)'
  has '[info] HEADER_ID — required by inline (repo-a)'
  has '[info] HEADER_KEY — required by inline (repo-a)'
  has '[info] TABLE_ID — required by table (repo-a)'
  has '[info] FIRST — required by stdio (repo-a)'
  has '[info] SECOND — required by stdio (repo-a)'
  hasnt 'COMMENTED —'
  hasnt 'X-Id —'
  hasnt 'remote —'
  hasnt 'LITERAL —'
}

test_mcp_creates_an_envrc_for_the_env_files_of_the_sub_repos() {
  setup mcp-envrc
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a", "env": { "T": "${TOKEN}" } }'
  # The example alone is enough: the user may fill in the real file later.
  printf 'TOKEN=\n' >"$WS/repo-a/.env.mcp.example"
  run create-multi-repo-mcp-config
  rc_is 0
  has '[created] .envrc'
  has '[info] .envrc — takes effect after `direnv allow`, left to the user'
  has 'status: ok'
  file_is .envrc <<'EOF'
# Credentials of the MCP servers of every sub-repo, loaded by direnv (https://direnv.net)
for d in */; do
  watch_file "${d}.env.mcp"
  if [ -f "${d}.env.mcp" ]; then dotenv "${d}.env.mcp"; fi
done
EOF
  run create-multi-repo-mcp-config
  has '[unchanged] .envrc'
}

test_mcp_never_prints_the_values_of_an_env_file() {
  setup mcp-envrc-values
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a", "env": { "T": "${TOKEN}" } }'
  printf 'TOKEN=do-not-print\n' >"$WS/repo-a/.env.mcp"
  run create-multi-repo-mcp-config
  has '[created] .envrc'
  hasnt 'do-not-print'
  if grep -rq 'do-not-print' "$WS/.envrc" "$WS/.mcp.json"; then bad 'a value was copied to the root'; else ok; fi
}

test_mcp_keeps_an_existing_envrc() {
  setup mcp-envrc-existing
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a", "env": { "T": "${TOKEN}" } }'
  printf 'TOKEN=x\n' >"$WS/repo-a/.env.mcp"
  printf 'use node\n' >"$WS/.envrc"
  run create-multi-repo-mcp-config
  rc_is 0
  has '[skipped] .envrc — it exists and does not load the .env.mcp of: repo-a'
  file_is .envrc <<'EOF'
use node
EOF
}

test_mcp_does_not_write_an_envrc_through_a_dangling_link() {
  setup mcp-envrc-dangling
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  printf 'TOKEN=x\n' >"$WS/repo-a/.env.mcp"
  ln -s "$TMP/nowhere-$CURRENT" "$WS/.envrc"
  run create-multi-repo-mcp-config
  hasnt '[created] .envrc'
  if [ ! -e "$TMP/nowhere-$CURRENT" ]; then ok; else bad 'a file was created outside the workspace'; fi
}

test_mcp_creates_no_envrc_when_nothing_needs_it() {
  setup mcp-envrc-unneeded
  mcp_json_fixture repo-a/.mcp.json mcpServers '    "api": { "command": "a" }'
  run create-multi-repo-mcp-config
  has '[info] .envrc — not needed — the servers reference no environment variables'
  missing .envrc
}
