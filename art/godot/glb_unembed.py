"""Move a GLB's embedded images out beside it, as plain files it points to.

    python3 art/godot/glb_unembed.py game/art/wren/wren_room.glb

Godot extracts a GLB's embedded images on import anyway, so a scene with a
hundred textures was stored twice: once inside the GLB (44 MB of the
Prologue room's 52) and once as the extracted files. This writes each image
to <stem>_tex/<nnn>_<name>.<ext> (numbered, so names never collide), points
the GLB's image at it by uri (glTF allows external images in a GLB), and
drops the image bytes from the binary chunk. The import then reads the
files directly, under the same texture rules as any other image.

Pure Python: also callable from Blender after an export (unembed(path)).
"""
import json
import os
import struct
import sys

EXT = {'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp'}


def unembed(path):
    data = open(path, 'rb').read()
    magic, version, _ = struct.unpack_from('<III', data, 0)
    assert magic == 0x46546C67 and version == 2, 'not a glTF 2 binary'
    jlen, jtype = struct.unpack_from('<II', data, 12)
    doc = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    blen, btype = struct.unpack_from('<II', data, off)
    binary = data[off + 8:off + 8 + blen]
    images = doc.get('images', [])
    if not any('bufferView' in im for im in images):
        print('no embedded images in', path)
        return
    for ext in doc.get('extensionsUsed', []):
        # Compressed geometry keeps its own buffer view references.
        assert ext not in ('KHR_draco_mesh_compression', 'EXT_meshopt_compression'), ext

    stem = os.path.splitext(os.path.basename(path))[0]
    folder = os.path.join(os.path.dirname(path), stem + '_tex')
    os.makedirs(folder, exist_ok=True)
    views = doc['bufferViews']
    image_views = set()
    for i, im in enumerate(images):
        if 'bufferView' not in im:
            continue
        v = views[im['bufferView']]
        start = v.get('byteOffset', 0)
        raw = binary[start:start + v['byteLength']]
        name = ''.join(c if c.isalnum() or c in '-_' else '_' for c in im.get('name', 'image'))
        rel = '%s_tex/%03d_%s.%s' % (stem, i, name, EXT.get(im.get('mimeType'), 'png'))
        with open(os.path.join(os.path.dirname(path), rel), 'wb') as f:
            f.write(raw)
        image_views.add(im['bufferView'])
        del im['bufferView']
        im.pop('mimeType', None)
        im['uri'] = rel

    # Rebuild the binary chunk from the views still used, renumbered.
    remap = {}
    out = bytearray()
    kept = []
    for i, v in enumerate(views):
        if i in image_views:
            continue
        while len(out) % 4:
            out.append(0)
        start = v.get('byteOffset', 0)
        chunk = binary[start:start + v['byteLength']]
        nv = dict(v)
        nv['byteOffset'] = len(out)
        out += chunk
        remap[i] = len(kept)
        kept.append(nv)
    doc['bufferViews'] = kept
    for a in doc.get('accessors', []):
        if 'bufferView' in a:
            a['bufferView'] = remap[a['bufferView']]
        sparse = a.get('sparse')
        if sparse:
            sparse['indices']['bufferView'] = remap[sparse['indices']['bufferView']]
            sparse['values']['bufferView'] = remap[sparse['values']['bufferView']]
    while len(out) % 4:
        out.append(0)
    doc['buffers'][0]['byteLength'] = len(out)

    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total))
        f.write(struct.pack('<II', len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack('<II', len(out), 0x004E4942))
        f.write(out)
    print('%s: %d images moved to %s_tex/, %.1f MB to %.1f MB'
          % (path, len(image_views) and sum(1 for im in images if 'uri' in im), stem, len(data) / 1e6, total / 1e6))


if __name__ == '__main__':
    for p in sys.argv[1:]:
        unembed(p)
