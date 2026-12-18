class_name Slope
extends Node3D
## The Slope: the Founders' Ladder, a tether hung from a station over the
## Nadir down toward its horizon, ridden stop by stop. Each stop deeper the
## sky closes to a cone overhead and home's clock runs faster
## (docs/periapsis-zero.md).
##
## Beats (Flow.beat): "view:<stop>:<yaw>:<pitch>[:fov[:x:z]]" a still for
## shots; "tour" rides all the way down on its own (and quits, under
## --slopetour).

## Per stop: the escape cone's half-angle (radians), the blueshift the eye
## sees, home time per pilot minute (in days).
const STOPS := [
	{"name": "the Spindle", "cone": 1.95, "boost": 1.15, "home_days": 61.0},
	{"name": "Stop one", "cone": 1.3, "boost": 1.5, "home_days": 365.0},
	{"name": "Stop two", "cone": 0.62, "boost": 2.2, "home_days": 2920.0},
	{"name": "Stop three", "cone": 0.2, "boost": 3.4, "home_days": 14600.0},
]

var env: Environment
var sky_mat: ShaderMaterial
var cam: Camera3D
var car: LiftCar
## What light there is from the sky: straight down through the skylight,
## narrower and bluer each stop.
var skylight: SpotLight3D
var film: Film
var pilot: WrenPlayer
var deck: LadderDeck
## The Founders' own car, far below the last stop.
var below: Node3D
var _door_use: Interactable
var _stop_things: Array[Interactable] = []
var _seen_founders := false
var text: PrologueText
var watch: Label
## Where the car is: 0 at the Spindle, 3 at the last stop, between while
## it rides.
var depth := 0.0
var stop := 0
var riding := false
## Time: the pilot's own (seconds), and home's (days) since the Kestrel left.
var pilot_secs := 0.0
## (The flight out, six days near the Nadir's well, cost eleven months.)
var home_days := 335.0
var _test := false
var _shake := 0.0
var _heard := 0
var _queue: Array = []
var _speaking := false

## Wren's messages, by Wren's age: sent once a year or so from Cradle, and
## heard down here as fast as home's years go by.
const WREN := [
	[10.0, "It's been a year. I finished your move: knight to f6. Your turn."],
	[11.0, "The watch is eleven minutes slow. I set it right, then I set it back. Slow is where you are."],
	[12.0, "They closed the west fields. We grow beans in the corridor now. I'm in charge of the beans."],
	[13.5, "I sleep in your room now. I hope that's okay. The window's better."],
	[15.0, "Nobody at school talks about the Kestrel any more. I do. They're sick of me."],
	[16.5, "I passed the flight exam, first try. They asked who taught me. I said you did. By leaving."],
	[18.5, "I'm flying the supply runs to the Shelf. You can see the Bleed from up there. I wave. Stupid."],
	[21.0, "Cradle has twenty years of air. They're building ships to leave. I'm on the list."],
	[24.0, "I'm older than you were when you left. That's a strange thing to type."],
	[28.0, "I've a daughter. She asks where you are. I tell her you're the slow one in the family."],
	[33.0, "The watch stopped. I had it mended. The man said it was the best-made thing he'd seen. I know."],
	[38.0, "The first ships left today. Ours is the last. I've kept the chess board. Still your move."],
	[44.0, "I'm not angry. I was, for a long time. I'm not now. Whatever you found, I hope it was worth it."],
	[48.5, "This is the last one from Cradle. We lift in the morning. I'll leave the window open."],
]

func _ready() -> void:
	_environment()
	car = LiftCar.new()
	# The light maps hold the path tracer's light (since bake_kit bakes
	# through the light-map UVs): shown near 1.0.
	car.exposure = 0.8
	add_child(car)
	deck = LadderDeck.new()
	deck.exposure = 0.6
	add_child(deck)
	deck.show_stop(0)
	deck.visible = false
	skylight = SpotLight3D.new()
	skylight.position = Vector3(0, 6.0, 0)
	skylight.rotation_degrees = Vector3(-90, 0, 0)
	skylight.spot_range = 9.0
	skylight.shadow_enabled = true
	skylight.light_color = Color(0.7, 0.82, 1.0)
	add_child(skylight)
	_shaft()
	var beat := String(Flow.beat)
	_test = "--slopetour" in OS.get_cmdline_user_args() or beat == "tour"
	if beat.begins_with("view:"):
		var p := beat.split(":")
		set_stop(int(p[1]) if p.size() > 1 else 0)
		cam = Camera3D.new()
		cam.fov = float(p[4]) if p.size() > 4 else 75.0
		add_child(cam)
		cam.rotation_degrees = Vector3(float(p[3]) if p.size() > 3 else 20.0, float(p[2]) if p.size() > 2 else 0.0, 0.0)
		cam.position = Vector3(float(p[5]) if p.size() > 5 else 0.0, 1.66, float(p[6]) if p.size() > 6 else 0.9)
		cam.near = 0.04
		cam.make_current()
		if p.size() > 7 and p[7] == "deck":
			# The door open on a stop's deck, for a look at it.
			deck.visible = true
			deck.show_stop(int(p[1]))
			car.open_door(true)
		film = Film.new()
		cam.add_child(film)
		Flow.scene_ready()
		return
	set_stop(0)
	pilot = WrenPlayer.new()
	pilot.who = "pilot"
	pilot.position = Vector3(0.3, 0.0, 0.6)
	pilot.rotation.y = deg_to_rad(-40.0)
	add_child(pilot)
	film = Film.new()
	pilot.camera.add_child(film)
	text = PrologueText.new()
	add_child(text)
	_watch()
	_things()
	Flow.scene_ready()
	_begin()

func _begin() -> void:
	_loop_start("hum", Sfx.hum_stream(), -20.0)
	await get_tree().create_timer(1.5).timeout
	text.note("Six days out from Cradle. The Kestrel is docked at the Spindle, above the Nadir. At home, eleven months have gone.", 7.0)
	await get_tree().create_timer(8.0).timeout
	text.hint("Mouse to look.  W A S D to move.  E to use.")
	await get_tree().create_timer(3.0).timeout
	text.note("The Founders' Ladder: a cable hung from here down toward the Nadir, and a car on it. Each stop down, the clocks at home run faster.", 7.0)
	if _test:
		await get_tree().create_timer(8.0).timeout
		for i in 3:
			await descend()
			await get_tree().create_timer(4.0).timeout
		car.open_door(true)
		await get_tree().create_timer(3.0).timeout
		pilot.position = Vector3(0.3, 0.0, 3.9)
		pilot.rotation.y = 0.0
		await get_tree().create_timer(1.0).timeout
		await _founders()
		await get_tree().create_timer(4.0).timeout
		Report.line("SLOPE done, depth %.1f, home %.1f years, messages %d, founders %s" % [depth, home_days / 365.25, _heard, _seen_founders])
		get_tree().quit()

## The lever and the radio, the bag, the floor port.
func _things() -> void:
	var things := [
		[Vector3(-1.32, 1.3, -0.15), Vector3(0.25, 0.5, 0.5), "Pull the lever", func(): descend() if stop < STOPS.size() - 1 else ascend()],
		[Vector3(-1.18, 1.05, 0.45), Vector3(0.4, 0.3, 0.35), "Listen", _radio],
		[Vector3(0.0, 0.05, 0.0), Vector3(0.8, 0.1, 0.8), "Look down", func(): text.note(["Through the port: the cable, lit for twenty metres, then nothing. Not dark: nothing.", "Below, very far, a light. The next stop.", "Below, a light much nearer now. Somebody left it on.", "Below the last stop the cable goes on into the black. Nothing comes back up it."][stop], 6.0)],
		[Vector3(-0.55, 0.65, -1.15), Vector3(0.5, 0.35, 0.3), "Look", func(): text.note("Your bag. In the side pocket, the photo from Wren's desk. You took it. Wren will have noticed.", 6.0)],
	]
	for th in things:
		var it := Interactable.new(th[1], "[E] %s" % th[2], 1.5)
		it.position = th[0]
		add_child(it)
		var f: Callable = th[3]
		it.activated.connect(func() -> void: f.call())

func _radio() -> void:
	if _queue.is_empty() and not _speaking:
		text.note("Static. Home is %s away, as the radio counts it." % _home_text(), 5.0)

## Ride down to the next stop: the cable streams up past the windows, the
## sky closes, home's years go.
func descend() -> void:
	if riding or stop >= STOPS.size() - 1:
		return
	await _ride(stop + 1)

func ascend() -> void:
	if riding or stop <= 0:
		return
	await _ride(stop - 1)

func _ride(to: int) -> void:
	riding = true
	if car._door_target > 0.0:
		car.open_door(false)
		await get_tree().create_timer(1.8).timeout
	_clear_stop()
	var from := depth
	Sfx.play("click", -10.0, 0.6)
	_loop_start("ride", Prologue._rumble(), -40.0)
	film.cinematic(true, 0.5)
	var secs := 40.0
	var t := 0.0
	while t < secs:
		var dt := get_process_delta_time()
		t += dt
		var k := smoothstep(0.0, 1.0, t / secs)
		depth = lerpf(from, float(to), k)
		var speed := sin(PI * t / secs)
		_loop_volume("ride", lerpf(-40.0, -12.0, speed))
		_shake = 0.25 + 0.5 * speed
		_scroll(speed * (8.0 if to > from else -8.0) * dt)
		_set_depth(depth)
		# The deck: falls away above as the car leaves a stop, comes up from
		# below as it reaches the next (the car is what moves).
		var dir := 1.0 if to > from else -1.0
		if t < secs * 0.2 and int(from) > 0:
			deck.visible = true
			deck.position.y = dir * 60.0 * pow(t / (secs * 0.2), 2.0)
		elif t > secs * 0.75 and to > 0:
			if not deck.visible or deck.position.y * dir > 0.0:
				deck.show_stop(to)
			deck.visible = true
			deck.position.y = -dir * 60.0 * pow(1.0 - (t - secs * 0.75) / (secs * 0.25), 2.0)
		else:
			deck.visible = false
		await get_tree().process_frame
	stop = to
	_set_depth(float(to))
	deck.position.y = 0.0
	deck.visible = to > 0
	deck.show_stop(to)
	_at_stop(to)
	_shake = 0.0
	_loop_stop("ride", 2.0)
	Sfx.play("click", -8.0, 0.5)
	film.cinematic(false)
	text.note("%s. Here a minute of yours is %s at home." % [STOPS[to].name.capitalize(), _rate_text(STOPS[to].home_days)], 6.0)
	if to >= 2:
		await get_tree().create_timer(6.5).timeout
		text.hint("Look up.", 5.0)
	riding = false

## What there is to do at a stop: the door, and the Founders' things.
func _at_stop(i: int) -> void:
	if i == 0:
		return
	_door_use = Interactable.new(Vector3(1.0, 2.0, 0.3), "[E] Open the door", 1.4)
	_door_use.position = Vector3(0, 1.0, LiftCar.D + 0.05)
	add_child(_door_use)
	_door_use.activated.connect(func() -> void:
		car.open_door(true)
		_door_use.queue_free()
		text.note("No air out there. The suit seals at the wrist and neck with a click you feel more than hear.", 5.0))
	var things: Array = []
	match i:
		1:
			things = [
				[Vector3(-1.2, 0.5, 3.9), Vector3(0.9, 0.8, 0.7), "Look", "Their generator. The gauge reads three-quarters full. At home it was filled a hundred and nine years ago."],
				[Vector3(1.45, 0.6, 4.35), Vector3(0.6, 1.0, 0.6), "Look", "A searchlight, aimed straight down the cable. To see what was coming up it, or to be seen from below."],
				[Vector3(0.2, 0.25, 4.4), Vector3(0.6, 0.4, 0.4), "Read", "A logbook in the toolbox, the Founders' hand: 'Day 2. Home sends a message every hour by our clocks. We read them all. None of us can bear to answer the old ones.'"],
			]
		2:
			things = [
				[Vector3(0.0, 0.9, 3.45), Vector3(0.5, 0.6, 0.5), "Look", "The lamp is still burning. At home it was lit a hundred and ten years ago. Down here it has burned for four days."],
				[Vector3(0.9, 0.6, 4.05), Vector3(0.8, 1.1, 0.9), "Look", "A rocking chair, turned to face the rail. Somebody sat here and watched the sky close."],
				[Vector3(-0.3, 0.5, 3.5), Vector3(1.0, 0.7, 0.7), "Read", "Pages under the lamp: 'Day 4. Tomas says we should go back up. We would come home to strangers. We stay one more day, and the day costs eight years.'"],
			]
		3:
			things = [
				[Vector3(0.3, 0.75, 4.45), Vector3(0.5, 0.6, 0.5), "Look through", _founders],
				[Vector3(-0.6, 0.1, 4.2), Vector3(0.5, 0.3, 0.5), "Read", "Letters from home to the Founders, a century old, held down by a bolt. On top, in a child's writing: 'Come back when you can. I'll still be here.'"],
			]
			_place_below()
	for th in things:
		var it := Interactable.new(th[1], "[E] %s" % th[2], 1.4)
		it.position = th[0]
		add_child(it)
		_stop_things.append(it)
		var what = th[3]
		it.activated.connect(func() -> void:
			if what is Callable:
				what.call()
			else:
				text.note(what, 8.0))

func _clear_stop() -> void:
	for it in _stop_things:
		if is_instance_valid(it):
			it.queue_free()
	_stop_things.clear()
	if is_instance_valid(_door_use):
		_door_use.queue_free()

## The Founders' car: on the same cable, far below the last stop, its
## lights on. Someone at its window.
func _place_below() -> void:
	if below:
		return
	below = Node3D.new()
	below.position = Vector3(0.0, -90.0, 0.0)
	add_child(below)
	var their := BakedSet.new()
	their.glb = "res://art/slope/lift_car.glb"
	their.lightmap = "res://art/slope/lift_car_lightmap.png"
	their.exposure = 1.2
	below.add_child(their)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.8, 0)
	glow.light_color = Color(0.86, 0.92, 1.0)
	glow.light_energy = 2.0
	glow.omni_range = 7.0
	below.add_child(glow)
	var who := Person.make("pilot")
	who.scan = true
	who.solid = false
	who.suit_tint = Color(0.5, 0.42, 0.34)
	who.position = Vector3(0.2, 0.0, 0.9)
	below.add_child(who)
	who.look_at(Vector3(0.2, 90.0, 6.0), Vector3.UP, true)
	who.gesture("wave")
	# A moment into the wave, and then held: an hour of theirs is a lifetime
	# up here.
	get_tree().create_timer(1.1).timeout.connect(func() -> void:
		who.process_mode = Node.PROCESS_MODE_DISABLED)

## The binoculars at the last stop, down at the Founders.
func _founders() -> void:
	var c := pilot.camera
	pilot.enabled = false
	pilot.turn_to(below.global_position + Vector3(0.2, 1.4, 0.9), 2.0)
	var t := create_tween()
	t.tween_property(c, "fov", 3.0, 2.5).set_trans(Tween.TRANS_SINE)
	if film:
		film.cinematic(true, 0.3)
	await get_tree().create_timer(3.0).timeout
	text.note("Far down the cable, a light: their car. A figure at its window, one hand raised.", 6.0)
	await get_tree().create_timer(7.0).timeout
	text.note("You watch for a long time. The hand does not move. For them you have been here less than a second.", 7.0)
	await get_tree().create_timer(8.0).timeout
	t = create_tween()
	t.tween_property(c, "fov", 72.0, 2.0)
	await t.finished
	if film:
		film.cinematic(false)
	pilot.enabled = true
	pilot._look_lock = false
	if not _seen_founders:
		_seen_founders = true
		await get_tree().create_timer(1.0).timeout
		text.note("The Ladder ends here. To reach them you would have to go lower than any cable. The Kestrel could.", 7.0)

func _scroll(metres: float) -> void:
	if car.tether and car.tether.material_override:
		var m := car.tether.material_override as StandardMaterial3D
		m.uv1_offset.y = fmod(m.uv1_offset.y - metres / 1.2, 1.0)

func _process(dt: float) -> void:
	if pilot == null:
		return
	pilot_secs += dt
	var rate := _rate_at(depth)
	home_days += rate * dt / 60.0
	if watch:
		var s := int(pilot_secs)
		watch.text = "YOUR WATCH   %02d:%02d:%02d\nCRADLE   +%s   ·   Wren is %d" % [s / 3600, (s / 60) % 60, s % 60, _home_text(), _wren_age()]
	# Wren's messages, as home's years reach them.
	while _heard < WREN.size() and 9.0 + home_days / 365.25 >= WREN[_heard][0]:
		_queue.append(WREN[_heard])
		_heard += 1
		if _heard == WREN.size():
			_queue.append([-1.0, ""])
	if not _queue.is_empty() and not _speaking:
		_speak()
	var c := pilot.camera
	c.h_offset = (randf() - 0.5) * 0.01 * _shake
	c.v_offset = (randf() - 0.5) * 0.01 * _shake

func _speak() -> void:
	_speaking = true
	var m: Array = _queue.pop_front()
	if m[0] < 0.0:
		await get_tree().create_timer(3.0).timeout
		text.note("Then nothing. The radio counts on: forty years, forty-one. Nobody is sending.", 8.0)
		await get_tree().create_timer(9.0).timeout
		_speaking = false
		return
	# The more are waiting, the less time each has: deep down they come in
	# faster than anyone could answer them.
	var hold := clampf(7.5 - _queue.size() * 1.6, 3.2, 7.5)
	text.radio("WREN, %d" % int(m[0]), m[1], hold)
	await get_tree().create_timer(hold + 0.4).timeout
	_speaking = false

func _wren_age() -> int:
	return 9 + int(home_days / 365.25)

func _rate_at(d: float) -> float:
	var i := clampi(int(floor(d)), 0, STOPS.size() - 2)
	var f := clampf(d - i, 0.0, 1.0)
	return exp(lerpf(log(STOPS[i].home_days), log(STOPS[i + 1].home_days), f))

static func _rate_text(days: float) -> String:
	if days < 365.0:
		return "%d months" % roundi(days / 30.44)
	var y := days / 365.25
	return "a year" if y < 1.5 else "%d years" % roundi(y)

func _home_text() -> String:
	var y := int(home_days / 365.25)
	var mo := int(fmod(home_days, 365.25) / 30.44)
	if y == 0:
		return "%d month%s" % [mo, "" if mo == 1 else "s"]
	return "%d year%s %d month%s" % [y, "" if y == 1 else "s", mo, "" if mo == 1 else "s"]

## The watch: small, low on the left, as a film's subtitle for time.
func _watch() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 39
	add_child(layer)
	watch = Label.new()
	watch.add_theme_font_override("font", ReachStyle.round_bold)
	watch.add_theme_font_size_override("font_size", 15)
	watch.add_theme_color_override("font_color", Color(0.93, 0.9, 0.84, 0.82))
	watch.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	watch.add_theme_constant_override("shadow_outline_size", 8)
	watch.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	watch.offset_left = 36
	watch.offset_top = -86
	watch.offset_bottom = -36
	watch.offset_right = 600
	layer.add_child(watch)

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

var _shaft_mat: ShaderMaterial

## The skylight's light in the car's air: a soft shaft to the floor, and
## the dust turning in it.
func _shaft() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.5
	c.bottom_radius = 0.62
	c.height = 2.8
	c.radial_segments = 24
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = load("res://shaders/slope/shaft.gdshader")
	c.material = _shaft_mat
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 1.4, 0)
	add_child(mi)
	var dust := CPUParticles3D.new()
	dust.amount = 160
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.5, 1.25, 0.5)
	dust.direction = Vector3(0, -1, 0)
	dust.spread = 180.0
	dust.initial_velocity_min = 0.005
	dust.initial_velocity_max = 0.03
	dust.gravity = Vector3(0, -0.004, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.006, 0.006)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.albedo_color = Color(0.8, 0.88, 1.0, 0.5)
	q.material = dm
	dust.mesh = q
	dust.position = Vector3(0, 1.3, 0)
	add_child(dust)

func set_stop(i: int) -> void:
	_set_depth(float(clampi(i, 0, STOPS.size() - 1)))

## The sky and its light at a depth between stops (the cone narrowing as
## the square root of the height left, so evenly in its logarithm).
func _set_depth(d: float) -> void:
	var i := clampi(int(floor(d)), 0, STOPS.size() - 2)
	var f := clampf(d - i, 0.0, 1.0)
	var a: Dictionary = STOPS[i]
	var b: Dictionary = STOPS[i + 1]
	var cone := exp(lerpf(log(a.cone), log(b.cone), f))
	var boost := lerpf(a.boost, b.boost, f)
	sky_mat.set_shader_parameter("cone", cone)
	sky_mat.set_shader_parameter("boost", boost)
	# The light down the skylight: its cone the sky's, brighter as the sky
	# gathers (the same light through less and less of the sky).
	skylight.spot_angle = minf(rad_to_deg(cone) * 0.5, 80.0)
	skylight.light_energy = 1.5 * boost * boost
	env.ambient_light_energy = 0.04 + 0.05 * cone
	if _shaft_mat:
		_shaft_mat.set_shader_parameter("strength", 0.025 * boost * boost)

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/slope/horizon_sky.gdshader")
	sky_mat.set_shader_parameter("panorama", load("res://art/sky/space-reach.jpg"))
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.7, 0.9)
	env.ambient_light_energy = 0.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_exposure = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
