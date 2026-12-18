"""The Last House: the pilot's family's quarters on Cradle's Shelf, cut into
the rock beside Wren's room, on the night the district's dome fails
(docs/periapsis-zero.md, "The Last House"). Three spaces:

- the common room: kitchen along the east wall, the table (the pilot's
  watch on it, beside the grandfather's books), the day bed, the big
  pressure-glass window at y = 0 looking out at the giant (frost grows on
  it in the game);
- the hall north of it: the front pressure door at its far end (sealed in
  the game), Wren's door in its west wall (shut: she stays with her
  grandfather), a ladder up to the roof hatch and the Kestrel's pad;
- the cellar, down a steep stair east of the hall: the Founders' core on
  its cradle for one night, crates, the water main by the stairs.

Built from scanned CC0 surfaces and props (Poly Haven, ambientCG), lit by
path tracing (warm ceiling panels, the giant's amber through the glass,
the cellar's tube light, the core's cold glow) baked into one light map
on UV2, decoded by game/shaders/home/baked.gdshader as Wren's room is.
Not baked, for the game to move: doors (door_*), the glass, the core,
the wall clocks' faces (clock_*), the hatch.

    blender -b --factory-startup --python art/godot/last_house.py -- <out dir> [--quick]

Axes are Blender's; Blender -Y is the game's forward (the window wall).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)
scene = K.setup()

T, H = 0.2, 2.55                # wall thickness, room height
CZ = -2.7                       # the cellar's floor
M = {
    'plaster': K.scan_material('lh_plaster', 'worn_plaster_wall', tint=(0.86, 0.88, 0.9)),
    'lino': K.scan_material('lh_lino', 'old_linoleum_flooring_01', tint=(0.72, 0.78, 0.86)),
    'concrete': K.scan_material('lh_concrete', 'concrete_wall_003', tint=(0.85, 0.84, 0.82)),
    'ceiling': K.acg_material('lh_ceiling', 'PaintedPlaster017', tint=(0.86, 0.86, 0.85)),
    'rock': K.scan_material('lh_rock', 'rock_wall_10', tint=(0.8, 0.78, 0.76)),
    'planks': K.acg_material('lh_planks', 'Planks037A', tint=(0.8, 0.72, 0.62)),
    'steel': K.acg_material('lh_steel', 'Metal027', tint=(0.6, 0.6, 0.6), metal_k=0.8),
    'grate': K.acg_material('lh_grate', 'DiamondPlate008C', tint=(0.55, 0.55, 0.55)),
    'shutter': K.scan_material('lh_door', 'painted_metal_shutter', tint=(0.85, 0.85, 0.85)),
    'counter': K.acg_material('lh_counter', 'Wood067', tint=(0.75, 0.66, 0.56)),
    'panel': K.flat_material('lh_panel', (0.9, 0.88, 0.82), 0.4, emit=(1.0, 0.86, 0.68), strength=4.0),
    'clock': K.flat_material('lh_clockface', (0.02, 0.025, 0.03), 0.3),
    'glass': K.flat_material('glass', (0.6, 0.66, 0.7), 0.05),
    'core': K.flat_material('lh_core', (0.2, 0.5, 0.6), 0.2, emit=(0.35, 0.85, 1.0), strength=6.0),
}


# The props' triangle budgets, scaled together: the house is in the first
# download (under 50 MB with the engine), so they are kept lean.
_prop = K.prop


def lean_prop(mid, at, rot, tris, **kw):
    return _prop(mid, at, rot, int(tris * 0.6), **kw)


K.prop = lean_prop


def wall(name, lo, hi, mat, holes=(), axis='x', tile=1.6):
    """A wall slab from lo to hi with rectangular holes, each (a0, a1, z0,
    z1) along `axis` (x or y): cut into pieces round them."""
    a_lo, a_hi = (lo[0], hi[0]) if axis == 'x' else (lo[1], hi[1])
    z_lo, z_hi = lo[2], hi[2]
    cuts = sorted(holes)
    pieces = []
    a = a_lo
    for (h0, h1, hz0, hz1) in cuts:
        if h0 > a:
            pieces.append((a, h0, z_lo, z_hi))
        if hz0 > z_lo:
            pieces.append((h0, h1, z_lo, hz0))
        if hz1 < z_hi:
            pieces.append((h0, h1, hz1, z_hi))
        a = h1
    if a < a_hi:
        pieces.append((a, a_hi, z_lo, z_hi))
    out = []
    for k, (p0, p1, z0, z1) in enumerate(pieces):
        if axis == 'x':
            out.append(K.box(f'{name}{k}', (p0, lo[1], z0), (p1, hi[1], z1), mat, tile))
        else:
            out.append(K.box(f'{name}{k}', (lo[0], p0, z0), (hi[0], p1, z1), mat, tile))
    return out


# --- The common room: x -3..3, y 0..5. -------------------------------------------
K.box('cr_floor', (-3.0, 0.0, -0.25), (3.0, 5.0, 0.0), M['lino'], 1.2)
K.box('cr_ceiling', (-3.0, 0.0, H), (3.0, 5.0, H + 0.2), M['ceiling'], 2.0)
WIN = (-2.0, 2.0, 0.55, 2.15)
wall('cr_south', (-3.0 - T, -T - 0.25, 0.0), (3.0 + T, 0.0, H), M['concrete'], [WIN])
wall('cr_north', (-3.0 - T, 5.0, 0.0), (3.0 + T, 5.0 + T, H), M['plaster'], [(-0.5, 0.5, 0.0, 2.1)])
wall('cr_west', (-3.0 - T, 0.0, 0.0), (-3.0, 5.0, H), M['plaster'], axis='y')
wall('cr_east', (3.0, 0.0, 0.0), (3.0 + T, 5.0, H), M['plaster'], axis='y')
# The window's deep reveal (pressure glass sits in a thick frame).
for nm, lo, hi in (('win_sill', (-2.0, -0.45, 0.45), (2.0, 0.08, 0.55)), ('win_head', (-2.0, -0.45, 2.15), (2.0, 0.0, 2.25)),
                   ('win_l', (-2.1, -0.45, 0.45), (-2.0, 0.0, 2.25)), ('win_r', (2.0, -0.45, 0.45), (2.1, 0.0, 2.25))):
    K.box(nm, lo, hi, M['steel'], 1.0)
K.box('glass', (-2.0, -0.2, 0.55), (2.0, -0.17, 2.15), M['glass'], 1.0)
for x in (-1.4, 1.4):
    K.box(f'cr_lightpanel{x}', (x - 0.6, 1.9, H - 0.04), (x + 0.6, 2.5, H), M['panel'], 1.0)
# The kitchen along the east wall: a counter, its top, a shelf over it.
K.box('kitchen_base', (2.35, 0.6, 0.0), (3.0, 3.6, 0.88), M['counter'], 1.0)
K.box('kitchen_top', (2.3, 0.55, 0.88), (3.0, 3.65, 0.92), M['steel'], 1.0)
K.box('kitchen_shelf', (2.75, 0.7, 1.6), (3.0, 3.5, 1.64), M['counter'], 1.0)
table = K.prop('WoodenTable_01', (-0.6, 2.4), 90.0, 8000, name='table')
for k, (x, y, r) in enumerate(((-1.45, 2.4, 90.0), (0.25, 2.4, -90.0), (-0.6, 1.5, 0.0))):
    K.prop('SchoolChair_01', (x, y), r, 5000, name=f'chair{k}')
K.prop('book_encyclopedia_set_01', (-0.85, 2.5), 12.0, 6000, on=table, name='books')
K.prop('digital_wrist_watch', (-0.35, 2.3), 40.0, 3000, on=table, name='watch')
K.prop('plastic_thermos', (-0.1, 2.2), 0.0, 3000, on=table, name='thermos')
K.prop('vintage_day_bed', (-2.4, 3.7), 90.0, 12000, name='daybed')
K.prop('throw_pillows_01', (-2.45, 4.1), 90.0, 6000, scale=0.9, name='pillows')
K.prop('wooden_bookshelf_worn', (-2.75, 1.2), 90.0, 10000, name='bookshelf')
K.prop('vintage_radio_transceiver', (2.65, 2.9), -90.0, 8000, on=None, name='radio').location.z = 0.92
K.prop('potted_plant_02', (2.6, 0.85), 0.0, 6000, name='plant').location.z = 0.92
K.prop('seeding_tray_01', (-1.3, -0.25), 0.0, 4000, name='seedlings').location.z = 0.55
K.prop('standing_picture_frame_01', (2.85, 1.6), -90.0, 3000, name='photo').location.z = 1.64
K.prop('vintage_suitcase', (-1.8, 4.5), 20.0, 6000, name='suitcase')
K.box('clock_cr', (-0.35, 4.97, 2.0), (0.35, 5.0, 2.3), M['clock'], 1.0)

# --- The hall: x -0.7..0.7, y 5.2..11. ----------------------------------------------
Y0, Y1 = 5.0 + T, 11.0
K.box('hall_floor', (-0.7, Y0, -0.25), (0.7, Y1, 0.0), M['planks'], 1.2)
HATCH = (-0.65, 0.05, 9.6, 10.4)
K.box('hall_ceiling_a', (-0.7, Y0, H), (0.7, HATCH[2], H + 0.2), M['ceiling'], 2.0)
K.box('hall_ceiling_b', (-0.7, HATCH[3], H), (0.7, Y1, H + 0.2), M['ceiling'], 2.0)
K.box('hall_ceiling_c', (HATCH[1], HATCH[2], H), (0.7, HATCH[3], H + 0.2), M['ceiling'], 2.0)
wall('hall_west', (-0.7 - T, Y0, 0.0), (-0.7, Y1, H), M['plaster'], [(6.2, 7.1, 0.0, 2.05)], axis='y')
wall('hall_east', (0.7, Y0, 0.0), (0.7 + T, Y1, H), M['plaster'], [(7.0, 8.2, 0.0, 2.1)], axis='y')
wall('hall_north', (-0.7 - T, Y1, 0.0), (0.7 + T, Y1 + T, H), M['plaster'], [(-0.5, 0.5, 0.0, 2.1)])
for k, y in enumerate((5.8, 9.0)):
    K.prop('industrial_wall_lamp', (0.62, y), -90.0, 4000, name=f'hall_lamp{k}').location.z = 1.9
K.prop('rubber_boots', (0.45, 10.6), 200.0, 4000, name='boots')
K.prop('old_gas_mask', (-0.6, 10.75), 90.0, 4000, name='mask').location.z = 1.5
K.box('clock_hall', (0.68, 8.6, 1.8), (0.7, 9.2, 2.1), M['clock'], 1.0)
# The ladder to the hatch, on the west wall.
for sx in (-0.62, -0.18):
    K.box(f'ladder_rail{sx}', (sx - 0.025, 10.0, 0.0), (sx + 0.025, 10.06, H + 0.2), M['steel'], 1.0)
for k in range(8):
    z = 0.3 + k * 0.3
    K.box(f'ladder_rung{k}', (-0.62, 10.01, z - 0.015), (-0.18, 10.05, z + 0.015), M['steel'], 1.0)
K.box('hatch', (HATCH[0], HATCH[2], H + 0.17), (HATCH[1], HATCH[3], H + 0.22), M['shutter'], 1.0)
# The doors (not baked): hall to common room (open, in the wall), front, Wren's.
K.box('door_hall', (-0.5, 5.07, 0.0), (0.5, 5.13, 2.1), M['shutter'], 1.0)
K.box('door_front', (-0.5, 11.07, 0.0), (0.5, 11.13, 2.1), M['shutter'], 1.0)
K.box('door_wren', (-0.77, 6.2, 0.0), (-0.83, 7.1, 2.05), M['shutter'], 1.0)
K.box('door_cellar', (0.77, 7.0, 0.0), (0.83, 8.2, 2.1), M['shutter'], 1.0)

# --- A corner of Wren's room, seen through her door: x -3.4..-0.9, y 5.4..8.4.
# (The room itself, its window and the night from it, are the Prologue's.)
K.box('wr_floor', (-3.4, 5.4, -0.25), (-0.9, 8.4, 0.0), M['planks'], 1.2)
K.box('wr_ceiling', (-3.4, 5.4, H), (-0.9, 8.4, H + 0.2), M['ceiling'], 2.0)
K.box('wr_west', (-3.6, 5.4, 0.0), (-3.4, 8.4, H), M['plaster'], 1.6)
K.box('wr_south', (-3.6, 5.2, 0.0), (-0.7, 5.4, H), M['plaster'], 1.6)
K.box('wr_north', (-3.6, 8.4, 0.0), (-0.7, 8.6, H), M['plaster'], 1.6)
K.prop('SchoolDesk_01', (-3.0, 7.6), -90.0, 4000, name='wr_desk')
K.prop('desk_lamp_arm_01', (-3.1, 7.9), -60.0, 2500, name='wr_lamp').location.z = 0.76
K.prop('vintage_day_bed', (-2.4, 5.85), 180.0, 6000, scale=0.85, name='wr_bed')
K.prop('rubber_duck_toy', (-3.0, 7.3), 30.0, 1500, name='wr_duck').location.z = 0.76
K.prop('book_encyclopedia_set_01', (-3.2, 6.7), 90.0, 3000, scale=0.8, name='wr_books')

# --- The stair down and the cellar: x 0.9..4.9, y 5.6..10.6, floor CZ. --------------
SY0, SY1 = 7.0, 8.2
STEPS = 12
for k in range(STEPS):
    x0 = 0.9 + k * 0.2
    z = -(k + 1) * (-CZ / STEPS)
    K.box(f'step{k}', (x0, SY0, z - 0.05), (x0 + 0.24, SY1, z), M['grate'], 0.6)
# The rail on the stair's open side: a post every third step, a rail stepped
# down with them.
for k in range(2, STEPS, 3):
    x0 = 0.9 + k * 0.2 + 0.1
    z = -(k + 1) * (-CZ / STEPS)
    K.box(f'stair_post{k}', (x0 - 0.02, SY1 - 0.06, z), (x0 + 0.02, SY1 - 0.02, z + 0.9), M['steel'], 1.0)
    K.box(f'stair_rail{k}', (x0 - 0.32, SY1 - 0.06, z + 0.88), (x0 + 0.3, SY1 - 0.02, z + 0.92), M['steel'], 1.0)
K.box('stairwell_wall_s', (0.7, SY0 - T, 0.0), (3.5, SY0, H), M['plaster'], 1.6)
K.box('stairwell_wall_n', (0.7, SY1, 0.0), (3.5, SY1 + T, H), M['plaster'], 1.6)
K.box('stairwell_end', (3.3, SY0, -0.25), (3.5, SY1, H), M['plaster'], 1.6)
K.box('stairwell_roof', (0.7, SY0 - T, H), (3.5, SY1 + T, H + 0.2), M['concrete'], 2.0)
K.box('cellar_floor', (0.9, 5.6, CZ - 0.2), (4.9, 10.6, CZ), M['concrete'], 1.6)
K.box('cellar_ceiling_a', (0.9, 5.6, -0.25), (4.9, SY0, 0.0), M['concrete'], 2.0)
K.box('cellar_ceiling_b', (0.9, SY1, -0.25), (4.9, 10.6, 0.0), M['concrete'], 2.0)
K.box('cellar_ceiling_c', (3.3, SY0, -0.25), (4.9, SY1, 0.0), M['concrete'], 2.0)
for nm, lo, hi, ax in (('cellar_w', (0.7, 5.6, CZ), (0.9, 10.6, -0.25), 'y'), ('cellar_e', (4.9, 5.6, CZ), (5.1, 10.6, -0.25), 'y'),
                       ('cellar_s', (0.7, 5.4, CZ), (5.1, 5.6, -0.25), 'x'), ('cellar_n', (0.7, 10.6, CZ), (5.1, 10.8, -0.25), 'x')):
    wall(nm, lo, hi, M['rock'], axis=ax, tile=2.4)
# The core's cradle: a steel frame on the floor, the core in it (not baked).
CC = Vector((3.7, 9.3, CZ))
K.box('cradle_base', (CC.x - 0.45, CC.y - 0.45, CZ), (CC.x + 0.45, CC.y + 0.45, CZ + 0.12), M['steel'], 1.0)
for sx in (-1, 1):
    for sy in (-1, 1):
        K.box(f'cradle_leg{sx}{sy}', (CC.x + sx * 0.4 - 0.03, CC.y + sy * 0.4 - 0.03, CZ + 0.12), (CC.x + sx * 0.4 + 0.03, CC.y + sy * 0.4 + 0.03, CZ + 0.85), M['steel'], 1.0)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.22)
uvl = bm.loops.layers.uv.new('UVMap')
for f in bm.faces:
    for loop in f.loops:
        loop[uvl].uv = (loop.vert.co.x + 0.5, loop.vert.co.z + 0.5)
me = bpy.data.meshes.new('core')
bm.to_mesh(me)
bm.free()
for p in me.polygons:
    p.use_smooth = True
me.materials.append(M['core'])
core = bpy.data.objects.new('core', me)
scene.collection.objects.link(core)
core.location = (CC.x, CC.y, CZ + 0.62)
# What the cellar keeps: crates, tools, the water main by the stairs.
K.prop('old_military_crate', (1.6, 6.2, CZ), 10.0, 6000, name='crate_a')
K.prop('wooden_military_crate', (2.6, 6.0, CZ), -5.0, 6000, name='crate_b')
K.prop('plastic_crate_03', (4.3, 6.2, CZ), 30.0, 4000, name='crate_c')
K.prop('metal_toolbox', (4.4, 7.4, CZ), 80.0, 4000, name='toolbox')
K.prop('propane_tank', (4.5, 10.1, CZ), 0.0, 4000, name='tank')
K.prop('power_box_01', (4.88, 8.0, CZ + 1.2), -90.0, 4000, name='power').location.z = CZ + 1.2
K.cylinder('water_main', (1.15, 9.6), 0.06, CZ, -0.25, M['steel'], 12, 1.0)
K.box('water_tap', (1.15, 9.5, CZ + 1.35), (1.4, 9.55, CZ + 1.4), M['steel'], 1.0)
K.box('drain', (1.05, 9.35, CZ), (1.55, 9.85, CZ + 0.01), M['grate'], 0.5)
K.prop('mounted_fluorescent_lights', (3.0, 8.6, -0.3), 0.0, 4000, name='tube').location.z = -0.35
K.box('clock_cellar', (4.88, 9.0, CZ + 1.6), (4.9, 9.6, CZ + 1.9), M['clock'], 1.0)

# --- Light, baked. ----------------------------------------------------------------------
# What the path tracer lights: the house itself (every box). The scanned
# furniture and things are lit live in the game, as the people are.
for x in (-1.4, 1.4):
    K.lamp(f'panel{x}', 'AREA', (x, 2.2, H - 0.06), 150.0, (1.0, 0.91, 0.8), size=1.2, aim=(0, 0, -1), shape='RECTANGLE', size_y=0.6)
# The giant through the window: cool, as it is through Wren's.
K.lamp('giant', 'AREA', (0.0, -6.0, 2.4), 700.0, (0.74, 0.84, 1.0), size=6.0, aim=(0, 1, -0.12), shape='RECTANGLE', size_y=2.6)
for k, y in enumerate((5.8, 9.0)):
    K.lamp(f'hall{k}', 'POINT', (0.45, y, 1.95), 35.0, (1.0, 0.78, 0.55), size=0.08)
K.lamp('wren_lamp', 'SPOT', (-3.0, 7.75, 1.25), 50.0, (1.0, 0.62, 0.34), size=0.03, aim=(0.2, -0.2, -1.0))
K.lamp('wren_fill', 'POINT', (-2.0, 6.9, 2.1), 16.0, (1.0, 0.7, 0.45), size=0.2)
K.lamp('stair', 'POINT', (2.0, 7.6, 1.2), 18.0, (1.0, 0.8, 0.6), size=0.1)
K.lamp('tube', 'AREA', (3.0, 8.6, -0.62), 60.0, (0.85, 0.92, 1.0), size=1.2, aim=(0, 0, -1), shape='RECTANGLE', size_y=0.15)
K.lamp('bulb', 'POINT', (3.6, 6.4, -0.5), 20.0, (1.0, 0.76, 0.5), size=0.04)
K.lamp('core_glow', 'POINT', (CC.x, CC.y, CZ + 0.62), 22.0, (0.4, 0.85, 1.0), size=0.2)

if '--probe' in args:
    # A quick look from the common room's door, before any bake.
    cam = bpy.data.objects.new('probe', bpy.data.cameras.new('probe'))
    scene.collection.objects.link(cam)
    cam.location = (2.3, 4.4, 1.6)
    cam.rotation_euler = (Vector((-0.6, 0.3, 1.1)) - Vector(cam.location)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 16
    scene.camera = cam
    bpy.data.objects['glass'].hide_render = True
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 480, 270
    scene.render.filepath = os.path.join(OUT, 'probe.png')
    bpy.ops.render.render(write_still=True)
    print('lamps', [(o.name, o.data.type, round(o.data.energy)) for o in scene.objects if o.type == 'LIGHT'])
    sys.exit(0)

# Left out of the bake: the glass (the light passes), the doors that open
# (door_hall and door_cellar stand open for most of the night), the core
# (its glow is the lamp at its heart, which the sphere would seal in).
live = {'glass', 'core', 'door_hall', 'door_front', 'door_wren', 'door_cellar', 'hatch', 'clock_cr', 'clock_hall', 'clock_cellar'}
for nm in ('glass', 'door_hall', 'door_cellar', 'core'):
    bpy.data.objects[nm].hide_render = True
# Only the house's own boxes: a scan's own UVs come into the map whole, one
# square each, and a dozen of them leave the walls a strip of texels.
meshes = K.prepare_meshes()
baked = [o for o in meshes if o.name not in live and len(o.data.polygons) <= 200]
print('baked:', len(baked), 'live:', sorted(o.name for o in meshes if o not in baked and o.name not in live))
K.light_map(baked, 'last_house_lightmap', 1024 if QUICK else 2048, 96 if QUICK else 192, os.path.join(OUT, 'last_house_lightmap.png'))
for nm in ('glass', 'door_hall', 'door_cellar', 'core'):
    bpy.data.objects[nm].hide_render = False
K.export(os.path.join(OUT, 'last_house.glb'), keep_images=('last_house_lightmap', 'last_house_lightmap_png'))
