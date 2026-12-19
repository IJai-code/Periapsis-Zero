"""The Kestrel's cockpit and the well behind it, seen from the pilot's seat.

    blender -b --factory-startup --python art/godot/kestrel_cockpit.py -- game/art/kestrel-cockpit.glb

In the ship's own space (ships.py: +Y forward, +Z up), so the game hangs
it on the ship as it is; the pilot's eye is at (0, 3.35, 1.30), which is
(0, 1.3, -3.35) in the game.

A working spacecraft's cockpit, the way real ones are built: a padded
glareshield over a three-part instrument panel; three multi-function
displays in black bezels, each ringed with push keys; a row of
annunciators under the main display; banks of toggle switches (the ones
that matter under a red guard), rotary knobs with printed scales, a
standby speed gauge; master warning and caution lights on the glareshield;
a centre pedestal with a keypad; side consoles with the throttle quadrant
and the gear lever; a centre stick; a canopy bow with an overhead panel;
padded walls between the frames, cable looms, an extinguisher; an ejection-
style seat with a harness; behind it the well, its ladder and the log's
terminal.

Every printed legend, scale and panel line is drawn into one texture
(game/art/cockpit-panels.png, rendered here after the model): the panel
faces and the key caps are quads mapped into it, so the whole printed
cockpit is one material and one draw. Light-coloured print glows (the game's
shader backlights it), the panels themselves stay dark.

The live parts are named for the game: screen_main, screen_status,
screen_nav, screen_log (the game lays its drawn screens over them),
dial_needle (its origin at the dial's centre, turning about its own +Z),
alarm_lamp. The script prints where the screens are, in the game's axes.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector as V  # noqa: E402

import kit  # noqa: E402

OUT = sys.argv[sys.argv.index('--') + 1]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
ATLAS_OUT = os.path.join(os.path.dirname(os.path.abspath(OUT)), 'cockpit-panels.png')
FONT = os.path.join(ROOT, 'art/sources/fonts/BarlowCondensed-SemiBold.ttf')
FONT_M = os.path.join(ROOT, 'art/sources/fonts/BarlowCondensed-Medium.ttf')
kit.reset()
mats = {}


def m(name):
    if name not in mats:
        mats[name] = bmesh.new()
    return mats[name]


def rx(deg):
    return Matrix.Rotation(math.radians(deg), 3, 'X')


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 3, 'Z')


def beam(bm, a, b, w, h=None):
    a, b = V(a), V(b)
    d = b - a
    rot = d.normalized().to_track_quat('Z', 'Y').to_matrix()
    kit.box(bm, (a + b) / 2, (w, h or w, d.length), rot)


def own(name, mat, build):
    bm = bmesh.new()
    build(bm)
    return kit.part(name, bm, mat)


# --- The atlas: everything printed, packed into one texture ----------------------

ATLAS_PX = 2048
ATLAS_M = 1.40                     # metres of panel across the texture
items = []                         # (kind, face, u, v, ...): drawn once packed
faces = []                         # faces laid as quads, packed at the end
pending = []                       # (face, bmesh face, corners): UVs once packed
PAD = 0.006


def pack():
    """Shelf-pack every laid face into the atlas, tallest first."""
    x = y = shelf = 0.0
    for f in sorted(faces, key=lambda f: -f.h):
        if x + f.w > ATLAS_M:
            x, y, shelf = 0.0, y + shelf + PAD, 0.0
        f.ax, f.ay = x, y
        x += f.w + PAD
        shelf = max(shelf, f.h)
    if y + shelf > ATLAS_M:
        raise RuntimeError('cockpit atlas is full: %.2f m of %.2f' % (y + shelf, ATLAS_M))
    print('cockpit: atlas %.2f of %.2f m used' % (y + shelf, ATLAS_M))


def srgb(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


PAINT = (0.11, 0.115, 0.122)
PAINT_LO = (0.085, 0.088, 0.094)
INK = (0.92, 0.92, 0.88)
INK_DIM = (0.62, 0.63, 0.62)
AMBER = (1.0, 0.68, 0.24)
GREEN = (0.45, 1.0, 0.55)
CYAN = (0.5, 0.9, 1.0)
RED = (1.0, 0.25, 0.18)


class Face:
    """A printed rectangle in 3D: `at(u, v, out)` on it (u right, v up, out
    toward the pilot), and its place in the atlas. Everything printed on it
    is given in the face's own (u, v) metres."""

    def __init__(self, centre, rot, w, h):
        self.c = V(centre)
        self.rot = rot
        self.w, self.h = w, h
        self.ax = self.ay = 0.0
        self.used = False

    def at(self, u, v, out=0.0):
        return self.c + self.rot @ V((u, -out, v))

    def normal(self):
        return self.rot @ V((0, -1, 0))

    def a(self, u, v):
        """Atlas metres of a face point."""
        return (self.ax + u + self.w / 2, self.ay + v + self.h / 2)

    def quad(self, out=0.0, bm=None):
        """Lay the face as a quad mapped to its patch of the atlas."""
        bm = bm or m('cockpit_panel')
        corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
        verts = [bm.verts.new(self.at(su * self.w / 2, sv * self.h / 2, out)) for su, sv in corners]
        f = bm.faces.new(verts)
        pending.append((self, bm, f, corners))
        if not self.used:
            self.used = True
            faces.append(self)
        return f

    # Print.
    def rect(self, u, v, w, h, col, layer=1):
        items.append(('rect', self, u, v, w, h, col, layer, 0.0))

    def text(self, u, v, s, size=0.0085, col=INK, align='CENTER', font=None):
        items.append(('text', self, u, v, s, size, col, align, font or FONT))

    def screw(self, u, v, r=0.0035):
        items.append(('circle', self, u, v, r, (0.32, 0.33, 0.34), 3))
        items.append(('rect', self, u, v, r * 1.6, r * 0.28, (0.1, 0.1, 0.1), 4, 0.6))

    def line(self, u0, v0, u1, v1, w, col, layer=2):
        ln = math.hypot(u1 - u0, v1 - v0)
        items.append(('rect', self, (u0 + u1) / 2, (v0 + v1) / 2, ln, w, col, layer, math.atan2(v1 - v0, u1 - u0)))

    def box_outline(self, u, v, w, h, col=INK_DIM, t=0.0012):
        self.line(u - w / 2, v + h / 2, u + w / 2, v + h / 2, t, col)
        self.line(u - w / 2, v - h / 2, u + w / 2, v - h / 2, t, col)
        self.line(u - w / 2, v - h / 2, u - w / 2, v + h / 2, t, col)
        self.line(u + w / 2, v - h / 2, u + w / 2, v + h / 2, t, col)

    def plate(self, strips=3):
        """The face as Dzus-railed plates: a base, seams, a screw at each end."""
        self.rect(0, 0, self.w, self.h, PAINT, 0)
        hh = self.h / strips
        for i in range(strips):
            v = -self.h / 2 + hh * (i + 0.5)
            self.rect(0, v, self.w - 0.004, hh - 0.003, PAINT if i % 2 else PAINT_LO, 1)
            for su in (-1, 1):
                self.screw(su * (self.w / 2 - 0.009), v + hh * 0.32)
                self.screw(su * (self.w / 2 - 0.009), v - hh * 0.32)


def cap(face, u, v, w, h, label, bg, ink, out=0.006, housing=True, size=None):
    """A push key: a black housing, its cap a printed quad standing proud."""
    if housing:
        kit.box(m('anodized'), face.at(u, v, out / 2), (w + 0.006, out, h + 0.006), face.rot)
    k = Face(face.at(u, v, 0.0), face.rot, w, h)
    k.rect(0, 0, w, h, bg, 0)
    k.rect(0, 0, w - 0.002, h - 0.002, tuple(c * 1.15 for c in bg), 1)
    lines = label.split('\n')
    sz = size or min(h * 0.42, 0.0085)
    for i, ln in enumerate(lines):
        k.text(0, (len(lines) - 1) * sz * 0.55 - i * sz * 1.1 - sz * 0.35, ln, sz, ink)
    k.quad(out + 0.0005)
    return k


def toggle(face, u, v, label, guard=False, up=True):
    """A toggle switch: bushing, nut, a lever thrown up or down; under a red
    guard if it matters. Printed: its name over it, ON and OFF."""
    base = face.at(u, v, 0.0)
    n = face.normal()
    kit.cylinder(m('metal'), base, base + n * 0.006, 0.0065, 12)
    kit.cylinder(m('anodized'), base + n * 0.006, base + n * 0.009, 0.0085, 6)
    tip_dir = (n * 0.8 + face.rot @ V((0, 0, 1 if up else -1)) * 0.6).normalized()
    a = base + n * 0.008
    b = a + tip_dir * 0.03
    kit.cylinder(m('metal'), a, b, 0.0024, 8, r2=0.0032)
    kit.sphere(m('metal'), b, 0.0042, 8)
    face.text(u, v + 0.027, label, 0.0075)
    face.text(u, v + 0.015, 'ON', 0.0055, INK_DIM)
    face.text(u, v - 0.02, 'OFF', 0.0055, INK_DIM)
    if guard:
        for su in (-1, 1):
            p = face.at(u + su * 0.011, v + 0.004, 0.012)
            kit.box(m('guard'), p, (0.002, 0.024, 0.036), face.rot)
        kit.box(m('guard'), face.at(u, v + 0.004, 0.025), (0.024, 0.002, 0.036), face.rot)
        face.rect(u, v - 0.003, 0.03, 0.05, (0.42, 0.07, 0.05), 2)


def knob(face, u, v, r, label, ticks=11, labels=None):
    """A rotary knob on a printed scale."""
    base = face.at(u, v, 0.0)
    n = face.normal()
    kit.cylinder(m('metal_dark'), base, base + n * 0.004, r * 1.25, 20)
    kit.cylinder(m('anodized'), base + n * 0.004, base + n * 0.02, r, 20, r2=r * 0.92)
    tip = base + n * 0.0205 + face.rot @ V((0, 0, r * 0.55))
    kit.box(m('ink'), tip, (r * 0.16, 0.002, r * 0.9), face.rot)
    for k in range(ticks):
        ang = math.radians(225 - k * (270 / (ticks - 1)))
        face.line(u + math.cos(ang) * r * 1.45, v + math.sin(ang) * r * 1.45,
                  u + math.cos(ang) * r * (1.75 if k % 5 == 0 else 1.62), v + math.sin(ang) * r * (1.75 if k % 5 == 0 else 1.62), 0.0011, INK)
    for i, s in enumerate(labels or []):
        ang = math.radians(225 - i * (270 / max(1, len(labels) - 1)))
        face.text(u + math.cos(ang) * r * 2.15, v + math.sin(ang) * r * 2.15 - 0.002, s, 0.0055, INK_DIM)
    face.text(u, v - r * 2.2 - 0.006, label, 0.0072)


def mfd(face, u, v, w, h, name, keys_l, keys_r, title):
    """A display in a black bezel, push keys down both sides."""
    bw, bh = w + 0.075, h + 0.05
    kit.box(m('anodized'), face.at(u, v, 0.012), (bw, 0.024, bh), face.rot)
    kit.box(m('bezel_inner'), face.at(u, v, 0.024), (w + 0.01, 0.002, h + 0.01), face.rot)
    own(name, name, lambda bm: kit.box(bm, face.at(u, v, 0.0255), (w, 0.001, h), face.rot))
    for side, keys in ((-1, keys_l), (1, keys_r)):
        n = len(keys)
        for i, label in enumerate(keys):
            kv = (h / 2 - 0.02) - i * ((h - 0.04) / max(1, n - 1))
            cap(Face(face.at(u + side * (w / 2 + 0.019), v + kv, 0.024), face.rot, 0.024, 0.017), 0, 0, 0.022, 0.016,
                label, (0.07, 0.07, 0.075), INK, out=0.004, housing=True, size=0.0058)
    face.text(u, v + bh / 2 + 0.008, title, 0.0068, INK_DIM)


def annunciator(face, u, v, w, h, label, colour):
    dim = tuple(c * 0.16 for c in colour)
    cap(face, u, v, w, h, label, dim, colour, out=0.004, size=min(h * 0.38, 0.0072))


# --- The instrument panel ------------------------------------------------------------

TILT = 20.0


class Panel(Face):
    def __init__(self, face, turn, w, h, d):
        super().__init__(face, rz(turn) @ rx(-TILT), w, h)
        self.d = d
        self.turn = turn


centre = Panel((0.0, 4.1, 0.96), 0.0, 0.64, 0.44, 0.34)
hinge_l = V((-0.31, 4.1, 0.96))
left = Panel(hinge_l + V((-math.cos(math.radians(30)), -math.sin(math.radians(30)), 0)) * 0.18, 30.0, 0.36, 0.44, 0.34)
right = Panel(V((-left.c.x, left.c.y, left.c.z)), -30.0, 0.36, 0.5, 0.34)

for p in (centre, left, right):
    p.plate(4)
    p.quad(0.0)
    # The panel's box behind its face and the console under it, to the floor.
    kit.box(m('cockpit_paint'), p.at(0, 0, -p.d / 2 - 0.001), (p.w, p.d, p.h), p.rot)
    base = p.at(0, -p.h / 2, -p.d / 2)
    kit.box(m('cockpit_paint'), (base.x, base.y + 0.04, (base.z + 0.42) / 2), (p.w * 0.98, p.d, base.z - 0.42), rz(p.turn))
    # A raised black frame round the face.
    for u, v, w, h in ((0, p.h / 2 - 0.006, p.w, 0.012), (0, -p.h / 2 + 0.006, p.w, 0.012),
                       (p.w / 2 - 0.006, 0, 0.012, p.h), (-p.w / 2 + 0.006, 0, 0.012, p.h)):
        kit.box(m('anodized'), p.at(u, v, 0.004), (w, 0.008, h), p.rot)

# Centre: the main display, its keys; the annunciators under it.
SCREEN_MAIN = (0.0, 0.025, 0.4, 0.263)
mfd(centre, *SCREEN_MAIN, 'screen_main', ['FLT', 'LAND', 'ASST', 'AUTO'], ['LOCK', 'TGT', 'RNG', 'DCLR'], 'PRIMARY FLIGHT')
for i, (label, col) in enumerate((('ASSIST', GREEN), ('AUTOPLT', GREEN), ('GEAR\nDOWN', GREEN), ('TGT\nLOCK', CYAN),
                                   ('HULL', AMBER), ('O2 LOW', AMBER), ('FUEL', AMBER), ('WARP', CYAN))):
    annunciator(centre, -0.2625 + i * 0.075, -0.188, 0.068, 0.03, label, col)

# Left: the ship's status display; the power switches under it.
SCREEN_STATUS = (0.0, 0.06, 0.24, 0.208)
mfd(left, *SCREEN_STATUS, 'screen_status', ['SYS', 'PWR', 'ENV'], ['HULL', 'GEAR', 'LOG'], 'SHIP STATUS')
for i, (label, guard) in enumerate((('BATT', False), ('GEN', False), ('AVNX', False), ('RCS', True))):
    toggle(left, -0.12 + i * 0.08, -0.155, label, guard)

# Right: the navigation display (the Reach, live), a standby gauge, knobs.
SCREEN_NAV = (0.0, 0.085, 0.24, 0.208)
mfd(right, *SCREEN_NAV, 'screen_nav', ['MAP', 'ORB', 'SIG'], ['ZM+', 'ZM-', 'CTR'], 'NAVIGATION')
DIAL = (-0.09, -0.135, 0.047)
du, dv, dr = DIAL
kit.cylinder(m('anodized'), right.at(du, dv, 0.0), right.at(du, dv, 0.022), dr + 0.01, 28)
gauge = Face(right.at(du, dv, 0.0), right.rot, dr * 2, dr * 2)
gauge.rect(0, 0, dr * 2, dr * 2, (0.03, 0.03, 0.032), 0)
for k in range(21):
    a = math.radians(210 - k * 12)
    r0 = dr * (0.72 if k % 5 == 0 else 0.8)
    gauge.line(math.cos(a) * r0, math.sin(a) * r0, math.cos(a) * dr * 0.92, math.sin(a) * dr * 0.92, 0.0013 if k % 5 == 0 else 0.0008, INK)
for i, s in enumerate(('0', '50', '100', '150', '200')):
    a = math.radians(210 - i * 60)
    gauge.text(math.cos(a) * dr * 0.52, math.sin(a) * dr * 0.52 - 0.0025, s, 0.0062)
gauge.text(0, -dr * 0.45, 'M/S', 0.005, INK_DIM)
gauge.text(0, dr * 0.22, 'STBY', 0.0045, AMBER)
gauge.quad(0.0175)
kit.cylinder(m('glass'), right.at(du, dv, 0.02), right.at(du, dv, 0.023), dr + 0.004, 28)
knob(right, 0.045, -0.13, 0.013, 'BRT', labels=['0', '', '', '', 'MAX'])
knob(right, 0.115, -0.13, 0.013, 'RANGE', labels=['1', '', '', '', '50'])
knob(right, 0.08, -0.205, 0.011, 'SCOPE')

# --- The glareshield and the warning lights on it --------------------------------------

for p in (centre, left, right):
    top = p.at(0, p.h / 2, 0.0)
    rot = rz(p.turn)
    kit.box(m('padding'), top + rot @ V((0, 0.08, 0.022)), (p.w + 0.004, 0.2, 0.036), rot @ rx(-4))
    a = top + rot @ V((-p.w / 2 - 0.002, -0.012, 0.022))
    b = top + rot @ V((p.w / 2 + 0.002, -0.012, 0.022))
    kit.cylinder(m('padding'), a, b, 0.016, 14)
# Master warning (red, the game's alarm) and master caution (amber), on the
# glareshield's face either side of centre.
shield_face = Face(centre.at(0, centre.h / 2, 0.05) + V((0, 0, 0.012)), rx(-80), 0.3, 0.04)
for u, lab, colour, name in ((-0.11, 'MASTER\nWARN', RED, 'alarm_lamp'), (0.11, 'MASTER\nCAUTION', AMBER, None)):
    at = shield_face.at(u, 0, 0.0)
    kit.box(m('anodized'), at, (0.05, 0.03, 0.034), shield_face.rot)
    if name:
        own(name, name, lambda bm, at=at: kit.box(bm, at + shield_face.normal() * 0.016, (0.042, 0.004, 0.026), shield_face.rot))
    k = Face(at + shield_face.normal() * 0.0185, shield_face.rot, 0.042, 0.026)
    k.rect(0, 0, 0.042, 0.026, tuple(c * 0.3 for c in colour), 0)
    for i, ln in enumerate(lab.split('\n')):
        k.text(0, 0.003 - i * 0.0085, ln, 0.0068, colour)
    k.quad(0.0)

# --- The centre pedestal: a keypad and its little screen ----------------------------------

ped = Face((0.0, 3.94, 0.62), rx(-50), 0.26, 0.24)
ped.plate(2)
ped.quad(0.0)
kit.box(m('cockpit_paint'), ped.at(0, 0, -0.06), (0.26, 0.12, 0.24), ped.rot)
kit.box(m('cockpit_paint'), (0, 4.0, 0.5), (0.26, 0.2, 0.16))
ped.rect(0, 0.075, 0.17, 0.045, (0.02, 0.05, 0.03), 3)
ped.text(0, 0.082, 'NAV  04   ALIGN OK', 0.0075, GREEN, font=FONT_M)
ped.text(0, 0.066, 'ORB 2.41  T+ 00:00', 0.0075, GREEN, font=FONT_M)
ped.text(0, 0.108, 'DATA ENTRY', 0.0068, INK_DIM)
for r_, row in enumerate(('1 2 3', '4 5 6', '7 8 9', 'CLR 0 ENT')):
    for c_, s in enumerate(row.split(' ')):
        cap(ped, -0.05 + c_ * 0.05, 0.022 - r_ * 0.033, 0.04, 0.026, s, (0.06, 0.06, 0.065), INK, out=0.006, size=0.0085 if len(s) == 1 else 0.006)
for su in (-1, 1):
    toggle(ped, su * 0.105, -0.045, 'DATA' if su < 0 else 'XPDR')

# --- The stick ------------------------------------------------------------------------------

base = V((0, 3.64, 0.43))
kit.cylinder(m('padding'), base, base + V((0, 0, 0.07)), 0.075, 18, r2=0.035)
kit.cylinder(m('metal'), base + V((0, 0, 0.07)), base + V((0, -0.01, 0.27)), 0.011, 10)
g0 = base + V((0, -0.01, 0.27))
g1 = g0 + V((0, 0.025, 0.12))
kit.cylinder(m('rubber'), g0, g1, 0.021, 14, r2=0.024)
kit.sphere(m('rubber'), g1, 0.026, 14, (1, 1.1, 0.75))
kit.cylinder(m('anodized'), g1 + V((0, -0.006, 0.012)), g1 + V((0, -0.006, 0.03)), 0.006, 8)
kit.box(m('paint_ember'), g0 + V((0, 0.028, 0.075)), (0.012, 0.012, 0.022))
kit.cylinder(m('anodized'), g1 + V((0.016, -0.01, -0.004)), g1 + V((0.024, -0.014, 0.004)), 0.005, 8)

# Pedals.
for sx in (-1, 1):
    kit.box(m('metal_dark'), (sx * 0.16, 3.98, 0.52), (0.09, 0.03, 0.16), rx(-35))
    kit.box(m('rubber'), (sx * 0.16, 3.966, 0.524), (0.08, 0.008, 0.13), rx(-35))
    kit.cylinder(m('metal'), (sx * 0.16, 3.98, 0.45), (sx * 0.16, 4.08, 0.45), 0.01, 6)

# --- The tub: floor, walls between frames, side consoles ------------------------------------

FLOOR_Z = 0.42
kit.box(m('grate'), (0, 3.25, FLOOR_Z), (1.12, 1.3, 0.03))
kit.box(m('floor'), (0, 4.15, FLOOR_Z - 0.01), (1.12, 0.7, 0.03))
for sx in (-1, 1):
    x = sx * 0.6
    kit.box(m('cockpit_paint'), (x + sx * 0.02, 2.65, 0.68), (0.03, 3.3, 0.56))
    for k in range(8):
        y = 1.22 + k * 0.36
        # A padded panel between frames, quilted in a diamond-free plain way.
        kit.box(m('padding'), (x, y, 0.7), (0.03, 0.31, 0.44))
        beam(m('cockpit_paint'), (x - sx * 0.01, y + 0.18, 0.44), (x - sx * 0.01, y + 0.18, 0.98), 0.045, 0.03)
        for zz in (0.52, 0.9):
            kit.cylinder(m('metal'), (x - sx * 0.026, y + 0.18, zz), (x - sx * 0.03, y + 0.18, zz), 0.006, 8)
    # The sill under the canopy's edge, and a grab handle.
    kit.box(m('cockpit_paint'), (sx * 0.57, 2.55, 0.97), (0.12, 3.1, 0.04))
    kit.box(m('padding'), (sx * 0.535, 2.55, 0.995), (0.05, 3.1, 0.022))
    beam(m('anodized'), (sx * 0.53, 2.75, 1.04), (sx * 0.53, 3.25, 1.06), 0.016)
    for y in (2.75, 3.25):
        beam(m('anodized'), (sx * 0.53, y, 0.99), (sx * 0.53, y, 1.05), 0.014)
    # Cable looms: bundles clamped to the frames.
    for c, dz, r in (('cable', 0.0, 0.009), ('loom_ember', 0.022, 0.006), ('cable', 0.04, 0.008), ('loom_ion', 0.058, 0.005)):
        kit.cylinder(m(c), (x - sx * 0.035, 1.3, 0.88 - dz), (x - sx * 0.035, 3.95, 0.88 - dz), r, 6)
    for yy in (1.5, 2.2, 2.9, 3.6):
        kit.box(m('metal_dark'), (x - sx * 0.035, yy, 0.85), (0.03, 0.02, 0.09))
    kit.cylinder(m('pipe_steel'), (x - sx * 0.04, 2.2, 0.5), (x - sx * 0.04, 3.95, 0.5), 0.018, 10)

# The side consoles under each hand: printed tops, read from the seat (u
# across, v forward).
for sx in (-1, 1):
    kit.box(m('cockpit_paint'), (sx * 0.5, 3.3, 0.66), (0.17, 0.72, 0.12))
    top = Face((sx * 0.5, 3.3, 0.7205), rx(-90), 0.17, 0.7)
    top.plate(5)
    top.quad(0.0)
    if sx > 0:
        # The throttle quadrant: a gated slot, two levers with grips.
        top.rect(0.0, 0.02, 0.034, 0.27, (0.015, 0.015, 0.015), 3)
        for k, s in enumerate(('IDLE', '25', '50', '75', 'MAX')):
            top.text(0.024, -0.1 + k * 0.058, s, 0.0062, INK_DIM, align='LEFT')
            top.line(0.017, -0.097 + k * 0.058, 0.022, -0.097 + k * 0.058, 0.0012, INK_DIM)
        top.text(0.0, 0.175, 'THRUST', 0.0075)
        for i in (-1, 1):
            a = V((0.5 + i * 0.009, 3.3, 0.722))
            b = a + V((0, 0.05, 0.13))
            kit.cylinder(m('metal'), a, b, 0.005, 8)
            kit.cylinder(m('rubber'), b, b + V((i * 0.012, 0.012, 0.055)), 0.015, 12, r2=0.018)
            kit.sphere(m('rubber'), b + V((i * 0.012, 0.012, 0.055)), 0.018, 10)
        knob(top, 0.0, -0.22, 0.012, 'RCS TRIM', ticks=7)
        for i, s in enumerate(('LIGHTS', 'PUMP', 'SCOPE')):
            toggle(top, -0.05 + i * 0.05, 0.26, s)
    else:
        # The gear lever (a wheel-shaped knob, as on every aircraft) and switches.
        a = V((-0.5, 3.5, 0.722))
        kit.box(m('anodized'), a + V((0, 0, 0.004)), (0.024, 0.09, 0.008))
        kit.cylinder(m('metal'), a, a + V((0, 0.01, 0.12)), 0.006, 8)
        kit.cylinder(m('gear_knob'), a + V((0, 0.01, 0.12)), a + V((0, 0.01, 0.145)), 0.024, 16)
        top.text(0.0, 0.3, 'LANDING GEAR', 0.0075)
        top.text(0.03, 0.235, 'UP', 0.0065, INK_DIM, align='LEFT')
        top.text(0.03, 0.155, 'DN', 0.0065, INK_DIM, align='LEFT')
        for i, s in enumerate(('O2', 'HEAT', 'COMMS', 'BEACON')):
            toggle(top, -0.035 + (i % 2) * 0.07, 0.02 - (i // 2) * 0.12, s, guard=(s == 'BEACON'))
        knob(top, 0.0, -0.27, 0.012, 'CABIN', ticks=7)

# A fire extinguisher clamped to the left wall, a data plate beside it.
ext = V((-0.55, 2.55, 0.7))
kit.cylinder(m('extinguisher'), ext + V((0, 0, -0.12)), ext + V((0, 0, 0.12)), 0.035, 16)
kit.sphere(m('extinguisher'), ext + V((0, 0, 0.12)), 0.035, 12, (1, 1, 0.6))
kit.cylinder(m('metal'), ext + V((0, 0, 0.14)), ext + V((0, 0, 0.17)), 0.012, 8)
kit.box(m('anodized'), ext + V((0, 0.0, 0.175)), (0.012, 0.06, 0.012))
for zz in (-0.06, 0.06):
    kit.cylinder(m('metal_dark'), ext + V((0, 0, zz - 0.008)), ext + V((0, 0, zz + 0.008)), 0.038, 16)
plate = Face(V((-0.575, 2.9, 0.78)), rz(90), 0.12, 0.07)
plate.rect(0, 0, 0.12, 0.07, (0.62, 0.6, 0.55), 0)
plate.text(0, 0.022, 'KESTREL  K-7', 0.0095, (0.08, 0.08, 0.08))
plate.text(0, 0.006, 'SURVEY CUTTER', 0.007, (0.15, 0.15, 0.15))
plate.text(0, -0.01, 'HULL 0417   CREW 1', 0.0062, (0.2, 0.2, 0.2), font=FONT_M)
plate.text(0, -0.024, 'HEARTH YARDS', 0.0062, (0.2, 0.2, 0.2), font=FONT_M)
plate.quad(0.003)

# (The canopy's frame is the hull's own: ships.py.)

# --- The seat -----------------------------------------------------------------------------------

SEAT_Y = 3.08
kit.box(m('metal_dark'), (0, SEAT_Y, 0.5), (0.36, 0.42, 0.14))
kit.box(m('cockpit_paint'), (0, SEAT_Y + 0.02, 0.6), (0.54, 0.52, 0.08))
kit.box(m('padding'), (0, SEAT_Y + 0.03, 0.66), (0.46, 0.46, 0.06))
for sx in (-1, 1):
    kit.box(m('padding'), (sx * 0.24, SEAT_Y + 0.03, 0.7), (0.07, 0.46, 0.08))
    # The seat's side rails.
    beam(m('cockpit_paint'), (sx * 0.29, SEAT_Y + 0.2, 0.6), (sx * 0.29, SEAT_Y - 0.36, 1.5), 0.03)
back = rx(12)
kit.box(m('cockpit_paint'), (0, SEAT_Y - 0.27, 1.0), (0.54, 0.08, 0.8), back)
kit.box(m('padding'), (0, SEAT_Y - 0.22, 0.98), (0.44, 0.05, 0.66), back)
for sx in (-1, 1):
    kit.box(m('padding'), (sx * 0.24, SEAT_Y - 0.2, 0.98), (0.07, 0.1, 0.66), back)
kit.box(m('padding'), (0, SEAT_Y - 0.36, 1.46), (0.3, 0.12, 0.22), back)
for sx in (-1, 1):
    kit.box(m('harness'), (sx * 0.1, SEAT_Y - 0.19, 1.1), (0.048, 0.01, 0.6), back)
kit.box(m('harness'), (0, SEAT_Y + 0.18, 0.7), (0.46, 0.012, 0.05))
kit.cylinder(m('metal'), (0, SEAT_Y + 0.19, 0.66), (0, SEAT_Y + 0.2, 0.74), 0.035, 16)

# --- The ceiling: bows, quilted headliner, the overhead console ---------------------------------
# The canopy's shell is the hull's (ships.py: `hood_at`, `arch`, 45 mm
# thick); its inside is plain painted metal. A real cockpit's roof is
# furnished: frames you can see, padding between them where heads go, and
# the switches nobody needs in a hurry overhead. Everything here sits
# inside the shell, read off the same arch.

HOOD = [(0.85, 0.74, 0.84, 1.6), (1.4, 0.8, 0.84, 1.74), (2.4, 0.82, 0.85, 1.8), (3.6, 0.82, 0.86, 1.8),
        (4.3, 0.8, 0.87, 1.75), (4.9, 0.74, 0.89, 1.54), (5.45, 0.6, 0.9, 1.24), (5.9, 0.42, 0.9, 1.0)]
SHELL = 0.045


def hood_at(y):
    for a, b in zip(HOOD, HOOD[1:]):
        if a[0] <= y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
    return HOOD[-1][1:]


def _arch(y, th):
    hw, zb, za = hood_at(y)
    e = 2.0 / 2.6
    th = min(max(th, 0.0), 90.0)
    return hw * math.cos(math.radians(th)) ** e, zb + (za - zb) * math.sin(math.radians(th)) ** e


def roof(y, t, inset):
    """A point `inset` metres inside the canopy's outer skin. t runs round
    the arch from the right sill (0) over the crown (90) to the left (180)."""
    side = 1.0 if t <= 90.0 else -1.0
    th = t if t <= 90.0 else 180.0 - t
    a, b = max(th - 0.5, 0.0), min(th + 0.5, 90.0)
    x0, z0 = _arch(y, a)
    x1, z1 = _arch(y, b)
    x, z = _arch(y, th)
    tx, tz = x1 - x0, z1 - z0
    ln = math.hypot(tx, tz) or 1.0
    nx, nz = -tz / ln, tx / ln               # inward
    return V((side * (x + nx * inset), y, z + nz * inset))


def bow(bm, y, t0, t1, width, depth, step=3.0):
    """A frame across the roof at station y: a rectangular section swept
    round the arch, its back on the shell."""
    ts = [t0 + (t1 - t0) * k / max(1, round(abs(t1 - t0) / step)) for k in range(round(abs(t1 - t0) / step) + 1)]
    rings = []
    for t in ts:
        ring = []
        for dy, inset in ((-width / 2, SHELL - 0.004), (width / 2, SHELL - 0.004), (width / 2, SHELL + depth), (-width / 2, SHELL + depth)):
            ring.append(bm.verts.new(roof(y + dy, t, inset)))
        rings.append(ring)
    new = []
    for a, b in zip(rings, rings[1:]):
        for i in range(4):
            j = (i + 1) % 4
            new.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    new.append(bm.faces.new(rings[0][::-1]))
    new.append(bm.faces.new(rings[-1]))
    bmesh.ops.recalc_face_normals(bm, faces=new)


# The bows: one where the side windows begin and the overhead pane ends,
# one over the pilot's head where the windows' post is, and the
# windscreen's own arch, wider.
bow(m('beam'), 3.0, 37.0, 143.0, 0.05, 0.04)
bow(m('beam'), 3.4, 2.0, 178.0, 0.06, 0.045)
bow(m('beam'), 4.2, 2.0, 178.0, 0.15, 0.05)
# A keel along the crown between them, the console's spine.
kit.box(m('beam'), (roof(3.2, 90.0, SHELL + 0.012).x, 3.2, roof(3.2, 90.0, SHELL + 0.012).z), (0.07, 0.42, 0.028))

# The headliner: quilted pads between the frames, over the crown from the
# top of one side window to the other. Pillowed squares about 11 cm across,
# sewn down at their seams.
pad = m('headliner')
Y0, Y1, T0, T1 = 3.03, 4.12, 37.0, 143.0
NY, NT = 44, 64
CELL_Y, CELL_T = 4, 6
grid = []
for iy in range(NY + 1):
    y = Y0 + (Y1 - Y0) * iy / NY
    row = []
    for it in range(NT + 1):
        t = T0 + (T1 - T0) * it / NT
        fy = (iy % CELL_Y) / CELL_Y
        ft = (it % CELL_T) / CELL_T
        puff = (math.sin(math.pi * fy) * math.sin(math.pi * ft)) ** 0.45
        # Rolled edges where the pad meets the frames and the windows.
        edge = min(iy / 2.0, (NY - iy) / 2.0, it / 2.0, (NT - it) / 2.0, 1.0)
        row.append(pad.verts.new(roof(y, t, SHELL + 0.004 + 0.03 * puff * edge)))
    grid.append(row)
for iy in range(NY):
    for it in range(NT):
        pad.faces.new((grid[iy][it], grid[iy][it + 1], grid[iy + 1][it + 1], grid[iy + 1][it]))
# Piping along the pads' sides, over the side windows' tops.
for t in (T0, T1):
    a, b = roof(Y0, t, SHELL + 0.01), roof(Y1, t, SHELL + 0.01)
    kit.cylinder(m('headliner'), a, b, 0.012, 8)

# The overhead console: a printed panel on the crown, in front of the
# pilot's head and behind the windscreen's arch, parallel to the roof.
OH_Y, OH_W, OH_H, OH_D = 3.84, 0.3, 0.6, 0.055
crown_f, crown_b = roof(OH_Y + OH_H / 2, 90.0, SHELL), roof(OH_Y - OH_H / 2, 90.0, SHELL)
slope = math.degrees(math.atan2(crown_b.z - crown_f.z, OH_H))
oh_c = V((0.0, OH_Y, (crown_f.z + crown_b.z) / 2 - OH_D - 0.004))
overhead = Face(oh_c, rx(90.0 - slope), OH_W, OH_H)
overhead.plate(5)
overhead.quad(0.0)
kit.box(m('cockpit_paint'), overhead.at(0, 0, -OH_D / 2 - 0.001), (OH_W + 0.01, OH_D, OH_H + 0.01), overhead.rot)
for u, v, w, h in ((0, OH_H / 2 - 0.006, OH_W, 0.012), (0, -OH_H / 2 + 0.006, OH_W, 0.012),
                   (OH_W / 2 - 0.006, 0, 0.012, OH_H), (-OH_W / 2 + 0.006, 0, 0.012, OH_H)):
    kit.box(m('anodized'), overhead.at(u, v, 0.004), (w, 0.008, h), overhead.rot)
# (v runs toward the pilot's head, u to the right: read with the head
# tipped back, the panel's top is the end nearest.)
overhead.text(0, 0.272, 'OVERHEAD', 0.0078, INK_DIM)
overhead.box_outline(0, 0.205, 0.27, 0.1)
overhead.text(0, 0.243, 'EXTERIOR LIGHTS', 0.0068)
for i, s in enumerate(('NAV', 'STROBE', 'FLOOD', 'LAND')):
    toggle(overhead, -0.099 + i * 0.066, 0.19, s)
overhead.box_outline(0, 0.075, 0.27, 0.13)
overhead.text(0, 0.128, 'CABIN', 0.0068)
knob(overhead, -0.075, 0.075, 0.013, 'TEMP', ticks=9, labels=['C', '', '', '', 'H'])
knob(overhead, 0.0, 0.075, 0.013, 'FAN', ticks=5, labels=['0', '', '3'])
toggle(overhead, 0.075, 0.07, 'DOME')
overhead.box_outline(0, -0.065, 0.27, 0.12)
overhead.text(0, -0.017, 'CIRCUIT BREAKERS', 0.0068)
for r_, row in enumerate((('AVNX', 'NAV', 'COMM', 'SCOPE', 'LOG'), ('RCS', 'GEAR', 'HEAT', 'O2', 'PUMP'))):
    for c_, s in enumerate(row):
        u, v = -0.104 + c_ * 0.052, -0.05 - r_ * 0.045
        at = overhead.at(u, v, 0.0)
        n = overhead.normal()
        kit.cylinder(m('metal_dark'), at, at + n * 0.004, 0.0085, 12)
        kit.cylinder(m('anodized'), at + n * 0.004, at + n * (0.014 if (r_, c_) != (1, 3) else 0.022), 0.0055, 10)
        overhead.text(u, v + 0.015, s, 0.0055, INK_DIM)
        overhead.text(u, v - 0.0145, '5' if r_ == 0 else '10', 0.005, INK_DIM)
overhead.box_outline(0, -0.215, 0.27, 0.13)
overhead.text(0, -0.162, 'FIRE', 0.0068, RED)
toggle(overhead, -0.06, -0.225, 'ENG', guard=True)
toggle(overhead, 0.0, -0.225, 'BAY', guard=True)
annunciator(overhead, 0.08, -0.205, 0.06, 0.026, 'EXT\nARMED', AMBER)
annunciator(overhead, 0.08, -0.245, 0.06, 0.026, 'BTL\nLOW', AMBER)

# Two dome lights in the roof either side of the console's back end, and a
# map light on a stalk by each.
dome = []
for sx in (-1, 1):
    at = roof(3.56, 90.0 + sx * 18.0, SHELL)
    inward = (roof(3.56, 90.0 + sx * 18.0, SHELL + 0.1) - at).normalized()
    kit.cylinder(m('metal_dark'), at, at + inward * 0.018, 0.05, 20)
    dome.append((at + inward * 0.018, at + inward * 0.026))
own('dome_lamp', 'lamp', lambda bm: [kit.cylinder(bm, a, b, 0.04, 20) for a, b in dome])

# Grab handles on the roof either side, where a hand goes climbing in.
for sx in (-1, 1):
    t = 90.0 + sx * 34.0
    ends = [roof(y, t, SHELL) for y in (3.12, 3.32)]
    inward = (roof(3.22, t, SHELL + 0.1) - roof(3.22, t, SHELL)).normalized()
    for e in ends:
        kit.cylinder(m('anodized'), e, e + inward * 0.05, 0.009, 10)
        kit.cylinder(m('metal_dark'), e, e + inward * 0.006, 0.02, 12)
    kit.cylinder(m('rubber'), ends[0] + inward * 0.05, ends[1] + inward * 0.05, 0.014, 12)

# --- Behind the seat: the well, the ladder, the back wall ----------------------------------------
# The hatch (made by the game, hinged at y 1.0, 1.6 m long) opens into a
# shaft from the belly (z -0.5) up to the floor; a striped rim round it.

WELL_Y0, WELL_Y1 = 1.0, 2.6
for sx in (-1, 1):
    kit.box(m('cockpit_paint'), (sx * 0.54, (WELL_Y0 + WELL_Y1) / 2, -0.04), (0.03, WELL_Y1 - WELL_Y0, 0.92))
kit.box(m('cockpit_paint'), (0, WELL_Y0 - 0.02, -0.04), (1.1, 0.03, 0.92))
kit.box(m('cockpit_paint'), (0, WELL_Y1 + 0.02, -0.04), (1.1, 0.03, 0.92))
kit.box(m('metal_dark'), (0, WELL_Y1, 0.2), (0.16, 0.03, 0.08))
kit.box(m('floor'), (0, (WELL_Y1 + SEAT_Y - 0.4) / 2 + 0.05, FLOOR_Z), (1.12, 0.3, 0.03))
for sx in (-1, 1):
    kit.box(m('hazard'), (sx * 0.5, (WELL_Y0 + WELL_Y1) / 2, FLOOR_Z + 0.005), (0.08, WELL_Y1 - WELL_Y0, 0.02))
kit.box(m('hazard'), (0, WELL_Y1 - 0.03, FLOOR_Z + 0.005), (1.08, 0.06, 0.02))
kit.box(m('hazard'), (0, WELL_Y0 + 0.05, FLOOR_Z + 0.005), (1.08, 0.08, 0.02))
for sx in (-1, 1):
    kit.box(m('metal'), (sx * 0.2, WELL_Y0 + 0.07, 0.25), (0.03, 0.03, 1.5))
for k in range(7):
    kit.cylinder(m('metal'), (-0.2, WELL_Y0 + 0.08, -0.35 + k * 0.22), (0.2, WELL_Y0 + 0.08, -0.35 + k * 0.22), 0.014, 8)
kit.box(m('cockpit_paint'), (0, WELL_Y0 - 0.02, 0.9), (1.16, 0.04, 0.96))
for x in (-0.4, 0.0, 0.4):
    beam(m('cockpit_paint'), (x, WELL_Y0 + 0.01, 0.44), (x, WELL_Y0 + 0.01, 1.36), 0.045, 0.03)
# The ship log's terminal: a screen in a black case, a keyboard shelf.
kit.box(m('anodized'), (0.32, WELL_Y0 + 0.08, 1.04), (0.36, 0.12, 0.3))
own('screen_log', 'screen_status', lambda bm: kit.box(bm, (0.32, WELL_Y0 + 0.143, 1.05), (0.28, 0.004, 0.2)))
kit.box(m('cockpit_paint'), (0.32, WELL_Y0 + 0.2, 0.86), (0.34, 0.2, 0.025))
for i in range(8):
    kit.box(m('anodized'), (0.2 + i * 0.034, WELL_Y0 + 0.22, 0.877), (0.026, 0.05, 0.012))
# A shelf: a lamp, a mug, a hand-carved bird somebody gave the pilot.
kit.box(m('cockpit_paint'), (-0.3, WELL_Y0 + 0.1, 1.0), (0.4, 0.16, 0.025))
kit.cylinder(m('metal'), (-0.42, WELL_Y0 + 0.1, 1.013), (-0.42, WELL_Y0 + 0.1, 1.12), 0.01, 8)
own('cabin_lamp', 'lamp', lambda bm: kit.sphere(bm, (-0.42, WELL_Y0 + 0.1, 1.15), 0.04, 12))
kit.cylinder(m('paint_ember'), (-0.3, WELL_Y0 + 0.1, 1.013), (-0.3, WELL_Y0 + 0.1, 1.09), 0.03, 12)
kit.sphere(m('beam'), (-0.17, WELL_Y0 + 0.1, 1.05), 0.03, 10, (1.4, 0.8, 0.9))
kit.sphere(m('beam'), (-0.13, WELL_Y0 + 0.1, 1.08), 0.018, 8)

pack()
for face, bm, f, corners in pending:
    uv = bm.loops.layers.uv.verify()
    for loop, (su, sv) in zip(f.loops, corners):
        x, y = face.a(su * face.w / 2, sv * face.h / 2)
        loop[uv].uv = (x / ATLAS_M, y / ATLAS_M)
for name, bm in mats.items():
    o = kit.part(f'cockpit_{name}', bm, name)
    for mod in list(o.modifiers):
        o.modifiers.remove(mod)
    for p in o.data.polygons:
        p.use_smooth = name in ('padding', 'headliner', 'rubber', 'extinguisher', 'cable', 'loom_ember', 'loom_ion', 'pipe_steel', 'metal')

# The needle: its own object, origin at the dial's centre, turning about its
# local +Z (the dial's face normal).
bm = bmesh.new()
kit.box(bm, (0, dr * 0.4, 0), (0.0035, dr * 0.8, 0.002))
kit.cylinder(bm, (0, 0, -0.001), (0, 0, 0.003), 0.006, 10)
needle = kit.part('dial_needle', bm, 'needle')
for mod in list(needle.modifiers):
    needle.modifiers.remove(mod)
n = right.normal()
pivot = right.at(du, dv, 0.0195)
basis = n.to_track_quat('Z', 'Y').to_matrix()
up_face = right.rot @ V((0, 0, 1))
yl = basis @ V((0, 1, 0))
ang = math.atan2((yl.cross(up_face)).dot(n), yl.dot(up_face))
basis = Matrix.Rotation(ang, 3, n) @ basis
needle.matrix_world = Matrix.Translation(pivot) @ basis.to_4x4()


def game(p):
    return (round(p.x, 4), round(p.z, 4), round(-p.y, 4))


for label, panel, (uu, vv, ww, hh) in (('main', centre, SCREEN_MAIN), ('status', left, SCREEN_STATUS), ('nav', right, SCREEN_NAV)):
    print('SCREEN', label, 'at', game(panel.at(uu, vv, 0.026)), 'normal', game(panel.normal()), 'size', (ww, hh))
# --- Ambient occlusion --------------------------------------------------------------------------
# The cockpit is lit live (the Lantern swings through the canopy as she turns),
# so only the occlusion is baked, the darkening into every corner, under the
# glareshield, round each key and switch, that live light cannot give: on a
# second UV set ('lm'), all of it packed into one 1K map (bake_kit.ao_map),
# beside the scans as kestrel/cockpit_ao.png. KestrelSkin lays it on the
# scans. The moving needle, the screens (the game draws over them) and the
# lit print are not baked; the dial's glass is hidden from the rays.
import bake_kit as K  # noqa: E402
K.scene = bpy.context.scene
NOT_BAKED = ('dial_needle', 'screen_main', 'screen_status', 'screen_nav', 'screen_log', 'alarm_lamp')
for o in K.scene.objects:
    if o.type == 'MESH' and o.data.materials and o.data.materials[0] and o.data.materials[0].name == 'glass':
        o.hide_render = True
baked = [o for o in K.prepare_meshes() if o.name not in NOT_BAKED and not o.hide_render]
for o in baked:
    o['unwrap'] = True
AO_OUT = os.path.join(os.path.dirname(os.path.abspath(OUT)), 'kestrel', 'cockpit_ao.png')
K.ao_map(baked, 'cockpit_ao', 1024, 128, AO_OUT, distance=0.35)
for o in K.scene.objects:
    o.hide_render = False
for ob in baked:
    for slot in ob.material_slots:
        if slot.material and slot.material.node_tree:
            for name in ('LM', 'LMUV'):
                n = slot.material.node_tree.nodes.get(name)
                if n:
                    slot.material.node_tree.nodes.remove(n)
print('cockpit: occlusion', AO_OUT, len(baked), 'parts')
kit.export(OUT)
print('cockpit: model', OUT, 'atlas items', len(items))

# --- Render the atlas ----------------------------------------------------------------------------

kit.reset()
scene = bpy.context.scene
fonts = {}


def font(path):
    if path not in fonts:
        fonts[path] = bpy.data.fonts.load(path)
    return fonts[path]


_flat = {}


def flat(col):
    key = tuple(round(c, 4) for c in col)
    if key not in _flat:
        mt = bpy.data.materials.new('c%d' % len(_flat))
        mt.use_nodes = True
        nt = mt.node_tree
        nt.nodes.clear()
        em = nt.nodes.new('ShaderNodeEmission')
        em.inputs['Color'].default_value = (*srgb(col), 1)
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(em.outputs[0], out.inputs['Surface'])
        _flat[key] = mt
    return _flat[key]


def worn(col):
    """Panel paint, mottled and scuffed a little (noise in the colour)."""
    key = ('worn',) + tuple(round(c, 4) for c in col)
    if key not in _flat:
        mt = bpy.data.materials.new('w%d' % len(_flat))
        mt.use_nodes = True
        nt = mt.node_tree
        nt.nodes.clear()
        tc = nt.nodes.new('ShaderNodeTexCoord')
        nz = nt.nodes.new('ShaderNodeTexNoise')
        nz.inputs['Scale'].default_value = 140.0
        nz.inputs['Detail'].default_value = 8.0
        nt.links.new(tc.outputs['Object'], nz.inputs['Vector'])
        nz2 = nt.nodes.new('ShaderNodeTexNoise')
        nz2.inputs['Scale'].default_value = 900.0
        nt.links.new(tc.outputs['Object'], nz2.inputs['Vector'])
        mx = nt.nodes.new('ShaderNodeMath')
        mx.operation = 'MULTIPLY_ADD'
        nt.links.new(nz.outputs['Fac'], mx.inputs[0])
        mx.inputs[1].default_value = 0.28
        mx.inputs[2].default_value = 0.84
        mx2 = nt.nodes.new('ShaderNodeMath')
        mx2.operation = 'MULTIPLY_ADD'
        nt.links.new(nz2.outputs['Fac'], mx2.inputs[0])
        mx2.inputs[1].default_value = 0.12
        nt.links.new(mx.outputs[0], mx2.inputs[2])
        rgb = nt.nodes.new('ShaderNodeRGB')
        rgb.outputs[0].default_value = (*srgb(col), 1)
        mul = nt.nodes.new('ShaderNodeVectorMath')
        mul.operation = 'SCALE'
        nt.links.new(rgb.outputs[0], mul.inputs[0])
        nt.links.new(mx2.outputs[0], mul.inputs['Scale'])
        em = nt.nodes.new('ShaderNodeEmission')
        nt.links.new(mul.outputs[0], em.inputs['Color'])
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(em.outputs[0], out.inputs['Surface'])
        _flat[key] = mt
    return _flat[key]


meshes = {}
for it in items:
    kind, face = it[0], it[1]
    if not face.used:
        continue
    x, y = face.a(it[2], it[3])
    it = (kind, x, y) + it[4:]
    if kind == 'rect':
        _, x, y, w, h, col, layer, ang = it
        bm = bmesh.new()
        r = bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=0.5)
        bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, layer * 1e-4)) @ Matrix.Rotation(ang, 4, 'Z') @ Matrix.Diagonal((w, h, 1, 1)), verts=r['verts'])
        me = bpy.data.meshes.new('r')
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new('r', me)
        scene.collection.objects.link(o)
        me.materials.append(worn(col) if layer <= 1 else flat(col))
    elif kind == 'circle':
        _, x, y, r_, col, layer = it
        bm = bmesh.new()
        res = bmesh.ops.create_circle(bm, cap_ends=True, segments=16, radius=r_)
        bmesh.ops.translate(bm, vec=(x, y, layer * 1e-4), verts=res['verts'])
        me = bpy.data.meshes.new('c')
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new('c', me)
        scene.collection.objects.link(o)
        me.materials.append(flat(col))
    elif kind == 'text':
        _, x, y, s, size, col, align, fpath = it
        cu = bpy.data.curves.new('t', 'FONT')
        cu.body = s
        cu.font = font(fpath)
        cu.size = size * 1.35
        cu.align_x = align
        cu.align_y = 'BOTTOM'
        o = bpy.data.objects.new('t', cu)
        o.location = (x, y, 6e-4)
        scene.collection.objects.link(o)
        cu.materials.append(flat(col))

cam_d = bpy.data.cameras.new('atlas')
cam_d.type = 'ORTHO'
cam_d.ortho_scale = ATLAS_M
cam = bpy.data.objects.new('atlas', cam_d)
cam.location = (ATLAS_M / 2, ATLAS_M / 2, 1.0)
scene.collection.objects.link(cam)
scene.camera = cam
w = bpy.data.worlds.new('black')
w.use_nodes = True
w.node_tree.nodes['Background'].inputs['Color'].default_value = (0.01, 0.01, 0.011, 1)
scene.world = w
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 6
scene.cycles.use_denoising = False
scene.cycles.max_bounces = 0
scene.render.resolution_x = ATLAS_PX
scene.render.resolution_y = ATLAS_PX
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = 'Standard'
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGB'
scene.render.filepath = ATLAS_OUT
bpy.ops.render.render(write_still=True)
print('cockpit: atlas', ATLAS_OUT)
