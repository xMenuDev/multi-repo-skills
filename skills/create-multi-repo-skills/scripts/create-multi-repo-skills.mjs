#!/usr/bin/env node
//
// Merge the `.agents/skills/` folders of every first-level sub-repo into a unified
// root-level `.agents/skills/`, then create matching `.claude/skills/` symlinks.
//
// Run from the workspace root — the folder containing the sub-repos. Safe to re-run:
// entries are updated in place, never duplicated or nested, and real content at a
// destination is left untouched and reported.
//
// Output: one `[tag] target — detail` line per action, then a `summary:` line.
// Exit code: 0 when the run completed (even with skips), 1 on a fatal error.

import fs from 'node:fs'
import path from 'node:path'

const SKILLS_DIR = path.join('.agents', 'skills')
const LINKS_DIR = path.join('.claude', 'skills')

const counts = { created: 0, updated: 0, deduped: 0, renamed: 0, linked: 0, skipped: 0, problems: 0 }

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

const WORKSPACE = fs.realpathSync('.')

function lstat(p) {
  try {
    return fs.lstatSync(p)
  } catch {
    return null
  }
}

/** True for a directory or a symlink to one — the glob follows symlinks too. */
function isDir(p) {
  try {
    return fs.statSync(p).isDirectory()
  } catch {
    return false
  }
}

// First-level subfolders, with the semantics of a `* /` glob (without the space):
// symlinked sub-repos are followed, dot-directories are skipped — including the root's
// own `.agents/skills/`, which is the merge destination — and the order is sorted.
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
 * Normalize Markdown formatting that has no effect on its rendered content or instructions.
 *
 * Two trailing spaces after text can be a Markdown hard line break, so only whitespace on an
 * otherwise empty line is ignored. Other file types remain byte-for-byte comparisons.
 */
function normalizedMarkdown(p) {
  return fs
    .readFileSync(p, 'utf8')
    .replace(/\r\n/g, '\n')
    .replace(/^[ \t]+(?=\n|$)/gm, '')
}

/** Compare two skill folders, symlinks included. */
function sameTree(a, b) {
  const sa = lstat(a)
  const sb = lstat(b)
  if (!sa || !sb) return false
  if (sa.isSymbolicLink() || sb.isSymbolicLink()) {
    if (!sa.isSymbolicLink() || !sb.isSymbolicLink()) return false
    return fs.readlinkSync(a) === fs.readlinkSync(b)
  }
  if (sa.isDirectory() !== sb.isDirectory()) return false
  if (sa.isDirectory()) {
    const ea = fs.readdirSync(a).sort()
    const eb = fs.readdirSync(b).sort()
    if (ea.length !== eb.length || ea.some((name, i) => name !== eb[i])) return false
    return ea.every((name) => sameTree(path.join(a, name), path.join(b, name)))
  }
  if (path.extname(a).toLowerCase() === '.md' && path.extname(b).toLowerCase() === '.md') {
    return normalizedMarkdown(a) === normalizedMarkdown(b)
  }
  if (sa.size !== sb.size) return false
  return fs.readFileSync(a).equals(fs.readFileSync(b))
}

/**
 * The symlinks anywhere under `dir`, as paths relative to it.
 *
 * The generated tree holds real files only, and a skill that contains a symlink is not
 * copied. Two reasons, both about a sub-repo the user may have merely cloned: a link is a
 * reference to content the agent will read as part of the skill, wherever it leads; and a
 * link left in the destination is a file the next run's copy would write *through*, landing
 * on whatever it points at.
 */
function symlinksIn(dir) {
  const found = []
  const walk = (current, prefix) => {
    for (const entry of fs.readdirSync(current).sort()) {
      const p = path.join(current, entry)
      const stat = lstat(p)
      if (!stat) continue
      if (stat.isSymbolicLink()) found.push(path.join(prefix, entry))
      else if (stat.isDirectory()) walk(p, path.join(prefix, entry))
    }
  }
  walk(dir, '')
  return found
}

/** True when `p` resolves to `boundary` itself or to something inside it. */
function within(p, boundary) {
  return p === boundary || p.startsWith(boundary + path.sep)
}

/** Rewrite `name:` in the copied SKILL.md frontmatter, so the listing shows one label. */
function setSkillName(skillMd, name) {
  const text = fs.readFileSync(skillMd, 'utf8')
  const frontmatter = /^---\r?\n([\s\S]*?)\r?\n---/.exec(text)
  if (!frontmatter) {
    report('warning', skillMd, 'no frontmatter — `name:` not updated to the renamed folder')
    return
  }
  if (!/^name:[ \t]*.*$/m.test(frontmatter[1])) {
    report('warning', skillMd, 'no `name:` key in the frontmatter — not updated')
    return
  }
  const updated = frontmatter[1].replace(/^name:[ \t]*.*$/m, `name: ${name}`)
  fs.writeFileSync(skillMd, text.replace(frontmatter[1], updated))
}

// --- Step 0 – prepare the destinations -------------------------------------------------

for (const dir of [SKILLS_DIR, LINKS_DIR]) {
  // `mkdir -p` follows a symlinked `.agents` or `.claude`, so the chain is checked down to
  // its deepest existing part *before* anything is created: refusing afterwards would leave
  // a directory outside the workspace behind.
  let existing = dir
  while (lstat(existing) === null) existing = path.dirname(existing)
  let resolved = null
  try {
    resolved = fs.realpathSync(existing)
  } catch {
    fatal(`${existing} does not resolve to anything — refusing to write there`)
  }
  if (!within(resolved, WORKSPACE)) {
    fatal(`${dir} resolves outside the workspace — refusing to write there`)
  }
  try {
    fs.mkdirSync(dir, { recursive: true })
  } catch (err) {
    fatal(`cannot create ${dir}: ${err.message}`)
  }
}

// This script is often invoked from an agent sandbox. A workspace can be writable while a
// mounted `.agents` or `.claude` subdirectory is read-only, which otherwise turns every
// later per-skill mkdir into a misleading ENOENT error. Fail before discovery with the
// actionable destination and let the caller request the necessary filesystem access.
for (const dir of [SKILLS_DIR, LINKS_DIR]) {
  const probe = path.join(dir, `.create-multi-repo-skills-write-probe-${process.pid}`)
  try {
    fs.writeFileSync(probe, '')
    fs.unlinkSync(probe)
  } catch (err) {
    try {
      fs.unlinkSync(probe)
    } catch {
      // The failed probe did not leave a removable file behind.
    }
    fatal(`${dir} is not writable: ${err.code ?? err.message} — rerun with filesystem access that permits writes there`)
  }
}

// --- Step 1 – discover the skills of every sub-repo ------------------------------------

/** @type {Map<string, {folder: string, src: string}[]>} */
const groups = new Map()
let examined = 0

for (const folder of subfolders()) {
  examined++
  const dir = path.join(folder, SKILLS_DIR)
  if (!isDir(dir)) {
    report('skipped', folder, 'no .agents/skills/ folder')
    continue
  }
  let found = 0
  for (const entry of fs.readdirSync(dir).sort()) {
    const src = path.join(dir, entry)
    if (!isDir(src)) {
      report('skipped', src, 'not a directory')
      continue
    }
    if (!groups.has(entry)) groups.set(entry, [])
    groups.get(entry).push({ folder, src })
    found++
  }
  report('info', folder, `${found} skill(s) found`)
}

// --- Step 2 – resolve same-name skills across sub-repos --------------------------------

/** @type {{name: string, src: string, folder: string, renamedFrom?: string}[]} */
const resolved = []

/** Claim a folder name, counting up if another skill already took it. */
const claim = (wanted) => {
  let name = wanted
  for (let n = 2; resolved.some((other) => other.name === name); n++) name = `${wanted}_${n}`
  return name
}

for (const [name, sources] of [...groups.entries()].sort(([a], [b]) => (a < b ? -1 : 1))) {
  // Identical copies are one skill, wherever they come from — including when a third
  // sub-repo disagrees with them.
  const distinct = []
  for (const source of sources) {
    const twin = distinct.find((other) => sameTree(other.src, source.src))
    if (twin) report('deduped', name, `identical in ${twin.folder} and ${source.folder}`)
    else distinct.push(source)
  }

  if (distinct.length === 1) {
    const claimed = claim(name)
    if (claimed !== name) report('renamed', claimed, `${name} is a name another skill took`)
    resolved.push({
      name: claimed,
      src: distinct[0].src,
      folder: distinct[0].folder,
      renamedFrom: claimed === name ? undefined : name,
    })
    continue
  }

  // The same name means two different skills, so neither keeps it: a listing showing one
  // `shared` would hide the fact that the sub-repos disagree about what it is.
  const folders = distinct.map((source) => source.folder).join(', ')
  for (const source of distinct) {
    const renamed = claim(`${source.folder}_${name}`)
    report('renamed', renamed, `${name} differs between ${folders} — kept as a variant`)
    resolved.push({ name: renamed, src: source.src, folder: source.folder, renamedFrom: name })
  }
}

// --- Step 3 – copy the resolved skills to the root ------------------------------------

/** @type {string[]} */
const copied = []

for (const skill of resolved) {
  const dest = path.join(SKILLS_DIR, skill.name)
  const existing = lstat(dest)
  // A symlink here would make the copy write outside the generated tree.
  if (existing && (existing.isSymbolicLink() || !existing.isDirectory())) {
    report('skipped', dest, `exists and is not a real directory — left untouched`)
    continue
  }
  // The source is resolved first, so a skill folder that is itself a symlink is followed —
  // but only as far as its own sub-repo.
  let source
  try {
    source = fs.realpathSync(skill.src)
  } catch (err) {
    report('error', dest, `cannot resolve ${skill.src}: ${err.message}`)
    continue
  }
  if (!within(source, fs.realpathSync(skill.folder))) {
    report('warning', dest, `${skill.src} resolves outside ${skill.folder} — not copied`)
    continue
  }
  const sourceLinks = symlinksIn(source)
  if (sourceLinks.length > 0) {
    report('warning', dest, `${skill.src} contains symlink(s): ${sourceLinks.join(', ')} — not copied`)
    continue
  }
  if (existing) {
    const destLinks = symlinksIn(dest)
    if (destLinks.length > 0) {
      report('warning', dest, `contains symlink(s): ${destLinks.join(', ')} — left untouched`)
      continue
    }
  }
  try {
    fs.mkdirSync(dest, { recursive: true })
    fs.cpSync(source, dest, { recursive: true, force: true })
  } catch (err) {
    report('error', dest, `copy from ${skill.src} failed: ${err.message}`)
    continue
  }
  // The copy overwrites SKILL.md, so a renamed variant is re-patched on every run.
  const skillMd = path.join(dest, 'SKILL.md')
  if (!fs.existsSync(skillMd)) {
    report('warning', dest, 'no SKILL.md after the copy — not linked')
    continue
  }
  if (skill.renamedFrom) setSkillName(skillMd, skill.name)
  report(existing ? 'updated' : 'created', dest, `from ${skill.src}`)
  copied.push(skill.name)
}

// --- Step 4 – link the copied skills from .claude/skills ------------------------------

for (const name of copied) {
  const link = path.join(LINKS_DIR, name)
  const target = path.join('..', '..', SKILLS_DIR, name)
  const existing = lstat(link)
  if (existing && !existing.isSymbolicLink()) {
    report('skipped', link, 'exists and is not a symlink — left untouched')
    continue
  }
  try {
    if (existing) fs.unlinkSync(link)
    fs.symlinkSync(target, link, 'dir')
  } catch (err) {
    report('error', link, `symlink to ${target} failed: ${err.message}`)
    continue
  }
  if (!fs.existsSync(link)) {
    report('warning', link, `-> ${target} (broken: does not resolve)`)
    continue
  }
  report('linked', link, `-> ${target}`)
}

// --- Summary --------------------------------------------------------------------------

process.stdout.write(
  `summary: subfolders=${examined} created=${counts.created} updated=${counts.updated} ` +
    `deduped=${counts.deduped} renamed=${counts.renamed} linked=${counts.linked} ` +
    `skipped=${counts.skipped} problems=${counts.problems}\n`,
)
process.stdout.write(`status: ${counts.problems > 0 ? 'attention' : 'ok'}\n`)
