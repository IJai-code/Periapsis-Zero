#!/usr/bin/env node
/**
 * Which shaders the browser build compiles, and when: a stall of 30 to 70
 * ms on the web is nearly always one (a Chrome trace shows the frame
 * waiting in GetShaderiv). Serves build/play, opens /index.html#<chapter>,
 * hooks WebGL's compileShader before the page starts, and at <until>
 * seconds prints each fragment shader compiled after <from> seconds: its
 * time, the variant's defines (lit by an omni light or not, an additive
 * pass, instancing...) and the material's own uniform names, which say
 * whose it is.
 *
 *   node scripts/godot-shadertrace.mjs reach 19 30
 *
 * A game event can be put on the same clock with
 * JavaScriptBridge.eval("performance.mark('landing')"): marks are printed
 * too, and each compile says how long after the last one it came.
 * PZ_TRACE_DUMP=<dir> also writes each one's full source there
 * PZ_TRACE_KEYS="36:Space:down 37.6:Space:up" presses keys on the way
 * (<time>.frag), for when the names are not enough to say whose it is.
 *
 * (Written finding the opening's stalls, 2026-12-19.)
 */
import { createServer } from 'node:http'
import { existsSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { extname, join, normalize } from 'node:path'
import { launch, wait } from './lib/chrome.mjs'

const [chapter = 'reach', from = '15', until = '30'] = process.argv.slice(2)
const root = join(new URL('..', import.meta.url).pathname, 'build', 'play')
if (!existsSync(join(root, 'index.html'))) {
  console.error('no build/play: run node scripts/godot-build.mjs web first')
  process.exit(1)
}
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream' }
const server = createServer((req, res) => {
  const path = normalize(decodeURIComponent(req.url.split('?')[0])).replace(/^\/+/, '')
  const file = join(root, path || 'index.html')
  if (!file.startsWith(root) || !existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); res.end(); return }
  res.writeHead(200, { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream' })
  res.end(readFileSync(file))
})
await new Promise((r) => server.listen(0, '127.0.0.1', r))
const page = await launch({ width: 1280, height: 720 })
try {
  await page.send('Page.addScriptToEvaluateOnNewDocument', { source: `
    window.pzSh = [];
    const P = WebGL2RenderingContext.prototype;
    const src = P.shaderSource;
    P.shaderSource = function (sh, s) { sh.__src = s; return src.call(this, sh, s) };
    const cs = P.compileShader;
    P.compileShader = function (sh) { window.pzSh.push([performance.now(), sh.__src]); return cs.call(this, sh) };
  ` })
  const start = Date.now()
  await page.goto(`http://127.0.0.1:${server.address().port}/index.html${process.env.PZ_TRACE_QUERY ? `?${process.env.PZ_TRACE_QUERY}` : ""}#${chapter}`, 500)
  // PZ_TRACE_KEYS="36:Space:down 37.6:Space:up" presses keys as godot-webshot
  // does, each marked on the trace's clock, so a compile reads "ms after Space:down".
  const keys = (process.env.PZ_TRACE_KEYS ?? '').split(/\s+/).filter(Boolean).map((k) => k.split(':'))
  for (const [t, code, dir] of keys) {
    const left = Number(t) * 1000 - (Date.now() - start)
    if (left > 0) await wait(left)
    const SPECIAL = { ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, ShiftLeft: 16, Space: 32, Tab: 9, Escape: 27, Enter: 13 }
    const name = SPECIAL[code] ? (code === 'Space' ? ' ' : code === 'ShiftLeft' ? 'Shift' : code) : code.replace(/^Key/, '').toLowerCase()
    await page.evaluate(`performance.mark(${JSON.stringify(`${code}:${dir}`)})`)
    await page.send('Input.dispatchKeyEvent', { type: dir === 'up' ? 'keyUp' : 'keyDown', code, key: name, windowsVirtualKeyCode: SPECIAL[code] ?? name.toUpperCase().charCodeAt(0) })
  }
  await wait(Number(until) * 1000 - (Date.now() - start))
  const got = await page.evaluate(`(() => JSON.stringify({
    marks: performance.getEntriesByType('mark').map((m) => [m.name, m.startTime]),
    sh: window.pzSh.filter(([t, s]) => t > ${Number(from) * 1000} && /frag_color/.test(s)),
  }))()`)
  const { marks, sh } = JSON.parse(got)
  for (const [name, t] of marks) console.log(`mark ${name} at ${(t / 1000).toFixed(2)} s`)
  const SKIP = /^m_(albedo|metallic|point|roughness|specular|base_uv|uv\d)/
  for (const [t, src] of sh) {
    const defs = src.split('\n').slice(0, 90).filter((l) => l.startsWith('#define ')).map((l) => l.split(/\s+/)[1])
      .filter((d) => /^(USE_|MODE_|DISABLE_LIGHT_OMNI|BASE_PASS)/.test(d))
    const mats = [...new Set(src.match(/\bm_\w+/g) ?? [])].filter((m) => !SKIP.test(m)).slice(0, 8)
    const last = marks.filter(([, mt]) => mt <= t).pop()
    const since = last ? `  ${Math.round(t - last[1])} ms after ${last[0]}` : ''
    console.log(`${(t / 1000).toFixed(2)} s${since}  ${defs.join(' ')}  | ${mats.join(' ')}`)
    if (process.env.PZ_TRACE_DUMP) writeFileSync(join(process.env.PZ_TRACE_DUMP, `${(t / 1000).toFixed(3)}.frag`), src)
  }
  console.log(`${sh.length} fragment shaders compiled between ${from} and ${until} s`)
} finally {
  page.close()
  server.close()
}
