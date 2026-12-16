"""The Reach's people, from Quaternius's Universal Base Characters and
Universal Animation Library (CC0, quaternius.com): a body, a hairstyle and
a beard, the library's animations renamed to what the game plays (idle,
talk, walk, run, sit, crouch...), and a mask painted into the vertex
colours so the game can dress each in their own flight suit (Person):
R is how much of a vertex is suit (not skin), G how much is boot.

    blender -b --factory-startup --python art/godot/crew_people.py -- art/sources/quaternius game/art/people

Writes game/art/people/q-<name>.gltf (+ .bin), sharing textures in tex/.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector as V

args = sys.argv[sys.argv.index('--') + 1:]
SRC, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
UBC = os.path.join(SRC, 'ubc', 'Universal Base Characters[Standard]')
BODY = os.path.join(UBC, 'Base Characters', 'Godot - UE')
HAIR = os.path.join(UBC, 'Hairstyles', 'Rigged to Head Bone', 'glTF (Godot -Unreal)')
UAL = os.path.join(SRC, 'ual', 'Animation Library[Standard]', 'Godot', 'AnimationLibrary_Godot_Standard.glb')

# Game name <- library animation.
ANIMS = {
    'idle': 'Idle_Loop', 'talk': 'Idle_Talking_Loop', 'walk': 'Walk_Loop', 'run': 'Jog_Fwd_Loop',
    'sprint': 'Sprint_Loop', 'crouch': 'Crouch_Idle_Loop', 'crouch_walk': 'Crouch_Fwd_Loop',
    'sit': 'Sitting_Idle_Loop', 'sit_talk': 'Sitting_Talking_Loop', 'jump': 'Jump_Loop',
    'swim': 'Swim_Fwd_Loop', 'swim_idle': 'Swim_Idle_Loop', 'work': 'Fixing_Kneeling',
    'interact': 'Interact', 'pickup': 'PickUp_Table', 'dance': 'Dance_Loop', 'climb': 'Push_Loop',
}
OUTFITS = os.path.join(SRC, 'outfits', 'Modular Character Outfits - Fantasy[Standard]', 'Exports', 'glTF (Godot-Unreal)', 'Outfits')
# name: (body, skin texture, [hair pieces], outfit)
PEOPLE = {
    'mara': ('Female', None, ['Hair_Buns', 'Eyebrows_Female'], 'Peasant'),
    'okafor': ('Male', None, ['Hair_Buzzed', 'Hair_Beard', 'Eyebrows_Regular'], 'Peasant'),
    'fen': ('Female', 'T_Superhero_Female_Light_BaseColor.png', ['Hair_Long', 'Eyebrows_Female'], 'Peasant'),
    'tull': ('Male', 'T_Superhero_Male_Ligh.png', ['Hair_Beard', 'Hair_Buzzed', 'Eyebrows_Regular'], 'Peasant'),
    'isa': ('Female', None, ['Hair_BuzzedFemale', 'Eyebrows_Female'], 'Ranger'),
    'renn': ('Female', 'T_Superhero_Female_Light_BaseColor.png', ['Hair_SimpleParted', 'Eyebrows_Female'], 'Ranger'),
    'vex': ('Female', 'T_Superhero_Female_Light_BaseColor.png', ['Hair_BuzzedFemale', 'Eyebrows_Female'], 'Ranger'),
    'pilot': ('Male', 'T_Superhero_Male_Ligh.png', ['Hair_SimpleParted', 'Eyebrows_Regular'], 'Ranger'),
    'hale': ('Male', 'T_Superhero_Male_Ligh.png', ['Hair_Beard', 'Hair_SimpleParted', 'Eyebrows_Regular'], 'Ranger'),
    'warden': ('Male', None, ['Hair_Buzzed', 'Eyebrows_Regular'], 'Peasant'),
}
# The library's rig (Rigify names) -> the body's (Unreal names).
MAP = {'DEF-hips': 'pelvis', 'DEF-spine.001': 'spine_01', 'DEF-spine.002': 'spine_02', 'DEF-spine.003': 'spine_03',
       'DEF-neck': 'neck_01', 'DEF-head': 'Head'}
for side, s in (('L', 'l'), ('R', 'r')):
    MAP.update({f'DEF-shoulder.{side}': f'clavicle_{s}', f'DEF-upper_arm.{side}': f'upperarm_{s}',
                f'DEF-forearm.{side}': f'lowerarm_{s}', f'DEF-hand.{side}': f'hand_{s}', f'DEF-thigh.{side}': f'thigh_{s}',
                f'DEF-shin.{side}': f'calf_{s}', f'DEF-foot.{side}': f'foot_{s}', f'DEF-toe.{side}': f'ball_{s}'})
    for f in ('index', 'middle', 'pinky', 'ring'):
        for k in (1, 2, 3):
            MAP[f'DEF-f_{f}.0{k}.{side}'] = f'{f}_0{k}_{s}'
    for k in (1, 2, 3):
        MAP[f'DEF-thumb.0{k}.{side}'] = f'thumb_0{k}_{s}'
SKIN = {'Head', 'neck_01', 'hand_l', 'hand_r'}
FINGERS = ('index_', 'middle_', 'pinky_', 'ring_', 'thumb_')
BOOT = {'foot_l', 'foot_r', 'ball_l', 'ball_r'}


def gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def retarget(src, tgt, action, name):
    """Bake `action` (on the library's rig `src`) onto `tgt`, bone by bone:
    each mapped bone takes the source bone's orientation in the world,
    corrected by the difference of the two rigs' rest poses; the hips also
    take its height, scaled to the body (and no drift across the ground)."""
    from mathutils import Matrix
    sc = bpy.context.scene
    src.animation_data_create()
    src.animation_data.action = action
    if hasattr(src.animation_data, 'action_slot') and action.slots:
        src.animation_data.action_slot = action.slots[0]
    f0, f1 = (int(round(x)) for x in action.frame_range)
    inv_map = {v: k for k, v in MAP.items()}
    sw, tw = src.matrix_world, tgt.matrix_world
    # Rest poses, world space; and the scale between the two hips.
    srest = {b.name: sw @ b.matrix_local for b in src.data.bones}
    trest = {b.name: tw @ b.matrix_local for b in tgt.data.bones}
    hs = srest['DEF-hips'].translation.z
    ht = trest['pelvis'].translation.z
    k = ht / hs if hs > 1e-4 else 1.0
    order = []
    def walk(b):
        order.append(b)
        for c in b.children:
            walk(c)
    for b in tgt.data.bones:
        if b.parent is None:
            walk(b)
    keys = {}
    hips = []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        se = src.evaluated_get(dg)
        spose = {pb.name: sw @ pb.matrix for pb in se.pose.bones}
        tpose = {}
        for b in order:
            parent_rest = (tw @ b.parent.matrix_local) if b.parent else tw
            rest = trest[b.name]
            parent_pose = tpose[b.parent.name] if b.parent else tw
            rel = parent_rest.inverted() @ rest
            if b.name in inv_map and inv_map[b.name] in spose:
                sname = inv_map[b.name]
                want = spose[sname] @ (srest[sname].inverted() @ rest)
                basis = rel.inverted() @ parent_pose.inverted() @ want
                loc, rot, _ = basis.decompose()
                if b.name == 'pelvis':
                    hips.append((f, loc * k, rot))
                    basis = Matrix.Translation(loc * k) @ rot.to_matrix().to_4x4()
                else:
                    basis = rot.to_matrix().to_4x4()
                keys.setdefault(b.name, []).append((f, rot))
            else:
                basis = Matrix.Identity(4)
            tpose[b.name] = parent_pose @ rel @ basis
    act = bpy.data.actions.new(name)
    tgt.animation_data_create()
    tgt.animation_data.action = act
    for bname, frames in keys.items():
        pb = tgt.pose.bones[bname]
        pb.rotation_mode = 'QUATERNION'
        prev = None
        for f, q in frames:
            if prev is not None and prev.dot(q) < 0:
                q = -q
            prev = q
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=f)
    # The hips: their path, less any drift from first frame to last.
    if hips:
        (fa, la, _), (fb, lb, _) = hips[0], hips[-1]
        pb = tgt.pose.bones['pelvis']
        for f, loc, _ in hips:
            t = (f - fa) / max(fb - fa, 1)
            drift = (lb - la) * t
            pb.location = loc - drift
            pb.keyframe_insert('location', frame=f)
    act.use_fake_user = True
    tgt.animation_data.action = None
    return act


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _weights(o, bm):
    gn = {g.index: g.name for g in o.vertex_groups}
    dl = bm.verts.layers.deform.active
    return lambda v: {gn.get(k, ''): x for k, x in v[dl].items()} if dl else {}


def _inflate(o, d, drop=None):
    """Push a garment out along its normals by `d` (a padded layer over it),
    first dropping the vertices `drop(weights)` says to."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    w = _weights(o, bm)
    if drop:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if drop(w(v))], context='VERTS')
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * d
    bm.to_mesh(o.data)
    bm.free()


def _skinned(name, bm, arm, bone, mat):
    """A rigid piece of kit riding on one bone."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    g = o.vertex_groups.new(name=bone)
    g.add(list(range(len(me.vertices))), 1.0, 'REPLACE')
    o.parent = arm
    mod = o.modifiers.new('arm', 'ARMATURE')
    mod.object = arm
    return o


def _mat(src, name):
    m = src.copy()
    m.name = name
    return m


def dress(arm, objs):
    """The Reach's people dress for a cold, thin-aired moon: a quilted work
    parka (their garments' own folds, padded out), work trousers, boots,
    a collar with the hood rolled behind it, a small rebreather pack and
    reflective tape. The fantasy outfit's leather and buckles go."""
    meshes = [o for o in objs if o.type == 'MESH']
    for o in list(meshes):
        if any(k in o.name for k in ('Pauldron', 'Bracer', 'Belt')):
            bpy.data.objects.remove(o, do_unlink=True)
            meshes.remove(o)
    src = next(m for o in meshes for m in o.data.materials if m and ('Peasant' in m.name or 'Ranger' in m.name))
    parka, trousers, boots = _mat(src, 'Crew_Parka'), _mat(src, 'Crew_Trousers'), _mat(src, 'Crew_Boots')
    bones = arm.data.bones
    at = lambda b, tail=False: arm.matrix_world @ (bones[b].tail_local if tail else bones[b].head_local)
    hand = lambda w: sum(x for k, x in w.items() if k.startswith(('hand_', 'index_', 'middle_', 'pinky_', 'ring_', 'thumb_'))) > 0.35
    shell = []
    for o in meshes:
        n = o.name
        if '_Body' in n:
            _inflate(o, 0.026)
            o.data.materials.clear()
            o.data.materials.append(parka)
            shell.append(o)
        elif '_Arms' in n:
            sl = o.copy()
            sl.data = o.data.copy()
            sl.name = n.replace('Arms', 'Sleeves')
            bpy.context.collection.objects.link(sl)
            _inflate(sl, 0.026, hand)
            sl.data.materials.clear()
            sl.data.materials.append(parka)
            shell.append(sl)
        elif '_Legs' in n:
            _inflate(o, 0.012)
            o.data.materials.clear()
            o.data.materials.append(trousers)
        elif '_Feet' in n:
            _inflate(o, 0.008)
            o.data.materials.clear()
            o.data.materials.append(boots)
    # Reflective tape, in the vertex colours' red: a band round the chest
    # and one round each upper arm.
    chest = at('spine_03').z + 0.04
    for o in shell:
        me = o.data
        # (Some garments come with a white colour layer of their own: it
        # goes, or the exporter writes it in place of the tape.)
        for a in list(me.color_attributes):
            me.color_attributes.remove(a)
        col = me.color_attributes.new('Col', 'BYTE_COLOR', 'POINT')
        bm = bmesh.new()
        bm.from_mesh(me)
        w = _weights(o, bm)
        tape = []
        for v in bm.verts:
            p = o.matrix_world @ v.co
            k = 1.0 - _ss(0.012, 0.022, abs(p.z - chest)) if '_Body' in o.name else 0.0
            ww = w(v)
            for s in ('l', 'r'):
                if ww.get(f'upperarm_{s}', 0) > 0.5:
                    a, b = at(f'upperarm_{s}'), at(f'upperarm_{s}', True)
                    t = (p - a).dot((b - a).normalized()) / (b - a).length
                    k = max(k, 1.0 - _ss(0.03, 0.05, abs(t - 0.62)))
            tape.append(k)
        bm.free()
        for i, k in enumerate(tape):
            col.data[i].color = (k, 0.0, 0.0, 1.0)
        me.color_attributes.active_color = col
        me.color_attributes.render_color_index = 0
    # Collar and the rolled hood: a padded ring where the neck leaves the
    # parka, the hood a soft roll behind it.
    neck, head = at('neck_01'), at('Head')
    toe = at('ball_l') - at('foot_l')
    fwd = V((toe.x, toe.y, 0)).normalized()
    up = (head - neck).normalized()
    body = [o for o in shell if '_Body' in o.name][0]
    rad = []
    for v in body.data.vertices:
        p = body.matrix_world @ v.co
        if abs((p - neck).dot(up)) < 0.03:
            q = p - neck
            rad.append((q - up * q.dot(up)).length)
    r0 = (sorted(rad)[len(rad) // 8] if rad else 0.06) + 0.004
    bm = bmesh.new()
    rot = up.to_track_quat('Z', 'Y').to_matrix()
    res = bmesh.ops.create_circle(bm, segments=24, radius=1.0)
    ring = res['verts']
    prof = []
    for k in range(8):
        a = 2 * math.pi * k / 8
        prof.append((math.cos(a) * 0.016, math.sin(a) * 0.026))
    bmesh.ops.delete(bm, geom=ring, context='VERTS')
    rings = []
    for j in range(24):
        a = 2 * math.pi * j / 24
        d = V((math.cos(a), math.sin(a), 0))
        back = max(0.0, -(rot @ d).dot(fwd))
        rr = r0 + 0.006 + back * 0.022
        rings.append([bm.verts.new(neck + rot @ (d * (rr + dx * (1 + back)) + V((0, 0, 0.012 + dz * (1 + back * 1.6))))) for dx, dz in prof])
    for j in range(24):
        a_, b_ = rings[j], rings[(j + 1) % 24]
        for i in range(8):
            bm.faces.new((a_[i], a_[(i + 1) % 8], b_[(i + 1) % 8], b_[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _skinned('Crew_Collar', bm, arm, 'spine_03', parka)
    # The pack: a rebreather on the back, a hose over the shoulder, a
    # status lamp.
    s3 = at('spine_03')
    back_d = max(((body.matrix_world @ v.co) - s3).dot(-fwd) for v in body.data.vertices
                  if abs((body.matrix_world @ v.co).z - s3.z) < 0.08)
    side = fwd.cross(V((0, 0, 1))).normalized()
    c = s3 - fwd * (back_d + 0.06) - V((0, 0, 0.06))
    pm = bpy.data.materials.new('Crew_Pack')
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    basis = Matrix((side, -fwd, V((0, 0, 1)))).transposed().to_4x4()
    m = Matrix.Translation(c) @ basis @ Matrix.Diagonal((0.24, 0.1, 0.3, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=res['verts'])
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges], offset=0.025, segments=2, affect='EDGES')
    for sx in (-1, 1):
        cyl = bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.035, radius2=0.035, depth=0.26)
        q = Matrix.Translation(c + side * sx * 0.135 - fwd * 0.01)
        bmesh.ops.transform(bm, matrix=q, verts=cyl['verts'])
    _skinned('Crew_Pack', bm, arm, 'spine_03', pm)
    lm = bpy.data.materials.new('Crew_Light')
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c - fwd * 0.052 + V((0, 0, 0.1))) @ Matrix.Diagonal((0.05, 0.005, 0.012, 1.0)), verts=res['verts'])
    _skinned('Crew_Light', bm, arm, 'spine_03', lm)


def build(name, spec):
    body, skin_tex, pieces, outfit = spec
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # The outfit (with its hands) on its own rig: that rig is the person's.
    objs = gltf(os.path.join(OUTFITS, f'{body}_{outfit}.gltf'))
    arm = next(o for o in objs if o.type == 'ARMATURE')
    for o in objs:
        # (The ranger's hood hides the face and the hair: left off.)
        if o.type == 'MESH' and (o.name.startswith('Icosphere') or 'Hood' in o.name):
            bpy.data.objects.remove(o, do_unlink=True)
    dress(arm, list(bpy.data.objects))
    head_at = (arm.matrix_world @ arm.data.bones['Head'].head_local)
    # The base body: only its head and neck, moved onto this rig's neck.
    bobjs = gltf(os.path.join(BODY, f'Superhero_{body}_FullBody.gltf'))
    barm = next(o for o in bobjs if o.type == 'ARMATURE')
    bhead = (barm.matrix_world @ barm.data.bones['Head'].head_local)
    shift = head_at - bhead
    for o in bobjs:
        if o.type != 'MESH':
            continue
        if o.name.startswith('Icosphere'):
            bpy.data.objects.remove(o, do_unlink=True)
            continue
        if len(o.data.polygons) > 5000:
            # The skin: keep what is the head's and the neck's.
            gn = {g.index: g.name for g in o.vertex_groups}
            bm = bmesh.new()
            bm.from_mesh(o.data)
            dl = bm.verts.layers.deform.active
            cut = []
            for v in bm.verts:
                w = {gn.get(k, ''): x for k, x in v[dl].items()}
                keep = w.get('Head', 0) + w.get('neck_01', 0)
                if keep < 0.5:
                    cut.append(v)
            bmesh.ops.delete(bm, geom=cut, context='VERTS')
            bm.to_mesh(o.data)
            bm.free()
            if skin_tex:
                for m in o.data.materials:
                    for nd in m.node_tree.nodes:
                        if nd.type == 'TEX_IMAGE' and nd.image and ('BaseColor' in nd.image.name or 'Dark' in nd.image.name):
                            nd.image = bpy.data.images.load(os.path.join(UBC, 'Base Characters', 'Textures', skin_tex))
        mw = o.matrix_world.copy()
        o.parent = arm
        o.matrix_world = mw
        o.location = o.location + (arm.matrix_world.inverted().to_3x3() @ shift)
        for mod in o.modifiers:
            if mod.type == 'ARMATURE':
                mod.object = arm
    bpy.data.objects.remove(barm, do_unlink=True)
    # Hair, beard, brows: rigged to the head, moved with it.
    for p in pieces:
        for o in gltf(os.path.join(HAIR, f'{p}.gltf')):
            if o.type == 'ARMATURE':
                for c in list(o.children):
                    if c.type == 'MESH':
                        mw = c.matrix_world.copy()
                        c.parent = arm
                        c.matrix_world = mw
                        c.location = c.location + (arm.matrix_world.inverted().to_3x3() @ shift)
                        for mod in c.modifiers:
                            if mod.type == 'ARMATURE':
                                mod.object = arm
                bpy.data.objects.remove(o, do_unlink=True)
    # The animations: the library's, baked onto this body's own rig.
    lib = gltf(UAL)
    src = next(o for o in lib if o.type == 'ARMATURE')
    lib_actions = {a.name: a for a in bpy.data.actions}
    keep = []
    for game, srcname in ANIMS.items():
        act = lib_actions.get(srcname) or next((a for n, a in lib_actions.items() if n.startswith(srcname)), None)
        if act is None:
            print('MISSING', srcname)
            continue
        keep.append(retarget(src, arm, act, game))
    for o in lib:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a not in keep:
            bpy.data.actions.remove(a)
    arm.animation_data_create()
    for a in keep:
        tr = arm.animation_data.nla_tracks.new()
        tr.name = a.name
        tr.strips.new(a.name, 0, a)
    arm.animation_data.action = None
    # Textures at 1K (a browser's share), written once beside all of them.
    for img in bpy.data.images:
        if img.size[0] > 1024:
            img.scale(1024, 1024 * img.size[1] // img.size[0])
    path = os.path.join(OUT, f'q-{name}.gltf')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', export_texture_dir='tex', export_yup=True, export_animations=True,
                              export_animation_mode='NLA_TRACKS', export_cameras=False, export_lights=False,
                              export_vertex_color='ACTIVE')
    print(f'PERSON {name}: {os.path.getsize(path) // 1024} KB, {len(keep)} animations')


for n, sp in PEOPLE.items():
    if len(args) > 2 and n not in args[2:]:
        continue
    build(n, sp)
