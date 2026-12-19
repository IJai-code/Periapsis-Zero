"""Tune the recorded instruments by ear's arithmetic: play each sample zone
(art/audio/samples) on one of its own keys, measure the pitch it sounds
(YIN, the median of windows across the held part, so a player's vibrato
averages out), and write the correction into the manifest as `fix`
(cents), which reach_music.py adds to the zone's tuning. Run it after
sf2_extract.py:

    python3 art/audio/sample_tuning.py

A recording is only as in tune as its player; this makes every note the
music asks for land within a few cents of equal temperament (A = 440).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reach_music as m  # noqa: E402


def yin(x, rate, fmin=45.0, fmax=2700.0, W=2048):
    tmin, tmax = int(rate / fmax), int(rate / fmin)
    d = [0.0] * (tmax + 2)
    for tau in range(1, tmax + 2):
        s = 0.0
        for i in range(W):
            v = x[i] - x[i + tau]
            s += v * v
        d[tau] = s
    cm = [1.0] * (tmax + 2)
    run = 0.0
    for tau in range(1, tmax + 2):
        run += d[tau]
        cm[tau] = d[tau] * tau / run if run else 1.0
    best = None
    for tau in range(tmin, tmax):
        if cm[tau] < 0.12 and cm[tau] <= cm[tau + 1]:
            best = tau
            break
    if best is None:
        best = min(range(tmin, tmax), key=lambda t: cm[t])
    a, b, c = cm[best - 1], cm[best], cm[best + 1]
    den = a - 2 * b + c
    off = 0.5 * (a - c) / den if den else 0.0
    return rate / (best + off)


def measure(inst, key, starts):
    """Cents off key, the median over windows starting at `starts` (s)."""
    f = 440.0 * 2 ** ((key - 69) / 12.0)
    x = m._note(inst, f, max(starts) + 0.3, 0.1)
    cs = []
    for t in starts:
        st = int(t * m.RATE)
        seg = x[st:st + 2048 + int(m.RATE / 45.0) + 4]
        if len(seg) < 2048 + int(m.RATE / 45.0) + 4:
            continue
        c = 1200 * math.log2(yin(seg, m.RATE) / f)
        # A struck bar's octave can win the measure: fold onto the note's.
        c -= 1200 * round(c / 1200)
        cs.append(c)
    cs.sort()
    return cs[len(cs) // 2] if cs else 0.0


HELD = ('flute', 'harmonica', 'choir')


def main():
    path = os.path.join(m.SAMPLES, 'manifest.json')
    with open(path) as fp:
        manifest = json.load(fp)
    m._manifest.clear()
    for inst, zones in manifest.items():
        if inst == 'congas':
            continue
        for z in zones:
            z['fix'] = 0.0
            # This zone alone, on its own key (or the nearest it plays).
            m._manifest.clear()
            m._manifest[inst] = [z]
            # (Not above C7: past that the measure is not to be trusted.)
            key = min(max(z['root'], z['lo']), z['hi'], 96)
            starts = [0.3 + 0.1 * i for i in range(7)] if inst in HELD else [0.06 + 0.05 * i for i in range(5)]
            c = measure(inst, key, starts)
            # More than a fifth of a semitone off is the measure failing
            # (an overtone taken for the note), not the recording: left be.
            z['fix'] = round(-c, 1) if abs(c) <= 20.0 else 0.0
            print('%-9s %3d-%3d @%3d  %+.1f cents%s' % (inst, z['lo'], z['hi'], z['root'], c, '' if abs(c) <= 20.0 else '  (not trusted, left)'))
    with open(path, 'w') as fp:
        json.dump(manifest, fp, indent=1)


if __name__ == '__main__':
    main()
