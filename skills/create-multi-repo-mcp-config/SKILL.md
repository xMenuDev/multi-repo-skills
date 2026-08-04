---
name: create-multi-repo-mcp-config
description: Generates unified root-level MCP server configuration files for VS Code, Claude Code and Codex by merging the configs of every first-level sub-repo in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo MCP Config

Scan all first-level subfolders of the current working directory and merge their MCP
server configurations into unified root-level config files.

Apply the following for each target file:

| Tool | Source file per subfolder | Root file | Servers key | Format |
|---|---|---|---|---|
| VS Code | `.vscode/mcp.json` | `.vscode/mcp.json` | `servers` | JSON |
| Claude Code | `.mcp.json` | `.mcp.json` | `mcpServers` | JSON |
| Codex | `.codex/config.toml` | `.codex/config.toml` | `mcp_servers` | TOML |

For each target file, collect all entries under the servers key from matching source
files across sub-repos, then create or overwrite the root file with a merged object.

If the same key appears in more than one subfolder with an identical configuration,
keep only one entry (deduplicate). If the configuration differs, include both and
prefix the conflicting one with the folder name: `{folder-name}_{server-name}`.

## Rules

- Process subfolders in alphabetical order.
- Skip silently any subfolder that does not contain the source file.
- Output valid, properly indented JSON (2 spaces) with no comments.
- After writing the files, print a short summary listing which subfolders contributed servers to each config file.
