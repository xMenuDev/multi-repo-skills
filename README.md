# GitHub Copilot Prompts

A collection of GitHub Copilot Prompt files useful for single repo or multi-repo workspaces.

## Getting started

Copy the `.github/prompts` folder (or only the prompt files you need) into `.github/prompts` in your target location: either the single project root or the root folder of the multi-repo workspace.

## Available prompts

In **VS Code**, run the following slash commands in **GitHub Copilot Chat**.

### create-multi-repo-symlinks
- **Description:** Creates symlinks to folders specified by the user.
- **Usage:**
  ```text
  /create-multi-repo-symlinks <folder-path-1> <folder-path-2> [...]
  ```
- **Example:**
  ```text
  /create-multi-repo-symlinks to ../xmenu and ../xmenu-fe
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

## Prompt files reference

- [Customize AI responses in VS Code](https://code.visualstudio.com/docs/copilot/copilot-customization#_prompt-files-experimental)
- [Adding repository custom instructions for GitHub Copilot](https://docs.github.com/en/copilot/how-tos/custom-instructions/adding-repository-custom-instructions-for-github-copilot#enabling-and-using-prompt-files)

## Test assets

This repository contains some extra assets to test the prompts.
