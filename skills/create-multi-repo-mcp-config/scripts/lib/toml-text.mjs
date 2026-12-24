// A line-level model of a TOML document, for rewriting one table family while leaving the
// rest of the file exactly as its author wrote it.
//
// This is deliberately NOT a TOML parser: it never decodes a value. Every published JS
// parser produces plain objects and re-serializes from them, which throws away comments,
// key order and spacing — and in `.codex/config.toml` everything outside `mcp_servers` is
// the user's own configuration, so losing their comments is not an acceptable side effect
// of adding a server. Working on lines keeps them byte for byte, and keeps this small
// enough to read.
//
// What it does understand is where a value ends, so that a `[bracketed]` line inside a
// multi-line array or a `"""` string is never mistaken for a table header.
//
// Nothing here prints or exits: warnings come back as strings for the caller to report.

/** A line that opens a table, e.g. `[mcp_servers.api]` or `[[a.b]]`, with its comment. */
const HEADER = /^[ \t]*(\[\[?)([^\n]*?)(\]\]?)[ \t]*(#.*)?$/

/**
 * Advance the reader state across one line: `open` counts brackets and braces left
 * unclosed, `multiline` holds the delimiter of an open `"""` or `'''` string, and
 * `comment` is where this line's comment starts, or -1.
 */
function scanLine(line, state) {
  let i = 0
  state.comment = -1

  while (i < line.length) {
    if (state.multiline) {
      const end = line.indexOf(state.multiline, i)
      if (end === -1) return state
      i = end + state.multiline.length
      state.multiline = null
      continue
    }

    const c = line[i]

    if (c === '#') {
      state.comment = i
      return state
    }

    if (c === '"' || c === "'") {
      const triple = line.slice(i, i + 3)
      if (triple === '"""' || triple === "'''") {
        state.multiline = triple
        i += 3
        continue
      }
      i++
      while (i < line.length) {
        if (c === '"' && line[i] === '\\') {
          i += 2
          continue
        }
        if (line[i] === c) {
          i++
          break
        }
        i++
      }
      continue
    }

    if (c === '[' || c === '{') state.open++
    else if (c === ']' || c === '}') state.open--
    i++
  }
  return state
}

/** Split a dotted key path into its raw segments, leaving quotes in place. */
function splitPath(inner) {
  const segments = []
  let current = ''
  let quote = null

  for (let i = 0; i < inner.length; i++) {
    const c = inner[i]
    if (quote) {
      current += c
      if (quote === '"' && c === '\\') current += inner[++i] ?? ''
      else if (c === quote) quote = null
      continue
    }
    if (c === '"' || c === "'") {
      quote = c
      current += c
      continue
    }
    if (c === '.') {
      segments.push(current.trim())
      current = ''
      continue
    }
    current += c
  }
  segments.push(current.trim())
  return segments
}

/**
 * The key a `key = value` line assigns to, as raw segments, or null if the line is not an
 * assignment. The `=` is looked for outside quotes, so a quoted key containing one does not
 * cut the key short.
 */
function assignedPath(line) {
  let quote = null
  for (let i = 0; i < line.length; i++) {
    const c = line[i]
    if (quote) {
      if (quote === '"' && c === '\\') i++
      else if (c === quote) quote = null
      continue
    }
    if (c === '"' || c === "'") {
      quote = c
      continue
    }
    if (c === '#') return null
    if (c === '=') return splitPath(line.slice(0, i))
  }
  return null
}

/** The name a key segment stands for: `"api"`, `'api'` and `api` are all `api`. */
function unquote(segment) {
  const quote = segment[0]
  if (segment.length >= 2 && (quote === '"' || quote === "'") && segment.at(-1) === quote) {
    const inner = segment.slice(1, -1)
    // A literal key has no escapes; a basic key shares JSON's, so let JSON decode them.
    if (quote === "'") return inner
    try {
      return JSON.parse(segment)
    } catch {
      return inner.replace(/\\(.)/g, '$1')
    }
  }
  return segment
}

/** Spell a name as a key: bare where TOML allows it, quoted otherwise. */
export function quoteKey(key) {
  return /^[A-Za-z0-9_-]+$/.test(key) ? key : JSON.stringify(key)
}

function trimTrailingBlanks(lines) {
  const out = [...lines]
  while (out.length > 0 && out.at(-1).trim() === '') out.pop()
  return out
}

/**
 * The statements of a table body, continuation lines kept with the line that opened them
 * and comments cut off. For comparison only — spacing and value spelling are left as
 * written, so two files saying the same thing differently compare as different, which is
 * the safe direction to fail.
 */
function statements(body) {
  const out = []
  const state = { open: 0, multiline: null, comment: -1 }

  for (const line of body) {
    const continuing = state.open > 0 || state.multiline
    scanLine(line, state)
    const code = (state.comment >= 0 ? line.slice(0, state.comment) : line).trim()
    if (continuing && out.length > 0) out[out.length - 1] += `\n${code}`
    else if (code !== '') out.push(code)
  }
  return out
}

/**
 * Split a document into its preamble — the keys before any header — and its tables, with
 * every line kept as written.
 *
 * @returns {{preamble: string[], tables: object[], eol: string, malformed: boolean}}
 *   `eol` is the line ending to write back with. `malformed` means a value was still open
 *   at the end of the file: a truncated file or an unterminated string. It is the only
 *   validation done here, and enough to refuse to rewrite such a file.
 */
export function parse(text) {
  const eol = text.includes('\r\n') ? '\r\n' : '\n'
  const lines = text.replace(/\r\n/g, '\n').split('\n')
  const preamble = []
  const tables = []
  const state = { open: 0, multiline: null, comment: -1 }
  let current = null

  for (const line of lines) {
    const header = state.open === 0 && !state.multiline ? HEADER.exec(line) : null
    if (header && header[1].length === header[3].length) {
      const target = current ? current.body : preamble
      // A comment block sitting right above a header documents that table: move it along.
      const lead = []
      while (target.length > 0 && /^[ \t]*#/.test(target.at(-1))) lead.unshift(target.pop())
      const segments = splitPath(header[2])
      current = {
        raw: line,
        lead,
        body: [],
        segments,
        names: segments.map(unquote),
        arrayOfTables: header[1] === '[[',
      }
      tables.push(current)
      continue
    }
    scanLine(line, state)
    ;(current ? current.body : preamble).push(line)
  }

  return { preamble, tables, eol, malformed: state.open !== 0 || Boolean(state.multiline) }
}

/**
 * Take a document apart along one top-level key: the `[<key>.<name>]` tables become
 * entries, everything else stays aside to be written back untouched.
 *
 * @returns {{entries: Map<string, object>, others: object[], preamble: string[],
 *   warnings: string[]}}
 */
export function selectTables(doc, key) {
  const entries = new Map()
  const others = []
  const warnings = []

  // A top-level `key.name.field = value` belongs to the key even though it is not a table
  // header, so it must not survive as user content. The key is compared after unquoting, so
  // that an escaped spelling like `"mcp_servers".stale` is caught too.
  const preamble = doc.preamble.filter((line) => {
    const assigned = assignedPath(line)
    if (!assigned || unquote(assigned[0]) !== key) return true
    warnings.push(`\`${line.trim()}\` defines servers outside a table — ignored`)
    return false
  })

  for (const table of doc.tables) {
    if (table.names[0] !== key) {
      others.push(table)
      continue
    }
    if (table.arrayOfTables) {
      warnings.push(`[[${table.names.join('.')}]] is not a server definition — ignored`)
      continue
    }
    if (table.names.length === 1) {
      if (statements(table.body).length > 0) {
        warnings.push(`inline definitions under [${key}] are not supported — ignored`)
      }
      continue
    }
    const name = table.names[1]
    if (!entries.has(name)) entries.set(name, { name, main: null, subs: [] })
    const entry = entries.get(name)
    if (table.names.length === 2) entry.main = table
    else entry.subs.push(table)
  }

  return { entries, others, preamble, warnings }
}

/**
 * What an entry says, with comments, blank lines and table order taken out, so that two
 * definitions can be compared with `isDeepStrictEqual`.
 */
export function shapeOf(entry) {
  const part = (table) => ({
    path: table.names.slice(2).join('.'),
    body: statements(table.body).sort(),
  })
  return {
    main: entry.main ? part(entry.main) : null,
    subs: entry.subs.map(part).sort((a, b) => (a.path < b.path ? -1 : 1)),
  }
}

/**
 * The names of the environment variables an entry reads, through the Codex keys that take
 * variable names: `bearer_token_env_var`, `env_vars` and `env_http_headers`, the latter
 * also as a table of its own.
 */
export function envVarsOf(entry) {
  const found = new Set()
  const collect = (text, pattern) => {
    for (const match of text.matchAll(pattern)) found.add(match[1])
  }
  // Values of `key = "VAR"` pairs, and strings standing alone in an array.
  const assigned = /=\s*["']([A-Za-z_]\w*)["']/g
  const listed = /(?:[[,]|\bname\s*=)\s*["']([A-Za-z_]\w*)["']/g

  for (const table of [entry.main, ...entry.subs].filter(Boolean)) {
    for (const statement of statements(table.body)) {
      const path = assignedPath(statement.split('\n')[0])
      if (!path) continue
      const [key, ...rest] = [...table.names.slice(2), ...path.map(unquote)]
      if (key === 'bearer_token_env_var') collect(statement, assigned)
      else if (key === 'env_vars') collect(statement, listed)
      else if (key === 'env_http_headers') {
        // Inline, the first `=` opens the table: its keys and values come after it.
        collect(rest.length > 0 ? statement : statement.slice(statement.indexOf('{')), assigned)
      }
    }
  }
  return found
}

/** The lines of an entry, verbatim, under `name` — its own or a renamed one. */
export function emitEntry(entry, name) {
  const lines = []
  const renamed = name !== entry.name

  for (const table of [entry.main, ...entry.subs].filter(Boolean)) {
    if (lines.length > 0) lines.push('')
    lines.push(...table.lead)
    if (renamed) {
      const segments = [table.segments[0], quoteKey(name), ...table.segments.slice(2)]
      lines.push(`[${segments.join('.')}]`)
    } else {
      lines.push(table.raw)
    }
    lines.push(...trimTrailingBlanks(table.body))
  }
  return lines
}

/** A table's lines, ready to be written back as one block. */
export function blockOf(table) {
  return [...table.lead, table.raw, ...trimTrailingBlanks(table.body)]
}

/** Join blocks into a file: one blank line between them, one line ending at the end. */
export function stringify(blocks, eol) {
  const kept = blocks.map(trimTrailingBlanks).filter((block) => block.length > 0)
  if (kept.length === 0) return ''
  return `${kept.map((block) => block.join(eol)).join(eol + eol)}${eol}`
}
