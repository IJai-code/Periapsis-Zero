"""Point several GLBs (already unembedded, art/godot/glb_unembed.py) at one
shared texture folder, each image stored once by its content; images used
only by props (materials not named with `keep_prefix`) halved to 512 px.

    python3 art/godot/glb_share_tex.py <shared dir name> <keep_prefix> a.glb b.glb ...

The GLBs' own <stem>_tex folders are removed afterwards.
"""
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys


def read(path):
    with open(path, 'rb') as f:
        data = f.read()
    n = struct.unpack_from('<I', data, 12)[0]
    js = json.loads(data[20:20 + n])
    return js, data[20 + n:]


def write(path, js, rest):
    j = json.dumps(js, separators=(',', ':')).encode()
    j += b' ' * ((4 - len(j) % 4) % 4)
    body = struct.pack('<II', len(j), 0x4E4F534A) + j + rest
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + len(body)) + body)


share, keep = sys.argv[1], sys.argv[2]
glbs = sys.argv[3:]
root = os.path.dirname(os.path.abspath(glbs[0]))
out = os.path.join(root, share)
os.makedirs(out, exist_ok=True)
for g in glbs:
    js, rest = read(g)
    structural = set()
    for m in js.get('materials', []):
        if m.get('name', '').startswith(keep):
            for k, v in m.get('pbrMetallicRoughness', {}).items():
                if isinstance(v, dict) and 'index' in v:
                    structural.add(js['textures'][v['index']]['source'])
            for k in ('normalTexture', 'occlusionTexture', 'emissiveTexture'):
                if k in m:
                    structural.add(js['textures'][m[k]['index']]['source'])
    for i, img in enumerate(js.get('images', [])):
        uri = img.get('uri')
        if not uri or uri.startswith(share + '/'):
            continue
        src = os.path.join(root, uri)
        h = hashlib.sha1(open(src, 'rb').read()).hexdigest()[:10]
        ext = os.path.splitext(src)[1]
        name = '%s_%s%s' % (os.path.splitext(os.path.basename(src))[0].split('_', 1)[-1][:40], h, ext)
        dst = os.path.join(out, name)
        if not os.path.exists(dst):
            shutil.copy(src, dst)
            if i not in structural:
                subprocess.run(['sips', '-Z', '512', dst], capture_output=True)
        img['uri'] = share + '/' + name
    write(g, js, rest)
    shutil.rmtree(os.path.join(root, os.path.splitext(os.path.basename(g))[0] + '_tex'), ignore_errors=True)
print(share, len(os.listdir(out)), 'images', sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out)) // 1024, 'KB')
