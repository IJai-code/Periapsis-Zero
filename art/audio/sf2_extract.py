"""Take the recorded instruments the Reach's music plays out of a SoundFont,
as small mono WAVs at the music's rate, with what each one needs to be
played in tune (since 2026-12-19; before, every voice was synthesised and
the bells and tines carried overtones that clashed with the chords).

    python3 -I art/audio/sf2_extract.py MuseScore_General.sf2 art/audio/samples

The source is MuseScore General 0.2 (MIT; FluidR3 by Frank Wen, FluidR3Mono
by Michael Cowgill, adapted by S. Christian Collins), from
https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/ . Its
licence is copied next to the samples (LICENSE-MuseScore_General.md).

For each instrument, only the zones covering the notes the music plays are
kept (a layer the same sample twice, once). A looping (sustained) sample
is unrolled a second or so past its loop at its own rate, at its own loop
points, before it is resampled: the result repeats every `period` samples
(a fraction, at the new rate), so a player loops it by jumping back whole
periods and there is no seam at any length. Resampling is ffmpeg's
(already on the Mac). Writes <name>/<key>.wav and manifest.json:
  {name: [{lo, hi, root, cents, gain, attack, hold, decay, sustain,
           release, loops, period, loop_from, file}]}
  cents: what the zone adds to the pitch (coarse, fine, the sample's own
  correction); gain: linear, from the zone's attenuation; times in seconds;
  sustain: the sustain level, linear.
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import wave

RATE = 22050

# name: (bank, preset, lowest and highest MIDI note played).
WANT = {
    'banjo': (0, 105, 62, 78),
    'flute': (0, 73, 62, 76),
    'harmonica': (0, 22, 62, 83),
    'choir': (0, 52, 34, 63),
    'musicbox': (0, 10, 71, 98),
    'vibes': (0, 11, 62, 81),
    'harp': (0, 46, 58, 81),
    # Hand drums from the standard kit: mute high conga, open high conga,
    # low conga.
    'congas': (128, 0, 62, 64),
}


def chunks(f, end):
    while f.tell() < end:
        cid, size = struct.unpack('<4sI', f.read(8))
        start = f.tell()
        yield cid, size, start
        f.seek(start + size + (size & 1))


def read_sf2(path):
    f = open(path, 'rb')
    riff, size, kind = struct.unpack('<4sI4s', f.read(12))
    assert riff == b'RIFF' and kind == b'sfbk'
    smpl = None
    pdta = {}
    for cid, size, start in chunks(f, 12 + size - 4):
        if cid != b'LIST':
            continue
        lt = f.read(4)
        for sid, ssize, sstart in chunks(f, start + size):
            if lt == b'sdta' and sid == b'smpl':
                smpl = (sstart, ssize)
            elif lt == b'pdta':
                f.seek(sstart)
                pdta[sid.decode()] = f.read(ssize)
            f.seek(sstart)
    return f, smpl, pdta


def records(data, fmt):
    n = struct.calcsize(fmt)
    return [struct.unpack(fmt, data[i:i + n]) for i in range(0, len(data) - n + 1, n)]


def gens(data):
    out = []
    for oper, amt in records(data, '<HH'):
        out.append((oper, amt))
    return out


def signed(v):
    return v - 65536 if v >= 32768 else v


def zones(bags, gen_list, first, last):
    """The generator lists of bags first..last-1, as dicts."""
    out = []
    for b in range(first, last):
        g0 = bags[b][0]
        g1 = bags[b + 1][0]
        d = {}
        for oper, amt in gen_list[g0:g1]:
            d[oper] = amt
        out.append(d)
    return out


def rng(d, key):
    if key in d:
        return d[key] & 0xFF, d[key] >> 8
    return 0, 127


def tc(v):
    """Timecents to seconds."""
    return 2.0 ** (signed(v) / 1200.0)


def main():
    src, dest = sys.argv[1], sys.argv[2]
    f, smpl, p = read_sf2(src)
    phdr = records(p['phdr'], '<20sHHHIII')
    pbag = records(p['pbag'], '<HH')
    pgen = gens(p['pgen'])
    inst = records(p['inst'], '<20sH')
    ibag = records(p['ibag'], '<HH')
    igen = gens(p['igen'])
    shdr = records(p['shdr'], '<20sIIIIIBbHH')
    os.makedirs(dest, exist_ok=True)
    manifest = {}
    for name, (bank, preset, lo_want, hi_want) in WANT.items():
        ph = [i for i, h in enumerate(phdr[:-1]) if h[1] == preset and h[2] == bank]
        assert ph, name
        i = ph[0]
        pz = zones(pbag, pgen, phdr[i][3], phdr[i + 1][3])
        pglobal = pz[0] if pz and 41 not in pz[0] else {}
        out = []
        seen = set()
        for z in pz:
            if 41 not in z:
                continue
            plo, phi = rng(z, 43)
            ins = z[41]
            iz = zones(ibag, igen, inst[ins][1], inst[ins + 1][1])
            iglobal = iz[0] if iz and 53 not in iz[0] else {}
            for zz in iz:
                if 53 not in zz:
                    continue
                g = dict(iglobal)
                g.update(zz)
                lo, hi = rng(g, 43)
                lo, hi = max(lo, plo), min(hi, phi)
                vlo, vhi = rng(g, 44)
                # One velocity layer: the one a firm, not hard, note plays.
                if not (vlo <= 96 <= vhi):
                    continue
                if hi < lo_want or lo > hi_want or hi < lo:
                    continue
                if (g[53], lo, hi) in seen:
                    continue
                seen.add((g[53], lo, hi))
                sh = shdr[g[53]]
                sname, start, end, sloop, eloop, srate, opitch, pcorr, _link, stype = sh
                # A stereo pair's right half: the left one alone, as the
                # music is mono until its room.
                if stype & 4 or sname.split(b'\0')[0].endswith(b'-R'):
                    continue
                start += signed(g.get(0, 0)) + signed(g.get(4, 0)) * 32768
                end += signed(g.get(1, 0)) + signed(g.get(12, 0)) * 32768
                sloop += signed(g.get(2, 0)) + signed(g.get(45, 0)) * 32768
                eloop += signed(g.get(3, 0)) + signed(g.get(50, 0)) * 32768
                root = signed(g[58]) if 58 in g and signed(g[58]) >= 0 else opitch
                cents = (signed(g.get(51, 0)) + signed(pglobal.get(51, 0)) + signed(z.get(51, 0))) * 100 \
                    + signed(g.get(52, 0)) + signed(pglobal.get(52, 0)) + signed(z.get(52, 0)) + pcorr
                atten = signed(g.get(48, 0)) + signed(z.get(48, 0)) + signed(pglobal.get(48, 0))

                def env(k, default=-12000):
                    v = signed(g.get(k, default & 0xFFFF)) + signed(z.get(k, 0)) + signed(pglobal.get(k, 0))
                    return 2.0 ** (v / 1200.0)
                sustain_cb = max(0, signed(g.get(37, 0)) + signed(z.get(37, 0)))
                loops = (g.get(54, 0) & 1) == 1 and eloop > sloop + 8
                f.seek(smpl[0] + start * 2)
                raw = f.read((end - start) * 2)
                data = list(struct.unpack('<%dh' % (len(raw) // 2), raw))
                period = loop_from = 0.0
                if loops:
                    a, b = sloop - start, eloop - start
                    body = data[:b]
                    loop = data[a:b]
                    want = b + max(int(1.2 * srate), 4 * len(loop))
                    while len(body) < want:
                        body += loop
                    data = body
                    # In the new rate's samples; one period in from the loop's
                    # start, clear of the resampler's edge.
                    period = len(loop) * RATE / srate
                    loop_from = (a + len(loop)) * RATE / srate
                key = '%s_%d_%d_%d' % (name, lo, hi, len(out))
                fn = os.path.join(dest, name, key + '.wav')
                os.makedirs(os.path.dirname(fn), exist_ok=True)
                with tempfile.TemporaryDirectory() as tmp:
                    raw_fn = os.path.join(tmp, 'in.wav')
                    with wave.open(raw_fn, 'wb') as w:
                        w.setnchannels(1)
                        w.setsampwidth(2)
                        w.setframerate(srate)
                        w.writeframes(struct.pack('<%dh' % len(data), *data))
                    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw_fn, '-af', 'aresample=%d:filter_size=64:cutoff=0.9' % RATE, '-ac', '1', '-c:a', 'pcm_s16le', fn], check=True)
                out.append(dict(lo=lo, hi=hi, root=root, cents=cents, gain=10 ** (-atten / 200.0),
                                attack=env(34), hold=env(35), decay=env(36), sustain=10 ** (-sustain_cb / 200.0),
                                release=env(38), loops=loops, period=period, loop_from=loop_from,
                                file=os.path.relpath(fn, dest),
                                sample=sname.split(b'\0')[0].decode('latin-1'), rate=srate))
        assert out, 'no zones for ' + name
        out.sort(key=lambda d: d['lo'])
        manifest[name] = out
        print(name, len(out), 'zones', ', '.join('%d-%d@%d' % (d['lo'], d['hi'], d['root']) for d in out))
    with open(os.path.join(dest, 'manifest.json'), 'w') as fp:
        json.dump(manifest, fp, indent=1)


if __name__ == '__main__':
    main()
