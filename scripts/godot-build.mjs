#!/usr/bin/env node
/**
 * Build the Godot game:  node scripts/godot-build.mjs web|desktop [--no-sync]
 *
 * One project, two kinds of texture. The browser build (Compatibility
 * renderer) is downloaded before it plays, so its textures are capped at
 * 1024 px (Earth 2048) and stored as lossy WebP. The desktop build keeps full
 * GPU-compressed form at 1024 px (Earth and skin 4096): the scans are drawn
 * triplanar at metres a tile, where 1K holds up, and it keeps the download
 * to a size people will fetch. Each run rewrites the [params] of every
 * texture's .import file in game/assets and game/art for its target,
 * reimports, and exports. Those .import files are generated (game/assets by
 * scripts/godot-sync.mjs, game/art's by Godot from the GLBs) and gitignored,
 * so nothing tracked changes.
 *
 * Output: build/play (web, published as the `play` release asset) or
 * build/desktop (published to the `desktop` release by
 * scripts/godot-publish-desktop.mjs).
 *
 * The desktop build also makes the game's updates (game/scripts/core/
 * updater.gd). Beside the apps it writes, for each platform, a patch: the
 * files that differ from a base pack, which is the whole game as of some
 * earlier build. A copy of the app downloads the base once (unless it is
 * that build) and then only patches. The base is kept in build/desktop-base
 * (fetched back from the release if it is missing) and made again with
 * `--rebase`, or by itself when the engine changes; rebase when the patches
 * grow to a sizeable part of the whole. update.json names all of it.
 */
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const target = process.argv[2]
if (!['web', 'desktop'].includes(target)) {
  console.error('usage: node scripts/godot-build.mjs web|desktop [--no-sync]')
  process.exit(1)
}
const root = new URL('..', import.meta.url).pathname
const game = join(root, 'game')
const GODOT = process.env.GODOT ?? '/Applications/Godot.app/Contents/MacOS/Godot'
const godot = (...args) => execFileSync(GODOT, ['--headless', '--path', game, ...args], { stdio: ['ignore', 'ignore', 'inherit'] })

if (!process.argv.includes('--no-sync')) execFileSync('node', [join(root, 'scripts/godot-sync.mjs')], { stdio: 'inherit' })
// The first import writes the .import files this script then adjusts.
godot('--import')

const walk = (dir) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f)
  return statSync(p).isDirectory() ? walk(p) : [p]
})
const textures = [...walk(join(game, 'assets')), ...walk(join(game, 'art'))].filter((f) => f.endsWith('.import') && readFileSync(f, 'utf8').includes('importer="texture"'))

// A browser keeps a lossy WebP as plain RGBA in video memory (4 bytes a
// pixel, a third more for mips), so the web sizes are set by what a texture
// is: colour maps of the tiling sets and foliage at 1024, the maps that only
// shade (normal, roughness, ORM) at half that, and scanned props and people,
// seen a few metres off, smaller again. Every texture at 1024 came to 760 MB
// on a Chromebook's shared memory.
function webLimit(file, name, big) {
  if (big) return 2048
  const shade = /normal|nor_gl|_arm|rough|_orm|_ao[._]|ambientocclusion|metal(ness|lic)|displacement|height/i.test(name)
  // The Kestrel's baked paint (art/godot/kestrel_bake.py): one atlas over
  // all of her, on screen the whole flight, so it keeps its detail.
  if (/\/art\/kestrel\/hull_/.test(file)) return shade ? 1024 : 2048
  // Scanned cliffs and boulders are big on screen: they stay with the sets.
  const prop = (/\/art\/(ph|people|portraits)\//.test(file) || /\/art\/person-/.test(file)) && !/cliff|rock/i.test(name)
  if (prop) return shade ? 256 : 512
  // Detail sheets that only tile fine grain (fabric weave, foil crinkle,
  // the heat shield's tiles): small, they still repeat many times a metre.
  if (/^(Fabric0|Foil0)/.test(name)) return 256
  if (/^HeatTile/.test(name)) return shade ? 256 : 512
  return shade ? 512 : 1024
}

// What the first download loads (the title, the Last House, the Prologue),
// as the last split traced it (scripts/godot-split-pack.mjs). Everything
// else streams later, and there GPU block compression (S3TC) is worth its
// larger download: a lossy WebP is kept as plain RGBA in video memory and
// decoded on the main thread as it loads, a block-compressed one is used as
// it is, at a quarter to an eighth of the memory. In the Reach that was
// about 610 MB of textures. Without the list (a fresh checkout) every web
// texture stays WebP, as before.
// Only what the Reach draws (build/reach-drawn-sources.json, from the same
// split): a texture no scene draws there would cost the download and save
// nothing.
const firstList = join(root, 'build/first-pack-sources.json')
const drawnList = join(root, 'build/reach-drawn-sources.json')
const first = target === 'web' && existsSync(firstList) && existsSync(drawnList) ? new Set(JSON.parse(readFileSync(firstList, 'utf8'))) : null
const drawn = first ? new Set(JSON.parse(readFileSync(drawnList, 'utf8'))) : null

let changed = 0
let blocked = 0
for (const file of textures) {
  const name = file.split('/').pop()
  const big = /earth_(day|night|clouds_hd)|grass-cards/.test(name)
  const normal = /normal/i.test(name)
  // Sky panoramas stay plain RGBA everywhere: never block-compressed (a GPU
  // that misreads the format, or a guess that it is a normal map, shows a
  // green sky), never picked up for VRAM by the "used in 3D" detector.
  const sky = file.includes('/art/sky/')
  const want = sky
    ? { 'compress/mode': target === 'web' ? 1 : 0, 'compress/lossy_quality': 0.85, 'mipmaps/generate': 'true', 'process/size_limit': /space-reach/.test(name) ? 4096 : 2048, 'compress/normal_map': 2, 'detect_3d/compress_to': 0 }
    : target === 'web' && first && drawn.has(file.slice(game.length + 1).replace(/\.import$/, '')) && !first.has(file.slice(game.length + 1).replace(/\.import$/, ''))
    ? { 'compress/mode': 2, 'mipmaps/generate': 'true', 'process/size_limit': webLimit(file, name, big), 'compress/normal_map': normal ? 1 : 0 }
    : target === 'web'
    ? { 'compress/mode': 1, 'compress/lossy_quality': 0.78, 'mipmaps/generate': 'true', 'process/size_limit': webLimit(file, name, big), 'compress/normal_map': 0 }
    : { 'compress/mode': 2, 'mipmaps/generate': 'true', 'process/size_limit': big || /skin|male_diffuse|female_diffuse/i.test(name) ? 4096 : 1024, 'compress/normal_map': normal ? 1 : 0 }
  // Cradle's Shelf map is data (normals, baked sunlight, the edge as a
  // distance in alpha): never block-compressed, full size. Lossless it was
  // 8 MB of the web download; lossy WebP keeps alpha exact (libwebp codes it
  // losslessly), so the edge holds and the shading barely moves.
  if (/shelf_map/.test(name)) Object.assign(want, { 'compress/mode': target === 'web' ? 1 : 0, 'compress/lossy_quality': 0.9, 'process/size_limit': 2048, 'detect_3d/compress_to': 0, 'compress/normal_map': 2 })
  // The cockpit's printed panels are small text: kept sharp (2048, never
  // block-compressed, lossy only lightly on the web).
  if (/cockpit-panels/.test(name)) Object.assign(want, target === 'web'
    ? { 'compress/mode': 1, 'compress/lossy_quality': 0.92, 'process/size_limit': 2048 }
    : { 'compress/mode': 0, 'process/size_limit': 2048, 'detect_3d/compress_to': 0 })
  // A baked light map (the Prologue's room: path-traced light, encoded) is
  // data: never block-compressed or taken for a normal map; lossy only lightly.
  if (/_lightmap\./.test(name)) Object.assign(want, { 'compress/mode': target === 'web' ? 1 : 0, 'compress/lossy_quality': 0.95, 'process/size_limit': 2048, 'detect_3d/compress_to': 0, 'compress/normal_map': 2 })
  // The view from Wren's window: a path-traced panorama drawn as the sky.
  if (file.includes('/art/prologue/vista')) Object.assign(want, { 'compress/mode': target === 'web' ? 1 : 0, 'compress/lossy_quality': 0.9, 'mipmaps/generate': 'false', 'process/size_limit': 4096, 'detect_3d/compress_to': 0, 'compress/normal_map': 2 })
  let text = readFileSync(file, 'utf8')
  const before = text
  for (const [k, v] of Object.entries(want)) {
    const re = new RegExp(`^${k.replace('/', '\\/')}=.*$`, 'm')
    text = re.test(text) ? text.replace(re, `${k}=${v}`) : text.replace('[params]\n', `[params]\n\n${k}=${v}`)
  }
  if (text !== before) { writeFileSync(file, text); changed++ }
  if (target === 'web' && want['compress/mode'] === 2) blocked++
}
console.log(`${target}: ${changed} of ${textures.length} textures set for this target${first ? `; ${blocked} block-compressed (drawn in the Reach, not in the first download)` : ''}`)
if (changed) godot('--import')

// Stamp the build with its commit's time; the web build publishes the same
// stamp, so a downloaded copy can see that a newer one is out.
const stamp = Number(process.env.SOURCE_DATE_EPOCH ?? execFileSync('git', ['log', '-1', '--format=%ct'], { cwd: root }).toString().trim())
if (!Number.isSafeInteger(stamp) || stamp <= 0) throw new Error('SOURCE_DATE_EPOCH must be a positive integer timestamp')
const buildFile = join(game, 'scripts/core/build.gd')
writeFileSync(buildFile, readFileSync(buildFile, 'utf8').replace(/const STAMP := \d+/, `const STAMP := ${stamp}`))

const out = join(root, 'build', target === 'web' ? 'play' : 'desktop')
rmSync(out, { recursive: true, force: true })
mkdirSync(out, { recursive: true })
if (target === 'web') {
  godot('--export-release', 'Web', join(out, 'index.html'))
  // Two packs: the title and Home first, the rest streamed behind them
  // (scripts/godot-split-pack.mjs). PZ_ONE_PACK=1 keeps one.
  if (!process.env.PZ_ONE_PACK) execFileSync('node', [join(root, 'scripts/godot-split-pack.mjs'), out, String(stamp)], { stdio: 'inherit' })
  // The loading page's own script is ours: its comments out, the script
  // obfuscated (js-confuser), as the site's own code is (vite.config.js).
  {
    const JsConfuser = (await import('js-confuser')).default
    const page = join(out, 'index.html')
    let html = readFileSync(page, 'utf8').replace(/<!--[\s\S]*?-->/g, '').replaceAll('__PZ_BUILD__', String(stamp))
    const parts = html.split(/(<script>[\s\S]*?<\/script>)/)
    for (let i = 0; i < parts.length; i++) {
      const m = parts[i].match(/^<script>([\s\S]*)<\/script>$/)
      if (!m) continue
      const code = (await JsConfuser.obfuscate(m[1], { target: 'browser', compact: true, minify: true, renameVariables: true, renameGlobals: false, hexadecimalNumbers: true })).code
      parts[i] = `<script>${code}</script>`
    }
    writeFileSync(page, parts.join(''))
    // Godot's own loader and its audio worklets are served from the same
    // page: their comments out and their names scrambled too (strings
    // left, since the engine looks some of them up by name).
    for (const f of ['index.js', 'index.audio.worklet.js', 'index.audio.position.worklet.js']) {
      const p = join(out, f)
      if (!existsSync(p)) continue
      const code = (await JsConfuser.obfuscate(readFileSync(p, 'utf8'), { target: 'browser', compact: true, minify: true, renameVariables: true, renameGlobals: false, hexadecimalNumbers: true })).code
      writeFileSync(p, code)
    }
  }
  writeFileSync(join(out, 'version.json'), JSON.stringify({ build: stamp, date: new Date(stamp * 1000).toISOString().slice(0, 10), pck_sha256: createHash('sha256').update(readFileSync(join(out, 'index.pck'))).digest('hex') }))
} else {
  const engine = execFileSync(GODOT, ['--version']).toString().trim().split('.').slice(0, 4).join('.')
  // Read by the updater before it mounts anything (game/.gitignore).
  writeFileSync(join(game, 'build.json'), JSON.stringify({ build: stamp, engine }))
  const PLATFORMS = [['macOS', 'mac', 'PeriapsisZero-mac.zip'], ['Windows', 'windows', 'PeriapsisZero.exe'], ['Linux', 'linux', 'PeriapsisZero.x86_64']]
  for (const [preset, , file] of PLATFORMS) godot('--export-release', preset, join(out, file))
  execFileSync('zip', ['-q', '-X', '-j', join(out, 'PeriapsisZero-windows.zip'), join(out, 'PeriapsisZero.exe')])
  execFileSync('tar', ['-czf', join(out, 'PeriapsisZero-linux.tar.gz'), '-C', out, 'PeriapsisZero.x86_64'])

  const sha = (f) => createHash('sha256').update(readFileSync(f)).digest('hex')
  const entry = (f) => ({ file: f.split('/').pop(), sha256: sha(f), size: statSync(f).size })
  const baseDir = join(root, 'build', 'desktop-base')
  const readBase = () => existsSync(join(baseDir, 'base.json')) ? JSON.parse(readFileSync(join(baseDir, 'base.json'), 'utf8')) : null
  if (!readBase() && !process.argv.includes('--rebase')) {
    // The published base, if there is one.
    try {
      mkdirSync(baseDir, { recursive: true })
      execFileSync('gh', ['release', 'download', 'desktop', '-p', 'update.json', '-D', baseDir, '--clobber'], { cwd: root })
      const m = JSON.parse(readFileSync(join(baseDir, 'update.json'), 'utf8'))
      for (const [preset, key] of PLATFORMS) {
        const b = m.platforms[preset].base
        execFileSync('gh', ['release', 'download', 'desktop', '-p', b.file, '-D', baseDir, '--clobber'], { cwd: root })
        if (sha(join(baseDir, b.file)) !== b.sha256) throw new Error(`${b.file}: checksum`)
        copyFileSync(join(baseDir, b.file), join(baseDir, `${key}.pck`))
        rmSync(join(baseDir, b.file))
      }
      writeFileSync(join(baseDir, 'base.json'), JSON.stringify({ build: m.base, engine: m.engine }))
    } catch (e) {
      console.log(`  no published base (${e.message.split('\n')[0]}); making one`)
      rmSync(baseDir, { recursive: true, force: true })
    }
  }
  let base = readBase()
  if (!base || base.engine !== engine || process.argv.includes('--rebase')) {
    rmSync(baseDir, { recursive: true, force: true })
    mkdirSync(baseDir, { recursive: true })
    for (const [preset, key] of PLATFORMS) godot('--export-pack', preset, join(baseDir, `${key}.pck`))
    base = { build: stamp, engine }
    writeFileSync(join(baseDir, 'base.json'), JSON.stringify(base))
  }
  const platforms = {}
  for (const [preset, key] of PLATFORMS) {
    const basePack = join(out, `PeriapsisZero-base-${base.build}-${key}.pck`)
    copyFileSync(join(baseDir, `${key}.pck`), basePack)
    platforms[preset] = { base: entry(basePack) }
    if (base.build !== stamp) {
      const patch = join(out, `PeriapsisZero-${stamp}-${key}.patch.pck`)
      godot('--export-patch', preset, patch, '--patches', join(baseDir, `${key}.pck`))
      platforms[preset].patch = entry(patch)
    }
  }
  // Where the platforms' packs are the same bytes (they have been: one
  // texture set serves all three), publish one file under a shared name.
  for (const kind of ['base', 'patch']) {
    const groups = {}
    for (const p of Object.values(platforms)) if (p[kind]) (groups[p[kind].sha256] ??= []).push(p)
    for (const group of Object.values(groups)) {
      if (group.length < 2) continue
      const shared = group[0][kind].file.replace(/-(mac|windows|linux)(\.patch)?\.pck$/, '$2.pck')
      copyFileSync(join(out, group[0][kind].file), join(out, shared))
      for (const p of group) { rmSync(join(out, p[kind].file), { force: true }); p[kind] = { ...p[kind], file: shared } }
    }
  }
  // The release's project settings travel with it: the updater hands them
  // to the engine as an override at the next start.
  writeFileSync(join(out, 'update.json'), JSON.stringify({
    build: stamp, date: new Date(stamp * 1000).toISOString().slice(0, 10), engine, base: base.build,
    settings: readFileSync(join(game, 'project.godot'), 'utf8'), platforms,
  }, null, 1))
}
for (const f of readdirSync(out)) console.log(`  ${f}  ${(statSync(join(out, f)).size / 1e6).toFixed(1)} MB`)
