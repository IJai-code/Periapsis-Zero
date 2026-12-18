"""Hearth's well, in the homes' materials (art/godot/hearth_home.py): a ring
of dry-laid crater stone with a poured cap, two timber posts, an iron winch
with its crank, rope down to a bucket, a little corrugated roof, and dark
water a long way down. Ambient occlusion baked on UV2, as the homes.

    blender -b --factory-startup --python art/godot/hearth_well.py -- <out dir> [--quick]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector, noise  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)
scene = K.setup()
M = {
    'stone': K.scan_material('hh_stone', 'rock_wall_10', tint=(0.92, 0.9, 0.86)),
    'cap': K.scan_material('hh_cap', 'concrete_wall_003', tint=(0.8, 0.78, 0.74)),
    'trim': K.acg_material('hh_trim', 'Wood067', tint=(0.6, 0.56, 0.5)),
    'roof': K.scan_material('hh_roof', 'rusty_painted_metal', tint=(0.78, 0.74, 0.72)),
    'steel': K.acg_material('hh_steel', 'Metal027', tint=(0.7, 0.7, 0.68), metal_k=0.7),
    'rope': K.acg_material('hh_rope', 'Fabric030', tint=(0.75, 0.62, 0.45)),
    'water': K.flat_material('hh_water', (0.02, 0.025, 0.03), 0.04),
}
M['roof'].use_backface_culling = False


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


def fbm(p, oct=3):
    a, f, s = 0.5, 1.0, 0.0
    for _ in range(oct):
        s += a * noise.noise(p * f)
        a *= 0.5
        f *= 2.1
    return s


def ring_wall(name, r_out, r_in, z0, z1, mat, seg=64, rows=10, amp=0.03):
    """A round wall, its outer face's stones proud and sunk, the inner face
    rougher, the top left for the cap."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')

    def face(r, sign, rough):
        grid = []
        for j in range(rows + 1):
            z = z0 + (z1 - z0) * j / rows
            row = []
            for i in range(seg):
                a = 2 * math.pi * i / seg
                p = Vector((math.cos(a) * r, math.sin(a) * r, z))
                if 0 < j < rows:
                    q = Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, z * 3.4))
                    h = max(0.0, fbm(q) + 0.15) + 0.25 * fbm(p * 9.0, 2)
                    p += Vector((math.cos(a), math.sin(a), 0)) * sign * h * rough
                row.append(bm.verts.new(p))
            grid.append(row)
        for j in range(rows):
            for i in range(seg):
                k = (i + 1) % seg
                q = [grid[j][i], grid[j][k], grid[j + 1][k], grid[j + 1][i]]
                f = bm.faces.new(q if sign > 0 else q[::-1])
                for loop, (u, v) in zip(f.loops, [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]):
                    loop[uv].uv = (u / seg * 2 * math.pi * r / 1.6, (z0 + (z1 - z0) * v / rows) / 1.6)
    face(r_out, 1, amp)
    face(r_in, -1, amp * 1.4)
    return link(name, bm, mat)


def annulus(name, r_out, r_in, z, mat, thick, seg=64):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    for zz, up in ((z + thick, True), (z, False)):
        outer = [bm.verts.new((math.cos(2 * math.pi * i / seg) * r_out, math.sin(2 * math.pi * i / seg) * r_out, zz)) for i in range(seg)]
        inner = [bm.verts.new((math.cos(2 * math.pi * i / seg) * r_in, math.sin(2 * math.pi * i / seg) * r_in, zz)) for i in range(seg)]
        for i in range(seg):
            k = (i + 1) % seg
            q = [outer[i], outer[k], inner[k], inner[i]]
            f = bm.faces.new(q[::-1] if up else q)
            for loop in f.loops:
                loop[uv].uv = (loop.vert.co.x / 1.2, loop.vert.co.y / 1.2)
    ob = link(name, bm, mat, smooth=False)
    # The cap's outer and inner edges.
    K.cylinder(name + '_edge', (0, 0), r_out, z, z + thick, mat, seg, 1.2)
    return ob


def pipe(name, a, b, r, mat, seg=12, tile=1.0):
    a, b = Vector(a), Vector(b)
    ob = K.cylinder(name, (0, 0), r, 0.0, (b - a).length, mat, seg, tile)
    rot = Vector((0, 0, 1)).rotation_difference((b - a).normalized()).to_matrix().to_4x4()
    ob.matrix_world = Matrix.Translation(a) @ rot
    return ob


R_OUT, R_IN, H = 0.95, 0.62, 0.85
ring_wall('ring', R_OUT, R_IN, -0.1, H, M['stone'])
annulus('cap', R_OUT + 0.05, R_IN - 0.02, H, M['cap'], 0.08)
# The water, a long way down; the shaft's dark wall above it.
K.cylinder('shaft', (0, 0), R_IN, -2.6, -0.1, M['stone'], 32, 1.6)
bm = bmesh.new()
uvl = bm.loops.layers.uv.new('UVMap')
vs = [bm.verts.new((math.cos(2 * math.pi * i / 32) * R_IN, math.sin(2 * math.pi * i / 32) * R_IN, -2.2)) for i in range(32)]
bm.faces.new(vs)
link('water', bm, M['water'], smooth=False)
# Posts, the winch, its crank, the rope and the bucket.
for sx in (-1, 1):
    x = sx * (R_OUT - 0.05)
    K.box(f'post{sx}', (x - 0.07, -0.07, -0.1), (x + 0.07, 0.07, 2.0), M['trim'], 0.8)
    K.box(f'brace{sx}', (x - 0.05, -0.32, -0.1), (x + 0.05, -0.22, 0.95), M['trim'], 0.8)
pipe('axle', (-R_OUT - 0.15, 0, 1.45), (R_OUT + 0.15, 0, 1.45), 0.045, M['steel'], 12)
pipe('drum', (-0.35, 0, 1.45), (0.35, 0, 1.45), 0.11, M['trim'], 16, 0.6)
pipe('crank1', (R_OUT + 0.15, 0, 1.45), (R_OUT + 0.15, 0, 1.12), 0.025, M['steel'], 8)
pipe('crank2', (R_OUT + 0.15, 0, 1.12), (R_OUT + 0.35, 0, 1.12), 0.03, M['trim'], 8)
pipe('rope', (0.05, -0.1, 1.42), (0.05, -0.1, 0.55), 0.012, M['rope'], 6)
K.cylinder('bucket', (0.05, -0.1), 0.15, 0.25, 0.55, M['steel'], 16, 0.6)
K.cylinder('bucket_in', (0.05, -0.1), 0.14, 0.27, 0.55, M['steel'], 16, 0.6)
pipe('bail', (-0.1, -0.1, 0.55), (0.2, -0.1, 0.55), 0.008, M['steel'], 6)
# The roof: two sheets on a ridge.
for sy in (-1, 1):
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    pts = [(-R_OUT - 0.35, 0, 2.3), (R_OUT + 0.35, 0, 2.3), (R_OUT + 0.35, sy * 1.15, 1.75), (-R_OUT - 0.35, sy * 1.15, 1.75)]
    f = bm.faces.new([bm.verts.new(p) for p in (pts if sy < 0 else pts[::-1])])
    for loop in f.loops:
        loop[uvl].uv = (loop.vert.co.x / 2.0, loop.vert.co.y / 2.0)
    sh = link(f'roof{sy}', bm, M['roof'], smooth=False)
    sh.modifiers.new('t', 'SOLIDIFY').thickness = 0.025
K.box('ridge', (-R_OUT - 0.1, -0.06, 2.0), (R_OUT + 0.1, 0.06, 2.3), M['trim'], 0.8)

ground = K.box('bake_ground', (-8, -8, -0.2), (8, 8, 0.0), M['cap'], 2.0, ['+z'])
for o in list(scene.objects):
    if o.type == 'MESH' and o.modifiers:
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
meshes = K.prepare_meshes({'bake_ground'})
K.ao_map(meshes, 'well_ao', 512, 64 if QUICK else 256, os.path.join(OUT, 'well_ao.png'), distance=1.2)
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
K.export(os.path.join(OUT, 'well.glb'))
