class_name AshfallSite
extends Site
## Ashfall: the Aster's wreck in its crater. The hull lies broken across
## the crater floor; her bridge section came down beyond it, torn off aft,
## and Hale's recorder still runs on the captain's chair. The cargo vault
## lies on the other side, sealed (code 0412, Hale's log), the Choir core
## in its cradle. Vex camps on the crater's rim. Two of Rook's drones fly
## loops over the wreck, searchlights sweeping.

var _vault: Node3D
var _door: Node3D
var _door_shut: Vector3
var _keypad: Usable
var _core: Node3D
var _core_use: Usable
var drones: Array[HollowDrone] = []
var recorder_at := Vector3.ZERO
## The bridge room's transform (site space).
var bridge_xf: Transform3D
var _fires: Array[OmniLight3D] = []
var _t := 0.0
var reach: Node

static func make(b: ReachBody) -> AshfallSite:
	var a := AshfallSite.new(b, "wreck")
	a.name = "Ashfall"
	return a

func _ready() -> void:
	reach = get_tree().get_first_node_in_group("reach_root")
	center = Worlds.place(body, "wreck")
	var vault_mark := Worlds.place(body, "vault")
	var to_vault := vault_mark.origin - center.origin
	to_vault -= center.basis.y * to_vault.dot(center.basis.y)
	var away := -to_vault.normalized()
	var along := center.basis.y.cross(away).normalized()
	_hull(away, along)
	_bridge(away, along)
	_vault_at(vault_mark)
	_vex()
	_debris(away, along)
	_drones(vault_mark)
	_sinks(away, along, vault_mark)
	_distress(away, along)

## What brings a pilot to Hale's recorder: the Aster's distress mast,
## blinking red over the wreck where it can be seen from orbit, and the
## flares her crew dropped walking out of the bridge, a burning line on
## the black ground from open landing ground to the bridge's hatch. Light
## with a reason to be there, and it is the way (docs/art-direction.md).
func _distress(away: Vector3, along: Vector3) -> void:
	var m := _off(away, 14.0, along, -8.0)
	var mast := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.14
	cyl.height = 16.0
	cyl.radial_segments = 6
	cyl.rings = 1
	mast.mesh = cyl
	mast.material_override = Surfaces.get_material("seam")
	add_child(mast)
	mast.transform = Transform3D(m.basis.rotated(m.basis.z.normalized(), 0.08), m.origin + m.basis.y * 7.6)
	_flare(m.origin + m.basis.y * 15.8, Color(1.0, 0.12, 0.06), 1.6, 0.0, 1.4)
	_flare(m.origin + m.basis.y * 9.0, Color(1.0, 0.95, 0.9), 0.9, 0.5, 1.4)
	# The line of flares: from 40 m out on open ground to the hatch.
	var hatch: Vector3 = bridge_xf * Vector3(4.5, 0.0, 0.0)
	var out_dir := (bridge_xf.basis.x - hatch.normalized() * bridge_xf.basis.x.dot(hatch.normalized())).normalized()
	var n := 7
	for i in n:
		var k := float(i) / float(n - 1)
		var p := hatch + out_dir * lerpf(40.0, 2.0, k) + along * sin(k * 3.0) * 3.0
		var d := p.normalized()
		var g := d * (body.radius + Worlds.height(body.key, d, body.radius) + 0.12)
		_flare(g, Color(1.0, 0.25, 0.1), 0.7, float(i) * 0.37, 0.0)
		if i == 1 or i == n - 1:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.3, 0.12)
			l.light_energy = 1.6
			l.omni_range = 7.0
			l.shadow_enabled = false
			l.position = g + d * 0.6
			add_child(l)

func _flare(at: Vector3, colour: Color, size: float, phase: float, period: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/home/beacon.gdshader")
	mat.set_shader_parameter("color", colour)
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("period", period)
	q.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 400.0
	mi.position = at
	add_child(mi)

## A ground frame `east`, `north` metres off the wreck's centre along two
## directions in the tangent plane.
func _off(a: Vector3, da: float, b: Vector3, db: float) -> Transform3D:
	var p := center.origin + a * da + b * db
	var d := p.normalized()
	return Transform3D(Site.upright(d, b), d * (body.radius + Worlds.height(body.key, d, body.radius)))

## Where to stand in the hold, and what to look at (the "hold" beat).
var hold_at: Transform3D
var hold_look: Vector3

func _hull(away: Vector3, along: Vector3) -> void:
	var g := _off(away, 9.0, along, 0.0)
	# Her aft section (art/godot/aster_hull.py, since 2026-12-18): plated
	# skin on frames, torn open toward the bridge, which lies 34 m on. Her
	# keel 1.4 m into the ash, rolled onto her side a little.
	var hull := piece("ashfall/aster_hull", Transform3D(Site.upright(g.basis.y, along), g.origin), true, 1.0, 1.4)
	hull.rotate_object_local(Vector3.FORWARD, 0.24)
	hull.rotate_object_local(Vector3.RIGHT, -0.05)
	HearthHome.occlusion(hull, "res://art/ashfall/aster_ao.png", "aster")
	# The empty cradle in her hold (a clue toward the machine by Hearth's mine).
	var cradle := Usable.box("Look at the empty cradle", Vector3(1.8, 1.4, 2.4))
	cradle.position = Vector3(-1.6, 1.9, 13.0)
	hull.add_child(cradle)
	hold_at = hull.transform * Transform3D(Basis.IDENTITY, Vector3(-1.2, 1.4, 9.0))
	hold_look = hull.transform * Vector3(-1.6, 1.6, 13.0)
	cradle.used.connect(func(_by: Node):
		if Lore.learn("ash_hold"):
			reach.hud.toast("SHIP LOG UPDATED")
		reach.hud.caption("A cradle for something heavy, straps torn, empty. The deck is buckled in a line from it out through the tear, toward Hearthstone.", 6.0))
	# Smoke from the tear and the stern, and still burning here and there
	# (in her own metres: x across, y up, z toward the bridge).
	var up := g.basis.y
	_smoke(self, hull.transform * Vector3(0.0, 4.0, 19.0))
	_smoke(self, hull.transform * Vector3(-1.0, 4.0, -20.0))
	for at in [Vector3(0.8, 1.4, 18.5), Vector3(-1.5, 6.3, -4.0), Vector3(1.9, 2.4, -23.0)]:
		_fire(hull.transform * at, up)

func _fire(at: Vector3, up: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.22)
	l.light_energy = 2.2
	l.omni_range = 9.0
	l.position = at + up * 1.0
	add_child(l)
	_fires.append(l)
	# Since 2026-12-18 the simulated fire's frames (art/godot/fire_flipbook.py),
	# as Hearth's campfire, larger: a fuel fire in torn metal.
	var sheet: Texture2D = load(Campfire.FIRE_SHEET) if ResourceLoader.exists(Campfire.FIRE_SHEET) else null
	if sheet:
		var base := Transform3D(Site.upright(up, up.cross(Vector3.RIGHT) if absf(up.x) < 0.9 else up.cross(Vector3.UP)), at)
		for spec in [[1.3, 2.6, 0.0, 0.0, 1.7, 1.0, 1.0], [1.0, 2.0, 0.35, -0.2, 6.1, 0.85, 0.75], [1.0, 1.9, -0.3, 0.25, 9.4, 1.15, 0.75]]:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/reach/campfire_flipbook.gdshader")
			m.set_shader_parameter("sheet", sheet)
			m.set_shader_parameter("seed", spec[4])
			m.set_shader_parameter("speed", spec[5])
			m.set_shader_parameter("gain", spec[6])
			var q := QuadMesh.new()
			q.size = Vector2(spec[0], spec[1])
			q.center_offset = Vector3(0, spec[1] * 0.5, 0)
			q.material = m
			var card := MeshInstance3D.new()
			card.mesh = q
			card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			card.transform = base * Transform3D(Basis.IDENTITY, Vector3(spec[2], -0.1, spec[3]))
			add_child(card)
		return
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.9
	p.transform = Transform3D(Site.upright(up, up.cross(Vector3.RIGHT) if absf(up.x) < 0.9 else up.cross(Vector3.UP)), at)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.9
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 2.0, 0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4, 0.9))
	ramp.add_point(0.4, Color(1.0, 0.45, 0.12, 0.7))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.4, 0.1, 0.05, 0.0))
	p.color_ramp = ramp
	p.local_coords = true
	add_child(p)

func _process(dt: float) -> void:
	_t += dt
	for i in _fires.size():
		_fires[i].light_energy = 2.0 + sin(_t * 9.0 + i * 2.1) * 0.35 + sin(_t * 23.0 + i) * 0.2

## The wreck has no power: her light strips and screens are dead (the set
## is shared with the Aster alive, sets/aster_bridge.gd), and the crash is
## in her: ceiling panels down, cables hanging plumb (no air to sway them),
## ash blown in through the torn aft end. Only the emergency lamp and the
## Lantern through the window light her.
func _dead(room: Node3D) -> void:
	for n in ["ceiling_lights"]:
		var mi := room.find_child(n, true, false) as MeshInstance3D
		if mi:
			mi.material_override = Surfaces.get_material("panel")
	for n in ["screens", "plot_glass"]:
		var mi := room.find_child(n, true, false) as MeshInstance3D
		if mi:
			mi.material_override = Surfaces.get_material("canopy")
	var wall := Surfaces.get_material("wall")
	# [size, position, rotation (degrees)] in the room's own space.
	for p: Array in [[Vector3(1.3, 0.03, 0.62), Vector3(-2.6, 0.12, -3.3), Vector3(4.0, 28.0, 9.0)],
			[Vector3(1.3, 0.03, 0.62), Vector3(2.9, 1.25, -5.6), Vector3(0.0, -12.0, 58.0)],
			[Vector3(0.9, 0.03, 0.62), Vector3(1.1, 0.06, -1.9), Vector3(-3.0, 71.0, 2.0)]]:
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = p[0]
		mi.mesh = bx
		mi.material_override = wall
		mi.position = p[1]
		mi.rotation_degrees = p[2]
		room.add_child(mi)
	var rubber := Surfaces.get_material("rubber")
	for c: Vector3 in [Vector3(-1.8, 1.3, -4.1), Vector3(-1.5, 1.0, -4.3), Vector3(2.2, 1.6, -2.6), Vector3(0.6, 0.9, -6.8)]:
		var mi := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.012
		cy.bottom_radius = 0.012
		cy.height = c.y
		cy.radial_segments = 6
		cy.rings = 1
		mi.mesh = cy
		mi.material_override = rubber
		mi.position = Vector3(c.x, 3.25 - c.y * 0.5, c.z)
		room.add_child(mi)
	var drift := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radial_segments = 24
	sp.rings = 10
	drift.mesh = sp
	drift.material_override = Surfaces.ash_drift()
	drift.position = Vector3(0.4, -0.02, -0.5)
	drift.scale = Vector3(3.4, 0.28, 1.5)
	drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(drift)

func _bridge(away: Vector3, along: Vector3) -> void:
	var g := _off(away, 4.0, along, 34.0)
	# The hatch (her starboard side, +X) faces back toward the crater.
	var b := Site.upright(g.basis.y, along.rotated(g.basis.y, 0.5))
	# A little rolled where she came down, and high enough that the ground
	# never comes up through her deck: rolled 0.06 rad and sunk, the ash
	# stood up to 37 cm over the floor inside her (measured round the room,
	# 2026-12-19). Her hull's skirt goes down into the ash (site-bridge_shell).
	var xf := Transform3D(b.rotated(b.z, 0.02), g.origin + g.basis.y * 0.13)
	var room: Node3D = load("res://art/aster_bridge.glb").instantiate()
	Surfaces.remove_named(room, "doors")
	Surfaces.apply(room)
	_dead(room)
	add_child(room)
	room.transform = xf
	bridge_xf = xf
	Surfaces.collide(room)
	piece("site-bridge_shell", xf, true, 1.0, 0.0)
	# Emergency light, and the recorder on the captain's chair.
	lamp(room, Vector3(0, 2.8, -4.5), Color(1.0, 0.35, 0.2), 1.6, 9.0)
	var rec := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.16, 0.26)
	rec.mesh = box
	rec.material_override = Surfaces.get_material("paint_ember")
	room.add_child(rec)
	rec.position = Vector3(0, 0.74, -2.5)
	recorder_at = xf * rec.position
	var blink := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.03
	s.height = 0.06
	blink.mesh = s
	blink.material_override = Surfaces.get_material("nav_red")
	rec.add_child(blink)
	blink.position = Vector3(0.12, 0.09, 0.08)
	var use := Usable.box("Play Hale's recorder", Vector3(0.9, 0.8, 0.9))
	rec.add_child(use)
	use.used.connect(func(by: Node): _play_recorder(by as Explorer))

func _play_recorder(ex: Explorer) -> void:
	if not reach or reach.talking:
		return
	ex.enabled = false
	reach.talking = true
	var t := Talk.open(reach, "hale_rec", null, reach.hud)
	await t.finished
	reach.talking = false
	ex.enabled = true

func _vault_at(mark: Transform3D) -> void:
	var b := Site.upright(mark.basis.y, center.origin - mark.origin)
	_vault = piece("site-vault", Transform3D(b.rotated(b.z, -0.05), mark.origin), true, 1.0, 0.25)
	_door = load("res://art/site-vault_door.glb").instantiate()
	Surfaces.apply(_door)
	_vault.add_child(_door)
	_door_shut = Vector3(0, 0.02, 2.33)
	_door.position = _door_shut
	Surfaces.collide(_door)
	lamp(_vault, Vector3(0, 2.6, 0.4), Color(0.85, 0.92, 1.0), 0.9, 6.0)
	_keypad = Usable.box("Enter the vault's code", Vector3(0.6, 0.7, 0.5))
	_vault.add_child(_keypad)
	_keypad.position = Vector3(1.5, 1.45, 2.65)
	_keypad.used.connect(func(_by: Node): _code())
	_core = load("res://art/site-core.glb").instantiate()
	Surfaces.apply(_core)
	_vault.add_child(_core)
	_core.position = Vector3(0, 1.55, -1.3)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.6, 0.85, 1.0)
	glow.light_energy = 1.4
	glow.omni_range = 4.0
	_core.add_child(glow)
	_core_use = Usable.sphere("Take the Founders' core", 0.5)
	_core.add_child(_core_use)
	_core_use.used.connect(func(_by: Node): _take_core())

func _code() -> void:
	if _door.position != _door_shut:
		return
	if not Lore.known("ash_hale"):
		Sfx.play("beep", -8.0, 0.6)
		reach.hud.caption("A keypad: four digits. You don't know the code.", 2.5)
		return
	for k in 4:
		Sfx.play("beep", -10.0, 1.0 + k * 0.08)
		await get_tree().create_timer(0.18).timeout
	reach.hud.caption("0 4 1 2", 1.5)
	Sfx.play("door", -4.0, 0.8)
	_keypad.prompt = ""
	var t := create_tween()
	t.tween_property(_door, "position", _door_shut + Vector3(2.0, 0, 0), 1.6).set_trans(Tween.TRANS_SINE)

func _take_core() -> void:
	# The cradle's carving: Ashfall's part of the Engine's song.
	if Lore.learn("song_ashfall"):
		reach.hud.caption("Carved round the cradle, older than the ship: Ashfall's part of the Engine's song is IRON.", 5.0)
		reach.hud.toast("SHIP LOG UPDATED")
		if not _core.visible:
			_core_use.prompt = ""
			return
	if not _core.visible:
		return
	_core.visible = false
	_core_use.prompt = ""
	reach.take_core()
	Sfx.play("objective", -6.0, 0.8)
	var news := Lore.learn("ash_core")
	await get_tree().create_timer(2.5).timeout
	if Lore.learn("ash_rook") or news:
		reach.hud.toast("SHIP LOG UPDATED")
	reach.hud.caption("Rook, on the drones' channel: \"Let the pilot dig. They'll carry it where I can't.\"", 5.0)

## A new morning: the vault shut, the core in its cradle, drones on their loops.
func reset_loop() -> void:
	_door.position = _door_shut
	_keypad.prompt = "Enter the vault's code"
	_core.visible = true
	_core_use.prompt = "Take the Founders' core"
	for d in drones:
		d.reset()

## A morning after the core was taken: the cradle stays empty (the core
## came back through the loop with the pilot), the vault open.
func core_gone() -> void:
	_core.visible = false
	_core_use.prompt = "" if Lore.known("song_ashfall") else "Read the carving on the cradle"
	_keypad.prompt = ""
	_door.position = _door_shut + Vector3(2.0, 0, 0)

func _vex() -> void:
	center = Worlds.place(body, "vex")
	put("site-tent", Vector2(-3.0, 2.0), Vector2(2, -2))
	lamp(put("village-lamp", Vector2(1.6, 2.2), Vector2.ZERO), Vector3(0, 1.9, 0.55), Color(1.0, 0.8, 0.55), 1.4, 8.0)
	put("site-debris_truss", Vector2(-5.0, -3.5), Vector2(0, 5), true, 0.7)
	# (Since 2026-12-17 her things are scans, Poly Haven, CC0.) Her drums:
	# oil drums, three, the middle one dented where she hits it, a stool
	# behind them. A barrel stove for the cold, a generator and its fuel,
	# what she has pulled off the wreck in crates, a tyre for a seat.
	for d in [[Vector2(1.2, -1.0), 1.0], [Vector2(1.9, -0.5), 0.92], [Vector2(1.55, -1.75), 0.96]]:
		put("ph/ph-Barrel_01", d[0], Vector2.ZERO, true, d[1], 0.02)
	put("ph/ph-metal_stool_02", Vector2(0.6, -1.6), Vector2(1.5, -1.0), true, 1.0, 0.02)
	var stove := put("ph/ph-barrel_stove", Vector2(-1.2, -0.4), Vector2.ZERO, true, 1.0, 0.02)
	var warm := OmniLight3D.new()
	warm.position = Vector3(0, 0.6, 0.4)
	warm.light_color = Color(1.0, 0.55, 0.25)
	warm.light_energy = 1.6
	warm.omni_range = 5.0
	stove.add_child(warm)
	# Her work light: a flood on a pole over the drums, lighting the
	# ground she works on (the camp is otherwise a black plain).
	var flood := SpotLight3D.new()
	flood.light_color = Color(0.95, 0.9, 0.8)
	flood.light_energy = 3.0
	flood.spot_range = 16.0
	flood.spot_angle = 62.0
	flood.spot_attenuation = 0.8
	flood.shadow_enabled = false
	var foot := ground(Vector2(1.6, 2.2), center)
	var from := foot.origin + foot.basis.y * 3.4
	var aim := ground(Vector2(0.5, -1.5), center).origin
	flood.transform = Transform3D(Basis.looking_at(aim - from, foot.basis.y), from)
	add_child(flood)
	put("ph/ph-portable_generator", Vector2(-3.6, -0.6), Vector2(0, 0), true, 1.0, 0.02)
	put("ph/ph-metal_jerrycan", Vector2(-4.2, 0.2), Vector2(0, 0), true, 1.0, 0.02)
	put("ph/ph-propane_tank", Vector2(-4.4, -1.4), Vector2.ZERO, true, 1.0, 0.02)
	put("ph/ph-wooden_military_crate", Vector2(-1.5, 3.4), Vector2(0, 0), true, 1.0, 0.02)
	put("ph/ph-plastic_crate_01", Vector2(-0.6, 3.6), Vector2(0, 0), true, 1.0, 0.02)
	put("ph/ph-old_tyre", Vector2(-0.4, 1.0), Vector2.ZERO, true, 1.0, 0.02)
	put("ph/ph-cement_bag", Vector2(-2.4, 3.1), Vector2.ZERO, true, 1.0, 0.02)
	person("vex", "vex", Vector2(0.4, -0.2), Vector2(-6, -14))
	center = Worlds.place(body, "wreck")

func _debris(away: Vector3, along: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for k in 9:
		var g := _off(away, rng.randf_range(-20.0, 24.0), along, rng.randf_range(-30.0, 30.0))
		if g.origin.distance_to(Worlds.place(body, "vault").origin) < 9.0:
			continue
		var kind := "site-debris_plate" if k % 2 == 0 else "site-debris_truss"
		piece(kind, Transform3D(g.basis.rotated(g.basis.y, rng.randf() * TAU), g.origin), true, rng.randf_range(0.6, 1.1))

func _drones(vault_mark: Transform3D) -> void:
	# Two over the vault and the wreck, and two wider hunters sweeping the
	# ways in. One that sees you calls the others.
	for spec in [[vault_mark, 11.0, 8.5, 0.34, 0.0], [center, 22.0, 11.0, -0.22, 2.0], [center, 38.0, 13.0, 0.16, 4.0], [vault_mark, 28.0, 10.0, -0.27, 1.0]]:
		var d := HollowDrone.new()
		d.reach = reach
		d.path_center = spec[0]
		d.path_radius = spec[1]
		d.path_height = spec[2]
		d.speed = spec[3]
		d.phase = spec[4]
		add_child(d)
		drones.append(d)

## Pits of loose ash on the ways across the crater (AshSink): the same
## places every morning, never on the vault's door, the bridge or Vex's camp.
var sinks: Array[AshSink] = []
func _paint_pits() -> void:
	var list := []
	for pit in sinks:
		list.append(Vector4(pit.position.x, pit.position.y, pit.position.z, pit.radius))
	var host := get_parent() as Planet
	if host:
		host.set_pits(list)

func _sinks(away: Vector3, along: Vector3, vault_mark: Transform3D) -> void:
	var keep := [vault_mark.origin, Worlds.place(body, "vex").origin, recorder_at, center.origin]
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var tries := 0
	while sinks.size() < 8 and tries < 80:
		tries += 1
		var g := _off(away, rng.randf_range(-55.0, 45.0), along, rng.randf_range(-50.0, 50.0))
		var clear := true
		for k: Vector3 in keep:
			if k != Vector3.ZERO and g.origin.distance_to(k) < 14.0:
				clear = false
		for o in sinks:
			if g.origin.distance_to(o.position) < 16.0:
				clear = false
		if not clear:
			continue
		var pit := AshSink.new()
		pit.radius = rng.randf_range(4.5, 7.5)
		pit.transform = g
		add_child(pit)
		sinks.append(pit)
	_paint_pits()

## Smoke rising from a burning wreck (rising along the site's up there).
func _smoke(on: Node3D, at: Vector3) -> void:
	var s := VerdanceSite._mist(Vector3.ZERO)
	var up := at.normalized()
	s.transform = Transform3D(Site.upright(up, up.cross(Vector3.RIGHT) if absf(up.x) < 0.9 else up.cross(Vector3.UP)), at)
	s.local_coords = true
	s.amount = 16
	s.lifetime = 7.0
	s.gravity = Vector3(0, 0.5, 0)
	s.scale_amount_min = 2.0
	s.scale_amount_max = 5.0
	s.emission_box_extents = Vector3(1.0, 0.2, 1.0)
	((s.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(0.16, 0.15, 0.15, 0.3)
	on.add_child(s)
