"""Cradle: the broken world that is Home. The Shelf the last city stands on,
and the fragments that float round it.

    blender -b --factory-startup --python art/godot/cradle.py -- <out dir>

Cradle came apart a century ago; the giant it circles is still pulling it
in pieces. What is left is fragments of crust hanging over the glow of the
broken core. The colony is on the biggest, the Shelf.

The Shelf (Godot axes: x east, y up, z south; the colony's hall at the
origin with its window wall facing west, -x, over the edge):
  - mesas of layered rock, terraced in strata 9 to 16 m thick, cut by
    canyons (ridged noise), with the colony's ground graded level and the
    launch pad on a ledge out over the drop;
  - a jagged edge all round, and below it the fragment's underside: strata
    walls stepping in, then a hanging mass narrowing to a broken point
    eight hundred metres down.
Fragments a, b and c: the same idea, smaller, each its own shape, drawn far
off (a ring-and-spoke top that meets its skirt exactly).

Writes into <out dir>:
  shelf_map.png    2048 x 2048 over the Shelf's 3.2 km square: R,G the
                   top's normal x and z, B the sun reaching it times
                   ambient occlusion, A 0 off the Shelf (the shader cuts
                   there) else the albedo (0.5 plain).
  shelf_near.glb   the top near the colony at 3.2 m; shelf_far.glb the rest
                   at 20 m; shelf_skirt.glb the edge and the underside.
  frag_a.glb, frag_b.glb, frag_c.glb   whole fragments, y = 0 at the top's
                   rim, about 1 km across before scaling.
  cradle_marks.txt heights where things stand.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
os.makedirs(OUT, exist_ok=True)

# The sun of Cradle: low in the west-south-west, behind the giant's side.
SUN = np.array([-0.55, 0.22, -0.8])
SUN /= np.linalg.norm(SUN)

# The Shelf's square and its map.
X0, X1, Z0, Z1 = -400.0, 2800.0, -1600.0, 1600.0
N = 2048
PX = (X1 - X0) / (N - 1)
xs = np.linspace(X0, X1, N)
zs = np.linspace(Z0, Z1, N)
X, Z = np.meshgrid(xs, zs)


def vnoise(x, z, f, seed):
    """Value noise at points x, z (arrays), frequency f (cycles per metre)."""
    r = np.random.default_rng(seed)
    perm = r.permutation(512)
    vals = r.random(512) * 2 - 1
    px, pz = x * f, z * f
    ix, iz = np.floor(px).astype(np.int64), np.floor(pz).astype(np.int64)
    fx, fz = px - ix, pz - iz
    fx = fx * fx * (3 - 2 * fx)
    fz = fz * fz * (3 - 2 * fz)

    def h(a, b):
        return vals[perm[(perm[a & 511] + b) & 511]]
    return ((h(ix, iz) * (1 - fx) + h(ix + 1, iz) * fx) * (1 - fz)
            + (h(ix, iz + 1) * (1 - fx) + h(ix + 1, iz + 1) * fx) * fz)


def fbm(x, z, f, octaves, seed, gain=0.5):
    s = np.zeros_like(x)
    a = 1.0
    for k in range(octaves):
        s += vnoise(x, z, f, seed + k) * a
        f *= 2.03
        a *= gain
    return s


def ridged(x, z, f, octaves, seed):
    s = np.zeros_like(x)
    a = 1.0
    for k in range(octaves):
        n = 1.0 - np.abs(vnoise(x, z, f, seed + k))
        s += n * n * a
        f *= 2.1
        a *= 0.5
    return s


def terrace(h, step, sharp):
    """Strata: flat treads, steep risers (sharp 0..1)."""
    k = h / step
    base = np.floor(k)
    t = k - base
    t = np.clip((t - (1 - sharp) * 0.5) / max(sharp, 1e-3), 0.0, 1.0) if sharp < 1 else t
    t = t * t * (3 - 2 * t)
    return (base + t) * step


# The Shelf's outline: polar round its middle, the west edge drawn in tight
# past the colony, a ledge for the pad sticking out over the drop.
CX, CZ = 1250.0, 0.0


def outline(theta):
    """Radius of the Shelf's edge at angles theta (from +x toward +z)."""
    t = np.asarray(theta)
    r = 1330.0 + 120.0 * np.sin(3 * t + 1.1) + 70.0 * np.sin(7 * t + 0.4) + 34.0 * np.sin(17 * t + 2.0) + 14.0 * np.sin(41 * t + 0.7)
    # The west (theta near pi): the edge 12 m past the hall's window, so
    # the window looks straight down the drop; a ledge for the pad pushing
    # out ninety metres round z = -80.
    west = np.exp(-((np.angle(np.exp(1j * (t - math.pi)))) / 0.2) ** 2)
    r = r * (1 - west) + (CX + 12.0) * west
    ledge = np.exp(-((np.angle(np.exp(1j * (t - math.pi - 0.0603)))) / 0.032) ** 4)
    return r + ledge * 92.0


print('shape')
dx, dz = X - CX, Z - CZ
rad = np.sqrt(dx * dx + dz * dz)
ang = np.arctan2(dz, dx)
edge_r = outline(ang)
inside = rad < edge_r
to_edge = edge_r - rad   # metres in from the edge

# Mesas: warped, terraced, cut by canyons; higher toward the middle.
wx = X + fbm(X, Z, 1 / 900, 3, 10) * 260
wz = Z + fbm(X, Z, 1 / 900, 3, 20) * 260
mass = fbm(wx, wz, 1 / 1400, 5, 30, 0.55) * 0.5 + 0.5
mass = np.clip((mass - 0.35) * 2.2, 0, 1)
# Mesas as real ones stand (the plateaus of the American south-west were
# the reference): a hard caprock with a flat top and a near-vertical rim,
# ragged in plan (alcoves cut in, spurs left standing), on a talus apron
# of what fell from it. Not rounded domes: a dome with bands across it
# read as a layer cake.
ragged = fbm(X, Z, 1 / 170, 3, 33, 0.55) * 0.07 + fbm(X, Z, 1 / 45, 2, 34) * 0.02
# Mesas stand back from the Shelf's rim: their own cliffs, not a ramp up
# from the edge (heights scaled by distance from the edge made one long
# smooth incline, the least real thing in the picture).
mass = mass * np.clip((to_edge - 60.0) / 160.0, 0, 1) ** 0.5
cap = np.clip((mass + ragged - 0.5) / 0.045, 0, 1)
cap = cap * cap * (3 - 2 * cap)
apron = np.clip((mass + ragged * 0.6 - 0.18) / 0.34, 0, 1) ** 1.7
top_var = np.clip(mass - 0.56, 0, None) * 0.35
H = 40.0 + (0.34 * apron + 0.62 * cap + top_var) * 260.0
canyon = ridged(wx * 0.9, wz * 0.9, 1 / 700, 3, 40)
H -= np.clip(canyon - 1.05, 0, None) * 120.0
H += fbm(X, Z, 1 / 120, 4, 50) * 6.0
# Strata, each band its own thickness.
step = 13.0 + fbm(X, Z, 1 / 1100, 2, 55) * 7.0
sharp = np.clip(0.35 + fbm(X, Z, 1 / 700, 2, 57) * 0.4, 0.08, 0.9)
k = H / step
base = np.floor(k)
tt = k - base
tt = np.clip((tt - (1 - sharp) * 0.5) / sharp, 0.0, 1.0)
tt = tt * tt * (3 - 2 * tt)
H = (base + tt) * step * 0.8 + H * 0.2
H += fbm(X, Z, 1 / 18, 3, 60) * 0.7

# The colony's ground: graded level round the hall and toward the pad.
def flatten(cx, cz, r0, r1, to, shape='round'):
    d = np.sqrt((X - cx) ** 2 + (Z - cz) ** 2)
    w = np.clip((r1 - d) / (r1 - r0), 0, 1)
    w = w * w * (3 - 2 * w)
    H[:] = H * (1 - w) + to * w


flatten(40.0, -20.0, 70.0, 200.0, 0.0)
# Behind the hall the ground climbs in benches to the first mesa.
# Below the window: the ledge, eight metres down, with the pad on it.
PAD = (-70.0, -80.0)
flatten(-62.0, -80.0, 34.0, 52.0, -8.0)
flatten(PAD[0], PAD[1], 24.0, 30.0, -8.0)

# Down at the very edge the crust is broken: a lip, crumbling.
lip = np.clip(1.0 - to_edge / 14.0, 0, 1)
H -= lip * (1.5 + fbm(X, Z, 1 / 9, 2, 70) * 1.5)

print('normals')
gz, gx = np.gradient(H, PX)
inv = 1 / np.sqrt(gx * gx + 1 + gz * gz)
nx, ny, nz = -gx * inv, inv, -gz * inv

print('sun')
sd = np.array([SUN[0], SUN[2]])
sd /= np.linalg.norm(sd)
tan_el = SUN[1] / math.hypot(SUN[0], SUN[2])
Hm = np.where(inside, H, -400.0)
best = np.full((N, N), -9.0)
dist = PX
while dist < 1800.0:
    ii = np.clip(np.arange(N) + int(round(sd[1] * dist / PX)), 0, N - 1)
    jj = np.clip(np.arange(N) + int(round(sd[0] * dist / PX)), 0, N - 1)
    np.maximum(best, (Hm[ii][:, jj] - Hm) / dist, out=best)
    dist = dist + PX if dist < 40 else dist * 1.04
half = math.radians(0.6)
el = math.atan(tan_el)
vis = np.clip((math.tan(el + half) - best) / (math.tan(el + half) - math.tan(el - half)), 0, 1)


def blur(a, r):
    k = int(r)
    c = np.cumsum(np.pad(a, ((k + 1, k), (0, 0)), mode='edge'), axis=0)
    a = (c[2 * k + 1:] - c[:-2 * k - 1]) / (2 * k + 1)
    c = np.cumsum(np.pad(a, ((0, 0), (k + 1, k)), mode='edge'), axis=1)
    return (c[:, 2 * k + 1:] - c[:, :-2 * k - 1]) / (2 * k + 1)


vis = blur(vis, 1)
ao = np.ones_like(H)
for r, k in ((3, 0.03), (12, 0.012), (40, 0.004)):
    ao -= np.clip((blur(H, r) - H) * k, 0, 0.35)
ao = np.clip(ao, 0.3, 1)
alb = np.clip(0.5 + fbm(X, Z, 1 / 300, 4, 80) * 0.12 + fbm(X, Z, 1 / 40, 3, 90) * 0.06, 0.2, 0.9)
# Soft at the edge so the cut is clean when filtered.
mask = np.clip(to_edge / (PX * 0.9) + 0.5, 0, 1)

print('map')
img = np.zeros((N, N, 4), dtype=np.float32)
img[..., 0] = nx * 0.5 + 0.5
img[..., 1] = nz * 0.5 + 0.5
img[..., 2] = vis * 0.6 + 0.4 * ao * (0.4 + 0.6 * vis)
# Alpha is the distance to the edge, soft over a few texels and cut at
# one half by the shader: the edge lands between texels where it really is.
# (A hard in/out, filtered, cut a sawtooth along every diagonal.)
img[..., 3] = np.clip(0.5 + to_edge / (3.0 * PX), 0.0, 1.0)
im = bpy.data.images.new('shelf_map', N, N, alpha=True, float_buffer=False)
im.colorspace_settings.name = 'Non-Color'
im.alpha_mode = 'STRAIGHT'
im.pixels.foreach_set(img[::-1].ravel())
im.filepath_raw = os.path.join(OUT, 'shelf_map.png')
im.file_format = 'PNG'
im.save()


def height(x, z):
    fj = np.clip((np.asarray(x) - X0) / PX, 0, N - 1.001)
    fi = np.clip((np.asarray(z) - Z0) / PX, 0, N - 1.001)
    j0 = fj.astype(int)
    i0 = fi.astype(int)
    tx, tz = fj - j0, fi - i0
    return ((H[i0, j0] * (1 - tx) + H[i0, j0 + 1] * tx) * (1 - tz)
            + (H[i0 + 1, j0] * (1 - tx) + H[i0 + 1, j0 + 1] * tx) * tz)


def mesh_object(name, verts_godot, faces):
    v = np.asarray(verts_godot, dtype=np.float64)
    vb = np.stack([v[:, 0], -v[:, 2], v[:, 1]], axis=1)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(vb))
    me.vertices.foreach_set('co', vb.astype(np.float32).ravel())
    f = np.asarray(faces, dtype=np.int32)
    k = f.shape[1]
    me.loops.add(len(f) * k)
    me.polygons.add(len(f))
    me.loops.foreach_set('vertex_index', f.ravel())
    me.polygons.foreach_set('loop_start', np.arange(0, len(f) * k, k, dtype=np.int32))
    me.polygons.foreach_set('loop_total', np.full(len(f), k, dtype=np.int32))
    me.update(calc_edges=True)
    me.validate()
    me.shade_smooth()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def export(objs, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_apply=True,
                              use_selection=True, export_cameras=False, export_lights=False,
                              export_extras=False, export_animations=False, export_materials='NONE')


def grid(name, gx0, gx1, gz0, gz1, step, keep=None, rim_step=None):
    gxs = np.arange(gx0, gx1 + 0.01, step)
    gzs = np.arange(gz0, gz1 + 0.01, step)
    GX, GZ = np.meshgrid(gxs, gzs)
    hg = height(GX, GZ)
    if rim_step:
        # Edges follow the coarser neighbour's straight edges (no cracks).
        for e in (0, -1):
            a = np.floor((gxs - gx0) / rim_step) * rim_step + gx0
            b = np.minimum(a + rim_step, gx1)
            t = (gxs - a) / rim_step
            hg[e, :] = height(a, np.full_like(a, gzs[e])) * (1 - t) + height(b, np.full_like(b, gzs[e])) * t
            a = np.floor((gzs - gz0) / rim_step) * rim_step + gz0
            b = np.minimum(a + rim_step, gz1)
            t = (gzs - a) / rim_step
            hg[:, e] = height(np.full_like(a, gxs[e]), a) * (1 - t) + height(np.full_like(b, gxs[e]), b) * t
    # Off the Shelf, the grid drops away under the skirt's lip.
    dxg, dzg = GX - CX, GZ - CZ
    out = np.sqrt(dxg * dxg + dzg * dzg) > outline(np.arctan2(dzg, dxg)) + 6.0
    hg = np.where(out, hg - 0.5, hg)
    nxv = len(gxs)
    verts = np.stack([GX.ravel(), hg.ravel(), GZ.ravel()], axis=1)
    faces = []
    allin = ~out
    for i in range(len(gzs) - 1):
        for j in range(nxv - 1):
            if keep is not None and not keep(gxs[j], gxs[j + 1], gzs[i], gzs[i + 1]):
                continue
            # Drop cells wholly off the Shelf (the map's cut does the rest).
            if not (allin[i, j] or allin[i + 1, j] or allin[i, j + 1] or allin[i + 1, j + 1]):
                continue
            a = i * nxv + j
            faces.append((a, a + nxv, a + nxv + 1, a + 1))
    return mesh_object(name, verts, faces)


print('meshes')
# Near: round the hall and the pad, 3.2 m (edges on the 20 m grid... 3.2
# does not divide 20, so the near square is 640 m = 200 x 3.2 and its
# edges sit on multiples of 160 m, which the far grid at 20 m also hits).
NX0, NX1, NZ0, NZ1 = -320.0, 320.0, -320.0, 320.0
near = grid('shelf_near', NX0, NX1, NZ0, NZ1, 3.2, rim_step=20.0)
export([near], os.path.join(OUT, 'shelf_near.glb'))


def off_near(x0, x1, z0, z1):
    return not (x0 >= NX0 - 0.01 and x1 <= NX1 + 0.01 and z0 >= NZ0 - 0.01 and z1 <= NZ1 + 0.01)


far = grid('shelf_far', -400.0, 2800.0, -1600.0, 1600.0, 20.0, keep=off_near)
export([far], os.path.join(OUT, 'shelf_far.glb'))


def skirt_rings(rim_xz, rim_h, centre, depth, seed, strata=13.0):
    """Rings from the rim down: strata walls (ledge, riser, undercut in each
    band), fractured and pitted, then the hanging mass, lumpy, narrowing to
    a broken point. rim_xz (n, 2), rim_h (n,)."""
    n = len(rim_xz)
    rr = np.random.default_rng(seed)
    rel = rim_xz - centre
    th = np.arctan2(rel[:, 1], rel[:, 0])
    rmean = np.sqrt((rel ** 2).sum(1)).mean()
    u = np.unwrap(th) * rmean          # metres round the rim
    sc = rmean / 1300.0                 # small fragments: everything smaller
    levels = []
    y = 0.0
    while y < depth * 0.24:
        step = strata * rr.uniform(0.7, 1.4)
        # One ring a band: the ledge-and-undercut rings went with the
        # ledges (the photographed rock carries the beds), half the mesh.
        levels.append((y, 0.0, 0.0))
        y += step
    for k in range(1, 19):
        t = k / 18.0
        levels.append((depth * (0.24 + 0.76 * t), t, 0.0))
    out = []
    for (yd, t, lip) in levels:
        v = np.full_like(u, yd)
        # Out from the middle (metres): pits and buttresses, then columns
        # (vertical fractures: fine across, long down), then the bands' own
        # ledges and undercuts.
        # (At the size a real canyon wall shows them: buttresses tens of
        # metres out, gullies cut deep down the joints, each hard bed a
        # ledge with an undercut under it.)
        o = fbm(u, v * 0.5, 1 / (90 * sc + 8), 4, seed + 3, 0.55) * 30 * sc
        # (Nothing finer than four vertices round the rim: a bump finer than
        # the mesh came out as zigzags from ring to ring. The scan's own
        # normal map carries that scale.)
        o += fbm(u, v * 0.05, 1 / (32 * sc + 2), 2, seed + 5, 0.5) * 4.0 * sc
        o -= ridged(u, v * 0.05, 1 / (34 * sc + 4), 3, seed + 7) * 11.0 * sc
        # Ledges: small, and the same all along a bed (a ledge that came and
        # went round the rim stacked into zigzags down the wall).
        o += lip * 0.0 * sc   # (the photographed rock carries the beds)
        # The top ring is the ground's own edge: no offset there, coming in
        # over the first metres down, so the wall meets the top without a seam.
        o *= np.clip(yd / (12.0 * sc + 2.0), 0.0, 1.0)
        # And never out past the top's edge near the top (an edge is the
        # outermost of a cliff; a lip out past it read from above as teeth):
        # only cut in, until well down the wall.
        o = np.where(o > 0, o * np.clip((yd - 8.0 * sc) / (30.0 * sc + 4.0), 0.0, 1.0), o)
        # The underside: in toward the middle, at a different rate round the
        # rim (one side bulges, another is cut away under), lumpy.
        pw = 0.55 + 2.2 * np.clip(vnoise(u, u * 0.0, 1 / (900 * sc + 60), seed + 15) * 0.5 + 0.5, 0, 1)
        inward = t ** pw
        lump = fbm(u, v, 1 / (220 * sc + 20), 4, seed + 11, 0.55) * 0.35 * t
        f = (1.0 - inward) * (1.0 + lump)
        r0 = np.sqrt((rel ** 2).sum(1))
        rr_ = np.maximum(r0 * f + o * (1.0 - 0.6 * t), 0.0)
        dirn = rel / np.maximum(r0[:, None], 1e-6)
        p = centre + dirn * rr_[:, None]
        # Hanging spurs below: some columns reach further down.
        # How deep the mass reaches differs round the rim too.
        reach_k = 0.55 + 0.9 * np.clip(vnoise(u, u * 0.0, 1 / (700 * sc + 50), seed + 17) * 0.5 + 0.5, 0, 1)
        under = np.where(t > 0, depth * 0.24 + (yd - depth * 0.24) * reach_k, yd)
        drop = under + (np.clip(fbm(u, v * 0.0, 1 / (90 * sc + 10), 2, seed + 13), 0, None) * depth * 0.3 * t ** 2)
        yy = rim_h - drop
        out.append(np.stack([p[:, 0], yy, p[:, 1]], axis=1))
    tip = np.array([[centre[0] + rr.uniform(-0.25, 0.25) * rmean, out[-1][:, 1].mean() - depth * 0.06, centre[1] + rr.uniform(-0.25, 0.25) * rmean]])
    return out, tip


def skirt_mesh(name, rings, tip, top=None):
    n = len(rings[0])
    verts = np.concatenate(rings + [tip])
    faces = []
    for k in range(len(rings) - 1):
        a, b = k * n, (k + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a + i, b + i, b + j, a + j))
    t = len(verts) - 1
    last = (len(rings) - 1) * n
    tris = [(last + i, t, last + (i + 1) % n) for i in range(n)]
    o = mesh_object(name, verts, [f for f in faces])
    # Triangles to the tip (a separate list: one face size per call).
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    for f in tris:
        try:
            bm.faces.new([bm.verts[i] for i in f])
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    o.data.shade_smooth()
    return o


print('skirt')
SEG = 1300
# Round the rim, dense where it is seen up close (the colony's edge and the
# pad's ledge, theta near pi: under a metre apart) and sparse far off: an
# even 7 m stepped the ledge's sides into stairs.
fine = np.linspace(0, 2 * math.pi, 20000, endpoint=False)
dens = 1 + 14 * np.exp(-((np.angle(np.exp(1j * (fine - math.pi - 0.03)))) / 0.12) ** 2)
cdf = np.concatenate([[0], np.cumsum(dens)])[:-1]
cdf /= cdf[-1] + dens[-1]
th = np.interp(np.arange(SEG) / SEG, cdf, fine)
er = outline(th)
rim = np.stack([CX + np.cos(th) * er, CZ + np.sin(th) * er], axis=1)
rim_h = height(rim[:, 0], rim[:, 1]) - 1.5 - np.abs(np.sin(th * 97) * 1.2)
rings, tip = skirt_rings(rim, rim_h, np.array([CX, CZ]), 820.0, 5)
skirt = skirt_mesh('shelf_skirt', rings, tip)
export([skirt], os.path.join(OUT, 'shelf_skirt.glb'))

print('fragments')


def fragment(name, seed, radius):
    """A piece of crust broken off the world: a slab, not a floating
    mountain (the old ones narrowed smoothly to a point, a fantasy look).
    Its top is the old ground, terraced; its sides are fracture faces, flat
    planes where it split from its neighbours, roughened; its underside is
    the broken rock below, faceted and jagged. Made as a dense sphere
    pressed flat against a dozen planes (every vertex past a plane is moved
    onto it), so the faces are true planes and the topology stays clean.
    Blender axes here (z up); the sites come out in Godot axes."""
    from mathutils import noise, Vector
    rr = np.random.default_rng(seed)
    noise.seed_set(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1.0)
    P = np.array([v.co[:] for v in bm.verts])
    P *= np.array([radius, radius * rr.uniform(0.7, 0.9), radius * 0.62])
    # Lumpy before the cuts, so no two pieces are the same ellipsoid.
    for k, p in enumerate(P):
        q = Vector(p / radius * 1.3)
        P[k] = p * (1.0 + 0.16 * noise.noise(q) + 0.06 * noise.noise(q * 3.1))
    planes = [(np.array([0.0, 0.0, 1.0]), radius * 0.1)]   # the old ground
    for c in range(rr.integers(5, 8)):
        # Fractures round the sides: steep, a little off vertical.
        a = rr.uniform(0, 2 * math.pi)
        tilt = rr.uniform(-0.45, 0.25)
        n = np.array([math.cos(a), math.sin(a), tilt])
        planes.append((n / np.linalg.norm(n), radius * rr.uniform(0.55, 0.85)))
    for c in range(rr.integers(3, 6)):
        # The underside: broken off below at angles, not rounded.
        a = rr.uniform(0, 2 * math.pi)
        n = np.array([math.cos(a) * rr.uniform(0.4, 1.0), math.sin(a) * rr.uniform(0.4, 1.0), -1.0])
        planes.append((n / np.linalg.norm(n), radius * rr.uniform(0.3, 0.5)))
    for n, d in planes:
        over = P @ n - d
        P -= np.outer(np.maximum(over, 0.0), n)
    top = P[:, 2] > radius * 0.1 - 1e-3
    # Fracture faces are rough at every scale; the top is ground, terraced
    # as the Shelf's is.
    for k, p in enumerate(P):
        q = Vector(p / radius)
        if top[k]:
            x, y = p[0], p[1]
            h = fbm(np.array([x + seed * 1000]), np.array([-y]), 1 / (radius * 0.9), 4, seed, 0.55)[0] * radius * 0.12
            h = terrace(np.array([h]), radius * 0.03, 0.5)[0] * 0.6 + h * 0.4
            rim = np.hypot(x / radius, y / radius)
            P[k, 2] += h * max(0.0, 1.0 - rim ** 4) - radius * 0.02 * rim ** 2
        else:
            g = noise.noise(q * 5.0) * 0.022 + noise.noise(q * 13.0) * 0.009
            # Beds in the broken sides: a ledge every few metres down.
            bed = math.sin(p[2] / (radius * 0.045) * math.pi + noise.noise(q * 2.0) * 2.0)
            dirn = p / max(np.linalg.norm(p), 1e-6)
            P[k] += dirn * radius * (g + 0.006 * bed)
    for v, p in zip(bm.verts, P):
        v.co = p
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    # Crisp where two fracture faces meet, soft over the rough of a face.
    es = o.modifiers.new('split', 'EDGE_SPLIT')
    es.split_angle = math.radians(38.0)
    es.use_edge_sharp = False
    bpy.context.view_layer.objects.active = o
    dec = o.modifiers.new('dec', 'DECIMATE')
    dec.ratio = 0.45
    o.modifiers.move(1, 0)
    export([o], os.path.join(OUT, name + '.glb'))
    # Where something could stand on its top (Godot axes, the piece's own
    # space): a dead town's houses and its last lights (CradleWorld).
    tops = P[top]
    reach = np.hypot(tops[:, 0], tops[:, 1])
    inner = tops[reach < np.percentile(reach, 55)]
    pick = rr.choice(len(inner), size=min(40, len(inner)), replace=False)
    SITES[name] = [[round(float(q[0]), 2), round(float(q[2]), 2), round(float(-q[1]), 2)] for q in inner[pick]]


SITES = {}


fragment('frag_a', 101, 520.0)
fragment('frag_b', 202, 380.0)
fragment('frag_c', 303, 260.0)

# The Shelf dressed: boulders over the plain (fewer and bigger far off),
# and small outposts out on it, each lit. Godot axes (x, y, z).
rr = np.random.default_rng(77)
rocks = []
while len(rocks) < 900:
    d = 30 + 900 * rr.random() ** 1.6
    a = rr.uniform(0, 2 * math.pi)
    x, z = math.cos(a) * d, -20 + math.sin(a) * d
    rel = math.atan2(z - CZ, x - CX)
    rr_ = math.hypot(x - CX, z - CZ)
    if rr_ > outline(np.array([rel]))[0] - 14:
        continue
    if math.hypot(x - 40, z + 20) < 120 or math.hypot(x - PAD[0], z - PAD[1]) < 50 or x < 8 and abs(z + 22) < 30:
        continue
    y = float(height(np.array([x]), np.array([z]))[0])
    size = 0.4 + 7.0 * rr.random() ** 3.2 * (0.5 + d / 900)
    rocks.append([round(x, 1), round(y, 2), round(z, 1), round(size, 2), round(rr.uniform(0, 6.28), 2)])
posts = []
while len(posts) < 12:
    d = rr.uniform(180, 1100)
    a = rr.uniform(-1.4, 1.4)
    x, z = 40 + math.cos(a) * d, -20 + math.sin(a) * d
    rel = math.atan2(z - CZ, x - CX)
    if math.hypot(x - CX, z - CZ) > outline(np.array([rel]))[0] - 60:
        continue
    posts.append([round(x, 1), round(float(height(np.array([x]), np.array([z]))[0]), 2), round(z, 1)])
SITES['rocks'] = rocks
SITES['posts'] = posts
import json
with open(os.path.join(OUT, 'cradle_sites.json'), 'w') as f:
    json.dump(SITES, f)

with open(os.path.join(OUT, 'cradle_marks.txt'), 'w') as f:
    f.write('pad %.2f\n' % height(np.array([PAD[0]]), np.array([PAD[1]]))[0])
    f.write('hall %.2f\n' % height(np.array([0.0]), np.array([-20.0]))[0])
    f.write('sun %.4f %.4f %.4f\n' % tuple(SUN))
print('done', len(near.data.vertices), len(far.data.vertices), len(skirt.data.vertices))
