import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { FEEDBACK_URL, GAME_URL } from './links.js'
import './front.css'

const BASE = import.meta.env.BASE_URL
const FILE = (name) => `${BASE}front/${name}`

/**
 * The landing page is the game's own first two minutes.
 *
 * One unbroken recording of somebody playing it, from the seat on the beach
 * to the floating lake, runs as far as you've scrolled. The height and speed
 * are that recording's real ones (61 readings, evenly spaced along it).
 * Everything else on the page is footage or words from the game too.
 */
const ALT = [6, 10, 15, 17, 18, 34, 65, 127, 213, 326, 462, 605, 785, 999, 1210, 1473, 1847, 2465, 3050, 3487, 4081, 4597, 4909, 5461, 5850, 6112, 6491, 6711, 7011, 7473, 7852, 8331, 8794, 9091, 9350, 9426, 9507, 9580, 9640, 9700, 9782, 10011, 10309, 10443, 10471, 10509, 10547, 10591, 10626, 10654, 10676, 10690, 10704, 10718, 10733, 10751, 10772, 10798, 10841, 10897, 10917]
const SPEED = [5, 8, 3, 0, 13, 43, 74, 112, 150, 185, 219, 250, 279, 302, 313, 299, 292, 306, 341, 354, 341, 336, 361, 269, 332, 382, 389, 416, 467, 497, 539, 559, 527, 489, 442, 430, 416, 403, 391, 377, 354, 292, 232, 174, 136, 120, 113, 112, 110, 102, 85, 74, 63, 60, 57, 56, 56, 88, 132, 175, 189]
/** What's said on the way up: from, until (as a share of the flight), side, words. */
const SAID = [
  [0.075, 0.163, 'left', 'When the other world passes close, the sea falls into the sky.'],
  [0.226, 0.283, 'right', 'This time it took a fishing boat. Two people are aboard.'],
  [0.298, 0.375, 'left', 'Follow the red smoke.'],
  [0.561, 0.656, 'right', 'That’s a black hole. We live next to it now.'],
  [0.730, 0.770, 'left', 'That’s a lake.'],
  [0.774, 0.861, 'right', 'Mind the whale.'],
]
/** Real calls from the game, word for word. */
const CALLS = [
  { who: 'The choir', to: '11 people', say: [['Voice', 'Hello? This is the Low Town choir. We’re in a lifeboat, and it isn’t in the sea.'], ['You', 'Where is it?'], ['Voice', 'Up.']] },
  { who: 'Class Four', to: 'a school trip', say: [['Voice', 'This is Class Four. Miss Orrin says to say it’s an emergency.'], ['You', 'Is it?'], ['Voice', 'We’re very high up and Miss Orrin’s got her eyes shut.']] },
  { who: 'The band', to: '6 people, 1 tuba', say: [['Voice', 'Six of us, and a tuba. We’re among a great many rocks.'], ['You', 'Can you give me a sound to steer by?'], ['Voice', 'We can give you a tuba.']] },
  { who: 'The skaters', to: 'on the ice planet', say: [['Voice', 'You know how there’s a whole planet of ice now?'], ['You', 'Yes.'], ['Voice', 'We thought, nobody’s skated on that.']] },
  { who: 'Two brothers', to: 'in the storm', say: [['Voice', 'Two of us, down in the storm. My brother said he knew the way.'], ['Voice', 'I did know the way. It moved.']] },
  { who: 'The vet', to: 'lost', say: [['Voice', 'I had a call about a cow on the ice planet. There’s no cow on the ice planet, is there?'], ['You', 'No.'], ['Voice', 'No. I see that now.']] },
  { who: 'Ice survey', to: 'stuck fast', say: [['Voice', 'Ice survey here. We came to measure how fast the ice is moving.'], ['You', 'And how fast is it moving?'], ['Voice', 'It’s got the boat.']] },
]

const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x))
const reading = (list, p) => { const x = clamp(p) * (list.length - 1), i = Math.min(Math.floor(x), list.length - 2); return list[i] + (list[i + 1] - list[i]) * (x - i) }
const number = new Intl.NumberFormat('en')
const isTouch = () => Boolean(window.matchMedia?.('(pointer: coarse)').matches || navigator.maxTouchPoints > 1 && !window.matchMedia?.('(pointer: fine)').matches)
const isMac = () => /Mac/i.test(navigator.userAgent) && !isTouch()

/** Footage that plays only while you can see it, and is only fetched when you're nearly there. */
function Footage({ name, still, className = '' }) {
  const ref = useRef(null)
  useEffect(() => {
    const v = ref.current
    if (!v) return
    if (still) { v.pause(); return }
    const near = new IntersectionObserver(([e]) => { if (e.isIntersecting && !v.src) v.src = FILE(`${name}.mp4`) }, { rootMargin: '120% 0px' })
    const seen = new IntersectionObserver(([e]) => { if (e.isIntersecting) { if (!v.src) v.src = FILE(`${name}.mp4`); v.play().catch(() => {}) } else v.pause() })
    near.observe(v); seen.observe(v)
    return () => { near.disconnect(); seen.disconnect() }
  }, [name, still])
  return <video ref={ref} className={`fr-footage ${className}`} poster={FILE(`${name}.jpg`)} muted loop playsInline preload="none" aria-hidden="true" tabIndex={-1} />
}

/** The title, a letter at a time: when the flight starts, they fall upward like the sea does. */
function Name({ letters }) {
  return <h1 className="fr-name" aria-label="Periapsis Zero" translate="no">
    {['PERIAPSIS', 'ZERO'].map((word, w) => <span key={word} className="fr-word" aria-hidden="true">
      {[...word].map((l, i) => <span key={i} ref={(el) => { letters.current[w * 9 + i] = el }}>{l}</span>)}
    </span>)}
  </h1>
}

function Flight({ still, onFilm, onStill, mac }) {
  const root = useRef(null), film = useRef(null), hello = useRef(null), alt = useRef(null), speed = useRef(null), dash = useRef(null)
  const letters = useRef([]), said = useRef([])
  useEffect(() => {
    if (still) return
    const v = film.current, el = root.current
    const small = window.matchMedia('(max-width: 800px)').matches || navigator.connection?.saveData
    v.src = FILE(small ? 'flight-small.mp4' : 'flight.mp4')
    // Phones only draw a paused video's frames once it has been played.
    const wake = () => { v.play().then(() => v.pause()).catch(() => {}) }
    v.addEventListener('loadeddata', wake, { once: true })
    let raf = 0, now = 0, top = 0, room = 1, last = -1
    const measure = () => { top = el.offsetTop; room = Math.max(1, el.offsetHeight - window.innerHeight) }
    const draw = () => {
      raf = 0
      const want = clamp((window.scrollY - top) / room)
      now += (want - now) * 0.16
      if (Math.abs(want - now) < 0.0004) now = want
      if (v.duration && !v.seeking) { const t = now * (v.duration - 0.05); if (Math.abs(v.currentTime - t) > 0.016) v.currentTime = t }
      if (now !== last) {
        last = now
        const up = clamp(now / 0.075)
        hello.current.style.opacity = 1 - clamp((now - 0.03) / 0.045)
        hello.current.style.visibility = now > 0.08 ? 'hidden' : 'visible'
        letters.current.forEach((l, i) => { if (!l) return; const late = (i * 37 % 13) / 13, q = clamp(up * 1.5 - late * 0.5); l.style.transform = `translate3d(0, ${(-q * q * (90 + late * 70)).toFixed(2)}vh, 0) rotate(${(q * q * ((i * 53 % 17) - 8) * 4).toFixed(2)}deg)` })
        dash.current.style.opacity = clamp((now - 0.05) / 0.04)
        alt.current.textContent = number.format(Math.round(reading(ALT, now)))
        speed.current.textContent = number.format(Math.round(reading(SPEED, now)))
        said.current.forEach((s, i) => { const [a, b] = SAID[i]; const o = clamp((now - a) / 0.018) * clamp((b - now) / 0.018); s.style.opacity = o; s.style.visibility = o ? 'visible' : 'hidden'; s.style.transform = `translate3d(0, ${((1 - clamp((now - a) / 0.018)) * 26 - (1 - clamp((b - now) / 0.018)) * 26).toFixed(1)}px, 0)` })
      }
      if (now !== want || v.seeking || v.duration && Math.abs(v.currentTime - now * (v.duration - 0.05)) > 0.016) raf = requestAnimationFrame(draw)
    }
    const ask = () => { if (!raf) raf = requestAnimationFrame(draw) }
    const resized = () => { measure(); ask() }
    // The section's height is in screens, so any change of window changes it.
    const size = new ResizeObserver(resized)
    size.observe(el); measure(); ask()
    v.addEventListener('loadeddata', ask); v.addEventListener('seeked', ask)
    window.addEventListener('scroll', ask, { passive: true }); window.addEventListener('resize', resized)
    return () => { cancelAnimationFrame(raf); size.disconnect(); v.removeEventListener('loadeddata', wake); v.removeEventListener('loadeddata', ask); v.removeEventListener('seeked', ask); window.removeEventListener('scroll', ask); window.removeEventListener('resize', resized) }
  }, [still])
  return <section ref={root} className={`fr-flight${still ? ' fr-still' : ''}`} aria-label="The start of the game">
    <div className="fr-screen">
      <video ref={film} className="fr-footage" poster={FILE('flight.jpg')} muted playsInline preload="auto" aria-hidden="true" tabIndex={-1} />
      <div ref={hello} className="fr-hello">
        <Footage name="beach" still={still} />
        <div className="fr-hello-words">
          <Name letters={letters} />
          <div className="fr-under">
            <p className="fr-hook">Something took our planet. You have a rescue ship, and a tow cable.</p>
            <div className="fr-actions">
              {mac ? <a className="fr-get" href={GAME_URL}>Download for Mac</a> : <a className="fr-get" href="#download">Get It for Mac</a>}
              <button className="fr-quiet" onClick={onFilm}>Watch the Film</button>
              <span className="fr-small">Free, 1&nbsp;GB, no account</span>
            </div>
          </div>
        </div>
      </div>
      <div ref={dash} className="fr-dash" aria-hidden="true">
        <p><b ref={alt}>6</b> m up</p>
        <p><b ref={speed}>5</b> m/s</p>
      </div>
      <div className="fr-saids">{SAID.map(([a, , side, words], i) => <p key={a} ref={(el) => { said.current[i] = el }} className={`fr-said fr-${side}`}>{words}</p>)}</div>
    </div>
    <button className="fr-motion" onClick={onStill} aria-pressed={still}>{still ? 'Turn Motion On' : 'Turn Motion Off'}</button>
  </section>
}

function Radio() {
  const [at, setAt] = useState(0)
  const call = CALLS[at]
  return <section className="fr-radio" aria-labelledby="fr-radio-title">
    <div className="fr-radio-head">
      <h2 id="fr-radio-title">They keep calling.</h2>
      <p>Finish the story and you’re the only ship with a cable. Go and get them, or don’t. The magpies hear the calls too.</p>
    </div>
    <div className="fr-call" aria-live="polite">
      <p className="fr-call-who"><b>{call.who}</b>, {call.to}</p>
      <div key={at}>{call.say.map(([who, words], i) => <p key={i} className={who === 'You' ? 'fr-you' : ''} style={{ animationDelay: `${i * 0.5}s` }}><span className="fr-sr">{who}: </span>{words}</p>)}</div>
    </div>
    <label className="fr-dial">
      <span>Turn the dial</span>
      <input type="range" name="station" min="0" max={CALLS.length - 1} step="1" value={at} onChange={(e) => setAt(Number(e.target.value))} aria-valuetext={call.who} />
      <span className="fr-ticks" aria-hidden="true">{CALLS.map((c, i) => <i key={c.who} className={i === at ? 'on' : ''} />)}</span>
    </label>
  </section>
}

export function Front({ onFilm, filmPlaying }) {
  const [still, setStill] = useState(() => Boolean(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches))
  const mac = useMemo(isMac, []), touch = useMemo(isTouch, [])
  const flip = useCallback(() => setStill((s) => !s), [])
  useEffect(() => {
    const boot = document.getElementById('boot')
    boot?.classList.add('boot-done')
    const timer = setTimeout(() => boot?.remove(), 700)
    document.documentElement.classList.add('front')
    if (window.location.hash === '#download') document.getElementById('download')?.scrollIntoView()
    return () => { clearTimeout(timer); document.documentElement.classList.remove('front'); window.scrollTo(0, 0) }
  }, [])
  const quiet = still || filmPlaying
  return <main className="fr-root">
    <a className="fr-skip" href="#download">Skip to the download</a>
    <nav className="fr-nav" aria-label="Site"><a href="#web">Play the Old Web Game</a></nav>

    <Flight still={still} onFilm={onFilm} onStill={flip} mac={mac} />

    <section className="fr-story">
      <Footage name="worlds" still={quiet} />
      <div>
        <h2>Something out here collects planets.</h2>
        <p>It picked ours up in one night, with everybody on it, and put it down beside a black hole, next to a world it took from somebody else.</p>
        <p>Your sister Wren flew off to find out why. She hasn’t come back.</p>
      </div>
    </section>

    <div className="fr-cuts">
      <section className="fr-cut fr-cut-tow">
        <img className="fr-footage" src={FILE('tow.jpg')} width="1600" height="900" loading="lazy" alt="The game on screen: a red fishing boat hangs under the ship on a cable, high over the coast, among falling rocks. A marker shows where to put it down." />
        <div><h2>It’s heavier than you are.</h2><p>Hook the boat and it swings, drags, and takes twice as long to stop. The game tells you every key when you need it, just like this.</p></div>
      </section>
      <section className="fr-cut fr-cut-magpies">
        <Footage name="magpies" still={quiet} />
        <div><h2>You haven’t got a gun.</h2><p>The magpies are machines, and they take anything that shines. That includes your ship. What you have is a cable, and a sky full of rocks. Grab one. Throw it. Then meet the thing they’ve been feeding.</p></div>
      </section>
      <section className="fr-cut fr-cut-frost">
        <Footage name="frost" still={quiet} />
        <div><h2>Land on any of it.</h2><p>If you can see a world, you can fly there, set down wherever you like, and get out and walk.</p></div>
      </section>
      <section className="fr-cut fr-cut-juno">
        <Footage name="juno" still={quiet} />
        <div><h2>Someone’s in.</h2><p>Every light on the ground is a town, with rooms and people. Juno keeps this one lit for the boats.</p></div>
      </section>
      <section className="fr-cut fr-cut-hole">
        <Footage name="hole" still={quiet} />
        <div><h2>Home is on the other side.</h2><p>You fly this part yourself.</p></div>
      </section>
    </div>

    <Radio />

    <section className="fr-download" id="download" aria-labelledby="fr-download-title">
      <Footage name="beach" still={quiet} />
      <div className="fr-download-in">
        <h2 id="fr-download-title">The ship’s on the beach.</h2>
        {touch
          ? <p className="fr-elsewhere">The game runs on a Mac. Open <b translate="no">periapsiszero.dev</b> on one to download it.</p>
          : <p><a className="fr-get fr-get-big" href={GAME_URL}>Download for Mac</a></p>}
        <p className="fr-needs">Free. 1&nbsp;GB to download, 1.6&nbsp;GB once it’s open. Needs macOS&nbsp;12 or newer. It was made and tested on a MacBook&nbsp;Air with an M4, and nobody has tried it on an Intel Mac yet.</p>
        <h3>Opening it the first time</h3>
        <ol>
          <li>Open the zip and drag <b translate="no">Periapsis Zero</b> into Applications.</li>
          <li>Open it. macOS will say it couldn’t check the app. Click <b>Done</b>.</li>
          <li>In <b>System Settings</b>, go to <b>Privacy &amp; Security</b>, scroll down, and click <b>Open Anyway</b>.</li>
        </ol>
        <p className="fr-needs">You only do this once. It happens because the game hasn’t been through Apple’s paid check.</p>
      </div>
    </section>

    <section className="fr-old">
      <h2>Not on a Mac?</h2>
      <p>Before this there was a smaller <span translate="no">Periapsis Zero</span>, and it still runs {touch ? 'in a computer’s browser. On a phone you can fly its real space missions' : 'in your browser, on any computer'}.</p>
      <a className="fr-quiet" href="#web">Play the Old Web Game</a>
    </section>

    <footer className="fr-foot">
      <p>Everything on this page was recorded in the game. The flight at the top is one take, sped up.</p>
      <p>Made by Ishaan Jha. Music by Scott Buckley (CC&nbsp;BY&nbsp;4.0). <a href={FEEDBACK_URL} target="_blank" rel="noreferrer">Report a Problem</a></p>
    </footer>
  </main>
}
