"""The shared kit for a path-traced, light-mapped set (Blender, Cycles).

What art/godot/wren_room.py does inline, as functions, for the sets after
it (art/godot/lift_car.py): scanned materials (Poly Haven and ambientCG),
world-scale UV boxes, Poly Haven props stood on the floor, lamps, the light
map (one shared second UV set, objects packed by hand, a Cycles diffuse
bake, fireflies filtered, encoded (L / max) ** (1 / gamma) for
game/shaders/home/baked.gdshader), and the GLB with its textures beside it.

Use from a script run as  blender -b --factory-startup --python <script> -- <out> [--quick]
"""
import math
import os
import sys
import zipfile

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PH = os.path.join(ROOT, 'art', 'sources', 'polyhaven')
PHT = os.path.join(ROOT, 'art', 'sources', 'polyhaven-tex')
ACG = os.path.join(ROOT, 'art', 'sources', 'ambientcg')
ACG_OUT = os.path.join(ROOT, 'build', 'ambientcg')

scene = None


def setup():
    global scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    return scene


# --- Materials ---------------------------------------------------------------

def tex_node(nt, path, colour):
    n = nt.nodes.new('ShaderNodeTexImage')
    n.image = bpy.data.images.load(path, check_existing=True)
    if not colour:
        n.image.colorspace_settings.name = 'Non-Color'
    return n


def _tinted(img, name, tint):
    import numpy as np
    out = img.copy()
    out.name = f'{name}_diff'
    px = np.empty(len(img.pixels), dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    lin = px[:, :3] ** 2.2 * np.array(tint, dtype=np.float32)
    px[:, :3] = np.clip(lin, 0, 1) ** (1 / 2.2)
    out.pixels.foreach_set(px.ravel())
    out.update()
    return out


def _principled(name, diff, rough=None, normal=None, metal=None, tint=None, metal_k=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    d = tex_node(nt, diff, True)
    if tint:
        d.image = _tinted(d.image, name, tint)
    nt.links.new(d.outputs['Color'], bsdf.inputs['Base Color'])
    if rough:
        nt.links.new(tex_node(nt, rough, False).outputs['Color'], bsdf.inputs['Roughness'])
    if metal:
        mn = tex_node(nt, metal, False)
        if metal_k != 1.0:
            mul = nt.nodes.new('ShaderNodeMath')
            mul.operation = 'MULTIPLY'
            mul.inputs[1].default_value = metal_k
            nt.links.new(mn.outputs['Color'], mul.inputs[0])
            nt.links.new(mul.outputs['Value'], bsdf.inputs['Metallic'])
        else:
            nt.links.new(mn.outputs['Color'], bsdf.inputs['Metallic'])
    if normal:
        nn = tex_node(nt, normal, False)
        nm = nt.nodes.new('ShaderNodeNormalMap')
        nt.links.new(nn.outputs['Color'], nm.inputs['Color'])
        nt.links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    return m


def scan_material(name, tid, tint=None):
    """A Principled material from a Poly Haven texture set (diff, rough,
    nor_gl) in art/sources/polyhaven-tex/<tid>."""
    folder = os.path.join(PHT, tid)
    pick = lambda kind: next((os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f'_{kind}_' in f), None)
    return _principled(name, pick('diff'), pick('rough'), pick('nor_gl'), tint=tint)


def acg_material(name, aid, tint=None, metal_k=1.0):
    """A Principled material from an ambientCG set (art/sources/ambientcg/
    <aid>.zip), unpacked once into build/ambientcg/<aid>/ (its own folder:
    downloaded data)."""
    folder = os.path.join(ACG_OUT, aid)
    if not os.path.isdir(folder):
        os.makedirs(folder, exist_ok=True)
        with zipfile.ZipFile(os.path.join(ACG, aid + '.zip')) as z:
            for n in z.namelist():
                if n.lower().endswith('.jpg') and '/' not in n and '..' not in n:
                    z.extract(n, folder)
    pick = lambda kind: next((os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.endswith(f'_{kind}.jpg')), None)
    return _principled(name, pick('Color'), pick('Roughness'), pick('NormalGL'), pick('Metalness'), tint=tint, metal_k=metal_k)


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


def cylinder(name, at, radius, z0, z1, mat, segments=24, tile=1.0):
    """An upright cylinder (no caps), UVs round and up at world scale."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    ring = lambda z: [bm.verts.new((at[0] + radius * math.cos(2 * math.pi * i / segments),
                                    at[1] + radius * math.sin(2 * math.pi * i / segments), z)) for i in range(segments)]
    a, b = ring(z0), ring(z1)
    circ = 2 * math.pi * radius
    for i in range(segments):
        j = (i + 1) % segments
        f = bm.faces.new([a[i], a[j], b[j], b[i]])
        for loop, (s, t) in zip(f.loops, [(i, z0), (i + 1, z0), (i + 1, z1), (i, z1)]):
            loop[uv].uv = (s / segments * circ / tile, t / tile)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def top(ob):
    return max((ob.matrix_world @ Vector(c)).z for c in ob.bound_box)


def prop(mid, at, rot=0.0, tris=None, scale=1.0, on=None, name=None):
    """Import a Poly Haven model, join it, decimate it to `tris`, stand its
    base at `at` (x, y[, z]) turned `rot` degrees about up."""
    folder = os.path.join(PH, mid)
    gltf = next(f for f in os.listdir(folder) if f.endswith('.gltf'))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, gltf))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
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
    ob.name = name or mid
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris and n > tris:
        # glTF splits vertices at every UV seam, and a photoscan is nearly
        # all seams: unwelded, the decimator keeps each split as a border
        # and stalls (66k triangles came down only to 26k). UVs live on the
        # face corners, so welding loses nothing.
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
        bm.to_mesh(ob.data)
        bm.free()
        d = ob.modifiers.new('dec', 'DECIMATE')
        d.ratio = tris / n
        bpy.ops.object.modifier_apply(modifier='dec')
    bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
    hi = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    base = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for v in ob.data.vertices:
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
    ob['scan'] = True
    return ob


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
        d.angle = kw.get('angle', math.radians(0.6))
    ob = bpy.data.objects.new(name, d)
    scene.collection.objects.link(ob)
    ob.location = at
    if aim is not None:
        ob.rotation_euler = Vector(aim).to_track_quat('-Z', 'Y').to_euler()
    return ob


# --- The light map ------------------------------------------------------------

def pack_objects(obs, margin=0.003):
    """Each object's light-map layout is one rectangle, sized so a square
    metre gets the same texels everywhere, shelf-packed into the map and
    scaled to fill it. (Blender's own island packer runs as a job, and in
    the background it never runs.)"""
    rects = []
    for ob in obs:
        me = ob.data
        d = me.uv_layers['lm'].data
        uv = [0.0] * (2 * len(d))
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


def lm_unwrap(baked):
    """The second UV set ('lm') for each baked object: unwrapped (boxes) or
    copied (scans), then packed into one square."""
    bpy.ops.object.select_all(action='DESELECT')
    for ob in baked:
        me = ob.data
        if 'lm' not in me.uv_layers:
            me.uv_layers.new(name='lm')
        if ob.get('scan', len(me.polygons) > 200 and not ob.get('unwrap')):
            src, dst = me.uv_layers[0].data, me.uv_layers['lm'].data
            for i in range(len(dst)):
                dst[i].uv = src[i].uv
    for ob in baked:
        if ob.get('scan', len(ob.data.polygons) > 200 and not ob.get('unwrap')):
            continue
        ob.data.uv_layers['lm'].active = True
        bpy.ops.object.select_all(action='DESELECT')
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.02, area_weight=1.0, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode='OBJECT')
    pack_objects(baked)
    for ob in baked:
        ob.data.uv_layers[0].active = True
        ob.data.uv_layers[0].active_render = True



def light_map(baked, image_name, size, samples, out_png, lm_max=24.0, gamma=3.0):
    """Unwrap (boxes) or copy (scans) each baked object's second UV set,
    pack them, bake direct and indirect diffuse light in Cycles on the GPU
    (tiled, so the machine stays usable), filter fireflies, encode, save."""
    import numpy as np
    lm_unwrap(baked)
    lm = bpy.data.images.new(image_name, size, size, float_buffer=True)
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
    bpy.ops.object.select_all(action='DESELECT')
    for ob in baked:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = baked[0]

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
    scene.cycles.samples = samples
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 4
    scene.render.bake.margin = 6
    for ob in baked:
        ob.data.uv_layers['lm'].active = True
    # A diffuse bake of a metal records nothing (metal has no diffuse), so a
    # scanned plate's bare-metal patches would come out as holes in the
    # light. The light map is the light arriving, whatever the surface:
    # metals are baked as if painted, then put back.
    metals = []
    for m in {slot.material for ob in baked for slot in ob.material_slots if slot.material and slot.material.node_tree}:
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                inp = n.inputs['Metallic']
                links = [(l.from_socket, l) for l in inp.links]
                metals.append((m, inp, inp.default_value, [fs for fs, _ in links]))
                for _, l in links:
                    m.node_tree.links.remove(l)
                inp.default_value = 0.0
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'}, margin=6, use_clear=True)
    for m, inp, v, froms in metals:
        inp.default_value = v
        for fs in froms:
            m.node_tree.links.new(fs, inp)
    for ob in baked:
        ob.data.uv_layers[0].active = True

    px = np.empty(len(lm.pixels), dtype=np.float32)
    lm.pixels.foreach_get(px)
    a = px.reshape(size, size, 4).copy()
    lum = a[..., :3].mean(axis=2)
    k = np.pad(lum, 1, mode='edge')
    med = np.median(np.stack([k[i:i + size, j:j + size] for i in range(3) for j in range(3)]), axis=0)
    hot = (lum > med * 2.5 + 0.02) & (med > 0.0)
    a[..., :3] *= np.where(hot, med / np.maximum(lum, 1e-6), 1.0)[..., None]
    print('fireflies', int(hot.sum()))
    k = np.pad(a[..., :3], ((1, 1), (1, 1), (0, 0)), mode='edge')
    a[..., :3] = a[..., :3] * 0.4 + 0.6 * sum(k[i:i + size, j:j + size] for i in range(3) for j in range(3)) / 9.0
    a[..., :3] = np.clip(a[..., :3] / lm_max, 0.0, 1.0) ** (1.0 / gamma)
    a[..., 3] = 1.0
    out = bpy.data.images.new(image_name + '_png', size, size)
    out.pixels.foreach_set(a.ravel())
    print('lightmap range', float(np.percentile(px[0::4], 50)), float(np.max(px[0::4])))
    out.filepath_raw = out_png
    out.file_format = 'PNG'
    out.save()
    for m in bpy.data.materials:
        if m.node_tree:
            for nm in ('LM', 'LMUV'):
                n = m.node_tree.nodes.get(nm)
                if n:
                    m.node_tree.nodes.remove(n)


def prepare_meshes(skip=()):
    """Every mesh its own data, scale applied (the light map's texel
    density is measured in the world)."""
    meshes = [o for o in scene.objects if o.type == 'MESH' and o.name not in skip]
    bpy.ops.object.select_all(action='DESELECT')
    for ob in meshes:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return meshes


def export(path, keep_images=()):
    """The GLB (lights dropped, textures at 1K), then its textures moved out
    beside it (art/godot/glb_unembed.py)."""
    for l in [o for o in scene.objects if o.type == 'LIGHT']:
        bpy.data.objects.remove(l)
    for img in bpy.data.images:
        if img.size[0] > 1024 and img.name not in keep_images:
            k = 1024 / max(img.size)
            img.scale(int(img.size[0] * k), int(img.size[1] * k))
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True,
                              export_apply=True, export_texcoords=True, export_lights=False, export_cameras=False,
                              export_image_format='JPEG', export_jpeg_quality=88, use_selection=False)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == 'MESH')
    print(os.path.basename(path), tris, 'triangles')
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from glb_unembed import unembed
    unembed(path)


def ao_map(baked, image_name, size, samples, out_png, distance=1.2):
    """Ambient occlusion on the second UV set, for sets lit live (a sun that
    moves): the contact darkening a light probe cannot give. White is open
    sky, black is a closed corner. Tiled and on the GPU like light_map."""
    import numpy as np
    lm_unwrap(baked)
    img = bpy.data.images.new(image_name, size, size, float_buffer=False)
    for ob in baked:
        for slot in ob.material_slots:
            m = slot.material
            if m is None:
                continue
            m.use_nodes = True
            nt = m.node_tree
            n = nt.nodes.get('LM') or nt.nodes.new('ShaderNodeTexImage')
            n.name = 'LM'
            n.image = img
            uvn = nt.nodes.get('LMUV') or nt.nodes.new('ShaderNodeUVMap')
            uvn.name = 'LMUV'
            uvn.uv_map = 'lm'
            nt.links.new(uvn.outputs['UV'], n.inputs['Vector'])
            nt.nodes.active = n
    bpy.ops.object.select_all(action='DESELECT')
    for ob in baked:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = baked[0]
    scene = bpy.context.scene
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
    scene.cycles.samples = samples
    if scene.world is None:
        scene.world = bpy.data.worlds.new('w')
    scene.world.light_settings.distance = distance
    bpy.ops.object.bake(type='AO', margin=8, use_clear=True)
    px = np.empty(len(img.pixels), dtype=np.float32)
    img.pixels.foreach_get(px)
    a = px.reshape(size, size, 4)
    a[..., 3] = 1.0
    out = bpy.data.images.new(image_name + '_png', size, size)
    out.pixels.foreach_set(a.ravel())
    out.filepath_raw = out_png
    out.file_format = 'PNG'
    out.save()
    print('ao mean', float(a[..., 0].mean()))
    for m in bpy.data.materials:
        if m.node_tree:
            for nm in ('LM', 'LMUV'):
                n = m.node_tree.nodes.get(nm)
                if n:
                    m.node_tree.nodes.remove(n)
