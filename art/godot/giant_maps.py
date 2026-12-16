"""The giant beyond the Reach: its banded face and its rings, as maps.

    blender -b --factory-startup --python art/godot/giant_maps.py -- game/art/sky

Writes giant.jpg (2048 x 1024, equirectangular, longitude across) and
giant-rings.png (1024 x 4: across, the ring from its inner edge to its outer;
colour in RGB, how much light it stops in A). The sky shader
(shaders/reach/sky.gdshader) lays them on the giant it draws.

The face is built the way such worlds look in probe photographs: zones and
belts of cream, tan, rust and brown, sheared against each other so their
edges roll up into eddies; long thin streaks along the bands; a few great
ovals with swirled edges; the poles fading to a blue-grey haze. The rings:
hundreds of ringlets of varying density, a broad bright inner ring, a dark
division, a fainter outer ring, a dusty inner fringe. All of it from noise
here, seeded, so it is the same every build. (numpy only, in Blender's own
Python, so no extra tools.)
"""
import math
import os
import sys

import bpy
import numpy as np

OUT = sys.argv[sys.argv.index('--') + 1]
W, H = 2048, 1024
rng = np.random.default_rng(11)

# Periodic 3D value noise, sampled on a cylinder so the map wraps in longitude.
PERM = rng.permutation(4096)
VALS = rng.random(4096).astype(np.float32)


def hash3(ix, iy, iz):
    h = PERM[(ix & 4095)]
    h = PERM[(h + iy) & 4095]
    h = PERM[(h + iz) & 4095]
    return VALS[h]


def vnoise(x, y, z):
    ix, iy, iz = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64), np.floor(z).astype(np.int64)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    fz = fz * fz * (3 - 2 * fz)
    acc = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) * (fz if dz else 1 - fz)
                acc = acc + hash3(ix + dx, iy + dy, iz + dz) * w
    return acc


def fbm(x, y, z, octaves, gain=0.5, lac=2.03):
    acc = np.zeros_like(x)
    amp, tot = 1.0, 0.0
    for _ in range(octaves):
        acc += vnoise(x, y, z) * amp
        tot += amp
        x, y, z = x * lac + 17.1, y * lac + 3.7, z * lac + 9.3
        amp *= gain
    return acc / tot


lon = (np.arange(W, dtype=np.float32) + 0.5) / W * 2 * math.pi
lat = (0.5 - (np.arange(H, dtype=np.float32) + 0.5) / H) * math.pi
LON, LAT = np.meshgrid(lon, lat)
s = np.sin(LAT)                      # -1..1 pole to pole
cx, cy = np.cos(LON), np.sin(LON)

# Storms: swirl the coordinates round a few centres before anything else.
storms = [(-0.36, 2.2, 0.24, 0.12, 3.4), (0.27, 4.6, 0.11, 0.06, -3.8), (-0.12, 0.9, 0.07, 0.04, 4.0),
          (0.52, 3.3, 0.06, 0.035, -3.0), (-0.6, 5.5, 0.08, 0.045, 3.5), (0.08, 3.9, 0.05, 0.03, 3.6),
          (-0.47, 4.1, 0.05, 0.028, -3.4), (0.4, 1.4, 0.06, 0.032, 3.2), (0.18, 0.2, 0.045, 0.026, -3.6)]
wlon, wlat = LON.copy(), LAT.copy()
for slat, slon, rx, ry, twist in storms:
    dlon = np.angle(np.exp(1j * (LON - slon))) * np.cos(slat)
    dlat = LAT - slat
    d = np.sqrt((dlon / rx) ** 2 + (dlat / ry) ** 2)
    a = twist * np.exp(-d * d * 1.4)
    ca, sa = np.cos(a), np.sin(a)
    nlon = dlon * ca - dlat * sa * (rx / ry)
    nlat = dlon * sa * (ry / rx) + dlat * ca
    k = np.exp(-d * d * 0.6)
    wlon = wlon + (nlon - dlon) / max(np.cos(slat), 0.2) * k
    wlat = wlat + (nlat - dlat) * k

# Shear: bands drift against each other; their edges curl. Turbulence is
# strongest where the band profile changes fastest.
band_edges = np.sort(rng.uniform(-0.92, 0.92, 22))
profile_s = np.sin(wlat)
edge_near = np.min(np.abs(profile_s[..., None] - band_edges[None, None, :]), -1)
shear = np.exp(-edge_near * 40.0)
R = 3.0
t1 = fbm(np.cos(wlon) * R, np.sin(wlon) * R, profile_s * 9.0, 5)
t2 = fbm(np.cos(wlon) * R * 3 + 5, np.sin(wlon) * R * 3, profile_s * 30.0, 4)
# Curls: the edges warped by noise that is itself warped (festoons, eddies).
q = fbm(np.cos(wlon) * 5 + 1, np.sin(wlon) * 5, profile_s * 16.0 + t1 * 3.0, 4)
t3 = fbm(np.cos(wlon) * 11 + q * 4.0, np.sin(wlon) * 11, profile_s * 34.0 + q * 6.0, 4)
wobble = (t1 - 0.5) * (0.04 + 0.12 * shear) + (t2 - 0.5) * 0.02 * (0.3 + shear) + (t3 - 0.5) * (0.012 + 0.06 * shear)
lat2 = np.clip(profile_s + wobble, -1, 1)

# The bands: colour by latitude through a palette of zones and belts.
palette = np.array([
    (0.90, 0.84, 0.72), (0.80, 0.66, 0.50), (0.62, 0.42, 0.30), (0.86, 0.78, 0.64),
    (0.55, 0.36, 0.26), (0.93, 0.88, 0.78), (0.70, 0.52, 0.38), (0.47, 0.30, 0.22),
    (0.84, 0.74, 0.60), (0.66, 0.50, 0.40), (0.88, 0.80, 0.68), (0.58, 0.46, 0.38),
], np.float32)
stops = np.concatenate([[-1.0], band_edges, [1.0]])
idx = np.clip(np.searchsorted(stops, lat2) - 1, 0, len(stops) - 2)
colours = palette[rng.integers(0, len(palette), len(stops))]
lo, hi = stops[idx], stops[idx + 1]
f = np.clip((lat2 - lo) / np.maximum(hi - lo, 1e-4), 0, 1)
# Soft edges between bands.
edge_soft = np.clip(np.minimum(f, 1 - f) * 8.0, 0, 1)
c_this = colours[idx]
c_next = colours[np.minimum(idx + 1, len(colours) - 1)]
c_prev = colours[np.maximum(idx - 1, 0)]
blend = np.where(f[..., None] > 0.5, c_next, c_prev)
col = c_this * edge_soft[..., None] + blend * (1 - edge_soft[..., None]) * 0.5 + c_this * (1 - edge_soft[..., None]) * 0.5
# Long thin streaks along the bands, and mottling.
streak = fbm(np.cos(wlon) * 4 + 9 + q * 2, np.sin(wlon) * 4, lat2 * 90.0, 4)
mott = fbm(np.cos(wlon) * 6 + 2, np.sin(wlon) * 6, lat2 * 18.0, 5)
col *= (0.8 + 0.34 * streak)[..., None]
col *= (0.9 + 0.18 * mott)[..., None]
# The storms themselves: pale ovals with a darker rim, one rust-red.
for i, (slat, slon, rx, ry, twist) in enumerate(storms):
    dlon = np.angle(np.exp(1j * (LON - slon))) * np.cos(slat)
    d = np.sqrt((dlon / rx) ** 2 + ((LAT - slat) / ry) ** 2)
    core = np.exp(-d ** 2 * 2.2)
    rim = np.exp(-((d - 1.0) / 0.25) ** 2) * 0.35
    tone = np.array((0.78, 0.42, 0.3)) if i == 0 else np.array((0.95, 0.92, 0.86))
    col = col * (1 - rim[..., None]) + col * rim[..., None] * 0.7
    col = col * (1 - core[..., None] * 0.75) + tone * core[..., None] * 0.75
# The poles: the bands fade into a cooler haze.
polar = np.clip((np.abs(s) - 0.72) / 0.25, 0, 1) ** 1.5
col = col * (1 - polar[..., None] * 0.65) + np.array((0.52, 0.56, 0.6)) * polar[..., None] * 0.65
col = np.clip(col, 0, 1)

os.makedirs(OUT, exist_ok=True)
img = bpy.data.images.new('giant', W, H)
img.pixels[:] = np.concatenate([col, np.ones((H, W, 1), np.float32)], -1)[::-1].ravel()
img.filepath_raw = os.path.join(OUT, 'giant.jpg')
img.file_format = 'JPEG'
bpy.context.scene.render.image_settings.quality = 90
img.save()

# --- The rings ------------------------------------------------------------------
RW = 1024
r = (np.arange(RW, dtype=np.float32) + 0.5) / RW       # 0 inner edge .. 1 outer
dens = np.zeros(RW, np.float32)
# Broad structure: a dusty inner fringe, a bright main ring, a dark division,
# an outer ring that fades.
dens += np.clip((r - 0.02) / 0.1, 0, 1) * 0.18 * (r < 0.2)
dens += np.where((r >= 0.2) & (r < 0.36), 0.45 + (r - 0.2) * 1.8, 0)
dens += np.where((r >= 0.36) & (r < 0.66), 0.95, 0)
dens += np.where((r >= 0.66) & (r < 0.7), 0.04, 0)
dens += np.where((r >= 0.7) & (r < 0.93), 0.6 - (r - 0.7) * 1.2, 0)
dens += np.where((r >= 0.93) & (r < 0.95), 0.0, 0)
dens += np.where((r >= 0.955) & (r < 0.965), 0.5, 0)
# Hundreds of ringlets.
ringlets = np.zeros(RW, np.float32)
for _ in range(260):
    c = rng.random()
    w = rng.uniform(0.0006, 0.004)
    ringlets += rng.uniform(-0.25, 0.25) * np.exp(-((r - c) / w) ** 2)
dens = np.clip(dens * (1 + ringlets) + ringlets * 0.08, 0, 1)
# Smooth a little (the texture is sampled with filtering anyway).
k = np.array([0.25, 0.5, 0.25], np.float32)
dens = np.convolve(dens, k, mode='same')
tint = np.stack([0.86 - r * 0.1, 0.78 - r * 0.12, 0.66 - r * 0.12], -1)
tint *= (0.85 + 0.3 * rng.random(RW).astype(np.float32)[:, None] * 0.4)
ring = np.concatenate([np.clip(tint, 0, 1), dens[:, None]], -1)
ring = np.repeat(ring[None], 4, 0)
rimg = bpy.data.images.new('rings', RW, 4, alpha=True)
rimg.pixels[:] = ring.ravel()
rimg.filepath_raw = os.path.join(OUT, 'giant-rings.png')
rimg.file_format = 'PNG'
rimg.save()
print('giant maps:', OUT)
