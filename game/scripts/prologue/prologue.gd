class_name Prologue
extends Node3D
## The last night, as Wren: nine, in their room cut into the Shelf's cliff,
## the giant and the Bleed in the window and the drop below it. The pilot
## comes to say goodbye and gives Wren a watch set to the ship's clock; then
## the window, and the Kestrel going up past it into the Bleed.
##
## Everything far away is one path-traced panorama (the sky); the room is
## path traced too, its light baked (WrenRoom). What moves is real: the
## people, Wren's own body, the door, the ship.

## The sun and the giant as the vista was rendered (art/godot/cradle_vista.py),
## in this scene's axes (the window faces +Z).
const SUN := Vector3(-0.9, 0.1, 0.42)
const GIANT := Vector3(0.25, 0.42, 0.87)
## Where things are in the room (WrenRoom's axes).
const START := Vector3(-0.35, 0.0, -1.5)
const WINDOW := Vector3(0.0, 1.25, 0.2)
const DOOR := Vector3(1.02, 0.0, -5.6)

var beat := ""
var room: WrenRoom
var env: Environment
var sun: DirectionalLight3D
var cam: Camera3D
var wren: WrenPlayer
var pilot: Person
var ship: Node3D
var text: PrologueText
var film: Film
var _seen := {}
var _told := false
var _shake := 0.0
var _test := false

func _ready() -> void:
	beat = Flow.beat
	Flow.beat = ""
	_test = "--prologuetour" in OS.get_cmdline_user_args() or beat == "tour"
	_environment()
	room = WrenRoom.new()
	# A night interior, the camera opened up: the baked light (physical, from
	# the path tracer) drawn three times as bright; the live lights below are
	# set to match it.
	room.exposure = 3.0
	add_child(room)
	_lights()
	text = PrologueText.new()
	add_child(text)
	if beat.begins_with("view:"):
		# view:<x>:<y>:<z>:<yaw>:<pitch>[:<fov>]: a still camera in the room.
		var p := beat.trim_prefix("view:").split(":")
		cam = Camera3D.new()
		cam.near = 0.03
		cam.far = 2000.0
		add_child(cam)
		cam.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		cam.rotation = Vector3(deg_to_rad(float(p[4])), deg_to_rad(float(p[3])), 0.0)
		cam.fov = float(p[5]) if p.size() > 5 else 70.0
		cam.make_current()
		if p.size() > 7:
			film = Film.new()
			cam.add_child(film)
			film.cinematic(true, float(p[7]))
		for q in p:
			if q.begins_with("x="):
				room.set_exposure(float(q.substr(2)))
		if p.size() > 6 and p[6].begins_with("pilot"):
			_place_pilot(Vector3(0.1, 0, -2.4), p[6] == "pilotk")
			pilot.face(cam.position)
		Flow.scene_ready()
		return
	wren = WrenPlayer.new()
	add_child(wren)
	film = Film.new()
	wren.camera.add_child(film)
	wren.position = START
	wren.face(Vector3(0.6, 1.6, 30.0))
	_things()
	Flow.scene_ready()
	_night()

# --- The night --------------------------------------------------------------

func _night() -> void:
	Flow.music(false)
	_loop_start("room", _room_tone(), -22.0)
	if beat == "launch":
		_launch_now()
		return
	await get_tree().create_timer(4.0).timeout
	text.hint("Mouse to look.  W A S D to walk.  E to pick something up.", 7.0)
	# The pilot comes when Wren has looked at a few things, or soon anyway.
	var t := 0.0
	var wait := 8.0 if _test else 75.0
	while t < wait and _seen.size() < 3:
		t += 0.25
		await get_tree().create_timer(0.25).timeout
	await _goodbye()
	await _window()

## The things in the room, each a line of what Wren knows.
func _things() -> void:
	var things := [
		["radio", Vector3(1.9, 0.92, -2.55), Vector3(0.4, 0.3, 0.35), "Listen", _radio],
		["chess", Vector3(0.95, 0.66, -0.9), Vector3(0.45, 0.2, 0.45), "Look", func(): text.note("Move thirty-one. Under the white queen, a scrap of paper in the pilot's hand: YOUR MOVE.", 6.0)],
		["binoculars", Vector3(0.25, 0.56, 0.16), Vector3(0.3, 0.2, 0.22), "Look through", _binoculars],
		["photo", Vector3(2.0, 0.95, -3.35), Vector3(0.2, 0.3, 0.25), "Look", func(): text.note("You and the pilot, the day the window went in. You are four. The giant was smaller then.", 6.0)],
		["seedlings", Vector3(1.7, 0.86, -0.32), Vector3(0.6, 0.2, 0.5), "Look", func(): text.note("Tomatoes, fourteen days. The council gives every room a tray. The lamp hums.", 5.0)],
		["mask", Vector3(0.25, 1.32, -4.92), Vector3(0.3, 0.35, 0.2), "Look", func(): text.note("Your mask, by the door. Every child has one. You have never needed it inside.", 5.0)],
		["clock", Vector3(1.85, 0.86, -2.15), Vector3(0.2, 0.18, 0.2), "Look", func(): text.note("22:31. You were meant to be asleep at nine.", 4.0)],
	]
	for th in things:
		var it := Interactable.new(th[2], "[E] %s" % th[3], 1.4)
		it.position = th[1]
		add_child(it)
		var id: String = th[0]
		var f: Callable = th[4]
		it.activated.connect(func() -> void:
			_seen[id] = true
			f.call())

func _radio() -> void:
	text.radio("COUNCIL", "...reserve stands at forty years and two months. The Kestrel lifts at twenty-two forty. Shelf residents, keep your shutters open. Watch her go.", 8.0)

func _binoculars() -> void:
	# Through them: the giant's bands, and the Bleed going up into them.
	wren.enabled = false
	var c := wren.camera
	var fov := c.fov
	await wren.turn_to(c.global_position + GIANT.normalized() * 100.0, 0.9)
	var t := create_tween()
	t.tween_property(c, "fov", 9.0, 0.8).set_trans(Tween.TRANS_CUBIC)
	await t.finished
	text.note("The Bleed. Our air, going up into the giant's bands. The pilot says it has been going for longer than there have been people here.", 7.0)
	await get_tree().create_timer(6.5).timeout
	t = create_tween()
	t.tween_property(c, "fov", fov, 0.6).set_trans(Tween.TRANS_CUBIC)
	await t.finished
	wren.enabled = true

## The door; the pilot; the watch.
func _goodbye() -> void:
	_told = true
	Sfx.play("door", -8.0)
	room.open_door(true)
	_place_pilot(DOOR, false)
	await get_tree().create_timer(0.8).timeout
	text.say("Pilot", "Hey. You're supposed to be asleep.", 3.2)
	wren.enabled = false
	await wren.turn_to(pilot.global_position + Vector3(0, 1.6, 0), 1.0)
	# Across the room to Wren, and down on one knee.
	var to := wren.global_position + (pilot.global_position - wren.global_position).normalized() * 0.85
	to.y = 0.0
	await _walk(pilot, to)
	pilot.face(wren.global_position)
	pilot.pose("kneel", 0.8)
	film.cinematic(true, 1.0)
	# Focus on the face (kneeling, about a metre up).
	var face := Node3D.new()
	pilot.add_child(face)
	face.position = Vector3(0, 1.02, 0.08)
	film.subject = face
	await wren.turn_to(pilot.global_position + Vector3(0, 1.1, 0), 0.8)
	await get_tree().create_timer(1.0).timeout
	pilot.pose("kneel_talk", 0.5)
	await text.say("Pilot", "I know. Me neither.", 3.0)
	await text.say("Pilot", "Give me your arm.", 2.6)
	Sfx.play("click", -12.0)
	text.note("The pilot fastens a watch round your wrist. It is too big. It ticks.", 4.0)
	await get_tree().create_timer(2.5).timeout
	await text.say("Pilot", "It keeps the Kestrel's time. Mine. Out there my clock runs slower than yours.", 5.0)
	await text.say("Pilot", "So this will fall behind. When you look at it, that's how far away I am.", 5.0)
	var pick := await text.choose(["How long?", "Don't go."])
	if pick == 0:
		await text.say("Pilot", "For me? Not long.", 3.0)
		await text.say("Pilot", "For you... long enough that you'll be taller. Don't get taller than me.", 5.0)
	else:
		await text.say("Pilot", "If I don't, nobody does. Forty years of air, Wren.", 4.0)
		await text.say("Pilot", "I want you to have all of them.", 3.5)
	await text.say("Pilot", "Finish the game for me. I left you a move.", 4.0)
	pilot.pose("", 0.8)
	await get_tree().create_timer(1.0).timeout
	await text.say("Pilot", "Watch from the window. I'll flash the lights.", 3.6)
	await _walk(pilot, DOOR + Vector3(0, 0, -0.6))
	room.open_door(false)
	film.cinematic(false)
	film.subject = null
	Sfx.play("door", -10.0)
	await get_tree().create_timer(1.2).timeout
	pilot.queue_free()
	pilot = null
	wren.enabled = true

## Wren at the window; the Kestrel goes up.
func _window() -> void:
	var t := 0.0
	while t < (3.0 if _test else 40.0) and wren.global_position.z < -1.1:
		t += 0.25
		await get_tree().create_timer(0.25).timeout
	if wren.global_position.z < -1.1:
		text.hint("Go to the window.", 5.0)
		while t < (4.0 if _test else 70.0) and wren.global_position.z < -1.1:
			t += 0.25
			await get_tree().create_timer(0.25).timeout
	await _launch_now()

func _launch_now() -> void:
	if film:
		film.cinematic(true, 0.5)
	if wren:
		if _test:
			wren.position = Vector3(0.1, 0.0, -0.75)
		# The rumble turns Wren to the window (once; the look is theirs after).
		wren.turn_to(Vector3(-4.0, 2.5, 40.0), 2.5)
	ship = Hull.model("kestrel")
	add_child(ship)
	# Side-on to the window, nose to the left.
	ship.rotation.y = PI * 0.5
	var below := Vector3(-2.0, -60.0, 17.0)
	var hover := Vector3(-1.5, 2.6, 14.0)
	ship.position = below
	_ship_lights(ship)
	var glow: OmniLight3D = ship.get_node("engine_glow")
	var plume := _plume()
	ship.add_child(plume)
	# The rumble first, then the light from under the window.
	_loop_start("engines", _rumble(), -40.0)
	var k := 0.0
	while k < 1.0:
		k += get_process_delta_time() / 5.0
		_loop_volume("engines", lerpf(-40.0, -8.0, k))
		_shake = k * 0.6
		var e := k * k * 900.0
		room.flash(ship.global_position, Color(1.0, 0.66, 0.38) * e)
		glow.light_energy = k * 8.0
		(glow.get_meta("bounce") as DirectionalLight3D).light_energy = k * 1.6
		(plume.get_meta("mat") as ShaderMaterial).set_shader_parameter("power", k * 0.9)
		await get_tree().process_frame
	# Up past the window, and still.
	var tw := create_tween()
	tw.tween_property(ship, "position", hover, 7.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	while tw.is_running():
		room.flash(ship.global_position + Vector3(0, -4, 0), Color(1.0, 0.66, 0.38) * 900.0)
		_shake = 0.6
		await get_tree().process_frame
	_shake = 0.2
	# Three flashes of the lights: for Wren.
	for i in 3:
		room.flash(ship.global_position, Color(1.0, 0.95, 0.9) * 2600.0)
		glow.light_energy = 14.0
		Sfx.play("click", -18.0, 0.6)
		await get_tree().create_timer(0.35).timeout
		room.flash(ship.global_position + Vector3(0, -4, 0), Color(1.0, 0.66, 0.38) * 600.0)
		glow.light_energy = 6.0
		await get_tree().create_timer(0.55).timeout
	await get_tree().create_timer(1.2).timeout
	# Away, up into the Bleed, toward the giant.
	var away := GIANT.normalized() * 9000.0 + Vector3(-1200, 0, 0)
	tw = create_tween()
	tw.tween_property(ship, "position", away, 24.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var t := 0.0
	while tw.is_running():
		t += get_process_delta_time()
		var near := clampf(1.0 - t / 6.0, 0.0, 1.0)
		room.flash(ship.global_position, Color(1.0, 0.66, 0.38) * 900.0 * near)
		_shake = 0.4 * near
		_loop_volume("engines", lerpf(-30.0, -8.0, near))
		if t > 12.0:
			break
		await get_tree().process_frame
	room.flash(Vector3(0, 0, 100), Color(0, 0, 0))
	_shake = 0.0
	await get_tree().create_timer(4.0).timeout
	_loop_stop("engines", 3.0)
	text.note("You look at the watch. 22:41:07. The same as the clock on the desk.", 5.0)
	await get_tree().create_timer(6.0).timeout
	text.note("You watch it all night. By morning it is four seconds slow.", 5.5)
	await get_tree().create_timer(7.0).timeout
	await Hud.fade_out(2.5)
	_loop_stop("room", 2.0)
	if _test:
		Report.line("PROLOGUE done, seen %d" % _seen.size())
		get_tree().quit()
		return
	await text.title("PERIAPSIS ZERO", "Every minute out there costs two months at home.")
	Flow.set_progress(Home.DONE, true)
	Flow.set_progress("prologue_wren_seen", true)
	Flow.go("reach")

func _process(dt: float) -> void:
	if ship and is_instance_valid(ship):
		var st := ship.get_node_or_null("strobe") as Node3D
		if st:
			st.visible = fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.07
	if _shake > 0.0 and wren:
		var c := wren.camera
		c.h_offset = (randf() - 0.5) * 0.012 * _shake
		c.v_offset = (randf() - 0.5) * 0.012 * _shake
	elif wren:
		wren.camera.h_offset = 0.0
		wren.camera.v_offset = 0.0

func _place_pilot(at: Vector3, still: bool) -> void:
	pilot = Person.make("pilot")
	pilot.scan = true
	pilot.solid = false
	pilot.suit_tint = Color(0.36, 0.38, 0.32)
	add_child(pilot)
	pilot.position = at
	if still:
		pilot.pose("kneel_talk", 0.0)

func _walk(p: Person, to: Vector3, speed := 1.25) -> void:
	var from := p.position
	var d := from.distance_to(to)
	if d < 0.05:
		return
	p.face(to)
	var t := 0.0
	while t < d / speed:
		t += get_process_delta_time()
		p.position = from.lerp(to, t * speed / d)
		p.locomote(speed)
		await get_tree().process_frame
	p.position = to
	p.locomote(0.0)

## The engines' plume: a bright core and a long, widening cone of light
## (additive, no texture), under the ship.
## The Kestrel at night: what lights it is its own. The engine glow under
## the hull (lighting its belly and the cliff), the red and green running
## lights, a white strobe, the cockpit's warm light; and the giant's, on a
## light that touches only the ship (layer 2), as bright as the giant is on
## the baked room.
func _ship_lights(n: Node3D) -> void:
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2
	var glow := OmniLight3D.new()
	glow.name = "engine_glow"
	glow.light_color = Color(1.0, 0.7, 0.42)
	glow.light_energy = 0.0
	glow.omni_range = 40.0
	glow.omni_attenuation = 1.2
	glow.position = Vector3(0, -2.6, 0)
	# (Its highlights on the belly's plates glittered: diffuse only.)
	glow.light_specular = 0.1
	n.add_child(glow)
	# The engines' light back off the cliff face below: warm, soft, from
	# under and in front, on the side Wren sees.
	var bounce := DirectionalLight3D.new()
	bounce.basis = Basis.looking_at(Vector3(0.1, 0.55, 0.85), Vector3.UP)
	bounce.light_color = Color(1.0, 0.68, 0.42)
	bounce.light_energy = 0.0
	bounce.light_cull_mask = 2
	bounce.light_specular = 0.3
	bounce.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	bounce.name = "bounce"
	add_child(bounce)
	glow.set_meta("bounce", bounce)
	var giant := DirectionalLight3D.new()
	giant.basis = Basis.looking_at(-GIANT.normalized(), Vector3.UP)
	giant.light_color = Color(0.78, 0.84, 1.0)
	giant.light_energy = 3.0
	giant.light_cull_mask = 2
	giant.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(giant)
	var cockpit := OmniLight3D.new()
	cockpit.light_color = Color(1.0, 0.78, 0.5)
	cockpit.light_energy = 1.5
	cockpit.omni_range = 4.0
	cockpit.position = Vector3(0, 0.6, -6.0)
	n.add_child(cockpit)
	# Running lights: a lamp and a bright point you see, at each wingtip.
	for side in [[-4.5, Color(1.0, 0.1, 0.06)], [4.5, Color(0.1, 1.0, 0.35)]]:
		var at := Vector3(side[0], 0.2, 1.5)
		var l := OmniLight3D.new()
		l.light_color = side[1]
		l.light_energy = 1.2
		l.omni_range = 5.0
		l.position = at
		n.add_child(l)
		n.add_child(_bead(at, side[1], 0.12))
	var strobe := _bead(Vector3(0, 1.9, 3.0), Color(1, 1, 1), 0.16)
	strobe.name = "strobe"
	n.add_child(strobe)

func _bead(at: Vector3, colour: Color, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour * 6.0
	mi.material_override = m
	mi.position = at
	mi.layers = 2
	return mi

## Four drive plumes straight down from the belly (the game's plume: hot at
## the nozzle, fading and cooling to its tip, soft at its edges), warm in
## an atmosphere, not the blue of vacuum. `power` is set as the engines run.
func _plume() -> Node3D:
	var n := Node3D.new()
	n.name = "plumes"
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/plume.gdshader")
	m.set_shader_parameter("hot", Color(1.0, 0.86, 0.62))
	m.set_shader_parameter("cool", Color(1.0, 0.42, 0.16))
	m.set_shader_parameter("power", 0.0)
	n.set_meta("mat", m)
	# (From the three lift grilles of the rocket hull: one in the nose, one under each pod.)
	for p in [Vector2(0.0, -4.6), Vector2(-1.62, 2.4), Vector2(1.62, 2.4)]:
		var c := CylinderMesh.new()
		c.top_radius = 0.55
		c.bottom_radius = 1.6
		c.height = 16.0
		c.radial_segments = 16
		c.rings = 1
		c.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (UV.y runs 0 at the top of a CylinderMesh: flipped so the top is the nozzle.)
		mi.position = Vector3(p.x, -1.6 - c.height / 2.0, p.y)
		n.add_child(mi)
	return n

# --- Sound --------------------------------------------------------------------

var _loops := {}

func _loop_start(id: String, stream: AudioStream, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db + Flow.sfx_db()
	add_child(p)
	p.play()
	_loops[id] = p

func _loop_volume(id: String, db: float) -> void:
	if _loops.has(id):
		(_loops[id] as AudioStreamPlayer).volume_db = db + Flow.sfx_db()

func _loop_stop(id: String, secs: float) -> void:
	if not _loops.has(id):
		return
	var p: AudioStreamPlayer = _loops[id]
	_loops.erase(id)
	var t := create_tween()
	t.tween_property(p, "volume_db", -60.0, secs)
	t.tween_callback(p.queue_free)

## The room at night: the air handler's hum, and far off, now and then, the
## rock of the Shelf groaning (filtered noise, low).
static func _room_tone() -> AudioStreamWAV:
	return Sfx.hum_stream()

static func _rumble() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 4
	var data := PackedByteArray()
	data.resize(n * 2)
	var a := 0.0
	var b := 0.0
	for i in n:
		var w := randf() * 2.0 - 1.0
		a += (w - a) * 0.02
		b += (a - b) * 0.05
		var v := clampf(b * 9.0, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	return s

# --- Setting --------------------------------------------------------------------

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/prologue/vista.gdshader")
	mat.set_shader_parameter("vista", load("res://art/prologue/vista.png"))
	sky.sky_material = mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	# What lights the people and Wren's hands: the room's own bounce, warm
	# from the lamp and the giant (the baked surfaces ignore it).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.34)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

## Lights for what moves (the baked room needs none): the sun through the
## window, the giant's fill, the desk lamp.
func _lights() -> void:
	sun = DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN.normalized(), Vector3.UP)
	sun.light_color = Color(1.0, 0.92, 0.82)
	# Night: the sun is under the horizon (kept, at nothing, for the launch).
	sun.light_energy = 0.0
	sun.visible = false
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 12.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	var g := DirectionalLight3D.new()
	g.basis = Basis.looking_at(-GIANT.normalized(), Vector3.UP)
	# The giant's light through the window: cool, the key for the people.
	g.light_color = Color(0.74, 0.84, 1.0)
	g.light_energy = 1.5
	g.shadow_enabled = true
	g.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	g.directional_shadow_max_distance = 10.0
	g.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(g)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(1.92, 1.2, -2.95)
	lamp.light_color = Color(1.0, 0.62, 0.34)
	lamp.light_energy = 6.6
	lamp.omni_range = 4.5
	add_child(lamp)
