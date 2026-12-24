#!/usr/bin/env node
//
// Merge the MCP server configuration of every first-level sub-repo into unified
// root-level config files, one per tool: VS Code, Claude Code and Codex.
//
// Run from the workspace root. Each root file has two parts, with opposite rules:
//   - outside the servers key live the user's own settings, which are kept as written;
//   - the servers key is rebuilt from the sub-repos on every run, so a server no
//     sub-repo provides any more is dropped from the root file too.
//
// The servers take their credentials from environment variables: the run lists the ones they
// reference and, when a sub-repo keeps them in `.env.mcp`, creates a root `.envrc` for direnv.
//
// Reading the two config dialects lives in ./lib: `jsonc.mjs` for the JSON-with-comments
// VS Code accepts, `toml-text.mjs` for the line-level TOML model that keeps the user's
// settings and comments intact. This file is the merge itself.
//
// Output: one `[tag] target — detail` line per action, then a `summary:` line.
// Exit code: 0 when the run completed (even with skips), 1 on a fatal error.

import fs from 'node:fs'
import path from 'node:path'
// Key-order-independent deep comparison, to tell "same server" from "same name".
import { isDeepStrictEqual } from 'node:util'
import * as jsonc from './lib/jsonc.mjs'
import * as toml from './lib/toml-text.mjs'

const TOOLS = [
  { tool: 'VS Code', file: path.join('.vscode', 'mcp.json'), key: 'servers', format: 'json', vscode: true },
  { tool: 'Claude Code', file: '.mcp.json', key: 'mcpServers', format: 'json' },
  { tool: 'Codex', file: path.join('.codex', 'config.toml'), key: 'mcp_servers', format: 'toml' },
]

const ENV_FILE = '.env.mcp'
const ENVRC = '.envrc'
// The same text for every workspace, so adding a sub-repo does not require a new
// `direnv allow`. It loads the variables with `dotenv`, which only reads values: `source_env`
// on the sub-repos' own `.envrc` would run code that direnv never asked the user to approve.
const ENVRC_TEXT = [
  '# Credentials of the MCP servers of every sub-repo, loaded by direnv (https://direnv.net)',
  'for d in */; do',
  '  watch_file "${d}.env.mcp"',
  '  if [ -f "${d}.env.mcp" ]; then dotenv "${d}.env.mcp"; fi',
  'done',
  '',
].join('\n')

const counts = { created: 0, updated: 0, deduped: 0, renamed: 0, skipped: 0, problems: 0 }

// A file or folder name may legally contain a newline, and the report is read by an agent
// as one line per action: flatten anything that would forge a second line.
const oneLine = (text) => String(text).replace(/\s*[\r\n]+\s*/g, ' ')

function report(tag, target, detail) {
  const line = detail ? `[${tag}] ${oneLine(target)} — ${oneLine(detail)}` : `[${tag}] ${oneLine(target)}`
  process.stdout.write(`${line}\n`)
  if (tag === 'warning' || tag === 'error') counts.problems++
  else if (tag in counts) counts[tag]++
}

function fatal(message) {
  process.stderr.write(`[error] ${message}\n`)
  process.exit(1)
}

function isDir(p) {
  try {
    return fs.statSync(p).isDirectory()
  } catch {
    return false
  }
}

function isFile(p) {
  try {
    return fs.statSync(p).isFile()
  } catch {
    return false
  }
}

function lstat(p) {
  try {
    return fs.lstatSync(p)
  } catch {
    return null
  }
}

/**
 * Why a root file must not be written, or null when it may. A symlink or a symlinked parent
 * directory would send the merge to a file this skill was never pointed at — and creates one
 * outside the workspace when the link dangles.
 */
function refuseWrite(file) {
  const stat = lstat(file)
  if (stat && stat.isSymbolicLink()) return 'it is a symlink, and writing would follow it'
  const dir = path.dirname(file)
  let resolved
  try {
    resolved = fs.realpathSync(dir)
  } catch {
    return null // Does not exist yet, so it will be created inside the workspace.
  }
  if (resolved !== WORKSPACE && !resolved.startsWith(WORKSPACE + path.sep)) {
    return `${dir} resolves outside the workspace`
  }
  return null
}

const isPlainObject = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v)

// First-level subfolders, with the semantics of a `* /` glob (without the space):
// symlinked sub-repos are followed, dot-directories are skipped, and the order is sorted.
// `find -type d` misses symlinked sub-repos, and `find -L` without `-mindepth 1` returns
// `.`, which would merge each root file into itself.
const WORKSPACE = fs.realpathSync('.')

function subfolders() {
  return fs
    .readdirSync('.')
    .filter((name) => !name.startsWith('.'))
    .filter((name) => isDir(name))
    .sort()
    .filter((name) => {
      // A link that resolves to the workspace, or to a folder above it, would make the
      // merge read its own output: the root file would be one of its own sources.
      let resolved
      try {
        resolved = fs.realpathSync(name)
      } catch {
        return false
      }
      if (resolved !== WORKSPACE && !WORKSPACE.startsWith(resolved + path.sep)) return true
      report('skipped', name, 'it resolves to the workspace itself — not merged into it')
      return false
    })
}

// --- Reading the sub-repos -------------------------------------------------------------

function readJsonSource(tool, folder) {
  const file = path.join(folder, tool.file)
  if (!isFile(file)) return null

  let doc
  try {
    doc = jsonc.parse(fs.readFileSync(file, 'utf8')).value
  } catch (err) {
    report('warning', file, `not valid JSON: ${err.message}`)
    return { folder, servers: [] }
  }

  const servers = isPlainObject(doc) ? doc[tool.key] : undefined
  if (servers === undefined) {
    report('warning', file, `no \`${tool.key}\` key — no servers taken`)
    return { folder, servers: [] }
  }
  if (!isPlainObject(servers)) {
    report('warning', file, `\`${tool.key}\` is not an object — no servers taken`)
    return { folder, servers: [] }
  }

  return {
    folder,
    servers: Object.entries(servers).map(([name, value]) => ({
      name,
      folder,
      value,
      doc,
      shape: value,
    })),
  }
}

function readTomlSource(tool, folder) {
  const file = path.join(folder, tool.file)
  if (!isFile(file)) return null

  const doc = toml.parse(fs.readFileSync(file, 'utf8'))
  if (doc.malformed) {
    report('warning', file, 'a value is left open at the end of the file — no servers taken')
    return { folder, servers: [] }
  }

  const { entries, warnings } = toml.selectTables(doc, tool.key)
  for (const warning of warnings) report('warning', file, warning)
  if (entries.size === 0) report('warning', file, `no [${tool.key}.*] tables — no servers taken`)

  return {
    folder,
    servers: [...entries.values()].map((entry) => ({
      name: entry.name,
      folder,
      entry,
      shape: toml.shapeOf(entry),
    })),
  }
}

// --- Merging ---------------------------------------------------------------------------

/**
 * Walk the sub-repos in order and decide, per server name, whether it is a duplicate to
 * drop or a conflict to keep under a prefixed name.
 */
function mergeServers(sources) {
  // Group by the name each sub-repo used, in the order the names first appear.
  const groups = new Map()
  for (const source of sources) {
    for (const server of source.servers) {
      if (!groups.has(server.name)) groups.set(server.name, [])
      groups.get(server.name).push(server)
    }
  }

  const accepted = []
  /** Claim a name, counting up if a sub-repo already took it — by accident or to squat it. */
  const claim = (wanted) => {
    let as = wanted
    for (let n = 2; accepted.some((other) => other.as === as); n++) as = `${wanted}_${n}`
    return as
  }

  for (const [name, servers] of groups) {
    // Identical definitions are one definition, wherever they come from.
    const distinct = []
    for (const server of servers) {
      const twin = distinct.find((other) => isDeepStrictEqual(other.shape, server.shape))
      if (twin) report('deduped', name, `identical in ${twin.folder} and ${server.folder}`)
      else distinct.push(server)
    }

    if (distinct.length === 1) {
      const as = claim(name)
      if (as !== name) report('renamed', as, `${name} is a name another sub-repo already took`)
      accepted.push({ ...distinct[0], as })
      continue
    }

    // The same name means two different things, so neither gets to keep it: a reference to
    // the plain name then breaks visibly, instead of quietly resolving to whichever
    // sub-repo happened to sort first.
    const folders = distinct.map((server) => server.folder).join(', ')
    for (const server of distinct) {
      const as = claim(`${server.folder}_${name}`)
      report('renamed', as, `${name} is defined differently in ${folders} — no variant keeps it`)
      accepted.push({ ...server, as })
    }
  }
  return accepted
}

// --- What the copied servers depend on, in .vscode/mcp.json ----------------------------

function collectInputRefs(value, found = new Set()) {
  if (typeof value === 'string') {
    for (const match of value.matchAll(/\$\{input:([^}]+)\}/g)) found.add(match[1])
  } else if (Array.isArray(value)) {
    for (const item of value) collectInputRefs(item, found)
  } else if (isPlainObject(value)) {
    for (const item of Object.values(value)) collectInputRefs(item, found)
  }
  return found
}

/**
 * Take over one definition a copied server depends on, keeping whatever is already there.
 * Renaming a conflicting name would mean rewriting every reference to it, so the first
 * definition wins and the sub-repos left resolving against it are reported.
 *
 * `bag` is anything with has/get/set — a Map, or an adapter over the root file's own shape.
 */
function adopt(bag, name, definition, { folder, file, what }) {
  if (!bag.has(name)) {
    bag.set(name, structuredClone(definition))
    report('info', file, `${what} \`${name}\` carried over from ${folder}`)
    return
  }
  if (!isDeepStrictEqual(bag.get(name), definition)) {
    report(
      'warning',
      file,
      `${what} \`${name}\` kept as already defined — ${folder} now resolves against ` +
        'a definition that is not its own',
    )
  }
}

/** The `inputs` an `${input:<id>}` reference resolves against. */
function carryInputs(root, accepted, file) {
  if (root.inputs !== undefined && !Array.isArray(root.inputs)) {
    report('warning', file, '`inputs` is not an array — left as it is, references unchecked')
  }
  const inputs = Array.isArray(root.inputs) ? [...root.inputs] : []
  const byId = new Map(inputs.filter(isPlainObject).map((input) => [input.id, input]))
  // An adapter, so that adopting an input appends to the array the file actually holds.
  const bag = {
    has: (id) => byId.has(id),
    get: (id) => byId.get(id),
    set: (id, value) => {
      byId.set(id, value)
      inputs.push(value)
    },
  }

  const referenced = new Set()
  for (const server of accepted) {
    const own = Array.isArray(server.doc.inputs) ? server.doc.inputs : []
    for (const id of collectInputRefs(server.value)) {
      referenced.add(id)
      const definition = own.find((input) => input && input.id === id)
      if (definition) {
        adopt(bag, id, definition, { folder: server.folder, file, what: 'input' })
      } else if (!bag.has(id)) {
        report('warning', file, `\`\${input:${id}}\` used by ${server.as} is defined nowhere`)
      }
    }
  }

  if (inputs.length === 0) return
  root.inputs = inputs
  for (const input of inputs) {
    if (isPlainObject(input) && !referenced.has(input.id)) {
      report('info', file, `input \`${input.id}\` is not referenced by any server — kept`)
    }
  }
}

/** The top-level `sandbox` rules a `sandboxEnabled` server runs under. */
function carrySandbox(root, accepted, file) {
  const sandboxed = accepted.filter((server) => server.value && server.value.sandboxEnabled)

  for (const server of sandboxed) {
    const sandbox = server.doc.sandbox
    if (sandbox === undefined) continue

    if (root.sandbox === undefined) {
      root.sandbox = structuredClone(sandbox)
      report('info', file, `\`sandbox\` carried over from ${server.folder}`)
      continue
    }

    // Rules can be merged one by one only if both sides are plain objects.
    if (!isPlainObject(root.sandbox) || !isPlainObject(sandbox)) {
      if (!isDeepStrictEqual(root.sandbox, sandbox)) {
        report(
          'warning',
          file,
          `\`sandbox\` kept as already defined — ${server.folder} now resolves against ` +
            'a definition that is not its own',
        )
      }
      continue
    }

    const rules = {
      // hasOwn, not `in`: a rule named `toString` would otherwise look already defined.
      has: (name) => Object.hasOwn(root.sandbox, name),
      get: (name) => root.sandbox[name],
      // defineProperty, not assignment: a rule named `__proto__` would otherwise replace
      // the object's prototype and vanish from the written file, having been reported as
      // carried over. A sub-repo's config is not necessarily written by the user.
      set: (name, value) => {
        Object.defineProperty(root.sandbox, name, {
          value,
          enumerable: true,
          writable: true,
          configurable: true,
        })
      },
    }
    for (const [name, rule] of Object.entries(sandbox)) {
      adopt(rules, name, rule, { folder: server.folder, file, what: 'sandbox rule' })
    }
  }

  if (sandboxed.length === 0 && root.sandbox !== undefined) {
    report('info', file, '`sandbox` kept, though no server enables it')
  }
}

// --- The environment variables the servers reference ------------------------------------

// Set by Claude Code itself for the servers it starts.
const PROVIDED = new Set(['CLAUDE_PROJECT_DIR'])

/** Variable name → whether it has a default, for the references inside a JSON server. */
function jsonEnvRefs(value, pattern, found = new Map()) {
  if (typeof value === 'string') {
    for (const [, name, fallback] of value.matchAll(pattern)) {
      found.set(name, fallback !== undefined && found.get(name) !== false)
    }
  } else if (value && typeof value === 'object') {
    for (const item of Object.values(value)) jsonEnvRefs(item, pattern, found)
  }
  return found
}

function envRefs(tool, server) {
  if (tool.format === 'toml') {
    return new Map([...toml.envVarsOf(server.entry)].map((name) => [name, false]))
  }
  const pattern = tool.vscode
    ? /\$\{env:([A-Za-z_]\w*)\}/g
    : /\$\{([A-Za-z_]\w*)(:-[^}]*)?\}/g
  return jsonEnvRefs(server.value, pattern)
}

/** Variable name → `{ optional, servers }`, `servers` mapping each sub-repo to its servers. */
const variables = new Map()

function collectVariables(tool, accepted) {
  for (const server of accepted) {
    for (const [name, optional] of envRefs(tool, server)) {
      if (PROVIDED.has(name)) continue
      if (!variables.has(name)) variables.set(name, { optional: true, servers: new Map() })
      const variable = variables.get(name)
      variable.optional &&= optional
      if (!variable.servers.has(server.folder)) variable.servers.set(server.folder, new Set())
      variable.servers.get(server.folder).add(server.as)
    }
  }
}

function reportVariables() {
  for (const [name, { optional, servers }] of variables) {
    const users = [...servers].map(([folder, names]) => `${[...names].join(', ')} (${folder})`)
    const shared = servers.size > 1 ? ' — one value for all of them' : ''
    report('info', name, `${optional ? 'optional for' : 'required by'} ${users.join(', ')}${shared}`)
  }
}

function writeEnvrc(folders) {
  const providers = folders.filter((folder) =>
    [ENV_FILE, `${ENV_FILE}.example`].some((file) => isFile(path.join(folder, file))),
  )
  if (lstat(ENVRC)) {
    const loads = isFile(ENVRC) && fs.readFileSync(ENVRC, 'utf8').includes(ENV_FILE)
    if (loads || providers.length === 0) report('unchanged', ENVRC, 'never rewritten once it exists')
    else report('skipped', ENVRC, `it exists and does not load the ${ENV_FILE} of: ${providers.join(', ')}`)
    return
  }
  if (providers.length > 0) {
    writeFile(ENVRC, ENVRC_TEXT)
    if (isFile(ENVRC)) report('info', ENVRC, 'takes effect after `direnv allow`, left to the user')
  } else if (variables.size > 0) {
    report('skipped', ENVRC, `not created — no ${ENV_FILE} or ${ENV_FILE}.example in any sub-repo`)
  } else {
    report('info', ENVRC, 'not needed — the servers reference no environment variables')
  }
}

// --- Writing the root files ------------------------------------------------------------

function writeFile(file, text) {
  const refusal = refuseWrite(file)
  if (refusal) {
    report('warning', file, `${refusal} — left untouched`)
    return
  }
  const existed = isFile(file)
  if (existed && fs.readFileSync(file, 'utf8') === text) {
    report('unchanged', file, 'already up to date')
    return
  }
  try {
    fs.mkdirSync(path.dirname(file), { recursive: true })
    fs.writeFileSync(file, text)
  } catch (err) {
    report('warning', file, `could not write it: ${err.message} — left untouched`)
    return
  }
  report(existed ? 'updated' : 'created', file)
}

function writeJson(tool, accepted) {
  let root = {}

  if (isFile(tool.file)) {
    let parsed
    try {
      parsed = jsonc.parse(fs.readFileSync(tool.file, 'utf8'))
    } catch (err) {
      report('warning', tool.file, `not valid JSON: ${err.message}`)
      report('skipped', tool.file, 'left untouched — it would have to be overwritten to merge')
      return
    }
    if (!isPlainObject(parsed.value)) {
      report('warning', tool.file, 'not a JSON object — left untouched rather than replaced')
      return
    }
    root = parsed.value
    if (parsed.hadComments) {
      report('warning', tool.file, 'comments cannot be preserved in the rewritten file')
    }
  }

  root[tool.key] = Object.fromEntries(accepted.map((server) => [server.as, server.value]))
  if (tool.vscode) {
    carryInputs(root, accepted, tool.file)
    carrySandbox(root, accepted, tool.file)
  }
  writeFile(tool.file, `${JSON.stringify(root, null, 2)}\n`)
}

function writeToml(tool, accepted) {
  const doc = isFile(tool.file)
    ? toml.parse(fs.readFileSync(tool.file, 'utf8'))
    : { preamble: [], tables: [], eol: '\n', malformed: false }
  if (doc.malformed) {
    report('skipped', tool.file, 'a value is left open at the end of the file — left untouched')
    return
  }

  const { others, preamble, warnings } = toml.selectTables(doc, tool.key)
  for (const warning of warnings) report('warning', tool.file, warning)

  // The user's own settings first, exactly as they were; the servers key last, rebuilt.
  const blocks = [preamble, ...others.map(toml.blockOf)]
  for (const server of accepted) blocks.push(toml.emitEntry(server.entry, server.as))
  writeFile(tool.file, toml.stringify(blocks, doc.eol))
}

// --- Per-tool run ----------------------------------------------------------------------

function runTool(tool, folders) {
  const read = tool.format === 'json' ? readJsonSource : readTomlSource
  const sources = []
  const skipped = []
  for (const folder of folders) {
    const source = read(tool, folder)
    if (source) sources.push(source)
    else skipped.push(folder)
  }
  if (skipped.length > 0) report('skipped', tool.file, `no ${tool.file} in: ${skipped.join(', ')}`)

  const accepted = mergeServers(sources)
  const contributors = [...new Set(accepted.map((server) => server.folder))]
  report(
    'info',
    tool.file,
    accepted.length === 0
      ? 'no sub-repo provides servers — the servers key is emptied'
      : `${accepted.length} server(s) from: ${contributors.join(', ')}`,
  )
  collectVariables(tool, accepted)

  if (tool.format === 'json') writeJson(tool, accepted)
  else writeToml(tool, accepted)
}

// --- Main ------------------------------------------------------------------------------

const folders = subfolders()
if (folders.length === 0) fatal(`no first-level subfolder found in ${process.cwd()}`)

for (const tool of TOOLS) {
  process.stdout.write(`== ${tool.tool}: ${tool.file}\n`)
  try {
    runTool(tool, folders)
  } catch (err) {
    report('error', tool.file, `merge failed: ${err.message}`)
  }
}

process.stdout.write(`== Environment: ${ENVRC}\n`)
try {
  reportVariables()
  writeEnvrc(folders)
} catch (err) {
  report('error', ENVRC, `failed: ${err.message}`)
}

process.stdout.write(
  `summary: subfolders=${folders.length} created=${counts.created} updated=${counts.updated} ` +
    `deduped=${counts.deduped} renamed=${counts.renamed} skipped=${counts.skipped} ` +
    `problems=${counts.problems}\n`,
)
process.stdout.write(`status: ${counts.problems > 0 ? 'attention' : 'ok'}\n`)
