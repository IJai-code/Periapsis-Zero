"""Wren's quarters, the Prologue's one room: a child's room cut into the
Shelf's rock on the last night, the big window looking west at the giant
and down at the Kestrel on her pad. Built from photo-scanned CC0 surfaces
and props (Poly Haven), lit by path tracing (Cycles: the low sun through
the window, the giant's light, the desk lamp, the seedlings' grow light),
and that light baked into one shared light map (the second UV set) so the
game draws it as a photograph for the cost of a texture.

    blender -b --factory-startup --python art/godot/wren_room.py -- <out dir> [--quick]

Writes <out>/wren_room.glb (every surface, its own textures, UV2 = the
light map) and <out>/wren_room_lightmap.png (irradiance, stored as
(L / LM_MAX) ** (1 / LM_GAMMA), decoded in game/shaders/home/baked.gdshader).

Axes here are Blender's: the window wall at y = 0 faces -Y (outside), the
door wall at y = DEPTH. In the game the room is turned so the window faces
west (CradleWorld): Blender -Y is Godot +Z, turned -90 degrees about up.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PH = os.path.join(ROOT, 'art', 'sources', 'polyhaven')
PHT = os.path.join(ROOT, 'art', 'sources', 'polyhaven-tex')

W, DEPTH, H = 4.4, 5.0, 2.55          # inside: width (x), depth (y), height
T = 0.22                               # wall thickness
WIN_W, WIN_H, SILL = 3.2, 1.85, 0.42    # the window opening, centred on x
WIN_DEPTH = 0.42                       # the window wall is thicker: pressure glass
DOOR_X0, DOOR_X1, DOOR_H = 0.55, 1.5, 2.08
LM_SIZE = 2048
LM_MAX = 24.0
LM_GAMMA = 3.0

# Cradle's sun and giant, in the room's Blender axes (see the module note).
SUN = Vector((-0.9, -0.42, 0.1)).normalized()
GIANT = Vector((0.25, -0.87, 0.42)).normalized()
VISTA = os.path.join(ROOT, 'build', 'vista', 'vista.exr')

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# --- Materials ---------------------------------------------------------------

def tex_node(nt, path, colour):
    n = nt.nodes.new('ShaderNodeTexImage')
    n.image = bpy.data.images.load(path, check_existing=True)
    if not colour:
        n.image.colorspace_settings.name = 'Non-Color'
    return n


def scan_material(name, tid, tint=None, rough_k=1.0):
    """A Principled material from a Poly Haven scan (diff, nor_gl, rough),
    read through the mesh's first UV map."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    folder = os.path.join(PHT, tid)
    pick = lambda kind: next((os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f'_{kind}_' in f), None)
    d = tex_node(nt, pick('diff'), True)
    if tint:
        # Tinted in the pixels (the GLB carries only a texture): a copy.
        import numpy as np
        src = d.image
        img = src.copy()
        img.name = f'{name}_diff'
        px = np.empty(len(src.pixels), dtype=np.float32)
        src.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        # The pixels are sRGB-encoded bytes read as 0..1: tint in linear.
        lin = px[:, :3] ** 2.2 * np.array(tint, dtype=np.float32)
        px[:, :3] = np.clip(lin, 0, 1) ** (1 / 2.2)
        img.pixels.foreach_set(px.ravel())
        img.update()
        d.image = img
    nt.links.new(d.outputs['Color'], bsdf.inputs['Base Color'])
    r = pick('rough')
    if r:
        rn = tex_node(nt, r, False)
        nt.links.new(rn.outputs['Color'], bsdf.inputs['Roughness'])
    n = pick('nor_gl')
    if n:
        nn = tex_node(nt, n, False)
        nm = nt.nodes.new('ShaderNodeNormalMap')
        nt.links.new(nn.outputs['Color'], nm.inputs['Color'])
        nt.links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    return m


def flat_material(name, colour, rough=0.6, metal=0.0, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*colour, 1.0)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1.0)
        b.inputs['Emission Strength'].default_value = strength
    return m


MAT = {
    'floor': scan_material('floor_linoleum', 'old_linoleum_flooring_01'),
    'wall': scan_material('wall_plaster', 'worn_plaster_wall', tint=(0.86, 0.82, 0.76)),
    'rock': scan_material('wall_rock', 'rock_wall_10', tint=(0.78, 0.7, 0.62)),
    'ceiling': scan_material('ceiling_concrete', 'concrete_wall_003', tint=(0.8, 0.78, 0.76)),
    'frame': scan_material('frame_metal', 'rusty_painted_metal', tint=(0.55, 0.58, 0.6)),
    'door': scan_material('door_metal', 'painted_metal_shutter', tint=(0.62, 0.6, 0.55)),
    'rug': scan_material('rug', 'fabric_pattern_07'),
    'cushion': scan_material('window_cushion', 'fabric_pattern_07', tint=(0.55, 0.5, 0.62)),
    'corridor': flat_material('corridor', (0.32, 0.31, 0.3), 0.7),
    'strip': flat_material('corridor_light', (0.9, 0.95, 1.0), 0.4, emit=(0.75, 0.85, 1.0), strength=6.0),
    'grow': flat_material('grow_light', (0.9, 0.8, 0.9), 0.4, emit=(1.0, 0.42, 0.82), strength=9.0),
    'glass': flat_material('glass', (0.9, 0.95, 1.0), 0.02),
}


# --- Geometry -----------------------------------------------------------------

def box(name, lo, hi, mat, tile=1.6, faces=None):
    """An axis-aligned box from lo to hi with world-scale UVs (one tile of
    the scan per `tile` metres), each face projected on its own plane.
    `faces` keeps only the named sides (-x, +x, -y, +y, -z, +z)."""
    lo, hi = Vector(lo), Vector(hi)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    c = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
    vid = lambda i, j, k: i * 4 + j * 2 + k
    verts = [bm.verts.new(v) for v in c]
    quads = {
        '-x': [vid(0, 0, 0), vid(0, 0, 1), vid(0, 1, 1), vid(0, 1, 0)],
        '+x': [vid(1, 0, 0), vid(1, 1, 0), vid(1, 1, 1), vid(1, 0, 1)],
        '-y': [vid(0, 0, 0), vid(1, 0, 0), vid(1, 0, 1), vid(0, 0, 1)],
        '+y': [vid(0, 1, 0), vid(0, 1, 1), vid(1, 1, 1), vid(1, 1, 0)],
        '-z': [vid(0, 0, 0), vid(0, 1, 0), vid(1, 1, 0), vid(1, 0, 0)],
        '+z': [vid(0, 0, 1), vid(1, 0, 1), vid(1, 1, 1), vid(0, 1, 1)],
    }
    for side, q in quads.items():
        if faces and side not in faces:
            continue
        f = bm.faces.new([verts[i] for i in q])
        axis = side[1]
        for loop in f.loops:
            p = loop.vert.co
            u, v = {'x': (p.y, p.z), 'y': (p.x, p.z), 'z': (p.x, p.y)}[axis]
            loop[uv].uv = (u / tile, v / tile)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def subdivided(ob, cuts, disp_tex=None, strength=0.0):
    """More vertices for a wall that is not flat (the rock), displaced."""
    bpy.context.view_layer.objects.active = ob
    m = ob.modifiers.new('sub', 'SUBSURF')
    m.subdivision_type = 'SIMPLE'
    m.levels = m.render_levels = cuts
    if disp_tex:
        d = ob.modifiers.new('disp', 'DISPLACE')
        d.texture = disp_tex
        d.strength = strength
        d.texture_coords = 'UV'
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    for mod in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


x0, x1 = -W / 2, W / 2
shell = []
# Floor and ceiling (the faces that look into the room).
shell.append(box('floor', (x0 - T, -WIN_DEPTH, -0.1), (x1 + T, DEPTH + T, 0.0), MAT['floor'], 1.2, ['+z']))
shell.append(box('ceiling', (x0 - T, -WIN_DEPTH, H), (x1 + T, DEPTH + T, H + 0.1), MAT['ceiling'], 2.0, ['-z']))
# The plaster wall on the left (-x), the rock on the right (+x).
shell.append(box('wall_left', (x0 - T, 0, 0), (x0, DEPTH, H), MAT['wall'], 1.8, ['+x']))
rock = box('wall_rock', (x1, 0, 0), (x1 + T, DEPTH, H), MAT['rock'], 2.2, ['-x'])
tex = bpy.data.textures.new('rock_disp', 'IMAGE')
tex.image = bpy.data.images.load(os.path.join(PHT, 'rock_wall_10', 'rock_wall_10_diff_2k.jpg'))
subdivided(rock, 6, tex, -0.09)
shell.append(rock)
# The door wall, the doorway cut out of it, and the corridor behind.
shell.append(box('wall_door_a', (x0, DEPTH, 0), (DOOR_X0, DEPTH + T, H), MAT['wall'], 1.8, ['-y', '+x']))
shell.append(box('wall_door_b', (DOOR_X1, DEPTH, 0), (x1, DEPTH + T, H), MAT['wall'], 1.8, ['-y', '-x']))
shell.append(box('wall_door_top', (DOOR_X0, DEPTH, DOOR_H), (DOOR_X1, DEPTH + T, H), MAT['wall'], 1.8, ['-y', '-z']))
cx0, cx1, cy1 = DOOR_X0 - 0.45, DOOR_X1 + 0.45, DEPTH + T + 1.8
shell.append(box('corridor', (cx0, DEPTH + T, 0), (cx1, cy1, DOOR_H + 0.25), MAT['corridor'], 1.5, ['+z', '-z', '-x', '+x', '-y']))
shell.append(box('corridor_floor', (cx0, DEPTH + T, -0.1), (cx1, cy1, 0.0), MAT['floor'], 1.2, ['+z']))
shell.append(box('corridor_light', (cx0 + 0.3, cy1 - 0.9, DOOR_H + 0.2), (cx1 - 0.3, cy1 - 0.75, DOOR_H + 0.24), MAT['strip'], 1.0, ['-z']))
# The window wall: thick, the opening lined in painted steel.
wx0, wx1 = -WIN_W / 2, WIN_W / 2
for nm, lo, hi in (('win_left', (x0, -WIN_DEPTH, 0), (wx0, 0, H)), ('win_right', (wx1, -WIN_DEPTH, 0), (x1, 0, H)),
                   ('win_low', (wx0, -WIN_DEPTH, 0), (wx1, 0, SILL)), ('win_top', (wx0, -WIN_DEPTH, SILL + WIN_H), (wx1, 0, H))):
    shell.append(box(nm, lo, hi, MAT['wall'], 1.8, ['+y']))
F = 0.07
for nm, lo, hi in (('frame_l', (wx0, -WIN_DEPTH, SILL), (wx0 + F, 0, SILL + WIN_H)),
                   ('frame_r', (wx1 - F, -WIN_DEPTH, SILL), (wx1, 0, SILL + WIN_H)),
                   ('frame_b', (wx0, -WIN_DEPTH, SILL), (wx1, 0.06, SILL + F)),
                   ('frame_t', (wx0, -WIN_DEPTH, SILL + WIN_H - F), (wx1, 0, SILL + WIN_H)),
                   ('mullion_a', (-0.52, -WIN_DEPTH + 0.06, SILL), (-0.46, -WIN_DEPTH + 0.16, SILL + WIN_H)),
                   ('mullion_b', (0.46, -WIN_DEPTH + 0.06, SILL), (0.52, -WIN_DEPTH + 0.16, SILL + WIN_H))):
    shell.append(box(nm, lo, hi, MAT['frame'], 0.8, ['+x', '-x', '+y', '+z', '-z']))
# A cushion along the sill: the window seat.
shell.append(box('window_seat', (wx0 + F, -WIN_DEPTH + 0.18, SILL + F), (wx1 - F, 0.06, SILL + F + 0.07), MAT['cushion'], 0.7, ['+z', '+y']))
# The rug.
shell.append(box('rug', (-1.3, 1.6, 0.0), (0.5, 3.8, 0.012), MAT['rug'], 1.8, ['+z']))
# The grow light over the seedlings (by the rock wall, near the window).
shell.append(box('grow_bar', (1.35, 0.35, 1.32), (2.05, 0.43, 1.35), MAT['grow'], 1.0, ['-z']))

# The glass: not baked (the light passes); drawn by the game.
glass = box('glass', (wx0, -WIN_DEPTH + 0.1, SILL), (wx1, -WIN_DEPTH + 0.11, SILL + WIN_H), MAT['glass'], 3.0, ['+y'])

# The door: baked shut; the game slides it into the wall (+x).
door = box('door', (DOOR_X0, DEPTH + T * 0.4, 0.0), (DOOR_X1, DEPTH + T * 0.6, DOOR_H), MAT['door'], 1.2, ['-y', '+y'])


# --- Props (Poly Haven, CC0) --------------------------------------------------

def prop(mid, at, rot=0.0, tris=None, scale=1.0, on=None):
    """Import a Poly Haven model, join it, decimate it to `tris`, stand its
    base at `at` (x, y, floor z) turned `rot` degrees about up."""
    folder = os.path.join(PH, mid)
    gltf = next(f for f in os.listdir(folder) if f.endswith('.gltf'))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, gltf))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    for o in new:
        if o.type != 'MESH':
            o.select_set(False)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    # Unparent (keeping the transform) and apply it, so the bounds are real.
    mw = ob.matrix_world.copy()
    ob.parent = None
    ob.matrix_world = mw
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new:
        try:
            if o != ob:
                bpy.data.objects.remove(o)
        except ReferenceError:
            pass
    ob.name = mid
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris and n > tris:
        d = ob.modifiers.new('dec', 'DECIMATE')
        d.ratio = tris / n
        bpy.ops.object.modifier_apply(modifier='dec')
    bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
    hi = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    base = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    me = ob.data
    for v in me.vertices:
        v.co = (v.co - base) * scale
    ob.location = (0, 0, 0)
    ob.rotation_euler = (0, 0, math.radians(rot))
    z = at[2] if len(at) > 2 else 0.0
    if on is not None:
        z = top(on)
    ob.location = (at[0], at[1], z)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return ob


def top(ob):
    return max((ob.matrix_world @ Vector(c)).z for c in ob.bound_box)


props = []
bed = prop('vintage_day_bed', (-0.55, 0.62), 0.0, 20000)
props.append(bed)
props.append(prop('throw_pillows_01', (-1.25, 0.55), 8.0, 6000, on=bed))
table = prop('side_table_01', (0.95, 0.9), 0.0, 3000)
props.append(table)
props.append(prop('chess_set', (0.95, 0.9), 12.0, 14000, on=table))
desk = prop('SchoolDesk_01', (1.72, 2.75), 90.0, 5000)
props.append(desk)
props.append(prop('SchoolChair_01', (1.15, 2.7), -80.0, 5000))
props.append(prop('desk_lamp_arm_01', (1.95, 3.15), 200.0, 12000, on=desk))
props.append(prop('vintage_radio_transceiver', (1.9, 2.55), -90.0, 15000, on=desk))
props.append(prop('alarm_clock_01', (1.85, 2.15), -120.0, 5000, on=desk))
props.append(prop('standing_picture_frame_01', (2.0, 3.35), -110.0, 3000, on=desk))
props.append(prop('plastic_thermos', (1.6, 3.25), 0.0, 3000, on=desk))
shelf = prop('wooden_bookshelf_worn', (-2.0, 3.0), -90.0, 10000)
props.append(shelf)
props.append(prop('book_encyclopedia_set_01', (-1.98, 3.0, 1.02), -90.0, 16000))
props.append(prop('rubber_duck_toy', (-1.95, 2.55, 1.02), -60.0, 3000))
props.append(prop('vintage_binocular', (0.25, -0.18, SILL + F), 160.0, 9000))
props.append(prop('seeding_tray_01', (1.7, 0.4, 0.0), 0.0, 6000, on=None))
props.append(prop('potted_plant_02', (-1.9, 4.6), 0.0, 20000))
props.append(prop('wicker_basket_01', (-1.6, 1.75), 25.0, 8000))
props.append(prop('rubber_boots', (0.15, 4.75), 15.0, 8000))
props.append(prop('old_gas_mask', (0.25, 4.97, 1.25), 0.0, 8000))
props.append(prop('industrial_wall_lamp', (-2.18, 3.0, 1.85), -90.0, 4000))
props.append(prop('modular_airduct_circular_01', (-1.2, 2.5, H - 0.35), 90.0, 8000))
# The seedlings stand on the window wall's ledge by the rock: raise them.
tray = bpy.data.objects['seeding_tray_01']
tray.location.z = 0.0
ledge = box('seed_ledge', (1.3, 0.0, 0.0), (2.2, 0.62, 0.78), MAT['frame'], 0.9, ['+z', '-x', '+y'])
shell.append(ledge)
tray.location.z = 0.78

# --- Light --------------------------------------------------------------------

# Outside: the window's own view (art/godot/cradle_vista.py), the same
# path-traced panorama the game shows, as the light coming in. Turned so
# its middle is straight out of the window (-Y); clamped so the sun's disc
# (the sun lamp's job) does not sparkle.
world = bpy.data.worlds.new('vista')
world.use_nodes = True
wt = world.node_tree
if os.path.exists(VISTA):
    tc = wt.nodes.new('ShaderNodeTexCoord')
    mp = wt.nodes.new('ShaderNodeMapping')
    mp.inputs['Rotation'].default_value = (0, 0, math.radians(-90))
    wt.links.new(tc.outputs['Generated'], mp.inputs['Vector'])
    env = wt.nodes.new('ShaderNodeTexEnvironment')
    env.image = bpy.data.images.load(VISTA)
    env.image.colorspace_settings.name = 'Linear Rec.709'
    wt.links.new(mp.outputs['Vector'], env.inputs['Vector'])
    clamp = wt.nodes.new('ShaderNodeMix')
    clamp.data_type = 'RGBA'
    sep = wt.nodes.new('ShaderNodeSeparateColor')
    cmb = wt.nodes.new('ShaderNodeCombineColor')
    wt.links.new(env.outputs['Color'], sep.inputs['Color'])
    for ch in ('Red', 'Green', 'Blue'):
        mn = wt.nodes.new('ShaderNodeMath')
        mn.operation = 'MINIMUM'
        mn.inputs[1].default_value = 3.0
        wt.links.new(sep.outputs[ch], mn.inputs[0])
        wt.links.new(mn.outputs['Value'], cmb.inputs[ch])
    tint = wt.nodes.new('ShaderNodeMixRGB')
    tint.blend_type = 'MULTIPLY'
    tint.inputs[0].default_value = 1.0
    tint.inputs[2].default_value = (0.72, 0.84, 1.0, 1)
    wt.links.new(cmb.outputs['Color'], tint.inputs[1])
    wt.links.new(tint.outputs[0], wt.nodes['Background'].inputs['Color'])
    wt.nodes['Background'].inputs['Strength'].default_value = 2.0
else:
    print('no vista yet: a dark sky')
    wt.nodes['Background'].inputs['Color'].default_value = (0.0015, 0.0013, 0.0014, 1)
scene.world = world

def lamp(name, kind, at, energy, colour, size=0.1, aim=None, **kw):
    d = bpy.data.lights.new(name, kind)
    d.energy = energy
    d.color = colour
    if kind == 'AREA':
        d.shape = kw.get('shape', 'DISK')
        d.size = size
        if 'size_y' in kw:
            d.size_y = kw['size_y']
    elif kind in ('POINT', 'SPOT'):
        d.shadow_soft_size = size
    if kind == 'SUN':
        d.angle = math.radians(0.6)
    ob = bpy.data.objects.new(name, d)
    scene.collection.objects.link(ob)
    ob.location = at
    if aim is not None:
        ob.rotation_euler = Vector(aim).to_track_quat('-Z', 'Y').to_euler()
    return ob

# Night: no sun. The giant's light comes in from the vista itself (cool
# against the lamps, the way moonlight is against a bulb).
# The desk lamp: a warm bulb under its shade, pointed at the desk.
lampob = bpy.data.objects['desk_lamp_arm_01']
lamp('desk_bulb', 'SPOT', (1.92, 2.95, top(desk) + 0.42), 45.0, (1.0, 0.62, 0.34), size=0.03, aim=(0.1, -0.15, -1.0))
bpy.data.lights['desk_bulb'].spot_size = math.radians(110)
bpy.data.lights['desk_bulb'].spot_blend = 0.6
# The grow light, down onto the seedlings.
lamp('grow', 'AREA', (1.7, 0.39, 1.31), 9.0, (1.0, 0.45, 0.85), size=0.7, aim=(0, 0, -1), shape='RECTANGLE', size_y=0.08)
# The corridor's strip, seen through the door.
lamp('corridor', 'AREA', ((cx0 + cx1) / 2, cy1 - 0.82, DOOR_H + 0.18), 30.0, (0.78, 0.86, 1.0), size=0.9, aim=(0, 0, -1), shape='RECTANGLE', size_y=0.12)
# The wall lamp by the bookshelf, low.
lamp('wall_lamp', 'POINT', (-2.0, 3.0, 1.78), 12.0, (1.0, 0.62, 0.36), size=0.05)

# --- The light map ------------------------------------------------------------

# Baked: the room itself and the big furniture, whose light (soft shadow
# under the bed, the lamp's pool on the desk) is what makes the room real.
# The small things (books, radio, chess set, plant, boots, mask) are lit
# live in the game, like the people: they keep their own materials and get
# no light map (decimated scans unwrap into thousands of islands whose
# margins would leave the walls a few texels each).
BIG = {'wall_rock', 'vintage_day_bed', 'wooden_bookshelf_worn', 'SchoolDesk_01', 'SchoolChair_01',
       'side_table_01', 'modular_airduct_circular_01', 'throw_pillows_01'}
meshes = [o for o in scene.objects if o.type == 'MESH' and o.name not in ('glass',)]
bpy.ops.object.select_all(action='DESELECT')
for ob in meshes:
    ob.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.make_single_user(object=True, obdata=True)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
baked = [o for o in meshes if len(o.data.polygons) <= 200 or o.name.split('.')[0] in BIG]
print('baked:', len(baked), 'live:', sorted(o.name for o in meshes if o not in baked))
bpy.ops.object.select_all(action='DESELECT')
for ob in baked:
    ob.select_set(True)
    me = ob.data
    if 'lm' not in me.uv_layers:
        me.uv_layers.new(name='lm')
    me.uv_layers['lm'].active = True
bpy.context.view_layer.objects.active = baked[0]
# The boxes are unwrapped; the big scans keep their own layouts, and the
# displaced rock wall its flat projection (unwrapped, it would shatter).
for ob in baked:
    me = ob.data
    sel = len(me.polygons) <= 200
    me.polygons.foreach_set('select', [sel] * len(me.polygons))
    me.vertices.foreach_set('select', [sel] * len(me.vertices))
    me.edges.foreach_set('select', [sel] * len(me.edges))
    if not sel:
        src, dst = me.uv_layers[0].data, me.uv_layers['lm'].data
        for i in range(len(dst)):
            dst[i].uv = src[i].uv
# The boxes are unwrapped one at a time (each its own 0..1 layout).
for ob in baked:
    if len(ob.data.polygons) > 200:
        continue
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.02, area_weight=1.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')


def pack_objects(obs, margin=0.003):
    """Each object's light-map layout is one rectangle, sized so a square
    metre gets the same texels everywhere, shelf-packed into the map and
    scaled to fill it. (Blender's own island packer runs as a job, and in
    the background it never runs.)"""
    rects = []
    for ob in obs:
        me = ob.data
        d = me.uv_layers['lm'].data
        n = len(d)
        uv = [0.0] * (2 * n)
        d.foreach_get('uv', uv)
        us, vs = uv[0::2], uv[1::2]
        u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
        auv = 0.0
        for p in me.polygons:
            idx = list(p.loop_indices)
            for k in range(1, len(idx) - 1):
                i0, i1, i2 = idx[0], idx[k], idx[k + 1]
                auv += abs((us[i1] - us[i0]) * (vs[i2] - vs[i0]) - (us[i2] - us[i0]) * (vs[i1] - vs[i0])) / 2
        a3 = sum(p.area for p in me.polygons)
        k = math.sqrt(a3 / max(auv, 1e-9))
        rects.append([ob, u0, v0, (u1 - u0) * k, (v1 - v0) * k, uv])
    rects.sort(key=lambda r: -r[4])

    def place(scale):
        x = y = row = 0.0
        spots = []
        for r in rects:
            w, h = r[3] * scale + margin, r[4] * scale + margin
            if x + w > 1.0:
                x, y, row = 0.0, y + row, 0.0
            if w > 1.0 or y + h > 1.0:
                return None
            spots.append((x, y))
            x += w
            row = max(row, h)
        return spots

    lo, hi = 0.0, 10.0
    while place(hi) is not None:
        hi *= 2
    for _ in range(40):
        mid = (lo + hi) / 2
        if place(mid) is None:
            hi = mid
        else:
            lo = mid
    spots = place(lo)
    for (ob, u0, v0, w, h, uv), (x, y) in zip(rects, spots):
        sc = w / max(1e-9, (max(uv[0::2]) - u0)) * lo if w > 0 else 0.0
        out = [0.0] * len(uv)
        for i in range(0, len(uv), 2):
            out[i] = x + margin / 2 + (uv[i] - u0) * sc
            out[i + 1] = y + margin / 2 + (uv[i + 1] - v0) * sc
        ob.data.uv_layers['lm'].data.foreach_set('uv', out)
    print('light map packed at', round(lo, 4))


pack_objects(baked)
if '--uvreport' in args:
    rows = []
    for ob in baked:
        me = ob.data
        uvl = me.uv_layers['lm'].data
        a3 = sum(p.area for p in me.polygons)
        au = 0.0
        for p in me.polygons:
            pts = [uvl[i].uv for i in p.loop_indices]
            for k in range(1, len(pts) - 1):
                (x0, y0), (x1, y1), (x2, y2) = pts[0], pts[k], pts[k + 1]
                au += abs((x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)) / 2
        import bpy_extras.mesh_utils as mu
        me.uv_layers.active = me.uv_layers['lm']
        isl = len(mu.mesh_linked_uv_islands(me))
        rows.append((au, a3, f'{ob.name} islands {isl} faces {len(me.polygons)}'))
    print('UV total', sum(r[0] for r in rows))
    for ob in baked:
        d = ob.data.uv_layers['lm'].data
        us = [l.uv[0] for l in d]; vs = [l.uv[1] for l in d]
        print('UVB', ob.name, round(min(us), 3), round(max(us), 3), round(min(vs), 3), round(max(vs), 3))
    for au, a3, n in sorted(rows, reverse=True)[:8] + sorted(rows, key=lambda r: -int(r[2].split('islands ')[1].split()[0]))[:6]:
        print(f'UV {au:.4f}  area {a3:8.2f} m2  {n}')
    raise SystemExit(0)
for ob in baked:
    ob.data.uv_layers[0].active = True
    ob.data.uv_layers[0].active_render = True

lm = bpy.data.images.new('wren_room_lightmap', LM_SIZE, LM_SIZE, float_buffer=True)
for ob in baked:
    for slot in ob.material_slots:
        m = slot.material
        if m is None:
            continue
        m.use_nodes = True
        nt = m.node_tree
        n = nt.nodes.get('LM') or nt.nodes.new('ShaderNodeTexImage')
        n.name = 'LM'
        n.image = lm
        uvn = nt.nodes.get('LMUV') or nt.nodes.new('ShaderNodeUVMap')
        uvn.name = 'LMUV'
        uvn.uv_map = 'lm'
        nt.links.new(uvn.outputs['UV'], n.inputs['Vector'])
        nt.nodes.active = n

scene.render.engine = 'CYCLES'
scene.cycles.use_auto_tile = True
scene.cycles.tile_size = 512
prefs = bpy.context.preferences.addons['cycles'].preferences
try:
    prefs.compute_device_type = 'METAL'
    prefs.get_devices()
    for dv in prefs.devices:
        dv.use = True
    scene.cycles.device = 'GPU'
except Exception as e:
    print('cpu bake', e)
scene.cycles.samples = 128 if QUICK else 512
scene.cycles.max_bounces = 6
scene.cycles.diffuse_bounces = 4
scene.render.bake.margin = 6
scene.render.bake.use_pass_direct = True
scene.render.bake.use_pass_indirect = True
scene.render.bake.use_pass_color = False
bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'}, margin=6, use_clear=True)

# Denoise (Open Image Denoise, through the compositor) when it is there.
try:
    import numpy as np
    px = np.empty(len(lm.pixels), dtype=np.float32)
    lm.pixels.foreach_get(px)
    a = px.reshape(LM_SIZE, LM_SIZE, 4).copy()
    # Fireflies: a texel far brighter than the median round it is a stray
    # path, not light; it takes the median's brightness.
    lum = a[..., :3].mean(axis=2)
    k = np.pad(lum, 1, mode='edge')
    med = np.median(np.stack([k[i:i + LM_SIZE, j:j + LM_SIZE] for i in range(3) for j in range(3)]), axis=0)
    hot = (lum > med * 2.5 + 0.02) & (med > 0.0)
    scale = np.where(hot, med / np.maximum(lum, 1e-6), 1.0)
    a[..., :3] *= scale[..., None]
    print('fireflies', int(hot.sum()))
    # Then a light 3x3 blur on what noise is left.
    k = np.pad(a[..., :3], ((1, 1), (1, 1), (0, 0)), mode='edge')
    a[..., :3] = a[..., :3] * 0.4 + 0.6 * sum(k[i:i + LM_SIZE, j:j + LM_SIZE] for i in range(3) for j in range(3)) / 9.0
    enc = np.clip(a[..., :3] / LM_MAX, 0.0, 1.0) ** (1.0 / LM_GAMMA)
    a[..., :3] = enc
    a[..., 3] = 1.0
    out = bpy.data.images.new('lm_png', LM_SIZE, LM_SIZE)
    out.pixels.foreach_set(a.ravel())
    print('lightmap range', float(np.percentile(px[0::4], 50)), float(np.max(px[0::4])))
except ImportError:
    out = lm
out.filepath_raw = os.path.join(OUT, 'wren_room_lightmap.png')
out.file_format = 'PNG'
out.save()

# The light-map image nodes must not go into the GLB.
for m in bpy.data.materials:
    if m.node_tree:
        for nm in ('LM', 'LMUV'):
            n = m.node_tree.nodes.get(nm)
            if n:
                m.node_tree.nodes.remove(n)
for l in [o for o in scene.objects if o.type == 'LIGHT']:
    bpy.data.objects.remove(l)
# Textures at 1K in the file (the game's import sizes them again).
for img in bpy.data.images:
    if img.size[0] > 1024 and img.name not in ('wren_room_lightmap', 'lm_png'):
        k = 1024 / max(img.size)
        img.scale(int(img.size[0] * k), int(img.size[1] * k))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'wren_room.glb'), export_format='GLB', export_yup=True,
                          export_apply=True, export_texcoords=True, export_lights=False, export_cameras=False,
                          export_image_format='JPEG', export_jpeg_quality=88, use_selection=False)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == 'MESH')
print('wren_room:', len(baked), 'baked objects,', tris, 'triangles')
# The textures out beside the GLB, not inside it (stored once, not twice).
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_unembed import unembed
unembed(os.path.join(OUT, 'wren_room.glb'))
