"""The Kestrel's hull, painted: one UV atlas baked in Cycles for all her
big pieces, so she wears a flown ship's surface (panel tones, grime in
the seams, streaks running aft, worn edges down to bare metal, a scorched
belly, heat tint on the bells, an anti-glare panel ahead of the canopy)
instead of a scan projected across her.

    blender -b --factory-startup --python art/godot/kestrel_bake.py -- \\
        game/art/ship-kestrel.glb <size> [unity_dir]

Reads the hull that art/godot/ships.py exports, unwraps it, bakes at
<size> (4096 for the source), and writes:
- the same glb with UVs (material names unchanged, plain materials: the
  game puts its own on by name; scripts/reach/kestrel_hull.gd),
- game/art/kestrel/hull_{albedo,orm,normal}.png at 2048 for the game
  (ORM: R occlusion, G roughness, B metal),
- with unity_dir, the same at <size> as an HDRP set:
  Kestrel_{BaseColor,Mask,Normal}.png (mask: R metal, G occlusion,
  A smoothness); Tools/blender/glb_to_fbx.py there turns the glb into
  its Kestrel.fbx.

The paint is baked neutral (0.8 linear) so a livery tints it: its colour
in linear over 0.8. Recipe colours are linear, as the shader sees them. Normals are
OpenGL (Y up), as Godot and Unity read them. Scans: ambientCG (CC0).
"""
import math
import os
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index('--') + 1:]
GLB = os.path.abspath(args[0])
SIZE = int(args[1]) if len(args) > 1 else 4096
UNITY = os.path.abspath(args[2]) if len(args) > 2 else None
GAME = os.environ.get('PZ_GAME', os.path.dirname(os.path.dirname(GLB)))   # game/
OUT = os.environ.get('PZ_BAKE_OUT', os.path.join(GAME, 'art', 'kestrel'))
SHIP = 2048

# Everything but the glass and the pitot goes on the atlas.
ATLAS = ('fuselage', 'pod_L', 'pod_R', 'wing_L', 'wing_R', 'canopy_frame')


def scan(sid, kind):
    for p in (f'{GAME}/assets/materials/{sid}/{sid}_2K-JPG_{kind}.jpg', f'{GAME}/art/tex/{sid}/{sid}_2K-JPG_{kind}.jpg'):
        if os.path.exists(p):
            img = bpy.data.images.load(p, check_existing=True)
            img.colorspace_settings.name = 'sRGB' if kind == 'Color' else 'Non-Color'
            return img
    raise FileNotFoundError(f'{sid} {kind}')


# --- the scene ------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
parts = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.split('.')[0] in ATLAS]
assert len(parts) == len(ATLAS), [o.name for o in parts]
print('[bake] parts', [o.name for o in parts], sum(len(o.data.polygons) for o in parts), 'faces')

sc = bpy.context.scene
sc.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
try:
    prefs.compute_device_type = 'METAL'
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    sc.cycles.device = 'GPU'
except Exception as e:  # noqa: BLE001
    print('[bake] CPU:', e)
sc.cycles.use_denoising = False
if sc.world is None:
    sc.world = bpy.data.worlds.new('world')
sc.world.light_settings.distance = 0.6

# --- one atlas ------------------------------------------------------------

bpy.ops.object.select_all(action='DESELECT')
for o in parts:
    o.select_set(True)
    if not o.data.uv_layers:
        o.data.uv_layers.new(name='UVMap')
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(52), island_margin=0.0, area_weight=0.0,
                         correct_aspect=True, scale_to_bounds=False)
bpy.ops.uv.pack_islands(rotate=True, margin=0.0025)
bpy.ops.object.mode_set(mode='OBJECT')


def image(name, data):
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=False, float_buffer=False)
    img.colorspace_settings.name = 'Non-Color' if data else 'sRGB'
    return img


AO = image('ao', True)
TARGET = {}


# --- the paint, by material -----------------------------------------------

class G:
    """A little node builder over one material's tree."""

    def __init__(self, mat):
        mat.use_nodes = True
        self.t = mat.node_tree
        self.t.nodes.clear()
        self.n = self.t.nodes
        self.l = self.t.links
        geo = self.node('ShaderNodeNewGeometry')
        self.pos = geo.outputs['Position']
        self.nrm = geo.outputs['Normal']
        self.point = geo.outputs['Pointiness']
        sep = self.node('ShaderNodeSeparateXYZ')
        self.link(self.pos, sep.inputs[0])
        self.x, self.y, self.z = sep.outputs
        sn = self.node('ShaderNodeSeparateXYZ')
        self.link(self.nrm, sn.inputs[0])
        self.nz = sn.outputs[2]
        uv = self.node('ShaderNodeUVMap')
        uv.uv_map = 'UVMap'
        self.ao_node = self.node('ShaderNodeTexImage')
        self.ao_node.image = AO
        self.link(uv.outputs[0], self.ao_node.inputs[0])
        self.ao = self.ao_node.outputs[0]
        # The paint's own panel tone and the re-entry scorch (ships.py
        # _weather), stored squared.
        attrs = [a.name for a in mat_owner_attrs()]
        if attrs:
            ca = self.node('ShaderNodeVertexColor')
            ca.layer_name = attrs[0]
            gm = self.node('ShaderNodeGamma')
            self.link(ca.outputs[0], gm.inputs[0])
            gm.inputs[1].default_value = 0.5
            self.vc = gm.outputs[0]
        else:
            self.vc = self.rgb((1, 1, 1))
        self.target = self.node('ShaderNodeTexImage')
        self.out = self.node('ShaderNodeOutputMaterial')
        self.emit = self.node('ShaderNodeEmission')
        self.bsdf = self.node('ShaderNodeBsdfPrincipled')
        self.bump = self.node('ShaderNodeBump')
        self.bump.inputs['Distance'].default_value = 0.0015
        self.link(self.bump.outputs[0], self.bsdf.inputs['Normal'])
        self.t.nodes.active = self.target

    def node(self, kind, **kw):
        nd = self.n.new(kind)
        for k, v in kw.items():
            setattr(nd, k, v)
        return nd

    def link(self, a, b):
        self.l.new(a, b)

    def val(self, v):
        nd = self.node('ShaderNodeValue')
        nd.outputs[0].default_value = v
        return nd.outputs[0]

    def rgb(self, c):
        nd = self.node('ShaderNodeRGB')
        nd.outputs[0].default_value = (*c, 1.0)
        return nd.outputs[0]

    def _in(self, sock, v):
        if isinstance(v, (int, float)):
            sock.default_value = v
        elif isinstance(v, tuple):
            sock.default_value = (*v, 1.0) if len(sock.default_value) == 4 else v
        else:
            self.link(v, sock)

    def math(self, op, a, b=0.0, clamp=False):
        nd = self.node('ShaderNodeMath', operation=op, use_clamp=clamp)
        self._in(nd.inputs[0], a)
        self._in(nd.inputs[1], b)
        return nd.outputs[0]

    def ramp(self, v, a, b, lo=0.0, hi=1.0, smooth=True):
        """Map v from [a, b] to [lo, hi], clamped, smoothstepped."""
        nd = self.node('ShaderNodeMapRange', interpolation_type='SMOOTHSTEP' if smooth else 'LINEAR', clamp=True)
        self._in(nd.inputs['Value'], v)
        nd.inputs['From Min'].default_value = a
        nd.inputs['From Max'].default_value = b
        nd.inputs['To Min'].default_value = lo
        nd.inputs['To Max'].default_value = hi
        return nd.outputs[0]

    def mix(self, a, b, f, blend='MIX'):
        nd = self.node('ShaderNodeMix', data_type='RGBA', blend_type=blend, clamp_result=True)
        ins = {s.identifier: s for s in nd.inputs}
        self._in(ins['Factor_Float'], f)
        self._in(ins['A_Color'], a)
        self._in(ins['B_Color'], b)
        return next(s for s in nd.outputs if s.identifier == 'Result_Color')

    def noise(self, scale, detail=6.0, stretch=(1, 1, 1), rough=0.55, w=0.0):
        mp = self.node('ShaderNodeMapping')
        self.link(self.pos, mp.inputs['Vector'])
        mp.inputs['Scale'].default_value = stretch
        mp.inputs['Location'].default_value = (w * 17.3, w * 5.1, w * 9.7)
        nz = self.node('ShaderNodeTexNoise')
        self.link(mp.outputs[0], nz.inputs['Vector'])
        nz.inputs['Scale'].default_value = scale
        nz.inputs['Detail'].default_value = detail
        nz.inputs['Roughness'].default_value = rough
        return nz.outputs['Fac']

    def scan(self, sid, kind, per_m):
        mp = self.node('ShaderNodeMapping')
        self.link(self.pos, mp.inputs['Vector'])
        mp.inputs['Scale'].default_value = (per_m, per_m, per_m)
        tx = self.node('ShaderNodeTexImage', projection='BOX', projection_blend=0.3)
        tx.image = scan(sid, kind)
        self.link(mp.outputs[0], tx.inputs[0])
        return tx.outputs[0]

    def lum(self, c):
        nd = self.node('ShaderNodeRGBToBW')
        self._in(nd.inputs[0], c)
        return nd.outputs[0]

    def finish(self, albedo, rough, metal, height):
        self.albedo, self.rough, self.metal = albedo, rough, metal
        self._in(self.bsdf.inputs['Base Color'], albedo)
        self._in(self.bump.inputs['Height'], height)


_current = {}


def mat_owner_attrs():
    o = _current['obj']
    return list(o.data.color_attributes)


def common(g):
    """What every outside surface shares: grime in what the sky can't
    reach, streaks the airflow and rain drew aft and down, worn edges."""
    grime = g.math('MULTIPLY', g.ramp(g.ao, 0.97, 0.45), g.ramp(g.noise(2.6, 4, w=1), 0.3, 0.7, 0.45, 1.0))
    aft = g.ramp(g.noise(9.0, 5, stretch=(16, 0.5, 16), w=2), 0.5, 0.72)
    drip = g.ramp(g.noise(7.0, 5, stretch=(18, 18, 0.7), w=3), 0.52, 0.74)
    streak = g.math('MULTIPLY', g.math('MAXIMUM', aft, g.math('MULTIPLY', drip, 0.7)), g.ramp(g.noise(1.2, 2, w=4), 0.35, 0.65))
    edge = g.ramp(g.point, 0.545, 0.62)
    chip = g.ramp(g.noise(30.0, 8, rough=0.7, w=5), 0.58, 0.7)
    wear = g.math('MULTIPLY', g.math('MULTIPLY', edge, chip), 0.85, clamp=True)
    return grime, streak, wear


def paint(g, base=(0.8, 0.8, 0.79), anti_glare=False):
    grime, streak, wear = common(g)
    # Panel to panel the paint differs a little (batches, touch-ups), not
    # light and dark: at 0.55 she read as a checkerboard.
    c = g.mix(g.rgb(base), g.vc, 0.18, 'MULTIPLY')
    var = g.ramp(g.lum(g.scan('Plastic013A', 'Color', 0.9)), 0.15, 0.75, 0.9, 1.06, smooth=False)
    c = g.mix(c, var, 1.0, 'MULTIPLY')
    c = g.mix(c, g.rgb((0.4, 0.35, 0.29)), g.math('MULTIPLY', grime, 0.8), 'MULTIPLY')
    c = g.mix(c, g.rgb((0.5, 0.47, 0.42)), g.math('MULTIPLY', streak, 0.7), 'MULTIPLY')
    rough = g.math('ADD', 0.36, g.math('ADD', g.math('MULTIPLY', grime, 0.28), g.math('MULTIPLY', streak, 0.12)))
    rough = g.math('ADD', rough, g.ramp(g.lum(g.scan('Plastic013A', 'Roughness', 0.9)), 0.3, 0.8, -0.05, 0.06, smooth=False))
    if anti_glare:
        # Matte black on top of the nose ahead of the canopy, so the sun
        # off her paint does not blind the pilot.
        half_w = g.math('ADD', 0.55, g.math('MULTIPLY', g.math('SUBTRACT', g.y, 6.0), -0.12))
        inside = g.math('MULTIPLY', g.ramp(g.math('SUBTRACT', half_w, g.math('ABSOLUTE', g.x)), -0.01, 0.01),
                        g.math('MULTIPLY', g.ramp(g.y, 5.85, 5.95), g.ramp(g.y, 9.0, 8.9)))
        inside = g.math('MULTIPLY', inside, g.ramp(g.nz, 0.35, 0.5))
        c = g.mix(c, g.rgb((0.014, 0.015, 0.016)), inside)
        rough = g.mix(rough, g.val(0.82), inside)
        rough = g.lum(rough)
    # Bare metal where the edges wore through.
    c = g.mix(c, g.rgb((0.62, 0.62, 0.63)), wear)
    rough = g.math('ADD', g.math('MULTIPLY', rough, g.math('SUBTRACT', 1.0, wear)), g.math('MULTIPLY', wear, 0.3))
    peel = g.math('MULTIPLY', g.noise(380.0, 2, w=6), 0.15)
    g.finish(c, rough, wear, g.math('SUBTRACT', peel, g.math('MULTIPLY', wear, 0.5)))


def heat_tile(g):
    grime, streak, wear = common(g)
    col = g.scan('HeatTile001', 'Color', 0.78)
    c = g.mix(col, g.vc, 1.0, 'MULTIPLY')
    soot = g.math('MULTIPLY', g.ramp(g.y, -4.5, -8.8), 0.6)
    c = g.mix(c, g.rgb((0.2, 0.18, 0.16)), g.math('MAXIMUM', soot, g.math('MULTIPLY', grime, 0.5)), 'MULTIPLY')
    c = g.mix(c, g.rgb((0.6, 0.56, 0.5)), g.math('MULTIPLY', streak, 0.5), 'MULTIPLY')
    rough = g.math('ADD', g.math('MULTIPLY', g.lum(g.scan('HeatTile001', 'Roughness', 0.78)), 0.5), 0.45)
    # The grout between the tiles is the scan's dark lines: let it sink.
    height = g.ramp(g.lum(col), 0.08, 0.35)
    g.finish(c, rough, 0.0, height)


def dark_metal(g, tint=(0.36, 0.36, 0.38), rough0=0.42):
    grime, streak, wear = common(g)
    col = g.scan('Metal027', 'Color', 1.6)
    c = g.mix(col, g.rgb(tint), 1.0, 'MULTIPLY')
    c = g.mix(c, g.rgb((0.5, 0.45, 0.4)), g.math('MULTIPLY', grime, 0.7), 'MULTIPLY')
    rough = g.math('ADD', rough0, g.math('ADD', g.math('MULTIPLY', g.lum(g.scan('Metal027', 'Roughness', 1.6)), 0.25), g.math('MULTIPLY', grime, 0.2)))
    g.finish(c, rough, 1.0, g.math('MULTIPLY', g.noise(120.0, 3, w=7), 0.1))


def nozzle(g):
    """Bells heat-tinted as real ones are: straw and violet near the
    throat, bronze, then soot dark at the lip."""
    col = g.scan('Metal027', 'Color', 1.4)
    # Main bell from y -7.4 to -9.0, the pods' from about -4.3 to -5.6.
    main = g.ramp(g.y, -9.05, -7.3, smooth=False)
    pod = g.ramp(g.y, -5.7, -4.2, smooth=False)
    t = g.math('MAXIMUM', g.math('MULTIPLY', main, g.ramp(g.math('ABSOLUTE', g.x), 1.0, 0.95)), g.math('MULTIPLY', pod, g.ramp(g.math('ABSOLUTE', g.x), 0.9, 1.05)))
    rp = g.node('ShaderNodeValToRGB')
    g.link(t, rp.inputs[0])
    el = rp.color_ramp.elements
    el[0].position, el[0].color = 0.0, (0.022, 0.02, 0.019, 1)
    el[1].position, el[1].color = 1.0, (0.26, 0.24, 0.4, 1)
    for p, c in ((0.3, (0.18, 0.14, 0.1)), (0.55, (0.5, 0.36, 0.2)), (0.8, (0.55, 0.48, 0.3))):
        e = el.new(p)
        e.color = (*c, 1)
    c = g.mix(col, rp.outputs[0], 1.0, 'MULTIPLY')
    c = g.mix(c, rp.outputs[0], 0.5)
    rough = g.math('ADD', 0.34, g.math('MULTIPLY', g.math('SUBTRACT', 1.0, t), 0.3))
    g.finish(c, rough, 1.0, g.math('MULTIPLY', g.noise(200.0, 2, w=8), 0.06))


def rcc(g):
    grime, streak, wear = common(g)
    weave = g.noise(70.0, 3, stretch=(1, 4, 1), w=9)
    c = g.mix(g.rgb((0.028, 0.028, 0.03)), g.rgb((0.05, 0.048, 0.046)), weave)
    c = g.mix(c, g.vc, 0.6, 'MULTIPLY')
    rough = g.math('ADD', 0.5, g.math('MULTIPLY', weave, 0.15))
    g.finish(c, rough, 0.0, g.math('MULTIPLY', weave, 0.2))


def seam(g):
    grime, streak, wear = common(g)
    c = g.mix(g.rgb((0.42, 0.42, 0.42)), g.vc, 0.55, 'MULTIPLY')
    c = g.mix(c, g.rgb((0.35, 0.32, 0.28)), g.math('ADD', 0.4, g.math('MULTIPLY', grime, 0.6)), 'MULTIPLY')
    g.finish(c, 0.62, 0.0, 0.0)


def foil(g, tint=(0.8, 0.84, 0.92)):
    col = g.scan('Foil002', 'Color', 1.1)
    c = g.mix(col, g.rgb(tint), 1.0, 'MULTIPLY')
    rough = g.math('MULTIPLY', g.lum(g.scan('Foil002', 'Roughness', 1.1)), 0.75)
    g.finish(c, rough, 1.0, g.math('MULTIPLY', g.lum(col), 1.2))


def hazard(g):
    """Yellow and black diagonal bands, worn."""
    grime, streak, wear = common(g)
    band = g.ramp(g.math('SINE', g.math('MULTIPLY', g.math('ADD', g.x, g.math('ADD', g.y, g.z)), 18.0)), -0.08, 0.08)
    c = g.mix(g.rgb((0.012, 0.012, 0.012)), g.rgb((0.8, 0.5, 0.03)), band)
    c = g.mix(c, g.rgb((0.45, 0.4, 0.33)), g.math('MULTIPLY', grime, 0.6), 'MULTIPLY')
    c = g.mix(c, g.rgb((0.6, 0.6, 0.6)), wear)
    g.finish(c, g.math('ADD', 0.45, g.math('MULTIPLY', grime, 0.3)), wear, g.math('MULTIPLY', wear, -0.4))


def radiator(g):
    """White radiator panels, the fins' shadows in them."""
    paint(g, base=(0.86, 0.87, 0.87))


RECIPES = {
    'hazard': hazard,
    'radiator': radiator,
    'engine': lambda g: dark_metal(g, (0.3, 0.29, 0.28)),
    'metal': lambda g: dark_metal(g, (0.78, 0.78, 0.77), 0.28),
    'pipe_steel': lambda g: dark_metal(g, (0.62, 0.62, 0.62), 0.32),
    'mli_gold': lambda g: foil(g, (1.0, 0.7, 0.28)),
    'paint_grey': lambda g: paint(g, anti_glare=True),
    'paint_dark': paint,
    'cockpit_paint': lambda g: paint(g, base=(0.05, 0.052, 0.055)),
    'heat_tile': heat_tile,
    'rcc': rcc,
    'hull_seam': seam,
    'mli_silver': foil,
    'nozzle': nozzle,
    'metal_dark': dark_metal,
}

graphs = {}
for o in parts:
    _current['obj'] = o
    for slot in o.material_slots:
        m = slot.material
        if m is None or m.name in graphs:
            continue
        key = m.name.split('.')[0]
        g = G(m)
        RECIPES.get(key, paint)(g)
        graphs[m.name] = g
print('[bake] materials', sorted(graphs))


def bake(kind, img, samples, socket=None, normal=False):
    for g in graphs.values():
        g.target.image = img
        # Not read while it is being written.
        g.ao_node.image = None if img is AO else AO
        for lk in list(g.out.inputs['Surface'].links):
            g.l.remove(lk)
        if normal or kind == 'AO':
            g.link(g.bsdf.outputs[0], g.out.inputs['Surface'])
        else:
            for lk in list(g.emit.inputs['Color'].links):
                g.l.remove(lk)
            s = getattr(g, socket)
            if isinstance(s, (int, float)):
                g.emit.inputs['Color'].default_value = (s, s, s, 1)
            else:
                g.link(s, g.emit.inputs['Color'])
            g.link(g.emit.outputs[0], g.out.inputs['Surface'])
    sc.cycles.samples = samples
    bk = sc.render.bake
    bk.margin = max(4, SIZE // 256)
    bk.margin_type = 'EXTEND'
    bk.use_clear = True
    bk.target = 'IMAGE_TEXTURES'
    if normal:
        bk.normal_space = 'TANGENT'
        bk.normal_r, bk.normal_g, bk.normal_b = 'POS_X', 'POS_Y', 'POS_Z'
    import time
    t0 = time.time()
    bpy.ops.object.bake(type=kind, use_clear=True, margin=bk.margin)
    print(f'[bake] {img.name} {kind} {time.time() - t0:.1f}s')


bake('AO', AO, 96)
ALB = image('albedo', False)
bake('EMIT', ALB, 4, 'albedo')
RGH = image('rough', True)
bake('EMIT', RGH, 2, 'rough')
MET = image('metal', True)
bake('EMIT', MET, 2, 'metal')
NRM = image('normal', True)
bake('NORMAL', NRM, 4, normal=True)


# --- the files --------------------------------------------------------------

def px(img):
    a = np.empty(SIZE * SIZE * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(SIZE, SIZE, 4)


def save(arr, path, size, data):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=arr.shape[2] == 4 and data == 'rgba')
    img.colorspace_settings.name = 'Non-Color' if data else 'sRGB'
    img.pixels.foreach_set(arr.astype(np.float32).ravel())
    if size != w:
        img.scale(size, size)
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    print('[bake] wrote', path, size)


ao, rough, metal = px(AO)[..., 0], px(RGH)[..., 0], px(MET)[..., 0]
alb, nrm = px(ALB), px(NRM)
ones = np.ones_like(ao)
os.makedirs(OUT, exist_ok=True)
save(alb, f'{OUT}/hull_albedo.png', SHIP, False)
save(np.stack([ao, rough, metal, ones], -1), f'{OUT}/hull_orm.png', SHIP, True)
save(nrm, f'{OUT}/hull_normal.png', SHIP, True)
if UNITY:
    os.makedirs(UNITY, exist_ok=True)
    save(alb, f'{UNITY}/Kestrel_BaseColor.png', SIZE, False)
    save(np.stack([metal, ao, ones * 0.0, 1.0 - rough], -1), f'{UNITY}/Kestrel_Mask.png', SIZE, 'rgba')
    save(nrm, f'{UNITY}/Kestrel_Normal.png', SIZE, True)

# Plain materials, by name, for the export: the game skins her itself.
for g in graphs.values():
    g.t.nodes.clear()
    o = g.t.nodes.new('ShaderNodeOutputMaterial')
    b = g.t.nodes.new('ShaderNodeBsdfPrincipled')
    g.t.links.new(b.outputs[0], o.inputs['Surface'])
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=GLB, export_format='GLB', export_yup=True, export_apply=True,
                          export_cameras=False, export_lights=False, export_extras=False, export_animations=False,
                          export_vertex_color='ACTIVE', export_tangents=True, export_image_format='NONE')
print('[bake] wrote', GLB)
