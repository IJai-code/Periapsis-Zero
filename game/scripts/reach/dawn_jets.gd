class_name DawnJets
extends Node3D
## Dawn on an airless world of dark dust (Ashfall; the Wanderer by day).
## Ice frozen into the ground overnight turns to gas under the crust when
## the Lantern's first light warms it, and breaks out through vents,
## throwing the dust up in a fountain. There is no air: no billows, no
## drift. Every grain flies its own arc and falls back in a ring round the
## vent, as Io's plumes and the jets at Mars's south pole do, and the
## sunlit dust shines against the black sky.
##
## Each vent fires a little after the sun clears its horizon (the ground
## has to warm), hardest early, and dies as the sun climbs. The vents are
## spread round the world, and a world here turns its face to the Lantern
## once a loop, so the dawn line always has a few going: from space, a
## line of fountains along the edge of the light. Ashfall's wreck gets its
## own, two of them, seen from the hull at its sunrise (12:23 of the loop).
##
## The Wanderer's are a comet's: the gas leaves faster than the comet can
## hold it (it escapes at about 16 m/s), so its jets do not fall back but
## stream away in straight widening columns, all through its sunlit side,
## and only while it is near the Lantern; out past the inner worlds the
## ice is too cold to stir.

## [vents, seed, launch speed m/s, grain size m, tint, escapes]
const KINDS := {
	"ashfall": [22, 41, 19.0, 0.5, Color(0.56, 0.5, 0.44), false],
	"wanderer": [12, 7, 34.0, 0.45, Color(0.82, 0.88, 0.96), true],
}
## Grains in the air at once from one vent at its height. (420 grains of a
## metre and a half read as a handful of glitter, not a spray of dust,
## 2026-12-19: more and finer, and a haze for what is finer still.)
const GRAINS := 900
## Each world's grain material (lit here), for other grains on it to share
## (AshSink's).
static var grain_mats := {}

var key := ""
var reach: Node
var _body: ReachBody
var _mat: ShaderMaterial
var _vents: Array = []   # [CPUParticles3D, up, starts at (deg), lasts (deg), speed, phase, haze, haze material]
var _t := 0.0
var active := 0
var _escapes := false

static func make(world_key: String) -> DawnJets:
	var j := DawnJets.new()
	j.key = world_key
	j.name = "DawnJets"
	return j

func _ready() -> void:
	reach = get_tree().get_first_node_in_group("reach_root")
	_body = reach.system.bodies[key]
	var spec: Array = KINDS[key]
	_escapes = spec[5]
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/reach/dust_grain.gdshader")
	_mat.set_shader_parameter("tint", spec[4])
	_mat.set_shader_parameter("world_r", _body.radius)
	grain_mats[key] = _mat
	if key == "ashfall":
		AshSink.lend(_mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = spec[1]
	var keep_off: Array[Vector3] = []
	for mark in Worlds.landmarks(key):
		keep_off.append(Worlds.place(_body, mark).origin.normalized())
	var dirs: Array[Vector3] = []
	var tries := 0
	while dirs.size() < int(spec[0]) and tries < 400:
		tries += 1
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.8, 0.8), rng.randf_range(-1, 1)).normalized()
		var ok := true
		for k in keep_off:
			if d.angle_to(k) < deg_to_rad(28.0):
				ok = false
		for o in dirs:
			if d.angle_to(o) < deg_to_rad(24.0):
				ok = false
		if ok:
			dirs.append(d)
	for d in dirs:
		# A comet's go on through its whole morning; Ashfall's are spent
		# once the ground under the crust has warmed through.
		# (Drawn in this order: Ashfall's vents are where its check found
		# the dawn line never empty.)
		var starts := rng.randf_range(0.5, 3.5)
		var lasts := rng.randf_range(14.0, 24.0) * (3.1 if _escapes else 1.0)
		_vent(d, starts, lasts, float(spec[2]) * rng.randf_range(0.8, 1.15), float(spec[3]), rng)
	# The wreck's two, toward its sunrise, firing as the Lantern clears the
	# hull. (Placed off its far side they came 130 s after the sunrise
	# there, 2026-12-19: the light reaches the ground to the east first.)
	if key == "ashfall" and Worlds.landmarks(key).has("wreck"):
		var c := Worlds.place(_body, "wreck")
		var up := c.origin.normalized()
		var east := _sunrise_side(up)
		var north := up.cross(east).normalized()
		for k in 2:
			var off := (east * (0.8 if k == 0 else 0.55) + north * (0.6 if k == 0 else -0.85)).normalized()
			var d := up.rotated(up.cross(off).normalized(), (48.0 + 16.0 * k) / _body.radius)
			_vent(d, 0.6 + 1.2 * k, 22.0, float(spec[2]) * (1.05 - 0.15 * k), float(spec[3]), rng)

## The way the Lantern comes up over the ground at `up` (the world's own
## space): the sun's bearing a moment after it clears that horizon.
func _sunrise_side(up: Vector3) -> Vector3:
	var inv := (get_parent() as Node3D).global_basis.inverse() if get_parent() is Node3D else Basis()
	var prev := 1.0
	var t := 0.0
	while t < ReachSystem.LOOP * 2.0:
		var sun := (inv * -_body.orbit.position(t)).normalized()
		var e := up.dot(sun)
		if prev < 0.0 and e >= 0.0:
			var flat := sun - up * up.dot(sun)
			if flat.length() > 0.01:
				return flat.normalized()
		prev = e
		t += 5.0
	return up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()

## A vent where the ground meets direction `d` (the world's own space).
func _vent(d: Vector3, starts: float, lasts: float, speed: float, size: float, rng: RandomNumberGenerator) -> void:
	var g := _body.gm / (_body.radius * _body.radius)
	var h := Worlds.height(key, d, _body.radius)
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = _mat
	p.mesh = q
	p.local_coords = true
	p.amount = GRAINS
	# A grain's flight up and back down; or, where it escapes, as far out
	# as it can still be seen (about 300 m).
	p.lifetime = 300.0 / speed if _escapes else 2.0 * speed / g
	p.preprocess = 0.0
	p.explosiveness = 0.0
	p.randomness = 0.6
	p.direction = Vector3.UP
	p.spread = 7.0 if _escapes else 16.0
	p.gravity = Vector3(0, -g, 0)
	p.initial_velocity_min = speed * 0.7
	p.initial_velocity_max = speed
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size * 1.3
	p.color_ramp = Fx._ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(0.9, 0.9, 0.9, 0.75), Color(0.8, 0.8, 0.8, 0.0)])
	p.emitting = false
	p.visible = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The whole fountain, for culling: up to its top and out to its ring.
	p.visibility_aabb = AABB(Vector3(-speed * speed / g * 0.5, -2.0, -speed * speed / g * 0.5), Vector3(speed * speed / g, speed * speed / g * 0.6 + 4.0, speed * speed / g))
	if _escapes:
		p.visibility_aabb = AABB(Vector3(-60, -2, -60), Vector3(120, 310, 120))
	p.transform = Transform3D(Site.upright(d, d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)), d * (_body.radius + h - 0.3))
	p.name = "Vent%d" % _vents.size()
	add_child(p)
	# The dust too fine to see grain by grain: a lit fan over the vent, as
	# high as the grains go and as wide as they spread.
	var top := 270.0 if _escapes else speed * speed / (2.0 * g)
	var hm := ShaderMaterial.new()
	hm.shader = load("res://shaders/reach/jet_haze.gdshader")
	hm.set_shader_parameter("tint", _mat.get_shader_parameter("tint"))
	hm.set_shader_parameter("world_r", _body.radius)
	hm.set_shader_parameter("falls", 0.0 if _escapes else 1.0)
	# A comet's jet is mostly gas: far less dust in it to light.
	hm.set_meta("gain", 0.4 if _escapes else 0.9)
	var haze := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2.ONE
	haze.mesh = hq
	haze.material_override = hm
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.extra_cull_margin = top * 1.2
	haze.visible = false
	var wide := 0.32 if _escapes else 0.9
	var tall := 1.0 if _escapes else 1.15
	haze.transform = Transform3D(p.transform.basis.scaled_local(Vector3(top * wide, top * tall, 1.0)), p.transform.origin)
	add_child(haze)
	_vents.append([p, d, starts, lasts, speed, rng.randf() * TAU, haze, hm])

## How warm the world is for its vents (0 to 1): always for Ashfall; for
## a comet, only inside the inner worlds (6 km of the Lantern, waking fully
## by 2.5 km: the last few minutes of the loop, round its periapsis).
func warmth() -> float:
	if not _escapes:
		return 1.0
	var r: float = reach.system.world(key).distance_to(reach.system.world("lantern"))
	return smoothstep(6000.0, 2500.0, r)

## How hard a vent blows with the sun `e` degrees over its horizon.
static func strength(e: float, starts: float, lasts: float) -> float:
	return smoothstep(starts, starts + 2.5, e) * (1.0 - smoothstep(starts + lasts * 0.35, starts + lasts, e))

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var cam := get_viewport().get_camera_3d()
	var planet := get_parent() as Node3D
	if not cam or not planet:
		return
	# Out of sight of the world altogether: nothing to fly.
	var far := cam.global_position.distance_to(planet.global_position) > _body.radius * 40.0
	var sun: Vector3 = (planet.global_basis.inverse() * (reach.system.world("lantern") - planet.global_position)).normalized()
	_mat.set_shader_parameter("sun_dir", planet.global_basis * sun)
	_mat.set_shader_parameter("world_center", planet.global_position)
	var warm := warmth()
	active = 0
	for v: Array in _vents:
		var p: CPUParticles3D = v[0]
		var e := rad_to_deg(asin(clampf((v[1] as Vector3).dot(sun), -1.0, 1.0)))
		var s := 0.0 if far else strength(e, v[2], v[3]) * warm
		# A vent breathes: its push wavers over a few seconds.
		s *= 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.0009 + v[5])
		var on := s > 0.04
		var haze := v[6] as MeshInstance3D
		haze.visible = on
		# Grains only where they can be told apart (each vent's 900 cost
		# the frame about 0.1 ms on an M4); farther off the haze is the jet.
		var near := cam.global_position.distance_to(p.global_position) < 700.0
		on = on and near
		if s > 0.04:
			active += 1
			p.initial_velocity_max = float(v[4]) * (0.55 + 0.45 * s)
			p.initial_velocity_min = p.initial_velocity_max * 0.7
			var hm := v[7] as ShaderMaterial
			# Where the grains are not flown, the haze carries their light.
			hm.set_shader_parameter("gain", float(hm.get_meta("gain")) * (1.0 if near else 2.2))
			hm.set_shader_parameter("strength", s)
			hm.set_shader_parameter("sun_dir", planet.global_basis * sun)
			hm.set_shader_parameter("world_center", planet.global_position)
		if on != p.emitting:
			p.emitting = on
		# Keep drawing a dying one until its last grains are down.
		if on:
			p.visible = true
			p.set_meta("down_at", Time.get_ticks_msec() + int(p.lifetime * 1000.0))
		elif p.visible and Time.get_ticks_msec() > int(p.get_meta("down_at", 0)):
			p.visible = false

## The vent blowing hardest now (its place in the world's own space), or
## Vector3.ZERO if none is (for the jet view and the checks).
func strongest() -> Vector3:
	var planet := get_parent() as Node3D
	var sun: Vector3 = (planet.global_basis.inverse() * (reach.system.world("lantern") - planet.global_position)).normalized()
	var best := 0.0
	var at := Vector3.ZERO
	for v: Array in _vents:
		var e := rad_to_deg(asin(clampf((v[1] as Vector3).dot(sun), -1.0, 1.0)))
		var s := strength(e, v[2], v[3])
		if s > best:
			best = s
			at = (v[0] as Node3D).position
	return at
