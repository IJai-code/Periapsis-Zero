import { useCallback, useEffect, useRef, useState } from 'react'
import './intro.css'

const BASE = import.meta.env.BASE_URL

/**
 * The film that opens periapsiszero.dev, once per page load.
 *
 * About a minute recorded in the full game (the Unity edition in
 * Periapsis-Zero-Unity, Tools/film/site.py), cut to Scott Buckley's
 * "Aphelion". It tells how the story starts, says plainly what you're
 * watching (the full game as it is now, being built for download), and the
 * end card says what the web game is: the introduction, the small, older
 * version where it all started. The words are laid over the video here,
 * not burned into it. Re-time LINES and END whenever the cut changes.
 *
 * The film always plays with its sound. Browsers only let a page start
 * sound after a click, so when it's refused the film waits on its first
 * frame, and a click or key anywhere starts it, with sound. People who
 * asked for less motion (or less data) always start it that way. Skip (or
 * Esc) is always there.
 *
 * While it plays, a desktop browser fetches the web game's engine and
 * first pack into its cache, so "Play" afterwards starts without the wait.
 */
const LINES = [
  { at: 0.9, until: 4.6, text: 'One night, something took our planet.' },
  { at: 5.3, until: 8.6, text: 'It carried us away from the sun.' },
  { at: 9.3, until: 12.7, text: 'It put us down beside a black hole, next to another stolen world.' },
  { at: 13.6, until: 17.6, text: 'This is how the full game looks right now. It’s being built for download.' },
  { at: 18.2, until: 21.6, text: 'Everything in this film was recorded in it.' },
  { at: 22.6, until: 26.5, text: 'When the other world passes close, the sea falls into the sky.' },
  { at: 27.4, until: 31.3, text: 'You have a rescue ship, and a tow cable.' },
  { at: 32.3, until: 36.0, text: 'Fly to any world you can see, and land anywhere on it.' },
  { at: 36.8, until: 40.4, text: 'People live out here. Your sister is out here too.' },
  { at: 42.4, until: 46.6, text: 'The only way home goes past the black hole.' },
  { at: 50.2, until: 54.6, text: 'Bring them home.' },
]
const END = 55.6

function phone() {
  return Boolean(window.matchMedia?.('(pointer: coarse)').matches || navigator.maxTouchPoints > 1 && !window.matchMedia?.('(pointer: fine)').matches)
}

/** AV1 is half the size, but a PC without an AV1 decoder in its graphics
 * chip decodes it on the CPU and can drop frames; H.264 is decoded in
 * hardware nearly everywhere. Ask the browser which it plays smoothly. */
async function pickSource() {
  const av1 = { src: `${BASE}intro/intro-av1.webm`, type: 'video/webm; codecs="av01.0.08M.10, opus"' }
  const h264 = { src: `${BASE}intro/intro-h264.mp4`, type: 'video/mp4' }
  try {
    const info = await navigator.mediaCapabilities?.decodingInfo({
      type: 'media-source',
      video: { contentType: 'video/webm; codecs="av01.0.08M.10"', width: 1920, height: 1080, bitrate: 1_200_000, framerate: 30 },
    })
    if (info && !(info.supported && info.smooth && info.powerEfficient)) return [h264, av1]
  } catch { /* no answer: the browser picks by the order below */ }
  return [av1, h264]
}

let warmed = false
/** The web game's engine and first pack, into the HTTP cache. Reads each
 * body through and drops it, so nothing large stays in memory here. */
async function warmGame() {
  if (warmed || phone()) return
  const conn = navigator.connection
  if (conn?.saveData || /(^|-)(2g|3g)$/.test(conn?.effectiveType ?? '')) return
  warmed = true
  try {
    const v = await fetch(`${BASE}play/version.json?t=${Date.now()}`, { cache: 'no-store' }).then((r) => r.json())
    for (const url of [`${BASE}play/index.wasm`, `${BASE}play/index.pck?v=${v.build}`, `${BASE}play/index.js`]) {
      const res = await fetch(url, { priority: 'low' })
      const reader = res.body?.getReader()
      if (!reader) continue
      while (!(await reader.read()).done) { /* into the cache, not memory */ }
    }
  } catch { /* the game loads normally if this fails */ }
}

export function IntroFilm({ onDone }) {
  const video = useRef(null)
  const skip = useRef(null)
  const still = useRef(Boolean(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches || navigator.connection?.saveData))
  const [sources, setSources] = useState(null)
  const [t, setT] = useState(0)
  const [gate, setGate] = useState(still.current)
  const [paused, setPaused] = useState(still.current)
  const gateRef = useRef(gate)
  const startRef = useRef(null)
  const [leaving, setLeaving] = useState(false)
  const ended = t >= END

  const close = useCallback(() => {
    setLeaving(true)
    video.current?.pause()
    setTimeout(onDone, 600)
  }, [onDone])

  useEffect(() => { pickSource().then(setSources) }, [])

  useEffect(() => {
    const v = video.current
    if (!v || !sources || still.current) return
    v.muted = false
    // No sound before a click: wait on the first frame for one.
    v.play().catch(() => { setPaused(true); setGate(true) })
  }, [sources])

  const begin = useCallback(() => {
    const v = video.current
    if (!v) return
    v.muted = false
    v.currentTime = 0
    setGate(false)
    v.play().catch(() => setGate(true))
  }, [])

  useEffect(() => {
    const k = (e) => {
      if (e.key === 'Escape') close()
      else if (gateRef.current && !e.repeat && !['Tab', 'Shift', 'Control', 'Alt', 'Meta'].includes(e.key) && !(e.target instanceof HTMLButtonElement && e.target !== startRef.current)) { e.preventDefault(); begin() }
    }
    window.addEventListener('keydown', k)
    const overflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    skip.current?.focus({ preventScroll: true })
    return () => { window.removeEventListener('keydown', k); document.body.style.overflow = overflow }
  }, [close, begin])
  useEffect(() => { gateRef.current = gate; if (gate) startRef.current?.focus({ preventScroll: true }) }, [gate])

  const onTime = () => {
    const v = video.current
    if (!v) return
    setT(v.currentTime)
    if (v.currentTime > 12) warmGame()
  }
  const toggle = () => { const v = video.current; if (!v) return; if (v.paused) { v.muted = false; v.play(); setPaused(false) } else { v.pause(); setPaused(true) } }
  const again = () => { const v = video.current; if (!v) return; v.muted = false; v.currentTime = 0; setT(0); v.play(); setPaused(false) }
  const line = LINES.find((l) => t >= l.at && t < l.until)

  return <div className={`if-root${leaving ? ' if-leaving' : ''}${ended ? ' if-ended' : ''}`} role="dialog" aria-modal="true" aria-label="Introduction film">
    <video
      ref={video}
      className="if-video"
      playsInline
      preload={still.current ? 'none' : 'auto'}
      poster={`${BASE}intro/intro-poster.jpg`}
      onTimeUpdate={onTime}
      onEnded={() => setT(END + 10)}
      onPause={() => setPaused(true)}
      onPlay={() => setPaused(false)}
      aria-hidden="true"
    >
      {sources?.map((s) => <source key={s.src} src={s.src} type={s.type} />)}
    </video>
    <div className="if-shade" aria-hidden="true" />

    <p className="if-line" aria-live="polite">{line && <span key={line.at}>{line.text}</span>}</p>

    {ended && <section className="if-end" aria-labelledby="if-title">
      <h1 id="if-title" translate="no">Periapsis Zero</h1>
      <p className="if-coming">The full game, the one in this film, is being built as a download.</p>
      <p className="if-meanwhile">Until then, the introduction plays free in your browser: the small, older version where it all started.</p>
      <div className="if-actions">
        {phone()
          ? <button className="if-primary" onClick={close}>Go to the Site</button>
          : <a className="if-primary" href={`${BASE}play/index.html#reach`}>Play the Introduction</a>}
        <button className="if-quiet" onClick={again}>Watch Again</button>
        {!phone() && <button className="if-quiet" onClick={close}>Go to the Site</button>}
      </div>
      <p className="if-credit">Recorded in the full game. Music: “Aphelion” by Scott Buckley (CC&nbsp;BY&nbsp;4.0). Launch sounds: NASA.</p>
    </section>}

    {!ended && gate && <button ref={startRef} className="if-gate" onClick={begin}>
      <span className="if-gate-text">{phone() ? 'Tap anywhere to begin' : 'Click anywhere to begin'}</span>
      <small>One minute, with sound</small>
    </button>}

    <div className="if-bar">
      {!ended && !gate && <button className="if-small" onClick={toggle} aria-label={paused ? 'Play the film' : 'Pause the film'}>{paused ? 'Play' : 'Pause'}</button>}
      <button ref={skip} className="if-small if-skip" onClick={close}>{ended ? 'Close' : 'Skip Intro'}</button>
    </div>
  </div>
}
