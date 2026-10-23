#!/usr/bin/env node
//
// Merge the AGENTS.md of every first-level sub-repo into a unified root-level AGENTS.md,
// used as memory by AI coding agents.
//
// Run from the workspace root. The root file is rebuilt from the sub-repos on every run:
// anything it already contained is discarded.
//
// Nothing in a sub-repo's file is rewritten. Paths and commands were written to be read
// from inside that sub-repo, and rewriting them means guessing which words are paths and
// which are commands — a guess that misses as often as it fires, and that leaves prose
// half-corrected around it. Each block states the rule instead, once, in its own heading.
//
// Output: one `[tag] target — detail` line per action, then a `summary:` line.
// Exit code: 0 when the run completed (even with skips), 1 on a fatal error.

import fs from 'node:fs'
import path from 'node:path'

const MEMORY = 'AGENTS.md'

const counts = { merged: 0, skipped: 0, problems: 0 }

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

// First-level subfolders, with the semantics of a `* /` glob (without the space):
// symlinked sub-repos are followed, dot-directories are skipped, and the order is sorted.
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

/**
 * Shift every ATX heading one level deeper, so the sub-repo content sits under the
 * `# {folder}` heading added by the merge. Fenced blocks are left alone: a `#` in there
 * is a shell comment, not a heading.
 */
function shiftHeadings(lines, folder) {
  let fence = null
  return lines.map((line) => {
    const fenceMark = /^ {0,3}(`{3,}|~{3,})/.exec(line)
    if (fenceMark) {
      const mark = fenceMark[1]
      if (!fence) {
        fence = mark[0].repeat(mark.length)
      } else if (mark[0] === fence[0] && mark.length >= fence.length) {
        fence = null
      }
      return line
    }
    if (fence) return line
    const heading = /^(#{1,6})(\s|$)/.exec(line)
    if (!heading) return line
    if (heading[1].length === 6) {
      report('warning', folder, `\`${line.trim()}\` is already at level 6 — not shifted deeper`)
      return line
    }
    return `#${line}`
  })
}

/** What the merged file says, before any block, about the workspace as a whole. */
const INTRO =
  'This workspace groups related repositories, each in its own folder: a change in one can ' +
  'affect the others. Each top-level section below holds the instructions for the folder ' +
  'named in its heading. This file is generated from the AGENTS.md in each folder: to ' +
  "change a folder's instructions, edit that folder's AGENTS.md, never this file, then " +
  'regenerate this file with the `create-multi-repo-memory` skill.'

/** What every sub-repo block says about how to read the content that follows it. */
function convention(folder) {
  return (
    `Everything in this section is relative to \`${folder}/\`: read every path as if it ` +
    `were prefixed with that folder, and run every command from inside it.`
  )
}

// --- Merge -----------------------------------------------------------------------------

/** @type {string[]} */
const out = [INTRO]
/** @type {{folder: string, from: number, to: number}[]} */
const blocks = []
let examined = 0

for (const folder of subfolders()) {
  examined++
  const src = path.join(folder, MEMORY)
  if (!fs.existsSync(src) || !fs.statSync(src).isFile()) {
    report('skipped', folder, `no ${MEMORY}`)
    continue
  }
  let content
  try {
    content = fs.readFileSync(src, 'utf8')
  } catch (err) {
    report('error', src, `cannot read: ${err.message}`)
    continue
  }
  const body = shiftHeadings(content.replace(/\r\n/g, '\n').replace(/\s+$/, '').split('\n'), folder)
  out.push('')
  const from = out.length + 1
  out.push(`# \`${folder}\``, '', convention(folder), '', ...body)
  blocks.push({ folder, from, to: out.length })
  report('merged', folder, `${MEMORY} lines ${from}-${out.length}`)
}

// Writing follows a symlink, so a root `AGENTS.md` that is one would send the merged file
// wherever it points — and create a file there when it dangles.
function isSymlink(p) {
  try {
    return fs.lstatSync(p).isSymbolicLink()
  } catch {
    return false
  }
}

if (blocks.length === 0) {
  report('warning', MEMORY, 'no sub-repo provides an AGENTS.md — nothing written')
} else if (isSymlink(MEMORY)) {
  report('warning', MEMORY, 'it is a symlink, and writing would follow it — left untouched')
} else {
  const existed = fs.existsSync(MEMORY)
  try {
    fs.writeFileSync(MEMORY, `${out.join('\n')}\n`)
  } catch (err) {
    fatal(`cannot write ${MEMORY}: ${err.message}`)
  }
  report(existed ? 'updated' : 'created', MEMORY, `${blocks.length} sub-repo block(s)`)
}

process.stdout.write(
  `summary: subfolders=${examined} merged=${counts.merged} ` +
    `skipped=${counts.skipped} problems=${counts.problems}\n`,
)
process.stdout.write(`status: ${counts.problems > 0 ? 'attention' : 'ok'}\n`)
