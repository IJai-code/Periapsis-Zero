class_name KestrelScreens
extends Node
## The Kestrel's three cockpit screens, live: drawn in 2D into small textures
## a dozen times a second and laid over the dash's glass.
##
## The main screen (middle) is what you fly by: a horizon that tilts and
## climbs with her against the world below, her speed, height and sink, the
## locked world and how fast she is closing on it, and what the assist or
## the autopilot is doing; low over the ground it turns into the landing
## screen, the sink rate big and coloured. The status screen (left) is the
## ship: hull, gear, hatch, assist, and the keys for each. The navigation
## screen (right) is the Reach from above: the Lantern, every world on its
## orbit, her among them, and her own orbit's low and high points about the
## world she is falling round (periapsis and apoapsis).

const MAIN_PX := Vector2i(480, 316)
const STATUS_PX := Vector2i(300, 260)
const NAV_PX := Vector2i(300, 260)

var ship: ReachShip
var _main_vp: SubViewport
var _status_vp: SubViewport
var _nav_vp: SubViewport
var _main: Control
var _status: Control
var _nav: Control
var _orbits := {}
var _t := 0.0
var _blink := 0.0

static func make(s: ReachShip, on: Node3D, main_at: Transform3D, main_size: Vector2, status_at: Transform3D, status_size: Vector2, nav_at: Transform3D, nav_size: Vector2) -> KestrelScreens:
	var k := KestrelScreens.new()
	k.ship = s
	s.add_child(k)
	k._main_vp = k._viewport(MAIN_PX)
	k._status_vp = k._viewport(STATUS_PX)
	k._nav_vp = k._viewport(NAV_PX)
	k._main = k._canvas(k._main_vp, k._paint_main)
	k._status = k._canvas(k._status_vp, k._paint_status)
	k._nav = k._canvas(k._nav_vp, k._paint_nav)
	k._quad(on, k._main_vp, main_at, main_size)
	k._quad(on, k._status_vp, status_at, status_size)
	k._quad(on, k._nav_vp, nav_at, nav_size)
	return k

func _viewport(px: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	return vp

func _canvas(vp: SubViewport, paint: Callable) -> Control:
	var c := Control.new()
	c.size = Vector2(vp.size)
	c.draw.connect(paint)
	vp.add_child(c)
	return c

func _quad(on: Node3D, vp: SubViewport, at: Transform3D, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = vp.get_texture()
	m.albedo_color = Color(1.25, 1.25, 1.25)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(mi)
	mi.transform = at

## Redrawn a dozen times a second while she is flown from inside.
func tick(dt: float) -> void:
	_t -= dt
	_blink += dt
	if _t > 0.0:
		return
	_t = 0.08
	_main.queue_redraw()
	_status.queue_redraw()
	_main_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_status_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# The map moves slowly: a third as often.
	_nav_n = (_nav_n + 1) % 3
	if _nav_n == 0:
		_nav.queue_redraw()
		_nav_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
var _nav_n := 0

const BG := Color(0.03, 0.07, 0.09)
const INK := Color(0.72, 0.93, 1.0)
const DIM := Color(0.72, 0.93, 1.0, 0.45)
const OK := Color(0.55, 1.0, 0.62)
const WARN := Color(1.0, 0.72, 0.3)
const BAD := Color(1.0, 0.32, 0.22)

func _text(c: Control, at: Vector2, s: String, size: int, col: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	c.draw_string(Style.mono_bold if bold else Style.mono, at, s, align, width, size, col)

func _paint_main() -> void:
	var c := _main
	var w := float(MAIN_PX.x)
	var h := float(MAIN_PX.y)
	c.draw_rect(Rect2(0, 0, w, h), BG)
	var sys := ship.system
	if not sys:
		return
	var b := sys.ruling()
	var near := b.key != "lantern"
	var up := (ship.global_position - b.node.position).normalized() if near else Vector3.ZERO
	var key := ship.assist_body if ship.assist_body != "" else (ship.target if ship.target != "" else b.key)
	var v := ship.linear_velocity - (sys.world_vel(key) if sys.bodies.has(key) else Vector3.ZERO)
	var low := near and ship.altitude < 60.0 and not ship.landed
	# The horizon: tilted by her roll, raised by her nose against the world.
	var mid := Vector2(w * 0.5, h * 0.5 + 6.0)
	var r := 112.0
	if near:
		var bs := ship.global_basis
		var roll := atan2(bs.x.dot(up), bs.y.dot(up))
		var pitch := asin(clampf((-bs.z).dot(up), -1.0, 1.0))
		var dir := Vector2(cos(roll), sin(roll))
		var off := Vector2(-dir.y, dir.x) * pitch * r * 1.2
		c.draw_circle(mid, r, Color(0.07, 0.16, 0.22))
		# The ground half, as a polygon clipped by the circle (sampled).
		var poly := PackedVector2Array()
		for i in 65:
			var a := TAU * i / 64.0
			var p := mid + Vector2(cos(a), sin(a)) * r
			var side := (p - (mid + off)).dot(Vector2(-dir.y, dir.x))
			if side >= 0.0:
				poly.append(p)
			else:
				# Project onto the horizon line, inside the circle.
				var on := p - Vector2(-dir.y, dir.x) * side
				if on.distance_to(mid) <= r:
					poly.append(on)
		if poly.size() >= 3:
			c.draw_colored_polygon(poly, Color(0.2, 0.15, 0.08))
		var hl := mid + off
		c.draw_line(hl - dir * r * 1.1, hl + dir * r * 1.1, INK, 2.0)
		for k: int in [-2, -1, 1, 2]:
			var pk := hl + Vector2(-dir.y, dir.x) * (-k * r * 0.21)
			c.draw_line(pk - dir * 18.0, pk + dir * 18.0, DIM, 1.0)
		c.draw_arc(mid, r, 0.0, TAU, 64, DIM, 2.0)
	else:
		c.draw_arc(mid, r, 0.0, TAU, 64, DIM, 2.0)
		_text(c, mid + Vector2(-r, 6), "OPEN SPACE", 22, DIM, true, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	# Her own wings, fixed in the middle.
	c.draw_line(mid + Vector2(-46, 0), mid + Vector2(-14, 0), WARN, 4.0)
	c.draw_line(mid + Vector2(14, 0), mid + Vector2(46, 0), WARN, 4.0)
	c.draw_circle(mid, 4.0, WARN)
	# Left column: speed. Right column: height and sink.
	_text(c, Vector2(14, 40), "SPEED", 15, DIM)
	_text(c, Vector2(14, 72), "%d" % int(v.length()), 32, INK, true)
	_text(c, Vector2(14, 92), "m/s", 15, DIM)
	if near and ship.altitude < 100000.0:
		_text(c, Vector2(w - 14, 40), "HEIGHT", 15, DIM, false, HORIZONTAL_ALIGNMENT_RIGHT, -1)
		_text(c, Vector2(w - 160, 72), _range(maxf(ship.altitude, 0.0)), 32, INK, true, HORIZONTAL_ALIGNMENT_RIGHT, 146)
		var s := ship.sink
		var col := OK if s < 4.0 else (WARN if s < 10.0 else BAD)
		_text(c, Vector2(w - 160, 112), ("SINK %d" % int(s)) if s > 0.5 else ("RISE %d" % int(-s)) if s < -0.5 else "LEVEL", 18, col if s > 0.5 else INK, true, HORIZONTAL_ALIGNMENT_RIGHT, 146)
	# The world she is working against.
	var lines: Array = []
	if ship.target != "" and sys.bodies.has(ship.target):
		var tb: ReachBody = sys.bodies[ship.target]
		var to := sys.world(ship.target) - ship.global_position
		var d := to.length() - tb.radius
		var closing := (ship.linear_velocity - sys.world_vel(ship.target)).dot(to.normalized())
		lines.append(["LOCK " + tb.title.to_upper(), INK])
		lines.append(["%s  %+d m/s" % [_range(d), int(closing)], DIM])
	var y := h - 64.0
	for l in lines:
		_text(c, Vector2(14, y), l[0], 17, l[1], true)
		y += 22.0
	# What the assist is doing, along the bottom.
	var state := ""
	var scol := DIM
	if ship.autopilot:
		state = "AUTOPILOT"
		scol = OK
	elif not ship.assist:
		state = "ASSIST OFF"
		scol = WARN
	elif ship.assist_doing == "BRAKING":
		state = "BRAKING"
		scol = WARN if fmod(_blink, 0.6) < 0.3 else BAD
	elif ship.assist_doing != "":
		state = ship.assist_doing
		scol = OK
	elif ship.assist_body != "" and sys.bodies.has(ship.assist_body):
		state = "ASSIST · " + (sys.bodies[ship.assist_body] as ReachBody).title.to_upper()
	if state != "":
		_text(c, Vector2(w - 14, h - 42), state, 17, scol, true, HORIZONTAL_ALIGNMENT_RIGHT, -1)
	# The loop's clock, always: how long is left is the one number a pilot
	# should never have to go looking for. The glass's upper edge sits under
	# the dash's bezel, so the strip starts low enough to be actually seen.
	var root := ship.get_tree().get_first_node_in_group("reach_root")
	if root and root.system:
		var left := maxf(ReachSystem.LOOP - float(root.system.t), 0.0)
		c.draw_rect(Rect2(w * 0.5 - 56, 38, 112, 22), Color(0, 0, 0, 0.62))
		_text(c, Vector2(w * 0.5 - 80, 56), "%02d:%02d" % [int(left) / 60, int(left) % 60], 20, WARN if left < 120.0 else INK, true, HORIZONTAL_ALIGNMENT_CENTER, 160)
	if low:
		# The landing screen: the sink rate, big, under the clock.
		var s2 := ship.sink
		var col2 := OK if s2 < 3.0 else (WARN if s2 < 7.0 else BAD)
		c.draw_rect(Rect2(w * 0.5 - 92, 66, 184, 32), Color(0, 0, 0, 0.55))
		_text(c, Vector2(w * 0.5 - 92, 90), "LANDING  %.1f" % maxf(s2, 0.0), 20, col2, true, HORIZONTAL_ALIGNMENT_CENTER, 184)
	if ship.landed:
		c.draw_rect(Rect2(w * 0.5 - 92, 66, 184, 32), Color(0, 0, 0, 0.55))
		_text(c, Vector2(w * 0.5 - 92, 90), "LANDED  ·  E", 20, OK, true, HORIZONTAL_ALIGNMENT_CENTER, 184)
	# Scan lines, faintly.
	for yy in range(0, int(h), 4):
		c.draw_line(Vector2(0, yy), Vector2(w, yy), Color(0, 0, 0, 0.12), 1.0)

## The left glass is two clocks: Home's, and the ship. Home's years and
## months turn on a counter whose month wheel rolls as you fly (a month
## every 30 s, faster near the Nadir), Wren's age under it, Home's air
## under that. The cost of every minute, where the pilot's eye falls.
func _paint_status() -> void:
	var c := _status
	var w := float(STATUS_PX.x)
	var h := float(STATUS_PX.y)
	c.draw_rect(Rect2(0, 0, w, h), Color(0.035, 0.03, 0.02))
	var amber := Color(1.0, 0.74, 0.38)
	var ad := Color(1.0, 0.74, 0.38, 0.5)
	var g := Color(0.62, 0.93, 1.0)
	var gd := Color(0.62, 0.93, 1.0, 0.45)
	var r := ship.get_tree().get_first_node_in_group("reach_root") if ship.is_inside_tree() else null
	var home: HomeClock = r.get("home") if r else null
	var years: float = home.years if home else 0.0
	_text(c, Vector2(14, 34), "HOME", 14, ad, true)
	_text(c, Vector2(0, 34), "AIR %d Y" % int(ceil(maxf(HomeClock.LIMIT - years, 0.0))), 14, ad, true, HORIZONTAL_ALIGNMENT_RIGHT, w - 14.0)
	# The counter: years, then a month wheel that rolls.
	var whole: int = int(floor(years))
	var months: float = (years - float(whole)) * 12.0
	_text(c, Vector2(14, 76), "+%02d" % whole, 34, amber, true)
	_text(c, Vector2(84, 76), "Y", 16, ad, true)
	var box := Rect2(110, 44, 52, 40)
	c.draw_rect(box, Color(amber, 0.08))
	var m0 := int(floor(months)) % 12
	var roll: float = months - floor(months)
	# Only the last tenth of each month turns the wheel, as a counter does.
	var k: float = smoothstep(0.9, 1.0, roll)
	for i in 2:
		var mm := (m0 + i) % 12
		var y := 76.0 - k * 36.0 + i * 36.0
		if y > box.position.y + 4.0 and y - 28.0 < box.end.y:
			_text(c, Vector2(116, y), "%02d" % mm, 34, amber if i == 0 else Color(amber, 0.85), true)
	c.draw_rect(Rect2(110, 40, 52, 6), Color(0.035, 0.03, 0.02))
	c.draw_rect(Rect2(110, 84, 52, 10), Color(0.035, 0.03, 0.02))
	c.draw_rect(box, Color(amber, 0.35), false, 1.0)
	_text(c, Vector2(168, 76), "M", 16, ad, true)
	_text(c, Vector2(14, 110), "WREN", 16, ad, true)
	_text(c, Vector2(76, 110), "%d" % (9 + whole), 20, amber, true)
	# Home's air, a bar that empties.
	c.draw_rect(Rect2(118, 98, 168, 8), Color(amber, 0.12))
	c.draw_rect(Rect2(118, 98, 168.0 * clampf(1.0 - years / HomeClock.LIMIT, 0.0, 1.0), 8), Color(amber, 0.7))
	c.draw_line(Vector2(14, 124), Vector2(w - 14, 124), Color(gd, 0.3), 1.0)
	# The ship.
	var hull := int(ship.integrity)
	_text(c, Vector2(14, 148), "HULL", 15, gd)
	var hc := g if hull > 60 else (WARN if hull > 30 else BAD)
	c.draw_rect(Rect2(70, 136, 160, 14), Color(g, 0.15))
	c.draw_rect(Rect2(70, 136, 160.0 * clampf(ship.integrity / 100.0, 0.0, 1.0), 14), hc)
	_text(c, Vector2(238, 148), "%d%%" % hull, 15, hc, true)
	var y2 := 170.0
	for row: Array in [["GEAR", "DOWN" if ship.landed else "UP", "ASSIST", "ON" if ship.assist else "OFF"], ["PILOT", "AUTO" if ship.autopilot else "YOU", "", ""]]:
		_text(c, Vector2(14, y2), row[0], 14, gd)
		_text(c, Vector2(76, y2), row[1], 14, g, true)
		if row[2] != "":
			_text(c, Vector2(150, y2), row[2], 14, gd)
			_text(c, Vector2(222, y2), row[3], 14, g, true)
		y2 += 19.0
	var keys := ["T lock   G autopilot   F match", "R assist   V outside" + ("   E leave" if ship.landed else "")]
	y2 += 4.0
	for kk: String in keys:
		_text(c, Vector2(14, y2), kk, 13, gd)
		y2 += 16.0
	for yy in range(0, int(h), 4):
		c.draw_line(Vector2(0, yy), Vector2(w, yy), Color(0, 0, 0, 0.12), 1.0)

## The Reach from above (the orbits' plane, Y up), radii square-rooted so
## the inner worlds and the Nadir's far one both fit.
const NAV_R := 112.0
const NAV_FAR := 17500.0
const NAV_TAGS := {"phantom": "PHN", "hearthstone": "HRT", "ashfall": "ASH", "verdance": "VRD", "wanderer": "WND", "nadir": "NDR"}

func _nav_pt(p: Vector3, mid: Vector2) -> Vector2:
	var flat := Vector2(p.x, p.z)
	var d := flat.length()
	if d < 1.0:
		return mid
	return mid + flat / d * NAV_R * sqrt(minf(d / NAV_FAR, 1.2))

func _paint_nav() -> void:
	var c := _nav
	var w := float(NAV_PX.x)
	var h := float(NAV_PX.y)
	c.draw_rect(Rect2(0, 0, w, h), Color(0.012, 0.03, 0.045))
	var sys := ship.system
	if not sys:
		return
	var mid := Vector2(w * 0.5, h * 0.5 + 14.0)
	# Range rings and the Lantern.
	for k in 4:
		c.draw_arc(mid, NAV_R * (k + 1) / 4.0, 0.0, TAU, 48, Color(INK, 0.07), 1.0)
	c.draw_line(mid - Vector2(NAV_R, 0), mid + Vector2(NAV_R, 0), Color(INK, 0.06), 1.0)
	c.draw_line(mid - Vector2(0, NAV_R), mid + Vector2(0, NAV_R), Color(INK, 0.06), 1.0)
	c.draw_circle(mid, 7.0, Color(1.0, 0.6, 0.25, 0.25))
	c.draw_circle(mid, 3.5, Color(1.0, 0.82, 0.5))
	for key: String in NAV_TAGS:
		if not sys.bodies.has(key):
			continue
		var b: ReachBody = sys.bodies[key]
		if not _orbits.has(key):
			var pts := PackedVector2Array()
			var per := b.orbit.period()
			for i in 97:
				pts.append(_nav_pt(b.orbit.position(per * i / 96.0), Vector2.ZERO))
			_orbits[key] = pts
		var pts: PackedVector2Array = _orbits[key]
		var tgt := key == ship.target
		var ring := PackedVector2Array()
		for q in pts:
			ring.append(q + mid)
		c.draw_polyline(ring, Color(INK, 0.5 if tgt else 0.2), 1.0)
		var at := _nav_pt(sys.helio(key), mid)
		var col := Color(1.0, 0.72, 0.3) if tgt else (Color(0.75, 0.5, 1.0) if key == "nadir" else INK)
		c.draw_circle(at, 3.0, col)
		if tgt:
			c.draw_arc(at, 7.0, 0.0, TAU, 16, col, 1.0)
		_text(c, at + Vector2(6, -5), NAV_TAGS[key], 11, Color(col, 0.85), tgt)
	# Her: where she is about the Lantern, her heading.
	var me := ship.global_position + sys.helio(sys.ref)
	var sp := _nav_pt(me, mid)
	var vel := ship.linear_velocity + sys.helio_vel(sys.ref)
	var dir := Vector2(vel.x, vel.z).normalized() if Vector2(vel.x, vel.z).length() > 0.5 else Vector2.UP
	var side := Vector2(-dir.y, dir.x)
	c.draw_colored_polygon(PackedVector2Array([sp + dir * 7.0, sp - dir * 4.0 + side * 4.0, sp - dir * 4.0 - side * 4.0]), Color(0.55, 1.0, 0.62))
	# Her orbit about the world ruling her: periapsis and apoapsis heights.
	var b := sys.ruling()
	var head := "REACH  ·  HELIOCENTRIC"
	var pe := "--"
	var ap := "--"
	if b.key != "lantern" and ship.landed:
		head = "SURFACE  ·  " + b.title.to_upper()
		pe = "LANDED"
	elif b.key != "lantern":
		head = "ORBIT  ·  " + b.title.to_upper()
		var r := ship.global_position - b.node.position
		var v := ship.linear_velocity - sys.world_vel(b.key)
		var mu := b.gm
		var en := v.length_squared() * 0.5 - mu / maxf(r.length(), 1.0)
		var hh := r.cross(v).length()
		var ecc := sqrt(maxf(0.0, 1.0 + 2.0 * en * hh * hh / (mu * mu)))
		if en < 0.0:
			var sa := -mu / (2.0 * en)
			pe = _range(sa * (1.0 - ecc) - b.radius) if sa * (1.0 - ecc) > b.radius else "IMPACT"
			ap = _range(sa * (1.0 + ecc) - b.radius)
		else:
			var p := hh * hh / mu
			var q := p / (1.0 + ecc) - b.radius
			pe = _range(q) if q > 0.0 else "IMPACT"
			ap = "ESCAPE"
	_text(c, Vector2(12, 22), head, 13, DIM, true)
	var root := ship.get_tree().get_first_node_in_group("reach_root")
	if root and root.system:
		var left := maxf(ReachSystem.LOOP - float(root.system.t), 0.0)
		_text(c, Vector2(w - 12, 22), "T-%02d:%02d" % [int(left) / 60, int(left) % 60], 13, WARN if left < 120.0 else INK, true, HORIZONTAL_ALIGNMENT_RIGHT, -1)
	c.draw_line(Vector2(12, 30), Vector2(w - 12, 30), Color(INK, 0.18), 1.0)
	_text(c, Vector2(12, h - 12), "PE " + pe, 13, BAD if pe == "IMPACT" else (DIM if pe == "LANDED" else OK), true)
	_text(c, Vector2(w - 12, h - 12), "AP " + ap, 13, INK, true, HORIZONTAL_ALIGNMENT_RIGHT, -1)
	for yy in range(0, int(h), 4):
		c.draw_line(Vector2(0, yy), Vector2(w, yy), Color(0, 0, 0, 0.12), 1.0)

static func _range(d: float) -> String:
	return "%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0)
