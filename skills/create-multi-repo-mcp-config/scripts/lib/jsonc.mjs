// A reader for the JSON dialect VS Code accepts in `.vscode/mcp.json`: line and block
// comments, and trailing commas. Node has no JSONC parser, and the published ones are
// bigger than this file — which matters because a skill is copied to the user's machine
// as-is, with no install step, so every line here is a line they can read before running it.
//
// Comments are cut out rather than collected: this exists to read a config, not to rewrite
// one. `hadComments` lets the caller warn that a rewrite of that file would lose them.

/**
 * Parse text as JSONC.
 *
 * @param {string} text
 * @returns {{value: unknown, hadComments: boolean}}
 * @throws {SyntaxError} for anything JSON.parse would reject once comments and trailing
 *   commas are gone.
 */
export function parse(text) {
  // A byte-order mark is legal in a file a Windows editor wrote, and JSON.parse rejects it.
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1)
  const out = []
  let inString = false
  let quote = ''
  let hadComments = false

  for (let i = 0; i < text.length; i++) {
    const c = text[i]

    if (inString) {
      out.push(c)
      if (c === '\\') out.push(text[++i] ?? '')
      else if (c === quote) inString = false
      continue
    }

    if (c === '"' || c === "'") {
      inString = true
      quote = c
      out.push(c)
      continue
    }

    // A line comment ends at a carriage return as well: that is where it ends in
    // JavaScript, and a file may well use CR line endings.
    if (c === '/' && text[i + 1] === '/') {
      while (i < text.length && text[i] !== '\n' && text[i] !== '\r') i++
      out.push('\n')
      hadComments = true
      continue
    }

    if (c === '/' && text[i + 1] === '*') {
      const end = text.indexOf('*/', i + 2)
      // Swallowing an unterminated comment to the end of the file would turn a broken
      // file into a valid-looking one, and the caller would then overwrite it.
      if (end === -1) throw new SyntaxError('Unterminated block comment')
      i = end + 1
      out.push(' ')
      hadComments = true
      continue
    }

    // A closing bracket makes the comma before it trailing: walk back over the whitespace
    // already emitted and blank it out.
    if (c === '}' || c === ']') {
      let j = out.length - 1
      while (j >= 0 && /\s/.test(out[j])) j--
      if (j >= 0 && out[j] === ',') out[j] = ' '
    }

    out.push(c)
  }

  // Only real comments are reported: a file whose sole cleanup was a trailing comma loses
  // nothing in a rewrite.
  return { value: JSON.parse(out.join('')), hadComments }
}
