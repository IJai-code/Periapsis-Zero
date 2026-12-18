extends Node3D
## The Last House's night, played as the pilot (docs/periapsis-zero.md):
## 22:12 to 22:31, the night the Shelf's dome fails, before the Kestrel
## lifts at 22:40. The Founders' core is in the cellar for one night; it
## bends time near it, so the house goes wrong honestly:
##
## - the wall clocks drift apart, each running at the rate time runs where
##   it hangs (slower the nearer the core), and once you carry the core,
##   the ones you pass lose time as you go;
## - the water at the cellar tap falls slowly by the core;
## - frost grows on the inside of the window glass;
## - the pressure doors seal, the front first, the rest behind you.
##
## It ends at Wren's door: she answers it, and the night goes on as hers
## (the Prologue, at 22:31): the goodbye, the window, the launch.
##
## Beats: #lasthouse/view:x:y:z:lx:ly:lz[:x=exposure][:frost=k] a still
## camera; #lasthouse/tour (or --lasthousetour) the night by teleport, for
## the checks.

const START_MIN := 22 * 60 + 12.0     # the house's clocks, in minutes
const PACE := 1.0 / 15.0              # house minutes a real second

var house: LastHouse
var player: WrenPlayer
var env: Environment
var text: PrologueText
var minutes := START_MIN              # far from the core
var watch := START_MIN                # on the pilot's wrist
var clock_min := {}                   # each wall clock's own time
var clock_label := {}
var carrying := false
var sealed := false
var _water: CPUParticles3D
var _frost := 0.0
var _core_home := Vector3.ZERO
var _test := false
var _told := {}
var _drip := 0.0
var _tour_goodbye := false

func _ready() -> void:
	_environment()
	house = LastHouse.new()
	# The light map holds the path tracer's light as it is: shown at 1.0.
	house.exposure = 1.0
	add_child(house)
	var beat := Flow.beat
	Flow.beat = ""
	_test = beat == "tour" or "--lasthousetour" in OS.get_cmdline_user_args()
	if beat.begins_with("view:"):
		var p := beat.trim_prefix("view:").split(":")
		var cam := Camera3D.new()
		cam.fov = 72.0
		cam.near = 0.04
		add_child(cam)
		cam.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		cam.look_at(Vector3(float(p[3]), float(p[4]), float(p[5])))
		cam.make_current()
		for q in p:
			if q.begins_with("x="):
				house.set_exposure(float(q.substr(2)))
			if q.begins_with("frost="):
				house.set_frost(float(q.substr(6)))
		_clocks()
		Flow.scene_ready()
		return
	text = PrologueText.new()
	add_child(text)
	player = WrenPlayer.new()
	player.who = "pilot"
	# The cellar stair is steep (a house cut into rock): walkable as a ramp.
	player.floor_max_angle = deg_to_rad(52.0)
	player.floor_snap_length = 0.3
	add_child(player)
	player.position = LastHouse.START
	player.face(Vector3(0.0, 1.6, 3.0))
	_core_home = house.to_global(LastHouse.CORE)
	_clocks()
	_water_tap()
	_doors_start()
	_things()
	Flow.scene_ready()
	if _test:
		_tour()
	elif beat == "goodbye":
		# In the hall with the core, at Wren's door (for a look at the end).
		_told["radio"] = true
		_set_door("door_cellar", true, 0.0)
		player.global_position = house.to_global(Vector3(0.1, 0.0, -6.3))
		player.face(house.to_global(Vector3(-0.8, 1.4, -6.65)))
		_tour_goodbye = true
		await get_tree().create_timer(0.5).timeout
		_take_core()
		await get_tree().create_timer(2.0).timeout
		_knock()
	else:
		_open()

# --- Time near the core --------------------------------------------------------

## How fast time runs at a point, against far away: slow by the core.
## (A story's physics, not general relativity's numbers: enough to see.)
func rate_at(p: Vector3) -> float:
	var c := house.core.global_position if house.core else _core_home
	var d2 := p.distance_squared_to(c)
	return clampf(0.12 + 0.88 * d2 / (d2 + 6.0), 0.12, 1.0)

func _process(dt: float) -> void:
	if player == null:
		return
	var step := dt * PACE
	minutes += step
	watch += step * rate_at(player.camera.global_position)
	for k in clock_label:
		var lab: Label3D = clock_label[k]
		clock_min[k] = float(clock_min[k]) + step * rate_at(lab.global_position)
		lab.text = _hhmm(clock_min[k])
	if _water:
		var r := rate_at(_water.global_position)
		_water.gravity = Vector3(0, -9.8 * r * r, 0)
		_water.speed_scale = r
		# Each drop heard landing, as slowly as time runs at the tap.
		_drip -= dt * r
		var d := player.global_position.distance_to(_water.global_position)
		if _drip <= 0.0:
			_drip = 0.9
			if d < 5.0:
				Sfx.play("splash", -26.0 - d * 2.0, 1.6 * r + 0.4)
	if carrying:
		_frost = move_toward(_frost, 1.0, dt / 90.0)
		house.set_frost(_frost)

static func _hhmm(m: float) -> String:
	var t := int(m) % (24 * 60)
	return "%02d:%02d" % [t / 60, t % 60]

## A face on each wall clock: green digits, each keeping its own time.
func _clocks() -> void:
	for k in LastHouse.CLOCKS:
		var spec: Array = LastHouse.CLOCKS[k]
		var lab := Label3D.new()
		lab.text = _hhmm(START_MIN)
		lab.font_size = 64
		lab.pixel_size = 0.0028
		lab.modulate = Color(0.45, 1.0, 0.6)
		lab.outline_size = 0
		lab.shaded = false
		lab.double_sided = false
		house.add_child(lab)
		var n: Vector3 = spec[1]
		lab.position = (spec[0] as Vector3) + n * 0.03
		lab.basis = Basis.looking_at(-n, Vector3.UP)
		clock_label[k] = lab
		clock_min[k] = START_MIN

## The cellar tap, left running into the drain: drops that fall as slowly
## as time runs there.
func _water_tap() -> void:
	_water = CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.008
	drop.height = 0.022
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.8, 0.9, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic_specular = 1.0
	drop.material = m
	_water.mesh = drop
	_water.amount = 40
	_water.lifetime = 2.5
	_water.direction = Vector3.DOWN
	_water.spread = 2.0
	_water.initial_velocity_min = 0.1
	_water.initial_velocity_max = 0.2
	_water.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_water.emission_sphere_radius = 0.008
	house.add_child(_water)
	_water.position = LastHouse.WATER + Vector3(0.1, -0.03, 0.0)

# --- Doors -----------------------------------------------------------------------

const SLIDE := {"door_hall": Vector3(1.05, 0, 0), "door_cellar": Vector3(0, 0, -1.25), "door_wren": Vector3(0, 0, 0.95)}
var _door_shut := {}

func _doors_start() -> void:
	for k in house.doors:
		_door_shut[k] = (house.doors[k] as Node3D).position
	# The hall door stands open; the cellar's is shut until it is needed.
	_set_door("door_hall", true, 0.0)
	# The front door: sealed, a red lamp over it.
	var red := OmniLight3D.new()
	red.light_color = Color(1.0, 0.12, 0.08)
	red.light_energy = 0.8
	red.omni_range = 2.5
	house.add_child(red)
	red.position = Vector3(0.0, 2.3, -10.85)

func _set_door(k: String, open: bool, secs := 1.2) -> void:
	var d := house.doors.get(k) as Node3D
	if d == null:
		return
	var to: Vector3 = _door_shut[k] + (SLIDE.get(k, Vector3.ZERO) if open else Vector3.ZERO)
	var solid := d.get_node_or_null("solid_" + k) as StaticBody3D
	if solid:
		solid.process_mode = Node.PROCESS_MODE_DISABLED if open else Node.PROCESS_MODE_INHERIT
		(solid.get_child(0) as CollisionShape3D).disabled = open
	if secs <= 0.0:
		d.position = to
		return
	var t := create_tween()
	t.tween_property(d, "position", to, secs).set_trans(Tween.TRANS_SINE)

# --- What is in the house ---------------------------------------------------------

var _it := {}

func _thing(id: String, at: Vector3, box: Vector3, prompt: String, f: Callable, reach := 1.5) -> Interactable:
	var it := Interactable.new(box, "[E] " + prompt, reach)
	it.position = at
	house.add_child(it)
	it.activated.connect(f)
	_it[id] = it
	return it

func _things() -> void:
	_thing("radio", Vector3(2.65, 1.05, -2.9), Vector3(0.4, 0.3, 0.35), "Listen", _radio)
	_thing("watch", Vector3(-0.35, 0.78, -2.3), Vector3(0.25, 0.15, 0.25), "Take your watch", _take_watch)
	_thing("photo", Vector3(2.85, 1.8, -1.6), Vector3(0.2, 0.3, 0.3), "Look", func(): text.note("Wren at four, the day the big window went in. She would not stand still for it.", 5.0))
	_thing("books", Vector3(-0.85, 0.82, -2.5), Vector3(0.4, 0.2, 0.3), "Look", func(): text.note("Her grandfather's books, the real paper ones. He reads them aloud to the seedlings. He says it helps. Wren says it helps him.", 6.0))
	_thing("suitcase", Vector3(-1.8, 0.3, -4.5), Vector3(0.6, 0.4, 0.4), "Look", func(): text.note("Your bag, packed since Tuesday. Three shirts, the good socks, and a drawing Wren made you promise not to open till the Fold.", 6.0))
	_thing("window", Vector3(0.0, 1.35, -0.3), Vector3(3.6, 1.4, 0.4), "Look out", _window, 1.8)
	_thing("wren", Vector3(-0.78, 1.1, -6.65), Vector3(0.2, 1.8, 0.9), "Knock", _knock)
	_thing("front", Vector3(0.0, 1.1, -11.0), Vector3(1.0, 1.8, 0.2), "Open", func(): text.note("SEALED: DISTRICT PRESSURE LOW. The district's air is going. The house keeps its own.", 4.0))
	_thing("ladder", LastHouse.LADDER + Vector3(0, 1.2, 0), Vector3(0.6, 2.2, 0.3), "Climb to the hatch", _ladder)
	_thing("core", LastHouse.CORE, Vector3(0.5, 0.5, 0.5), "Take the core", _take_core, 1.4)
	_thing("tap", LastHouse.WATER, Vector3(0.3, 0.3, 0.3), "Look", _tap)
	(_it["core"] as Interactable).set_meta("prompt", "")

## The house's sound: its air plant's hum, and (once the district's dome is
## failing) the rock's low groan through the walls.
var _hum: AudioStreamPlayer
var _groan: AudioStreamPlayer

func _sound() -> void:
	_hum = AudioStreamPlayer.new()
	_hum.stream = Sfx.hum_stream()
	_hum.volume_db = -22.0 + Flow.sfx_db()
	add_child(_hum)
	_hum.play()
	_groan = AudioStreamPlayer.new()
	_groan.stream = preload("res://scripts/prologue/prologue.gd")._rumble()
	_groan.volume_db = -60.0
	add_child(_groan)

func _groan_up(db: float, secs: float) -> void:
	if not _groan.playing:
		_groan.play()
	create_tween().tween_property(_groan, "volume_db", db + Flow.sfx_db(), secs)

func _open() -> void:
	Flow.music(false)
	_sound()
	text.title("The Last House", "Cradle, the Shelf. 22:12.")
	await get_tree().create_timer(5.0).timeout
	text.hint("Mouse to look.  W A S D to walk.  E to use.", 6.0)
	await get_tree().create_timer(6.0).timeout
	_radio()

func _radio() -> void:
	if not _told.has("radio"):
		_told["radio"] = true
		text.radio("COUNCIL", "Shelf district four: the dome is losing pressure. Seal your doors and stay inside. Kestrel, you are cleared to lift at twenty-two forty. The core goes up with you.", 9.0)
		await get_tree().create_timer(9.5).timeout
		_groan_up(-30.0, 6.0)
		text.note("The core has been in your cellar since this morning. Nobody else on the Shelf has a cellar that locks.", 6.0)
		_set_door("door_cellar", true)
		Sfx.play("door", -12.0, 0.9)
		(_it["core"] as Interactable).set_meta("prompt", "[E] Take the core")
		return
	text.radio("COUNCIL", "...seal your doors. Reserve stands at forty years and two months.", 5.0)

func _take_watch() -> void:
	_told["watch"] = true
	(_it["watch"] as Interactable).set_meta("prompt", "[E] Check your watch")
	(_it["watch"] as Interactable).activated.disconnect(_take_watch)
	(_it["watch"] as Interactable).activated.connect(_check_watch)
	house.find_child("watch", true, false).set("visible", false)
	_check_watch()

func _check_watch() -> void:
	var wall := float(clock_min.get("clock_cr", minutes))
	var behind := wall - watch
	if absf(behind) < 0.5:
		text.note("Your watch: %s. The kitchen clock agrees." % _hhmm(watch), 4.0)
	else:
		text.note("Your watch: %s. The kitchen clock says %s. You set them together this morning." % [_hhmm(watch), _hhmm(wall)], 6.0)

func _window() -> void:
	if _frost > 0.3:
		text.note("Frost on the inside of the glass, growing from the corners. The heating is on. It should not be cold in here.", 6.0)
	else:
		text.note("The giant, filling the west. The Bleed going up into its bands: our air. The Kestrel's pad is lit on the rock below Wren's window.", 6.0)

func _knock() -> void:
	if carrying:
		_goodbye()
		return
	if _told.has("knock"):
		text.say("WREN", "Still not asleep. You can stop checking.", 4.0)
		return
	_told["knock"] = true
	text.say("WREN", "I'm asleep.", 2.5)
	await get_tree().create_timer(2.8).timeout
	text.say("WREN", "Grandad's asleep too, in the chair, with his mouth open. I'm making a list of the noises.", 5.0)
	await get_tree().create_timer(5.3).timeout
	text.say("WREN", "Come and say goodbye properly before you go. Not through a door. Doors don't count.", 5.0)

func _tap() -> void:
	if carrying:
		text.note("The water falls as water does now. It was the core.", 4.0)
	else:
		text.note("The tap's been dripping all week. Down here the drops fall slowly, like something filmed. They take a long time to reach the drain.", 6.0)

func _take_core() -> void:
	if carrying or not _told.has("radio"):
		return
	carrying = true
	(_it["core"] as Interactable).set_meta("prompt", "")
	# Carried at the bottom of the view, its light with you.
	var c := house.core
	c.reparent(player.camera)
	var t := create_tween()
	t.tween_property(c, "position", Vector3(0.24, -0.36, -0.6), 0.8).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(c, "scale", Vector3.ONE * 0.45, 0.8)
	# Up close it is a light to see by, not to look into.
	var m := c.material_override as StandardMaterial3D
	if m:
		t.parallel().tween_property(m, "emission_energy_multiplier", 0.9, 0.8)
	Sfx.play("objective", -8.0, 0.7)
	text.note("It is warm, and heavier than it looks. Up close the light in it moves the way a candle does, slowly, a long way down.", 6.0)
	_seal_watch()
	await get_tree().create_timer(6.5).timeout
	_check_watch()

## Once the core is up the stair, the house seals round you: the doors
## behind you shut, one, then the other.
func _seal_watch() -> void:
	while not sealed:
		await get_tree().create_timer(0.25).timeout
		var p := house.to_local(player.global_position)
		if p.y > -0.2 and p.x < 0.75 and p.z < -5.3:
			sealed = true
	if _groan:
		_groan_up(-22.0, 3.0)
	text.radio("HOUSE", "Pressure falling. Sealing.", 3.0)
	Sfx.play("alarm", -10.0)
	_set_door("door_cellar", false, 1.4)
	Sfx.play("shutter", -8.0, 0.8)
	await get_tree().create_timer(1.8).timeout
	_set_door("door_hall", false, 1.6)
	Sfx.play("shutter", -6.0, 0.7)
	await get_tree().create_timer(2.0).timeout
	text.note("The hall, Wren's door, and the hatch. The clocks in here say three different times.", 6.0)

func _ladder() -> void:
	if not carrying:
		text.note("The hatch to the roof and the Kestrel's pad. Not without the core.", 4.0)
		return
	text.say("WREN", "(through the door) You're not going up that ladder before you come in here.", 4.0)

func _goodbye() -> void:
	player.enabled = false
	# She opens it herself: nine, in a jumper over her pyjamas, the room's
	# lamp behind her.
	var wren := Person.make("wren")
	wren.scan = true
	wren.solid = false
	house.add_child(wren)
	wren.position = Vector3(-1.25, 0.0, -6.65)
	wren.face(player.global_position)
	_set_door("door_wren", true, 1.0)
	Sfx.play("door", -14.0, 1.1)
	await player.turn_to(house.to_global(Vector3(-1.1, 1.2, -6.65)), 1.0)
	_walk(wren, Vector3(-0.85, 0.0, -6.65), 0.8)
	text.say("WREN", "Is that it? It's glowing. Grandad, wake up, it's glowing.", 4.0)
	await get_tree().create_timer(4.0).timeout
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	layer.add_child(fade)
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, 2.0)
	await t.finished
	if _tour_goodbye:
		return
	Flow.set_progress("lasthouse_done", true)
	Flow.go("wren")

func _walk(p: Person, to: Vector3, speed := 1.0) -> void:
	var from := p.position
	var d := from.distance_to(to)
	if d < 0.05:
		return
	p.face(house.to_global(to))
	var t := 0.0
	while t < d / speed:
		t += get_process_delta_time()
		p.position = from.lerp(to, t * speed / d)
		p.locomote(speed)
		await get_tree().process_frame
	p.position = to
	p.locomote(0.0)

## The checks' run: every step, by teleport.
func _tour() -> void:
	var steps := []
	await get_tree().create_timer(1.0).timeout
	_told["radio"] = true
	_set_door("door_cellar", true, 0.0)
	(_it["core"] as Interactable).set_meta("prompt", "[E] Take the core")
	_take_watch()
	steps.append("watch")
	var far := rate_at(house.to_global(LastHouse.START + Vector3(0, 1.6, 0)))
	var near := rate_at(house.to_global(LastHouse.WATER))
	steps.append("rates %.2f/%.2f" % [far, near])
	player.global_position = house.to_global(Vector3(2.6, -2.6, -9.0))
	await get_tree().create_timer(1.0).timeout
	steps.append("cellar floor y %.2f" % house.to_local(player.global_position).y)
	await get_tree().create_timer(20.0).timeout
	steps.append("cellar clock lost %.1f min" % (float(clock_min["clock_cr"]) - float(clock_min["clock_cellar"])))
	_take_core()
	await get_tree().create_timer(0.5).timeout
	steps.append("core %s" % carrying)
	# Up the stair on foot: stand at its foot facing the hall, walk forward.
	player.global_position = house.to_global(Vector3(3.9, -2.65, -7.6))
	player.face(house.to_global(Vector3(0.0, 1.6, -7.6)))
	await get_tree().create_timer(0.5).timeout
	Input.action_press("forward")
	var t := 0.0
	while t < 8.0 and house.to_local(player.global_position).x > 0.3:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Input.action_release("forward")
	var up := house.to_local(player.global_position)
	steps.append("stair walked %.1fs to x %.2f y %.2f" % [t, up.x, up.y])
	player.global_position = house.to_global(Vector3(0.0, 0.05, -8.0))
	await get_tree().create_timer(2.0).timeout
	steps.append("hall floor y %.2f" % house.to_local(player.global_position).y)
	await get_tree().create_timer(4.0).timeout
	steps.append("sealed %s" % sealed)
	var spread := 0.0
	for k in clock_min:
		spread = maxf(spread, absf(float(clock_min[k]) - float(clock_min["clock_cr"])))
	steps.append("clock spread %.1f min" % spread)
	_tour_goodbye = true
	_knock()
	await get_tree().create_timer(9.0).timeout
	var w := house.find_children("*", "Person", false, false)
	steps.append("wren at door %s" % (w.size() > 0 and absf((w[0] as Node3D).position.x + 0.85) < 0.1))
	Report.line("LASTHOUSE %s" % " | ".join(steps))
	Report.line("LASTHOUSE done")
	get_tree().quit()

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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.34)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
