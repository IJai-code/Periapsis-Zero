"""The Reach's music, made in code: one song, "Wayfarers", in five parts,
each the length of the same loop so they play in step wherever they are
heard, plus the music for the end of a loop and the waking chime.

    python3 art/audio/reach_music.py game/audio/reach

Writes 22,050 Hz mono WAVs:
  banjo.wav     Mara, at Hearth's campfire: a forward roll on the chords
  flute.wav     Okafor, at the observatory: the tune
  harmonica.wav Renn, on Verdance: the chords, breathing
  drums.wav     Vex, on Ashfall: hand drums
  choir.wav     the Choir's songlines and the Engine: a hum on the roots
  end.wav       the last minute of a loop: the hum rising, a music box
  wake.wav      a soft chime as the eyes open
  launch.wav    the first lift-off of a morning: the banjo and the tune
  intro.wav     the first-run film (ReachIntro), 70 s, cut to its shots:
                a heartbeat and a clock at the Nadir, chords rising along
                the gleam, the tune at Hearthstone, the clock racing through
                the morning, a held breath, the nova, a music box under the
                title
                together over a choir that swells, once through

The song is in D, 92 beats a minute, sixteen bars of four, about 41.7 s.
Plain Python (no numpy). Since 2026-12-19 every pitched part is played on
recorded instruments (MuseScore General's banjo, flute, harmonica, choir,
celesta, vibraphone, harp and congas; MIT, in art/audio/samples, taken out
by sf2_extract.py), each note at its exact equal-tempered pitch, then
played into a room. The heartbeat, the clock, the drones and the nova's
boom are still made here.
"""
import json
import math
import os
import random
import struct
import sys
import wave

RATE = 22050
BPM = 92.0
BEAT = 60.0 / BPM
# Since 2026-12-19 the song is two sections of sixteen bars, A then B
# (it was A alone, a 42 s loop heard over and over): 83 s before it comes
# round. Every part is the full 32 bars, so they stay in step.
BARS = 32
A_BARS = 16
LENGTH = BARS * 4 * BEAT
N = int(LENGTH * RATE)
A_LENGTH = A_BARS * 4 * BEAT

# Chords by bar: root semitone above D, and minor or not.
# A: D Bm G A | D F#m G A | Bm G D A | G A D D
# B: Bm G D A | Bm G Em A | G A F#m Bm | G A D D
CHORDS = [(0, False), (9, True), (5, False), (7, False), (0, False), (4, True), (5, False), (7, False),
          (9, True), (5, False), (0, False), (7, False), (5, False), (7, False), (0, False), (0, False),
          (9, True), (5, False), (0, False), (7, False), (9, True), (5, False), (2, True), (7, False),
          (5, False), (7, False), (4, True), (9, True), (5, False), (7, False), (0, False), (0, False)]
D3 = 146.83


def freq(semi, base=D3):
    return base * 2.0 ** (semi / 12.0)


def chord_tones(bar):
    root, minor = CHORDS[bar % BARS]
    return [root, root + (3 if minor else 4), root + 7]


def limit(chans, ceiling=0.97, block=64, release=0.92):
    """A look-ahead peak limiter, by blocks: each block's gain is the least
    its own peak and its neighbours' allow, let back up slowly, and eased
    between blocks, so a loud part's few peaks are turned down without the
    crackle of clipping them."""
    n = len(chans[0])
    nb = (n + block - 1) // block
    g = []
    for b in range(nb):
        pk = max(max(abs(v) for v in c[b * block:(b + 1) * block]) for c in chans)
        g.append(min(1.0, ceiling / pk) if pk > 0 else 1.0)
    sm = []
    cur = 1.0
    for b in range(nb):
        target = min(g[b], g[b + 1] if b + 1 < nb else 1.0, g[b - 1] if b > 0 else 1.0)
        cur = target if target < cur else cur + (target - cur) * (1 - release)
        sm.append(cur)
    for c in chans:
        for b in range(nb):
            g0 = sm[b]
            g1 = sm[b + 1] if b + 1 < nb else g0
            lo = b * block
            for i in range(lo, min(n, lo + block)):
                c[i] *= g0 + (g1 - g0) * (i - lo) / block


def write(path, samples, peak=0.85, gain_db=0.0):
    """Mono (a list) or stereo (a pair of lists), normalised to `peak`, then
    trimmed by gain_db (to keep its loudness in the game's mix; a lift is
    limited)."""
    chans = list(samples) if isinstance(samples, tuple) else [samples]
    m = max(1e-6, max(max(abs(v) for v in c) for c in chans))
    k = peak / m * 10 ** (gain_db / 20.0)
    if gain_db > 0:
        for c in chans:
            for i in range(len(c)):
                c[i] *= k
        limit(chans, 0.97)
        k = 1.0
    frames = bytearray()
    for vals in zip(*chans):
        for v in vals:
            frames += struct.pack('<h', int(max(-1.0, min(1.0, v * k)) * 32000))
    with wave.open(path, 'wb') as w:
        w.setnchannels(len(chans))
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(frames))
    print('wrote', path, f'{len(chans[0]) / RATE:.1f} s', 'stereo' if len(chans) == 2 else 'mono')


def add(buf, start, data, gain=1.0):
    """Mix `data` into `buf` from sample `start`, wrapping (seamless loop)."""
    n = len(buf)
    for i, v in enumerate(data):
        buf[(start + i) % n] += v * gain


# --- Recorded instruments, rooms (since 2026-12-19) ------------------------------------
# Every pitched part is played on recorded instruments, MuseScore General's
# (MIT; samples/LICENSE-MuseScore_General.md), taken out of the SoundFont by
# sf2_extract.py. The synthesised voices before them (formant choirs, bells
# and tines at their real, inharmonic overtones) clashed with the chords: a
# bell's minor-third partial under a major arpeggio is what the waking chime
# opened the game on. Each note is the recording played at exactly the
# equal-tempered pitch asked for (A = 440), through the SoundFont's own
# tuning of that sample and its own envelope. Then every part is played
# into a room (a Schroeder-Moorer reverb, Freeverb's comb-and-allpass
# design), the loops' rooms wrapped so their tails ring on into their own
# beginnings.

SAMPLES = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'samples')
_manifest = {}
_wavs = {}
_level = {}
# How loud a note of each instrument is (RMS over its first 0.7 s), so the
# parts keep the balance they had: roughly what each synthesised voice was.
LEVEL = {'banjo': 0.45, 'flute': 0.6, 'harmonica': 0.62, 'congas': 0.3, 'choir': 1.3,
         'musicbox': 0.55, 'vibes': 0.55, 'harp': 0.45}
REF = {'banjo': 66, 'flute': 69, 'harmonica': 69, 'congas': 63, 'choir': 45,
       'musicbox': 81, 'vibes': 69, 'harp': 69}


def _zones(inst):
    if not _manifest:
        with open(os.path.join(SAMPLES, 'manifest.json')) as fp:
            _manifest.update(json.load(fp))
    return _manifest[inst]


def _wav(name):
    if name not in _wavs:
        with wave.open(os.path.join(SAMPLES, name)) as w:
            assert w.getframerate() == RATE
            raw = w.readframes(w.getnframes())
        _wavs[name] = [v / 32768.0 for v in struct.unpack('<%dh' % (len(raw) // 2), raw)]
    return _wavs[name]


def midi(f):
    return 69.0 + 12.0 * math.log2(f / 440.0)


def _note(inst, f, held, release):
    key = midi(f)
    k = int(round(key))
    zs = [z for z in _zones(inst) if z['lo'] <= k <= z['hi']]
    if not zs:
        zs = [min(_zones(inst), key=lambda z: min(abs(z['lo'] - k), abs(z['hi'] - k)))]
    rel = min(z['release'] for z in zs) if release is None else release
    rel = max(rel, 0.01)
    n = int((held + rel) * RATE)
    out = [0.0] * n
    for z in zs:
        d = _wav(z['file'])
        # From the zone's own key (as the SoundFont tunes it, and as
        # sample_tuning.py measured it) to f.
        step = 2.0 ** ((key - z['root']) / 12.0 + (z['cents'] + z.get('fix', 0.0)) / 1200.0)
        loops = z['loops']
        end = len(d) - 40 if loops else len(d) - 2
        jump = 0.0
        if loops:
            jump = z['period'] * max(1, int((end - z['loop_from']) / z['period']))
        att, hold, dec = max(z['attack'], 0.002), z['hold'], max(z['decay'], 0.002)
        sus_db = 20.0 * math.log10(max(z['sustain'], 1e-5))
        g = z['gain']
        p = 0.0
        lvl0 = 0.0
        e = 0.0
        db_rel = None
        done = False
        for blk in range(0, n, 32):
            t = (blk + 32) / RATE
            # The SoundFont's volume envelope: a rise, a hold, a fall in
            # decibels to the sustain level (100 dB in `decay` seconds),
            # and from the key's release a fall of 100 dB in `rel`.
            if t < held:
                if t < att:
                    e = t / att
                else:
                    tt = t - att - hold
                    e = 10.0 ** (max(sus_db, -100.0 * tt / dec) / 20.0) if tt > 0 else 1.0
                lvl = e
            else:
                if db_rel is None:
                    db_rel = 20.0 * math.log10(max(e, 1e-5))
                db = db_rel - 100.0 * (t - held) / rel
                lvl = 10.0 ** (db / 20.0) if db > -100.0 else 0.0
            top = min(n, blk + 32)
            dl = (lvl - lvl0) / (top - blk)
            a0 = lvl0
            for i in range(blk, top):
                if p >= end:
                    if not loops:
                        done = True
                        break
                    p -= jump
                i0 = int(p)
                a = d[i0]
                out[i] += (a + (d[i0 + 1] - a) * (p - i0)) * a0 * g
                a0 += dl
                p += step
            lvl0 = lvl
            if done:
                break
    return out


def note(inst, f, held, amp=1.0, release=None):
    """One recorded note of `inst` at f Hz: held `held` seconds, then let go
    (a fall of 100 dB in its own release time, or in `release` seconds).
    Every layer the SoundFont plays for that key, summed; scaled so the
    instrument sits at its LEVEL."""
    if inst not in _level:
        ref = _note(inst, 440.0 * 2.0 ** ((REF[inst] - 69) / 12.0), 0.6, 0.1)
        rms = math.sqrt(sum(v * v for v in ref) / len(ref)) or 1e-9
        _level[inst] = LEVEL[inst] / rms
    g = _level[inst] * amp
    return [v * g for v in _note(inst, f, held, release)]


COMBS = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
ALLPASSES = [556, 441, 341, 225]


def _room(x, room, damp, spread):
    k = RATE / 44100.0
    combs = [[0.0] * max(8, int((c + spread) * k)) for c in COMBS]
    aps = [[0.0] * max(4, int((a + spread) * k)) for a in ALLPASSES]
    ci = [0] * 8
    ai = [0] * 4
    store = [0.0] * 8
    fb = room * 0.28 + 0.7
    d1 = damp * 0.4
    d2 = 1.0 - d1
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        inp = v * 0.015
        acc = 0.0
        for c in range(8):
            buf = combs[c]
            j = ci[c]
            y = buf[j]
            st = y * d2 + store[c] * d1
            store[c] = st
            buf[j] = inp + st * fb
            j += 1
            ci[c] = 0 if j == len(buf) else j
            acc += y
        for a in range(4):
            buf = aps[a]
            j = ai[a]
            b = buf[j]
            buf[j] = acc + b * 0.5
            acc = b - acc
            j += 1
            ai[a] = 0 if j == len(buf) else j
        out[i] = acc
    return out


def _rms(x):
    return math.sqrt(sum(v * v for v in x) / max(1, len(x))) or 1e-9


def reverb(dry, wet=0.2, room=0.75, damp=0.45, loop=True, stereo=False, pre=0.018):
    """The part played into a room. A loop's room is wrapped: its last
    seconds go in first, so the tail at the end rings on into the start
    and the loop stays seamless. Mono, or a stereo pair (two rooms a few
    samples apart, as Freeverb does) for the music that isn't placed in
    the world."""
    n = len(dry)
    warm = min(n, int(4.0 * RATE)) if loop else 0
    lag = int(pre * RATE)
    src = (dry[n - warm:] if warm else []) + dry
    src = [0.0] * lag + src
    rooms = [_room(src, room, damp, 0)] + ([_room(src, room, damp, 23)] if stereo else [])
    level = _rms(dry)
    outs = []
    for r in rooms:
        r = r[lag + warm:lag + warm + n]
        g = wet * level / _rms(r)
        outs.append([d + v * g for d, v in zip(dry, r)])
    return (outs[0], outs[1]) if stereo else outs[0]


def fade_tail(x, seconds=0.8):
    """A one-shot's room cut off by the file's end: faded, not chopped."""
    chans = list(x) if isinstance(x, tuple) else [x]
    m = int(seconds * RATE)
    for c in chans:
        n = len(c)
        for i in range(max(0, n - m), n):
            c[i] *= (n - i) / m
    return x


def pluck(f, seconds, bright=0.6):
    """A harp string, `seconds` long (the film's gleam)."""
    return note('harp', f, seconds * 0.6, 1.0, seconds * 0.4)


def tine(f, seconds, amp=1.0, decay=2.6):
    """A music box's tine (the recorded celesta), `seconds` long."""
    return note('musicbox', f, seconds * 0.55, amp, seconds * 0.45)


def bell(f, seconds, amp=1.0, decay=1.6):
    """A struck bar (the recorded vibraphone), `seconds` long."""
    return note('vibes', f, seconds * 0.6, amp * 0.5, seconds * 0.4)


def banjo():
    buf = [0.0] * N
    # Forward roll: thumb on the root, middle on the fifth, index on the
    # third, eighth notes, in a banjo's own register (the synthesised one's
    # fingers went an octave above any banjo's neck).
    pattern = [0, 2, 1, 2, 0, 2, 1, 2]
    # B: a backward roll, the fifth leading.
    pattern_b = [2, 1, 0, 1, 2, 1, 0, 1]
    for bar in range(BARS):
        tones = chord_tones(bar)
        for k in range(8):
            t = (bar * 4 + k * 0.5) * BEAT
            which = (pattern_b if bar >= A_BARS else pattern)[k]
            f = freq(tones[which], D3 * 2)
            add(buf, int(t * RATE), note('banjo', f, 0.9, 1.0, 0.35), 0.32 if which else 0.4)
    return buf


# The tune: (bar, beat, semitone above D4, beats).
TUNE = [
    (0, 0, 9, 1.5), (0, 1.5, 7, 0.5), (0, 2, 4, 2),
    (1, 0, 2, 1), (1, 1, 4, 1), (1, 2, 0, 2),
    (2, 0, 2, 1.5), (2, 1.5, 4, 0.5), (2, 2, 7, 2),
    (3, 0, 9, 1), (3, 1, 7, 1), (3, 2, 4, 2),
    (4, 0, 9, 1.5), (4, 1.5, 11, 0.5), (4, 2, 14, 2),
    (5, 0, 11, 1), (5, 1, 9, 1), (5, 2, 7, 2),
    (6, 0, 7, 1), (6, 1, 9, 1), (6, 2, 12, 1), (6, 3, 11, 1),
    (7, 0, 7, 3), (7, 3, 4, 1),
    (8, 0, 2, 1.5), (8, 1.5, 4, 0.5), (8, 2, 7, 2),
    (9, 0, 7, 1), (9, 1, 9, 1), (9, 2, 12, 2),
    (10, 0, 9, 1.5), (10, 1.5, 7, 0.5), (10, 2, 4, 2),
    (11, 0, 9, 1), (11, 1, 7, 1), (11, 2, 4, 2),
    (12, 0, 4, 1), (12, 1, 7, 1), (12, 2, 9, 2),
    (13, 0, 11, 1), (13, 1, 9, 1), (13, 2, 7, 2),
    (14, 0, 2, 2), (14, 2, 4, 2),
    (15, 0, 0, 4),
    # B: it starts high and comes down, round the minor chords, and climbs
    # back to the A's first note.
    (16, 0, 16, 2), (16, 2, 14, 1), (16, 3, 12, 1),
    (17, 0, 12, 1.5), (17, 1.5, 11, 0.5), (17, 2, 9, 2),
    (18, 0, 7, 1), (18, 1, 9, 1), (18, 2, 12, 2),
    (19, 0, 11, 2), (19, 2, 7, 2),
    (20, 0, 16, 1.5), (20, 1.5, 14, 0.5), (20, 2, 12, 1), (20, 3, 11, 1),
    (21, 0, 9, 2), (21, 2, 7, 1), (21, 3, 5, 1),
    (22, 0, 9, 1), (22, 1, 5, 1), (22, 2, 2, 2),
    (23, 0, 7, 3), (23, 3, 11, 1),
    (24, 0, 12, 2), (24, 2, 14, 1), (24, 3, 12, 1),
    (25, 0, 11, 2), (25, 2, 14, 2),
    (26, 0, 16, 2), (26, 2, 11, 1), (26, 3, 7, 1),
    (27, 0, 9, 3), (27, 3, 12, 1),
    (28, 0, 12, 1.5), (28, 1.5, 11, 0.5), (28, 2, 9, 2),
    (29, 0, 7, 1), (29, 1, 11, 1), (29, 2, 14, 2),
    (30, 0, 12, 2), (30, 2, 7, 2),
    (31, 0, 12, 3), (31, 3, 7, 1),
]


def flute():
    buf = [0.0] * N
    for bar, beat, semi, beats in TUNE:
        start = int((bar * 4 + beat) * BEAT * RATE)
        add(buf, start, note('flute', freq(semi, D3 * 2), beats * BEAT, 1.0, 0.18), 0.5)
    return buf


def harmonica():
    buf = [0.0] * N
    # The chords, breathed: root, third and the root an octave up, a half
    # bar each.
    # In B, slower: one long breath a bar.
    for bar in range(BARS):
        tones = chord_tones(bar)
        breaths = 1 if bar >= A_BARS else 2
        for half in range(breaths):
            start = int((bar * 4 + half * 4 / breaths) * BEAT * RATE)
            for semi in tones[:2] + [tones[0] + 12]:
                add(buf, start, note('harmonica', freq(semi, D3 * 2), 4 / breaths * BEAT - 0.05, 1.0, 0.12), 0.16 if breaths == 2 else 0.13)
    return buf


def drums():
    buf = [0.0] * N

    def hit(key):
        return note('congas', 440.0 * 2.0 ** ((key - 69) / 12.0), 0.5, 1.0, 0.1)

    low = hit(64)
    mid = hit(63)
    slap = hit(62)
    # A two-bar pattern on eighths: low, rest, slap, mid...
    pattern = [low, None, slap, mid, low, mid, slap, None, low, None, slap, mid, low, slap, mid, slap]
    for bar in range(0, BARS, 2):
        for k, h in enumerate(pattern):
            if h is None:
                continue
            t = (bar * 4 + k * 0.5) * BEAT
            add(buf, int(t * RATE), h, 0.5 if h is low else 0.38)
    return buf


def pad(roots, seconds, swell_from=0.0, swell_to=1.0, bright=1.0):
    """A choir on each root (the recorded choir's "ah"), swelling from
    swell_from to swell_to; darker (a gentle low-pass) as `bright` falls."""
    n = int(seconds * RATE)
    out = [0.0] * n
    for semi in roots:
        v = note('choir', freq(semi, D3), max(0.1, seconds - 0.6), 1.0, 0.6)
        for i in range(min(n, len(v))):
            out[i] += v[i]
    k = 1.0 - math.exp(-2.0 * math.pi * (1800.0 + 7000.0 * bright) / RATE)
    lp = 0.0
    for i in range(n):
        lp += (out[i] - lp) * k
        out[i] = lp * (swell_from + (swell_to - swell_from) * (i / n))
    return out


def choir():
    buf = [0.0] * N
    for bar in range(0, BARS, 2):
        root, _ = CHORDS[bar]
        p = pad([root - 12, root - 5], 2 * 4 * BEAT + 0.4, 0.6, 0.6, 0.6)
        # Fade each chord in and out.
        m = len(p)
        for i in range(m):
            p[i] *= min(1.0, i / (RATE * 0.8)) * min(1.0, (m - i) / (RATE * 0.8))
        add(buf, int(bar * 4 * BEAT * RATE), p, 0.12)
    return buf


def musicbox():
    """Tock's music box at the Nadir: the tune's chords, a note a beat,
    high and slow. The same bars as every other part, so it joins them."""
    buf = [0.0] * N
    rng = random.Random(17)
    for bar in range(BARS):
        tones = chord_tones(bar)
        # Up the chord and back to its fifth: four notes a bar.
        for beat, semi in enumerate((tones[0], tones[2], tones[1] + 12, tones[2])):
            if bar == BARS - 1 and beat > 0:
                break
            f = freq(semi, D3 * 4)
            start = int((bar * 4 + beat) * BEAT * RATE)
            gain = 0.5 if beat == 0 else rng.uniform(0.28, 0.36)
            add(buf, start, tine(f, 1.8, gain, 2.6))
    return buf


def end():
    seconds = 60.0
    n = int(seconds * RATE)
    out = pad([0 - 12, 7 - 12, 0], seconds, 0.05, 1.0, 0.8)
    # A music box falling through the chords, slower toward the end.
    rng = random.Random(13)
    notes = [14, 9, 7, 4, 2, 7, 4, 2, 0, 4, 2, -3]
    t = 4.0
    k = 0
    while t < seconds - 3.0:
        semi = notes[k % len(notes)]
        f = freq(semi, D3 * 4)
        for i, v in enumerate(tine(f, 1.6, 0.5, 3.0)):
            j = int(t * RATE) + i
            if j >= n:
                break
            out[j] += v
        t += 0.75 + (t / seconds) * 0.9 + rng.uniform(-0.05, 0.05)
        k += 1
    return out


def wake():
    seconds = 4.0
    n = int(seconds * RATE)
    out = [0.0] * n
    for k, semi in enumerate([0, 7, 12, 16, 19]):
        f = freq(semi, D3 * 2)
        start = int(k * 0.22 * RATE)
        for i, v in enumerate(bell(f, (n - start) / RATE, 0.4, 1.6)):
            out[start + i] += v
    return out


def launch():
    b = banjo()
    f = flute()
    c = choir()
    n = len(b)
    out = [0.0] * n
    # (The A section only: the lift-off is 42 s.)
    n = int(A_LENGTH * RATE)
    out = [0.0] * n
    swell = pad([0 - 12, 7 - 12], A_LENGTH, 0.1, 1.0, 0.7)
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 2.5) * min(1.0, (A_LENGTH - t) / 6.0)
        out[i] = (b[i] * 0.8 + f[i] * 0.9 + c[i] * 0.6 + swell[i] * 0.07) * env
    return out


def intro():
    """The film's score; its times are ReachIntro's (keep them together)."""
    seconds = 70.0
    n = int(seconds * RATE)
    out = [0.0] * n
    rng = random.Random(21)

    def at(t):
        return int(t * RATE)

    def tone(t0, dur, f, amp, decay=0.0, attack=0.01, harm=0.0):
        for i in range(int(dur * RATE)):
            j = at(t0) + i
            if j >= n:
                break
            t = i / RATE
            env = min(1.0, t / attack) * (math.exp(-t * decay) if decay > 0 else min(1.0, (dur - t) / 0.4))
            ph = 2 * math.pi * f * t
            out[j] += (math.sin(ph) + harm * math.sin(2 * ph)) * amp * env

    def beat(t0, amp):
        # A heartbeat: a pitched-down thump, twice.
        for k, (dt, g) in enumerate(((0.0, 1.0), (0.28, 0.7))):
            for i in range(int(0.5 * RATE)):
                j = at(t0 + dt) + i
                if j >= n:
                    break
                t = i / RATE
                f = 62.0 * math.exp(-t * 6.0) + 38.0
                out[j] += math.sin(2 * math.pi * f * t) * math.exp(-t * 9.0) * amp * g

    def tick(t0, amp):
        # A dry click: noise, differenced to take its body out, and a
        # trace of a D (D7) so it sits in the key instead of whining.
        last = 0.0
        f = freq(48)
        for i in range(int(0.04 * RATE)):
            j = at(t0) + i
            if j >= n:
                break
            t = i / RATE
            x = rng.uniform(-1, 1)
            out[j] += ((x - last) * 0.5 + math.sin(2 * math.pi * f * t) * 0.12) * math.exp(-t * 170.0) * amp
            last = x

    def pad_at(t0, roots, dur, a0, a1, gain, bright=0.6, glide=0.0):
        p = pad(roots, dur, a0, a1, bright)
        m = len(p)
        for i in range(m):
            j = at(t0) + i
            if j >= n:
                break
            fade = min(1.0, i / (RATE * 1.2)) * min(1.0, (m - i) / (RATE * 1.5))
            out[j] += p[i] * fade * gain

    # A. The Nadir (0-14): a sub drone, a heartbeat, a clock.
    tone(0.0, 15.0, freq(-24), 0.32, attack=4.0)
    tone(0.0, 15.0, freq(-17), 0.25, attack=6.0)
    t = 1.2
    while t < 14.0:
        beat(t, 0.9)
        t += 1.6
    t = 0.6
    while t < 14.0:
        tick(t, 0.10 + 0.08 * (t / 14.0))
        t += 0.8
    # B. The gleam (14-30): chords rising, a slow arpeggio.
    # D minor, B flat, F, C: each pad a true triad, each arpeggio on the
    # same chord's notes (a minor arpeggio over a major chord, as it was,
    # sounds out of tune).
    river = [([-12, -5, 3], 0, True), ([-16, -12, -9], -4, False), ([-9, -5, -2], 3, False), ([-14, -10, -7], -2, False)]
    for k, (roots, _b, _m) in enumerate(river):
        pad_at(14.0 + k * 4.0, roots, 4.6, 0.3 + k * 0.15, 0.5 + k * 0.15, 0.24)
    t = 14.0
    k = 0
    while t < 30.0:
        _r, base, minor = river[min(3, int((t - 14.0) / 4.0))]
        third = 3 if minor else 4
        arp = [0, third, 7, 12, 12 + third, 12, 7, third]
        f = freq(arp[k % 8] + base, D3 * 2)
        for i, v in enumerate(pluck(f, 0.9, 0.5)):
            j = at(t) + i
            if j < n:
                out[j] += v * (0.55 + 0.5 * (t - 14.0) / 16.0)
        t += BEAT / 2
        k += 1
    # C. Hearthstone (30-44): the major chord opens, and the tune.
    bar_s = 4 * BEAT
    for bar in range(6):
        root, minor = CHORDS[bar]
        third = 3 if minor else 4
        pad_at(30.0 + bar * bar_s, [root - 12, root - 5, root + third - 12], bar_s + 0.5, 0.7, 0.8, 0.13, 0.8)
    fl = flute()
    for i in range(min(len(fl), at(14.0))):
        j = at(30.0) + i
        if j < n:
            out[j] += fl[i] * 0.9 * min(1.0, i / (RATE * 1.0)) * min(1.0, (at(14.0) - i) / (RATE * 1.5))
    # D. The morning racing past (44-56): the clock faster and faster, the
    # choir rising, the heartbeat back.
    t = 44.0
    while t < 55.6:
        k = (t - 44.0) / 11.6
        tick(t, 0.16 + 0.35 * k)
        t += 0.55 * (1.0 - k) ** 1.6 + 0.035
    # G, A, B minor, then A held and swelling: it wants to land on D, and
    # does, with the nova.
    for k, (root, minor, t0) in enumerate(((5, False, 44.0), (7, False, 47.0), (9, True, 50.0), (7, False, 53.0))):
        third = 3 if minor else 4
        pad_at(t0, [root - 12, root - 5, root + third - 12, root], 3.4 if k < 3 else 4.2, 0.4 + k * 0.2, 0.6 + k * 0.25, 0.22, 0.9)
    t = 46.0
    while t < 56.0:
        beat(t, 0.8)
        t += 1.2 - 0.6 * (t - 46.0) / 10.0
    # The held breath (56-57.2): one thin tone, rising.
    for i in range(at(1.4)):
        j = at(55.9) + i
        tt = i / RATE
        f = freq(31)
        out[j] += math.sin(2 * math.pi * f * tt) * 0.05 * min(1.0, tt / 0.3)
    # The nova (57.2): a boom and the whole chord, all octaves.
    for i in range(at(6.0)):
        j = at(57.2) + i
        if j >= n:
            break
        tt = i / RATE
        f = 48.0 * math.exp(-tt * 1.4) + 22.0
        out[j] += math.sin(2 * math.pi * f * tt) * math.exp(-tt * 1.1) * 1.6
        out[j] += rng.uniform(-1, 1) * math.exp(-tt * 3.5) * 0.5
    tone(57.2, 9.0, freq(-24), 0.11, decay=0.35, attack=0.02, harm=0.2)
    pad_at(57.2, [-12, -5, 0, 4, 7], 9.0, 1.0, 0.25, 0.3, 0.9)
    for k, semi in enumerate((12, 16, 19, 24)):
        for i, v in enumerate(bell(freq(semi), 6.0, 0.5)):
            j = at(57.2 + k * 0.03) + i
            if j < n:
                out[j] += v
    # The title (59-70): a music box on the tune's first notes, a last chime.
    notes = [14, 9, 7, 4, 2, 7, 4, 2, 0]
    t = 59.5
    for semi in notes:
        for i, v in enumerate(tine(freq(semi, D3 * 4), 1.8, 0.32, 2.6)):
            j = at(t) + i
            if j < n:
                out[j] += v
        t += 0.62
    pad_at(59.0, [-12, -5, 0], 10.5, 0.5, 0.0, 0.14, 0.4)
    for k, semi in enumerate([0, 7, 12, 16, 19]):
        for i, v in enumerate(bell(freq(semi, D3 * 2), 3.4, 0.16, 1.6)):
            j = at(66.5 + k * 0.22) + i
            if j < n:
                out[j] += v
    # The whole of it, its ends soft.
    for i in range(n):
        tt = i / RATE
        out[i] *= min(1.0, tt / 1.5) * min(1.0, (seconds - tt) / 2.0)
    return out


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    only = sys.argv[2:]
    # The rooms: the parts placed in the world (heard from where they are
    # played) a little, mono; the rest, heard as score, in stereo.
    ROOMS = {
        'banjo': dict(wet=0.26, room=0.64, damp=0.5),
        'flute': dict(wet=0.3, room=0.72, damp=0.4),
        'harmonica': dict(wet=0.26, room=0.64, damp=0.5),
        'drums': dict(wet=0.22, room=0.58, damp=0.55),
        'choir': dict(wet=0.45, room=0.9, damp=0.3),
        'musicbox': dict(wet=0.35, room=0.78, damp=0.35),
        'end': dict(wet=0.38, room=0.86, damp=0.35, loop=False, stereo=True),
        'wake': dict(wet=0.42, room=0.8, damp=0.35, loop=False, stereo=True),
        'launch': dict(wet=0.26, room=0.8, damp=0.4, loop=False, stereo=True),
        'intro': dict(wet=0.32, room=0.86, damp=0.35, loop=False, stereo=True),
    }
    # Each part's loudness kept where the old one sat in the mix (measured,
    # EBU R128, against the parts as they were before 2026-12-19; set again
    # for the recorded instruments).
    TRIM = {'banjo': -5.7, 'flute': 2.8, 'harmonica': 6.0, 'drums': 2.1, 'choir': 1.0, 'musicbox': 6.4, 'end': -1.5, 'wake': -2.5, 'launch': -0.9, 'intro': -4.2}
    for name, fn in (('banjo', banjo), ('flute', flute), ('harmonica', harmonica), ('drums', drums), ('choir', choir), ('musicbox', musicbox), ('end', end), ('wake', wake), ('launch', launch), ('intro', intro)):
        if only and name not in only:
            continue
        x = reverb(fn(), **ROOMS[name])
        if not ROOMS[name].get('loop', True):
            fade_tail(x, 0.6)
        write(os.path.join(out, f'{name}.wav'), x, gain_db=TRIM.get(name, 0.0))
