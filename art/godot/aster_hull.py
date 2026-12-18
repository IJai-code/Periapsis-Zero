"""The Aster's hull on Ashfall: a freighter's aft section broken off at the
bridge and lying where it came down. Built as one is: a skin of plates on
frames and stringers. Plates are separate, seamed and a little proud or
sunk; some are gone, more toward the break, where the last ones peel
outward and the frames end bent. A deck inside shows through the break;
three engine bells at the stern. Scanned materials (ambientCG, CC0);
ambient occlusion baked on UV2 (the sun moves over Ashfall, so only AO).

Blender's -Y is the game's forward: the break faces the bridge, which
lies 34 m on (game/scripts/reach/ashfall_site.gd).

    blender -b --factory-startup --python art/godot/aster_hull.py -- <out dir> [--quick]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector, noise  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)
scene = K.setup()
rng = random.Random(41)
M = {
    'skin': K.acg_material('aw_skin', 'MetalPlates013', tint=(1.0, 0.98, 0.94)),
    'band': K.acg_material('aw_band', 'PaintedMetal004', tint=(1.0, 0.95, 0.9)),
    'frame': K.acg_material('aw_frame', 'Metal027', tint=(0.42, 0.4, 0.38), metal_k=0.8),
    'deck': K.acg_material('aw_deck', 'DiamondPlate008C', tint=(0.5, 0.5, 0.5)),
    'inner': K.flat_material('aw_inner', (0.05, 0.05, 0.05), 0.85),
    'engine': K.acg_material('aw_engine', 'Metal027', tint=(0.2, 0.19, 0.18), metal_k=0.9),
}
for m in M.values():
    m.use_backface_culling = False

A, B, ZC, N = 4.6, 3.2, 3.2, 3.0          # section half-width, half-height, centre, squareness
SEG = 48                                   # round the section
Y_AFT, Y_BREAK = 21.0, -20.0
DV = 0.6                                   # plate row pitch along her


def section(u, y, inset=0.0):
    """A point on the hull's section at angle u (0 at the keel), y along,
    with the stern a little narrower."""
    t = 1.0 - 0.1 * max(0.0, (y - 12.0) / 9.0)
    a = 2 * math.pi * u
    s, c = math.sin(a), -math.cos(a)
    r = 1.0 / ((abs(s) ** N + abs(c) ** N) ** (1.0 / N))
    x, z = s * r * (A - inset) * t, c * r * (B - inset) * t
    return Vector((x, y, ZC + z))


def normal_at(u, y):
    p0, p1 = section(u - 0.002, y), section(u + 0.002, y)
    tangent = (p1 - p0).normalized()
    return Vector((0, 1, 0)).cross(tangent).normalized()


def break_end(i):
    """Where her skin ends at the break, column i: torn, not cut."""
    return Y_BREAK + 1.2 + 2.4 * (noise.noise(Vector((i * 0.31, 0.5, 2.0))) + 0.5 * noise.noise(Vector((i * 1.3, 4.0, 1.0))))


def uv_for(p, n):
    ax = max(range(3), key=lambda k: abs(n[k]))
    if ax == 0:
        return (p.y / 2.2, p.z / 2.2)
    if ax == 1:
        return (p.x / 2.2, p.z / 2.2)
    return (p.x / 2.2, p.y / 2.2)


def link(name, bm, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    ob['unwrap'] = True
    return ob


def quad(bm, uvl, pts):
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    f.normal_update()
    for loop in f.loops:
        loop[uvl].uv = uv_for(loop.vert.co, f.normal)
    return f


# --- The skin: plates of 3 x 2 cells, seamed, some gone. ---------------------
skin, band = bmesh.new(), bmesh.new()
skin_uv, band_uv = skin.loops.layers.uv.new('UVMap'), band.loops.layers.uv.new('UVMap')
inner = bmesh.new()
inner_uv = inner.loops.layers.uv.new('UVMap')
rows = int((Y_AFT - Y_BREAK) / DV)
missing = set()
for pi in range(0, SEG, 3):
    for pj in range(0, rows, 2):
        y0 = Y_AFT - pj * DV
        near_break = max(0.0, 1.0 - (y0 - Y_BREAK) / 9.0)
        if rng.random() < 0.05 + 0.4 * near_break * near_break:
            missing.add((pi, pj))
GAP = 0.018
for pi in range(0, SEG, 3):
    for pj in range(0, rows, 2):
        if (pi, pj) in missing:
            continue
        lift = rng.uniform(-0.012, 0.03)
        y_top = Y_AFT - pj * DV
        y_bot = y_top - 2 * DV
        end = max(break_end(pi), break_end(pi + 3))
        if y_top < end:
            continue
        cut = y_bot < end
        y_bot = max(y_bot, end)
        # A stripe of her company colour round her, two plates wide.
        target, uvl = (band, band_uv) if 6.0 < y_top < 8.5 else (skin, skin_uv)
        peel = 0.0
        if cut or y_bot - Y_BREAK < 2.5:
            peel = rng.uniform(0.15, 0.6)
        u0, u1 = pi / SEG, (pi + 3) / SEG
        cells_u = [u0 + (u1 - u0) * k / 3 for k in range(4)]
        cells_y = [y_top - GAP, (y_top + y_bot) / 2, y_bot + GAP]
        grid = []
        for yy in cells_y:
            row = []
            for k, uu in enumerate(cells_u):
                uu = uu + (GAP / 24.0 if k == 0 else (-GAP / 24.0 if k == 3 else 0.0))
                p = section(uu, yy) + normal_at(uu, yy) * lift
                if peel:
                    # Bent out from her aft edge, more the further toward the tear.
                    k_out = (y_top - yy) / max(0.01, y_top - y_bot)
                    p += normal_at(uu, yy) * peel * k_out * k_out * 1.4
                row.append(p)
            grid.append(row)
        for j in range(2):
            for k in range(3):
                quad(target, uvl, [grid[j][k], grid[j][k + 1], grid[j + 1][k + 1], grid[j + 1][k]])
        # The dark backing under a plate that is there.
        for j in range(2):
            for k in range(3):
                pts = [section(cells_u[k + dk], cells_y[j + dj], 0.06) for dj, dk in ((0, 0), (0, 1), (1, 1), (1, 0))]
                quad(inner, inner_uv, pts)
link('skin', skin, M['skin'])
link('band', band, M['band'])
link('backing', inner, M['inner'])

# --- Frames every 1.5 m, stringers along her. ----------------------------------
frames = bmesh.new()
fuv = frames.loops.layers.uv.new('UVMap')


def beam(bm, uvl, path, w, h, closed):
    """A rectangular section swept along a path of (point, outward) pairs."""
    rings = []
    for p, n in path:
        side = n.cross(Vector((0, 1, 0))).normalized() if abs(n.y) < 0.9 else Vector((1, 0, 0))
        along = n.cross(side).normalized()
        rings.append([p + along * (w / 2) * sa - n * h * sb for sa, sb in ((-1, 0), (1, 0), (1, 1), (-1, 1))])
    vs = [[bm.verts.new(c) for c in r] for r in rings]
    count = len(vs) if closed else len(vs) - 1
    for i in range(count):
        a, b = vs[i], vs[(i + 1) % len(vs)]
        for k in range(4):
            f = bm.faces.new([a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]])
            f.normal_update()
            for loop in f.loops:
                loop[uvl].uv = uv_for(loop.vert.co, f.normal)


y = Y_AFT - 0.75
while y > Y_BREAK - 1.0:
    # A frame is drawn in unbroken runs: where the tear has taken it, or
    # (near the break) where it snapped, the run ends; no beam jumps a gap.
    near = max(0.0, 3.0 - (y - Y_BREAK))
    runs, path = [], []
    for i in range(SEG + 1):
        ii = i % SEG
        gone = y < break_end(ii) - 0.6 or (near > 0 and rng.random() < 0.12 * near)
        if gone:
            if len(path) > 3:
                runs.append(path)
            path = []
            continue
        u = ii / SEG
        n = normal_at(u, y)
        p = section(u, y, 0.07)
        if near:
            p += n * 0.14 * near * (0.5 + 0.5 * noise.noise(Vector((ii * 0.4, y, 0.0))))
        path.append((p, n))
    if len(path) > 3:
        runs.append(path)
    whole = len(runs) == 1 and len(runs[0]) == SEG + 1
    for run in runs:
        beam(frames, fuv, run[:SEG] if whole else run, 0.14, 0.28, whole)
    y -= 1.5
for u in (0.08, 0.2, 0.3, 0.42, 0.58, 0.7, 0.8, 0.92):
    i = int(u * SEG)
    y_end = break_end(i) - 0.3
    path = [(section(u, yy, 0.36), normal_at(u, yy)) for yy in [Y_AFT - k * 1.0 for k in range(int((Y_AFT - y_end) / 1.0) + 1)]]
    beam(frames, fuv, path, 0.12, 0.2, False)
link('frames', frames, M['frame'])

# --- Her deck, and what is under it, seen through the break. -------------------
K.box('deck', (-3.9, Y_BREAK + 0.4, 1.05), (3.9, Y_AFT - 1.5, 1.2), M['deck'], 2.0)
for x in (-2.6, 0.0, 2.6):
    K.box(f'joist{x}', (x - 0.1, Y_BREAK + 0.6, 0.45), (x + 0.1, Y_AFT - 1.5, 1.05), M['frame'], 1.0)
# In the hold, near the tear: a cradle built for something heavy, its
# straps torn, empty (what rode it was thrown clear over Hearthstone).
M['strap'] = K.acg_material('aw_strap', 'Fabric030', tint=(0.85, 0.45, 0.12))
CX, CY = -1.6, -13.0
K.box('cradle_base', (CX - 0.8, CY - 1.1, 1.2), (CX + 0.8, CY + 1.1, 1.32), M['frame'], 1.0)
for sx in (-1, 1):
    for sy in (-1, 1):
        K.box(f'cradle_post{sx}{sy}', (CX + sx * 0.8 - 0.06, CY + sy * 1.1 - 0.06, 1.32), (CX + sx * 0.8 + 0.06, CY + sy * 1.1 + 0.06, 2.4), M['frame'], 1.0)
for sx in (-1, 1):
    K.box(f'cradle_rail{sx}', (CX + sx * 0.8 - 0.05, CY - 1.1, 2.3), (CX + sx * 0.8 + 0.05, CY + 1.1, 2.4), M['frame'], 1.0)
for k, (yy, droop, torn) in enumerate(((-0.6, 0.9, 0.0), (0.0, 1.0, 0.45), (0.6, 0.85, 0.2))):
    # Each strap hangs from a rail; the torn ones end short, frayed.
    for sx in (-1, 1):
        length = droop * (1.0 - (torn if sx > 0 else torn * 0.4))
        x0 = CX + sx * 0.78
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new('UVMap')
        pts = []
        for t in range(7):
            f = t / 6.0
            pts.append(Vector((x0 - sx * 0.35 * f, CY + yy + 0.03 * math.sin(f * 5 + k), 2.32 - length * f + 0.12 * f * f)))
        for t in range(6):
            a0, a1 = pts[t], pts[t + 1]
            w = Vector((0, 0.075, 0))
            f = bm.faces.new([bm.verts.new(a0 - w), bm.verts.new(a0 + w), bm.verts.new(a1 + w), bm.verts.new(a1 - w)])
            for loop in f.loops:
                loop[uvl].uv = (loop.vert.co.y * 4, loop.vert.co.z * 4)
        link(f'strap{k}{sx}', bm, M['strap'])
# Its furrow: deck plates buckled in a line out through the tear.
bm = bmesh.new()
uvl = bm.loops.layers.uv.new('UVMap')
for k in range(6):
    # Each a crease across the furrow: the plate pushed up into a ridge,
    # torn at its ends.
    y0 = CY - 1.3 - k * 1.0
    xc = CX + k * 0.1
    hgt = 0.14 + 0.1 * rng.random()
    w = 0.55 + 0.1 * rng.random()
    a0, a1 = Vector((xc - w, y0 - 0.45, 1.21)), Vector((xc + w, y0 - 0.45, 1.21))
    r0, r1 = Vector((xc - w * 0.8, y0, 1.21 + hgt)), Vector((xc + w * 0.8, y0, 1.21 + hgt * 0.8))
    b0, b1 = Vector((xc - w, y0 + 0.45, 1.21)), Vector((xc + w, y0 + 0.45, 1.21))
    for quad_pts in ((a0, a1, r1, r0), (r0, r1, b1, b0)):
        f = bm.faces.new([bm.verts.new(p) for p in quad_pts])
        for loop in f.loops:
            loop[uvl].uv = (loop.vert.co.x / 2.0, loop.vert.co.y / 2.0)
link('furrow', bm, M['deck'], smooth=False)

# Bulkhead at the stern end of the hold.
K.box('bulkhead', (-4.0, Y_AFT - 1.6, 0.3), (4.0, Y_AFT - 1.4, 6.0), M['inner'], 2.0)

# --- The stern: a block and three engine bells. --------------------------------
K.box('engine_block', (-3.3, Y_AFT - 0.4, 1.0), (3.3, Y_AFT + 1.6, 5.4), M['engine'], 1.6)
for x, z, r in ((-1.9, 2.4, 0.95), (1.9, 2.4, 0.95), (0.0, 4.4, 0.8)):
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    seg = 24
    outer0 = [Vector((x + math.cos(2 * math.pi * k / seg) * r * 0.62, Y_AFT + 1.6, z + math.sin(2 * math.pi * k / seg) * r * 0.62)) for k in range(seg)]
    outer1 = [Vector((x + math.cos(2 * math.pi * k / seg) * r, Y_AFT + 3.6, z + math.sin(2 * math.pi * k / seg) * r)) for k in range(seg)]
    inner1 = [Vector((x + math.cos(2 * math.pi * k / seg) * (r - 0.06), Y_AFT + 3.6, z + math.sin(2 * math.pi * k / seg) * (r - 0.06))) for k in range(seg)]
    inner0 = [Vector((x + math.cos(2 * math.pi * k / seg) * r * 0.55, Y_AFT + 1.7, z + math.sin(2 * math.pi * k / seg) * r * 0.55)) for k in range(seg)]
    for ring_a, ring_b in ((outer0, outer1), (outer1, inner1), (inner1, inner0)):
        va = [bm.verts.new(p) for p in ring_a]
        vb = [bm.verts.new(p) for p in ring_b]
        for k in range(seg):
            f = bm.faces.new([va[k], va[(k + 1) % seg], vb[(k + 1) % seg], vb[k]])
            for loop in f.loops:
                c = loop.vert.co
                loop[uvl].uv = (k / seg * 3.0, (c.y - Y_AFT) / 1.5)
    link(f'bell{x}', bm, M['engine'])
# A broken radiator fin and a mast stub on her back.
for k, yy in enumerate((9.0, 12.5)):
    top = section(0.5, yy)
    K.box(f'fin{k}', (top.x - 0.06, yy - 1.4, top.z - 0.2), (top.x + 0.06, yy + 1.4, top.z + 1.6 - k * 0.9), M['frame'], 1.0)
top = section(0.5, -6.0)
K.cylinder('mast', (top.x, -6.0), 0.12, top.z - 0.2, top.z + 2.4, M['frame'], 10, 1.0)

# --- Bake the occlusion, join, export. ------------------------------------------
ground = K.box('bake_ground', (-30, -40, 0.7), (30, 40, 0.9), M['deck'], 4.0, ['+z'])
meshes = K.prepare_meshes({'bake_ground'})
K.ao_map(meshes, 'aster_ao', 1024, 64 if QUICK else 192, os.path.join(OUT, 'aster_ao.png'), distance=2.5)
bpy.data.objects.remove(ground)
groups = {}
for o in [o for o in scene.objects if o.type == 'MESH']:
    groups.setdefault(o.data.materials[0].name, []).append(o)
for mat, obs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    obs[0].name = 'part_' + mat
K.export(os.path.join(OUT, 'aster_hull.glb'))
