"""The Ladder's deck: the platform outside the lift car's door at each stop
(the Slope). Diamond-plate steel hung off the tether by a boom, rails
round it, a flood lamp on a post; and, not baked, the things the Founders
left at each stop, named s1_, s2_, s3_ so the game shows one stop's at a
time:

- s1, a work deck: a generator, a searchlight aimed down, tools, crates.
- s2, a camp: crates for a table, a stove, a rocking chair facing the
  rail, a lamp still burning.
- s3, the last: a stool at the rail and binoculars on it, letters.

    blender -b --factory-startup --python art/godot/ladder_deck.py -- <out dir> [--quick]

Same axes as art/godot/lift_car.py (the car's door wall at y = -1.4; the
deck beyond it, to y = -4.9; the tether at x = +4.0).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)

X0, X1 = -2.0, 2.0
Y0, Y1 = -4.9, -1.5
TETHER_X = 4.0
RAIL_H = 1.05

scene = K.setup()
MAT = {
    'deck': K.acg_material('deck_plate', 'DiamondPlate008C', tint=(0.8, 0.8, 0.78)),
    'steel': K.acg_material('deck_steel', 'Metal027', tint=(1.5, 1.5, 1.5), metal_k=0.6),
    'rust': K.acg_material('deck_rust', 'MetalPlates013'),
    'lamp': K.flat_material('lamp_glass', (1.0, 0.9, 0.7), 0.3, emit=(1.0, 0.82, 0.55), strength=40.0),
}

# The deck: plate on top, steel edges, a beam out to the tether under it.
K.box('deck', (X0, Y0, -0.08), (X1, Y1, 0.0), MAT['deck'], 1.2, ['+z'])
K.box('deck_edge_s', (X0, Y0, -0.3), (X1, Y0 + 0.08, 0.0), MAT['rust'], 0.9, ['-y', '+z', '-z'])
K.box('deck_edge_w', (X0, Y0, -0.3), (X0 + 0.08, Y1, 0.0), MAT['rust'], 0.9, ['-x', '+z', '-z'])
K.box('deck_edge_e', (X1 - 0.08, Y0, -0.3), (X1, Y1, 0.0), MAT['rust'], 0.9, ['+x', '+z', '-z'])
K.box('deck_under', (X0, Y0, -0.3), (X1, Y1, -0.22), MAT['rust'], 1.2, ['-z'])
K.box('boom', (X1, -3.5, -0.3), (TETHER_X - 0.3, -2.9, -0.05), MAT['rust'], 0.9, ['+z', '-z', '-y', '+y'])
K.box('boom_clamp', (TETHER_X - 0.45, -3.6, -0.6), (TETHER_X + 0.45, -2.8, 0.25), MAT['steel'], 0.6)

# Rails: posts and two bars, on the three open sides.
def bar(name, a, b, z, t=0.035):
    lo = (min(a[0], b[0]) - t, min(a[1], b[1]) - t, z - t)
    hi = (max(a[0], b[0]) + t, max(a[1], b[1]) + t, z + t)
    K.box(name, lo, hi, MAT['steel'], 0.5)


corners = [(X0 + 0.05, Y1 - 0.05), (X0 + 0.05, Y0 + 0.05), (X1 - 0.05, Y0 + 0.05), (X1 - 0.05, Y1 - 0.05)]
for i, (a, b) in enumerate(zip(corners, corners[1:])):
    for k, z in enumerate((RAIL_H, RAIL_H * 0.5)):
        bar(f'rail_{i}_{k}', a, b, z)
    n = max(2, int(math.dist(a, b) / 1.0) + 1)
    for j in range(n):
        t = j / (n - 1)
        x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        K.cylinder(f'post_{i}_{j}', (x, y), 0.025, 0.0, RAIL_H, MAT['steel'], 10, 0.5)
# The flood lamp's post on the west corner, its head over the deck.
K.cylinder('lamp_post', (X0 + 0.25, Y0 + 0.25), 0.05, 0.0, 3.2, MAT['steel'], 12, 0.6)
K.box('lamp_arm', (X0 + 0.2, Y0 + 0.2, 3.1), (X0 + 1.2, Y0 + 0.3, 3.2), MAT['steel'], 0.6)
K.box('lamp_head', (X0 + 0.95, Y0 + 0.1, 2.95), (X0 + 1.35, Y0 + 0.4, 3.12), MAT['rust'], 0.4, ['-x', '+x', '-y', '+y', '+z'])
lamp_face = K.box('tube_flood', (X0 + 0.98, Y0 + 0.13, 2.94), (X0 + 1.32, Y0 + 0.37, 2.95), MAT['lamp'], 0.4, ['-z'])

# --- What the Founders left (live, not baked) -------------------------------
left = []
# Stop one: a work deck.
left.append(K.prop('portable_generator', (-1.2, -3.9), 25.0, 8000, name='s1_generator'))
left.append(K.prop('portable_searchlight', (1.45, -4.35), -150.0, 8000, name='s1_searchlight'))
left.append(K.prop('metal_toolbox', (0.2, -4.4), -10.0, 6000, name='s1_toolbox'))
left.append(K.prop('old_military_crate', (-1.4, -2.3), 80.0, 6000, scale=0.8, name='s1_crate'))
left.append(K.prop('cement_bag', (0.9, -2.2), 30.0, 4000, name='s1_bag'))
# Stop two: a camp.
c1 = K.prop('wooden_military_crate', (-0.3, -3.5), 5.0, 6000, name='s2_table')
left.append(c1)
left.append(K.prop('barrel_stove', (-1.4, -4.2), 0.0, 8000, name='s2_stove'))
left.append(K.prop('Rockingchair_01', (0.9, -4.05), 160.0, 10000, name='s2_chair'))
left.append(K.prop('vintage_suitcase', (-1.5, -2.2), 60.0, 6000, name='s2_case'))
left.append(K.prop('propane_tank', (1.6, -2.1), 0.0, 6000, name='s2_tank'))
left.append(K.prop('plastic_thermos', (-0.4, -3.5), 0.0, 3000, on=c1, name='s2_thermos')
            if os.path.isdir(os.path.join(K.PH, 'plastic_thermos')) else
            K.prop('metal_jerrycan', (-1.0, -2.8), 0.0, 4000, name='s2_can'))
left.append(K.prop('industrial_wall_lamp', (0.0, -3.45), 0.0, 4000, on=c1, name='s2_lamp'))
# Stop three: the last. A stool at the south rail, binoculars on it,
# letters held down under a stone.
st = K.prop('metal_stool_02', (0.3, -4.45), 10.0, 6000, name='s3_stool')
left.append(st)
left.append(K.prop('vintage_binocular', (0.3, -4.45), 70.0, 9000, on=st, name='s3_binoculars'))
left.append(K.prop('postcard_set_01', (-0.6, -4.2), 20.0, 4000, name='s3_letters'))

# --- Light --------------------------------------------------------------------
world = bpy.data.worlds.new('cone')
world.use_nodes = True
wt = world.node_tree
tc = wt.nodes.new('ShaderNodeTexCoord')
sep = wt.nodes.new('ShaderNodeSeparateXYZ')
wt.links.new(tc.outputs['Generated'], sep.inputs['Vector'])
mr = wt.nodes.new('ShaderNodeMapRange')
mr.inputs['From Min'].default_value = 0.3
mr.inputs['From Max'].default_value = 0.6
wt.links.new(sep.outputs['Z'], mr.inputs['Value'])
mix = wt.nodes.new('ShaderNodeMixRGB')
mix.inputs[1].default_value = (0, 0, 0, 1)
mix.inputs[2].default_value = (0.62, 0.76, 1.0, 1)
wt.links.new(mr.outputs['Result'], mix.inputs[0])
wt.links.new(mix.outputs[0], wt.nodes['Background'].inputs['Color'])
wt.nodes['Background'].inputs['Strength'].default_value = 1.5
scene.world = world
K.lamp('flood', 'SPOT', (X0 + 1.15, Y0 + 0.25, 2.9), 900.0, (1.0, 0.82, 0.58), size=0.15, aim=(0.25, 0.5, -1.0))
bpy.data.lights['flood'].spot_size = math.radians(120)
bpy.data.lights['flood'].spot_blend = 0.8

# --- Bake ---------------------------------------------------------------------
skip = {o.name for o in left} | {'tube_flood'}
for o in left:
    o.hide_render = True
meshes = K.prepare_meshes(skip)
baked = [o for o in meshes if len(o.data.polygons) <= 200 and o.name not in skip]
print('baked:', len(baked))
K.light_map(baked, 'ladder_deck_lightmap', 1024, 96 if QUICK else 384, os.path.join(OUT, 'ladder_deck_lightmap.png'))
for o in left:
    o.hide_render = False
K.export(os.path.join(OUT, 'ladder_deck.glb'), keep_images=('ladder_deck_lightmap', 'ladder_deck_lightmap_png'))
