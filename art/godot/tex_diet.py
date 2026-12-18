"""Shrink a shared texture folder for the browser download (run after
glb_share_tex.py): images with the same content become one file, the GLBs
pointing at it; scanned props' detail maps (normal, ARM) go to 256 and
materials' detail maps (normal, roughness, metalness) to 512. Colour is
left as it is. Godot reimports what changed.

    python3 art/godot/tex_diet.py <share dir> a.glb b.glb ...
"""
import hashlib
import json
import os
import struct
import subprocess
import sys

share = sys.argv[1]
glbs = sys.argv[2:]


def read(path):
    d = open(path, 'rb').read()
    n = struct.unpack_from('<I', d, 12)[0]
    return d, json.loads(d[20:20 + n]), n


def write(path, d, js, n):
    j = json.dumps(js, separators=(',', ':')).encode()
    j += b' ' * ((4 - len(j) % 4) % 4)
    rest = d[20 + n:]
    out = d[:12] + struct.pack('<I', len(j)) + d[16:20] + j + rest
    out = out[:8] + struct.pack('<I', len(out)) + out[12:]
    open(path, 'wb').write(out)


folder = os.path.join(os.path.dirname(glbs[0]), share)
canon = {}
for f in sorted(os.listdir(folder), key=len):
    if f.endswith('.import'):
        continue
    h = hashlib.md5(open(os.path.join(folder, f), 'rb').read()).hexdigest()
    canon.setdefault(h, f)
by_name = {}
for f in os.listdir(folder):
    if not f.endswith('.import'):
        by_name[f] = canon[hashlib.md5(open(os.path.join(folder, f), 'rb').read()).hexdigest()]
used = set()
for g in glbs:
    d, js, n = read(g)
    for img in js.get('images', []):
        uri = img.get('uri', '')
        if uri.startswith(share + '/'):
            name = uri.split('/', 1)[1]
            img['uri'] = share + '/' + by_name.get(name, name)
            used.add(by_name.get(name, name))
    write(g, d, js, n)
gone = 0
for f in os.listdir(folder):
    base = f[:-7] if f.endswith('.import') else f
    if base not in used:
        os.remove(os.path.join(folder, f))
        gone += 1
shrunk = 0
for f in sorted(used):
    low = f.lower()
    colour = any(k in low for k in ('diff', 'color', 'albedo', 'basecolor'))
    detail = any(k in low for k in ('normal', 'nor_gl', 'rough', 'metalness', '_arm_'))
    if colour or not detail:
        continue
    cap = 256 if '_1k_' in low else 512
    p = os.path.join(folder, f)
    w = int(subprocess.run(['sips', '-g', 'pixelWidth', p], capture_output=True, text=True).stdout.split()[-1])
    if w > cap:
        subprocess.run(['sips', '-Z', str(cap), p], capture_output=True)
        shrunk += 1
print(share, 'kept', len(used), 'removed', gone, 'shrunk', shrunk)
