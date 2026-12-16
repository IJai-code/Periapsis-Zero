#!/usr/bin/env node
/**
 * Put the game live in one command:  npm run ship [-- --desktop] [-- --no-wait]
 *
 *   1. refuses if origin/main has commits this checkout lacks
 *   2. builds the browser game (scripts/godot-build.mjs web)
 *   3. uploads it as the `play` release asset the site deploy fetches
 *   4. commits the build stamp and anything already staged, and pushes
 *   5. waits until periapsiszero.dev/play/version.json shows this build
 *
 * The desktop apps update themselves from their own release, so they are
 * built only with --desktop (that build is the slow half: three platforms,
 * patches against a base). A push that changes only the game skips the
 * simulator's six-minute gates in CI, so a web ship is the local build plus
 * about four minutes.
 */
import { execFileSync, execSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const root = new URL('..', import.meta.url).pathname
const args = process.argv.slice(2)
const run = (cmd) => execSync(cmd, { cwd: root, stdio: 'inherit' })
const out = (cmd) => execSync(cmd, { cwd: root, encoding: 'utf8' }).trim()
const t0 = Date.now()
const step = (s) => console.log(`\n▸ ${s}  (${Math.round((Date.now() - t0) / 1000)} s)`)

step('checking origin/main')
run('git fetch -q')
if (out('git log --oneline HEAD..origin/main')) {
  console.error('origin/main has commits this checkout lacks: pull them first')
  process.exit(1)
}

step('building the browser game')
run('node scripts/godot-build.mjs web')
const version = JSON.parse(readFileSync(join(root, 'build/play/version.json'), 'utf8'))

step(`uploading build ${version.build}`)
run('tar -czf build/play.tar.gz -C build/play .')
run('gh release upload play build/play.tar.gz --clobber')

if (args.includes('--desktop')) {
  step('building and publishing the desktop apps')
  run('node scripts/godot-build.mjs desktop')
  run('node scripts/godot-publish-desktop.mjs')
  // The desktop build rewrites texture imports under game/art for itself.
  run('git checkout -- game/art')
}

step('committing and pushing')
run('git add game/scripts/core/build.gd')
if (out('git diff --cached --name-only')) {
  execFileSync('git', ['commit', '-q', '-m', 'Stamp today\'s build\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'], { cwd: root, stdio: 'inherit' })
}
run('git push -q')

if (args.includes('--no-wait')) process.exit(0)
step('waiting for the site to serve it')
for (let i = 0; i < 90; i++) {
  try {
    const live = await (await fetch(`https://periapsiszero.dev/play/version.json?t=${Date.now()}`)).json()
    if (live.build === version.build) {
      step(`live: build ${version.build}`)
      process.exit(0)
    }
  } catch {}
  await new Promise((r) => setTimeout(r, 20000))
}
console.error('the site still serves an older build after 30 minutes: check the Deploy run (gh run list)')
process.exit(1)
