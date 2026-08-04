---
name: create-multi-repo-mcp-config
description: Generates unified root-level MCP server configuration files for VS Code, Claude Code and Codex by merging the configs of every first-level sub-repo in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo MCP Config

Merge the MCP server configuration of every first-level subfolder of the current working
directory into unified root-level config files, one per tool:

| Tool | Source file per subfolder | Root file | Servers key | Format |
|---|---|---|---|---|
| VS Code | `.vscode/mcp.json` | `.vscode/mcp.json` | `servers` | JSON |
| Claude Code | `.mcp.json` | `.mcp.json` | `mcpServers` | JSON |
| Codex | `.codex/config.toml` | `.codex/config.toml` | `mcp_servers` | TOML |

Each root file has two parts, with opposite rules. Create the file and its parent directory
if missing.

- **Outside the servers key** — the user's own settings, such as `model` and
  `approval_policy` in `.codex/config.toml`. Never touch them: overwriting the whole file
  discards them.
- **The servers key** — rebuilt from the sub-repos on every run, so a server that no
  sub-repo provides is dropped from the root file too.

Deduplicate keys defined identically in more than one subfolder. If they differ, include
both and prefix the conflicting one with the folder name: `{folder-name}_{server-name}`.

Carry over what the copied servers depend on outside the servers key: in `.vscode/mcp.json`,
the `inputs` an `${input:<id>}` reference resolves against (an array identified by `id`, not
a map) and the top-level `sandbox` rules a `sandboxEnabled` server runs under. Keep the
root's own, add the sources', and where two sources define the same one differently keep the
first and report which sub-repos now resolve against a definition that is not theirs —
renaming an `id` instead would mean rewriting every reference to it.

## Rules

- Enumerate subfolders with a `*/` glob: it follows the symlinks sub-repos usually are,
  sorts, and skips both `.` and dot-directories. `find -type d` misses symlinked sub-repos,
  and `find -L` without `-mindepth 1` returns `.`, merging each root file into itself.
- Skip any subfolder without the source file, and report it as skipped.
- Output valid JSON (2-space indentation, no comments) and valid TOML.
- Print a summary of which subfolders contributed servers to each file, and which were
  skipped.
