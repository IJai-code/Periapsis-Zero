"""The Ladder's lift car (the Slope): the Founders' car on the tether down
toward the Nadir, a century old. Steel panels to the waist, a band of
thick windows all round, a skylight in the roof (the only sky left down
here is overhead), a glass port in the floor looking straight down into
the dark, the tether running past the starboard windows. Photo-scanned CC0
surfaces (ambientCG, Poly Haven) and props (Poly Haven), lit by path
tracing (the strip lights, and what sky there is, from above) and baked
into one light map, like Wren's room (art/godot/wren_room.py).

    blender -b --factory-startup --python art/godot/lift_car.py -- <out dir> [--quick]

Writes <out>/lift_car.glb (its textures beside it, in lift_car_tex/) and
<out>/lift_car_lightmap.png. Axes are Blender's: z up, the door wall at
y = -D (it faces the platform at each stop), the tether outside +x. In the
game (glTF, y up) Blender -y is +z.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import bake_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)

D = 1.4                 # half the inside width and depth
H = 2.5                 # inside height
T = 0.08                # wall thickness (steel)
SILL, HEAD = 1.0, 2.1   # the window band
DOOR = 0.5              # half the door's width
PORT = 0.36             # half the floor port's size
SKY = 0.5               # half the skylight's size

scene = K.setup()

MAT = {
    'floor': K.acg_material('floor_plate', 'DiamondPlate008C'),
    'panel': K.acg_material('wall_panel', 'MetalPlates013'),
    'ceiling': K.acg_material('ceiling_steel', 'CorrugatedSteel005', tint=(0.8, 0.8, 0.8)),
    'frame': K.acg_material('frame_steel', 'Metal027', tint=(1.6, 1.6, 1.6), metal_k=0.6),
    'door': K.scan_material('door_shutter', 'painted_metal_shutter', tint=(0.55, 0.56, 0.52)),
    'seat': K.acg_material('seat_fabric', 'Fabric030'),
    'tube': K.flat_material('tube', (0.95, 0.97, 1.0), 0.3, emit=(0.9, 0.95, 1.0), strength=12.0),
    'glass': K.flat_material('glass', (0.9, 0.95, 1.0), 0.02),
    'tether': K.acg_material('tether', 'Metal027'),
}

shell = []
glass = []
no_bake = set()

# The floor: diamond plate round the port.
shell.append(K.box('floor_a', (-D, -D, -0.06), (D, -PORT, 0.0), MAT['floor'], 1.2, ['+z']))
shell.append(K.box('floor_b', (-D, PORT, -0.06), (D, D, 0.0), MAT['floor'], 1.2, ['+z']))
shell.append(K.box('floor_c', (-D, -PORT, -0.06), (-PORT, PORT, 0.0), MAT['floor'], 1.2, ['+z']))
shell.append(K.box('floor_d', (PORT, -PORT, -0.06), (D, PORT, 0.0), MAT['floor'], 1.2, ['+z']))
# The port's rim (a raised steel collar) and its glass, a step below.
F = 0.06
for nm, lo, hi in (('port_n', (-PORT - F, PORT, 0.0), (PORT + F, PORT + F, 0.05)),
                   ('port_s', (-PORT - F, -PORT - F, 0.0), (PORT + F, -PORT, 0.05)),
                   ('port_w', (-PORT - F, -PORT, 0.0), (-PORT, PORT, 0.05)),
                   ('port_e', (PORT, -PORT, 0.0), (PORT + F, PORT, 0.05)),
                   ('port_well_n', (-PORT, PORT - 0.01, -0.3), (PORT, PORT, 0.0)),
                   ('port_well_s', (-PORT, -PORT, -0.3), (PORT, -PORT + 0.01, 0.0)),
                   ('port_well_w', (-PORT, -PORT, -0.3), (-PORT + 0.01, PORT, 0.0)),
                   ('port_well_e', (PORT - 0.01, -PORT, -0.3), (PORT, PORT, 0.0))):
    shell.append(K.box(nm, lo, hi, MAT['frame'], 0.6))
g = K.box('glass_port', (-PORT, -PORT, -0.12), (PORT, PORT, -0.11), MAT['glass'], 1.0, ['+z'])
glass.append(g)

# The ceiling round the skylight, and the skylight's well up through the roof.
shell.append(K.box('ceiling_a', (-D, -D, H), (D, -SKY, H + 0.05), MAT['ceiling'], 1.4, ['-z']))
shell.append(K.box('ceiling_b', (-D, SKY, H), (D, D, H + 0.05), MAT['ceiling'], 1.4, ['-z']))
shell.append(K.box('ceiling_c', (-D, -SKY, H), (-SKY, SKY, H + 0.05), MAT['ceiling'], 1.4, ['-z']))
shell.append(K.box('ceiling_d', (SKY, -SKY, H), (D, SKY, H + 0.05), MAT['ceiling'], 1.4, ['-z']))
for nm, lo, hi, side in (('sky_well_n', (-SKY, SKY, H), (SKY, SKY + 0.02, H + 0.35), '-y'),
                         ('sky_well_s', (-SKY, -SKY - 0.02, H), (SKY, -SKY, H + 0.35), '+y'),
                         ('sky_well_w', (-SKY - 0.02, -SKY, H), (-SKY, SKY, H + 0.35), '+x'),
                         ('sky_well_e', (SKY, -SKY, H), (SKY + 0.02, SKY, H + 0.35), '-x')):
    shell.append(K.box(nm, lo, hi, MAT['frame'], 0.6, [side]))
glass.append(K.box('glass_sky', (-SKY, -SKY, H + 0.3), (SKY, SKY, H + 0.31), MAT['glass'], 1.0, ['-z']))


def wall(axis, sign, door=False):
    """One wall: steel to the sill, the window band (frames and glass),
    steel above. The door wall is steel full height with the doorway."""
    at = sign * D
    out = sign * (D + T)
    lo_t, hi_t = (min(at, out), max(at, out))
    face = ('-' if sign > 0 else '+') + axis
    def slab(nm, a0, a1, z0, z1, mat, tile=0.9):
        if axis == 'x':
            return K.box(nm, (lo_t, a0, z0), (hi_t, a1, z1), mat, tile, [face])
        return K.box(nm, (a0, lo_t, z0), (a1, hi_t, z1), mat, tile, [face])
    tag = f'{"p" if sign > 0 else "n"}{axis}'
    if door:
        shell.append(slab(f'wall_{tag}_l', -D, -DOOR, 0, H, MAT['panel']))
        shell.append(slab(f'wall_{tag}_r', DOOR, D, 0, H, MAT['panel']))
        shell.append(slab(f'wall_{tag}_top', -DOOR, DOOR, 2.05, H, MAT['panel']))
        return
    shell.append(slab(f'wall_{tag}_low', -D, D, 0, SILL, MAT['panel']))
    shell.append(slab(f'wall_{tag}_high', -D, D, HEAD, H, MAT['panel']))
    # Frames: the sill, the head, three mullions; glass between, set back.
    fw = 0.07
    shell.append(slab(f'frame_{tag}_sill', -D, D, SILL, SILL + fw, MAT['frame'], 0.6))
    shell.append(slab(f'frame_{tag}_head', -D, D, HEAD - fw, HEAD, MAT['frame'], 0.6))
    for i, a in enumerate((-D, -D / 3, D / 3, D - fw)):
        a0 = a if i in (0, 3) else a - fw / 2
        shell.append(slab(f'frame_{tag}_m{i}', a0, a0 + fw, SILL, HEAD, MAT['frame'], 0.6))
    mid = (at + out) / 2
    if axis == 'x':
        glass.append(K.box(f'glass_{tag}', (mid - 0.005, -D, SILL), (mid + 0.005, D, HEAD), MAT['glass'], 1.0, [face]))
    else:
        glass.append(K.box(f'glass_{tag}', (-D, mid - 0.005, SILL), (D, mid + 0.005, HEAD), MAT['glass'], 1.0, [face]))


wall('y', -1, door=True)
wall('y', 1)
wall('x', -1)
wall('x', 1)

# The door: one steel panel in the doorway (the game slides it aside).
door = K.box('door', (-DOOR, -D - T, 0.0), (DOOR, -D - T + 0.04, 2.05), MAT['door'], 1.0, ['+y'])
shell.append(door)

# The bench along the back (+y) wall, under the window.
shell.append(K.box('bench_base', (-1.1, D - 0.5, 0.0), (1.1, D, 0.42), MAT['frame'], 0.8, ['+z', '-y', '-x', '+x']))
shell.append(K.box('bench_cushion', (-1.05, D - 0.47, 0.42), (1.05, D - 0.02, 0.5), MAT['seat'], 0.6, ['+z', '-y', '-x', '+x']))
shell.append(K.box('bench_back', (-1.05, D - 0.1, 0.5), (1.05, D - 0.02, 0.95), MAT['seat'], 0.6, ['-y', '+z']))

# The console on the port (-x) wall: a steel shelf at waist height.
console = K.box('console', (-D, -0.8, 0.0), (-D + 0.45, 0.4, 0.92), MAT['frame'], 0.8, ['+z', '+x', '-y', '+y'])
shell.append(console)

# Grab poles in the corners.
for i, (x, y) in enumerate(((-D + 0.12, -D + 0.12), (D - 0.12, -D + 0.12), (-D + 0.12, D - 0.12), (D - 0.12, D - 0.12))):
    shell.append(K.cylinder(f'pole_{i}', (x, y), 0.022, 0.0, H, MAT['frame'], 12, 0.5))

# The tether outside the starboard windows: a cable as thick as a man,
# up out of sight and down out of sight. (Not baked: lit in the game.)
tether = K.cylinder('tether', (D + 0.9, 0.0), 0.32, -60.0, 60.0, MAT['tether'], 32, 1.2)
no_bake.add('tether')

# --- Props (Poly Haven, CC0) --------------------------------------------------
props = []
props.append(K.prop('vintage_radio_transceiver', (-D + 0.22, -0.45), 90.0, 15000, on=console, name='radio'))
props.append(K.prop('power_box_01', (-D + 0.03, 0.15, 1.12), 90.0, 4000, name='lever_box'))
props.append(K.prop('metal_toolbox', (-0.95, -1.05), 20.0, 6000))
props.append(K.prop('small_lpg_tank', (0.95, -1.1), 0.0, 6000, name='oxygen'))
props.append(K.prop('old_military_crate', (0.55, D - 0.3), 0.0, 6000, scale=0.7))
props.append(K.prop('vintage_suitcase', (-0.55, D - 0.25), 4.0, 6000, on=bpy.data.objects['bench_cushion'], name='bag'))
props.append(K.prop('metal_jerrycan', (1.1, 0.85), -30.0, 5000))
lights = []
for i, y in enumerate((-0.95, 0.95)):
    f = K.prop('mounted_fluorescent_lights', (0.0, y, H - 0.12), 0.0, 6000, name=f'strip_{i}')
    props.append(f)
    # The tube itself, glowing (drawn by the game as emissive, not baked).
    t = K.cylinder(f'tube_{i}', (0.0, y), 0.016, 0, 1, MAT['tube'], 10)
    t.rotation_euler = (0, math.radians(90), 0)
    t.scale = (1.15, 1.0, 1.0)
    t.location = (-0.57, y, H - 0.16)
    no_bake.add(t.name)
    lights.append((0.0, y, H - 0.18))

# --- Light --------------------------------------------------------------------

# Outside: black, except the sky overhead (the escape cone at the second
# stop, about 74 degrees out from straight up), cool: blueshifted starlight.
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
mul = wt.nodes.new('ShaderNodeMixRGB')
mul.blend_type = 'MULTIPLY'
mul.inputs[1].default_value = (0.62, 0.76, 1.0, 1)
wt.links.new(mr.outputs['Result'], mul.inputs[0])
mul.inputs[2].default_value = (0, 0, 0, 1)
mix = wt.nodes.new('ShaderNodeMixRGB')
mix.inputs[1].default_value = (0, 0, 0, 1)
mix.inputs[2].default_value = (0.62, 0.76, 1.0, 1)
wt.links.new(mr.outputs['Result'], mix.inputs[0])
wt.links.new(mix.outputs[0], wt.nodes['Background'].inputs['Color'])
wt.nodes['Background'].inputs['Strength'].default_value = 1.5
scene.world = world

# The strip lights: cool white tubes, a long thin area each.
for i, at in enumerate(lights):
    K.lamp(f'strip_light_{i}', 'AREA', at, 55.0, (0.86, 0.92, 1.0), size=1.15, aim=(0, 0, -1), shape='RECTANGLE', size_y=0.08)
# The console's own panel glow, faint and warm.
K.lamp('console_glow', 'POINT', (-D + 0.3, -0.2, 1.15), 1.5, (1.0, 0.7, 0.4), size=0.05)

# --- Bake ---------------------------------------------------------------------
skip = {o.name for o in glass} | no_bake
meshes = K.prepare_meshes(skip)
baked = [o for o in meshes if len(o.data.polygons) <= 200 and o.name not in skip]
print('baked:', len(baked), 'live:', sorted(o.name for o in meshes if o not in baked))
for o in glass:
    o.hide_render = True
K.light_map(baked, 'lift_car_lightmap', 1024, 96 if QUICK else 384, os.path.join(OUT, 'lift_car_lightmap.png'))
for o in glass:
    o.hide_render = False
K.export(os.path.join(OUT, 'lift_car.glb'), keep_images=('lift_car_lightmap', 'lift_car_lightmap_png'))
