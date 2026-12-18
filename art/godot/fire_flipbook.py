"""A campfire's flame as a flipbook: a small fire simulated in Blender's
fluid solver (Mantaflow), rendered side on in Cycles, 64 frames packed 8 x
8 into one texture. The last frames are crossfaded into the first so the
loop does not jump. The game plays it on the campfire's cards
(shaders/reach/campfire_flipbook.gdshader); emission only, on black, for
additive blending.

    blender -b --factory-startup --python art/godot/fire_flipbook.py -- <out.png> [--quick]

Bounded on purpose (a fanless laptop): a 64-cell domain, 160 frames
simulated, 72 rendered at 128 x 256, 24 samples each.
"""
import math
import os
import sys

import bpy

args = sys.argv[sys.argv.index('--') + 1:]
OUT = os.path.abspath(args[0])
QUICK = '--quick' in args
N, B = 64, 8            # frames kept, frames crossfaded
FW, FH = 128, 256       # one frame
START = 90              # the fire settled by then
CACHE = os.path.join(os.path.dirname(OUT), 'fire_cache')

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.frame_start = 1
sc.frame_end = START + N + B

# The fuel: a low disc where the logs cross, a little uneven.
bpy.ops.mesh.primitive_cylinder_add(radius=0.24, depth=0.08, location=(0, 0, 0.06), vertices=24)
emit = bpy.context.object
emit.name = 'fuel'
bpy.ops.object.select_all(action='DESELECT')
emit.select_set(True)
bpy.context.view_layer.objects.active = emit
bpy.ops.object.quick_smoke(style='FIRE')
dom = next(o for o in sc.objects if o.name.startswith('Smoke Domain'))
dom.scale = (0.75, 0.75, 0.85)
dom.location = (0, 0, 0.8)
ds = dom.modifiers['Fluid'].domain_settings
ds.resolution_max = 48 if QUICK else 64
ds.cache_directory = CACHE
ds.cache_type = 'ALL'
ds.cache_frame_start = 1
ds.cache_frame_end = sc.frame_end
ds.use_adaptive_domain = False
ds.vorticity = 0.55
ds.flame_vorticity = 2.4
ds.burning_rate = 0.72
ds.flame_smoke = 0.0          # flame only: the game draws its own smoke
ds.flame_max_temp = 2.6
ds.alpha = 0.6
ds.beta = 1.4
fs = emit.modifiers['Fluid'].flow_settings
fs.flow_type = 'FIRE'
fs.fuel_amount = 1.3
fs.surface_distance = 0.6
fs.use_initial_velocity = True
fs.velocity_normal = 0.4
# Turbulence in the fuel: a noise texture on the flow, so the tongues part.
tex = bpy.data.textures.new('fuel_noise', 'CLOUDS')
tex.noise_scale = 0.09
tex.noise_depth = 2
fs.use_texture = True
fs.noise_texture = tex
fs.texture_size = 1.0
# The noise drifts, so the fuel catches in patches that come and go.
fs.texture_offset = 0.0
fs.keyframe_insert('texture_offset', frame=1)
fs.texture_offset = 6.0
fs.keyframe_insert('texture_offset', frame=sc.frame_end)
fs.velocity_normal = 0.9
ds.use_noise = True
ds.noise_scale = 2
ds.noise_strength = 1.4
emit.hide_render = True

with bpy.context.temp_override(active_object=dom, object=dom, selected_objects=[dom]):
    bpy.ops.fluid.bake_all()
print('simulated')

# The flame's look: black-body emission, no smoke scattering.
mat = dom.active_material
nt = mat.node_tree
for n in list(nt.nodes):
    if n.type not in ('OUTPUT_MATERIAL',):
        nt.nodes.remove(n)
vol = nt.nodes.new('ShaderNodeVolumePrincipled')
vol.inputs['Density'].default_value = 0.0
vol.inputs['Blackbody Intensity'].default_value = 1.0
attr = nt.nodes.new('ShaderNodeAttribute')
attr.attribute_name = 'flame'
temp = nt.nodes.new('ShaderNodeMapRange')
temp.inputs['From Min'].default_value = 0.0
temp.inputs['From Max'].default_value = 1.0
temp.inputs['To Min'].default_value = 850.0
temp.inputs['To Max'].default_value = 1450.0
nt.links.new(attr.outputs['Fac'], temp.inputs['Value'])
nt.links.new(temp.outputs['Result'], vol.inputs['Temperature'])
gainn = nt.nodes.new('ShaderNodeMath')
gainn.operation = 'MULTIPLY'
gainn.inputs[1].default_value = 2.2
sq = nt.nodes.new('ShaderNodeMath')
sq.operation = 'POWER'
sq.inputs[1].default_value = 2.2
nt.links.new(attr.outputs['Fac'], sq.inputs[0])
nt.links.new(sq.outputs['Value'], gainn.inputs[0])
nt.links.new(gainn.outputs['Value'], vol.inputs['Blackbody Intensity'])
nt.links.new(vol.outputs['Volume'], nt.nodes['Material Output'].inputs['Volume'])

w = bpy.data.worlds.new('black')
w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0, 0, 0, 1)
sc.world = w
cd = bpy.data.cameras.new('c')
cd.type = 'ORTHO'
cd.ortho_scale = 1.7
co = bpy.data.objects.new('c', cd)
sc.collection.objects.link(co)
co.location = (0, -5, 0.78)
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
sc.cycles.samples = 12 if QUICK else 24
sc.cycles.volume_step_rate = 1.0
sc.cycles.use_denoising = True
sc.cycles.denoiser = 'OPENIMAGEDENOISE'
sc.render.resolution_x, sc.render.resolution_y = FW, FH
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = 0.0
sc.render.image_settings.file_format = 'PNG'
frames_dir = os.path.join(os.path.dirname(OUT), 'fire_frames')
os.makedirs(frames_dir, exist_ok=True)
for k in range(N + B):
    sc.frame_set(START + k)
    sc.render.filepath = os.path.join(frames_dir, '%03d.png' % k)
    bpy.ops.render.render(write_still=True)
print('rendered')

# The sheet: 8 x 8, the loop's seam crossfaded.
import numpy as np  # noqa: E402
imgs = []
for k in range(N + B):
    im = bpy.data.images.load(os.path.join(frames_dir, '%03d.png' % k))
    a = np.empty(FW * FH * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    imgs.append(a.reshape(FH, FW, 4))
cols = 8
sheet = np.zeros((FH * (N // cols), FW * cols, 4), dtype=np.float32)
peak = 0.0
for k in range(N):
    f = imgs[k]
    if k < B:
        t = k / B
        f = imgs[k + N] * (1 - t) + imgs[k] * t
    peak = max(peak, float(f[..., :3].max()))
    r, c = k // cols, k % cols
    # (Blender's pixel rows run bottom up; the sheet's frame 0 at the top.)
    rr = N // cols - 1 - r
    sheet[rr * FH:(rr + 1) * FH, c * FW:(c + 1) * FW] = f
sheet[..., 3] = 1.0
out = bpy.data.images.new('fire_sheet', sheet.shape[1], sheet.shape[0])
out.pixels.foreach_set(sheet.ravel())
out.filepath_raw = OUT
out.file_format = 'PNG'
out.save()
print('sheet', OUT, sheet.shape, 'peak', round(peak, 3))
