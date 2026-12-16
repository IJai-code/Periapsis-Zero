"""The sky over the Reach: a real star field with nebulae and a galaxy.

    blender -b --factory-startup --python art/godot/sky_reach.py -- game/art/sky/space-reach.jpg [width]

The stars and the Milky Way are NASA's Deep Star Maps 2020 (svs.gsfc.nasa.gov
/4851, public domain, Gaia and Hipparcos), downloaded to
art/sources/nasa-starmap/starmap_2020_8k.exr. Over them, drawn here:

* one great emission nebula complex low along the band, red hydrogen with a
  teal core and dark dust in front, the way long exposures show the real ones;
* a few small knots of the same further along it;
* a spiral galaxy beyond, seen at a slant: a yellow core, blue arms strung
  with pink star-forming knots, dust lanes on the arms' inner edges.

Rendered by Cycles through an equirectangular camera (the world shader and
one emissive card for the galaxy), then stretched the way astrophotographs
are (an arcsinh curve: the faint band shows, the background stays black) and
saved as an sRGB JPEG for the game's sky shader (shaders/reach/sky.gdshader).
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
W = int(args[1]) if len(args) > 1 else 4096
H = W // 2
STARMAP = os.path.join(ROOT, 'art/sources/nasa-starmap/starmap_2020_8k.exr')

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
scene = bpy.context.scene

# The galactic plane in this map's world directions (measured: the pole of
# the bright band), and two places on it.
POLE = Vector((-0.8766, -0.2187, 0.4287)).normalized()


def on_band(lon_deg):
    """A direction on the band, `lon_deg` round it from a fixed start."""
    a = POLE.cross(Vector((0, 0, 1))).normalized()
    b = POLE.cross(a).normalized()
    t = math.radians(lon_deg)
    return (a * math.cos(t) + b * math.sin(t)).normalized()


NEBULA = (on_band(118) + POLE * 0.08).normalized()
GALAXY = (on_band(205) + POLE * 0.62).normalized()

# --- The world: stars, nebulae, dust -------------------------------------------

world = bpy.data.worlds.new('reach')
scene.world = world
world.use_nodes = True
nt = world.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new
out = N('ShaderNodeOutputWorld')
coord = N('ShaderNodeTexCoord')
env = N('ShaderNodeTexEnvironment')
env.image = bpy.data.images.load(STARMAP)
env.interpolation = 'Cubic'
L(coord.outputs['Generated'], env.inputs['Vector'])


def vec(v):
    n = N('ShaderNodeCombineXYZ')
    n.inputs[0].default_value, n.inputs[1].default_value, n.inputs[2].default_value = v
    return n.outputs[0]


def math_node(op, a, b=None, c=None):
    n = N('ShaderNodeMath')
    n.operation = op
    for i, x in enumerate((a, b, c)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            n.inputs[i].default_value = x
        else:
            L(x, n.inputs[i])
    return n.outputs[0]


def dot_dir(v):
    n = N('ShaderNodeVectorMath')
    n.operation = 'DOT_PRODUCT'
    L(coord.outputs['Generated'], n.inputs[0])
    L(vec(v), n.inputs[1])
    return n.outputs['Value']


def noise(scale, detail, rough, distort, offset):
    mp = N('ShaderNodeMapping')
    mp.inputs['Location'].default_value = offset
    L(coord.outputs['Generated'], mp.inputs['Vector'])
    n = N('ShaderNodeTexNoise')
    n.noise_dimensions = '3D'
    n.inputs['Scale'].default_value = scale
    n.inputs['Detail'].default_value = detail
    n.inputs['Roughness'].default_value = rough
    n.inputs['Distortion'].default_value = distort
    L(mp.outputs[0], n.inputs['Vector'])
    return n.outputs['Fac']


def ramp(x, stops):
    r = N('ShaderNodeValToRGB')
    r.color_ramp.interpolation = 'EASE'
    els = r.color_ramp.elements
    while len(els) > 2:
        els.remove(els[-1])
    for i, (p, c) in enumerate(stops):
        e = els[i] if i < 2 else els.new(p)
        e.position = p
        e.color = (c, c, c, 1) if isinstance(c, (int, float)) else (*c, 1)
    L(x, r.inputs[0])
    return r.outputs['Color']


def mix(a, b, op='MULTIPLY', fac=1.0):
    n = N('ShaderNodeMix')
    n.data_type = 'RGBA'
    n.blend_type = op
    n.inputs['Factor'].default_value = fac
    for sock, x in ((n.inputs[6], a), (n.inputs[7], b)):
        if isinstance(x, tuple):
            sock.default_value = (*x, 1)
        else:
            L(x, sock)
    return n.outputs[2]


def cap(direction, inner, outer):
    """1 inside `inner` (cosine) of a direction, fading to 0 at `outer`."""
    return ramp(dot_dir(direction), [(outer, 0.0), (inner, 1.0)])


# The great complex: a cloud of hydrogen, a brighter teal heart, fingers of
# dust across it. Scaled from the map's own units (the star map peaks near 0.5).
neb_region = mix(cap(NEBULA, 0.93, 0.70), ramp(noise(1.6, 4, 0.5, 0.4, (7.1, 2.3, 5.5)), [(0.38, 0.0), (0.62, 1.0)]))
h_alpha = ramp(noise(3.2, 12, 0.62, 0.55, (1.3, 4.2, 0.7)), [(0.44, 0.0), (0.58, 0.35), (0.74, 1.0)])
oiii = ramp(noise(5.0, 10, 0.58, 0.45, (3.9, 0.2, 8.4)), [(0.5, 0.0), (0.75, 1.0)])
heart = cap((NEBULA + POLE * 0.05).normalized(), 0.985, 0.94)
red = mix(mix(h_alpha, neb_region), (0.034, 0.008, 0.016))
teal = mix(mix(mix(oiii, heart), neb_region), (0.010, 0.036, 0.042))
# Small knots further along the band.
knots = (0.0, 0.0, 0.0)
knot_sum = None
for lon, size in ((40, 0.992), (160, 0.994), (250, 0.990), (300, 0.995)):
    d = (on_band(lon) + POLE * 0.03).normalized()
    k = mix(cap(d, size, size - 0.02), ramp(noise(14.0, 12, 0.68, 0.9, (lon * 0.1, 1.0, 2.0)), [(0.52, 0.0), (0.66, 0.4), (0.8, 1.0)]))
    k = mix(k, (0.016, 0.0045, 0.009))
    knot_sum = k if knot_sum is None else mix(knot_sum, k, 'ADD')
glow = mix(mix(red, teal, 'ADD'), knot_sum, 'ADD')
# Dust: dark lanes in front of the nebula and the band near it.
dust = ramp(noise(6.5, 14, 0.66, 0.8, (2.2, 9.1, 3.3)), [(0.42, 1.0), (0.58, 0.18)])
dust = mix((1.0, 1.0, 1.0), dust, 'MIX', 1.0)
dust_where = cap(NEBULA, 0.9, 0.62)
dust_amt = N('ShaderNodeMix')
dust_amt.data_type = 'RGBA'
dust_amt.blend_type = 'MIX'
L(dust_where, dust_amt.inputs['Factor'])
dust_amt.inputs[6].default_value = (1, 1, 1, 1)
L(dust, dust_amt.inputs[7])
sky = mix(mix(env.outputs['Color'], glow, 'ADD'), dust_amt.outputs[2])
bg = N('ShaderNodeBackground')
L(sky, bg.inputs['Color'])
L(bg.outputs[0], out.inputs['Surface'])

# --- The galaxy ------------------------------------------------------------------


def galaxy_image(size=1024, seed=7):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    x = (x + 0.5) / size * 2 - 1
    y = (y + 0.5) / size * 2 - 1
    r = np.sqrt(x * x + y * y) + 1e-5
    th = np.arctan2(y, x)

    def vnoise(scale, octaves=5):
        acc = np.zeros_like(x)
        amp, tot = 1.0, 0.0
        for o in range(octaves):
            g = int(scale * 2 ** o) + 2
            grid = rng.random((g, g)).astype(np.float32)
            gx = (x * 0.5 + 0.5) * (g - 1)
            gy = (y * 0.5 + 0.5) * (g - 1)
            x0 = np.clip(gx.astype(int), 0, g - 2)
            y0 = np.clip(gy.astype(int), 0, g - 2)
            fx = gx - x0
            fy = gy - y0
            fx = fx * fx * (3 - 2 * fx)
            fy = fy * fy * (3 - 2 * fy)
            v = (grid[y0, x0] * (1 - fx) * (1 - fy) + grid[y0, x0 + 1] * fx * (1 - fy)
                 + grid[y0 + 1, x0] * (1 - fx) * fy + grid[y0 + 1, x0 + 1] * fx * fy)
            acc += v * amp
            tot += amp
            amp *= 0.55
        return acc / tot

    n1 = vnoise(6)
    n2 = vnoise(18, 4)
    pitch = math.radians(16)
    # Two main arms with a little branching, pulled about by noise.
    phase = th - np.log(r) / math.tan(pitch) + (n1 - 0.5) * 1.4
    arms = np.cos(phase) * 0.5 + 0.5
    arms = arms ** 3.0
    spur = (np.cos(phase * 2 + 1.3) * 0.5 + 0.5) ** 6 * 0.35
    disk = np.exp(-r / 0.34)
    arm_light = (arms + spur) * disk * (0.55 + 0.9 * n2) * np.clip((r - 0.05) / 0.12, 0, 1)
    bulge = np.exp(-(r / 0.07) ** 0.85) * 1.6 + np.exp(-r / 0.16) * 0.35
    # Dust on the arms' inner (leading) edge.
    lane = (np.cos(phase - 0.55) * 0.5 + 0.5) ** 8 * disk * 2.2 * (0.4 + n2)
    dust = np.clip(1 - lane * np.clip((r - 0.06) / 0.1, 0, 1), 0.15, 1)
    col = np.zeros((size, size, 3), np.float32)
    col += bulge[..., None] * np.array([1.0, 0.82, 0.58])
    col += arm_light[..., None] * np.array([0.62, 0.74, 1.0])
    col += (disk * 0.18)[..., None] * np.array([0.9, 0.85, 0.8])
    col *= dust[..., None]
    # Star-forming knots strung along the arms, and blue clusters.
    for kind, count, colour, rad in (('hii', 220, (1.0, 0.42, 0.58), 0.0045), ('blue', 220, (0.7, 0.85, 1.0), 0.004)):
        for _ in range(count):
            rr = 0.08 + rng.random() * 0.72
            arm = rng.integers(0, 2)
            th0 = math.log(rr) / math.tan(pitch) + arm * math.pi + rng.normal(0, 0.18)
            px, py = rr * math.cos(th0), rr * math.sin(th0)
            d2 = (x - px) ** 2 + (y - py) ** 2
            amp = (0.6 + rng.random() * 1.4) * math.exp(-rr / 0.4) * (2.2 if kind == 'hii' else 1.4)
            col += (np.exp(-d2 / (2 * rad * rad)) * amp)[..., None] * np.array(colour)
    alpha = np.clip(col.max(-1) * 1.6, 0, 1) * np.clip((1 - r) / 0.25, 0, 1)
    rgba = np.concatenate([col, alpha[..., None]], -1)
    img = bpy.data.images.new('galaxy', size, size, alpha=True, float_buffer=True)
    img.pixels[:] = rgba[::-1].ravel()
    return img


gimg = galaxy_image()
bpy.ops.mesh.primitive_plane_add(size=2.0)
card = bpy.context.object
DIST = 100.0
ANG = math.radians(34.0)
card.scale = (DIST * math.tan(ANG / 2),) * 3
card.location = GALAXY * DIST
# Face the camera, then lean it back so the disc is seen at a slant.
card.rotation_mode = 'QUATERNION'
card.rotation_quaternion = (-GALAXY).to_track_quat('Z', 'Y')
card.rotation_mode = 'XYZ'
card.rotation_euler.rotate_axis('X', math.radians(58))
card.rotation_euler.rotate_axis('Z', math.radians(-25))
mat = bpy.data.materials.new('galaxy')
mat.use_nodes = True
mt = mat.node_tree
mt.nodes.clear()
tex = mt.nodes.new('ShaderNodeTexImage')
tex.image = gimg
tex.interpolation = 'Cubic'
em = mt.nodes.new('ShaderNodeEmission')
em.inputs['Strength'].default_value = 0.32
tr = mt.nodes.new('ShaderNodeBsdfTransparent')
ad = mt.nodes.new('ShaderNodeAddShader')
mo = mt.nodes.new('ShaderNodeOutputMaterial')
mt.links.new(tex.outputs['Color'], em.inputs['Color'])
mt.links.new(em.outputs[0], ad.inputs[0])
mt.links.new(tr.outputs[0], ad.inputs[1])
mt.links.new(ad.outputs[0], mo.inputs['Surface'])
card.data.materials.append(mat)
card.visible_shadow = False

# --- Render ------------------------------------------------------------------------

cam_data = bpy.data.cameras.new('pano')
cam_data.type = 'PANO'
cam_data.panorama_type = 'EQUIRECTANGULAR'
cam = bpy.data.objects.new('pano', cam_data)
scene.collection.objects.link(cam)
# Looking along +X with +Z up covers the sphere in the same layout as the
# star map's own equirectangular image.
cam.rotation_euler = (math.pi / 2, 0, -math.pi / 2)
scene.camera = cam
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = int(os.environ.get('SKY_SAMPLES', '12'))
scene.cycles.use_denoising = False
scene.cycles.max_bounces = 0
scene.render.resolution_x = W
scene.render.resolution_y = H
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.view_settings.view_transform = 'Standard'
scene.render.image_settings.file_format = 'OPEN_EXR'
scene.render.image_settings.color_depth = '32'
tmp = OUT + '.exr'
scene.render.filepath = tmp
bpy.ops.render.render(write_still=True)

# --- Stretch and save ---------------------------------------------------------------

img = bpy.data.images.load(tmp)
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)[..., :3]
# arcsinh stretch on luminance, colour kept: the band shows, black stays black.
lum = px.mean(-1, keepdims=True) + 1e-6
A = float(os.environ.get('SKY_SOFT', '0.012'))
K = float(os.environ.get('SKY_GAIN', '1.0'))
stretched = np.arcsinh(lum * K / A) / np.arcsinh(1.0 / A)
col = px / lum * stretched
# Lift the black a touch less than the stretch would (a sky, not a plate).
col = np.clip(col - 0.012, 0, None) * 1.03
# Saturation, gently: real colour is faint.
grey = col.mean(-1, keepdims=True)
col = grey + (col - grey) * float(os.environ.get('SKY_SAT', '1.2'))
col = np.clip(col, 0, 1)
res = bpy.data.images.new('sky', W, H)
res.colorspace_settings.name = 'sRGB'
res.pixels[:] = np.concatenate([col, np.ones((H, W, 1), np.float32)], -1).ravel()
res.filepath_raw = OUT
res.file_format = 'JPEG'
scene.render.image_settings.quality = 92
res.save()
os.remove(tmp)
print('sky:', OUT, W, 'x', H, 'nebula', tuple(round(c, 3) for c in NEBULA), 'galaxy', tuple(round(c, 3) for c in GALAXY))
