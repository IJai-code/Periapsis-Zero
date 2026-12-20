"""Periapsis Zero's ships, built for the Godot game at hard-surface detail.

    blender -b --factory-startup --python art/godot/ships.py -- <kind> <out.glb>

kinds: kestrel (the player's fighter), raider (the Hollow), freighter (the
Aster and the convoy; `freighter:<seed>:<length>` for variants).

Each ship is a root with one child per big piece (fuselage, wings, engines,
modules), and the small details parented to the piece they sit on, so Godot
can break a ship apart along those lines. Materials are names only; see
game/scripts/art/surfaces.gd.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector as V  # noqa: E402

import kit  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
KIND, OUT = args[0], args[1]


def root(name):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    return o


def twin(o, side_name):
    """The right-hand part `o` and its mirrored left twin, children too."""
    left = kit.mirror_copy(o, o.name.replace('_R', '_L'))
    left.parent = o.parent
    for c in [c for c in bpy.data.objects if c.parent == o]:
        lc = kit.mirror_copy(c, c.name.replace('_R', '_L'))
        lc.parent = left
    return left


# --------------------------------------------------------------------------
# The Kestrel: a K-7 survey cutter, a rocket that also flies in air. A long
# ogive nose over a tiled black heat shield, a raised cabin with framed
# window panes (the cockpit, art/godot/kestrel_cockpit.py, sits inside it),
# two booster pods along her wing roots with their own bells and nose
# cones, swept wings off the pods, a tall swept fin on her spine and two
# canted under the pods, canards at the nose, foil-wrapped tankage, folded
# radiators, four RCS quads, and one big regeneratively cooled main bell.
# 20 m nose to bell, 9.2 m span. +Y forward, +Z up.
# (2026-12-19: she had been a lifting body with a blunt nose and two small
# bells, and read as a van; the player asked for "more scifi and rocket
# styled". The cabin is unchanged, so the view from the seat is too.)

KESTREL_BODY = [  # y, half-width, belly z, top z
    (10.9, 0.04, 0.22, 0.3), (10.6, 0.16, 0.12, 0.4), (10.0, 0.36, -0.02, 0.54), (9.2, 0.56, -0.16, 0.66),
    (8.2, 0.76, -0.28, 0.76), (7.2, 0.92, -0.37, 0.84), (6.4, 1.03, -0.43, 0.88), (5.5, 1.13, -0.47, 0.94),
    (4.5, 1.19, -0.5, 0.99), (3.0, 1.23, -0.5, 1.02), (1.0, 1.25, -0.5, 1.04), (-1.0, 1.25, -0.5, 1.05),
    (-3.0, 1.23, -0.49, 1.04), (-4.8, 1.17, -0.46, 1.0), (-5.9, 1.08, -0.4, 0.94), (-6.6, 0.98, -0.33, 0.88),
    (-7.1, 0.9, -0.28, 0.82)]
# The booster pods: centre (x, z) and radius; their bells end at y -7.35.
POD_X, POD_Z, POD_R = 1.62, -0.12, 0.4
CHINE = 0.22


def _body_half(W, B, T):
    H = T - B
    C = B + H * CHINE
    return [(0.0, B), (0.4 * W, B), (0.75 * W, B + H * 0.012), (0.93 * W, B + H * 0.07), (W, C),
            (0.985 * W, C + H * 0.11), (0.935 * W, B + H * 0.52), (0.83 * W, B + H * 0.73),
            (0.64 * W, B + H * 0.9), (0.36 * W, T - H * 0.012), (0.0, T)]


def _ring(half, counts):
    """The full section (right half mirrored), each edge cut `counts[i]` times,
    so every station has the same number of points."""
    full = half + [(-x, z) for x, z in reversed(half[1:-1])]
    out = []
    for i in range(len(full)):
        a, b = V(full[i]), V(full[(i + 1) % len(full)])
        for j in range(counts[i]):
            p = a.lerp(b, j / counts[i])
            out.append((p.x, p.y))
    return out


def _counts(half, belly_step, top_step, chine_z):
    full = half + [(-x, z) for x, z in reversed(half[1:-1])]
    out = []
    for i in range(len(full)):
        a, b = V(full[i]), V(full[(i + 1) % len(full)])
        step = belly_step if max(a.y, b.y) <= chine_z + 1e-4 else top_step
        out.append(max(1, int(math.ceil((b - a).length / step))))
    return out


def _body_at(y):
    """The body's (half-width, belly, top) at y, between key stations."""
    keys = KESTREL_BODY
    if y >= keys[0][0]:
        return keys[0][1:]
    for a, b in zip(keys, keys[1:]):
        if b[0] <= y <= a[0]:
            t = (a[0] - y) / (a[0] - b[0])
            return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
    return keys[-1][1:]


def _naca(f):
    return 5.0 * (0.2969 * math.sqrt(f) - 0.126 * f - 0.3516 * f * f + 0.2843 * f ** 3 - 0.1015 * f ** 4)


def _bell(bm, at, prof, seg=40, flute=0.0):
    """An engine bell as a shell: out along the outside, back along the
    inside, so it is solid from every side. The outside can be fluted
    (the cooling tubes brazed side by side down a real bell)."""
    rings = []
    for k, (r, y) in enumerate(prof):
        ring = []
        for s in range(seg):
            a = 2 * math.pi * s / seg
            rr = r + (flute * (1.0 if s % 2 else -1.0) if 0 < k < len(prof) - 1 else 0.0)
            ring.append(at + V((math.cos(a) * rr, y, math.sin(a) * rr)))
        rings.append(ring)
    for r, y in reversed(prof):
        rings.append([at + V((math.cos(2 * math.pi * s / seg) * (r - 0.018), y, math.sin(2 * math.pi * s / seg) * (r - 0.018))) for s in range(seg)])
    kit.loft(bm, rings, cap_start=False, cap_end=False)


def _rcs(bm, nz, surf, origin, direction):
    """An RCS quad: a housing on the skin and four small nozzles."""
    h = surf.hit(origin, direction)
    if not h:
        return
    loc, nrm, _ = h
    rot = kit.frame_from_normal(nrm)
    kit.box(bm, loc + nrm * 0.07, (0.26, 0.34, 0.16), rot)
    kit.box(bm, loc + nrm * 0.155, (0.2, 0.28, 0.02), rot)
    c = loc + nrm * 0.08
    fwd = rot @ V((0, 1, 0))
    side = rot @ V((1, 0, 0))
    for d in (fwd, -fwd, nrm, side if origin[0] > 0 else -side):
        base = c + d * (0.12 if d is not nrm else 0.08)
        kit.cylinder(nz, base, base + d * 0.075, 0.022, 10, r2=0.04)


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _surface_normals(o, src, sharp=30.0):
    """Shade the panels as one skin: each panel was inset and sunk on its
    own and so shaded flat, and under a low sun the hull read as a
    checkerboard of tiles. Carry the smooth surface's normals (`src`, the
    skin before panelize; split where it folds more than `sharp` degrees)
    onto every corner, and bake them into the mesh."""
    for e in src.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(sharp):
            e.smooth = False
    me = bpy.data.meshes.new(o.name + '_surface')
    src.normal_update()
    src.to_mesh(me)
    src.free()
    for p in me.polygons:
        p.use_smooth = True
    proxy = bpy.data.objects.new(me.name, me)
    bpy.context.collection.objects.link(proxy)
    proxy.matrix_world = o.matrix_world
    m = o.modifiers.new('surface', 'DATA_TRANSFER')
    m.object = proxy
    m.use_object_transform = True
    m.use_loop_data = True
    m.data_types_loops = {'CUSTOM_NORMAL'}
    m.loop_mapping = 'POLYINTERP_NEAREST'
    dg = bpy.context.evaluated_depsgraph_get()
    baked = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = o.data
    o.modifiers.clear()
    o.data = baked
    name = old.name
    bpy.data.meshes.remove(old)
    baked.name = name
    bpy.data.objects.remove(proxy)
    bpy.data.meshes.remove(me)


def _weather(o, rng, scorch_z=None):
    """A flown ship's paint, in the vertex colours (Surfaces multiplies them
    in): each panel a slightly different white, re-entry scorch rising
    off the heat shield in streaks, soot round the base and the nose.
    Stored squared: the shader takes the root."""
    me = o.data
    attr = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    burnt = (0.36, 0.3, 0.25)
    for poly in me.polygons:
        tone = 0.88 + rng.random() * 0.12
        for li in poly.loop_indices:
            v = o.matrix_world @ me.vertices[me.loops[li].vertex_index].co
            k = 0.0
            if scorch_z is not None:
                h = v.z - scorch_z(v.y)
                streak = (math.sin(v.z * 29.0 + math.sin(v.y * 0.37) * 3.0 + v.y * 0.21) * 0.5 + 0.5) ** 5
                k = _ss(0.7, 0.0, h) * 0.55 + streak * _ss(1.1, 0.1, h) * 0.3
            k += _ss(-5.6, -7.2, v.y) * 0.45 + _ss(9.0, 10.7, v.y) * 0.35
            k = min(k, 0.85)
            c = [tone * (1.0 + (b - 1.0) * k) for b in burnt]
            attr.data[li].color = (c[0] ** 2, c[1] ** 2, c[2] ** 2, 1.0)
    me.color_attributes.active_color = attr


def kestrel():
    ship = root('kestrel')
    rng = random.Random(9)

    # The body: a lifting-body section (flat belly, a sharp chine, a
    # rounded top) lofted nose to base. The belly is heat tile, unseamed
    # (the tile sheet has its own joints); the top is panelled.
    half_max = _body_half(1.28, -0.5, 1.06)
    counts = _counts(half_max, 0.5, 0.46, -0.5 + 1.56 * CHINE)
    secs = []
    for y, W, B, T in kit.stations(KESTREL_BODY, 0.6):
        secs.append(kit.ring_y(_ring(_body_half(W, B, T), counts), y))
    bm = bmesh.new()
    kit.loft(bm, secs)

    def chine_z(y):
        W, B, T = _body_at(y)
        return B + (T - B) * CHINE

    def livery(c, n):
        if c.y > 10.2:
            return 3                      # the nose cap: reinforced carbon
        if n.y < -0.85 and c.y < -6.9:
            return 5                      # the base, under its foil blanket
        if n.z < -0.3 or c.z < chine_z(c.y) + 0.05:
            return 2                      # heat tile, wrapping up over the chine
        dz = c.z - chine_z(c.y)
        if 0.16 < dz < 0.3 and abs(n.x) > 0.55 and -6.4 < c.y < 9.4:
            return 4                      # the cheat line, the livery's second colour
        return 0
    # Real skins are laid in panels of differing length, joints staggered:
    # some neighbours along the body are joined into one panel first.
    for f in bm.faces:
        f.material_index = livery(f.calc_center_median(), f.normal)
    bm.faces.index_update()
    bm.edges.ensure_lookup_table()
    join = []
    taken = set()
    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        f0, f1 = e.link_faces
        d = (e.verts[1].co - e.verts[0].co).normalized()
        if abs(d.y) > 0.5 or f0.material_index not in (0, 4) or f0.material_index != f1.material_index:
            continue
        if f0.index in taken or f1.index in taken or rng.random() > 0.55:
            continue
        join.append(e)
        taken.update((f0.index, f1.index))
    bmesh.ops.dissolve_edges(bm, edges=join, use_verts=False)
    skin = bm.copy()
    kit.panelize(bm, inset=0.008, depth=-0.005, seam=1, paint=livery,
                 skip=lambda f: f.normal.z < -0.3 or f.calc_center_median().y > 10.2)
    for f in bm.faces:
        if f.material_index == 0 and f.normal.z < -0.3:
            f.material_index = 2
    fus = kit.part('fuselage', bm, ['paint_grey', 'hull_seam', 'heat_tile', 'rcc', 'paint_dark', 'mli_silver'], parent=ship)
    _weather(fus, rng, chine_z)
    _surface_normals(fus, skin)
    surf = kit.Surface([fus])

    # The cabin: a raised hood over the cockpit with framed panes. Built on
    # a grid (stations along y, steps round the arch) so the panes follow
    # the grid's lines; the hood's frame is solidified, the panes set in.
    keys = [(0.85, 0.74, 0.84, 1.6), (1.4, 0.8, 0.84, 1.74), (2.4, 0.82, 0.85, 1.8), (3.6, 0.82, 0.86, 1.8),
            (4.3, 0.8, 0.87, 1.75), (4.9, 0.74, 0.89, 1.54), (5.45, 0.6, 0.9, 1.24), (5.9, 0.42, 0.9, 1.0)]
    ys = [0.85, 1.2, 1.6, 2.0, 2.2, 2.6, 2.7, 3.0, 3.35, 3.45, 3.75, 4.1, 4.3, 4.6, 4.9, 5.2, 5.45, 5.7, 5.9]
    thetas = [0, 7, 14, 21, 28, 36, 44, 52, 60, 68, 76, 83, 87.5, 90]

    def hood_at(y):
        for a, b in zip(keys, keys[1:]):
            if a[0] <= y <= b[0]:
                t = (y - a[0]) / (b[0] - a[0])
                return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
        return keys[-1][1:]

    def arch(y):
        hw, zb, za = hood_at(y)
        e = 2.0 / 2.6
        right = [(hw * math.cos(math.radians(t)) ** e, zb + (za - zb) * math.sin(math.radians(t)) ** e) for t in thetas]
        return right, (hw, zb, za)

    def pane(i, y0):
        # i: step round the arch from the base (0) to the crown (12).
        if 4.3 <= y0 < 5.45 and 3 <= i <= 11:
            # The windscreen: two big panes either side of a centre post.
            # (Posts half way up each side too ran fore and aft with the
            # crown and the sill, and from the seat all of them met at the
            # nose like a wheel's spokes, 2026-12-19.)
            return True
        if 2.7 <= y0 < 4.1 and 1 <= i <= 4 and not (3.35 <= y0 < 3.45):
            return True                   # the side windows, either side of a post
        if 2.2 <= y0 < 3.0 and 9 <= i <= 11:
            return True                   # the overhead panes
        return False

    frame = bmesh.new()
    glass = bmesh.new()
    rows = []
    for y in ys:
        right, _ = arch(y)
        rows.append([[frame.verts.new((x * s, y, z)) for x, z in right] for s in (1, -1)])
    for j in range(len(ys) - 1):
        for side in (0, 1):
            a, b = rows[j][side], rows[j + 1][side]
            for i in range(len(thetas) - 1):
                quad = (a[i], b[i], b[i + 1], a[i + 1]) if side == 0 else (a[i], a[i + 1], b[i + 1], b[i])
                if pane(i, ys[j]):
                    pts = [v.co.copy() for v in quad]
                    hw, zb, za = hood_at(ys[j])
                    gv = []
                    for p in pts:
                        n = V((p.x / max(hw, 1e-3), 0.0, (p.z - zb) / max(za - zb, 1e-3))).normalized()
                        gv.append(glass.verts.new(p - n * 0.022))
                    glass.faces.new(gv)
                else:
                    frame.faces.new(quad)
    # The crown: the two halves meet on the centre line.
    bmesh.ops.remove_doubles(frame, verts=frame.verts, dist=1e-4)
    # Ends: the back of the hood and its nose, closed.
    for y in (ys[0], ys[-1]):
        right, _ = arch(y)
        pts = [(x, y, z) for x, z in right] + [(-x, y, z) for x, z in reversed(right[:-1])]
        frame.faces.new([frame.verts.new(p) for p in pts])
    bmesh.ops.remove_doubles(frame, verts=frame.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(frame, faces=frame.faces)
    top = max(frame.faces, key=lambda f: f.calc_center_median().z)
    if top.normal.z < 0:
        bmesh.ops.reverse_faces(frame, faces=frame.faces)
    bmesh.ops.recalc_face_normals(glass, faces=glass.faces)
    for f in glass.faces:
        c = f.calc_center_median()
        hw, zb, za = hood_at(c.y)
        out = V((c.x, 0.0, c.z - zb - 0.2))
        if f.normal.dot(out) < 0:
            f.normal_flip()
    hood = kit.part('canopy_frame', frame, ['paint_grey', 'cockpit_paint', 'paint_dark'], parent=ship)
    _weather(hood, rng)
    hood.modifiers.remove(hood.modifiers['normals'])
    sol = hood.modifiers.new('solid', 'SOLIDIFY')
    sol.thickness = 0.045
    sol.offset = -1.0
    sol.use_even_offset = True
    sol.use_rim = True
    sol.material_offset = 1
    sol.material_offset_rim = 1
    wn = hood.modifiers.new('normals', 'WEIGHTED_NORMAL')
    wn.keep_sharp = True
    kit.part('canopy', glass, 'canopy', parent=ship)
    # Wipers' parking stubs and a pitot over the windscreen.
    bm = bmesh.new()
    kit.cylinder(bm, V((0.0, 5.55, 1.2)), V((0.0, 6.3, 1.12)), 0.012, 6)
    kit.box(bm, (0.0, 5.5, 1.22), (0.05, 0.12, 0.04))
    kit.part('pitot', bm, 'metal', parent=ship)

    # The spine behind the cabin: a low fairing; on it the foil-wrapped
    # tank bay and the radiators folded flat either side.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.chamfer_rect(w, h, 0.12, z), y) for y, w, h, z in
                  [(1.0, 1.18, 0.5, 1.06), (0.2, 1.24, 0.54, 1.08), (-4.6, 1.2, 0.5, 1.06), (-5.9, 0.9, 0.36, 0.98), (-6.5, 0.6, 0.2, 0.92)]])
    skin = bm.copy()
    kit.panelize(bm, inset=0.008, depth=-0.004, seam=1)
    spine = kit.part('spine', bm, ['paint_grey', 'hull_seam'], parent=fus)
    _surface_normals(spine, skin)
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.chamfer_rect(w, h, 0.07, z), y) for y, w, h, z in
                  [(-0.35, 0.6, 0.1, 1.36), (-0.55, 0.86, 0.22, 1.4), (-3.25, 0.86, 0.22, 1.4), (-3.45, 0.6, 0.1, 1.36)]])
    kit.part('tank_mli', bm, 'mli_gold', bevel=0.03, segments=3, parent=spine)
    bm = bmesh.new()
    for y in (-1.0, -1.9, -2.7):
        kit.box(bm, (0, y, 1.515), (0.92, 0.05, 0.02))
        for s in (-1, 1):
            kit.box(bm, (s * 0.455, y, 1.42), (0.02, 0.05, 0.2))
    kit.part('tank_straps', bm, 'metal_dark', parent=spine)
    # Radiators: two panels a side, folded down along the shoulder, the
    # coolant runs and a hinge tube on each.
    bm = bmesh.new()
    p0, p1 = V((0.6, 0, 1.1)), V((1.02, 0, 0.74))
    nrm = V(((p1 - p0).z, 0, -(p1 - p0).x)).normalized() * -1
    for y0, y1 in ((-0.1, -2.25), (-2.35, -4.5)):
        pts = [p0 + V((0, y0, 0)), p1 + V((0, y0, 0)), p1 + V((0, y1, 0)), p0 + V((0, y1, 0))]
        kit.loft(bm, [pts, [p + nrm * 0.03 for p in pts]])
    kit.part('radiator_R', bm, 'radiator', bevel=0.006, parent=fus)
    bm = bmesh.new()
    for y0, y1 in ((-0.1, -2.25), (-2.35, -4.5)):
        for t in kit.frange(0.08, 0.95, 0.125):
            q = p0.lerp(p1, t) + nrm * 0.034
            kit.cylinder(bm, q + V((0, y0 - 0.05, 0)), q + V((0, y1 + 0.05, 0)), 0.009, 6)
    kit.cylinder(bm, p0 + nrm * 0.02, p0 + nrm * 0.02 + V((0, -4.6, 0)), 0.03, 10)
    kit.part('radiator_tubes_R', bm, 'pipe_steel', parent=fus)

    # Docking ring and top hatch aft of the tank bay; a dish behind it.
    bm = bmesh.new()
    kit.lathe(bm, [(0.44, 1.24), (0.44, 1.36), (0.4, 1.4), (0.33, 1.4), (0.33, 1.3)], 32, V((0, -4.05, 0)), axis='Z')
    kit.part('dock_ring', bm, 'metal', bevel=0.006, parent=spine)
    bm = bmesh.new()
    kit.lathe(bm, [(0.33, 1.32), (0.2, 1.36), (0.01, 1.37)], 32, V((0, -4.05, 0)), axis='Z')
    for k in range(8):
        a = 2 * math.pi * k / 8
        kit.box(bm, (math.cos(a) * 0.39, -4.05 + math.sin(a) * 0.39, 1.41), (0.07, 0.07, 0.04),
                Matrix.Rotation(a, 3, 'Z'))
    kit.part('dock_hatch', bm, 'paint_dark', parent=spine)
    bm = bmesh.new()
    dish_at = V((-0.62, -5.3, 1.02))
    kit.cylinder(bm, dish_at, dish_at + V((0, 0, 0.32)), 0.035, 8)
    prof = [(0.01 + 0.36 * (k / 6), 0.32 + 0.12 * (k / 6) ** 2) for k in range(7)]
    rings = []
    tilt = Matrix.Rotation(math.radians(-50), 3, 'X')
    for r, h in prof:
        rings.append([dish_at + V((0, 0, 0.32)) + tilt @ V((math.cos(2 * math.pi * s / 20) * r, math.sin(2 * math.pi * s / 20) * r, h - 0.32)) for s in range(20)])
    kit.loft(bm, rings, cap_start=False, cap_end=False)
    rings2 = [[p + (tilt @ V((0, 0, -0.015))) for p in ring] for ring in rings]
    kit.loft(bm, rings2[::-1], cap_start=False, cap_end=False)
    kit.part('dish', bm, 'radiator', parent=spine)

    # Wings: a thin section, swept hard, a little dihedral; carbon leading
    # edge, tiled underside, painted and panelled top, elevons behind.
    fr = [0.0, 0.02, 0.07, 0.15, 0.25, 0.37, 0.49, 0.61, 0.73, 0.84]

    W0, W1 = POD_X + 0.33, 4.6

    def plan(x):
        t = (x - W0) / (W1 - W0)
        yl = 0.9 + (-3.75 - 0.9) * t
        yt = -5.55 + (-5.2 + 5.55) * t
        th = 0.22 + (0.07 - 0.22) * t
        dz = POD_Z - 0.02 + (0.2) * t
        return yl, yt, th, dz

    def wing_ring(x):
        yl, yt, th, dz = plan(x)
        c = yl - yt
        up = [(x, yl - f * c, dz + th * _naca(f)) for f in fr]
        lo = [(x, yl - f * c, dz - th * _naca(f) * 0.8) for f in reversed(fr[1:])]
        return [V(p) for p in up + lo]
    bm = bmesh.new()
    kit.loft(bm, [wing_ring(x) for x in kit.frange(W0, W1, 0.44)] + [wing_ring(W1)])

    def wing_paint(c, n):
        yl, yt, th, dz = plan(min(max(c.x, W0), W1))
        if c.y > yl - (yl - yt) * 0.05:
            return 3
        if n.z < -0.2:
            return 2
        if c.x > W1 - 0.45:
            return 4                      # the tips in the livery's second colour
        return 0
    for f in bm.faces:
        f.material_index = wing_paint(f.calc_center_median(), f.normal)
    bm.faces.index_update()
    join, taken = [], set()
    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        f0, f1 = e.link_faces
        d = (e.verts[1].co - e.verts[0].co).normalized()
        if abs(d.x) > 0.5 or f0.material_index != 0 or f1.material_index != 0 or f0.index in taken or f1.index in taken:
            continue
        if rng.random() < 0.6:
            join.append(e)
            taken.update((f0.index, f1.index))
    bmesh.ops.dissolve_edges(bm, edges=join, use_verts=False)
    kit.panelize(bm, inset=0.008, depth=-0.005, seam=1, paint=wing_paint,
                 skip=lambda f: f.normal.z < -0.2 or abs(f.normal.y) > 0.5)
    for f in bm.faces:
        c = f.calc_center_median()
        if f.material_index == 0 and f.normal.z < -0.2:
            f.material_index = 2
    wing = kit.part('wing_R', bm, ['paint_grey', 'hull_seam', 'heat_tile', 'rcc', 'paint_dark'], parent=ship)
    # (Scorched from the heat shield's line, well under the wing: at -0.25
    # the wing, lower on the pods now, came out burnt all over.)
    _weather(wing, rng, lambda y: -0.62)
    bm = bmesh.new()
    secs = []
    for x in kit.frange(W0 + 0.3, W1 - 0.25, 0.6):
        yl, yt, th, dz = plan(x)
        c = yl - yt
        h0 = yl - 0.855 * c
        secs.append([V((x, h0, dz + th * 0.15)), V((x, yt, dz + 0.008)), V((x, yt, dz - 0.008)), V((x, h0, dz - th * 0.11))])
    kit.loft(bm, secs)
    kit.part('elevon_R', bm, ['paint_grey'], bevel=0.004, parent=wing)
    bm = bmesh.new()
    for x in (W0 + 0.45, W0 + 1.25, W1 - 0.5):
        yl, yt, th, dz = plan(x)
        h0 = yl - 0.85 * (yl - yt)
        kit.box(bm, (x, h0 - 0.06, dz - th * 0.1 - 0.03), (0.06, 0.32, 0.06))
    kit.part('elevon_hinges', bm, 'metal_dark', parent=wing)
    # The running light at the tip.
    bm = bmesh.new()
    yl, yt, th, dz = plan(W1)
    kit.sphere(bm, (W1 + 0.02, yl - 0.12, dz), 0.04, 8)
    kit.part('navlight_R', bm, 'nav_green', parent=wing)

    # The booster pod the wing grows from: an ogive nose cone, a long tank,
    # a skirt and its own bell; seams round it; the main gear and a lift
    # jet under it (reach_ship.gd).
    pod_at = V((POD_X, 0.0, POD_Z))
    prof = [(0.0, 4.75), (0.05, 4.68), (0.13, 4.45), (0.21, 4.15), (0.29, 3.75), (0.35, 3.3), (0.39, 2.85),
            (0.4, 2.4), (0.4, 1.6), (0.4, 0.75), (0.4, 0.35), (0.4, -1.2), (0.4, -2.6), (0.4, -3.9),
            (0.4, -5.2), (0.42, -5.4), (0.42, -6.15), (0.34, -6.3)]
    bm = bmesh.new()
    kit.lathe(bm, prof, 32, pod_at)
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y > 2.55 or c.y < -5.3:
            f.material_index = 1          # nose cone and skirt: the second colour
        elif f.normal.z < -0.55:
            f.material_index = 2          # heat tile along her belly
        elif 0.35 < c.y < 0.75:
            f.material_index = 1          # a band
    pod = kit.part('pod_R', bm, ['paint_grey', 'paint_dark', 'heat_tile'], parent=ship)
    _weather(pod, rng)
    bm = bmesh.new()
    for y in (1.6, -1.2, -3.9):
        kit.lathe(bm, [(0.404, y + 0.012), (0.404, y - 0.012)], 32, pod_at, cap_start=False, cap_end=False)
    kit.part('pod_seams_R', bm, 'hull_seam', parent=pod)
    # The pylon that carries it, into her side.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y([(0.95, POD_Z - 0.2), (POD_X - 0.2, POD_Z - 0.2), (POD_X - 0.2, POD_Z + 0.16), (0.95, POD_Z + 0.32)], y)
                  for y in (2.6, 2.2, -4.9, -5.4)])
    kit.part('pylon_R', bm, 'paint_grey', bevel=0.02, parent=pod)
    nz = bmesh.new()
    _bell(nz, pod_at, [(0.2, -6.3), (0.15, -6.42), (0.19, -6.52), (0.26, -6.75), (0.31, -7.0), (0.34, -7.22), (0.35, -7.35)], 36, flute=0.003)
    kit.part('pod_bell_R', nz, 'nozzle', parent=pod)
    # (No glowing burner in its throat: parked, it read as a headlight.)
    # A canted fin under it, swept, the tip in the second colour: out and
    # down at 35 degrees, clear of the ground on her gear.
    cant = math.radians(35.0)
    d = V((math.sin(cant), 0.0, -math.cos(cant)))
    nrm = V((math.cos(cant), 0.0, math.sin(cant)))
    fin_root = pod_at + d * 0.34

    def fin_sec(span, yl, yt, th):
        c = yl - yt
        o = fin_root + d * span
        up = [o + V((0, yl - f * c, 0)) + nrm * th * _naca(f) * 0.5 for f in fr]
        lo = [o + V((0, yl - f * c, 0)) - nrm * th * _naca(f) * 0.5 for f in reversed(fr[1:])]
        return up + lo
    bm = bmesh.new()
    kit.loft(bm, [fin_sec(0.0, -3.9, -6.2, 0.11), fin_sec(0.5, -4.9, -6.35, 0.08), fin_sec(0.95, -5.75, -6.45, 0.05)])
    for f in bm.faces:
        if (f.calc_center_median() - fin_root).dot(d) > 0.7:
            f.material_index = 1
    kit.part('fin_R', bm, ['paint_grey', 'paint_dark'], bevel=0.008, parent=pod)
    # Canards at the nose: small, swept, dark.
    def can_ring(x):
        t = (x - 0.75) / 1.0
        yl = 8.05 + (7.25 - 8.05) * t
        yt = 7.1 + (6.9 - 7.1) * t
        th = 0.07 + (0.03 - 0.07) * t
        dz = -0.1 + 0.07 * t
        c = yl - yt
        up = [(x, yl - f * c, dz + th * _naca(f)) for f in fr]
        lo = [(x, yl - f * c, dz - th * _naca(f) * 0.8) for f in reversed(fr[1:])]
        return [V(p) for p in up + lo]
    bm = bmesh.new()
    kit.loft(bm, [can_ring(x) for x in (0.75, 1.15, 1.5, 1.75)])
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y > 8.05 + (7.25 - 8.05) * (c.x - 0.75) - 0.06:
            f.material_index = 1
    # (On the fuselage: from the seat the fuselage is hidden, and they with it.)
    kit.part('canard_R', bm, ['paint_dark', 'rcc'], bevel=0.004, parent=fus)

    twin(wing, 'L')
    twin(pod, 'L')
    twin(bpy.data.objects['canard_R'], 'L')
    for o in [o for o in bpy.data.objects if o.name.startswith('navlight_L')]:
        o.data.materials[0] = kit.material('nav_red')
    rad = bpy.data.objects['radiator_R']
    twin(rad, 'L')
    twin(bpy.data.objects['radiator_tubes_R'], 'L')

    # The main engine: one big bell on a thrust frame, gimbal rams round it,
    # the burner's glow down its throat.
    nz = bmesh.new()
    inner = bmesh.new()
    rams = bmesh.new()
    glow = bmesh.new()
    at = V((0.0, 0.0, 0.27))
    _bell(nz, at, [(0.36, -7.08), (0.27, -7.25), (0.31, -7.42), (0.42, -7.75), (0.53, -8.1), (0.62, -8.45), (0.69, -8.78), (0.72, -9.0)], 56, flute=0.004)
    kit.lathe(inner, [(0.5, -6.98), (0.52, -7.08), (0.37, -7.2)], 32, at, cap_start=False, cap_end=False)
    kit.lathe(inner, [(0.33, -7.36), (0.345, -7.36), (0.345, -7.44), (0.33, -7.44)], 32, at)
    kit.lathe(glow, [(0.01, -7.26), (0.26, -7.27), (0.26, -7.29)], 20, at)
    for a in (0.4, 2.0, 3.6, 5.2):
        dd = V((math.cos(a), 0, math.sin(a)))
        kit.cylinder(rams, at + dd * 0.62 + V((0, -7.0, 0)), at + dd * 0.36 + V((0, -7.5, 0)), 0.035, 8)
        kit.cylinder(rams, at + dd * 0.62 + V((0, -7.0, 0)), at + dd * 0.56 + V((0, -7.14, 0)), 0.055, 8)
    kit.part('nozzles', nz, 'nozzle', parent=fus)
    kit.part('engine_collars', inner, 'engine', parent=fus)
    kit.part('engine_rams', rams, 'pipe_steel', parent=fus)
    kit.part('burners', glow, 'glow_engine', parent=fus)

    # The tall fin on her spine, swept, its leading edge carbon, the tip in
    # the second colour, a running light on top.
    def tail_sec(z, yl, yt, th):
        c = yl - yt
        up = [V((th * _naca(f) * 0.5, yl - f * c, z)) for f in fr]
        lo = [V((-th * _naca(f) * 0.5, yl - f * c, z)) for f in reversed(fr[1:])]
        return up + lo
    bm = bmesh.new()
    kit.loft(bm, [tail_sec(0.95, -4.75, -7.0, 0.15), tail_sec(1.9, -5.75, -7.12, 0.1), tail_sec(2.65, -6.5, -7.22, 0.055)])
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z > 2.25:
            f.material_index = 1
        elif c.y > -4.75 - (c.z - 0.95) * (1.75 / 1.7) - 0.08:
            f.material_index = 2
    tail = kit.part('tail_fin', bm, ['paint_grey', 'paint_dark', 'rcc'], bevel=0.008, parent=fus)
    _weather(tail, rng)

    # Lift-jet grilles where the game fires them (reach_ship.gd), RCS quads
    # at the four corners, antennas, and the running lights.
    bm = bmesh.new()
    for at, size in ((V((0.0, 4.6, -0.505)), (0.62, 0.62)), (V((POD_X, -2.4, POD_Z - POD_R + 0.005)), (0.36, 0.56)), (V((-POD_X, -2.4, POD_Z - POD_R + 0.005)), (0.36, 0.56))):
        kit.box(bm, at, (size[0], size[1], 0.02))
        for k in range(6):
            kit.box(bm, at + V((0, -size[1] / 2 + (k + 0.5) * size[1] / 6, -0.012)), (size[0] * 0.9, 0.03, 0.02))
    kit.part('lift_grilles', bm, 'engine', parent=fus)
    bm = bmesh.new()
    nzl = bmesh.new()
    for s in (-1, 1):
        _rcs(bm, nzl, surf, (s * 2.0, 6.55, 0.6), (-s, 0, -0.35))
        _rcs(bm, nzl, surf, (s * 2.2, -5.75, 0.7), (-s, 0, -0.4))
    kit.part('rcs_pods', bm, 'paint_grey', bevel=0.008, parent=fus)
    kit.part('rcs_nozzles', nzl, 'engine', parent=fus)
    bm = bmesh.new()
    kit.greeble(bm, surf, (0.0, 2.6, -2.0), (0, 0, 1), 'antenna', 0.7)
    kit.greeble(bm, surf, (0.35, -3.6, -2.0), (0, 0, 1), 'antenna', 0.5)
    kit.box(bm, (0.0, -0.8, -0.515), (0.06, 0.4, 0.03))
    kit.box(bm, (0.5, 6.0, -0.47), (0.26, 0.26, 0.012))
    kit.part('antennas', bm, 'paint_dark', parent=fus)
    bm = bmesh.new()
    kit.sphere(bm, (0.0, -7.0, 2.67), 0.05, 8)
    kit.sphere(bm, (0.0, 1.6, -0.53), 0.05, 8)
    kit.part('navlight_tail', bm, 'nav_white', parent=fus)
    # Hazard chevrons by each RCS quad, as on real hulls.
    bm = bmesh.new()
    for s in (-1, 1):
        for y in (6.95, -5.25):
            h = surf.hit((s * 2.0, y, 0.55), (-s, 0, -0.3))
            if h:
                loc, nrm, _ = h
                kit.box(bm, loc + nrm * 0.004, (0.22, 0.06, 0.004), kit.frame_from_normal(nrm))
    kit.part('hazard_marks', bm, 'hazard', parent=fus)
    _merge_pieces(ship, keep=('canopy', 'canopy_frame'))
    return ship


def _merge_pieces(ship, keep=()):
    """Join each big piece's small parts into it, one surface per material.
    Built as 45 parts the Kestrel drew 70 surfaces, every one a draw call (and
    again for shadows); slow machines paid for it in CPU. The game finds only
    the big pieces by name (fuselage, canopy, canopy_frame), and hiding the
    fuselage from the seat still hides all it carried."""
    def below(o):
        out = []
        for c in [c for c in bpy.data.objects if c.parent == o]:
            out += [c] + below(c)
        return out
    for piece in [c for c in bpy.data.objects if c.parent == ship and c.type == 'MESH' and c.name not in keep]:
        parts = [o for o in below(piece) if o.type == 'MESH']
        if not parts:
            continue
        for o in [piece] + parts:
            kit.apply_all(o)
        with bpy.context.temp_override(active_object=piece, object=piece, selected_objects=[piece] + parts,
                                       selected_editable_objects=[piece] + parts):
            bpy.ops.object.join()


# --------------------------------------------------------------------------
# A Hollow raider: a mining tug made into a weapon. Heavy prow, mandible
# guns, an exposed reactor, armour bolted on where it was needed.

def raider():
    ship = root('raider')
    rng = random.Random(4)
    stations = [(6.4, 1.6, 1.0, 0.0), (5.2, 3.0, 1.9, 0.05), (2.6, 3.4, 2.2, 0.1), (-0.8, 2.6, 1.9, 0.2), (-3.6, 2.4, 1.8, 0.15), (-5.2, 2.0, 1.4, 0.1)]
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.densify(kit.chamfer_rect(w, h, 0.45, z), 0.9), y) for y, w, h, z in kit.stations(stations, 1.0)])
    kit.panelize(bm, inset=0.03, depth=-0.02, seam=1, paint=lambda c, n: 2 if rng.random() < 0.18 else (3 if n.z > 0.5 and rng.random() < 0.3 else 0))
    body = kit.part('hull', bm, ['paint_hollow', 'seam', 'rust', 'paint_dark'], parent=ship)
    # The prow: a wedge of armour over the nose, ember-striped.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y([(-1.9, 0.9), (1.9, 0.9), (1.5, 1.35), (-1.5, 1.35)], 5.8), kit.ring_y([(-1.9, 1.0), (1.9, 1.0), (1.6, 1.5), (-1.6, 1.5)], 1.2)])
    kit.part('prow', bm, 'rust', bevel=0.03, parent=body)
    # Mandibles: two long gun arms reaching forward, built right and mirrored.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.chamfer_rect(0.8, 0.7, 0.18, -0.2), y) for y in (2.2, 7.6)])
    kit.loft(bm, [kit.ring_y([(x + 2.1, z) for x, z in kit.chamfer_rect(0.8, 0.7, 0.18, -0.2)], y) for y in (2.2, 7.6)])
    arm = bmesh.new()
    kit.loft(arm, [kit.ring_y([(x + 2.2, z) for x, z in kit.chamfer_rect(0.75, 0.75, 0.2, -0.25)], y) for y in (3.0, 8.4)])
    kit.cylinder(arm, V((2.2, 8.4, -0.25)), V((2.2, 10.6, -0.25)), 0.11, 10)
    kit.cylinder(arm, V((2.2, 9.6, -0.25)), V((2.2, 9.9, -0.25)), 0.18, 10)
    kit.box(arm, (2.2, 2.4, -0.25), (1.2, 1.4, 0.6))
    bm.free()
    mand = kit.part('mandible_R', arm, 'paint_hollow', bevel=0.03, parent=ship)
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y([(x + 2.2, z) for x, z in kit.chamfer_rect(0.8, 0.12, 0.03, 0.15)], y) for y in (4.0, 8.2)])
    kit.part('mandible_band_R', bm, 'paint_ember', parent=mand)
    # The reactor, open to space, and the drive.
    bm = bmesh.new()
    kit.lathe(bm, [(0.9, -2.0), (1.15, -2.4), (1.15, -4.4), (0.9, -4.8)], 20, V((0, 0, 1.25)), axis='Y')
    reactor = kit.part('reactor', bm, 'metal', bevel=0.02, parent=ship)
    bm = bmesh.new()
    for y in (-2.6, -3.1, -3.6, -4.1):
        kit.lathe(bm, [(1.17, y), (1.25, y - 0.1), (1.17, y - 0.2)], 20, V((0, 0, 1.25)), cap_start=False, cap_end=False)
    kit.part('reactor_rings', bm, 'glow_reactor', parent=reactor)
    bm = bmesh.new()
    kit.lathe(bm, [(0.9, -5.0), (1.2, -5.4), (1.2, -6.4), (1.0, -7.0), (0.8, -7.1)], 20, V((0, 0, 0.1)))
    drive = kit.part('drive', bm, 'engine', bevel=0.02, parent=ship)
    bm = bmesh.new()
    kit.lathe(bm, [(0.01, -6.9), (0.85, -7.0), (0.85, -7.05)], 20, V((0, 0, 0.1)))
    kit.part('drive_glow', bm, 'glow_hollow', parent=drive)
    # Bolted-on plates, pipes and spikes.
    surf = kit.Surface([body])
    bm = bmesh.new()
    pl = [(rng.choice((-1, 1)) * 3, rng.uniform(-4.5, 4.5), rng.uniform(-0.6, 0.9)) for _ in range(14)]
    pl += [(rng.uniform(-1, 1), rng.uniform(-4, 3), 3) for _ in range(6)]
    kit.plates(bm, surf, pl, (1.1, 1.4), thick=0.08)
    kit.part('armour', bm, 'rust', bevel=0.012, parent=body)
    bm = bmesh.new()
    for _ in range(10):
        s = rng.choice((-1, 1))
        kit.greeble(bm, surf, (s * 3, rng.uniform(-4.5, 4), rng.uniform(-0.5, 0.8)), (-s, 0, 0), rng.choice(('box', 'vent', 'pipe')), rng.uniform(0.7, 1.2), rng)
    for side in (-1, 1):
        for k in range(3):
            o = V((side * 1.6, 1.6 - k * 1.6, 1.4))
            kit.cylinder(bm, o, o + V((side * 0.5, -0.4, 0.9)), 0.07, 6, r2=0.005)
    kit.part('junk', bm, 'metal', bevel=0.005, parent=body)
    bm = bmesh.new()
    for x in (-1.2, 1.2):
        kit.box(bm, (x, 6.1, 0.3), (0.5, 0.12, 0.18))
    kit.part('eyes', bm, 'glow_hollow', parent=body)
    twin(mand, 'L')
    return ship


# --------------------------------------------------------------------------
# Freighters: a command section, a spine of container bays, radiators and a
# drive block. The Aster is seed 1 at 140 m; the convoy are other seeds.

def freighter(seed=1, length=140.0):
    ship = root('freighter')
    rng = random.Random(seed)
    L = length
    front, back = L * 0.42, -L * 0.5
    # The spine: a truss of four longerons and cross-frames.
    bm = bmesh.new()
    for x in (-2.2, 2.2):
        for z in (-2.2, 2.2):
            kit.box(bm, (x, (front + back) / 2, z), (0.7, front - back, 0.7))
    k = back + 8
    while k < front - 8:
        kit.box(bm, (0, k, 2.2), (4.4, 0.5, 0.5))
        kit.box(bm, (0, k, -2.2), (4.4, 0.5, 0.5))
        kit.box(bm, (2.2, k, 0), (0.5, 0.5, 4.4))
        kit.box(bm, (-2.2, k, 0), (0.5, 0.5, 4.4))
        k += 6.0
    spine = kit.part('spine', bm, 'metal', bevel=0.04, parent=ship)
    # Container bays: racks of standard boxes in the company's colours.
    colours = ['container_bone', 'container_ember', 'container_ion', 'container_grey', 'container_dark']
    y = front - 14
    bay = 0
    while y > back + 22:
        n = rng.choice((2, 3, 3, 4))
        bm = bmesh.new()
        racks = bmesh.new()
        for ring in range(n):
            yy = y - ring * 6.6
            for (x, z) in ((-5.4, 2.6), (5.4, 2.6), (-5.4, -2.6), (5.4, -2.6), (0, 6.2), (0, -6.2)):
                if rng.random() < 0.12:
                    continue
                kit.box(bm, (x, yy, z), (4.6 if x else 9.6, 6.1, 4.6 if x else 4.4))
            kit.box(racks, (0, yy + 3.2, 0), (15.6, 0.35, 0.35))
            kit.box(racks, (0, yy + 3.2, 0), (0.35, 0.35, 17.0))
        mat = rng.choice(colours)
        c = kit.part(f'bay{bay}', bm, mat, bevel=0.06, parent=ship)
        kit.part(f'bay{bay}_racks', racks, 'paint_dark', bevel=0.03, parent=c)
        y -= n * 6.6 + 2.0
        bay += 1
    # The command section: a stepped block with window bands and a mast.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.densify(kit.chamfer_rect(w, h, c, z), 2.2), yy) for yy, w, h, c, z in
                  kit.stations([(L * 0.5, 6.0, 4.0, 1.4, 1.0), (L * 0.47, 12.0, 9.0, 2.6, 1.0), (front - 6, 13.0, 10.5, 2.8, 0.8), (front - 12, 10.0, 8.0, 2.0, 0.0)], 2.4)])
    kit.panelize(bm, inset=0.08, depth=-0.05, seam=1, paint=lambda c, n: 2 if (n.z > 0.6 or rng.random() < 0.15) else 0)
    cmd = kit.part('command', bm, ['paint_bone', 'seam', 'paint_grey'], parent=ship)
    bm = bmesh.new()
    for zz in (2.6, 4.2):
        kit.box(bm, (0, L * 0.462, zz), (10.6, 0.25, 0.5))
    for side in (-1, 1):
        for yy in range(int(front - 10), int(L * 0.46), 2):
            kit.box(bm, (side * 6.52, yy, 2.4), (0.08, 0.9, 0.5))
    kit.part('windows', bm, 'window_glow', parent=cmd)
    surf = kit.Surface([cmd])
    bm = bmesh.new()
    for _ in range(22):
        kit.greeble(bm, surf, (rng.uniform(-5, 5), rng.uniform(front - 8, L * 0.46), 12), (0, 0, -1), rng.choice(('box', 'vent', 'dome', 'pipe')), rng.uniform(1.5, 3.0), rng)
    kit.greeble(bm, surf, (0, front - 2, 12), (0, 0, -1), 'antenna', 9.0)
    kit.greeble(bm, surf, (2, front - 5, 12), (0, 0, -1), 'antenna', 6.0)
    kit.part('command_gear', bm, 'metal', bevel=0.02, parent=cmd)
    bm = bmesh.new()
    kit.box(bm, (0, front - 7, 6.6), (5.0, 6.0, 2.0))
    kit.box(bm, (0, front - 6, 8.0), (3.4, 3.6, 1.4))
    kit.part('bridge', bm, 'paint_dark', bevel=0.06, parent=cmd)
    bm = bmesh.new()
    kit.box(bm, (0, front - 3.95, 6.9), (4.4, 0.12, 0.7))
    kit.part('bridge_windows', bm, 'window_glow', parent=cmd)
    # The drive block: tanks, a thrust frame and three nozzles.
    bm = bmesh.new()
    kit.loft(bm, [kit.ring_y(kit.densify(kit.chamfer_rect(w, h, c), 2.4), yy) for yy, w, h, c in kit.stations([(back + 22, 9, 9, 2), (back + 18, 15, 15, 4), (back + 6, 15, 15, 4), (back + 2, 12, 12, 3)], 2.5)])
    kit.panelize(bm, inset=0.08, depth=-0.05, seam=1, paint=lambda c, n: 2 if rng.random() < 0.2 else 0)
    drive = kit.part('drive', bm, ['paint_dark', 'seam', 'paint_grey'], parent=ship)
    bm = bmesh.new()
    for x, z in ((-4.2, -4.2), (4.2, -4.2), (-4.2, 4.2), (4.2, 4.2)):
        kit.lathe(bm, [(0.01, back + 21), (2.2, back + 19.5), (2.6, back + 16), (2.6, back + 9), (2.2, back + 6.5), (0.01, back + 5)], 18, V((x * 1.45, 0, z * 1.45)))
    kit.part('tanks', bm, 'container_bone', bevel=0.03, parent=drive)
    bm = bmesh.new()
    glow = bmesh.new()
    for x, z in ((0, 3.2), (-3.0, -2.2), (3.0, -2.2)):
        at = V((x, 0, z))
        kit.lathe(bm, [(1.5, back + 2.5), (1.9, back + 1.5), (2.8, back - 3.5), (2.6, back - 3.6), (1.5, back + 1.0)], 24, at, cap_start=False, cap_end=False)
        kit.lathe(glow, [(0.01, back + 1.4), (1.6, back + 1.2), (1.6, back + 1.1)], 24, at)
    kit.part('nozzles', bm, 'engine', bevel=0.02, parent=drive)
    kit.part('drive_glow', glow, 'glow_engine', parent=drive)
    # Radiators: two big panels off the spine, ahead of the drive.
    for side in (-1, 1):
        bm = bmesh.new()
        kit.box(bm, (side * 15.0, back + 34, 0), (20.0, 14.0, 0.25))
        for r in range(6):
            kit.box(bm, (side * (6.5 + r * 3.4), back + 34, 0), (0.18, 14.2, 0.45))
        kit.box(bm, (side * 4.6, back + 34, 0), (3.0, 1.4, 1.4))
        kit.part(f'radiator_{"R" if side > 0 else "L"}', bm, 'radiator', bevel=0.02, parent=ship)
    # Running lights down the hull.
    bm = bmesh.new()
    for yy in range(int(back + 30), int(front), 12):
        kit.sphere(bm, (0, yy, 8.9), 0.25, 6)
    kit.part('lights', bm, 'nav_white', parent=spine)
    return ship


kit.reset()
if KIND == 'kestrel':
    kestrel()
elif KIND == 'raider':
    raider()
elif KIND.startswith('freighter'):
    parts = KIND.split(':')
    freighter(int(parts[1]) if len(parts) > 1 else 1, float(parts[2]) if len(parts) > 2 else 140.0)
kit.export(OUT)
print('ship:', KIND, OUT, len(bpy.data.objects), 'objects', sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'), 'faces before modifiers')
