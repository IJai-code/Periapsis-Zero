#!/usr/bin/env node
/**
 * Splits the web game's exported pack in two, so the first play starts
 * after a third of the download.
 *
 *   node scripts/godot-split-pack.mjs [build/play] [stamp]
 *
 * 1. Plays the title and the whole Prologue (Wren's last night) headless with
 *    --verbose and records every file the engine loads (the first minutes
 *    of the game, exactly).
 * 2. First pack (index.pck): those files, all code, scenes, import maps
 *    and fonts, every other file under 24 KB (a safety margin), and
 *    later_pack.cfg naming the second.
 * 3. Second pack (later-<stamp>.pck): everything else. Flow streams it in
 *    the background from the title on, and Flow.go() waits for it before
 *    any scene but the title and the Prologue (the Reach, the old chapters).
 *
 * Patches index.html's file size for the loader's progress bar.
 */
import { readFileSync, writeFileSync, mkdirSync, rmSync, existsSync, statSync } from 'node:fs'
import { join, dirname, resolve } from 'node:path'
import { spawnSync } from 'node:child_process'
import { tmpdir } from 'node:os'

const root = resolve(dirname(new URL(import.meta.url).pathname), '..')
const game = join(root, 'game')
const GODOT = process.env.GODOT ?? '/Applications/Godot.app/Contents/MacOS/Godot'
const out = resolve(process.argv[2] ?? join(root, 'build/play'))
const stamp = process.argv[3] ?? String(Math.floor(Date.now() / 1000))
const SMALL = 24_000
// Code, scenes and maps go first whatever their size: a missing one fails
// loudly, and they are small together.
const ALWAYS = /\.(gd|gdc|remap|import|tscn|cfg|json|gdshader|uid|binary|ttf|otf|woff2|txt)$|^icon\.png$/

// 1. What the first minutes load.
const work = join(tmpdir(), `pz-split-${process.pid}`)
rmSync(work, { recursive: true, force: true })
mkdirSync(join(work, 'files'), { recursive: true })
const loaded = new Set()
for (const [scene, args, until] of [['title', [], 90], ['lasthouse', ['--lasthousetour'], 150], ['wren', ['--prologuetour'], 200]]) {
  const r = spawnSync(GODOT, ['--headless', '--verbose', '--path', game, `res://scenes/${scene}.tscn`, '--', ...args, '--result', join(work, `${scene}.txt`)], { encoding: 'utf8', timeout: until * 1000, maxBuffer: 1 << 28 })
  const log = (r.stdout ?? '') + (r.stderr ?? '')
  for (const m of log.matchAll(/Loading resource: res:\/\/(\S+)(?: remapped: res:\/\/(\S+))?/g)) {
    loaded.add(m[1])
    if (m[2]) loaded.add(m[2])
  }
  if (scene === 'wren' && !/PROLOGUE done/.test(log)) throw new Error('the Prologue tour did not finish: the first pack would be incomplete')
  if (scene === 'lasthouse' && !/LASTHOUSE done/.test(log)) throw new Error('the Last House tour did not finish: the first pack would be incomplete')
}
if (loaded.size < 100) throw new Error(`only ${loaded.size} files loaded: the trace failed`)
// The build reads this to keep the first minutes' textures small to download
// (lossy WebP) and block-compress the rest (scripts/godot-build.mjs).
writeFileSync(join(root, 'build/first-pack-sources.json'), JSON.stringify([...loaded].filter((p) => /\.(png|jpg|jpeg|webp|exr|hdr)$/i.test(p)).sort(), null, 1))
// And the textures the Reach draws: the ones worth block-compressing.
{
  const r = spawnSync(GODOT, ['--headless', '--path', game, 'res://scenes/reach.tscn', '--', '--texlist'], { encoding: 'utf8', timeout: 120000, maxBuffer: 1 << 26 })
  const drawn = [...((r.stdout ?? '').matchAll(/^TEXUSE res:\/\/(\S+)$/gm))].map((m) => m[1])
  if (!/TEXUSE done/.test(r.stdout ?? '') || drawn.length < 100) throw new Error(`the Reach's texture list failed (${drawn.length})`)
  writeFileSync(join(root, 'build/reach-drawn-sources.json'), JSON.stringify([...new Set(drawn)].sort(), null, 1))
}

// 2. The exported pack's directory.
const pckPath = join(out, 'index.pck')
const b = readFileSync(pckPath)
if (b.toString('latin1', 0, 4) !== 'GDPC') throw new Error('not a pack')
const format = b.readUInt32LE(4)
if (format < 3) throw new Error(`pack format ${format}: this splitter reads 3`)
const flags = b.readUInt32LE(20)
const fileBase = Number(b.readBigUInt64LE(24))
let off = Number(b.readBigUInt64LE(32))
const count = b.readUInt32LE(off); off += 4
const entries = []
for (let i = 0; i < count; i++) {
  const len = b.readUInt32LE(off); off += 4
  const path = b.toString('utf8', off, off + len).replace(/\0+$/, ''); off += len
  const ofs = Number(b.readBigUInt64LE(off)); off += 8
  const size = Number(b.readBigUInt64LE(off)); off += 8 + 16
  const fflags = b.readUInt32LE(off); off += 4
  if (fflags & 1) throw new Error(`${path} is encrypted`)
  entries.push({ path, at: ((flags & 2) ? fileBase : 0) + ofs, size })
}
const proj = entries.find(e => e.path === 'project.binary')
if (!proj || b.toString('latin1', proj.at, proj.at + 4) !== 'ECFG') throw new Error('pack offsets misread')

// Imported files belong with their source: x.png.import names x's .ctex.
const owner = new Map()
for (const e of entries) {
  if (!e.path.endsWith('.import')) continue
  const text = b.toString('utf8', e.at, e.at + e.size)
  for (const m of text.matchAll(/path(?:\.\w+)?="res:\/\/([^"]+)"/g)) owner.set(m[1], e.path.slice(0, -'.import'.length))
}
const first = []
const later = []
let firstBytes = 0
let laterBytes = 0
entries.forEach((e, i) => {
  const file = join(work, 'files', String(i))
  writeFileSync(file, b.subarray(e.at, e.at + e.size))
  const src = owner.get(e.path) ?? e.path.replace(/\.remap$/, '')
  const now = e.size < SMALL || ALWAYS.test(e.path) || loaded.has(e.path) || loaded.has(src) || e.path.startsWith('.godot/') && !e.path.startsWith('.godot/imported/')
  ;(now ? first : later).push([e.path, file])
  if (now) firstBytes += e.size
  else laterBytes += e.size
})
const laterName = `later-${stamp}.pck`
const mark = join(work, 'later_pack.cfg')
writeFileSync(mark, '')   // filled in by the pack writer, once the later pack's size is known
first.push(['later_pack.cfg', mark])

// 3. Write both with the engine's own writer.
const manifest = join(work, 'manifest.json')
const firstOut = join(work, 'first.pck')
const laterOut = join(out, laterName)
writeFileSync(manifest, JSON.stringify({ first, later, first_out: firstOut, later_out: laterOut, mark, later_bytes: laterBytes }))
const r = spawnSync(GODOT, ['--headless', '--path', game, '--script', 'res://scripts/tools/split_pack.gd', '--', manifest], { encoding: 'utf8', maxBuffer: 1 << 26 })
if (!/SPLIT later/.test(r.stdout ?? '')) throw new Error(`pack writer failed: ${r.stdout}\n${r.stderr}`)
writeFileSync(pckPath, readFileSync(firstOut))
const html = join(out, 'index.html')
if (existsSync(html)) {
  const page = readFileSync(html, 'utf8')
  const patched = page.replace(/("index\.pck"\s*:\s*)(?:0x[0-9a-fA-F]+|\d+)\b/, `$1${statSync(pckPath).size}`)
  if (patched === page) console.warn('index.html: no index.pck size to patch')
  writeFileSync(html, patched)
}
rmSync(work, { recursive: true, force: true })
const mb = n => (n / 1e6).toFixed(1)
console.log(`first pack ${mb(statSync(pckPath).size)} MB (${first.length} files, ${loaded.size} traced), ${laterName} ${mb(statSync(laterOut).size)} MB (${later.length} files)`)
