"""The Reach's people, from the Microsoft Rocketbox avatar library (MIT,
github.com/microsoft/Microsoft-Rocketbox, (c) 2020 Microsoft): photographed
skin, faces and clothes on an 80-bone rig with the ARKit face shapes. Each
gets the game's names for its bones and its face shapes, and Quaternius's
animation library (CC0), baked onto its own rig.

    blender -b --factory-startup --python art/godot/rocketbox_people.py -- \
        art/sources/rocketbox art/sources/quaternius game/art/people [names...]

The sources are each avatar's Export/<Avatar>_facial.fbx and its Textures/
(2048 px TGA), in art/sources/rocketbox/<Avatar>/ (gitignored: fetch them with
art/godot/rocketbox_fetch.sh). Writes game/art/people/r-<name>.gltf (+ .bin)
and its textures, at 1K, in rtex/.
"""
import glob
import math
import os
import subprocess
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector as V

args = sys.argv[sys.argv.index('--') + 1:]
SRC, QSRC, OUT = args[0], args[1], args[2]
ONLY = args[3:]
UAL = os.path.join(QSRC, 'ual', 'Animation Library[Standard]', 'Godot', 'AnimationLibrary_Godot_Standard.glb')
TEX = os.path.join(OUT, 'rtex')
os.makedirs(TEX, exist_ok=True)

# Who is played by which avatar.
PEOPLE = {
    'mara': 'Business_Female_01', 'okafor': 'Male_Adult_12', 'tull': 'Delivery_Male_01',
    'hale': 'Male_Adult_05', 'warden': 'Gardener_Male_01', 'fen': 'Female_Adult_07',
    'isa': 'Female_Adult_04', 'renn': 'Medical_Female_03', 'vex': 'Pilot_Female_02',
    'pilot': 'Male_Adult_11', 'wren': 'Female_Child_01',
}

# How far the library's arms are brought in to a real body's sides
# (degrees), and how much of its fingers' curl is kept.
ADDUCT = 9.0
FINGER_CURL = 0.5

# Who kneels, and the MakeHuman body their kneel is taken from.
KNEELS = {'pilot': os.path.join(os.path.dirname(OUT), 'person-pilot.glb')}

# Game name <- library animation (as art/godot/crew_people.py).
ANIMS = {
    'idle': 'Idle_Loop', 'talk': 'Idle_Talking_Loop', 'walk': 'Walk_Loop', 'run': 'Jog_Fwd_Loop',
    'sprint': 'Sprint_Loop', 'crouch': 'Crouch_Idle_Loop', 'crouch_walk': 'Crouch_Fwd_Loop',
    'sit': 'Sitting_Idle_Loop', 'sit_talk': 'Sitting_Talking_Loop', 'jump': 'Jump_Loop',
    'swim': 'Swim_Fwd_Loop', 'swim_idle': 'Swim_Idle_Loop', 'work': 'Fixing_Kneeling',
    'interact': 'Interact', 'pickup': 'PickUp_Table', 'dance': 'Dance_Loop', 'climb': 'Push_Loop',
}

# Rocketbox's Biped names -> the game's (Unreal's), which LifeMotion and
# ChildProportions look for.
BIP = {'Bip01 Pelvis': 'pelvis', 'Bip01 Spine': 'spine_01', 'Bip01 Spine1': 'spine_02', 'Bip01 Spine2': 'spine_03',
       'Bip01 Neck': 'neck_01', 'Bip01 Head': 'Head'}
for side, s in (('L', 'l'), ('R', 'r')):
    BIP.update({f'Bip01 {side} Clavicle': f'clavicle_{s}', f'Bip01 {side} UpperArm': f'upperarm_{s}',
                f'Bip01 {side} Forearm': f'lowerarm_{s}', f'Bip01 {side} Hand': f'hand_{s}',
                f'Bip01 {side} Thigh': f'thigh_{s}', f'Bip01 {side} Calf': f'calf_{s}',
                f'Bip01 {side} Foot': f'foot_{s}', f'Bip01 {side} Toe0': f'ball_{s}'})
    for i, f in enumerate(('thumb', 'index', 'middle', 'ring', 'pinky')):
        for k, suffix in enumerate(('', '1', '2')):
            BIP[f'Bip01 {side} Finger{i}{suffix}'] = f'{f}_0{k + 1}_{s}'

# The library's rig (Rigify names) -> the game's.
MAP = {'DEF-hips': 'pelvis', 'DEF-spine.001': 'spine_01', 'DEF-spine.002': 'spine_02', 'DEF-spine.003': 'spine_03',
       'DEF-neck': 'neck_01', 'DEF-head': 'Head'}
for side, s in (('L', 'l'), ('R', 'r')):
    MAP.update({f'DEF-shoulder.{side}': f'clavicle_{s}', f'DEF-upper_arm.{side}': f'upperarm_{s}',
                f'DEF-forearm.{side}': f'lowerarm_{s}', f'DEF-hand.{side}': f'hand_{s}', f'DEF-thigh.{side}': f'thigh_{s}',
                f'DEF-shin.{side}': f'calf_{s}', f'DEF-foot.{side}': f'foot_{s}', f'DEF-toe.{side}': f'ball_{s}'})
    for f in ('index', 'middle', 'pinky', 'ring', 'thumb'):
        for k in (1, 2, 3):
            MAP[f'DEF-{"thumb" if f == "thumb" else "f_" + f}.0{k}.{side}'] = f'{f}_0{k}_{s}'

# Which way each bone points: to this child (game names). The rest follow
# their parent. Used to line the two rigs' rest poses up (the library's
# arms are out level, Rocketbox's hang at 45 degrees).
CHAIN = {'pelvis': 'spine_01', 'spine_01': 'spine_02', 'spine_02': 'spine_03', 'spine_03': 'neck_01', 'neck_01': 'Head'}
for s in ('l', 'r'):
    CHAIN.update({f'clavicle_{s}': f'upperarm_{s}', f'upperarm_{s}': f'lowerarm_{s}', f'lowerarm_{s}': f'hand_{s}',
                  f'hand_{s}': f'middle_01_{s}', f'thigh_{s}': f'calf_{s}', f'calf_{s}': f'foot_{s}', f'foot_{s}': f'ball_{s}'})
    for f in ('thumb', 'index', 'middle', 'ring', 'pinky'):
        CHAIN[f'{f}_01_{s}'] = f'{f}_02_{s}'
        CHAIN[f'{f}_02_{s}'] = f'{f}_03_{s}'

# The game's face shapes <- Rocketbox's (person.gd SHAPES).
SHAPES = {'blink_l': 'AK_09_EyeBlinkLeft', 'blink_r': 'AK_10_EyeBlinkRight', 'mouth_open': 'AK_25_JawOpen',
          'purse': 'AK_38_MouthPucker', 'smile': 'HB_07_MouthSmile', 'brow_l': 'AK_04_BrowOuterUpLeft',
          'brow_r': 'AK_05_BrowOuterUpRight'}


def gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def _align(arm, inv_names):
    """For each of `arm`'s bones (by game name), the world rotation that
    turns it to point down its chain; bones off the chain take their
    parent's."""
    mw = arm.matrix_world
    dirs = {}
    names = {b.name: inv_names(b.name) for b in arm.data.bones}
    by_game = {g: b for b, g in names.items() if g}
    for g, child in CHAIN.items():
        if g in by_game and child in by_game:
            a = mw @ arm.data.bones[by_game[g]].head_local
            c = mw @ arm.data.bones[by_game[child]].head_local
            if (c - a).length > 1e-5:
                dirs[g] = (c - a).normalized()
    return dirs


def retarget(src, tgt, action, name, smap=None, ships='DEF-hips'):
    """Bake `action` (on the library's rig `src`) onto `tgt`, bone by bone:
    each mapped bone takes the source bone's turn from its rest in the
    world, applied to its own rest turned to point the way the source's
    does (so an A-posed body follows a T-posed library); the hips also
    take their height, scaled to the body, less any drift."""
    sc = bpy.context.scene
    src.animation_data_create()
    src.animation_data.action = action
    if hasattr(src.animation_data, 'action_slot') and action.slots:
        src.animation_data.action_slot = action.slots[0]
    f0, f1 = (int(round(x)) for x in action.frame_range)
    smap = smap or MAP
    inv_map = {v: k for k, v in smap.items()}
    sw, tw = src.matrix_world, tgt.matrix_world
    srest = {b.name: sw @ b.matrix_local for b in src.data.bones}
    trest = {b.name: tw @ b.matrix_local for b in tgt.data.bones}
    sdir = _align(src, lambda n: smap.get(n))
    tdir = _align(tgt, lambda n: n if n in inv_map else None)
    # The turn lining each target bone up with its source, by bone.
    turn = {}
    order = []

    def walk(b):
        order.append(b)
        for c in b.children:
            walk(c)
    for b in tgt.data.bones:
        if b.parent is None:
            walk(b)
    for b in order:
        if b.name in tdir and b.name in sdir:
            turn[b.name] = tdir[b.name].rotation_difference(sdir[b.name]).to_matrix().to_4x4()
        elif b.parent is not None and b.parent.name in turn:
            turn[b.name] = turn[b.parent.name]
        else:
            turn[b.name] = Matrix.Identity(4)
    aligned = {}
    for n, m in trest.items():
        loc = Matrix.Translation(m.translation)
        aligned[n] = loc @ turn[n] @ m.to_3x3().to_4x4()
    # The library was made for a broad, stylised body: on a real one its
    # arms stand off the sides and its hands are claws. Each arm (and all
    # that hangs from it) is swung in toward the body about the front-back
    # axis, and the fingers keep only part of their curl.
    arm_side = {}
    for b in order:
        if b.name in ('upperarm_l', 'upperarm_r') or (b.parent and b.parent.name in arm_side):
            if b.name.startswith('upperarm_'):
                side = 1.0 if trest[b.name].translation.x > 0 else -1.0
            else:
                side = arm_side[b.parent.name]
            arm_side[b.name] = side
    swing = {sd: Matrix.Rotation(math.radians(ADDUCT) * sd, 4, 'Y') for sd in (1.0, -1.0)} if smap is MAP else {}
    fingers = {n for n in arm_side if n.split('_')[0] in ('thumb', 'index', 'middle', 'ring', 'pinky')} if smap is MAP else set()
    hs = srest[ships].translation.z
    ht = trest['pelvis'].translation.z
    k = ht / hs if hs > 1e-4 else 1.0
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
                want = spose[sname] @ (srest[sname].inverted() @ aligned[b.name])
                want = Matrix.Translation(want.translation) @ want.to_3x3().normalized().to_4x4()
                if b.name in arm_side and swing:
                    want = Matrix.Translation(want.translation) @ swing[arm_side[b.name]] @ want.to_3x3().to_4x4()
                basis = rel.inverted() @ parent_pose.inverted() @ want
                loc, rot, _ = basis.decompose()
                if b.name in fingers:
                    rot = Quaternion().slerp(rot, FINGER_CURL)
                    # (and the bone's children follow from this one)
                    basis = rot.to_matrix().to_4x4()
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
    if hips:
        (fa, la, _), (fb, lb, _) = hips[0], hips[-1]
        pb = tgt.pose.bones['pelvis']
        for f, loc, _ in hips:
            t = (f - fa) / max(fb - fa, 1)
            pb.location = loc - (lb - la) * t
            pb.keyframe_insert('location', frame=f)
    act.use_fake_user = True
    tgt.animation_data.action = None
    return act


def _tex(src_tga, name, alpha=False):
    """A 2K TGA as a 1K JPEG (or PNG, if it carries alpha), once."""
    out = os.path.join(TEX, name + ('.png' if alpha else '.jpg'))
    if not os.path.exists(out):
        fmt = ['-s', 'format', 'png'] if alpha else ['-s', 'format', 'jpeg', '-s', 'formatOptions', '86']
        subprocess.run(['sips', *fmt, '-Z', '1024', src_tga, '--out', out], check=True, capture_output=True)
    img = bpy.data.images.load(out)
    if not alpha:
        img.alpha_mode = 'NONE'
    return img


def _material(m, color, normal, rough, alpha=False):
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
    nt.links.new(bs.outputs[0], out.inputs[0])
    tc = nt.nodes.new('ShaderNodeTexImage')
    tc.image = color
    nt.links.new(tc.outputs['Color'], bs.inputs['Base Color'])
    if alpha:
        nt.links.new(tc.outputs['Alpha'], bs.inputs['Alpha'])
        m.blend_method = 'CLIP'
    if normal is not None:
        tn = nt.nodes.new('ShaderNodeTexImage')
        tn.image = normal
        normal.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new('ShaderNodeNormalMap')
        nt.links.new(tn.outputs['Color'], nm.inputs['Color'])
        nt.links.new(nm.outputs['Normal'], bs.inputs['Normal'])
    bs.inputs['Roughness'].default_value = rough
    bs.inputs['Metallic'].default_value = 0.0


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


def pack(arm, body):
    """The Reach's air is thin: everyone carries the crew's small rebreather
    on their back (as art/godot/crew_people.py), two bottles and a status
    lamp, sat just off whatever they wear."""
    bones = arm.data.bones
    at = lambda b: arm.matrix_world @ bones[b].head_local
    toe = at('ball_l') - at('foot_l')
    fwd = V((toe.x, toe.y, 0)).normalized()
    side = fwd.cross(V((0, 0, 1))).normalized()
    s3 = at('spine_03')
    pts = [body.matrix_world @ v.co for v in body.data.vertices]
    back_d = max((p - s3).dot(-fwd) for p in pts if abs(p.z - s3.z) < 0.08 and abs((p - s3).dot(side)) < 0.12)
    c = s3 - fwd * (back_d + 0.06) - V((0, 0, 0.06))
    pm = bpy.data.materials.new('Crew_Pack')
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    basis = Matrix((side, -fwd, V((0, 0, 1)))).transposed().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ basis @ Matrix.Diagonal((0.24, 0.1, 0.3, 1.0)), verts=res['verts'])
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges], offset=0.025, segments=2, affect='EDGES')
    for sx in (-1, 1):
        cyl = bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.035, radius2=0.035, depth=0.26)
        bmesh.ops.transform(bm, matrix=Matrix.Translation(c + side * sx * 0.135 - fwd * 0.01), verts=cyl['verts'])
    _skinned('Crew_Pack', bm, arm, 'spine_03', pm)
    lm = bpy.data.materials.new('Crew_Light')
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c - fwd * 0.052 + V((0, 0, 0.1))) @ Matrix.Diagonal((0.05, 0.005, 0.012, 1.0)), verts=res['verts'])
    _skinned('Crew_Light', bm, arm, 'spine_03', lm)


def build(name, avatar):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    d = os.path.join(SRC, avatar)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(d, f'{avatar}_facial.fbx'))
    objs = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in objs if o.type == 'ARMATURE')
    body = next(o for o in objs if o.type == 'MESH' and o.parent == arm)
    for o in objs:
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)
    # (The FBX's own take keys the rig object's 1/100 scale and turn: left
    # on, every frame evaluated puts them back.)
    for o in (arm, body):
        o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    # Metres, Z up, facing -Y: bake the rig's 1/100 scale and quarter turn
    # into the rig and the body each on its own (applied through the
    # parent, the body kept its centimetres), then hang the body back on.
    mw = body.matrix_world.copy()
    body.parent = None
    body.matrix_world = mw
    for o in (body, arm):
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.parent = arm
    body.matrix_parent_inverse = Matrix.Identity(4)
    for mod in body.modifiers:
        if mod.type == 'ARMATURE':
            mod.object = arm
    zs = [v.co.z for v in body.data.vertices]
    print('HEIGHT', round(max(zs) - min(zs), 3), 'head', tuple(round(x, 3) for x in arm.data.bones['Bip01 Head'].head_local))
    arm.name = 'rig'
    # The game's bone names (renaming a bone renames its vertex group).
    for b in arm.data.bones:
        if b.name in BIP:
            b.name = BIP[b.name]
    # The face: only the shapes the game plays, by the game's names.
    keys = body.data.shape_keys.key_blocks if body.data.shape_keys else []
    want = {v: k for k, v in SHAPES.items()}
    body.active_shape_key_index = 0
    for kb in list(keys)[1:]:
        if kb.name in want:
            kb.name = want[kb.name]
        else:
            body.shape_key_remove(kb)
    print('SHAPES', [k.name for k in body.data.shape_keys.key_blocks])
    # Materials: colour, normal (and the hair's cut-out), at 1K.
    for slot in body.material_slots:
        m = slot.material
        part = m.name.rsplit('_', 1)[-1]
        stem = m.name.rsplit('_', 1)[0]
        tdir = os.path.join(d, 'Textures')
        # (Some carry a variant: body_color_blue.)
        find = lambda t: (sorted(glob.glob(os.path.join(tdir, f'{stem}_{t}*.tga'))) or [None])[0]
        if part in ('body', 'head'):
            col = _tex(find(f'{part}_color'), f'{stem}_{part}_color')
            nrm = _tex(find(f'{part}_normal'), f'{stem}_{part}_normal')
            _material(m, col, nrm, 0.55 if part == 'head' else 0.8)
        elif part == 'opacity' and find('opacity_color'):
            col = _tex(find('opacity_color'), f'{stem}_opacity_color', alpha=True)
            _material(m, col, None, 0.7, alpha=True)
        m.name = f'rb_{part}'
    pack(arm, body)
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
    # The Prologue's kneel, down on one knee at a child's height (posed
    # in art/godot/people.py on the MakeHuman pilot, whose rig already
    # has the game's bone names): only the pilot kneels.
    if name in KNEELS and os.path.exists(KNEELS[name]):
        mh = gltf(KNEELS[name])
        msrc = next(o for o in mh if o.type == 'ARMATURE')
        ident = {g: g for g in set(BIP.values()) if g in msrc.data.bones}
        for clip in ('kneel', 'kneel_talk'):
            act = next((a for n, a in bpy.data.actions.items()
                        if (n == clip or n.startswith(clip + '_')) and not (clip == 'kneel' and n.startswith('kneel_talk'))), None)
            if act is None:
                print('MISSING', clip)
                continue
            act.name = 'mh_' + clip
            keep.append(retarget(msrc, arm, act, clip, ident, 'pelvis'))
        for o in mh:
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
    body.name = 'body'
    print('RIG', tuple(round(x, 3) for x in arm.matrix_world.to_scale()), tuple(round(x, 3) for x in arm.location))
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    path = os.path.join(OUT, f'r-{name}.gltf')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', export_texture_dir='rtex', export_yup=True,
                              export_animations=True, export_animation_mode='NLA_TRACKS', export_cameras=False,
                              export_lights=False, export_morph=True, export_morph_normal=False,
                              export_image_format='AUTO')
    size = os.path.getsize(path) + os.path.getsize(path[:-5] + '.bin')
    print(f'PERSON {name} ({avatar}): {tris} tris, {size // 1024} KB, {len(keep)} animations')


for n, av in PEOPLE.items():
    if ONLY and n not in ONLY:
        continue
    if not glob.glob(os.path.join(SRC, av, '*_facial.fbx')):
        print('NO SOURCE', n, av)
        continue
    build(n, av)
