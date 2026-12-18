class_name Home
extends Node3D
## The first night: Home, the last city, on the Shelf of Cradle, the broken
## world (CradleWorld). The colony's hall looks out west over the edge: the
## pad on the ledge below with the Kestrel on her tower, the fragments, the
## giant tearing Cradle apart and the Bleed, its air, streaming up to it.
## The night: wake in the hall, find Wren at the window, go to the dock,
## light the Kestrel (HomeLaunch), into the Fold, and on to the Reach.

var env: Environment
var sun: DirectionalLight3D
var cam: Camera3D
var world: CradleWorld
var hall: Node3D
var tower: Node3D
var kestrel: Node3D
var player: Player
var wren: Person
var _wren_talk: Interactable
var _door: AutoDoor
var _talked := false
var _leaving := false
var _tour := false

## Seen once: the next New Game goes straight to the Reach.
const DONE := "home_done"

func _ready() -> void:
	_tour = "--hometour" in OS.get_cmdline_user_args()
	_environment()
	world = CradleWorld.new()
	add_child(world)
	_colony()
	_hall_life()
	var beat := Flow.beat
	Flow.beat = ""
	_people()
	# The title's backdrop (since 2026-12-16): the last city, small on the
	# Shelf at the edge of the broken world, the cliff over it, black space
	# beside it for the menu. A slow drift, no people to steer.
	if has_meta("backdrop"):
		Flow.backdrop_k = 0.8
		tree_exiting.connect(func() -> void: Flow.backdrop_k = 1.0)
		player.enabled = false
		# Off the Shelf's north rim, looking west along it: the wall going
		# away on the right, the giant on the left with the Bleed rising
		# into it and the fragments between (the giant is due west, the
		# Shelf east of its tip: from most places they are back to back).
		_view("1250:110:1800:66:12:60")
		_drift_from = cam.position
		set_process(true)
		Flow.web_ready()
		return
	if beat.begins_with("view:"):
		player.enabled = false
		_view(beat.trim_prefix("view:"))
		Flow.scene_ready()
		return
	Flow.scene_ready()
	if beat == "launch":
		_launch()
		return
	_script()

## The hall at night: ceiling light, the signs, the departures board.
func _hall_life() -> void:
	var hq := Flow.high_quality()
	for z in [-4.0, -14.0, -24.0, -34.0, -42.0]:
		var l := OmniLight3D.new()
		l.light_cull_mask = 3
		l.position = Vector3(0.5, 6.6, z)
		l.omni_range = 11.0
		l.light_energy = 1.1
		l.light_color = Color(1.0, 0.86, 0.72)
		add_child(l)
	# Low warm light along the window sill, so faces at the glass read
	# against the night outside.
	var sill := OmniLight3D.new()
	sill.light_cull_mask = 3
	sill.position = Vector3(-4.2, 0.6, -22.0)
	sill.omni_range = 9.0
	sill.light_energy = 0.9 if hq else 0.7
	sill.light_color = Color(1.0, 0.62, 0.38)
	add_child(sill)
	var signs := ["AIR EXCHANGE", "SEED VAULT", "THE LAST ORBIT", "CRADLE MEDICAL", "SUITS & SEALS", "COUNCIL"]
	var i := 0
	for z in [-3.4, -9.9, -16.4, -22.9, -29.4, -35.9]:
		var l := Label3D.new()
		l.text = signs[i]
		l.font = Style.sans_bold
		l.pixel_size = 0.004
		l.font_size = 96
		l.modulate = Color(1.0, 0.85, 0.7)
		l.position = Vector3(5.97, 3.6, z)
		l.rotation_degrees = Vector3(0, -90, 0)
		add_child(l)
		i += 1
	var board := Label3D.new()
	board.text = "CRADLE  ·  THE SHELF  ·  AIR RESERVE 40 Y 2 M\nDEPARTURES   KESTREL  ·  THE FOLD  ·  NOW BOARDING"
	board.font = Style.mono_bold
	board.pixel_size = 0.0025
	board.font_size = 64
	board.modulate = Surfaces.ION
	board.position = Vector3(-0.12, 6.6, -22.0)
	board.rotation_degrees = Vector3(0, -90, 0)
	add_child(board)

## Wren at the window, the colony's people about, you by the medical bay.
func _people() -> void:
	Surfaces.remove_named(hall, "doors")
	var aft := AutoDoor.make(Vector3(-1.0, 0.0, -0.18), PI, Vector2(2.0, 2.6))
	aft.locked = true
	add_child(aft)
	wren = Person.make("wren")
	add_child(wren)
	wren.position = Vector3(-4.7, 0.0, -24.0)
	wren.rotation.y = deg_to_rad(90.0)
	wren.add_to_group("walker")
	_wren_talk = Interactable.new(Vector3(0.9, 1.6, 0.9), "[E] Talk to Wren", 1.8)
	_wren_talk.position = wren.position + Vector3(0, 0.8, 0)
	add_child(_wren_talk)
	_wren_talk.activated.connect(_talk)
	# People at the glass, watching the Bleed: it is brighter tonight.
	for p in [["crowd1", Vector3(-4.6, 0, -10.0), 80.0], ["crowd3", Vector3(-4.4, 0, -33.0), 100.0], ["crowd2", Vector3(3.2, 0, -18.0), -60.0], ["hale", Vector3(-1.4, 0, -41.2), 0.0]]:
		var q := Person.make(p[0])
		add_child(q)
		q.position = p[1]
		q.rotation.y = deg_to_rad(p[2])
		# The sun reaches them only through the glass: no shadow passes.
		for mi: GeometryInstance3D in q.find_children("*", "GeometryInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player = Player.new()
	add_child(player)
	player.position = Vector3(-1.0, 0.05, -2.0)
	player.face(Vector3(-4.0, 1.6, -24.0))
	_door = AutoDoor.make(Vector3(-1.0, 0.0, -43.82), 0.0, Vector2(3.2, 3.2), 3.0)
	_door.locked = true
	_door.lock_text = "Not yet. Wren is at the window."
	_door.reach = 3.0
	add_child(_door)
	_door.passed.connect(_leave)

func _script() -> void:
	Flow.music(false)
	await get_tree().create_timer(0.6).timeout
	if _tour:
		Report.line("HOMETOUR start")
	else:
		await Hud.card("CRADLE", "THE LAST CITY  ·  FORTY YEARS OF AIR", 2.6)
	Hud.prompt("[W][A][S][D] Walk      [Shift] Run      [Mouse] Look\nClick the game to take control", 9.0)
	Hud.say("Council", "Air for tonight: eighty-one percent. The Bleed is strong. Keep the inner doors shut.", 6.0)
	Hud.objective("Find [Wren] at the window", "Before you go")
	Hud.waypoint(wren, "WREN", 1.4)
	if _tour:
		await get_tree().create_timer(1.0).timeout
		player.position = wren.position + Vector3(1.2, 0.05, 0.4)
		player.face(wren.global_position + Vector3(0, 1.0, 0))
		await get_tree().create_timer(0.5).timeout
		_talk()

func _process(dt: float) -> void:
	if _drift_from != Vector3.INF and cam:
		# Toward the Shelf a few metres a minute: enough to feel the depth.
		_drift_t += dt
		cam.position = _drift_from + Vector3(0.09, 0.012, -0.05) * _drift_t
		return
	if player and player.enabled and not _talked and is_instance_valid(wren):
		Hud.objective_extra("%d m" % int(maxf(0.0, player.global_position.distance_to(wren.global_position) - 1.0)))

func _talk() -> void:
	if _talked:
		return
	_talked = true
	_wren_talk.set_meta("prompt", "")
	Hud.clear_prompt()
	Hud.waypoint(null)
	Hud.silence()
	player.enabled = false
	player.face(wren.global_position + Vector3(0, 1.0, 0))
	wren.face(player.global_position)
	Hud.letterbox(true)
	var t := Talk.open(self, "wren", wren, null)
	await t.finished
	Hud.letterbox(false)
	wren.face(wren.global_position + Vector3(-5, 0, 0))
	player.enabled = true
	_door.locked = false
	Hud.objective("Go to the [dock]", "The big door at the end of the hall")
	Hud.waypoint(_door, "DOCK", 1.6)
	Hud.say("Council", "Kestrel's pilot to the dock, please. The Fold will not wait.", 5.0)
	if _tour:
		Report.line("HOMETOUR talked %s" % Lore.known("home_wren"))
		await get_tree().create_timer(0.5).timeout
		player.position = Vector3(-1.0, 0.05, -40.5)
		player.face(Vector3(-1.0, 1.6, -50.0))
		var t0 := Time.get_ticks_msec()
		while not _leaving and Time.get_ticks_msec() - t0 < 8000:
			player.position.z -= 0.08
			await get_tree().physics_frame
		if not _leaving:
			Report.line("HOMETOUR door stuck at z=%.1f" % player.position.z)
			_leave()

func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	Hud.clear_prompt()
	Hud.waypoint(null)
	Hud.silence()
	await Hud.fade_out(0.8)
	player.enabled = false
	player.visible = false
	_launch()
	await Hud.fade_in(1.0)

func _launch() -> void:
	if player:
		player.enabled = false
		player.visible = false
	var l := HomeLaunch.new()
	l.home = self
	add_child(l)
	l.entered_fold.connect(_fold)

## Into the Fold: the light goes, the words, and the Reach.
func _fold() -> void:
	Flow.set_progress(DONE, true)
	if _tour:
		Report.line("HOMETOUR fold reached, done %s" % Flow.progress(DONE, false))
		get_tree().quit()
		return
	Hud.silence()
	Hud.clear_objective()
	await Hud.fade_out(1.6)
	await Hud.card("THE FOLD", "WHERE TIME RUNS DIFFERENTLY", 2.4)
	Flow.go("reach")

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = CradleWorld.sky_material()
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# The sky is black: what fills the shadows is the giant's light, warm
	# off its bands, and the core's from below. (A violet fill made every
	# shaded face lilac.)
	env.ambient_light_color = Color(0.46, 0.38, 0.32)
	env.ambient_light_energy = 0.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	# What is left of Cradle's air: thin, so the far fragments only dim
	# toward the black they hang in (a bright haze against a black sky
	# turned them milky, which no air does), a little warm toward the sun.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.05, 0.04, 0.045)
	env.fog_density = 0.00006
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.06
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# The sun first: the sky reads the first light as its sun.
	sun = DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-CradleWorld.SUN, Vector3.UP)
	sun.light_color = Color(1.0, 0.93, 0.86)
	sun.light_energy = 2.6
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Flow.lite() else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# Near shadows only: the Shelf's own are baked into its map (CradleWorld),
	# so what the sun needs to cast is the hall, its people, the tower and
	# the Kestrel.
	sun.directional_shadow_max_distance = 160.0
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	# The core's light, from below: every underside glows with it.
	var core := DirectionalLight3D.new()
	core.basis = Basis.looking_at(Vector3(0.25, 1.0, -0.1), Vector3.FORWARD)
	core.light_color = Color(1.0, 0.52, 0.26)
	core.light_energy = 0.45
	core.shadow_enabled = false
	# Not indoors: the hall (layer 2) is shut against the core's light.
	core.light_cull_mask = 1 | 4
	add_child(core)
	# Giantshine: the giant fills a fifth of the sky, half lit; its light
	# off the bands is the fill on every face turned from the sun.
	var gs := DirectionalLight3D.new()
	gs.basis = Basis.looking_at(-CradleWorld.GIANT.normalized(), Vector3.UP)
	gs.light_color = Color(0.95, 0.84, 0.7)
	gs.light_energy = 0.32
	gs.shadow_enabled = false
	gs.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	gs.light_cull_mask = 1 | 4
	add_child(gs)

## The colony: the hall at the origin (its window wall at x = -6, facing
## west), the launch tower on the pad below with the Kestrel on top.
func _colony() -> void:
	hall = load("res://art/hearth_concourse.glb").instantiate()
	add_child(hall)
	Surfaces.apply(hall)
	Surfaces.collide(hall)
	for mi: MeshInstance3D in hall.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2
	_tower_and_ship()
	for house in [["valley-house_a", Vector3(40, 0, 30), 20.0], ["valley-house_b", Vector3(62, 0, -36), -70.0], ["valley-house_a", Vector3(28, 0, -78), 160.0]]:
		var h: Node3D = load("res://art/%s.glb" % house[0]).instantiate()
		add_child(h)
		Surfaces.apply(h)
		h.position = house[1]
		h.rotation.y = deg_to_rad(house[2])

func _tower_and_ship() -> void:
	tower = load("res://art/valley-tower2.glb").instantiate()
	add_child(tower)
	Surfaces.apply(tower)
	tower.position = CradleWorld.PAD
	tower.rotation.y = deg_to_rad(90.0)
	kestrel = Hull.model("kestrel")
	add_child(kestrel)
	kestrel.position = CradleWorld.PAD + Vector3(0, 30.2 + 1.95, 0)
	kestrel.rotation.y = deg_to_rad(90.0)

var _drift_from := Vector3.INF
var _drift_t := 0.0

## A still camera for looking at the place: view:<name> or
## view:<x>:<y>:<z>:<yaw deg>:<pitch deg>[:<fov>].
func _view(what: String) -> void:
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 45000.0
	add_child(cam)
	var p := what.split(":")
	var named := {
		# From inside the hall, at the window, looking out west.
		"window": [-3.0, 1.7, -20.0, 90.0, -6.0, 70.0],
		# Outside, over the ledge, the pad and the drop.
		"ledge": [-8.0, 4.0, 10.0, 140.0, -10.0, 70.0],
		# From off the edge, looking back at the Shelf and the city.
		"back": [-520.0, 60.0, -180.0, -80.0, -2.0, 70.0],
		"high": [-700.0, 500.0, 900.0, -140.0, -22.0, 70.0],
		"under": [-450.0, -300.0, 300.0, -110.0, 18.0, 70.0],
		"giant": [-3.0, 1.7, -20.0, 90.0, 26.0, 75.0],
	}
	var v: Array = named.get(p[0], [])
	if v.is_empty() and p.size() >= 5:
		for s in p:
			v.append(float(s))
		if v.size() < 6:
			v.append(70.0)
	if v.is_empty():
		v = named["window"]
	cam.position = Vector3(v[0], v[1], v[2])
	cam.rotation = Vector3(deg_to_rad(v[4]), deg_to_rad(v[3]), 0.0)
	cam.fov = v[5]
	cam.make_current()
