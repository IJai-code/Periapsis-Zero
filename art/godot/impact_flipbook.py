"""A stone's landing as a flipbook: a ground burst simulated in Blender's
fluid solver (Mantaflow), fire and dust together, rendered side on in
Cycles and packed 8 x 8 into one texture. The game plays it on an upright
card at each landing (shaders/reach/impact_plume.gdshader).

What is simulated: a hot burst at a point on the ground (the floor of the
domain is a wall), thrown out sideways and up so the dust rolls along the
ground as a ring and a cloud climbs over it; the flame burns out in a
fraction of a second and leaves dark dust; the crater keeps smoking a
little. Dust is heavy (it settles back), hot gas rises.

The sheet holds light, not paint: premultiplied (fire adds, dust covers),
linear values divided by HDR and sRGB-encoded so the dark dust keeps its
steps, and the fire can go over white in the game's glow.

    blender -b --factory-startup --python art/godot/impact_flipbook.py -- <out.png> [--quick]

Bounded on purpose (a fanless laptop): an 80-cell domain with noise
doubled, 160 frames simulated, 64 rendered at 256 x 256, 48 samples each.
"""
import math
import os
import sys

import bpy

args = sys.argv[sys.argv.index('--') + 1:]
OUT = os.path.abspath(args[0])
QUICK = '--quick' in args
N = 64                  # frames kept
FW = FH = 128 if QUICK else 256
LAST = 120 if QUICK else 160
HDR = 4.0               # the sheet's 1.0 is this much light
BLAST = float(next((x.split('=')[1] for x in args if x.startswith('--blast=')), '160'))
CACHE = os.path.join(os.path.dirname(OUT), 'impact_cache')


def sim_frame(i):
    """The simulated frame shown in cell i: one by one while it bursts,
    farther apart as it slows (the game inverts this)."""
    return 2 + i + round((LAST - 2 - (N - 1)) * (i / (N - 1)) ** 2.2)


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = 24
sc.frame_start = 1
sc.frame_end = LAST

# The stone's hole: a squashed ball half in the ground.
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.34, location=(0, 0, 0.0), segments=24, ring_count=12)
emit = bpy.context.object
emit.name = 'burst'
emit.scale = (1.0, 1.0, 0.7)
bpy.ops.object.select_all(action='DESELECT')
emit.select_set(True)
bpy.context.view_layer.objects.active = emit
bpy.ops.object.quick_smoke(style='BOTH')
dom = next(o for o in sc.objects if o.name.startswith('Smoke Domain'))
# Four wide, three and a half high, the ground its floor.
dom.scale = (2.0, 2.0, 1.75)
dom.location = (0, 0, 1.75)
ds = dom.modifiers['Fluid'].domain_settings
ds.resolution_max = 56 if QUICK else 80
ds.cache_directory = CACHE
ds.cache_type = 'ALL'
ds.cache_frame_start = 1
ds.cache_frame_end = LAST
ds.use_adaptive_domain = False
# The ground is a wall; the sides and the sky are open.
ds.use_collision_border_bottom = True
for side in ('front', 'back', 'left', 'right', 'top'):
    setattr(ds, 'use_collision_border_' + side, False)
ds.alpha = 0.0           # dust neither lifts nor drags on its own
ds.beta = 5.0             # hot gas climbs
ds.vorticity = 0.35
ds.burning_rate = 0.6     # the flame is gone in a moment
ds.flame_smoke = 1.6      # and leaves its smoke
ds.flame_smoke_color = (0.32, 0.27, 0.23)
ds.flame_vorticity = 1.2
ds.flame_max_temp = 3.0
ds.flame_ignition = 1.25
ds.use_noise = True
ds.noise_scale = 2
ds.noise_strength = 1.3

fs = emit.modifiers['Fluid'].flow_settings
fs.flow_type = 'BOTH'
fs.flow_behavior = 'INFLOW'
fs.smoke_color = (0.42, 0.36, 0.3)
fs.surface_distance = 0.12
fs.use_initial_velocity = True
fs.velocity_coord = (0.0, 0.0, 1.5)
fs.temperature = 2.5
# Clumpy: a noise texture on the flow, so the burst throws out lobes and
# jets rather than a smooth dome.
tex = bpy.data.textures.new('burst_noise', 'CLOUDS')
tex.noise_scale = 0.12
tex.noise_depth = 2
fs.use_texture = True
fs.noise_texture = tex
fs.texture_size = 1.0
# The burst (frames 1 to 6), then the crater smoking.
for f, fuel, dens, vn, vz in ((1, 5.0, 6.0, 9.0, 5.0), (7, 3.5, 5.0, 5.0, 3.5),
                              (11, 0.0, 1.6, 0.5, 1.2), (60, 0.0, 0.9, 0.3, 0.8), (LAST, 0.0, 0.3, 0.2, 0.5)):
    fs.fuel_amount = fuel
    fs.density = dens
    fs.velocity_normal = vn
    fs.velocity_coord = (0.0, 0.0, vz)
    for prop in ('fuel_amount', 'density', 'velocity_normal', 'velocity_coord'):
        fs.keyframe_insert(prop, frame=f)
emit.hide_render = True

# The blast itself: a push out from the hole for the first few frames
# (a force field, which the solver feels), so the dust is thrown, not
# just poured.
bpy.ops.object.effector_add(type='FORCE', location=(0, 0, 0.05))
blast = bpy.context.object
blast.field.falloff_type = 'SPHERE'
blast.field.use_max_distance = True
blast.field.distance_max = 1.6
blast.field.falloff_power = 1.0
for f, st in ((1, BLAST), (4, BLAST * 0.8), (8, 0.0)):
    blast.field.strength = st
    blast.field.keyframe_insert('strength', frame=f)
ds.effector_weights.all = 1.0
ds.effector_weights.force = 1.0

with bpy.context.temp_override(active_object=dom, object=dom, selected_objects=[dom]):
    bpy.ops.fluid.bake_all()
print('simulated', flush=True)
for f in (2, 4, 8, 16, 32, 64, LAST):
    sc.frame_set(f)
    ev = dom.evaluated_get(bpy.context.evaluated_depsgraph_get()).modifiers['Fluid'].domain_settings
    g = list(ev.density_grid)
    fl = list(ev.flame_grid)
    import numpy as np
    arr = np.array(g, dtype=np.float32)
    res = tuple(ev.domain_resolution)
    n = res[0] * res[1] * res[2]
    up = round((len(arr) / n) ** (1 / 3)) if n else 1
    grid = arr.reshape(res[2] * up, res[1] * up, res[0] * up)
    zs = np.nonzero(grid.max(axis=(1, 2)) > 0.03)[0]
    xs = np.nonzero(grid.max(axis=(0, 1)) > 0.03)[0]
    print('frame', f, 'res', res, 'x', up, 'sum', round(float(arr.sum()), 1), 'max', round(float(arr.max()), 3),
          'flame', round(max(fl) if fl else 0, 3), 'z cells', (zs.min(), zs.max()) if len(zs) else None,
          'x cells', (xs.min(), xs.max()) if len(xs) else None, flush=True)
if '--stats' in args:
    sys.exit(0)

# Dust that scatters light, fire that gives it, and the fire lighting the
# dust round it (the one render does both).
mat = dom.active_material
nt = mat.node_tree
for n in list(nt.nodes):
    if n.type != 'OUTPUT_MATERIAL':
        nt.nodes.remove(n)
vol = nt.nodes.new('ShaderNodeVolumePrincipled')
vol.inputs['Color'].default_value = (0.36, 0.31, 0.26, 1)
vol.inputs['Anisotropy'].default_value = 0.25
dens = nt.nodes.new('ShaderNodeAttribute')
dens.attribute_name = 'density'
dmul = nt.nodes.new('ShaderNodeMath')
dmul.operation = 'MULTIPLY'
dmul.inputs[1].default_value = 34.0
nt.links.new(dens.outputs['Fac'], dmul.inputs[0])
nt.links.new(dmul.outputs['Value'], vol.inputs['Density'])
flame = nt.nodes.new('ShaderNodeAttribute')
flame.attribute_name = 'flame'
temp = nt.nodes.new('ShaderNodeMapRange')
temp.inputs['From Min'].default_value = 0.0
temp.inputs['From Max'].default_value = 1.0
temp.inputs['To Min'].default_value = 950.0
temp.inputs['To Max'].default_value = 1700.0
nt.links.new(flame.outputs['Fac'], temp.inputs['Value'])
nt.links.new(temp.outputs['Result'], vol.inputs['Temperature'])
sq = nt.nodes.new('ShaderNodeMath')
sq.operation = 'POWER'
sq.inputs[1].default_value = 1.8
nt.links.new(flame.outputs['Fac'], sq.inputs[0])
gain = nt.nodes.new('ShaderNodeMath')
gain.operation = 'MULTIPLY'
gain.inputs[1].default_value = 60.0
nt.links.new(sq.outputs['Value'], gain.inputs[0])
nt.links.new(gain.outputs['Value'], vol.inputs['Blackbody Intensity'])
nt.links.new(vol.outputs['Volume'], nt.nodes['Material Output'].inputs['Volume'])

# Light: a twilight sky all round and a low warm sun from the left and
# behind the eye, so the dust has a lit side and a shadowed one.
w = bpy.data.worlds.new('sky')
w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.32, 0.38, 0.5, 1)
w.node_tree.nodes['Background'].inputs[1].default_value = 0.55
sc.world = w
sun = bpy.data.lights.new('sun', 'SUN')
sun.energy = 2.6
sun.color = (1.0, 0.8, 0.62)
sun.angle = math.radians(2.0)
so = bpy.data.objects.new('sun', sun)
sc.collection.objects.link(so)
so.rotation_euler = (math.radians(58), 0, math.radians(-40))

cd = bpy.data.cameras.new('c')
cd.type = 'ORTHO'
cd.ortho_scale = 4.0
co = bpy.data.objects.new('c', cd)
sc.collection.objects.link(co)
# The ground on the frame's bottom row.
co.location = (0, -8, 1.98)
co.rotation_euler = (math.radians(90), 0, 0)
sc.camera = co
sc.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
try:
    prefs.compute_device_type = 'METAL'
    prefs.get_devices()
    for dv in prefs.devices:
        dv.use = True
    sc.cycles.device = 'GPU'
except Exception as e:
    print('cpu render', e)
sc.cycles.samples = 16 if QUICK else 48
sc.cycles.volume_step_rate = 1.0
sc.cycles.volume_bounces = 1
sc.cycles.use_denoising = True
sc.cycles.denoiser = 'OPENIMAGEDENOISE'
sc.render.film_transparent = True
sc.render.resolution_x, sc.render.resolution_y = FW, FH
sc.view_settings.view_transform = 'Standard'
sc.render.image_settings.file_format = 'OPEN_EXR'
sc.render.image_settings.color_depth = '16'
sc.render.image_settings.color_mode = 'RGBA'
frames_dir = os.path.join(os.path.dirname(OUT), 'impact_frames')
os.makedirs(frames_dir, exist_ok=True)
for i in range(N):
    sc.frame_set(sim_frame(i))
    sc.render.filepath = os.path.join(frames_dir, '%03d.exr' % i)
    bpy.ops.render.render(write_still=True)
print('rendered', flush=True)

# The sheet: 8 x 8, frame 0 top left.
import numpy as np  # noqa: E402
cols = 8
rows = N // cols
sheet = np.zeros((FH * rows, FW * cols, 4), dtype=np.float32)
peak = 0.0
for i in range(N):
    im = bpy.data.images.load(os.path.join(frames_dir, '%03d.exr' % i))
    a = np.empty(FW * FH * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    f = a.reshape(FH, FW, 4).copy()
    peak = max(peak, float(f[..., :3].max()))
    # Light over HDR, sRGB-encoded; coverage as it is.
    c = np.clip(f[..., :3] / HDR, 0.0, 1.0)
    f[..., :3] = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)
    f[..., 3] = np.clip(f[..., 3], 0.0, 1.0)
    r, cc = i // cols, i % cols
    rr = rows - 1 - r
    sheet[rr * FH:(rr + 1) * FH, cc * FW:(cc + 1) * FW] = f
out = bpy.data.images.new('impact_sheet', sheet.shape[1], sheet.shape[0], alpha=True)
out.colorspace_settings.name = 'Non-Color'
out.pixels.foreach_set(sheet.ravel())
out.filepath_raw = OUT
out.file_format = 'PNG'
out.alpha_mode = 'STRAIGHT'
out.save()
print('sheet', OUT, sheet.shape, 'peak', round(peak, 3), 'frames', [sim_frame(i) for i in (0, 8, 16, 32, 48, 63)])
