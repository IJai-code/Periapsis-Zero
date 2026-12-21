import { useCallback, useEffect, useRef, useState } from 'react'
import './intro.css'

const BASE = import.meta.env.BASE_URL

/**
 * The film that opens periapsiszero.dev, once per page load.
 *
 * Fifty-four seconds recorded in the full game (the Unity edition in
 * Periapsis-Zero-Unity, Tools/film/trailer.sh), cut to Scott Buckley's
 * "Aphelion". It says plainly what the web game is: a small, early
 * introduction, with the real game coming as a download. The words are
 * laid over the video here, not burned into it.
 *
 * Browsers only let a page start sound after a click. The film tries to
 * play with sound; when that is refused it plays muted with a big "Turn
 * Sound On" button. People who asked for less motion get the poster and a
 * play button instead. Skip (or Esc) is always there.
 *
 * While it plays, a desktop browser fetches the web game's engine and
 * first pack into its cache, so "Play" afterwards starts without the wait.
 */
const LINES = [
  { at: 0.8, until: 5.0, text: 'What you can play on this site is a small, early introduction to Periapsis Zero.' },
  { at: 5.8, until: 9.9, text: 'It isn’t close to the real thing. The full game is being built as a download.' },
  { at: 10.6, until: 15.4, text: 'Everything in this film was recorded in it.' },
  { at: 35.1, until: 39.4, text: 'Near the black hole, time runs slow. A minute down there costs years at home.' },
  { at: 40.2, until: 43.3, text: 'Someone went down before you.' },
  { at: 44.1, until: 47.2, text: 'How far down would you go?' },
]
const END = 47.8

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
  const [muted, setMuted] = useState(false)
  const [paused, setPaused] = useState(still.current)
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
    v.play().catch(() => {
      // No sound before a click: play muted and offer it.
      v.muted = true
      setMuted(true)
      v.play().catch(() => setPaused(true))
    })
  }, [sources])

  useEffect(() => {
    const k = (e) => { if (e.key === 'Escape') close() }
    window.addEventListener('keydown', k)
    const overflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    skip.current?.focus({ preventScroll: true })
    return () => { window.removeEventListener('keydown', k); document.body.style.overflow = overflow }
  }, [close])

  const onTime = () => {
    const v = video.current
    if (!v) return
    setT(v.currentTime)
    if (v.currentTime > 12) warmGame()
  }
  const sound = () => { const v = video.current; if (!v) return; v.muted = false; setMuted(false); if (v.paused) v.play() }
  const toggle = () => { const v = video.current; if (!v) return; if (v.paused) { v.muted = muted; v.play(); setPaused(false) } else { v.pause(); setPaused(true) } }
  const again = () => { const v = video.current; if (!v) return; v.currentTime = 0; setT(0); v.play(); setPaused(false) }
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
      <p className="if-coming">The full game is coming as a download.</p>
      <p className="if-meanwhile">Until then, the introduction plays free in your browser.</p>
      <div className="if-actions">
        {phone()
          ? <button className="if-primary" onClick={close}>Go to the Site</button>
          : <a className="if-primary" href={`${BASE}play/index.html#reach`}>Play the Introduction</a>}
        <button className="if-quiet" onClick={again}>Watch Again</button>
        {!phone() && <button className="if-quiet" onClick={close}>Go to the Site</button>}
      </div>
      <p className="if-credit">Recorded in the full game. Music: “Aphelion” by Scott Buckley (CC&nbsp;BY&nbsp;4.0). Launch sound: NASA.</p>
    </section>}

    {!ended && still.current && paused && t === 0 && <button className="if-start" onClick={toggle}>Play the Film <small>54 seconds, with music</small></button>}
    {!ended && muted && !paused && <button className="if-sound" onClick={sound}>Turn Sound On</button>}

    <div className="if-bar">
      {!ended && !(still.current && t === 0) && <button className="if-small" onClick={toggle} aria-label={paused ? 'Play the film' : 'Pause the film'}>{paused ? 'Play' : 'Pause'}</button>}
      <button ref={skip} className="if-small if-skip" onClick={close}>{ended ? 'Close' : 'Skip Intro'}</button>
    </div>
  </div>
}
