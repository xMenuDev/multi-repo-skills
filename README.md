# Agent Skills

A collection of [Agent Skills](https://agents.md/) useful for single repo or multi-repo workspaces.

Every skill runs only when you invoke it explicitly, and is never triggered automatically
by the model. The mechanism is agent-specific, so it is declared twice:

| Agent | Declaration | Explicit invocation |
|---|---|---|
| Claude Code | `disable-model-invocation: true` in the `SKILL.md` frontmatter | `/skill-name` |
| Codex | `policy.allow_implicit_invocation: false` in `agents/openai.yaml` | `$skill-name` |

Agents that support neither key simply ignore both, and may auto-invoke the skills.

## Getting started

Install with the [Skills CLI](https://github.com/vercel-labs/skills), from the target
location — either the single project root or the root folder of the multi-repo workspace:

```bash
# Pick interactively which skills to install
npx skills add https://gitlab.com/xmenu/multi-repo-skills
```

## Available skills

Invoke the following in your agent's chat. The usage examples use the Claude Code
`/skill-name` syntax; on Codex use `$skill-name` instead.

### create-multi-repo-symlinks
- **Description:** Creates symlinks to folders specified by the user.
- **Usage:**
  ```text
  /create-multi-repo-symlinks <folder-path-1> <folder-path-2> [...]
  ```
- **Example:**
  ```text
  /create-multi-repo-symlinks ../my-backend ../my-frontend
  ```

### create-multi-repo-memory
- **Description:** Generates a unified memory file for AI agents in a multi-repo workspace.
- **Usage:**
  ```text
  /create-multi-repo-memory
  ```

### create-agent-memory-symlinks
- **Description:** Creates symlinks to `AGENTS.md` in the project root for assisted-development AI agents that do not yet follow the [AGENTS.md standard](https://agents.md/).
- **Usage:**
  ```text
  /create-agent-memory-symlinks
  ```

### create-multi-repo-mcp-config
- **Description:** Generates unified MCP server configuration files for VS Code, Claude Code, and Codex by merging configs from all sub-repos in the workspace.
- **Usage:**
  ```text
  /create-multi-repo-mcp-config
  ```

### create-multi-repo-skills
- **Description:** Collects all skills from `.agents/skills/` across sub-repos, copies them into a unified root `.agents/skills/` folder, and creates `.claude/skills/` symlinks pointing into it.
- **Usage:**
  ```text
  /create-multi-repo-skills
  ```

## Skills reference

- [AGENTS.md standard](https://agents.md/)
- [Claude Code skills](https://code.claude.com/docs/en/skills)
- [Customize AI responses in VS Code](https://code.visualstudio.com/docs/copilot/customization/overview)

## Test assets

This repository contains some extra assets to test the skills.
