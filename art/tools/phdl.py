"""Download Poly Haven assets (CC0, polyhaven.com) at 1K.

    python3 -I art/tools/phdl.py <out-dir> <id> [<id> ...]            models (glTF)
    python3 -I art/tools/phdl.py --tex <out-dir> <id> [<id> ...]      textures (diff, nor_gl, rough, arm)

Each asset lands in <out-dir>/<id>/. Uses Poly Haven's public API; no account.
"""
import json
import os
import sys
import urllib.request

UA = {'User-Agent': 'asset-fetch/1.0'}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return r.read()


def save(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = get(url)
    with open(path, 'wb') as f:
        f.write(data)


args = sys.argv[1:]
tex = args[0] == '--tex'
if tex:
    args = args[1:]
out, ids = args[0], args[1:]
for aid in ids:
    files = json.loads(get(f'https://api.polyhaven.com/files/{aid}'))
    folder = os.path.join(out, aid)
    if tex:
        for key, name in (('Diffuse', 'diff'), ('nor_gl', 'nor_gl'), ('Rough', 'rough'), ('arm', 'arm')):
            if key in files and '1k' in files[key]:
                f = files[key]['1k'].get('jpg') or files[key]['1k'].get('png')
                save(f['url'], os.path.join(folder, f'{aid}_{name}_1k.' + f['url'].rsplit('.', 1)[1]))
    else:
        g = files['gltf']['1k']['gltf']
        save(g['url'], os.path.join(folder, os.path.basename(g['url'])))
        for rel, inc in g.get('include', {}).items():
            save(inc['url'], os.path.join(folder, rel))
    print('ok', aid)
