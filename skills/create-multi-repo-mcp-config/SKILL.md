---
name: create-multi-repo-mcp-config
description: Generates unified root-level MCP server configuration files for VS Code, Claude Code and Codex by merging the configs of every first-level sub-repo in a multi-repo workspace.
disable-model-invocation: true
---

# Create Multi-Repo MCP Config

Merge the MCP server configuration of every first-level sub-repo into unified root-level
config files, one per tool:

| Tool | Source file per subfolder | Root file | Servers key | Format |
|---|---|---|---|---|
| VS Code | `.vscode/mcp.json` | `.vscode/mcp.json` | `servers` | JSON |
| Claude Code | `.mcp.json` | `.mcp.json` | `mcpServers` | JSON |
| Codex | `.codex/config.toml` | `.codex/config.toml` | `mcp_servers` | TOML |

It also lists the environment variables the servers reference and, when a sub-repo keeps them
in `.env.mcp`, creates a root `.envrc` that loads them with [direnv](https://direnv.net).

## Run

`scripts/create-multi-repo-mcp-config.mjs` does the whole job. Run it from the workspace
root — the folder containing the sub-repos — never from the skill's own directory:

```bash
node <skill-dir>/scripts/create-multi-repo-mcp-config.mjs
```

`<skill-dir>` is the directory this `SKILL.md` sits in. Do not do the work by hand and do
not reimplement it in the chat: the script is the specification.

## Permission recovery

Run the script with the workspace's ordinary permissions first. If its report says a root
file could not be written because of `EACCES`, `EPERM`, or `EROFS`, re-run the **same script**
once with the execution environment's elevated-permissions approval. Ask for that approval as
part of the command execution; do not try to create or edit the generated config manually.
This is needed when the agent sandbox exposes a configuration directory, such as `.codex/`, as
read-only even though the user has authorized the requested generated config. If the elevated
run still cannot write it, report that failure and leave the file untouched.

## What the script guarantees

Each root file has two parts, with opposite rules:

- **Outside the servers key** — the user's own settings, such as `model` and
  `approval_policy` in `.codex/config.toml`. Kept as written: the TOML file is rewritten at
  the text level, line by line, so settings and the comments documenting them survive
  verbatim. Two things are normalized rather than preserved: runs of blank lines between
  blocks become a single blank line, and the servers key is moved to the end of the file.
  Line endings follow whatever the root file already used.
- **The servers key** — rebuilt from the sub-repos on every run, so a server that no
  sub-repo provides is dropped from the root file too. In `.codex/config.toml` that covers
  `[mcp_servers.*]` tables; a `mcp_servers.name.key = value` written outside a table is
  reported and dropped rather than left behind as a stale definition.

Plus:

- Servers defined identically in more than one sub-repo are deduplicated, regardless of key
  order, of inline comments and of which sub-repo came first. Where the same name means two
  different things, every variant is kept and prefixed with its folder name,
  `{folder-name}_{server-name}`, and **none keeps the plain name**: a reference to it then
  breaks visibly, instead of quietly resolving to whichever sub-repo happened to sort first.
  Two sub-repos that spell the same server with different spacing count as differing — the
  safe direction to fail, since it keeps both rather than merging on a guess.
- In `.vscode/mcp.json`, what the copied servers depend on outside the servers key is
  carried over: the `inputs` an `${input:<id>}` reference resolves against, and the
  top-level `sandbox` rules a `sandboxEnabled` server runs under. The root's own definitions
  win, and a sub-repo left resolving against a definition that is not its own is reported —
  renaming an `id` instead would mean rewriting every reference to it.
- Source files may use comments and trailing commas, as VS Code allows; the generated JSON
  is plain, 2-space indented JSON, so comments in a *root* file cannot survive and are
  reported before being dropped.
- Safe to re-run: a root file whose content would not change is left alone and reported as
  unchanged. A root file that cannot be read is never overwritten — invalid JSON, or a TOML
  file with a value left open. TOML is not otherwise validated, so a syntax error further up
  a *source* file can be copied into the root file.
- A root file that is a symlink, whose directory resolves outside the workspace, or whose
  destination cannot be written is reported and left untouched: writing would follow the link
  out of the workspace, create a file there if it dangles, or fail because the host protects
  the directory.

## Environment variables

The recommended layout, in each sub-repo whose servers need credentials:

| File | Committed | Content |
|---|---|---|
| `.mcp.json`, `.codex/config.toml` | yes | references to variables, never their values |
| `.env.mcp.example` | yes | the variables to define |
| `.env.mcp` | no | the values |

It is a default, not a requirement. The script:

- lists every variable the merged servers reference, with the servers and sub-repos that use
  it. A variable used by several sub-repos has one value for all of them;
- creates the root `.envrc` only when a sub-repo has a `.env.mcp` or a `.env.mcp.example`. It
  loads the `.env.mcp` of every sub-repo, so it stays the same when one is added;
- never rewrites an existing `.envrc`, never copies or prints a value, and never runs
  `direnv allow`.

### When `.envrc` is reported as skipped

This is the one file you may write yourself, and only after the user confirms. An `.envrc`
may hold values too, as in `export TOKEN=...`: mask them whenever you print one, for example
with `sed -E 's/=.*/=***/'`.

1. **Not created**: variables are needed, but no sub-repo follows the layout above. Look for
   how the sub-repos load them: their `.envrc`, their `*.example` files, their README. Read
   names only: never open a file that may hold values, such as `.env` or `.env.local`.
2. Tell the user which variables are needed and what you found, and ask whether to create an
   `.envrc` or whether the variables are already defined elsewhere, such as in the shell
   profile. If you found nothing, list the variables and suggest the layout above.
3. If they want it, write an `.envrc` naming the files they confirmed:

   ```sh
   for f in repo-a/.env.mcp repo-b/.env.local; do
     watch_file "$f"
     if [ -f "$f" ]; then dotenv "$f"; fi
   done
   ```

   When such a file also holds unrelated variables, as an application's `.env` does, say that
   all of them would end up in the shell, and suggest moving the MCP ones to `.env.mcp`.
   Load files with `dotenv`, not `source_env`: the latter runs the `.envrc` of a sub-repo
   without direnv asking the user to approve it.
4. **It exists and does not load the `.env.mcp` files**: show the user these lines, the same
   the script writes, and append them only if they agree:

   ```sh
   for d in */; do
     watch_file "${d}.env.mcp"
     if [ -f "${d}.env.mcp" ]; then dotenv "${d}.env.mcp"; fi
   done
   ```

## Trust

Merging adopts the servers the sub-repos define, and an MCP server is a command the host will
run with the user's permissions. That is the point of the skill, not a flaw in it — but it
means a sub-repo the user only cloned gets a say in what the root config launches.

## Report

The script prints a `== <tool>: <file>` header per tool, one `[tag] target — detail` line
per action, then a `summary:` line and a `status:` line. Turn that into a short summary for
the user: which sub-repos contributed servers to each file, which were skipped, what was
deduplicated or renamed. Quote every `[warning]` and `[error]` line as it is — those are the
ones that need a decision. If the script exits non-zero, report the failure instead of
working around it.

Then read the servers key of each file you wrote and list, per server, the sub-repo it came
from and the command it runs. The user is being asked to trust those commands, so they have
to see them without opening the files.

Finally, list the variables the user has to define. If `.envrc` was created or changed, tell
them to read it and run `direnv allow` in the workspace root, then to start the agent from a
terminal in that folder. Never run `direnv allow` for them.
