class_name MeteorStorm
extends Node3D
## Every morning from 8:00 to 10:30 the dying Lantern sheds stones onto
## Hearthstone: streaks across the sky, a flash and a boom where each comes
## down, the ground shaking under you, a crater of glowing rock left behind.
## Now and then one comes in close, with a whistle a couple of seconds
## before: get clear. Each leaves a starstone in its crater to take while
## it is warm (counted across every loop; the first is a line in the ship
## log). Lives on Hearthstone's Planet; only while it is the frame's body.

const FROM := 480.0
const TO := 630.0
## How long a crater glows, and how many are kept at once.
const COOL := 110.0
const KEEP := 8

var reach: Node
var body: ReachBody
var _rng := RandomNumberGenerator.new()
var _next := 3.0
var _warned := false
var _last_t := 0.0
var _warmed := false
## Falling: [head, trail, (unused), from, to, t, duration, size, trail
## material, sparks, head material].
var _falling: Array = []
## Down: [root, glow material, usable or null, age, (unused), bed material].
var _craters: Array = []

## The starstone's rock. Built here, while the world loads: built on the
## first landing, its vertices walked in script cost that frame 40 ms.
static var _crater_rock: ArrayMesh
## The warm-up's materials, kept. A material's shader dies with its last
## material, so the glare's, freed with the warm-up, was compiled again
## on every landing (five programs, 42 ms, 2026-12-19).
static var _kept: Array = []

func _ready() -> void:
	reach = get_tree().get_first_node_in_group("reach_root")
	_rng.randomize()
	if _crater_rock == null:
		_crater_rock = KenneyKit.mesh("ph/ph-moon_rock_02", Color(0.3, 0.25, 0.22))
	if reach and reach.system:
		body = reach.system.bodies["hearthstone"]

func _process(dt: float) -> void:
	if reach == null or body == null:
		return
	var sys: ReachSystem = reach.system
	# A new morning: the sky is quiet again, the craters gone.
	if sys.t < _last_t - 5.0:
		_clear()
	_last_t = sys.t
	var on := sys.t > FROM and sys.t < TO and sys.ref == "hearthstone" and not reach.has_meta("backdrop")
	if on and not _warned:
		_warned = true
		if reach.hud:
			reach.hud.caption("Stones falling! The Lantern is shedding. Keep clear of the glow, and listen for the whistle.", 5.0)
			Sfx.play("whistle", -14.0, 0.7)
	if not on and sys.t < FROM:
		_warned = false
	# Twenty seconds before the first stone: everything a stone shows
	# (the head, its trail, a crater's glow, embers, smoke) drawn once,
	# tiny, in front of the eye, so its shaders are compiled before the
	# first one lands, not on it (a tenth of a second's stall in a browser).
	if not _warmed and sys.t > FROM - 20.0 and sys.t < FROM and sys.ref == "hearthstone":
		_warm()
	if on:
		_next -= dt
		if _next <= 0.0:
			_next = _rng.randf_range(1.8, 4.2)
			_spawn()
	_fall(dt)
	_age(dt)

func _focus() -> Node3D:
	var sys: ReachSystem = reach.system
	return sys.focus as Node3D if sys.focus and is_instance_valid(sys.focus) else null

## A stone on its way: aimed at a point some way from you (now and then
## close), coming in on a slant from high over the crater.
func _spawn() -> void:
	var f := _focus()
	if f == null:
		return
	var c := body.node.global_position
	var up := (f.global_position - c).normalized()
	var close := _rng.randf() < 0.22
	var dist := _rng.randf_range(7.0, 13.0) if close else _rng.randf_range(35.0, 260.0)
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized().rotated(up, _rng.randf() * TAU)
	var aim := (f.global_position - c + side * dist).normalized()
	# Not onto the Kestrel: a stone through her hull would end the loop
	# for nothing anyone did.
	var ship: Node3D = reach.ship
	if ship and (c + aim * body.radius).distance_to(ship.global_position) < 18.0:
		aim = (aim + side * 0.12).normalized()
	var ground := _ground(aim)
	var slant := aim.cross(side).normalized()
	var from := ground + aim * 650.0 + slant * 380.0
	_stone(from, ground, 3.2, 1.0, 9.0)
	if close:
		Sfx.play("whistle", -3.0, 1.0)

## Where a line from the centre of the world along `aim` meets the ground.
func _ground(aim: Vector3) -> Vector3:
	var c := body.node.global_position
	var ground := c + aim * (body.radius + Worlds.height(body.key, aim, body.radius))
	var q := PhysicsRayQueryParameters3D.create(ground + aim * 160.0, ground - aim * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		ground = hit.position
	return ground

## The morning's first stones (since 2026-12-19, every waking): out of the
## sky in front of the eyes as they open, a fireball coming down `dist`
## metres off along `ahead` from `eye`, `size` times a storm stone's
## impact. The seconds until it lands come back, for the waking to shake on.
func herald(eye: Vector3, ahead: Vector3, dist := 120.0, dur := 2.6, size := 2.2) -> float:
	if not _warmed:
		_warm()
	var c := body.node.global_position
	var up := (eye - c).normalized()
	var fwd := (ahead - up * ahead.dot(up)).normalized()
	var side := up.cross(fwd).normalized()
	# On the crater's floor where you can see it land, not up on the rim
	# (it came down on the rim top, 85 m over the eye and out of sight,
	# until 2026-12-19): nearest the asked-for place that is level with
	# you and in view.
	var level := (eye - c).length() - 0.4
	var ground := _ground((eye + fwd * dist - c).normalized())
	var best := INF
	var space := get_world_3d().direct_space_state
	for turn in [0.0, 0.12, -0.12, 0.25, -0.25, 0.4, -0.4]:
		for far in [dist, dist * 0.85, dist * 0.7, dist * 0.55, dist * 0.42]:
			var g := _ground((eye + fwd.rotated(up, turn) * far - c).normalized())
			var off := absf((g - c).length() - level)
			if off > 7.0:
				continue
			# Seen from a sitting eye (lying, the ground's own swell hides
			# the foot of everything): its cloud above the roofs.
			var seen := true
			for h in [3.0, 8.0]:
				var ray := PhysicsRayQueryParameters3D.create(eye + up * 1.0, g + up * h)
				# (Not the pilot's own body, standing by where you lie.)
				if reach.player:
					ray.exclude = [(reach.player as CollisionObject3D).get_rid()]
				if not space.intersect_ray(ray).is_empty():
					seen = false
			if not seen:
				continue
			var cost := absf(turn) * 60.0 + absf(far - dist) * 0.4 + off
			if cost < best:
				best = cost
				ground = g
	var aim := (ground - c).normalized()
	# High and far beyond where it lands, a little to one side: seen the
	# whole way in, coming at you and growing.
	var from := ground + aim * 760.0 + fwd * 700.0 + side * 260.0
	_stone(from, ground, dur, size, 26.0)
	last_herald = ground
	Sfx.play("whistle", -1.0, 0.75)
	return dur

## Where the last herald stone will land (the waking turns to it).
var last_herald := Vector3.ZERO

## A stone coming down from `from` to `to` in `dur` seconds: a fireball
## (a head too bright to have a shape, sparks shed behind it), and the
## train it leaves in the sky, which hangs for `life` seconds after.
func _stone(from: Vector3, to: Vector3, dur: float, size: float, life: float) -> void:
	_shaders()
	var dir := (to - from).normalized()
	var local_dir := global_basis.inverse() * dir
	var head := MeshInstance3D.new()
	var q := QuadMesh.new()
	head.mesh = q
	var hm := ShaderMaterial.new()
	hm.shader = _head_shader
	hm.set_shader_parameter("dir", dir)
	hm.set_shader_parameter("size", 5.0 * size)
	hm.set_shader_parameter("stretch", 3.5)
	hm.render_priority = AFTER_AIR
	head.material_override = hm
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.extra_cull_margin = 400.0
	add_child(head)
	head.global_position = from
	# The train: a strip along the whole way down, drawn from the head back.
	var trail := MeshInstance3D.new()
	var am := ArrayMesh.new()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var a := to_local(from)
	var b := to_local(to)
	var n := 120
	for i in n + 1:
		var s := float(i) / n
		var at := a.lerp(b, s)
		verts.append(at)
		uvs.append(Vector2(s, 0.0))
		verts.append(at)
		uvs.append(Vector2(s, 1.0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	var box := AABB(a, Vector3.ZERO).expand(b).grow(260.0)
	am.custom_aabb = box
	trail.mesh = am
	var tm := ShaderMaterial.new()
	tm.shader = _trail_shader
	var c := body.node.global_position
	var up := (to - c).normalized()
	var wind := up.cross(dir).normalized()
	if wind.length() < 0.5:
		wind = up.cross(Vector3.RIGHT).normalized()
	tm.render_priority = AFTER_AIR
	tm.set_shader_parameter("dur", dur)
	tm.set_shader_parameter("life", life)
	tm.set_shader_parameter("width", 2.6 * size)
	tm.set_shader_parameter("dir", local_dir)
	tm.set_shader_parameter("wind", global_basis.inverse() * wind)
	tm.set_shader_parameter("seed", _rng.randf() * 40.0)
	tm.set_shader_parameter("length_m", from.distance_to(to))
	_light_train(tm, to)
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	# Sparks: bits of it burning off, slowing at once in the air behind.
	var sparks := CPUParticles3D.new()
	sparks.mesh = _spark_mesh
	sparks.amount = int(40 * size)
	sparks.lifetime = 0.9
	sparks.local_coords = false
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 1.2 * size
	sparks.direction = -dir
	sparks.spread = 70.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 22.0
	sparks.damping_min = 8.0
	sparks.damping_max = 16.0
	sparks.gravity = -up * 3.0
	sparks.scale_amount_min = 0.6 * size
	sparks.scale_amount_max = 1.6 * size
	sparks.color_ramp = Fx._ramp([Color(1.6, 1.4, 1.0, 1.0), Color(1.4, 0.7, 0.25, 0.9), Color(0.9, 0.3, 0.08, 0.5), Color(0.5, 0.12, 0.03, 0.0)])
	sparks.extra_cull_margin = 60.0
	add_child(sparks)
	sparks.global_position = from
	sparks.emitting = true
	# No light of its own. A moving light reaches materials no point light
	# has touched, and the web renderer builds a lit copy of each one's
	# shader the moment it does: seventeen of them as one stone came down
	# by the rim, frames of 33 to 67 ms (2026-12-19). The head, its glare
	# and the sparks are light enough to see by.
	_falling.append([head, trail, null, from, to, 0.0, dur, size, tm, sparks, hm])

## The train's light: the sky's colour on it, and the Lantern's from where
## it is, low and warm at dawn.
func _light_train(m: ShaderMaterial, at: Vector3) -> void:
	var c := body.node.global_position
	var up := (at - c).normalized()
	var sun: Vector3 = (reach.system.world("lantern") - at).normalized()
	var e := up.dot(sun)
	var day := smoothstep(-0.12, 0.25, e)
	m.set_shader_parameter("sun_dir", sun)
	m.set_shader_parameter("sky", Color(0.16, 0.2, 0.3).lerp(Color(0.55, 0.62, 0.75), day))
	m.set_shader_parameter("sun_col", Color(1.0, 0.55, 0.32).lerp(Color(1.0, 0.92, 0.82), smoothstep(0.05, 0.5, e)) * smoothstep(-0.08, 0.06, e))

static var _head_shader: Shader
static var _trail_shader: Shader
static var _plume_shader: Shader
static var _rock_shader: Shader
static var _plume_sheet: Texture2D
static var _spark_mesh: QuadMesh
static var _rock_mesh: Mesh
const PLUME_SHEET := "res://art/reach/impact_sheet.png"
## Drawn after the world's air shell (planet.gd, 1), its clouds (2) and
## weather's mist (5): near things, over them. At 0 the air painted over
## the dust wherever the sky was behind it, 2026-12-19.
const AFTER_AIR := 6
func _shaders() -> void:
	if _head_shader:
		return
	_head_shader = load("res://shaders/reach/bolide.gdshader")
	_trail_shader = load("res://shaders/reach/bolide_trail.gdshader")
	_plume_shader = load("res://shaders/reach/impact_plume.gdshader")
	_rock_shader = load("res://shaders/reach/hot_rock.gdshader")
	_plume_sheet = load(PLUME_SHEET) if ResourceLoader.exists(PLUME_SHEET) else null
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2.ONE
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = _glow_texture()
	sm.no_depth_test = false
	sm.render_priority = AFTER_AIR
	_spark_mesh.material = sm
	_rock_mesh = KenneyKit.mesh("ph/ph-moon_rock_02", Color(0.3, 0.25, 0.22))

## A soft round glow (a billboard, added light), `across` metres.
static var _glow_tex: GradientTexture2D
static func _glow_texture() -> GradientTexture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.55))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(0.5, 0.0)
		_glow_tex.width = 128
		_glow_tex.height = 128
	return _glow_tex

func _glow(c: Color, across: float, add := false) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * across
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Laid over what is behind it by default: added light on a dawn sky
	# only goes white, and a fire should be orange against blue.
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = _glow_texture()
	m.albedo_color = c
	m.no_depth_test = false
	m.render_priority = AFTER_AIR
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## The landing's cloud: the simulated ground burst (impact_plume) on an
## upright card `4 x scale` metres, played once. Bigger bursts play
## slower, as big clouds do (time goes as the root of size).
const _PLUME_LAST := 160
var _plumes: Array = []
static var _plume_frames: PackedFloat32Array
func _plume(at: Vector3, up: Vector3, size: float) -> void:
	if _plume_sheet == null:
		return
	if _plume_frames.is_empty():
		# As art/godot/impact_flipbook.py's sim_frame: the simulated frame
		# each of the 64 cells shows.
		for i in 64:
			_plume_frames.append(2.0 + i + roundf((_PLUME_LAST - 2 - 63) * pow(i / 63.0, 2.2)))
	var scale := 6.2 * pow(size, 0.8)
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 4.0) * scale
	# The sheet's bottom row is the ground.
	q.center_offset = Vector3(0, 2.0 * scale - 0.1 * scale, 0)
	var m := ShaderMaterial.new()
	m.shader = _plume_shader
	m.set_shader_parameter("sheet", _plume_sheet)
	m.set_shader_parameter("mirror", _rng.randf() < 0.5)
	m.render_priority = AFTER_AIR
	var sun: Vector3 = (reach.system.world("lantern") - at).normalized()
	var e := up.dot(sun)
	# The dust takes the light it stands in: twilight blue-grey before the
	# Lantern is up, its full warmth by day.
	var lit := Color(0.42, 0.45, 0.55).lerp(Color(1.05, 1.0, 0.95), smoothstep(-0.1, 0.35, e))
	m.set_shader_parameter("tint", lit)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0 * scale
	add_child(mi)
	var x := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x, up, x.cross(up)), at)
	_plumes.append([mi, m, 0.0, sqrt(scale) * 0.8, null, size])

func _plume_frame(sim: float) -> float:
	var n := _plume_frames.size()
	if sim <= _plume_frames[0]:
		return 0.0
	for i in n - 1:
		if sim < _plume_frames[i + 1]:
			return i + (sim - _plume_frames[i]) / (_plume_frames[i + 1] - _plume_frames[i])
	return n - 1.0

func _plays(dt: float) -> void:
	for i in range(_plumes.size() - 1, -1, -1):
		var pl: Array = _plumes[i]
		pl[2] = float(pl[2]) + dt
		var sim := 2.0 + float(pl[2]) * 24.0 / float(pl[3])
		var f := _plume_frame(sim)
		var m := pl[1] as ShaderMaterial
		m.set_shader_parameter("frame", f)
		m.set_shader_parameter("fade", 1.0 - smoothstep(40.0, 63.0, f))
		if sim >= _PLUME_LAST:
			(pl[0] as Node).queue_free()
			_plumes.remove_at(i)

## Rocks thrown out of the hole, glowing, arcing over and falling back,
## cooling to black as they go.
func _ejecta(at: Vector3, up: Vector3, size: float, parent: Node = null) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _rock_mesh
	var m := ShaderMaterial.new()
	m.shader = _rock_shader
	p.material_override = m
	p.amount = maxi(1, int(26.0 * size))
	p.lifetime = 3.4
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6 * size
	p.direction = Vector3.UP
	p.spread = 62.0
	p.initial_velocity_min = 7.0 * sqrt(size)
	p.initial_velocity_max = 21.0 * sqrt(size)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.particle_flag_rotate_y = true
	p.scale_amount_min = 0.12 * sqrt(size)
	p.scale_amount_max = 0.5 * sqrt(size)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.82, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	var heat := Gradient.new()
	heat.set_color(0, Color(1, 1, 1, 1))
	heat.set_color(1, Color(0, 0, 0, 1))
	heat.add_point(0.35, Color(0.62, 0.62, 0.62, 1))
	p.color_ramp = heat
	(parent if parent else self).add_child(p)
	var x := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	p.global_transform = Transform3D(Basis(x, up, x.cross(up)), at + up * 0.6)
	# (Gravity is the world's, along its own down here.)
	p.gravity = -up * (body.surface_gravity() if body else 8.5)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)

var _trains: Array = []
func _fall(dt: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var m: Array = _falling[i]
		m[5] = float(m[5]) + dt
		var k := clampf(float(m[5]) / float(m[6]), 0.0, 1.0)
		var from: Vector3 = m[3]
		var to: Vector3 = m[4]
		# Speeding up as it comes down.
		var at := from.lerp(to, k * 0.75 + k * k * 0.25)
		var size := float(m[7])
		(m[0] as Node3D).global_position = at
		(m[9] as Node3D).global_position = at
		# Brighter as it comes into thicker air; it flickers as it sheds.
		var fl := _rng.randf()
		var hm := m[10] as ShaderMaterial
		hm.set_shader_parameter("flick", fl)
		hm.set_shader_parameter("gain", 0.55 + 0.75 * k)
		(m[8] as ShaderMaterial).set_shader_parameter("t", float(m[5]))
		if k >= 1.0:
			(m[0] as Node).queue_free()
			var sp := m[9] as CPUParticles3D
			sp.emitting = false
			get_tree().create_timer(sp.lifetime + 0.3).timeout.connect(sp.queue_free)
			var tm := m[8] as ShaderMaterial
			_trains.append([m[1], tm, float(m[5]), float(m[6]) + float(tm.get_shader_parameter("life"))])
			_falling.remove_at(i)
			_impact(to, (to - body.node.global_position).normalized(), size)
	for i in range(_trains.size() - 1, -1, -1):
		var tr: Array = _trains[i]
		tr[2] = float(tr[2]) + dt
		(tr[1] as ShaderMaterial).set_shader_parameter("t", float(tr[2]))
		if float(tr[2]) > float(tr[3]):
			(tr[0] as Node).queue_free()
			_trains.remove_at(i)
	_plays(dt)

## Where it lands: a glare, the simulated burst of
## fire and dust, rocks thrown out glowing, and, when it has crossed the
## distance at the speed of sound, the boom and the ground jumping; a
## crater of scorched, cracked ground left glowing, a starstone in it.
func _impact(at: Vector3, up: Vector3, size := 1.0) -> void:
	var f := _focus()
	var d := f.global_position.distance_to(at) if f else 999.0
	# (No flash light: see _stone. The glare and the burst's own fire are
	# the flash; the waking adds the eye's flash for the first one.)
	# The glare of it, for the moment it lasts.
	var glare := _glow(Color(1.0, 0.92, 0.8, 1.0), 30.0 * size, true)
	add_child(glare)
	glare.global_position = at + up * 2.5 * size
	var gt := glare.create_tween()
	gt.tween_property(glare, "scale", Vector3.ONE * 0.15, 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	gt.tween_callback(glare.queue_free)
	_plume(at, up, size)
	_ejecta(at, up, size)
	var loud := 7.0 * (size - 1.0)
	var boom := func() -> void:
		Sfx.play("boom", clampf(-2.0 - d / 22.0 + loud, -30.0, 0.0), _rng.randf_range(0.8, 1.05) / sqrt(size))
		if d < 45.0 * size:
			Sfx.play("big", clampf(-4.0 - d / (10.0 * size) + loud, -24.0, 0.0), 1.1 / sqrt(size))
	get_tree().create_timer(maxf(d / 343.0, 0.01)).timeout.connect(boom)
	# The crater: scorched ground, cracked and glowing; the starstone in it.
	var root := Node3D.new()
	add_child(root)
	var x := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	root.global_transform = Transform3D(Basis(x, up, x.cross(up)).rotated(up, _rng.randf() * TAU), at)
	var bed := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.6, 0.6)
	bed.mesh = pm
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/ember_bed.gdshader")
	bm.set_shader_parameter("energy", 2.4)
	bed.material_override = bm
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.scale = Vector3.ONE * 14.0 * sqrt(size)
	bed.position = Vector3(0, 0.08, 0)
	root.add_child(bed)
	var rock := MeshInstance3D.new()
	rock.mesh = KenneyKit.mesh("ph/ph-moon_rock_02", Color(0.3, 0.25, 0.22))
	rock.scale = Vector3.ONE * _rng.randf_range(1.4, 2.0) * sqrt(size)
	rock.position = Vector3(0, -0.35 * sqrt(size), 0)
	root.add_child(rock)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(1.0, 0.42, 0.1, 0.6)
	rock.material_overlay = glow
	var take := Usable.box("Take the starstone", Vector3(1.6, 1.6, 1.6))
	take.position = Vector3(0, 0.9, 0)
	root.add_child(take)
	take.used.connect(func(_by): _take(root, take))
	_craters.append([root, glow, take, 0.0, null, bm])
	while _craters.size() > KEEP:
		var old: Array = _craters.pop_front()
		(old[0] as Node).queue_free()
	# What it does to you (the ground's jolt comes through the rock first).
	var ex: Explorer = reach.player
	var ship: ReachShip = reach.ship
	if ship and ship.piloted:
		var ds := ship.global_position.distance_to(at)
		if ds < 60.0:
			ship._knock = maxf(ship._knock, 1.0 - ds / 60.0)
	elif ex and ex.enabled and is_instance_valid(ex):
		var de := ex.global_position.distance_to(at)
		if de < 140.0:
			ex.jolt(1.0 - de / 140.0)
		if de < 22.0:
			var away := ex.global_position - at
			away = (away - up * away.dot(up)).normalized()
			ex.velocity += away * (22.0 - de) * 0.55 + up * (22.0 - de) * 0.3
		if de < 6.5:
			ex.hurt(45.0, "meteor")

func _take(root: Node3D, take: Usable) -> void:
	var n := int(Flow.progress("starstones", 0)) + 1
	Flow.set_progress("starstones", n)
	Season.note("starstone")
	Sfx.play("objective", -6.0, 1.2)
	take.queue_free()
	for c: Array in _craters:
		if c[0] == root:
			c[2] = null
	if reach.hud:
		reach.hud.caption("A starstone, still warm. %d found in all." % n, 3.0)
		if Lore.learn("hearth_meteor"):
			reach.hud.toast("SHIP LOG UPDATED")

## Craters cool: the glow fades over a couple of minutes, then they go.
func _age(dt: float) -> void:
	for i in range(_craters.size() - 1, -1, -1):
		var c: Array = _craters[i]
		c[3] = float(c[3]) + dt
		var k := 1.0 - clampf(float(c[3]) / COOL, 0.0, 1.0)
		var flicker := 0.85 + 0.15 * sin(float(c[3]) * 3.1 + i)
		(c[1] as StandardMaterial3D).albedo_color.a = 0.6 * k * k * flicker
		if c.size() > 5:
			var bm := c[5] as ShaderMaterial
			bm.set_shader_parameter("energy", 0.15 + 2.6 * k * k)
			bm.set_shader_parameter("t", float(c[3]))
		if k <= 0.0:
			(c[0] as Node).queue_free()
			_craters.remove_at(i)

## Everything a stone shows (its head, sparks and train, the plume, the
## rocks, the crater's bed and glow) drawn once, tiny, in front of the eye,
## so its shaders are compiled before the first one lands, not on it (a
## tenth of a second's stall in a browser).
func _warm() -> void:
	_warmed = true
	_shaders()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Twice: beside the eye (in the fire's light), and four hundred metres
	# out (in no lamp's): a material lit by a lamp or not is two shaders,
	# and stones land in both. With the giant's light on, for the same
	# reason (2026-12-19).
	_warm_at(cam, 2.0)
	_warm_at(cam, 400.0)
	if reach:
		reach.warming = true
		get_tree().create_timer(0.5).timeout.connect(func(): if is_instance_valid(reach): reach.warming = false)

## The same from the load's warm-up, behind its black, twice: in the
## material zoo (the air's fog off) and in the views (fog on). A shader is
## two, with fog and without. Warmed at the waking instead, the stones
## compiled six shaders as the eyes opened, and the fogless ones waited for
## the first stone seen from above the air (2026-12-19). Leaves
## reach.warming to the load (_warm's timer would end it mid-load).
func warm_from_load(cam: Camera3D) -> void:
	_warmed = true
	_shaders()
	_warm_at(cam, 2.0)
	_warm_at(cam, 400.0)

func _warm_at(cam: Camera3D, dist: float) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_transform = cam.global_transform.translated_local(Vector3(0, 0, -dist)).scaled_local(Vector3.ONE * 0.002)
	var at := holder.global_position
	var up := cam.global_basis.y
	var head := MeshInstance3D.new()
	head.mesh = QuadMesh.new()
	var hm := ShaderMaterial.new()
	hm.shader = _head_shader
	hm.set_shader_parameter("size", 0.0005)
	hm.set_shader_parameter("min_angle", 0.0)
	head.material_override = hm
	holder.add_child(head)
	var trail := MeshInstance3D.new()
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3(0, -1, 0), Vector3(0, -1, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)])
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	trail.mesh = am
	var tm := ShaderMaterial.new()
	tm.shader = _trail_shader
	tm.set_shader_parameter("width", 0.0005)
	tm.set_shader_parameter("t", 1.0)
	trail.material_override = tm
	holder.add_child(trail)
	var sp := CPUParticles3D.new()
	sp.mesh = _spark_mesh
	sp.amount = 1
	sp.lifetime = 0.3
	sp.one_shot = true
	sp.scale_amount_min = 0.001
	sp.scale_amount_max = 0.001
	holder.add_child(sp)
	if _plume_sheet:
		var pq := QuadMesh.new()
		pq.size = Vector2.ONE * 0.002
		var pmat := ShaderMaterial.new()
		pmat.shader = _plume_shader
		pmat.set_shader_parameter("sheet", _plume_sheet)
		var pmi := MeshInstance3D.new()
		pmi.mesh = pq
		pmi.material_override = pmat
		holder.add_child(pmi)
	_ejecta(at, up, 0.0001, holder)
	var bed := MeshInstance3D.new()
	bed.mesh = PlaneMesh.new()
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/ember_bed.gdshader")
	bed.material_override = bm
	holder.add_child(bed)
	holder.add_child(_glow(Color(1, 1, 1, 1), 1.0, true))
	holder.add_child(_glow(Color(1, 1, 1, 1), 1.0))
	var rock := MeshInstance3D.new()
	rock.mesh = _rock_mesh
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rock.material_overlay = glow
	holder.add_child(rock)
	var stone := MeshInstance3D.new()
	stone.mesh = _crater_rock
	stone.material_overlay = glow
	holder.add_child(stone)
	# Their materials outlive the warm-up, so their shaders do.
	for n: Node in holder.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		for mat in [g.material_override, g.material_overlay]:
			if mat:
				_kept.append(mat)
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var mesh := (g as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				if mesh.surface_get_material(i):
					_kept.append(mesh.surface_get_material(i))
	get_tree().create_timer(0.5).timeout.connect(holder.queue_free)

func _clear() -> void:
	for m: Array in _falling:
		for i in [0, 1, 9]:
			(m[i] as Node).queue_free()
	_falling.clear()
	for tr: Array in _trains:
		(tr[0] as Node).queue_free()
	_trains.clear()
	for pl: Array in _plumes:
		(pl[0] as Node).queue_free()
	_plumes.clear()
	_warmed = false
	for c: Array in _craters:
		(c[0] as Node).queue_free()
	_craters.clear()
	_next = 3.0
