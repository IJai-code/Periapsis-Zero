"""The Kestrel's heat shield: a sheet of black ceramic tiles, painted as a
scan would be (colour, normal, roughness) so Surfaces can use it like any
ambientCG material: "HeatTile001".

    blender -b --factory-startup --python art/godot/heat_tiles.py -- game/art/tex/HeatTile001

8 x 8 tiles to the sheet, each a slightly different black (as a real
shield is, tiles replaced at different times), a thin pale gap-filler
between, a little scorching and grime streaked aft. Tiling: the sheet
repeats exactly.
"""
import os
import sys

import bpy
import numpy as np

OUT = sys.argv[sys.argv.index('--') + 1:][0]
os.makedirs(OUT, exist_ok=True)
N = 1024
T = 8
rng = np.random.default_rng(17)


def noise(size, cells, seed):
    """Smooth value noise that tiles: random cells, bicubic-ish upsampled."""
    r = np.random.default_rng(seed).random((cells, cells))
    x = np.linspace(0, cells, size, endpoint=False)
    i0 = np.floor(x).astype(int)
    f = x - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % cells
    a = r[i0][:, i0] * (1 - f)[None, :] + r[i0][:, i1] * f[None, :]
    b = r[i1][:, i0] * (1 - f)[None, :] + r[i1][:, i1] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
cell = N // T
tx, ty = (xx // cell).astype(int), (yy // cell).astype(int)
# Every other row is offset half a tile, as tiles are laid.
shift = (ty % 2) * (cell // 2)
tx = ((xx + shift) // cell).astype(int) % T
lx = ((xx + shift) % cell) / cell
ly = (yy % cell) / cell
edge = np.minimum(np.minimum(lx, 1 - lx), np.minimum(ly, 1 - ly)) * cell
gap = np.clip(1.0 - (edge - 1.2) / 1.6, 0, 1)
tone = rng.uniform(0.045, 0.1, (T, T))[ty % T, tx]
warm = rng.uniform(-0.006, 0.01, (T, T))[ty % T, tx]
mott = noise(N, 64, 3) * 0.5 + noise(N, 16, 4) * 0.5
streak = noise(N, 8, 5)[:, :1].repeat(N, 1) * 0.6 + noise(N, 128, 6) * 0.4
base = tone * (0.82 + mott * 0.36) * (0.9 + streak * 0.2)
# Tile faces bulge a hair: darker at the very rim.
rim = np.clip(edge / 6.0, 0, 1)
base *= 0.8 + 0.2 * rim
col = np.stack([base + warm, base + warm * 0.6, base], -1)
filler = np.array([0.34, 0.33, 0.31])
col = col * (1 - gap[..., None]) + filler * gap[..., None]
col = np.clip(col, 0, 1)

# Normal: the gaps sunk, the tiles' rounded rims, the ceramic's grain.
h = rim * 0.8 + (1 - gap) * 0.2 + noise(N, 256, 7) * 0.03 + mott * 0.02
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 6.0
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 6.0
nrm = np.stack([-gx, gy, np.ones_like(h)], -1)
nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
nrm = nrm * 0.5 + 0.5
rough = np.clip(0.78 + mott * 0.12 - gap * 0.05 + streak * 0.06, 0, 1)


def save(name, rgb):
    img = bpy.data.images.new(name, N, N)
    px = np.ones((N, N, 4), np.float32)
    px[..., :3] = rgb
    img.pixels.foreach_set(px[::-1].ravel())
    img.filepath_raw = os.path.join(OUT, f'HeatTile001_2K-JPG_{name}.jpg')
    img.file_format = 'JPEG'
    bpy.context.scene.render.image_settings.quality = 92
    img.save()


# Colour goes out as sRGB: the sheet is authored in linear terms.
save('Color', np.power(col, 1 / 2.2))
save('NormalGL', nrm)
save('Roughness', np.repeat(rough[..., None], 3, -1))
print('heat tiles ->', OUT)
