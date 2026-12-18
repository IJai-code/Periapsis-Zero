"""The ore lodes the explorer cuts (game/art/outpost/ore-<kind>.glb), rebuilt
on a scanned boulder (Poly Haven, CC0) in place of the outpost kit's grey
primitives. The ore sits where it would: dark metallic nodules of ferrite
weathering out of the rock, lumen's glassy prisms growing from cracks,
resin beaded and run down the faces. Placed by casting down onto the
boulder, so nothing floats. Same names and footprint as before (about
1.3 m across, origin on the ground), so outpost.gd is unchanged.

    blender -b --factory-startup --python art/godot/ore_lodes.py -- <ferrite|lumen|resin> <out dir>
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector, noise  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
KIND, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
scene = K.setup()
rng = random.Random({'ferrite': 3, 'lumen': 5, 'resin': 8}[KIND])

# The boulder: one scan for all three, turned and squashed differently.
rock = K.prop('boulder_01', (0, 0), rot={'ferrite': 0, 'lumen': 120, 'resin': 240}[KIND], tris=2600, name='rock')
bb = [Vector(c) for c in rock.bound_box]
w = max(max(v.x for v in bb) - min(v.x for v in bb), max(v.y for v in bb) - min(v.y for v in bb))
h = max(v.z for v in bb)
k = 1.35 / w
for v in rock.data.vertices:
    v.co = Vector((v.co.x * k, v.co.y * k, v.co.z * k * min(1.0, 0.85 / (h * k)) - 0.08))
rock.data.update()
for p in rock.data.polygons:
    p.use_smooth = True
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()


def hit(x, y):
    """Where a ray straight down meets the boulder: point and normal."""
    ok, p, n, _i, ob, _m = scene.ray_cast(deps, Vector((x, y, 5.0)), Vector((0, 0, -1)))
    return (p, n) if ok and ob == rock else (None, None)


def link(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def lump(name, mat, at, normal, r, stretch=1.0, rough=0.35, sink=0.45):
    """A rounded nodule, noise-lumpy, half sunk into the rock."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    seed = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
    for v in bm.verts:
        d = v.co.normalized()
        v.co = d * r * (1.0 + rough * noise.noise(d * 2.3 + seed) + 0.12 * noise.noise(d * 7.0 + seed))
        v.co.z *= stretch
    uv = bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        for loop in f.loops:
            c = loop.vert.co
            loop[uv].uv = (c.x * 3 + c.z, c.y * 3 + c.z)
    ob = link(name, bm, mat)
    rot = Vector((0, 0, 1)).rotation_difference(normal).to_matrix().to_4x4()
    ob.matrix_world = Matrix.Translation(at - normal * r * sink) @ rot @ Matrix.Rotation(rng.random() * math.tau, 4, 'Z')
    return ob


def prism(name, mat, at, axis, r, length):
    """A six-sided crystal with a pointed termination."""
    bm = bmesh.new()
    ring0, ring1 = [], []
    twist = rng.random()
    for i in range(6):
        a = math.tau * (i + twist) / 6
        rr = r * (0.85 + 0.3 * rng.random())
        ring0.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, -0.05)))
        ring1.append(bm.verts.new((math.cos(a) * rr * 0.92, math.sin(a) * rr * 0.92, length)))
    tip = bm.verts.new((r * 0.1 * (rng.random() - 0.5), r * 0.1 * (rng.random() - 0.5), length + r * 1.7))
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new([ring0[i], ring0[j], ring1[j], ring1[i]])
        bm.faces.new([ring1[i], ring1[j], tip])
    bm.faces.new(ring0[::-1])
    uv = bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        for loop in f.loops:
            c = loop.vert.co
            loop[uv].uv = (math.atan2(c.y, c.x) / math.tau, c.z / 0.3)
    bm.normal_update()
    ob = link(name, bm, mat)
    for p in ob.data.polygons:
        p.use_smooth = False
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    ob.matrix_world = Matrix.Translation(at) @ rot
    return ob


def spots(n, spread, min_z=0.15):
    out = []
    tries = 0
    while len(out) < n and tries < n * 40:
        tries += 1
        a = rng.random() * math.tau
        d = math.sqrt(rng.random()) * spread
        p, nrm = hit(math.cos(a) * d, math.sin(a) * d)
        if p is None or p.z < min_z or nrm.z < 0.15:
            continue
        if any((p - q).length < 0.12 for q, _ in out):
            continue
        out.append((p, nrm))
    return out


if KIND == 'ferrite':
    # Hematite: steel-dark, rust in the hollows, a metal shine on the bumps.
    m = K.flat_material('ferrite', (0.34, 0.15, 0.08), rough=0.38, metal=0.55)
    for i, (p, n) in enumerate(spots(14, 0.55)):
        lump(f'nod{i}', m, p, n, 0.06 + rng.random() * 0.08, stretch=0.75, sink=0.35)
    # A seam of it across the face: smaller grains in a line.
    a0 = rng.random() * math.tau
    for t in range(14):
        s = -0.45 + t * 0.07
        p, n = hit(math.cos(a0) * s + 0.05 * math.sin(t * 1.7), math.sin(a0) * s + 0.05 * math.cos(t * 1.3))
        if p is not None and p.z > 0.1:
            lump(f'seam{t}', m, p, n, 0.025 + rng.random() * 0.025, stretch=0.6, sink=0.55)
elif KIND == 'lumen':
    # Glassy cyan prisms out of cracks, in clusters, a cold light inside.
    m = K.flat_material('lumen', (0.12, 0.42, 0.55), rough=0.05, emit=(0.2, 0.7, 0.95), strength=0.7)
    for c, (p, n) in enumerate(spots(5, 0.5, 0.2)):
        for i in range(rng.randint(5, 9)):
            axis = (n * 1.2 + Vector((0, 0, 0.8)) + Vector((rng.random() - 0.5, rng.random() - 0.5, rng.random() - 0.5)) * 1.1)
            off = Vector((rng.random() - 0.5, rng.random() - 0.5, 0)) * 0.12
            prism(f'x{c}_{i}', m, p + off - n * 0.03, axis, 0.014 + rng.random() * 0.022, 0.05 + rng.random() * 0.16)
else:
    # Amber sap: beads high on the rock, runs drawn down the faces.
    m = K.flat_material('resin', (0.36, 0.14, 0.02), rough=0.08, emit=(0.5, 0.2, 0.02), strength=0.12)
    for i, (p, n) in enumerate(spots(9, 0.55, 0.2)):
        r = 0.025 + rng.random() * 0.04
        lump(f'bead{i}', m, p, n, r, stretch=1.0, rough=0.12, sink=0.35)
        # Its run: smaller beads down the slope.
        q = p.copy()
        for t in range(rng.randint(2, 5)):
            down = Vector((n.x, n.y, 0)).normalized() * 0.06
            hp, hn = hit(q.x + down.x, q.y + down.y)
            if hp is None:
                break
            q = hp
            lump(f'run{i}_{t}', m, q, hn, r * (0.65 - t * 0.1), stretch=0.7, rough=0.1, sink=0.5)

for o in [o for o in scene.objects if o.type == 'MESH']:
    o['unwrap'] = True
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
    obs[0].name = mat
for o in scene.objects:
    if o.type == 'MESH':
        print('part', o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
K.export(os.path.join(OUT, 'ore-%s.glb' % KIND))
