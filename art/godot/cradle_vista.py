"""The view from Wren's window: everything outside that is far enough away
not to move as you walk across the room, path traced once (Cycles) into an
equirectangular panorama the game draws as its sky.

    blender -b --factory-startup --python art/godot/cradle_vista.py -- <out.png> [width] [samples]

The camera is the window. Axes: the game's room faces +Z (Godot); here
that is -Y (Blender), up +Z. A Godot direction (x, y, z) is (x, -z, y) here.

What is in it, and where it comes from:
  - the giant: NASA/JPL/SSI Cassini's map of Jupiter (PIA07782, public
    domain), regraded and flipped so it is nobody's planet, lit by the sun,
    with a thin scattering shell for its limb;
  - the Bleed: Cradle's air pouring off its torn edge toward the giant, a
    volume of dust lit by the low sun (forward scattering: it glows where
    the sun is behind it);
  - the fragments: broken crust, rough fractured stone carrying Poly Haven's
    scanned rock (CC0), displaced for real;
  - the drop: the Shelf's cliff falling away below the window, into the
    haze over the core's glow;
  - the stars: NASA's 2020 star map (SVS 4851, public domain).

Written as (L / VMAX) ** (1 / VGAMMA) in 8 bits (game/shaders/prologue/vista.gdshader
decodes it): HDR enough for the giant's bright limb and the core.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, noise

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
WIDTH = int(args[1]) if len(args) > 1 else 1536
SAMPLES = int(args[2]) if len(args) > 2 else 32
VMAX, VGAMMA = 16.0, 3.0
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'art', 'sources')
random.seed(7)


def g2b(x, y, z):
    return Vector((x, -z, y)).normalized()


SUN = g2b(-0.9, 0.1, 0.42)
GIANT = g2b(0.25, 0.42, 0.87)
GIANT_DIST, GIANT_R = 100000.0, 41000.0

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def node_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree


def img(path, colour=True):
    im = bpy.data.images.load(path, check_existing=True)
    if not colour:
        im.colorspace_settings.name = 'Non-Color'
    return im


# --- The giant ----------------------------------------------------------------

bpy.ops.mesh.primitive_uv_sphere_add(segments=256, ring_count=128, radius=GIANT_R, location=GIANT * GIANT_DIST)
giant = bpy.context.active_object
giant.name = 'giant'
bpy.ops.object.shade_smooth()
# Its poles tipped a little, its bands across the view.
giant.rotation_euler = (math.radians(14), math.radians(-8), math.radians(30))
m, nt = node_mat('giant')
b = nt.nodes['Principled BSDF']
t = nt.nodes.new('ShaderNodeTexImage')
t.image = img(os.path.join(ROOT, 'game', 'art', 'sky', 'giant.jpg'))
nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
b.inputs['Roughness'].default_value = 1.0
b.inputs['Specular IOR Level'].default_value = 0.0
giant.data.materials.append(m)
# The limb: a thin shell of scattering haze.
bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=GIANT_R * 1.012, location=GIANT * GIANT_DIST)
shell = bpy.context.active_object
shell.name = 'giant_air'
m, nt = node_mat('giant_air')
nt.nodes.remove(nt.nodes['Principled BSDF'])
vol = nt.nodes.new('ShaderNodeVolumePrincipled')
vol.inputs['Color'].default_value = (0.75, 0.82, 1.0, 1)
vol.inputs['Density'].default_value = 0.00004
vol.inputs['Anisotropy'].default_value = 0.55
nt.links.new(vol.outputs['Volume'], nt.nodes['Material Output'].inputs['Volume'])
shell.data.materials.append(m)


# --- Rock material (scanned, box-projected, on any shape) ---------------------

def rock_material(name, tid, scale, tint=(1, 1, 1), under=None):
    """Scanned rock read in object space from three sides (box projection),
    at `scale` metres a tile, mixed with a second, larger read to break the
    repeat; `under` (a colour) warms faces turned down (the core's light is
    in the lighting; this is the rock's own heat-stained colour)."""
    m, nt = node_mat(name)
    b = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    folder = os.path.join(SRC, 'polyhaven-tex', tid)
    files = sorted(os.listdir(folder))
    pick = lambda kind: next(os.path.join(folder, f) for f in files if f'_{kind}_' in f)

    def read(kind, s, colour):
        mp = nt.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = (1 / s, 1 / s, 1 / s)
        nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])
        tx = nt.nodes.new('ShaderNodeTexImage')
        tx.image = img(pick(kind), colour)
        tx.projection = 'BOX'
        tx.projection_blend = 0.3
        nt.links.new(mp.outputs['Vector'], tx.inputs['Vector'])
        return tx

    near, far = read('diff', scale, True), read('diff', scale * 7.3, True)
    mix = nt.nodes.new('ShaderNodeMixRGB')
    mix.blend_type = 'OVERLAY'
    mix.inputs[0].default_value = 0.55
    nt.links.new(near.outputs['Color'], mix.inputs[1])
    nt.links.new(far.outputs['Color'], mix.inputs[2])
    tintn = nt.nodes.new('ShaderNodeMixRGB')
    tintn.blend_type = 'MULTIPLY'
    tintn.inputs[0].default_value = 1.0
    tintn.inputs[2].default_value = (*tint, 1)
    nt.links.new(mix.outputs[0], tintn.inputs[1])
    nt.links.new(tintn.outputs[0], b.inputs['Base Color'])
    rn = read('rough', scale, False)
    nt.links.new(rn.outputs['Color'], b.inputs['Roughness'])
    nn = read('nor_gl', scale, False)
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nm.inputs['Strength'].default_value = 1.4
    nt.links.new(nn.outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Specular IOR Level'].default_value = 0.25
    return m


ROCK = rock_material('crust', 'rock_face_03', 30.0, (0.9, 0.82, 0.74))
CLIFF = rock_material('cliff', 'cliff_side', 22.0, (0.85, 0.78, 0.7))
ROCK_DARK = rock_material('crust_dark', 'rock_wall_10', 24.0, (0.55, 0.5, 0.47))


# --- Fragments: broken crust --------------------------------------------------

def fragment(name, size, seed, flat_top=True):
    """A slab of crust broken off: a lumpy body with a flat, eroded top (the
    old surface), fractured sides and a rough underside, displaced at three
    scales so its silhouette is never smooth."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1.0)
    rnd = random.Random(seed)
    sx, sy, sz = rnd.uniform(0.8, 1.4), rnd.uniform(0.7, 1.2), rnd.uniform(0.35, 0.6)
    off = Vector((rnd.uniform(-50, 50), rnd.uniform(-50, 50), rnd.uniform(-50, 50)))
    top = rnd.uniform(0.15, 0.3)
    for v in bm.verts:
        p = v.co.copy()
        n = noise.fractal(p * 1.3 + off, 0.55, 2.1, 5) * 0.35
        n += noise.ridged_multi_fractal(p * 3.1 + off, 0.8, 2.2, 4, 0.9, 2.0) * 0.08
        q = p * (1.0 + n)
        q = Vector((q.x * sx, q.y * sy, q.z * sz))
        if flat_top and q.z > top * sz:
            # The old surface: nearly flat, with a little relief.
            q.z = top * sz + noise.fractal(q * 4.0 + off, 0.5, 2.0, 4) * 0.02
        elif q.z < -0.1 * sz:
            # The underside hangs in ragged lobes.
            q.z -= abs(noise.fractal(q * 2.2 + off, 0.6, 2.0, 4)) * 0.45 * sz
        v.co = q * size
    # Broken: cut by fracture planes (the sides and the underside), each
    # hole closed with a new face, so the outline is angular like split
    # stone, not a pebble.
    cuts = rnd.randint(5, 8)
    for c in range(cuts):
        ang = c / cuts * math.tau + rnd.uniform(-0.3, 0.3)
        tilt = rnd.uniform(-0.55, 0.35)
        nrm = Vector((math.cos(ang), math.sin(ang), tilt)).normalized()
        reach = max(v.co.dot(nrm) for v in bm.verts)
        dist = rnd.uniform(0.62, 0.88) * reach
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        r = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=nrm * dist, plane_no=nrm, clear_outer=True)
        edges = [e for e in r['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            try:
                bmesh.ops.edgeloop_fill(bm, edges=edges)
            except Exception:
                try:
                    bmesh.ops.holes_fill(bm, edges=edges, sides=0)
                except Exception:
                    pass
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = False
    rem = ob.modifiers.new('rem', 'REMESH')
    rem.mode = 'VOXEL'
    rem.voxel_size = size * 0.018
    sub = ob.modifiers.new('sub', 'SUBSURF')
    sub.levels = sub.render_levels = 1
    tex = bpy.data.textures.new(name + '_d', 'VORONOI')
    tex.noise_scale = 0.08
    d = ob.modifiers.new('disp', 'DISPLACE')
    d.texture = tex
    d.strength = size * 0.012
    d.texture_coords = 'LOCAL'
    ob.data.materials.append(ROCK if seed % 3 else ROCK_DARK)
    return ob


FRAGS = [
    # Godot direction from the window, distance (m), size (m), turn.
    ((-0.55, -0.05, 0.83), 2600.0, 420.0, 20),
    ((0.62, 0.04, 0.78), 5200.0, 900.0, 70),
    ((-0.2, 0.2, 0.96), 14000.0, 2600.0, 140),
    ((0.35, -0.22, 0.91), 3600.0, 260.0, 200),
    ((-0.85, 0.32, 0.42), 22000.0, 5200.0, 260),
    ((0.05, -0.12, 0.99), 9000.0, 700.0, 300),
    ((0.9, 0.25, 0.35), 30000.0, 6000.0, 330),
    ((-0.35, -0.35, 0.87), 7000.0, 1400.0, 40),
]
# (The fragments are not in the view: Cradle is whole on the last night.)


# --- The cliff below the window ----------------------------------------------

def cliff():
    """The Shelf's face falling away beneath the window and curving out on
    both sides, then cut under (the slab's underside): a displaced sheet."""
    bm = bmesh.new()
    n_u, n_v = 220, 160
    verts = []
    for j in range(n_v + 1):
        row = []
        z = 60.0 - (j / n_v) ** 1.5 * 2660.0            # from above the window, down
        for i in range(n_u + 1):
            x = (i / n_u - 0.5) * 7000.0
            # Concave: the face comes forward (toward -y) to the sides, and
            # the lower face cuts back under (+y) as it goes down.
            y = 2.0 - (abs(x) / 3500.0) ** 1.6 * 120.0 + (j / n_v) ** 2 * 900.0 + max(0.0, z - 30.0) * 1.2
            # The window's own bay: the face just round it is flat and set back.
            near = max(0.0, 1.0 - math.hypot(x / 14.0, (z + 1.0) / 9.0))
            y += near * 1.5
            p = Vector((x, y, z))
            # Buttresses and gullies, then rubble-scale relief.
            y += noise.fractal(Vector((x / 380.0, z / 900.0, 3.0)), 0.6, 2.0, 5) * 90.0
            y += noise.ridged_multi_fractal(Vector((x / 90.0, z / 140.0, 7.0)), 0.8, 2.0, 4, 0.9, 2.0) * 9.0
            row.append(bm.verts.new((x, y, z)))
        verts.append(row)
    for j in range(n_v):
        for i in range(n_u):
            bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
    me = bpy.data.meshes.new('cliff')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('cliff', me)
    scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    ob.data.materials.append(CLIFF)
    return ob


cliff()


# --- The core's glow, far below -----------------------------------------------

m, nt = node_mat('core')
b = nt.nodes['Principled BSDF']
b.inputs['Base Color'].default_value = (0.02, 0.015, 0.012, 1)
ctc = nt.nodes.new('ShaderNodeTexCoord')
cracks = nt.nodes.new('ShaderNodeTexVoronoi')
cracks.feature = 'DISTANCE_TO_EDGE'
cracks.inputs['Scale'].default_value = 1 / 2500.0
nt.links.new(ctc.outputs['Object'], cracks.inputs['Vector'])
b.inputs['Roughness'].default_value = 1.0
b.inputs['Specular IOR Level'].default_value = 0.0
# A crust of dark plates on a molten body: the cracks glow hottest, the
# plates themselves dull red where they are thin (a noise), black where
# thick.
cn = nt.nodes.new('ShaderNodeTexNoise')
cn.inputs['Scale'].default_value = 1 / 6000.0
cn.inputs['Detail'].default_value = 8.0
nt.links.new(ctc.outputs['Object'], cn.inputs['Vector'])
crack = nt.nodes.new('ShaderNodeValToRGB')
crack.color_ramp.elements[0].position = 0.0
crack.color_ramp.elements[0].color = (1.0, 0.45, 0.12, 1)
crack.color_ramp.elements[1].position = 0.08
crack.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1)
nt.links.new(cracks.outputs['Distance'], crack.inputs['Fac'])
thin = nt.nodes.new('ShaderNodeValToRGB')
thin.color_ramp.elements[0].position = 0.45
thin.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1)
thin.color_ramp.elements[1].position = 0.75
thin.color_ramp.elements[1].color = (0.35, 0.06, 0.01, 1)
nt.links.new(cn.outputs['Fac'], thin.inputs['Fac'])
add = nt.nodes.new('ShaderNodeMixRGB')
add.blend_type = 'ADD'
add.inputs[0].default_value = 1.0
nt.links.new(crack.outputs['Color'], add.inputs[1])
nt.links.new(thin.outputs['Color'], add.inputs[2])
nt.links.new(add.outputs[0], b.inputs['Emission Color'])
b.inputs['Emission Strength'].default_value = 12.0
# (The core itself is below the frame: its glow is in the world, below.)


# --- The Bleed ------------------------------------------------------------------

SUNLIT = bpy.data.collections.new('sunlit')
scene.collection.children.link(SUNLIT)
for name in ('giant', 'giant_air'):
    SUNLIT.objects.link(bpy.data.objects[name])


def bleed():
    """Cradle's air streaming off its broken edge (below and to the right)
    up to the giant: a chain of overlapping soft volumes along a curve, each
    densest at its middle and nothing at its edge, so the stream has no
    surface; billows from one noise in world space run through them all."""
    a = g2b(0.35, -0.8, 0.5) * 34000.0
    c = GIANT * (GIANT_DIST - GIANT_R * 1.6) + g2b(-0.3, -1, 0) * GIANT_R * 0.25
    ctrl = a.lerp(c, 0.5) + g2b(-0.6, 0.1, 0.2) * 14000.0
    m, nt = node_mat('bleed')
    nt.nodes.remove(nt.nodes['Principled BSDF'])
    vol = nt.nodes.new('ShaderNodeVolumePrincipled')
    vol.inputs['Color'].default_value = (0.86, 0.74, 0.62, 1)
    vol.inputs['Anisotropy'].default_value = 0.78
    tc = nt.nodes.new('ShaderNodeTexCoord')
    grad = nt.nodes.new('ShaderNodeTexGradient')
    grad.gradient_type = 'SPHERICAL'
    nt.links.new(tc.outputs['Object'], grad.inputs['Vector'])
    pw = nt.nodes.new('ShaderNodeMath')
    pw.operation = 'POWER'
    pw.inputs[1].default_value = 1.6
    nt.links.new(grad.outputs['Fac'], pw.inputs[0])
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    n1 = nt.nodes.new('ShaderNodeTexNoise')
    # Drawn out along the stream: the noise squeezed across it, so it
    # reads as filaments of dust, not billows.
    # (Turn the world into the stream's frame first, then squeeze: a
    # mapping node scales before it rotates.)
    rot = nt.nodes.new('ShaderNodeMapping')
    rot.inputs['Rotation'].default_value = (c - a).to_track_quat('Z', 'Y').inverted().to_euler()
    nt.links.new(geo.outputs['Position'], rot.inputs['Vector'])
    st = nt.nodes.new('ShaderNodeMapping')
    st.inputs['Scale'].default_value = (1 / 900.0, 1 / 900.0, 1 / 9000.0)
    nt.links.new(rot.outputs['Vector'], st.inputs['Vector'])
    n1.inputs['Scale'].default_value = 1.0
    n1.inputs['Detail'].default_value = 12.0
    n1.inputs['Roughness'].default_value = 0.7
    nt.links.new(st.outputs['Vector'], n1.inputs['Vector'])
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.5
    ramp.color_ramp.elements[1].position = 0.78
    nt.links.new(n1.outputs['Fac'], ramp.inputs['Fac'])
    mul = nt.nodes.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    nt.links.new(pw.outputs['Value'], mul.inputs[0])
    nt.links.new(ramp.outputs['Color'], mul.inputs[1])
    k = nt.nodes.new('ShaderNodeMath')
    k.operation = 'MULTIPLY'
    k.inputs[1].default_value = 0.00009
    nt.links.new(mul.outputs['Value'], k.inputs[0])
    nt.links.new(k.outputs['Value'], vol.inputs['Density'])
    nt.links.new(vol.outputs['Volume'], nt.nodes['Material Output'].inputs['Volume'])
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0)
    proto = bpy.context.active_object
    proto.data.materials.append(m)
    n = 260
    for q in range(n):
        t = q / (n - 1)
        p = (1 - t) ** 2 * a + 2 * (1 - t) * t * ctrl + t * t * c
        r = 700.0 + 3600.0 * t ** 1.3
        ob = proto.copy()
        scene.collection.objects.link(ob)
        ob.location = p
        ob.scale = (r, r, r)
        SUNLIT.objects.link(ob)
    bpy.data.objects.remove(proto)


bleed()


# --- Sun, stars, camera -------------------------------------------------------

sun = bpy.data.lights.new('sun', 'SUN')
sun.energy = 3.6
sun.color = (1.0, 0.93, 0.84)
sun.angle = math.radians(0.53)
so = bpy.data.objects.new('sun', sun)
scene.collection.objects.link(so)
so.rotation_euler = (-SUN).to_track_quat('-Z', 'Y').to_euler()
# It is night where Wren is: the sun is under the Shelf's horizon. It lights
# the giant and the Bleed (high up, still in sunlight), not the cliff.
so.light_linking.receiver_collection = SUNLIT
# Giantshine: the giant's lit face as a broad, dim light on everything else.
gs = bpy.data.lights.new('giantshine', 'SUN')
gs.energy = 0.06
gs.color = (0.82, 0.86, 0.95)
gs.angle = math.radians(40)
gso = bpy.data.objects.new('giantshine', gs)
scene.collection.objects.link(gso)
gso.rotation_euler = (-GIANT).to_track_quat('-Z', 'Y').to_euler()

# The sun's disc (the lamp lights; this is what the eye sees).
bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=4600.0, location=SUN * 1.0e6 * 0.5)
disc = bpy.context.active_object
disc.scale = (0.5, 0.5, 0.5)
m, nt = node_mat('sun_disc')
nt.nodes.remove(nt.nodes['Principled BSDF'])
em = nt.nodes.new('ShaderNodeEmission')
em.inputs['Color'].default_value = (1.0, 0.95, 0.88, 1)
em.inputs['Strength'].default_value = 600.0
nt.links.new(em.outputs['Emission'], nt.nodes['Material Output'].inputs['Surface'])
disc.data.materials.append(m)
disc.visible_shadow = False
disc.visible_diffuse = False
disc.visible_glossy = False

core_l = bpy.data.lights.new('core_light', 'SUN')
core_l.energy = 0.05
core_l.color = (1.0, 0.45, 0.18)
cl = bpy.data.objects.new('core_light', core_l)
scene.collection.objects.link(cl)
cl.rotation_euler = (-g2b(0.2, -0.8, 0.56)).to_track_quat('-Z', 'Y').to_euler()

world = bpy.data.worlds.new('stars')
world.use_nodes = True
wt = world.node_tree
env = wt.nodes.new('ShaderNodeTexEnvironment')
env.image = img(os.path.join(SRC, 'nasa-starmap', 'starmap_2020_8k.exr'), False)
env.image.colorspace_settings.name = 'Linear Rec.709'
# Below, the haze over the core: a deep orange glow rising from under the
# horizon of the slab, strongest straight down toward the core.
wc = wt.nodes.new('ShaderNodeTexCoord')
sep = wt.nodes.new('ShaderNodeSeparateXYZ')
wt.links.new(wc.outputs['Generated'], sep.inputs['Vector'])
glow = wt.nodes.new('ShaderNodeMapRange')
glow.inputs['From Min'].default_value = -0.25
glow.inputs['From Max'].default_value = -1.0
glow.interpolation_type = 'SMOOTHSTEP'
wt.links.new(sep.outputs['Z'], glow.inputs['Value'])
gc = wt.nodes.new('ShaderNodeMixRGB')
gc.blend_type = 'MULTIPLY'
gc.inputs[0].default_value = 1.0
gc.inputs[2].default_value = (0.55, 0.14, 0.04, 1)
wt.links.new(glow.outputs['Result'], gc.inputs[1])
addw = wt.nodes.new('ShaderNodeMixRGB')
addw.blend_type = 'ADD'
addw.inputs[0].default_value = 1.0
wt.links.new(env.outputs['Color'], addw.inputs[1])
wt.links.new(gc.outputs[0], addw.inputs[2])
wt.links.new(env.outputs['Color'], wt.nodes['Background'].inputs['Color'])
wt.nodes['Background'].inputs['Strength'].default_value = 0.08
scene.world = world

cam_data = bpy.data.cameras.new('window')
cam_data.type = 'PANO'
try:
    cam_data.panorama_type = 'EQUIRECTANGULAR'
except AttributeError:
    cam_data.cycles.panorama_type = 'EQUIRECTANGULAR'
cam_data.clip_start = 0.5
cam_data.clip_end = 1.0e6
cam = bpy.data.objects.new('window', cam_data)
scene.collection.objects.link(cam)
cam.rotation_euler = (math.radians(90), 0, math.radians(180))
scene.camera = cam

scene.render.engine = 'CYCLES'
scene.cycles.use_auto_tile = True
scene.cycles.tile_size = 512
prefs = bpy.context.preferences.addons['cycles'].preferences
prefs.compute_device_type = 'METAL'
prefs.get_devices()
for dv in prefs.devices:
    dv.use = dv.type != 'CPU'
scene.cycles.device = 'GPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.cycles.volume_step_rate = 1.0
scene.cycles.volume_max_steps = 1024
scene.cycles.max_bounces = 6
scene.cycles.volume_bounces = 1
scene.render.resolution_x = WIDTH
scene.render.resolution_y = WIDTH // 2
scene.render.resolution_percentage = 100
# Only the half of the panorama the window can see (u 0.2..0.8).
scene.render.use_border = True
scene.render.use_crop_to_border = False
scene.render.border_min_x, scene.render.border_max_x = 0.2, 0.8
scene.render.border_min_y, scene.render.border_max_y = 0.0, 1.0
scene.view_settings.view_transform = 'Standard'
scene.view_settings.look = 'None'
scene.render.image_settings.file_format = 'OPEN_EXR'
scene.render.image_settings.color_depth = '16'
os.makedirs(os.path.join(ROOT, 'build', 'vista'), exist_ok=True)
exr = os.path.join(ROOT, 'build', 'vista', os.path.basename(OUT).rsplit('.', 1)[0] + '.exr')
scene.render.filepath = exr
bpy.ops.render.render(write_still=True)

# Encode for the game: (L / VMAX) ** (1 / VGAMMA), 8 bits.
import numpy as np
im = bpy.data.images.load(exr)
px = np.empty(len(im.pixels), dtype=np.float32)
im.pixels.foreach_get(px)
px = px.reshape(-1, 4)
lum = px[:, :3]
print('vista range: median', float(np.median(lum)), 'p99', float(np.percentile(lum, 99)), 'max', float(lum.max()))
px[:, :3] = np.clip(lum / VMAX, 0, 1) ** (1 / VGAMMA)
px[:, 3] = 1.0
# Only the rendered band (u 0.2..0.8) is kept: the sky shader maps it back
# (vista.gdshader's u0, u1).
W, H = im.size[0], im.size[1]
u0, u1 = int(round(W * 0.2)), int(round(W * 0.8))
px = np.ascontiguousarray(px.reshape(H, W, 4)[:, u0:u1, :])
out = bpy.data.images.new('vista', u1 - u0, H)
out.pixels.foreach_set(px.ravel())
out.filepath_raw = OUT
out.file_format = 'PNG'
out.save()
print('vista:', OUT, im.size[0], im.size[1])

# A preview for looking at it: the window's half, as the eye would see it
# (exposure 1, plain sRGB), saved beside the output.
if '--preview' in args or True:
    h, w = im.size[1], im.size[0]
    lin = np.empty(len(im.pixels), dtype=np.float32)
    im.pixels.foreach_get(lin)
    lin = lin.reshape(h, w, 4)[:, int(w * 0.2):int(w * 0.8), :3]
    s = np.clip(lin, 0, None)
    s = s * 3.0
    s = s / (1.0 + s * 0.15)
    s = np.where(s <= 0.0031308, s * 12.92, 1.055 * np.power(s, 1 / 2.4) - 0.055)
    pv = np.ones((s.shape[0], s.shape[1], 4), dtype=np.float32)
    pv[..., :3] = np.clip(s, 0, 1)
    prev = bpy.data.images.new('preview', s.shape[1], s.shape[0])
    prev.pixels.foreach_set(pv.ravel())
    prev.filepath_raw = os.path.join(ROOT, 'build', 'vista', os.path.basename(OUT).rsplit('.', 1)[0] + '_preview.jpg')
    prev.file_format = 'JPEG'
    prev.save()
