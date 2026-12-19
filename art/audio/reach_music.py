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
Plain Python (no numpy): each part is synthesised sample by sample, then
played into a room (since 2026-12-19: voices from formants, tines and bells
at their real overtones, a reverb; about 6 minutes to make them all).
"""
import math
import os
import random
import struct
import sys
import wave

RATE = 22050
BPM = 92.0
BEAT = 60.0 / BPM
BARS = 16
LENGTH = BARS * 4 * BEAT
N = int(LENGTH * RATE)

# Chords by bar: root semitone above D, and minor or not.
CHORDS = [(0, False), (9, True), (5, False), (7, False), (0, False), (4, True), (5, False), (7, False),
          (9, True), (5, False), (0, False), (7, False), (5, False), (7, False), (0, False), (0, False)]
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


# --- Voices, tines, rooms (since 2026-12-19) ------------------------------------------
# The parts were sine waves in a dry room: a flute of three sines, a choir
# that was an organ, a music box of two. What makes an instrument sound
# like one is the shape of its spectrum and the room it is heard in, so:
# voices are built from all their harmonics shaped by the mouth's
# resonances (formants); tines and bells ring at their true, out-of-tune
# overtones; and every part is played into a room (a Schroeder-Moorer
# reverb, the comb-and-allpass design of Freeverb), the loops' rooms
# wrapped so their tails ring on into their own beginnings.

NYQ = RATE * 0.45
_noise_rng = random.Random(99)
NOISE = [_noise_rng.uniform(-1.0, 1.0) for _ in range(1 << 16)]

# Vowel formants: (centre Hz, bandwidth Hz, level).
VOWELS = {
    'mm': [(260, 60, 1.0), (1200, 180, 0.05), (2500, 250, 0.03)],
    'oo': [(310, 70, 1.0), (870, 90, 0.32), (2250, 140, 0.07)],
    'oh': [(460, 80, 1.0), (820, 90, 0.55), (2800, 160, 0.12)],
    'ah': [(730, 90, 1.0), (1090, 110, 0.5), (2440, 160, 0.22)],
}


def spectrum_table(f, gain, size=2048, rng=None, rms=0.75, tilt=0.55):
    """One cycle of a tone at f: every harmonic under the Nyquist limit at
    gain(harmonic's frequency), random phases (so no buzzy peak), scaled
    to the given RMS. Played back by phase, it is the tone at any pitch
    near f."""
    rng = rng or random.Random(int(f))
    tab = [0.0] * size
    power = 0.0
    k = 1
    while k * f < NYQ and k <= 80:
        a = gain(k * f) / k ** tilt
        if a > 1e-4:
            ph = rng.uniform(0, 2 * math.pi)
            w = 2 * math.pi * k / size
            for i in range(size):
                tab[i] += a * math.sin(w * i + ph)
            power += a * a / 2
        k += 1
    g = rms / math.sqrt(max(power, 1e-9))
    tab = [v * g for v in tab]
    tab.append(tab[0])
    return tab


def formant_gain(vowel):
    fs = VOWELS[vowel]

    def g(fk):
        v = 0.03
        for c, bw, a in fs:
            v += a / (1.0 + ((fk - c) / bw) ** 2)
        return v
    return g


def play_table(tab, f, n, vib=0.0, vib_rate=5.0, vib_in=0.6, seed=0, start_phase=None):
    """Read a one-cycle table at f for n samples, with a vibrato that comes
    in over vib_in seconds (computed every 32 samples, as a player's is
    slow)."""
    rng = random.Random(seed)
    size = len(tab) - 1
    ph = rng.uniform(0, size) if start_phase is None else start_phase
    inc0 = f * size / RATE
    vp = rng.uniform(0, 2 * math.pi)
    rate = vib_rate * (1 + rng.uniform(-0.08, 0.08))
    out = [0.0] * n
    inc = inc0
    for i in range(n):
        if i & 31 == 0:
            t = i / RATE
            inc = inc0 * (1.0 + vib * min(1.0, t / vib_in) * math.sin(2 * math.pi * rate * t + vp))
        ph += inc
        if ph >= size:
            ph -= size
        i0 = int(ph)
        a = tab[i0]
        out[i] = a + (tab[i0 + 1] - a) * (ph - i0)
    return out


def resonate(x, f, q=8.0, gain=1.0):
    """A two-pole resonator at f (a band of noise round a pitch)."""
    bw = f / q
    r = math.exp(-math.pi * bw / RATE)
    a1 = -2 * r * math.cos(2 * math.pi * f / RATE)
    a2 = r * r
    g = (1 - r) * gain * 2.0
    y1 = y2 = 0.0
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y = g * v - a1 * y1 - a2 * y2
        y2, y1 = y1, y
        out[i] = y
    return out


def noise(n, offset=0):
    m = len(NOISE)
    return [NOISE[(offset + i) % m] for i in range(n)]


def tine(f, seconds, amp=1.0, decay=2.6):
    """A music box's steel tine: a bar clamped at one end rings at 1, 6.27
    and 17.55 times its note, the upper modes dying fast; a tick as the pin
    lets go."""
    n = int(seconds * RATE)
    out = [0.0] * n
    modes = [(1.0, 1.0, decay), (6.267, 0.32, decay * 4.5), (17.55, 0.08, decay * 10.0)]
    for ratio, a, d in modes:
        fm = f * ratio
        if fm >= NYQ:
            continue
        w = 2 * math.pi * fm / RATE
        for i in range(n):
            out[i] += math.sin(w * i) * a * math.exp(-i / RATE * d)
    for i in range(min(n, 60)):
        out[i] += NOISE[i * 7] * 0.25 * (1 - i / 60)
    return [v * amp for v in out]


def bell(f, seconds, amp=1.0, decay=1.6):
    """A small struck bell: its partials (hum, prime, tierce, quint,
    nominal) at their real ratios, the higher dying sooner."""
    n = int(seconds * RATE)
    out = [0.0] * n
    for ratio, a, d in ((0.5, 0.25, 0.7), (1.0, 1.0, 1.0), (1.19, 0.35, 1.6), (1.5, 0.25, 2.0), (2.0, 0.45, 2.4), (2.74, 0.12, 4.0)):
        fm = f * ratio
        if fm >= NYQ:
            continue
        w = 2 * math.pi * fm / RATE
        dd = decay * d
        for i in range(n):
            out[i] += math.sin(w * i) * a * math.exp(-i / RATE * dd)
    return [v * amp * 0.5 for v in out]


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


def pluck(f, seconds, bright=0.6, rng=random.Random(1)):
    """Karplus-Strong: a plucked string, tuned exactly.

    The loop's delay is the string's period. A whole number of samples
    (as it was) rounds the pitch: at 22,050 Hz the banjo's top notes came
    out most of a semitone sharp, and the averaging filter's half sample
    pulled the low ones flat. The leftover fraction is made up by an
    allpass in the loop, so every string sounds the note it should."""
    want = RATE / f - 0.5
    period = int(want)
    frac = want - period
    if frac < 0.15:
        period -= 1
        frac += 1.0
    period = max(2, period)
    c = (1.0 - frac) / (1.0 + frac)
    ring = [rng.uniform(-1, 1) for _ in range(period)]
    out = []
    idx = 0
    damp = 0.996 - (1.0 - bright) * 0.01
    prev_x = 0.0
    prev_y = 0.0
    prev_a = 0.0
    for i in range(int(seconds * RATE)):
        x = ring[idx]
        y = (x + prev_x) * 0.5 * damp
        a = c * y + prev_y - c * prev_a
        prev_x, prev_y, prev_a = x, y, a
        ring[idx] = a
        idx = (idx + 1) % period
        out.append(x)
    # A banjo's head: a short twang on the attack.
    for i in range(min(len(out), 400)):
        out[i] += math.sin(2 * math.pi * f * 2 * i / RATE) * 0.25 * (1 - i / 400)
    return out


def banjo():
    buf = [0.0] * N
    # Forward roll: thumb, index, middle over the chord, eighth notes.
    pattern = [0, 2, 1, 2, 0, 2, 1, 2]
    for bar in range(BARS):
        tones = chord_tones(bar)
        for k in range(8):
            t = (bar * 4 + k * 0.5) * BEAT
            which = pattern[k]
            semi = tones[which] + (12 if which > 0 else 0)
            f = freq(semi, D3 * 2)
            note = pluck(f, 1.2, 0.75)
            add(buf, int(t * RATE), note, 0.32 if which else 0.4)
    return buf


def flute():
    buf = [0.0] * N
    # The tune: (bar, beat, semitone above D4, beats).
    tune = [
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
    ]
    rng = random.Random(3)
    for bar, beat, semi, beats in tune:
        f = freq(semi, D3 * 2)
        dur = beats * BEAT
        n = int((dur + 0.15) * RATE)
        start = int((bar * 4 + beat) * BEAT * RATE)
        note = []
        ph = 0.0
        # The air: noise rung round the note by the tube (and its octave),
        # strongest as the note starts; the chiff of the tongue on the edge.
        air = resonate(noise(n, start), f, q=7.0)
        air2 = resonate(noise(n, start + 7919), f * 2, q=9.0)
        ka, kb = 0.075 / _rms(air), 0.03 / _rms(air2)
        for i in range(n):
            t = i / RATE
            env = min(1.0, t / 0.06) * (1.0 if t < dur else max(0.0, 1.0 - (t - dur) / 0.15))
            # Vibrato on the frequency, summed into the phase: a factor on
            # f * t instead swings wider the longer the note is held, and
            # the long notes went badly out of tune.
            wob = math.sin(2 * math.pi * 5.2 * t) * min(1.0, t / 0.4)
            vib = 1.0 + 0.004 * wob
            # Each note lands from a little under its pitch.
            scoop = 1.0 - 0.009 * math.exp(-t / 0.04)
            ph += 2 * math.pi * f * vib * scoop / RATE
            v = (math.sin(ph) * 0.9 + math.sin(2 * ph) * 0.3 + math.sin(3 * ph) * 0.11 + math.sin(4 * ph) * 0.04) * (1.0 + 0.05 * wob)
            breath = (air[i] * ka + air2[i] * kb) * (0.7 + 0.8 * math.exp(-t / 0.09))
            chiff = NOISE[(start + i * 3) % len(NOISE)] * 0.1 * math.exp(-t / 0.012)
            note.append((v + breath + chiff) * env)
        add(buf, start, note, 0.5)
    return buf


_reeds = {}


def _reed(semi):
    """A free reed's tone: every harmonic, brightest where the player's
    cupped hands and mouth ring (about 1.4 and 2.9 kHz)."""
    if semi not in _reeds:
        def cavity(fk):
            return 0.35 + 1.0 / (1.0 + ((fk - 1400.0) / 500.0) ** 2) + 0.45 / (1.0 + ((fk - 2900.0) / 650.0) ** 2)
        _reeds[semi] = spectrum_table(freq(semi, D3 * 2), cavity, rng=random.Random(semi + 200), rms=0.85)
    return _reeds[semi]


def harmonica():
    buf = [0.0] * N
    rng = random.Random(5)
    for bar in range(BARS):
        tones = chord_tones(bar)
        for half in range(2):
            start = int((bar * 4 + half * 2) * BEAT * RATE)
            dur = 2 * BEAT
            n = int((dur + 0.1) * RATE)
            note = [0.0] * n
            for semi in tones[:2] + [tones[0] + 12]:
                f = freq(semi, D3 * 2)
                tab = _reed(semi)
                # A tremolo harmonica's pair of reeds a few cents apart:
                # they beat, the instrument's shimmer.
                for k, cents in enumerate((-4.0, 4.0)):
                    det = rng.uniform(-0.15, 0.15)
                    r = play_table(tab, (f + det) * 2 ** (cents / 1200), n, vib=0.003, vib_rate=6.0, vib_in=0.3, seed=bar * 31 + half * 7 + k + semi)
                    for i in range(n):
                        t = i / RATE
                        env = min(1.0, t / 0.12) * (1.0 if t < dur else max(0.0, 1.0 - (t - dur) / 0.1))
                        swell = 0.75 + 0.25 * math.sin(math.pi * min(t / dur, 1.0))
                        note[i] += r[i] * env * swell * 0.62
            # Breath through the holes.
            air = resonate(noise(n, start * 3), 1500.0, q=1.5)
            ka = 0.05 / _rms(air)
            for i in range(n):
                t = i / RATE
                env = min(1.0, t / 0.12) * (1.0 if t < dur else max(0.0, 1.0 - (t - dur) / 0.1))
                note[i] += air[i] * ka * env
            add(buf, start, note, 0.16)
    return buf


def drums():
    buf = [0.0] * N
    rng = random.Random(7)

    def hit(f0, decay, noise, length=0.4):
        out = []
        lp = 0.0
        for i in range(int(length * RATE)):
            t = i / RATE
            f = f0 * (1 + 1.5 * math.exp(-t * 40))
            lp += (rng.uniform(-1, 1) - lp) * 0.3
            out.append(math.sin(2 * math.pi * f * t) * math.exp(-t * decay) + lp * noise * math.exp(-t * 30))
        return out

    low = hit(82, 9, 0.2)
    mid = hit(150, 14, 0.35)
    slap = hit(260, 26, 0.9, 0.2)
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
    """A choir hum: a few voices on each root and fifth, formant-shaded."""
    n = int(seconds * RATE)
    out = [0.0] * n
    rng = random.Random(11)
    # Since 2026-12-19 sung: each voice every harmonic of its note, shaped
    # by a vowel's formants (darker "oo" to open "ah" with `bright`), its
    # own slow vibrato and a few cents off its neighbours, as a choir is.
    vowel = 'oo' if bright < 0.65 else ('oh' if bright < 0.85 else 'ah')
    shape = formant_gain(vowel)
    for semi in roots:
        f0 = freq(semi, D3)
        # (A voice falls away about 6 dB an octave: the folds' pulse less
        # the lips' lift.)
        tab = spectrum_table(f0, shape, rng=random.Random(semi * 13 + 7), rms=0.8, tilt=1.1)
        for v in range(3):
            f = f0 * (1 + rng.uniform(-0.003, 0.003))
            voice = play_table(tab, f, n, vib=0.0045, vib_rate=4.4 + v * 0.45, vib_in=1.2, seed=semi * 17 + v * 5)
            for i in range(n):
                t = i / RATE
                amp = swell_from + (swell_to - swell_from) * (t / seconds)
                out[i] += voice[i] * amp * (0.85 + 0.15 * math.sin(2 * math.pi * 0.2 * t + v))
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
    swell = pad([0 - 12, 7 - 12], LENGTH, 0.1, 1.0, 0.7)
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 2.5) * min(1.0, (LENGTH - t) / 6.0)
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
    for semi in (-24, -12, -5, 0, 4, 7, 12, 16, 19, 24):
        tone(57.2, 9.0, freq(semi), 0.11, decay=0.35, attack=0.02, harm=0.2)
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
    # EBU R128, against the parts as they were before 2026-12-19).
    TRIM = {'banjo': 0.2, 'flute': 3.1, 'harmonica': 5.1, 'drums': -0.1, 'choir': 1.4, 'musicbox': 3.8, 'end': -0.6, 'wake': -2.7, 'launch': -2.8, 'intro': -3.1}
    for name, fn in (('banjo', banjo), ('flute', flute), ('harmonica', harmonica), ('drums', drums), ('choir', choir), ('musicbox', musicbox), ('end', end), ('wake', wake), ('launch', launch), ('intro', intro)):
        if only and name not in only:
            continue
        x = reverb(fn(), **ROOMS[name])
        if not ROOMS[name].get('loop', True):
            fade_tail(x, 0.6)
        write(os.path.join(out, f'{name}.wav'), x, gain_db=TRIM.get(name, 0.0))
