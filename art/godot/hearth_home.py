"""A home in Hearth, the mining village on the crater floor (the Reach).

What it is made of says where it is. The Founders' settlers, a century
ago, had little but the crater and what came down with them:
- the lower walls are crater stone, laid dry and thick against the cold
  that pours off the walls at night: uneven, dressed square only at the
  corners;
- above them, timber from the Verdance run, boarded and weathered grey;
- over it all, a barrel vault of salvaged corrugated steel, painted once
  and rusting since, overhanging so the rain runs clear of the stone;
- a deep porch facing the fire, where people actually live in the evening;
- a rain tank, a stove flue, a heat exchanger on the wall, a junction box
  and a lamp over the door.

Two homes, so the village never repeats itself: 'a' (Mara's: the porch,
a rocking chair, seed trays, boots by the door) and 'b' (a mining family's,
longer, with an open workshop on its east end).

The structure is lit live in the game (the sun's angle over Hearth moves
as the little world goes round), so what is baked is ambient occlusion on
a second UV set: the contact darkening in corners, under eaves, behind
things, that a live sky light cannot give.

    blender -b --factory-startup --python art/godot/hearth_home.py -- <out dir> a|b [--quick]

Blender axes: x east, y north, z up; the front (the porch) faces -y, which
is the game's +z, toward the fire.

Materials: Poly Haven and ambientCG scans (CC0); see art/sources/LICENSES.md.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector, noise  # noqa: E402
import bake_kit as K  # noqa: E402

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
VARIANT = args[1]
QUICK = '--quick' in args
os.makedirs(OUT, exist_ok=True)

W = 7.0 if VARIANT == 'a' else 8.4   # along x
D = 5.0                              # along y
STONE = 1.1                          # top of the stone courses
EAVE_WALL = 2.8                      # top of the timber, where the vault starts
RISE = 1.0
OVER = 0.3
ST_T = 0.45                          # stone thickness
TB_T = 0.16                          # timber thickness

scene = K.setup()
M = {
    'stone': K.scan_material('hh_stone', 'rock_wall_10', tint=(0.92, 0.9, 0.86)),
    'cap': K.scan_material('hh_cap', 'concrete_wall_003', tint=(0.8, 0.78, 0.74)),
    'board': K.acg_material('hh_board', 'WoodSiding008', tint=(0.86, 0.76, 0.62)),
    'trim': K.acg_material('hh_trim', 'Wood067', tint=(0.6, 0.56, 0.5)),
    'deck': K.acg_material('hh_deck', 'Planks037A', tint=(0.66, 0.62, 0.56)),
    'roof': K.scan_material('hh_roof', 'rusty_painted_metal', tint=(0.78, 0.74, 0.72)),
    'steel': K.acg_material('hh_steel', 'Metal027', tint=(0.7, 0.7, 0.68), metal_k=0.7),
    'door': K.acg_material('hh_door', 'Planks037A', tint=(0.5, 0.42, 0.34)),
    'board_b': K.acg_material('hh_board_b', 'WoodSiding008', tint=(0.78, 0.76, 0.72)),
    'glow': K.flat_material('hh_glow', (1.0, 0.78, 0.5), 0.9, emit=(1.0, 0.7, 0.42), strength=2.2),
    'glass': K.flat_material('glass', (0.3, 0.33, 0.35), 0.05),
}
M['roof'].use_backface_culling = False
UPPER = M['board'] if VARIANT == 'a' else M['board_b']


def link(name, bm, mat, smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def fbm(p, oct=4):
    a, f, s = 0.5, 1.0, 0.0
    for _ in range(oct):
        s += a * noise.noise(p * f)
        a *= 0.5
        f *= 2.1
    return s


def rough_box(name, lo, hi, mat, tile=1.6, faces=None, res=0.11, amp=0.028, seed=0.0):
    """A box whose faces are fine grids pushed in and out along their
    normals (stones proud and sunk), the edges left straight (the dressed
    corner stones)."""
    lo, hi = Vector(lo), Vector(hi)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    sides = {
        '-y': (Vector((0, -1, 0)), 'x', 'z', lo.y), '+y': (Vector((0, 1, 0)), 'x', 'z', hi.y),
        '-x': (Vector((-1, 0, 0)), 'y', 'z', lo.x), '+x': (Vector((1, 0, 0)), 'y', 'z', hi.x),
        '+z': (Vector((0, 0, 1)), 'x', 'y', hi.z), '-z': (Vector((0, 0, -1)), 'x', 'y', lo.z),
    }
    idx = {'x': 0, 'y': 1, 'z': 2}
    for side, (n, ua, va, plane) in sides.items():
        if faces and side not in faces:
            continue
        u0, u1 = lo[idx[ua]], hi[idx[ua]]
        v0, v1 = lo[idx[va]], hi[idx[va]]
        nu = max(1, round((u1 - u0) / res))
        nv = max(1, round((v1 - v0) / res))
        grid = []
        for j in range(nv + 1):
            row = []
            for i in range(nu + 1):
                p = Vector((0, 0, 0))
                p[idx[ua]] = u0 + (u1 - u0) * i / nu
                p[idx[va]] = v0 + (v1 - v0) * j / nv
                p[idx[side[1]]] = plane
                edge = i in (0, nu) or j in (0, nv)
                if not edge:
                    # Stones: a cellular lump (big, soft) and fine pitting.
                    q = p * Vector((2.2, 2.2, 3.4)) + Vector((seed, seed * 0.7, 0))
                    h = max(0.0, fbm(q, 3) + 0.15) * 1.0 + 0.25 * fbm(p * 9.0, 2)
                    p = p + n * (h * amp)
                row.append(bm.verts.new(p))
            grid.append(row)
        for j in range(nv):
            for i in range(nu):
                q = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
                if n[idx[side[1]]] < 0:
                    q = q[::-1]
                if side in ('+x', '-y', '+z'):
                    q = q[::-1]
                f = bm.faces.new(q)
                for loop in f.loops:
                    c = loop.vert.co
                    loop[uv].uv = (c[idx[ua]] / tile, c[idx[va]] / tile)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    ob = link(name, bm, mat, smooth=True)
    ob['unwrap'] = True
    # Faces outward, whatever the winding above came to.
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob


def pipe(name, a, b, r, mat, seg=12, tile=1.0):
    """A cylinder from a to b (any direction), no caps."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    ob = K.cylinder(name, (0, 0), r, 0.0, L, mat, seg, tile)
    rot = Vector((0, 0, 1)).rotation_difference((b - a).normalized()).to_matrix().to_4x4()
    ob.matrix_world = Matrix.Translation(a) @ rot
    return ob


def disc(name, at, r, z, mat, seg=24, down=False):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    vs = [bm.verts.new((at[0] + r * math.cos(2 * math.pi * i / seg), at[1] + r * math.sin(2 * math.pi * i / seg), z)) for i in range(seg)]
    f = bm.faces.new(vs[::-1] if down else vs)
    for loop in f.loops:
        loop[uv].uv = (loop.vert.co.x, loop.vert.co.y)
    return link(name, bm, mat)


def wall(name, axis, at, a0, a1, z0, z1, t, mat, openings=(), tile=1.6, out=-1):
    """A straight wall along x (axis 'x', at = its outer y) or y (at = its
    outer x), from a0 to a1, z0 to z1, `t` thick going inward from `at`
    (`out` is the outward sign), with rectangular openings (b0, b1, zb0, zb1)
    cut through it as pieces around them."""
    cuts = sorted(openings)
    pieces = []
    x = a0
    for (b0, b1, zb0, zb1) in cuts:
        if b0 > x:
            pieces.append((x, b0, z0, z1))
        if zb0 > z0:
            pieces.append((b0, b1, z0, zb0))
        if zb1 < z1:
            pieces.append((b0, b1, zb1, z1))
        x = b1
    if x < a1:
        pieces.append((x, a1, z0, z1))
    obs = []
    for k, (p0, p1, q0, q1) in enumerate(pieces):
        inner = at - out * t
        lo_c, hi_c = min(at, inner), max(at, inner)
        if axis == 'x':
            lo, hi = (p0, lo_c, q0), (p1, hi_c, q1)
        else:
            lo, hi = (lo_c, p0, q0), (hi_c, p1, q1)
        obs.append(K.box(f'{name}_{k}', lo, hi, mat, tile))
    return obs


def window(name, axis, at, b0, b1, z0, z1, out=-1, glow=True):
    """Frame, sill, glass, and the room's warm light behind it."""
    f = 0.07
    d = 0.2
    inner = at - out * d
    lo_c, hi_c = min(at + out * 0.03, inner), max(at + out * 0.03, inner)

    def bx(n, a0, a1, q0, q1, mat=M['trim'], c=(lo_c, hi_c)):
        if axis == 'x':
            return K.box(n, (a0, c[0], q0), (a1, c[1], q1), mat, 0.6)
        return K.box(n, (c[0], a0, q0), (c[1], a1, q1), mat, 0.6)
    bx(f'{name}_l', b0 - f, b0, z0 - f, z1 + f)
    bx(f'{name}_r', b1, b1 + f, z0 - f, z1 + f)
    bx(f'{name}_t', b0 - f, b1 + f, z1, z1 + f)
    bx(f'{name}_mull', (b0 + b1) / 2 - 0.025, (b0 + b1) / 2 + 0.025, z0, z1)
    # The sill: proud of the wall, sloped in the mind if not in the mesh.
    sill = (min(at + out * 0.09, at - out * 0.05), max(at + out * 0.09, at - out * 0.05))
    bx(f'{name}_sill', b0 - 0.12, b1 + 0.12, z0 - 0.06, z0, M['cap'], sill)
    g = at - out * 0.1
    bx(f'{name}_glass', b0, b1, z0, z1, M['glass'], (g - 0.005, g + 0.005))
    if glow:
        gi = at - out * 0.7
        bx(f'{name}_room', b0 - 0.3, b1 + 0.3, z0 - 0.3, z1 + 0.3, M['glow'], (gi - 0.01, gi + 0.01))


def vault(name, x0, x1, half, base_z, rise, over, mat, pitch=0.152, amp=0.019, seg=22):
    """The barrel roof: an arc through (+-half, base_z) and (0, base_z +
    rise), carried on `over` past the walls; real corrugations (ridges
    running eave to eave) so its edge is right against the sky."""
    R = (half * half + rise * rise) / (2 * rise)
    cz = base_z + rise - R
    ymax = half + over
    t_max = math.asin(ymax / R)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    ncol = int((x1 - x0) / pitch * 6)
    cols = []
    for i in range(ncol + 1):
        x = x0 + (x1 - x0) * i / ncol
        wave = amp * math.sin(2 * math.pi * (x - x0) / pitch)
        col = []
        for j in range(seg + 1):
            t = -t_max + 2 * t_max * j / seg
            r = R + wave
            col.append(bm.verts.new((x, r * math.sin(t), cz + r * math.cos(t))))
        cols.append(col)
    for i in range(ncol):
        for j in range(seg):
            f = bm.faces.new([cols[i][j], cols[i + 1][j], cols[i + 1][j + 1], cols[i][j + 1]])
            for loop, (a, b) in zip(f.loops, [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]):
                loop[uv].uv = ((x1 - x0) * a / ncol / 2.9, 2 * t_max * R * b / seg / 2.9)
    ob = link(name, bm, mat, smooth=True)
    ob['unwrap'] = True
    return ob, R, cz


def gable(name, x, half, base_z, R, cz, mat, out):
    """The end wall under the vault: boards up into the arc."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    n = 16
    pts = [(-half, base_z)]
    t0 = math.asin(half / R)
    for i in range(n + 1):
        t = -t0 + 2 * t0 * i / n
        pts.append((R * math.sin(t), cz + R * math.cos(t)))
    pts.append((half, base_z))
    vs = [bm.verts.new((x, y, z)) for (y, z) in pts]
    f = bm.faces.new(vs if out > 0 else vs[::-1])
    for loop in f.loops:
        loop[uv].uv = (loop.vert.co.y / 1.6, loop.vert.co.z / 1.6)
    ob = link(name, bm, mat)
    sol = ob.modifiers.new('t', 'SOLIDIFY')
    sol.thickness = TB_T
    sol.offset = -1.0
    return ob


# --- The house -----------------------------------------------------------------
hx = W / 2
hy = D / 2
DOOR = (-0.5, 0.5)
door_open = (DOOR[0], DOOR[1], 0.0, 2.25)
# Stone: thick, the door through it.
rough_box('stone_s0', (-hx, -hy, 0), (DOOR[0], -hy + ST_T, STONE), M['stone'], seed=1.0, faces=['-y', '+z', '-x', '+x'])
rough_box('stone_s1', (DOOR[1], -hy, 0), (hx, -hy + ST_T, STONE), M['stone'], seed=2.0, faces=['-y', '+z', '-x', '+x'])
rough_box('stone_n', (-hx, hy - ST_T, 0), (hx, hy, STONE), M['stone'], seed=3.0, faces=['+y', '+z', '-x', '+x'])
rough_box('stone_w', (-hx, -hy, 0), (-hx + ST_T, hy, STONE), M['stone'], seed=4.0, faces=['-x', '+z', '-y', '+y'])
rough_box('stone_e', (hx - ST_T, -hy, 0), (hx, hy, STONE), M['stone'], seed=5.0, faces=['+x', '+z', '-y', '+y'])
# A cap of poured stone on the courses, where the timber sits.
for nm, lo, hi in [('cap_s0', (-hx - 0.03, -hy - 0.04, STONE), (DOOR[0], -hy + ST_T, STONE + 0.06)),
                   ('cap_s1', (DOOR[1], -hy - 0.04, STONE), (hx + 0.03, -hy + ST_T, STONE + 0.06)),
                   ('cap_n', (-hx - 0.03, hy - ST_T, STONE), (hx + 0.03, hy + 0.04, STONE + 0.06)),
                   ('cap_w', (-hx - 0.04, -hy, STONE), (-hx + ST_T, hy, STONE + 0.06)),
                   ('cap_e', (hx - ST_T, -hy, STONE), (hx + 0.04, hy, STONE + 0.06))]:
    K.box(nm, lo, hi, M['cap'], 1.2)

# Timber (or plaster) above, set back on the cap, with the windows.
Z1 = STONE + 0.06
front_w = [(-2.6, -1.5, 1.3, 2.3), (1.5, 2.6, 1.3, 2.3)] if VARIANT == 'a' else [(-3.4, -2.3, 1.3, 2.3), (-1.6, -0.9, 1.5, 2.3), (1.6, 2.7, 1.3, 2.3)]
wall('upper_s', 'x', -hy + 0.08, -hx + 0.08, hx - 0.08, Z1, EAVE_WALL, TB_T, UPPER, front_w + [(DOOR[0], DOOR[1], Z1, 2.25)], out=-1)
back_w = [(-0.7, 0.5, 1.4, 2.2)] if VARIANT == 'a' else [(-2.0, -1.0, 1.4, 2.2), (1.2, 2.2, 1.4, 2.2)]
wall('upper_n', 'x', hy - 0.08, -hx + 0.08, hx - 0.08, Z1, EAVE_WALL, TB_T, UPPER, back_w, out=1)
side_w = [(-0.6, 0.6, 1.35, 2.25)]
wall('upper_w', 'y', -hx + 0.08, -hy + 0.08, hy - 0.08, Z1, EAVE_WALL, TB_T, UPPER, [(-0.4, 0.4, 1.4, 2.1)], out=-1)
wall('upper_e', 'y', hx - 0.08, -hy + 0.08, hy - 0.08, Z1, EAVE_WALL, TB_T, UPPER, side_w, out=1)
# The door's gap in the stone below the timber: a threshold slab and the door.
K.box('threshold', (DOOR[0] - 0.05, -hy - 0.1, 0.0), (DOOR[1] + 0.05, -hy + ST_T, 0.32), M['cap'], 1.0)
K.box('door', (DOOR[0], -hy + 0.16, 0.32), (DOOR[1], -hy + 0.22, 2.25), M['door'], 1.0)
K.box('door_handle', (DOOR[1] - 0.16, -hy + 0.1, 1.15), (DOOR[1] - 0.1, -hy + 0.16, 1.3), M['steel'], 0.3)
# Iron straps across the planks, a hinge side and a latch side.
for k, z in enumerate((0.55, 1.75)):
    K.box(f'door_strap{k}', (DOOR[0] + 0.02, -hy + 0.13, z), (DOOR[1] - 0.06, -hy + 0.16, z + 0.07), M['steel'], 0.3)
for nm, lo, hi in [('jamb_l', (DOOR[0] - 0.1, -hy - 0.02, 0.32), (DOOR[0], -hy + ST_T, 2.35)),
                   ('jamb_r', (DOOR[1], -hy - 0.02, 0.32), (DOOR[1] + 0.1, -hy + ST_T, 2.35)),
                   ('lintel', (DOOR[0] - 0.14, -hy - 0.04, 2.25), (DOOR[1] + 0.14, -hy + ST_T, 2.42))]:
    K.box(nm, lo, hi, M['trim'], 0.8)
for i, w in enumerate(front_w):
    window(f'win_s{i}', 'x', -hy + 0.08, *w, out=-1)
for i, w in enumerate(back_w):
    window(f'win_n{i}', 'x', hy - 0.08, *w, out=1)
window('win_e', 'y', hx - 0.08, *side_w[0], out=1)
window('win_w', 'y', -hx + 0.08, -0.4, 0.4, 1.4, 2.1, out=-1, glow=False)
# Corner boards up the timber.
for sx in (-1, 1):
    for sy in (-1, 1):
        cx, cy = sx * (hx - 0.02), sy * (hy - 0.02)
        K.box(f'corner_{sx}{sy}', (cx - 0.09, cy - 0.09, Z1), (cx + 0.09, cy + 0.09, EAVE_WALL + 0.05), M['trim'], 0.8)
# Wall plate along the top of the long walls, under the vault.
K.box('plate_s', (-hx - 0.05, -hy - 0.02, EAVE_WALL - 0.02), (hx + 0.05, -hy + 0.22, EAVE_WALL + 0.12), M['trim'], 1.0)
K.box('plate_n', (-hx - 0.05, hy - 0.22, EAVE_WALL - 0.02), (hx + 0.05, hy + 0.02, EAVE_WALL + 0.12), M['trim'], 1.0)

roof, R, cz = vault('roof', -hx - OVER, hx + OVER, hy, EAVE_WALL + 0.1, RISE, OVER, M['roof'])
gable('gable_w', -hx + 0.08, hy - 0.08, EAVE_WALL, R - 0.02, cz, UPPER, -1)
gable('gable_e', hx - 0.08, hy - 0.08, EAVE_WALL, R - 0.02, cz, UPPER, 1)
# A gutter along the front eave, the downpipe to the tank.
eave_z = cz + R * math.cos(math.asin((hy + OVER) / R)) - 0.05
pipe('gutter', (-hx - OVER, -hy - OVER + 0.02, eave_z), (hx + OVER, -hy - OVER + 0.02, eave_z), 0.06, M['steel'], 10)
tank_at = (hx + 0.85, 0.9)
pipe('downpipe', (hx + OVER - 0.05, -hy - OVER + 0.02, eave_z), (hx + 0.55, -hy - OVER + 0.02, eave_z - 0.25), 0.04, M['steel'], 8)
pipe('downpipe2', (hx + 0.55, -hy - OVER + 0.02, eave_z - 0.25), (tank_at[0], tank_at[1] - 0.2, 2.05), 0.04, M['steel'], 8)
# The rain tank, on a stone plinth.
rough_box('tank_base', (tank_at[0] - 0.75, tank_at[1] - 0.75, 0), (tank_at[0] + 0.75, tank_at[1] + 0.75, 0.35), M['stone'], seed=9.0, faces=['-x', '+x', '-y', '+y', '+z'])
K.cylinder('tank', tank_at, 0.65, 0.35, 1.95, M['roof'], 32, 1.2)
disc('tank_top', tank_at, 0.65, 1.95, M['roof'])
pipe('tank_tap', (tank_at[0] - 0.6, tank_at[1] - 0.25, 0.6), (tank_at[0] - 0.85, tank_at[1] - 0.25, 0.6), 0.025, M['steel'], 8)
for k, z in enumerate((0.7, 1.3, 1.85)):
    K.cylinder(f'tank_band{k}', tank_at, 0.665, z, z + 0.05, M['steel'], 32, 0.4)
# The stove's flue up through the vault, capped.
flue = (hx - 1.4, 1.1)
K.cylinder('flue', flue, 0.1, EAVE_WALL + 0.6, EAVE_WALL + 2.2, M['steel'], 16, 0.8)
K.cylinder('flue_cap', flue, 0.17, EAVE_WALL + 2.2, EAVE_WALL + 2.32, M['steel'], 16, 0.8)
disc('flue_capt', flue, 0.17, EAVE_WALL + 2.32, M['steel'])
K.cylinder('flue_boot', flue, 0.16, EAVE_WALL + 0.7, EAVE_WALL + 0.95, M['steel'], 16, 0.8)

# The porch: a deck on timber bearers, posts, a lean-to roof under the eave.
PY0, PY1 = -hy - 2.1, -hy
PX = 2.7 if VARIANT == 'a' else 3.2
K.box('porch_deck', (-PX, PY0, 0.2), (PX, PY1, 0.3), M['deck'], 1.3, ['+z', '-y', '-x', '+x'])
for i in range(5):
    x = -PX + 0.15 + i * (2 * PX - 0.3) / 4
    K.box(f'porch_bearer{i}', (x - 0.06, PY0 + 0.05, 0.0), (x + 0.06, PY1, 0.2), M['trim'], 0.8)
K.box('porch_step', (-0.8, PY0 - 0.4, 0.0), (0.8, PY0, 0.15), M['deck'], 1.0)
roof_hi, roof_lo = eave_z - 0.12, eave_z - 0.4
for sx in (-1, 1):
    K.box(f'post{sx}', (sx * (PX - 0.12) - 0.07, PY0 + 0.08, 0.3), (sx * (PX - 0.12) + 0.07, PY0 + 0.22, roof_lo), M['trim'], 0.8)
K.box('porch_beam', (-PX, PY0 + 0.05, roof_lo - 0.16), (PX, PY0 + 0.25, roof_lo), M['trim'], 1.0)
# The lean-to's sheet: a slab from the wall down to the beam.
bm = bmesh.new()
uvl = bm.loops.layers.uv.new('UVMap')
pts = [(-PX - 0.15, PY1 - OVER + 0.05, roof_hi), (PX + 0.15, PY1 - OVER + 0.05, roof_hi), (PX + 0.15, PY0 - 0.2, roof_lo - 0.05), (-PX - 0.15, PY0 - 0.2, roof_lo - 0.05)]
f = bm.faces.new([bm.verts.new(p) for p in pts][::-1])
for loop in f.loops:
    loop[uvl].uv = (loop.vert.co.x / 1.4, loop.vert.co.y / 1.4)
lean = link('porch_roof', bm, M['roof'])
sol = lean.modifiers.new('t', 'SOLIDIFY')
sol.thickness = 0.03

props = []
if VARIANT == 'a':
    props += [
        K.prop('Rockingchair_01', (1.6, PY0 + 0.8, 0.3), 200.0, 9000, name='p_chair'),
        K.prop('rubber_boots', (-0.95, -hy - 0.3, 0.3), 15.0, 4000, name='p_boots') if os.path.isdir(os.path.join(K.PH, 'rubber_boots')) else None,
        K.prop('wicker_basket_01', (-1.9, -hy - 0.4, 0.3), 30.0, 5000, name='p_basket'),
        K.prop('potted_plant_02', (2.35, -hy - 0.3, 0.3), 0.0, 5000, name='p_plant'),
        K.prop('seeding_tray_01', (-2.0, -hy + 0.05, Z1 + 0.25), 0.0, 4000, name='p_seeds'),
        K.prop('metal_jerrycan', (hx + 0.3, -1.6), 80.0, 4000, name='p_can'),
        K.prop('propane_tank', (-hx - 0.4, 1.5), 0.0, 5000, name='p_gas1'),
        K.prop('propane_tank', (-hx - 0.45, 0.85), 40.0, 5000, name='p_gas2'),
        K.prop('Barrel_01', (tank_at[0] - 0.95, tank_at[1] - 0.95), 0.0, 5000, scale=0.9, name='p_barrel'),
    ]
else:
    # The workshop: an open shed on the east end, under its own sheet.
    SX0, SX1 = hx, hx + 3.0
    for k, y in enumerate((-hy + 0.2, hy - 0.2)):
        K.box(f'shed_post{k}', (SX1 - 0.16, y - 0.07, 0.0), (SX1 - 0.02, y + 0.07, 2.25), M['trim'], 0.8)
    K.box('shed_beam', (SX1 - 0.18, -hy, 2.25), (SX1, hy, 2.4), M['trim'], 1.0)
    K.box('shed_floor', (SX0, -hy, 0.0), (SX1, hy, 0.08), M['cap'], 1.2, ['+z', '+x', '-y', '+y'])
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    pts = [(SX0 + 0.05, -hy - 0.3, eave_z - 0.15), (SX0 + 0.05, hy + 0.3, eave_z - 0.15), (SX1 + 0.3, hy + 0.3, 2.35), (SX1 + 0.3, -hy - 0.3, 2.35)]
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    for loop in f.loops:
        loop[uvl].uv = (loop.vert.co.x / 1.4, loop.vert.co.y / 1.4)
    sh = link('shed_roof', bm, M['roof'])
    sh.modifiers.new('t', 'SOLIDIFY').thickness = 0.03
    tank_at = None
    props += [
        K.prop('WoodenTable_01', (SX0 + 1.5, hy - 0.7), 180.0, 8000, name='p_bench'),
        K.prop('metal_toolbox', (SX0 + 1.2, hy - 0.7), 170.0, 5000, on=None, name='p_tools'),
        K.prop('old_tyre', (SX1 - 0.4, -hy + 0.9), 0.0, 5000, name='p_tyre'),
        K.prop('portable_generator', (SX0 + 0.9, -hy + 1.0), 75.0, 8000, name='p_gen'),
        K.prop('cement_bag', (SX0 + 2.2, -hy + 0.7), 20.0, 3000, name='p_bag'),
        K.prop('plastic_crate_03', (SX0 + 2.4, 0.4), 10.0, 4000, name='p_crate'),
        K.prop('Barrel_01', (SX0 + 0.6, 0.6), 0.0, 5000, scale=0.95, name='p_barrel'),
        K.prop('wooden_military_crate', (-2.2, PY0 + 0.6, 0.3), 90.0, 5000, name='p_seat'),
        K.prop('metal_stool_02', (1.4, PY0 + 0.7, 0.3), 0.0, 4000, name='p_stool'),
        K.prop('propane_tank', (-hx - 0.4, 1.2), 0.0, 5000, name='p_gas1'),
    ]
    # (the tools stand on the bench)
    tools = [p for p in props if p and p.name == 'p_tools']
    bench = [p for p in props if p and p.name == 'p_bench']
    if tools and bench:
        tools[0].location.z = K.top(bench[0])
props += [
    K.prop('exterior_aircon_unit', (hx + 0.35, -1.0, 0.25), -90.0, 6000, name='p_exchanger') if VARIANT == 'a' else None,
    K.prop('utility_box_01', (-hx - 0.12, -1.3, 1.25), 90.0, 3000, name='p_box'),
    K.prop('security_light', (0.0, -hy - 0.12, 2.5), 180.0, 3000, name='p_lamp'),
]
props = [p for p in props if p]

# --- Ambient occlusion ------------------------------------------------------------
# The ground under it all for the bake (it darkens the walls' feet), not kept.
ground = K.box('bake_ground', (-15, -15, -0.2), (15, 15, 0.0), M['cap'], 2.0, ['+z'])
skip = {o.name for o in props} | {'bake_ground'}
skip |= {o.name for o in scene.objects if o.name.endswith('_glass') or o.name.endswith('_room')}
for o in scene.objects:
    if o.type == 'MESH' and o.modifiers:
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
meshes = K.prepare_meshes(skip)
baked = [o for o in meshes if o.name not in skip]
print('ao objects', len(baked))
name = f'home_{VARIANT}'
K.ao_map(baked, f'{name}_ao', 1024 if not QUICK else 512, 64 if QUICK else 256, os.path.join(OUT, f'{name}_ao.png'), distance=1.4)
bpy.data.objects.remove(ground)
# One mesh per material (a draw each), not a hundred pieces: the bake is
# done, and the game lights them all the same way.
groups = {}
for o in [o for o in scene.objects if o.type == 'MESH' and o.name not in {p.name for p in props}]:
    groups.setdefault(o.data.materials[0].name if o.data.materials else '', []).append(o)
for mat, obs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    glassy = mat in ('glass', 'hh_glow')
    obs[0].name = ('part_' + mat) + ('_glass' if mat == 'glass' else '')
print('parts', len(groups))
K.export(os.path.join(OUT, f'{name}.glb'))
