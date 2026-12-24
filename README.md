# Multi-Repo Skills

[Agent Skills](https://agentskills.io) to assemble and maintain a multi-repo workspace: unified
memory, MCP configs, skills and symlinks.

Every skill except `create-multi-repo-memory` runs only when you invoke it explicitly, and
is never triggered automatically by the model. The mechanism is agent-specific, so it is
declared twice:

| Agent | Declaration | Explicit invocation |
|---|---|---|
| Claude Code | `disable-model-invocation: true` in the `SKILL.md` frontmatter | `/skill-name` |
| Codex | `policy.allow_implicit_invocation: false` in `agents/openai.yaml` | `$skill-name` |

Agents that support neither key simply ignore both, and may auto-invoke the skills.

## How the skills work

Each skill is a thin wrapper around a script in its own `scripts/` folder. The agent runs
the script and reports what it did; it does not merge, copy or link anything itself. The
work is therefore deterministic and testable, and re-running a skill produces the same
result every time.

Requirements: `bash` and `node` — the latter is already needed to install the skills.

## Getting started

Install with the [Skills CLI](https://github.com/vercel-labs/skills), from the target
location — either the single project root or the root folder of the multi-repo workspace:

```bash
# Pick interactively which skills to install
npx skills add xMenuDev/multi-repo-skills

# Install all skills, and keep choosing agents and scope interactively
npx skills add xMenuDev/multi-repo-skills -s '*'
```

## Available skills

Invoke the following in your agent's chat. The usage examples use the Claude Code
`/skill-name` syntax; on Codex use `$skill-name` instead.

### create-multi-repo-workspace
- **Description:** Initializes a whole multi-repo workspace in one run, by executing the
  scripts of the five skills below in order. Install them all: the run stops before writing
  anything if one is missing.
- **Usage:**
  ```text
  /create-multi-repo-workspace [<folder-path-1>[=<link-name>] <folder-path-2>[=<link-name>] ...]
  ```
  Without folder paths the workspace is taken to be already assembled and the symlink step
  is skipped. Re-run a single step with `--only <step>`, where `<step>` is one of
  `symlinks`, `memory`, `agent-memory-symlinks`, `mcp-config`, `skills`.
- **Example:**
  ```text
  /create-multi-repo-workspace ../my-backend ../my-frontend
  ```

### create-multi-repo-symlinks
- **Description:** Creates symlinks to folders specified by the user.
- **Usage:**
  ```text
  /create-multi-repo-symlinks <folder-path-1>[=<link-name>] <folder-path-2>[=<link-name>] [...]
  ```
  Each link is named after its folder; append `=<link-name>` to a path to name it otherwise.
- **Example:**
  ```text
  /create-multi-repo-symlinks ../my-backend ../my-frontend ../other/my-backend=my-backend-legacy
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
- **Credentials:** the run lists the environment variables the servers reference. See
  [MCP credentials](#mcp-credentials) for the recommended way to define them.

### create-multi-repo-skills
- **Description:** Collects all skills from `.agents/skills/` across sub-repos, copies them into a unified root `.agents/skills/` folder, and creates `.claude/skills/` symlinks pointing into it.
- **Usage:**
  ```text
  /create-multi-repo-skills
  ```

## MCP credentials

MCP configuration files can be committed if they reference credentials as environment
variables instead of containing them. The recommended layout for each repository is:

| File | Committed | Content |
|---|---|---|
| `.mcp.json`, `.codex/config.toml` | yes | references to variables, never their values |
| `.env.mcp.example` | yes | the variables to define |
| `.env.mcp` | no, add it to `.gitignore` | the values |
| `.envrc` | yes | loads `.env.mcp` with [direnv](https://direnv.net) |

The `.envrc` of a repository:

```sh
watch_file .env.mcp
if [ -f .env.mcp ]; then dotenv .env.mcp; fi
```

In a workspace, `create-multi-repo-mcp-config` creates a root `.envrc` that loads the
`.env.mcp` of every repository. Read it, then run `direnv allow` once.

- Give the variables names specific to the project, such as `MYAPP_MCP_TOKEN` rather than
  `API_KEY`: in a workspace they all share one environment.
- Do not reuse the names in the `.env` of Docker Compose: the shell wins over that file.
- Start the agent from a terminal in the folder: an IDE extension may not get the variables.

The layout is optional. Without it the skill still lists the variables, and you can define
them however you prefer.

## Skills reference

- [AGENTS.md standard](https://agents.md/)
- [Claude Code skills](https://code.claude.com/docs/en/skills)
- [Customize AI responses in VS Code](https://code.visualstudio.com/docs/copilot/customization/overview)

## Tests

The scripts behind the skills have a test suite. It builds throwaway workspaces in a temp
directory, so it never writes inside the repository:

```bash
# Run everything, or filter by test name
tests/run-tests.sh
tests/run-tests.sh mcp
```

`tests/run-tests.sh` holds the harness — workspace setup, fixtures, assertions — and sources
one file of cases per skill from `tests/cases/`.

## Test assets

The `test-repo-1` and `test-repo-2` folders are a hand-made multi-repo workspace: run the
skills from the repository root to see them work end to end. Everything they generate at
the root is git-ignored.

## Contributing

Open issues and merge requests on [GitLab](https://gitlab.com/xmenu/multi-repo-skills). The
[GitHub repository](https://github.com/xMenuDev/multi-repo-skills) is a read-only mirror.

## License

[MIT](LICENSE)
