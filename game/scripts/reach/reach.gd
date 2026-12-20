class_name Reach
extends Node3D
## The Reach, the game: the system, its bodies drawn, the Lantern, the sky
## and the light. The player, the ship, the loop and the tools hang off
## this (see the other scripts in scripts/reach).
##
## For checks: `-- --view <body>` puts a camera 4 radii off a body, sun
## behind; `--view <body>/surface` stands it at a body's first landmark.

var system: ReachSystem
var planets := {}
var lantern: Lantern
var sun: DirectionalLight3D
var env: Environment
var _view_cam: Camera3D
var player: Explorer
var ship: ReachShip
var weather: Weather
var outpost: Outpost
var keeper: Keeper
var hud: ReachHud
var loop: ReachLoop
## Hearth's clock: the years your flying costs the camp (HomeClock).
var home: HomeClock
var campfire: Campfire
var talking := false
## The Rim Run's next ring, while a run is on: {at, label} (RimRun).
var race_at := {}
var scope: Signalscope
var _load_cam: Camera3D
var _log: ShipLog
var _music: AudioStreamPlayer
var quantum: QuantumMoon
var night: NightSky
var memories: Memories
var fold: Fold
## The Choir core, carried this loop (from Ashfall's vault).
var carrying_core := false
var _core_vis: Node3D
var _map: ReachMap
var homecoming: Homecoming
var nadir: Nadir
var tells: SongTells
var echoes: Echoes
var finished := false
## Made a piece at a time with a frame between, so a browser stays
## answerable while the Reach is built (checks and desktop build in one go).
var chunk := false

func _ready() -> void:
	add_to_group("reach_root")
	# The title's backdrop shows one pier on Hearthstone: every other world
	# (and its people, grass and wrecks) would be built only to be invisible.
	var backdrop := has_meta("backdrop") or Flow.beat == "backdrop"
	if Flow.beat == "backdrop":
		Flow.beat = ""
		set_meta("backdrop", true)
	chunk = OS.has_feature("web") and not _testing(OS.get_cmdline_user_args())
	system = ReachSystem.new()
	add_child(system)
	# While a browser builds the worlds, a camera looking out at empty space:
	# the first camera to appear is the one drawn, and the explorer's, at the
	# fire, drew the whole village (every shader compiled at once) in the
	# middle of loading. _prewarm compiles them a few at a time instead.
	if chunk:
		_load_cam = Camera3D.new()
		_load_cam.far = 100.0
		add_child(_load_cam)
		_load_cam.global_position = Vector3(0, 90000, 0)
		_load_cam.look_at(Vector3(0, 200000, 1), Vector3.FORWARD)
		_load_cam.make_current()
	for key in system.order:
		var b: ReachBody = system.bodies[key]
		if key == "lantern":
			lantern = Lantern.new()
			b.node.add_child(lantern)
			fold = Fold.new()
			b.node.add_child(fold)
			homecoming = Homecoming.new()
			homecoming.reach = self
			fold.add_child(homecoming)
			continue
		if backdrop and key != "hearthstone":
			continue
		if key == "nadir":
			nadir = Nadir.new()
			b.node.add_child(nadir)
			continue
		Flow.step("before planet " + key)
		var p := Planet.make(b)
		b.node.add_child(p)
		planets[key] = p
		Flow.step("planet " + key)
		if chunk:
			await get_tree().process_frame
	_environment()
	Flow.step("environment")
	if chunk:
		await get_tree().process_frame
	await _build_sites(backdrop)
	Flow.step("sites")
	if "--count" in OS.get_cmdline_user_args():
		_count_soon()
	system.frame_changed.connect(_on_frame)
	var args := OS.get_cmdline_user_args()
	if "--unwarmed" in args:
		_watch_unwarmed.call_deferred()
	if backdrop:
		# The title's view of the village: its materials compiled a few a
		# frame first, out of sight (drawn all at once, a second's freeze).
		if _load_cam:
			await _material_zoo(_load_cam)
			_load_cam.queue_free()
			_load_cam = null
		_backdrop()
		return
	var i := args.find("--view")
	if i >= 0 and i + 1 < args.size():
		_view(args[i + 1])
		Flow.scene_ready()
		return
	if Flow.beat.begins_with("tells:"):
		# tells:view:...: the same view with the Engine's song asked for, so
		# the lights over its parts stand (SongTells).
		Lore.learn("wan_song")
		Flow.beat = Flow.beat.trim_prefix("tells:")
		tells = SongTells.new()
		tells.reach = self
		add_child(tells)
	if Flow.beat.begins_with("view:"):
		# From a browser link: #reach/view:hearthstone or view:hearthstone:surface.
		_view(Flow.beat.trim_prefix("view:").replace(":", "/"))
		Flow.beat = ""
		Flow.scene_ready()
		return
	_start_player()
	if "--maptest" in args:
		_map_test()
	if "--logtest" in args:
		_log_test()
	if "--firetest" in args:
		_fire_test()
	if "--burntest" in args:
		_burn_test()
	if "--npctest" in args:
		_npc_test()
	if "--leavetest" in args:
		_leave_test()
	if "--mapui" in args:
		_map_ui_test()
	if "--walltest" in args:
		_wall_test()
	if "--lifttest" in args:
		_lift_test()
	if "--jumptest" in args:
		_jump_test()
	if "--launchtest" in args:
		_launch_test()
	if "--landtest" in args:
		_land_test()
	if "--reftest" in args:
		_ref_test()
	if "--swimtest" in args:
		_swim_test()
	if "--proftest" in args:
		_prof_test()
	if "--arrivetest" in args:
		_arrive_test()
	if "--phantomtest" in args:
		_phantom_test()
	if "--stairtest" in args:
		_stair_test()
	if "--zerogtest" in args:
		_zerog_test()
	if "--drawcount" in args:
		_draw_count()
	if "--racetest" in args:
		_race_test()
	if "--meteortest" in args:
		_meteor_test()
	if "--jettest" in args:
		_jet_test()
	if "--suntest" in args:
		_sun_test()
	if "--bowtest" in args:
		_bow_test()
	var gt := args.find("--groundtest")
	if gt >= 0 and gt + 1 < args.size():
		_ground_test(args[gt + 1])
	if "--corelooptest" in args:
		_core_loop_test()
	if "--hometest" in args:
		_home_test()
	if "--cockpitwaketest" in args:
		_cockpit_wake_test()
	if "--waketest" in args:
		_wake_test()
	var wt := args.find("--wandertest")
	if wt >= 0:
		# --wandertest [loop seconds]: at the door's hour by default; 100 is
		# while the comet runs through Verdance's sphere.
		_wander_test(float(args[wt + 1]) if wt + 1 < args.size() and args[wt + 1].is_valid_float() else WandererSite.OPEN_FROM + 10.0)
	if "--walltestfly" in args:
		_fly_wall_test()
	var apt := args.find("--aptest")
	if apt >= 0 and apt + 1 < args.size():
		_autopilot_test(args[apt + 1])
	if "--skytest" in args:
		_sky_test()
	if "--reachwalk" in args:
		_walk_test()
	if "--seasontest" in args:
		_season_test()
	if "--keepertest" in args:
		_keeper_test.call_deferred()
	if "--ashtest" in args:
		_ash_test.call_deferred()
	if "--hatchtest" in args:
		_hatch_test.call_deferred()
	if "--helptest" in args:
		_help_test()
	if "--nadirtest" in args:
		_nadir_test()
	if "--nadirland" in args:
		_nadir_land_test()
	if "--filmreplay" in args:
		_film_replay_test()
	if "--reachfly" in args:
		_fly_test()
	if "--storytest" in args:
		# The story by teleport, standing at the vault: not a stealth check.
		HollowDrone.calm = true
		_story_test()
	var tt := args.find("--talktest")
	if tt >= 0 and tt + 1 < args.size():
		_talk_test(args[tt + 1])

## Whether this run is a check rather than a playthrough. Checks drive the
## camera and the player themselves, so the morning cinematic is skipped.
static func _testing(args: PackedStringArray) -> bool:
	for a in args:
		if a in ["--reachwalk", "--reachfly", "--maptest", "--storytest", "--talktest", "--logtest", "--firetest", "--burntest", "--npctest", "--leavetest", "--mapui", "--walltest", "--lifttest", "--jumptest", "--launchtest", "--landtest", "--skytest", "--aptest", "--reftest", "--swimtest", "--walltestfly", "--proftest", "--arrivetest", "--phantomtest", "--stairtest", "--zerogtest", "--wandertest", "--groundtest", "--racetest", "--meteortest", "--jettest", "--suntest", "--drawcount", "--cockpitwaketest", "--corelooptest", "--hometest", "--waketest", "--seasontest", "--helptest", "--ashtest", "--hatchtest", "--keepertest", "--nadirtest", "--nadirland", "--filmreplay"]:
			return true
	return false

## What to do next, until you are off the ground: Mara, Okafor's codes, the
## lift, the sky. After that the Reach is yours, and nothing is said.
func _next_goal() -> String:
	if not player or not ship or loop.ending:
		return ""
	if system.ref != "hearthstone" or (ship.piloted and ship.global_position.length() > 420.0):
		if not _launched:
			hud.end_guide("In the Kestrel, on the tower")
		_launched = true
	if _launched or (Lore.known("hearth_loop") and Lore.known("hearth_codes")):
		# Still sitting on the tower: lift-off first, then the lead.
		if not _launched and ship.piloted and ship.landed:
			return "Hold Space to lift off. Then follow the marker: " + _lead().trim_prefix("Lead: ")
		# Off the ground, or any morning after the first: the log's lead.
		return _lead()
	if not Lore.known("hearth_codes"):
		if not Talk.this_loop.has("mara") and not Lore.known("hearth_crash"):
			return "Walk to Mara by the fire (W A S D, follow the marker), look at her and press E"
		return "Walk to Mara by the fire (follow the marker) and press E: she has your launch codes"
	if ship.piloted:
		return "Hold Space to lift off" if ship.landed else "Keep holding Space to climb. Then look at a world, press T to lock it and G to fly there"
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	if village.lift.at_top():
		return "Walk under your ship and press E at the hatch to climb in"
	return "Walk to the lift at the foot of the tower and press E to ride up to your ship"

## Both suns on, whatever the hour, through the warm-up (see _giantshine).
## Two is the usual sky: the giant's light is off only when it stands near
## the Lantern. (Zoo stages with one sun as well took the zoo from 5 s to
## 20 s; the views drawn with the hour's own sky left 11 shaders to compile
## in the waking, against 2.)
var warming := false
## Through the warm-up's views: their first frame drawn in the air's fog.
## A shader is two with fog and without; the views came out without it, so
## the waking compiled the fog's version of all it saw in its first frames
## (2026-12-19: fourteen compiles in 0.15 s as the eyes opened).
var warm_fog := false

## A few frames from the tower, behind the black of the morning, so every
## material the lift-off will show (the valley, the sky, the air of the
## other worlds, the dust on the deck) is compiled before it matters.
func _prewarm() -> void:
	warming = true
	var t_warm := Time.get_ticks_msec()
	var v: Village = (planets["hearthstone"] as Planet).sites[0]
	var xf := v.ship_rest
	var up := xf.basis.y.normalized()
	var fwd := xf.basis.z.normalized()
	var side := xf.basis.x.normalized()
	var fx: LaunchFx = null
	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.near = 0.1
	cam.far = 60000.0
	add_child(cam)
	cam.make_current()
	ship.rehearse(true)
	# The launch camera's own place, then the valley from the tower, then the
	# whole crater: what a lift-off can see, seen once, behind the black.
	var views := [
		[xf.origin + side * 30.0 + fwd * 3.0 + up * 10.0, xf.origin + up * 0.5, up],
		[xf.origin + up * 55.0 + side * 6.0, xf.origin + side * 160.0, up],
		[xf.origin + up * 150.0 - side * 80.0, xf.origin, fwd],
	]
	# The fire and the people round it, near (their skinned bodies and hair
	# compile their own shaders: drawn here, not at the first sight of Mara).
	var hb: ReachBody = system.bodies["hearthstone"]
	var fire := Worlds.place(hb, "village")
	var fup := fire.basis.y
	views.append([fire.origin + fire.basis.x * 4.0 + fire.basis.z * 3.0 + fup * 1.7, fire.origin + fup * 1.0, fup])
	views.append([fire.origin - fire.basis.x * 4.0 - fire.basis.z * 3.0 + fup * 1.7, fire.origin + fup * 1.0, fup])
	# From the seat, all round: a pilot looks about before lifting off, and
	# what is beside and behind her (the deck's lamps and rails, the race's
	# rings) compiled at the first turn of the head (seven shaders at
	# once, 2026-12-19).
	var eye := ship.cam.global_position if ship.cam else xf.origin + up * 1.2
	for d: Vector3 in [fwd, side, -side, -fwd, (side - fwd).normalized(), (-side - fwd).normalized()]:
		views.append([eye, eye + d * 60.0 + up * 4.0, up])
	# The materials first, a few a frame, with nothing else in view (the
	# camera out over the crater, looking up at the empty sky): the first
	# view of the whole village used to compile every one of them in a
	# single frame, a two-and-a-half-second freeze (more on a slow PC, and a
	# browser calls that page unresponsive).
	var sky_up := (xf.origin - system.world("hearthstone")).normalized()
	cam.global_transform = Transform3D(Basis.looking_at(sky_up, sky_up.cross(Vector3.RIGHT).normalized() if absf(sky_up.x) < 0.9 else sky_up.cross(Vector3.UP).normalized()), xf.origin + sky_up * 400.0)
	var course := v.get_node_or_null("RimRun") as RimRun
	if course:
		course.rehearsing = true
	await get_tree().process_frame
	Flow.step("prewarm: setup")
	# The falling stones, drawn tiny before the eye: here without the air's
	# fog (the zoo's), and again in the first view, with it (see
	# MeteorStorm.warm_from_load).
	var storms := (planets["hearthstone"] as Planet).find_children("*", "MeteorStorm", false, false)
	var storm: MeteorStorm = storms[0] if not storms.is_empty() else null
	if storm:
		storm.warm_from_load(cam)
	await _material_zoo(cam)
	Flow.step("prewarm: zoo")
	# The lift-off's dust, made now and not before the zoo: the zoo can take
	# longer than the dust lives (LaunchFx.LIFE), and it was gone by the
	# first view, so the real lift-off compiled its grains' shaders (the
	# omni-lit, instanced ones) 0.16 s after Space.
	fx = LaunchFx.make(self, xf.origin - up * 1.85, up, 0.3)
	Flow.load_note("Last touches…")
	for view in views:
		# A machine this slow keeps the rest for first sight: a small stutter
		# in play beats another minute behind a loading screen.
		if Time.get_ticks_msec() - t_warm > WARM_BUDGET_MS:
			break
		cam.global_transform = Transform3D(Basis.looking_at((view[1] as Vector3) - (view[0] as Vector3), view[2] as Vector3), view[0] as Vector3)
		if storm and views.find(view) == 0:
			storm.warm_from_load(cam)
		for i in 2:
			warm_fog = i == 0
			var t := Time.get_ticks_msec()
			await get_tree().process_frame
			if _zlog:
				_zlines.append("%d [view %d, frame %d]" % [Time.get_ticks_msec() - t, views.find(view), i])
		Flow.step("prewarm: view")
	warm_fog = false
	for key in planets:
		(planets[key] as Planet).prepare()
	ship.rehearse(false)
	if course:
		course.rehearsing = false
	warming = false
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.pzWarm = '%d views in %d ms'" % [views.size(), Time.get_ticks_msec() - t_warm], true)
	# Its own timer may have freed it already: the load can outlast its life
	# on a slow machine, and in a release build touching it then kills the
	# engine outright (the page sits frozen on a full bar).
	if is_instance_valid(fx):
		fx.queue_free()
	if _zlog:
		JavaScriptBridge.eval("window.pzZooLog = %s" % JSON.stringify("\n".join(_zlines)), true)
	cam.queue_free()
	if _load_cam:
		_load_cam.queue_free()
		_load_cam = null

const ZOO_BUDGET_MS := 25000
var _zlog := false
var _zlines := PackedStringArray()

## A material's kind, for ?zoolog and --count.
static func _zoo_label(m: Material) -> String:
	if m == null:
		return "-"
	if m is ShaderMaterial:
		return (m as ShaderMaterial).shader.resource_path.get_file() if (m as ShaderMaterial).shader else "none"
	if m is StandardMaterial3D:
		var sm := m as StandardMaterial3D
		return "std t%d n%d e%d a%d ao%d u%d c%d %s" % [int(sm.transparency), int(sm.normal_enabled), int(sm.emission_enabled), int(sm.albedo_texture != null), int(sm.ao_enabled), int(sm.shading_mode), int(sm.cull_mode), sm.resource_name]
	return m.get_class()
const WARM_BUDGET_MS := 45000
## Past this long since the page started, the machine is too slow for the
## film: straight to the morning.
const FILM_SLOW_MS := 90000

## Every material on every world, drawn once on a fleck in front of the
## camera behind the black: a browser compiles a material the first time it
## draws it, and the first time should not be the moment a world comes into
## view at two hundred metres a second. Plain meshes and multimeshes draw
## through different shaders, so each is drawn the way it is used.
## What decides a material's shader, as a key: two materials with the same
## key compile the same program and differ only in their textures and
## numbers, so warming one warms both. (731 materials were warmed one by
## one, a frame for every few; they come to far fewer shaders.)
static var _key_props := {}
static func _shader_key(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "S%d" % (sh.get_instance_id() if sh else 0)
	if not (m is BaseMaterial3D):
		return "M%d" % m.get_instance_id()
	var cls := m.get_class()
	if not _key_props.has(cls):
		var names := []
		for p: Dictionary in m.get_property_list():
			var t: int = p.type
			if p.usage & PROPERTY_USAGE_STORAGE and (t == TYPE_BOOL or t == TYPE_INT or (t == TYPE_OBJECT and String(p.hint_string).contains("Texture"))):
				names.append(p.name)
		_key_props[cls] = names
	var parts := PackedStringArray([cls])
	for n: String in _key_props[cls]:
		var v = m.get(n)
		parts.append(str(v != null) if v is Object or v == null else str(v))
	return ",".join(parts)

## What the warm-up compiled, by shader key (for --unwarmed).
static var warmed := {}

## Debug (--unwarmed): every few seconds, any material in the scene whose
## shader the warm-up never drew, with where it is: the first-sight
## stutters, found by name.
func _watch_unwarmed() -> void:
	var told := {}
	for round in 24:
		await get_tree().create_timer(5.0).timeout
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			if not gi.is_visible_in_tree():
				continue
			var many: Variant = "particles" if gi is CPUParticles3D else gi is MultiMeshInstance3D
			var mats: Array[Material] = [gi.material_override]
			var mesh: Mesh = null
			if gi is MeshInstance3D:
				mesh = (gi as MeshInstance3D).mesh
				for i in (gi as MeshInstance3D).get_surface_override_material_count():
					mats.append((gi as MeshInstance3D).get_surface_override_material(i))
			elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
				mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			elif gi is CPUParticles3D:
				mesh = (gi as CPUParticles3D).mesh
			if mesh:
				for i in mesh.get_surface_count():
					mats.append(mesh.surface_get_material(i))
			for m in mats:
				if m == null:
					continue
				var k := "%s/%s" % [Reach._shader_key(m), many]
				if not warmed.has(k) and not told.has(k):
					told[k] = true
					var what := (m as ShaderMaterial).shader.resource_path.get_file() if m is ShaderMaterial and (m as ShaderMaterial).shader else m.get_class() + " " + m.resource_name
					print("UNWARMED t%d %s %s at %s" % [round * 5 + 5, what, many if many is String else ("multi" if many else "plain"), str(gi.get_path()).right(80)])
	print("UNWARMED done")
	get_tree().quit()

func _material_zoo(cam: Camera3D) -> void:
	var seen := warmed
	var plain: Array[Material] = []
	var multi: Array[Material] = []
	# CPU particles draw instanced, with colour and custom data per grain:
	# warmed on a plain mesh, their shaders compiled the wrong way, and the
	# real one at first sight (2026-12-19).
	var parts: Array[Material] = []
	var add := func(m: Material, many: Variant) -> void:
		if m == null:
			return
		var k := "%s/%s" % [Reach._shader_key(m), many]
		if seen.has(k):
			return
		seen[k] = true
		if many is String:
			parts.append(m)
		else:
			(multi if many else plain).append(m)
	# Everything in the Reach: the worlds, and what hangs off them outside
	# their Planet (the campfire, the ship, the people's things).
	for n in find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var many: Variant = "particles" if gi is CPUParticles3D else gi is MultiMeshInstance3D
		add.call(gi.material_override, many)
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			for i in (gi as MeshInstance3D).get_surface_override_material_count():
				add.call((gi as MeshInstance3D).get_surface_override_material(i), false)
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		elif gi is CPUParticles3D:
			mesh = (gi as CPUParticles3D).mesh
		if mesh:
			for i in mesh.get_surface_count():
				add.call(mesh.surface_get_material(i), many)
	var zoo := Node3D.new()
	add_child(zoo)
	var fleck := BoxMesh.new()
	fleck.size = Vector3.ONE * 0.04
	# (A dictionary: lambdas capture locals by value.)
	var n := {"i": 0, "batch": 6, "since": 0}
	var place := func() -> Transform3D:
		var k: int = n.i
		n.i = k + 1
		return cam.global_transform * Transform3D(Basis(), Vector3(-0.6 + (k % 24) * 0.05, -0.4 + (k / 24) * 0.05, -2.0))
	# Lit by two lamps from the start (a lamp's light is another version of
	# each shader): each material compiles lit with the rest of its batch.
	var lamps: Array[OmniLight3D] = []
	for k in 2:
		var l := OmniLight3D.new()
		l.omni_range = 6.0
		l.light_energy = 1.0
		l.shadow_enabled = false
		zoo.add_child(l)
		l.global_position = cam.global_transform * Vector3(-0.3 + k * 0.6, 0.0, -1.6)
		lamps.append(l)
	var made := 0
	var total := plain.size() + multi.size() + parts.size()
	var t0 := Time.get_ticks_msec()
	# ?zoolog: one material a frame, each frame's time and what it drew
	# (window.pzZooLog), for finding which shaders cost the most cold.
	_zlog = Flow.on_web() and str(JavaScriptBridge.eval("location.search", true)).contains("zoolog")
	var last := {"m": null}
	# Slow frames mean one at a time, so the page keeps painting; past the
	# budget the rest compile on first sight.
	var breathe := func() -> void:
		var t := Time.get_ticks_msec()
		await get_tree().process_frame
		# The batch follows the frame: halved after a slow one (the page
		# must keep painting), doubled after a quick one (a fast GPU should
		# not wait a frame per material).
		var took := Time.get_ticks_msec() - t
		n.batch = maxi(1, n.batch / 2) if took > 250 else (mini(24, n.batch * 2) if took < 80 else n.batch)
		if _zlog:
			n.batch = 1
			_zlines.append("%d %s" % [took, Reach._zoo_label(last.m)])
		n.since = 0
		Flow.load_note("Warming the shaders… %d of %d" % [n.i, total])
	for m in plain:
		if Time.get_ticks_msec() - t0 > ZOO_BUDGET_MS:
			break
		var mi := MeshInstance3D.new()
		mi.mesh = fleck
		mi.material_override = m
		last.m = m
		zoo.add_child(mi)
		mi.global_transform = place.call()
		made += 1
		n.since += 1
		if chunk and n.since >= n.batch:
			await breathe.call()
	for m in multi:
		if Time.get_ticks_msec() - t0 > ZOO_BUDGET_MS:
			break
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = fleck
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D())
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		last.m = m
		zoo.add_child(mmi)
		mmi.global_transform = place.call()
		made += 1
		n.since += 1
		if chunk and n.since >= n.batch:
			await breathe.call()
	for m in parts:
		if Time.get_ticks_msec() - t0 > ZOO_BUDGET_MS:
			break
		var cp := CPUParticles3D.new()
		cp.mesh = fleck
		cp.material_override = m
		cp.amount = 1
		cp.lifetime = 10.0
		cp.initial_velocity_min = 0.0
		cp.initial_velocity_max = 0.0
		cp.gravity = Vector3.ZERO
		cp.color_ramp = Fx._ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 1)])
		cp.local_coords = true
		last.m = m
		zoo.add_child(cp)
		cp.global_transform = place.call()
		made += 1
		n.since += 1
		if chunk and n.since >= n.batch:
			await breathe.call()
	# Then with one lamp, and none.
	for stage in ["two lamps", "one lamp", "no lamps"]:
		if stage == "one lamp":
			lamps[1].visible = false
		elif stage == "no lamps":
			lamps[0].visible = false
		for f in 2:
			var t := Time.get_ticks_msec()
			await get_tree().process_frame
			if _zlog:
				_zlines.append("%d [%s, frame %d]" % [Time.get_ticks_msec() - t, stage, f])
	if "--texlist" in OS.get_cmdline_user_args():
		# The textures the Reach draws, for the web build's choice of which
		# to block-compress (scripts/godot-split-pack.mjs).
		for t: Texture2D in _textures_in_use().values():
			if t.resource_path != "":
				print("TEXUSE " + t.resource_path)
		print("TEXUSE done")
		get_tree().quit()
		return
	if Flow.on_web():
		JavaScriptBridge.eval("window.pzZoo = '%d of %d in %d ms'" % [made, total, Time.get_ticks_msec() - t0], true)
		if _zlog:
			JavaScriptBridge.eval("window.pzZooLog = %s" % JSON.stringify("\n".join(_zlines)), true)
		if str(JavaScriptBridge.eval("location.search", true)).contains("texmem"):
			_texmem.call_deferred()
	if "--count" in OS.get_cmdline_user_args():
		print("ZOO %d plain, %d multimesh materials" % [plain.size(), multi.size()])
		var kinds := {}
		for m in plain + multi:
			var k := "?"
			if m is ShaderMaterial:
				k = (m as ShaderMaterial).shader.resource_path.get_file() if (m as ShaderMaterial).shader else "none"
			elif m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				k = "std t%d n%d e%d a%d ao%d u%d" % [int(sm.transparency), int(sm.normal_enabled), int(sm.emission_enabled), int(sm.albedo_texture != null), int(sm.ao_enabled), int(sm.shading_mode)]
			kinds[k] = kinds.get(k, 0) + 1
		for k in kinds:
			print("ZOOKIND %3d  %s" % [kinds[k], k])
		# Each standard material's settings that differ from a new one's.
		var blank := StandardMaterial3D.new()
		for m in plain + multi:
			if not m is StandardMaterial3D:
				continue
			var diff := PackedStringArray()
			for pn: String in Reach._key_props["StandardMaterial3D"]:
				var v = m.get(pn)
				var d = blank.get(pn)
				if v is Object or d is Object or v == null or d == null:
					if (v != null) != (d != null):
						diff.append("%s" % pn)
				elif v != d:
					diff.append("%s=%s" % [pn, v])
			print("ZOOSTD %s %s| %s" % ["M" if m in multi else "-", m.resource_name, " ".join(diff)])
	zoo.queue_free()

## Count once the camera exists and the places near it are awake: two
## frames, so the count is what a frame actually draws.
func _count_soon() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_count_draws()

## What the scene asks the renderer for, by world: for judging a draw-call
## budget (a browser submits each one through WebGL, which is not free).
func _count_draws() -> void:
	var total := 0
	var shadowed := 0
	var mms := 0
	# Only what is actually submitted: a hidden node (a merged piece) is
	# not a draw call.
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree():
			continue
		total += 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadowed += 1
	for mm: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false):
		if not mm.is_visible_in_tree():
			continue
		mms += 1
		if mm.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadowed += 1
	print("DRAW meshes=%d multimesh=%d shadow_casters=%d" % [total, mms, shadowed])
	# Where the triangles are (Hearthstone): instances x triangles, biggest first.
	var tri := []
	for gi: GeometryInstance3D in (planets["hearthstone"] as Planet).find_children("*", "GeometryInstance3D", true, false):
		if not gi.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var count := 1
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			count = (gi as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		var t := 0
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var idx = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		# Only what the camera's distance lets be drawn.
		var cam := get_viewport().get_camera_3d()
		if cam:
			var dd := cam.global_position.distance_to(gi.global_transform * mesh.get_aabb().get_center())
			if dd < gi.visibility_range_begin or (gi.visibility_range_end > 0.0 and dd > gi.visibility_range_end):
				continue
		var label := String(gi.get_parent().name) + "/" + String(gi.name)
		tri.append([t * count, "%s %s x%d r%.0f" % [label, mesh.resource_path.get_file(), count, gi.visibility_range_end]])
	tri.sort_custom(func(a, b): return a[0] > b[0])
	var sum := 0
	for e in tri:
		sum += int(e[0])
	print("  TRIS total in range %d" % sum)
	for k in mini(16, tri.size()):
		print("  TRIS %7d %s" % tri[k])
	for key in planets:
		var p: Planet = planets[key]
		var c := 0
		var sh := 0
		for mi: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree():
				continue
			c += 1
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				sh += 1
		var mc := 0
		for mm: MultiMeshInstance3D in p.find_children("*", "MultiMeshInstance3D", true, false):
			if mm.is_visible_in_tree():
				mc += 1
		print("  %-11s meshes=%d multimesh=%d shadow=%d" % [key, c, mc, sh])
		var kinds := {}
		for mm: MultiMeshInstance3D in p.find_children("*", "MultiMeshInstance3D", true, false):
			if not mm.is_visible_in_tree():
				continue
			var path := mm.multimesh.mesh.resource_path if mm.multimesh and mm.multimesh.mesh else "?"
			kinds[path.get_file()] = int(kinds.get(path.get_file(), 0)) + 1
		for k in kinds:
			print("      mm %-22s x%d" % [k, kinds[k]])
		for s in p.sites:
			print("    site %-12s meshes=%d" % [s.name, s.find_children("*", "MeshInstance3D", true, false).size()])

## The places on each world (Site), the campfire. In the title's backdrop,
## only Hearthstone's village: the rest is over the horizon.
func _build_sites(backdrop := false) -> void:
	var home: ReachBody = system.bodies["hearthstone"]
	campfire = Campfire.new()
	home.node.add_child(campfire)
	campfire.transform = Worlds.place(home, "village")
	var v := Village.make(home)
	v.backdrop = backdrop
	v.chunk = chunk
	# Built awake: the morning starts here, and the village switched from
	# asleep to awake later (thousands of nodes at once) was half a second
	# with no frame in a browser.
	(planets["hearthstone"] as Planet).is_ref = true
	(planets["hearthstone"] as Planet).add_site(v)
	if chunk:
		while not v.done:
			await v.built
	if backdrop:
		return
	# The morning's falling stones, and Isa's ring course in the crater.
	(planets["hearthstone"] as Planet).add_child(MeteorStorm.new())
	v.add_child(RimRun.make(home))
	Flow.step("village done")
	(planets["verdance"] as Planet).add_site(VerdanceSite.make(system.bodies["verdance"]))
	Flow.step("verdance site")
	if chunk:
		await get_tree().process_frame
	(planets["ashfall"] as Planet).add_site(AshfallSite.make(system.bodies["ashfall"]))
	# Its dawn: dust thrown up in fountains along the edge of the light.
	(planets["ashfall"] as Planet).add_child(DawnJets.make("ashfall"))
	Flow.step("ashfall site")
	if chunk:
		await get_tree().process_frame
	(planets["phantom"] as Planet).add_site(PhantomSite.make(system.bodies["phantom"]))
	(planets["wanderer"] as Planet).add_site(WandererSite.make(system.bodies["wanderer"]))
	(planets["wanderer"] as Planet).add_child(DawnJets.make("wanderer"))
	Flow.step("phantom+wanderer sites")
	if chunk:
		await get_tree().process_frame
	# Small things on every world drawn only near (Site.cull_small).
	for key in planets:
		for site in (planets[key] as Planet).sites:
			(site as Site).cull_small()
	# Small life on every world: fireflies over Hearth, ash on Ashfall, pollen
	# on Verdance, dust out on the cold ones.
	for key in planets:
		Ambience.attach(planets[key] as Planet, key)
	# After dark, Hearth's sky: stones falling through it.
	night = NightSky.new()
	night.reach = self
	(planets["hearthstone"] as Planet).add_child(night)

## Static caches hold resources; let them go with the scene, or the
## engine reports them as leaked at exit.
## ?texmem on the web: the textures the scene's materials use, by their
## graphics memory (estimated from size and format, mips counted), biggest
## first, as window.pzTex. A debugging aid: where the memory goes.
func _textures_in_use() -> Dictionary:
	var seen := {}
	var add := func(t) -> void:
		if t is Texture2D and t.get_rid().is_valid():
			seen[t.get_rid()] = t
	var from_mat := func(m) -> void:
		if m is BaseMaterial3D:
			for prop in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture", "orm_texture", "detail_albedo", "detail_normal", "heightmap_texture"]:
				add.call(m.get(prop))
		elif m is ShaderMaterial and m.shader:
			for u in m.shader.get_shader_uniform_list():
				add.call(m.get_shader_parameter(u.name))
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		from_mat.call(g.material_override)
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for i in (g as MeshInstance3D).get_surface_override_material_count():
				from_mat.call((g as MeshInstance3D).get_surface_override_material(i))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh:
			for i in mesh.get_surface_count():
				from_mat.call(mesh.surface_get_material(i))
	if env and env.sky:
		from_mat.call(env.sky.sky_material)
	return seen

func _texmem() -> void:
	await get_tree().create_timer(3.0).timeout
	var seen := _textures_in_use()
	var bpp := {Image.FORMAT_DXT1: 0.5, Image.FORMAT_DXT3: 1.0, Image.FORMAT_DXT5: 1.0, Image.FORMAT_RGTC_R: 0.5, Image.FORMAT_RGTC_RG: 1.0,
		Image.FORMAT_BPTC_RGBA: 1.0, Image.FORMAT_ETC2_RGB8: 0.5, Image.FORMAT_ETC2_RGBA8: 1.0, Image.FORMAT_L8: 1.0, Image.FORMAT_LA8: 2.0,
		Image.FORMAT_R8: 1.0, Image.FORMAT_RG8: 2.0, Image.FORMAT_RGB8: 4.0, Image.FORMAT_RGBA8: 4.0, Image.FORMAT_RGBAH: 8.0, Image.FORMAT_RGBAF: 16.0, Image.FORMAT_RGBH: 8.0}
	var rows := []
	var total := 0.0
	var by_dir := {}
	for rid in seen:
		var t: Texture2D = seen[rid]
		var f := RenderingServer.texture_get_format(rid)
		var mb := t.get_width() * t.get_height() * float(bpp.get(f, 4.0)) * 1.33 / 1048576.0
		var path := t.resource_path.trim_prefix("res://")
		rows.append([mb, "%s %dx%d f%d" % [path if path != "" else "(generated)", t.get_width(), t.get_height(), f]])
		total += mb
		var d := path.get_base_dir() if path != "" else "(generated)"
		by_dir[d] = float(by_dir.get(d, 0.0)) + mb
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var dirs := by_dir.keys()
	dirs.sort_custom(func(a, b): return by_dir[a] > by_dir[b])
	var out := ["total %.0f MB in %d textures" % [total, rows.size()]]
	for d in dirs.slice(0, 16):
		out.append("dir %s %.1f MB" % [d, by_dir[d]])
	for r in rows.slice(0, 24):
		out.append("tex %.1f MB %s" % [r[0], r[1]])
	JavaScriptBridge.eval("window.pzTex = %s" % JSON.stringify("\n".join(out)), true)

func _exit_tree() -> void:
	Grass.clear_cache()
	Valley.clear_cache()
	Crystals.clear_cache()
	KenneyKit.clear()
	Props._cache.clear()
	Worlds._noise.clear()

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/reach/sky.gdshader")
	# The real star field and its nebulae (art/godot/sky_reach.py); the
	# giant's face and rings (art/godot/giant_maps.py).
	sm.set_shader_parameter("panorama", load("res://art/sky/space-reach.jpg"))
	sm.set_shader_parameter("giant_map", load("res://art/sky/giant.jpg"))
	sm.set_shader_parameter("ring_map", load("res://art/sky/giant-rings.png"))
	sky.sky_material = sm
	sky.process_mode = Sky.PROCESS_MODE_QUALITY if Flow.high_quality() else Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.7)
	env.ambient_light_energy = 0.18
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0 if Flow.high_quality() else 0.85
	# Glow only for what is really bright (the Lantern, lava, lamps): the
	# picture is not made by bloom.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.5
	# Contact shadow where a cabin meets the grass, a rock meets the ground:
	# what the flat ambient light could not say before.
	if Flow.high_quality():
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 2.1
		env.ssao_power = 1.6
		env.ssao_detail = 0.6
	# No grade (docs/art-direction.md: the picture is made by its light, not
	# a curve laid over it). AgX alone, a little desaturated toward film.
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_saturation = 0.92
	if "--grade" in OS.get_cmdline_user_args():
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 0.78, 1.0])
		g.colors = PackedColorArray([Color(0.0, 0.018, 0.035), Color(0.175, 0.212, 0.235), Color(0.5, 0.5, 0.49), Color(0.815, 0.79, 0.74), Color(1.0, 0.975, 0.91)])
		var gt := GradientTexture1D.new()
		gt.gradient = g
		gt.width = 256
		env.adjustment_color_correction = gt
	env.fog_enabled = false
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = sun_white
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	if Flow.lite():
		# A browser submits every shadow draw through WebGL, twice over with
		# two splits: one map, out to the village's own trees, is the trade.
		sun.directional_shadow_max_distance = 145.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	else:
		sun.directional_shadow_max_distance = 220.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	# Giantshine: the giant beyond the Reach throws the Lantern's light back,
	# banded amber, onto every night side. On an airless world it is the
	# night's only light, and it comes from one side, so rock keeps its shape.
	# No shadows: one more light pass, nothing more.
	giantshine = DirectionalLight3D.new()
	giantshine.light_color = Color(0.95, 0.68, 0.48)
	giantshine.light_energy = 0.0
	giantshine.shadow_enabled = false
	giantshine.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(giantshine)
	weather = Weather.new()
	weather.reach = self
	add_child(weather)
	outpost = Outpost.new()
	outpost.reach = self
	add_child(outpost)
	keeper = Keeper.new()
	keeper.reach = self
	add_child(keeper)

var _arrived := {}
## Off Hearthstone at least once this loop (the first steps are done).
var _launched := false
var _goal_t := 0.0
## The far worlds are lit on a timer, not every frame: see _process.
var _light_t := 0.0
## Lamps are recollected on a timer; the lit ones breathe every frame.
var _lamp_t := 0.0
const PLACE_WORDS := {"verdance": "the jungle world", "ashfall": "where the Aster fell", "phantom": "the moon that moves",
	"wanderer": "the comet", "hearthstone": "home", "nadir": "where time runs slow"}

func _on_frame(from: String, to: String) -> void:
	if campfire:
		campfire.solid(to == "hearthstone")
	if planets.has(from):
		(planets[from] as Planet).set_ref(false)
	if to == "nadir" and hud and loop and not loop.ending:
		_arrive_nadir()
	if planets.has(to):
		(planets[to] as Planet).set_ref(true)
		# A world's name, the first time you reach it in a loop.
		if hud and not _arrived.has(to) and loop and not loop.ending:
			_arrived[to] = true
			hud.place((system.bodies[to] as ReachBody).title, PLACE_WORDS.get(to, ""))
			Season.note("arrive:" + to)
			if memories:
				memories.later(3.0)

func _process(_dt: float) -> void:
	var star := system.world("lantern")
	var cam := get_viewport().get_camera_3d()
	# Sunlight along the line from the Lantern to the frame's body (or to
	# the camera, out in the open).
	var target := Vector3.ZERO if system.ref != "lantern" else (cam.global_position if cam else Vector3.ZERO)
	var dir := (target - star).normalized()
	if dir.length() > 0.5:
		sun.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var power := lantern.power if lantern else 1.0
	# Below the horizon where you stand, the Lantern lights nothing near you
	# (else it would shine up through the world onto cabins and faces).
	var lit := 1.0
	if cam and system.ref != "lantern":
		var rel := cam.global_position - system.ruling().node.position
		var up := rel.normalized()
		lit = smoothstep(-0.1, 0.06, up.dot(-dir))
		# Up in space the Lantern is hidden only inside the world's shadow:
		# over its night side but out of that, its day side is lit (it was
		# black from any view on the night side, 2026-12-19).
		var behind := rel.dot(dir)
		var off_line := (rel - dir * behind).length()
		var r := system.ruling().radius
		var shade := smoothstep(-r * 0.05, r * 0.05, behind) * (1.0 - smoothstep(r * 0.97, r * 1.04, off_line))
		lit = maxf(lit, 1.0 - shade)
	# How much of the Lantern's disc the world you are on (or near) hides,
	# from the two spheres as the camera sees them; and whether there is
	# air over you to drown the corona when it is hidden.
	if lantern and cam:
		var seen := 1.0
		var bare := 0.0
		var rb := system.ruling()
		if rb and rb.key != "lantern":
			var rc := cam.global_position - rb.node.position
			var dist := maxf(rc.length(), rb.radius)
			var ts := star - cam.global_position
			var rho := asin(clampf(ReachSystem.STAR_RADIUS / maxf(ts.length(), ReachSystem.STAR_RADIUS), 0.0, 1.0))
			var alpha := asin(clampf(rb.radius / dist, 0.0, 1.0))
			var theta := acos(clampf(ts.normalized().dot(-rc.normalized()), -1.0, 1.0))
			seen = smoothstep(alpha - rho, alpha + rho, theta)
			bare = 1.0 if rb.atmo <= 0.0 or dist > rb.radius + rb.atmo else 0.0
		lantern.seen = seen
		lantern.bare = bare
	var through := _sunlight(cam, dir)
	sun.light_color = Color(through.r, through.g, through.b)
	sun.light_energy = 1.6 * power * lit * through.a
	sun.visible = lit > 0.001 or warming
	# The world under your feet is lit every frame (it is what you are
	# standing on). The others are seen from far off, where the Lantern's
	# direction drifts by a degree over minutes: ten times a second is
	# smooth, and it takes four shader writes per world off every frame.
	if planets.has(system.ref):
		(planets[system.ref] as Planet).light(star, power)
	_light_t -= _dt
	if _light_t <= 0.0:
		_light_t = 0.1
		for key in planets:
			if key != system.ref:
				(planets[key] as Planet).light(star, power)
	_air(cam)
	if warming and warm_fog:
		env.fog_enabled = true
	if weather:
		weather.step(cam, _dt)
	# Only the lamps near the camera burn; the rest are a lit dot. A village
	# of lamps should not cost a village of lights.
	_lamp_t -= _dt
	if _lamp_t <= 0.0:
		_lamp_t = 0.2
		Lamp.pump(cam)
	Lamp.animate(Time.get_ticks_msec() * 0.001)
	_carry()
	_goal_t -= _dt
	if hud and _goal_t <= 0.0:
		_goal_t = 0.5
		hud.goal(_next_goal())
	if _drift:
		_drift_t += _dt
		_place_drift()

## The Lantern's light as it reaches you (colour, and in alpha how much of
## it): white out in space and with the sun high, but through air a low sun
## has come the long way through it, and the blue is scattered out on the
## way. Golden an hour from the horizon, orange and dimmer at it: the light
## of a real sunrise on the ground, the cabins and faces, and the dawn mist
## (Weather takes its colour from this). Air mass by the sun's height
## (Kasten and Young's fit to Earth's), extinction per air mass Earth's as
## measured at a clear site, in red, green and blue (the sky shader's
## depths are set for a small world's sky and turned a low sun pure red).
## It was one white all day (2026-12-19): the sky went gold at dawn over a
## ground lit as at noon.
var sun_white := Color(1.0, 0.93, 0.82)
func _sunlight(cam: Camera3D, dir: Vector3) -> Color:
	var plain := Color(sun_white.r, sun_white.g, sun_white.b, 1.0)
	if not cam or system.ref == "lantern":
		return plain
	var b := system.ruling()
	if b.atmo <= 0.0:
		return plain
	var rel := cam.global_position - b.node.position
	var thick := 1.0 - smoothstep(0.0, b.atmo - b.radius, rel.length() - b.radius)
	if thick <= 0.0:
		return plain
	var e := maxf(rad_to_deg(asin(clampf(rel.normalized().dot(-dir), -1.0, 1.0))), 0.0)
	var am := 1.0 / (sin(deg_to_rad(e)) + 0.50572 * pow(e + 6.07995, -1.6364))
	# Against the noon sky's own (one air mass): white stays white.
	var k := maxf(am - 1.0, 0.0)
	var t := Vector3(exp(-k * 0.09), exp(-k * 0.14), exp(-k * 0.24))
	var top := maxf(t.x, maxf(t.y, t.z))
	var c := Color(sun_white.r * t.x / top, sun_white.g * t.y / top, sun_white.b * t.z / top)
	var lum := 0.2126 * t.x + 0.7152 * t.y + 0.0722 * t.z
	var mix_c := sun_white.lerp(c, thick)
	return Color(mix_c.r, mix_c.g, mix_c.b, lerpf(1.0, sqrt(lum), thick))

## Inside a body's air: haze for distance, the sky's light for ambient.
func _air(cam: Camera3D) -> void:
	if not cam:
		return
	_giantshine(cam)
	var b := system.ruling()
	if b.atmo <= 0.0:
		# No air: starlight and the Lantern's glow off the dust, just
		# enough to find your feet on the night side.
		env.fog_enabled = false
		env.ambient_light_color = Color(0.42, 0.47, 0.62)
		env.ambient_light_energy = 0.1
		# Inside the Fold: its light all round, thickening toward its heart.
		var deep := fold.depth(cam.global_position) if fold else 0.0
		if deep > 0.0:
			env.fog_enabled = true
			env.fog_light_color = Color(0.32, 0.5, 0.6).lerp(Color(0.6, 0.35, 0.55), 0.5 + 0.5 * sin(cam.global_position.x * 0.0011))
			env.fog_light_energy = 1.0
			env.fog_density = 0.00035 * deep
			env.fog_sky_affect = 0.6 * deep
			env.ambient_light_color = Color(0.45, 0.6, 0.7)
			env.ambient_light_energy = 0.24 + 0.4 * deep
			if hud and deep > 0.15 and not _arrived.has("fold") and loop and not loop.ending:
				_arrived["fold"] = true
				hud.place("The Fold", "where the Reach opens")
				Season.note("fold")
				if memories:
					memories.later(2.0)
		return
	# Under the water: green-blue, close, the light from above.
	var under := player != null and player.underwater and cam == player.camera
	if hud:
		hud.underwater(under)
	_muffle(under)
	if under:
		env.fog_enabled = true
		env.fog_light_color = Color(0.06, 0.22, 0.26)
		env.fog_light_energy = 1.0
		env.fog_density = 0.09
		env.fog_sky_affect = 1.0
		env.ambient_light_color = Color(0.25, 0.5, 0.55)
		env.ambient_light_energy = 0.5
		return
	env.fog_light_energy = 1.0
	var up := cam.global_position.normalized()
	var alt := cam.global_position.length() - b.radius
	var sun_up := up.dot((system.world("lantern") - cam.global_position).normalized())
	var thick := 1.0 - smoothstep(0.0, b.atmo - b.radius, alt)
	var day := smoothstep(-0.15, 0.25, sun_up)
	var tint := b.sky_dusk.lerp(b.sky_day, smoothstep(0.0, 0.4, sun_up))
	env.fog_enabled = thick > 0.01
	env.fog_light_color = Color(tint.r, tint.g, tint.b).lerp(Color(0.04, 0.05, 0.08), 1.0 - day) * 0.9
	env.fog_density = 0.0006 * thick
	env.fog_sky_affect = 0.0
	# Night is dark but never blind: starlight off the dust, enough to find
	# the fire and the path lanterns by.
	env.ambient_light_color = Color(tint.r, tint.g, tint.b).lerp(Color(0.30, 0.36, 0.55), 1.0 - day)
	# Skylight fills what the Lantern does not reach: the shaded side of a
	# cabin shows its timber, not a black cut-out. Day air scatters far
	# more of it than night.
	env.ambient_light_energy = lerpf(0.26, 0.6, day) * lerpf(0.4, 1.0, thick)
	# Standing on an airless world at night, the ground still shows: the
	# stars and the giant's light off it, as a dark-adapted eye sees the
	# Moon's night side. (Near the ground only: space keeps its black.)
	env.ambient_light_energy = maxf(env.ambient_light_energy, 0.22 * (1.0 - smoothstep(300.0, 2500.0, alt)) * (1.0 - day))

var giantshine: DirectionalLight3D
var giant_dir := Vector3.UP

## The giant's light by its phase from here: full when the Lantern is at
## your back and the giant ahead, none when the giant is between.
func _giantshine(cam: Camera3D) -> void:
	if not giantshine:
		return
	var to_sun := (system.world("lantern") - cam.global_position).normalized()
	var lit := clampf((1.0 - to_sun.dot(giant_dir)) * 0.5, 0.0, 1.0)
	giantshine.light_energy = 0.6 * lit * lit
	# (On through the warm-up whatever the hour: a second sunlight is
	# another pass with its own shaders, and switched on first at dawn it
	# compiled seventeen of them in half a second of the waking, 2026-12-19.)
	giantshine.visible = giantshine.light_energy > 0.01 or warming
	if giantshine.visible:
		var up := Vector3.UP if absf(giant_dir.y) < 0.95 else Vector3.RIGHT
		giantshine.global_transform = Transform3D(Basis.looking_at(-giant_dir, up), Vector3.ZERO)

## Sound under water: everything through a low-pass, as through the helmet
## and the water both.
var _muffled := false
func _muffle(on: bool) -> void:
	if on == _muffled:
		return
	_muffled = on
	var bus := AudioServer.get_bus_index("Master")
	var at := -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLowPassFilter:
			at = i
	if at < 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 650.0
		lp.resonance = 0.6
		AudioServer.add_bus_effect(bus, lp)
		at = AudioServer.get_bus_effect_count(bus) - 1
	AudioServer.set_bus_effect_enabled(bus, at, on)

func _start_player() -> void:
	Flow.step("start player")
	hud = ReachHud.new()
	hud.reach = self
	add_child(hud)
	loop = ReachLoop.new()
	loop.reach = self
	add_child(loop)
	home = HomeClock.new()
	home.reach = self
	add_child(home)
	if fold:
		fold.home = home
	player = Explorer.new()
	player.system = system
	add_child(player)
	player.died.connect(loop.die)
	ship = ReachShip.new()
	ship.system = system
	ship.explorer = player
	ship.boarded.connect(_on_boarded)
	ship.left_ship.connect(_on_left_ship)
	add_child(ship)
	ship.destroyed.connect(loop.die)
	system.frame_will_change.connect(func(from, _to): ship.frame_leaving(from))
	system.frame_changed.connect(func(_a, _b): ship.anchor_check())
	scope = Signalscope.new()
	scope.reach = self
	add_child(scope)
	Flow.step("ship")
	if chunk:
		await get_tree().process_frame
	await _signals()
	tells = SongTells.new()
	tells.reach = self
	add_child(tells)
	Flow.step("signals")
	if chunk:
		await get_tree().process_frame
	_music = AudioStreamPlayer.new()
	add_child(_music)
	loop.collapsing.connect(func():
		Flow.music(false)
		_music.stream = load("res://audio/reach/end.wav")
		_music.volume_db = -4.0 + Flow.music_db()
		_music.play())
	quantum = QuantumMoon.new()
	quantum.reach = self
	add_child(quantum)
	memories = Memories.new()
	memories.reach = self
	add_child(memories)
	Flow.music(false)
	var args := OS.get_cmdline_user_args()
	loop.woke.connect(_on_woke)
	if chunk:
		# Every world's solid trunks and rocks, a few hundred a frame, before
		# the morning wakes them.
		await get_tree().process_frame
	reset_loop()
	Flow.step("reset_loop")
	# Compile what a lift-off needs while the morning is still dark: the
	# ship on the tower (her plume, her cockpit), the wide view from it (the
	# valley, the sky, the air of the other worlds) and the dust at the
	# deck. A browser compiles a material the first time it is drawn, and
	# the first draw should not be ignition.
	if not _testing(args):
		# Black from the first frame until the eyes open: what is drawn to
		# warm the shaders (the ship lit on the deck, a grid of every
		# material) is drawn behind it, and nothing can be used yet.
		hud.blackout()
		player.enabled = false
		Flow.step("before prewarm")
		await _prewarm()
		Flow.step("prewarm")
	# The world is made: the browser's loading screen can give way to the
	# morning (the black behind it is the eyelids opening).
	Flow.scene_ready()
	# The morning plays for a player. A check places the camera itself and
	# needs the world answering at once, so it starts already awake.
	if not _testing(args) or "--intro" in args:
		# The film of the Reach, only when asked for (the pause menu's
		# "Opening film", `#reach/intro`). It used to play on the first
		# visit: seventy seconds, opening on near-black, before a new
		# player had touched anything, after half a minute of loading.
		# People left. Now the first thing is the morning, in your hands.
		if "--intro" in args or Flow.beat == "intro":
			if Flow.beat == "intro":
				Flow.beat = ""
			var film := ReachIntro.new()
			film.reach = self
			add_child(film)
			await film.play()
			reset_loop()
		loop.wake("")
	# Other travellers, live (not for checks, which must not touch the net).
	if not _testing(args):
		echoes = Echoes.new()
		echoes.reach = self
		add_child(echoes)
	loop.woke.connect(_season_news, CONNECT_ONE_SHOT)
	# For looking at things from a browser link, once awake: #reach/map,
	# #reach/songline:<id>, or #reach/at:<loop seconds>.
	var bi := args.find("--beat")
	if bi >= 0 and bi + 1 < args.size():
		Flow.beat = args[bi + 1]
	if Flow.beat != "":
		var beat := Flow.beat
		Flow.beat = ""
		await loop.woke
		if beat.begins_with("at:"):
			system.t = float(beat.trim_prefix("at:"))
		elif beat.begins_with("log:"):
			# The first n facts known, and the log open (for looking at it).
			var n := int(beat.trim_prefix("log:"))
			for id in Lore.FACTS.keys().slice(0, n):
				Lore.learn(id)
			_log = ShipLog.open(self)
			_log.closed.connect(func(): _log = null)
		elif beat.begins_with("homecoming"):
			if beat.ends_with(":watch"):
				homecoming.watch = Camera3D.new()
				homecoming.watch.far = 60000.0
				homecoming.watch.fov = 60.0
				add_child(homecoming.watch)
				homecoming.watch.make_current()
			homecoming.play()
		elif beat == "season":
			Hud.pause(true)
			var pause: ReachPause = Hud._reach_pause
			if pause:
				pause._show(pause._season)
		elif beat == "cockpit" or beat.begins_with("cockpit:"):
			# cockpit[:<loop s>[:sun]]: in the seat, at that hour, and
			# looking toward the Lantern.
			Lore.learn("hearth_codes")
			if beat.contains(":"):
				system.t = float(beat.get_slice(":", 1))
			ship.board()
			if beat.ends_with(":sun"):
				await ship.boarded
				await get_tree().create_timer(1.5).timeout
				ship.look_toward(system.world("lantern"))
		elif beat == "rain" or beat == "storm":
			# A front overhead, held, for looking at it.
			Weather.held = 0.65 if beat == "rain" else 1.0
		elif beat == "build":
			# A small outpost by the fire, for looking at the kit.
			outpost.saving = false
			outpost.built.clear()
			outpost.pack = {"ferrite": 60, "lumen": 20, "resin": 20}
			get_tree().create_timer(6.0).timeout.connect(func(): outpost.demo(player))
		elif beat == "mine" or beat == "minein":
			# At the old mine's mouth, or inside facing its recorder.
			for site in (planets["hearthstone"] as Planet).sites:
				if site is Village and (site as Village).mine_piece:
					var mp: Node3D = (site as Village).mine_piece
					var z := 9.0 if beat == "mine" else -8.0
					player.place(Transform3D(mp.global_basis.orthonormalized(), mp.global_transform * Vector3(0, 0.4, z)), -mp.global_basis.z)
		elif beat == "giant":
			# Looking up from the fire at the giant beyond the Reach.
			player._pitch = 0.3
		elif beat == "keeper" or beat == "keeperwreck":
			# The Keeper mended and at your shoulder, or lying where it fell.
			_beat_keeper.call_deferred(beat == "keeper")
		elif beat == "hold":
			# In the Aster's hold, behind the empty cradle.
			_beat_hold.call_deferred()
		elif beat.begins_with("ashat:"):
			# On Ashfall, standing off one of its places, looking at a point:
			# ashat:<place>:<east>:<north>:<look east>:<look north>.
			var q := beat.split(":")
			_beat_ashat.call_deferred(q[1], Vector2(float(q[2]), float(q[3])), Vector2(float(q[4]), float(q[5])))
		elif beat == "vexcamp":
			# On Ashfall at Vex's camp, a few metres out, looking at it.
			_beat_vexcamp.call_deferred()
		elif beat.begins_with("lode:"):
			# Standing at the nearest ore lode of a kind on Hearthstone.
			_beat_lode.call_deferred(beat.get_slice(":", 1))
		elif beat == "ashpit":
			# On Ashfall, a few steps from a pit of sinking ash, looking at it.
			_beat_ashpit.call_deferred()
		elif beat.begins_with("impactview:"):
			# Standing, facing past the launch tower (turned <radians>), a
			# stone landing <metres> off: impactview:<metres>[:<turn>].
			var q2 := beat.split(":")
			get_tree().create_timer(1.0).timeout.connect(func():
				for w in get_tree().get_nodes_in_group("wake"):
					w.skip()
				var st: MeteorStorm = (planets["hearthstone"] as Planet).find_children("*", "MeteorStorm", false, false)[0]
				st._warm()
				var v: Village = (planets["hearthstone"] as Planet).sites[0]
				var c: Vector3 = (planets["hearthstone"] as Node3D).global_position
				var eye := player.camera.global_position
				var up := (eye - c).normalized()
				var to := v.tower.global_position - eye
				to = (to - up * to.dot(up)).normalized().rotated(up, float(q2[2]) if q2.size() > 2 else 0.4)
				player.place(Transform3D(player.global_basis, player.global_position), to)
				var at := st._ground((eye + to * float(q2[1]) - c).normalized())
				get_tree().create_timer(2.0).timeout.connect(func(): st._impact(at, (at - c).normalized(), 2.4)))
		elif beat == "ground":
			# Looking at the ground at your feet, for judging it close up.
			player._pitch = -1.0
		elif beat == "entry":
			# The air burning round her, held on, for looking at it.
			Lore.learn("hearth_codes")
			ship.board()
			ship.entry.hold = 0.8
		elif beat == "launch":
			# Straight to the ride, for looking at it.
			Lore.learn("hearth_codes")
			ship.board()
			await ship.boarded
			await get_tree().create_timer(1.2).timeout
			ship.launch()
		elif beat.begins_with("cruise:"):
			# Off the deck and on the autopilot to a world, for looking at
			# flight (and its frame rate) from a browser.
			Lore.learn("hearth_codes")
			ship.board()
			await ship.boarded
			ship.launch()
			while ship._auto_lift > 0.0:
				await get_tree().physics_frame
			ship.target = beat.trim_prefix("cruise:")
			ship.start_autopilot()
		elif beat == "zerog":
			# Inside the Founders' dome, looking at its recording.
			var zv: Village = (planets["hearthstone"] as Planet).sites[0]
			var zc := zv.zerog
			var at := zc.global_transform * Vector3(0, 0.6, 3.0)
			var upz := (at - system.world("hearthstone")).normalized()
			player.place(Transform3D(Site.upright(upz, zc.global_basis.z), at), -zc.global_basis.z)
		elif beat.begins_with("nadir"):
			# At the Nadir: nadir (the buoy's deck), nadir:tern (the Tern's),
			# nadir:far[:<metres>] (out from it, looking at it).
			var where := beat.trim_prefix("nadir:").replace("/", ":") if beat.begins_with("nadir:") else "buoy"
			await _at_nadir(where)
		elif beat == "cockpitwake":
			# A later morning, as a returning player has it: awake in the seat.
			Lore.learn("hearth_codes")
			loop.loops = maxi(loop.loops, 1)
			loop.wake("")
		elif beat.begins_with("spot:"):
			# spot:<east>:<north>:<look east>:<look north>[:pitch], in the
			# village's own metres: matched before/after views.
			var a := beat.trim_prefix("spot:").split(":")
			var v: Village = (planets["hearthstone"] as Planet).sites[0]
			var xf := v.ground(Vector2(float(a[0]), float(a[1])))
			var to := v.ground(Vector2(float(a[2]), float(a[3]))).origin
			var at := xf.origin + xf.basis.y * 0.1
			player.place(Transform3D(Site.upright(xf.basis.y, to - at), at), to - at)
			player.set_pitch(float(a[4]) if a.size() > 4 else 0.0)
		elif beat.begins_with("face:"):
			# face:<who>[:metres]: kept standing in front of someone, at
			# their eye height, for close looks at people (a test view).
			var a := beat.trim_prefix("face:").split(":")
			_face_view.call_deferred(a[0], float(a[1]) if a.size() > 1 else 1.3)
		elif beat.begins_with("deck"):
			# On the tower's deck by the Kestrel (deck:<loop s> for the hour),
			# looking at her from her left side, ahead of the wing.
			if beat.begins_with("deck:"):
				system.t = float(beat.trim_prefix("deck:"))
			var v: Village = (planets["hearthstone"] as Planet).sites[0]
			var xf := v.ship_rest
			var up := xf.basis.y.normalized()
			var at := xf.origin - up * 1.9 - xf.basis.x.normalized() * 8.0 - xf.basis.z.normalized() * 5.5
			player.place(Transform3D(Site.upright(up, xf.basis.z), at), (xf.origin - at))
			player.set_pitch(0.12)
		elif beat == "dive" or beat == "swim":
			# In the pond beside the pier, floating or a metre and a half under.
			var home: ReachBody = system.bodies["hearthstone"]
			var pond := Worlds.place(home, "pond")
			var v: Village = (planets["hearthstone"] as Planet).sites[0]
			var away := pond.origin - v.pier_xf.origin
			away = (away - pond.basis.y * away.dot(pond.basis.y)).normalized()
			var spot := (pond.origin + pond.basis.y.cross(away).normalized() * 9.0).normalized()
			var level := home.radius + home.sea
			player.place(Transform3D(Site.upright(spot, away), spot * (level - (3.2 if beat == "dive" else 1.0))), -away)
			if beat == "dive":
				# Held under, for looking at it.
				await get_tree().physics_frame
				player.underwater = true
				player.process_mode = Node.PROCESS_MODE_DISABLED
		elif beat == "map":
			_map = ReachMap.open(self)
			_map.closed.connect(func(): _map = null)
		elif beat.begins_with("talk:") and Lore.TALK.has(beat.trim_prefix("talk:")):
			talking = true
			player.enabled = false
			var tk := Talk.open(self, beat.trim_prefix("talk:"), null, hud)
			await tk.finished
			talking = false
			player.enabled = true
		elif beat.begins_with("songline:") and Lore.SONGLINES.has(beat.trim_prefix("songline:")):
			talking = true
			player.enabled = false
			var t := Translator.open(self, beat.trim_prefix("songline:"), hud)
			await t.finished
			talking = false
			player.enabled = true

## Every signal in the Reach (see Signalscope).
func _signals() -> void:
	var B := system.bodies
	var hs: ReachBody = B["hearthstone"]
	var fire := Worlds.place(hs, "village")
	# The music is the village's and Vex's own, heard only near (frequency
	# -1 is on no dial); the beacons are on Distress.
	scope.add_source(hs.node, "mara", "Mara's banjo", -1, load("res://audio/reach/banjo.wav"), fire.origin + fire.basis.y * 1.2, 14.0)
	if chunk:
		await get_tree().process_frame
	var obs := Worlds.place(hs, "observatory")
	scope.add_source(hs.node, "okafor", "Okafor's flute", -1, load("res://audio/reach/flute.wav"), obs.origin + obs.basis.y * 2.0, 14.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(hs.node, "choir_mine", "Recording: the old mine", 1, load("res://audio/reach/choir.wav"), Worlds.place(hs, "cave").origin, 10.0)
	if chunk:
		await get_tree().process_frame
	if chunk:
		await get_tree().process_frame
	var vd: ReachBody = B["verdance"]
	scope.add_source(vd.node, "renn", "A harmonica", -1, load("res://audio/reach/harmonica.wav"), Worlds.place(vd, "renn").origin + Worlds.place(vd, "renn").basis.y, 16.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(vd.node, "renn_beacon", "A suit beacon", 0, ReachSounds.beacon(1.2), Worlds.place(vd, "renn").origin + Worlds.place(vd, "renn").basis.y * 1.5, 14.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(vd.node, "pod", "Escape pod beacon", 0, ReachSounds.beacon(0.9), Worlds.place(vd, "pod").origin, 12.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(vd.node, "choir_pillars", "Recording: the pillar city", 1, load("res://audio/reach/choir.wav"), Worlds.place(vd, "pillars").origin, 14.0)
	if chunk:
		await get_tree().process_frame
	if chunk:
		await get_tree().process_frame
	var ash: ReachBody = B["ashfall"]
	scope.add_source(ash.node, "vex", "Hand drums", -1, load("res://audio/reach/drums.wav"), Worlds.place(ash, "vex").origin, 14.0)
	if chunk:
		await get_tree().process_frame
	var rec: Vector3 = ((planets["ashfall"] as Planet).sites[0] as AshfallSite).recorder_at
	scope.add_source(ash.node, "hale", "The Aster's bridge recorder", 0, ReachSounds.beacon(1.6), rec, 14.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(ash.node, "drones", "Hollow drones", 2, ReachSounds.chatter(), Worlds.place(ash, "vault").origin, 16.0)
	if chunk:
		await get_tree().process_frame
	if chunk:
		await get_tree().process_frame
	var ph: ReachBody = B["phantom"]
	scope.add_source(ph.node, "phantom", "A wavering tone", 3, ReachSounds.quantum(), Vector3.ZERO, 30.0)
	if chunk:
		await get_tree().process_frame
	scope.add_source(ph.node, "choir_shrine", "Recording: the Phantom's shrine", 1, load("res://audio/reach/choir.wav"), Worlds.place(ph, "shrine").origin, 10.0)
	if chunk:
		await get_tree().process_frame
	# Tock's music box, on the buoy over the Nadir: the song's chords, so it
	# joins the rest at the end.
	if nadir and nadir.tock:
		scope.add_source(nadir.tock, "tock", "A music box", -1, load("res://audio/reach/musicbox.wav"), Vector3(0, 1.4, 0), 9.0)
	var wa: ReachBody = B["wanderer"]
	scope.add_source(wa.node, "engine", "The Engine", 1, load("res://audio/reach/choir.wav"), Worlds.place(wa, "engine").origin, 20.0)
	if chunk:
		await get_tree().process_frame

## Stepping out onto a world: what it is and what to do there, in plain
## words, the first time each morning.
const GUIDES := {
	"verdance": ["Verdance, the jungle world", "Someone from the Aster is alive here: a suit beacon, on your signalscope's Distress frequency. Press X, turn until the ping is loudest, and walk that way.\n\nThe old recorders are the Founders' (Hearth's first settlers): look at one and press E to play it. What you learn goes into your ship log (L)."],
	"ashfall": ["Ashfall, the volcanic moon", "The wreck of the Aster, the freighter you were escorting, lies in a crater here. Drones guard it with searchlights: stay out of their light.\n\nHer bridge recorder still talks: press X, it is on Distress. A salvager called Vex camps by the wreck. Whoever sent the drones talks on their channel."],
	"phantom": ["The Phantom, the moon that moves", "It jumps somewhere else whenever nobody is watching it; it holds still while you stand on it, or while your ship has it locked (T).\n\nThe Founders left a shrine on it, with a recording inside."],
	"wanderer": ["The Wanderer, the comet", "The Founders' Engine is sealed inside it. Its door only opens when the comet swings closest to the star, between 20:00 and 21:15 on the clock (H or M shows the time).\n\nIf you are early, press E at the door to wait for it; if you are late, there is always tomorrow."],
}
var _guided := {}

func _on_left_ship() -> void:
	var key := system.ref
	# Rook remembers: once you have carried the core out of the vault, every
	# later morning he greets you on Ashfall. He has done this longer.
	if key == "ashfall" and Lore.known("ash_core") and loop.loops > 1 and not _guided.has("rook"):
		_guided["rook"] = true
		Sfx.play("comm", -4.0, 0.7)
		var lines := ["Rook, on the drones' channel: \"Morning, pilot. You woke with it in your hands. So did I, once, before your captain locked it away.\"",
			"Rook, on the drones' channel: \"You look tired. I was tired too, the first hundred times. Bring it to the comet. I'll be there.\"",
			"Rook, on the drones' channel: \"Every morning you carry it a little further. Every morning I learn your route a little better.\""]
		hud.caption(lines[(loop.loops - 2) % lines.size()], 6.0)
		if Lore.learn("ash_rook_loops"):
			hud.toast("SHIP LOG UPDATED")
	if GUIDES.has(key) and not _guided.has(key):
		_guided[key] = true
		hud.guide(GUIDES[key][0], GUIDES[key][1] + "\n\nTo fly again, walk back under your ship and press E.", 22.0)

func _on_woke(n: int, _first: bool) -> void:
	if outpost:
		outpost.new_loop()
	if keeper:
		keeper.new_loop()
	if n > 1 and Lore.learn("hearth_loop"):
		hud.toast("SHIP LOG UPDATED")
		# The first time round again, said plainly: what happened and what
		# carries over.
		if not ship.piloted:
			hud.plaque("Home, older", "The Kestrel carries twenty-two minutes of air a sortie; when it runs low she brings you back to Hearth on her own and you go again at dawn. Home did not wait: the clock at the top says how many years you have cost it, and how much air it has left. Your ship's log (L) keeps what you learned. The Kestrel waits on her tower.", player.global_position)
	_guided.clear()
	if n == 1 and not Lore.known("hearth_codes"):
		# Two lines, not a page: the marker and the box top left say the rest.
		hud.guide("Three days later. Hearthstone, through the Fold", "The Kestrel came out of the Fold burning and came down here; Hearth pulled you out. Cradle has forty years of air left, and Wren is waiting. Find the Founders' Engine before the air runs out. Every minute you fly costs Home two months; near the Nadir, years. Start with Mara by the fire: look at her and press E.", 13.0)
	if n <= 2:
		hud.hint("E  talk, use, read    X  signalscope    M  map\nL  ship log    H  help    Esc  every key", 20.0)

## Waking in the seat: where you are, what to press, where to go, in one
## card that stays until you are off the ground (or Tab), with the ship's
## keys under it the first few mornings. A caption came and went in five
## seconds and left new pilots sitting on the tower not knowing what next.
var _cockpit_wakes := 0
func cockpit_guide() -> void:
	_cockpit_wakes += 1
	var lead := _lead().trim_prefix("Lead: ")
	# The first time, what the loop is: only what you learned carries over.
	var why := " Everything you learn is kept in your ship's log (L), sortie to sortie." if _cockpit_wakes == 1 else ""
	hud.guide("In the Kestrel, on the tower", "A new sortie. You are in the Kestrel's seat on top of the launch tower, with 22 minutes of air.%s\n\n1.  Hold Space to lift off.\n2.  Find the marker on screen: it points where to go. Look at that world and press T to lock it.\n3.  Press G and the autopilot flies you there. Let go of everything to hold still; Shift sets her down.\n\nWhere to go: %s\n\nLanded, E leaves the seat." % [why, lead], 40.0)
	if _cockpit_wakes <= 3:
		hud.hint("Space  lift off, climb    Shift  sink, land    W S  forward, back    A D  sideways\nMouse  turn    Q E  roll    T  lock a world    G  autopilot    let go  hold still\nR  flight assist    V  outside view    Right mouse  look about", 30.0)

## The ship's keys, the first times you sit in her.
var _ship_hints := 0
func _on_boarded() -> void:
	if _ship_hints < 2:
		_ship_hints += 1
		hud.hint("Space  lift off, climb    Shift  sink, land    W S  forward, back    A D  sideways\nMouse  turn    Q E  roll    T  lock a world    G  autopilot    let go  hold still\nR  flight assist    V  outside view    Right mouse  look about", 24.0)

## What the log points at next, once the pilot is off the ground: the lead
## nearest the end of the story that is still open (its place not yet all
## learned), in a few words.
## [known, not yet known, what to do (plain words, and enough to go on with
## the sound off), world, landmark (or "recorder"), what the marker says].
const LEADS := [
	["wan_song", "song_phantom", "The Engine needs its song, and the Phantom keeps a part of it in its shrine. Lock the Phantom (T) so it holds still, fly there and play the shrine's recording.", "phantom", "shrine", "The Phantom's shrine"],
	["wan_song", "song_hearth", "Hearth's part of the Engine's song is in the Founders' recording in the dome on the crater floor (the signpost by the fire points the way). Walk in and play it.", "hearthstone", "zerog", "The Founders' dome"],
	["wan_song", "song_ashfall", "Ashfall's part of the Engine's song is carved on the core's cradle in the Aster's cargo vault (code 0412). Keep out of the drones' searchlights.", "ashfall", "vault", "The cargo vault"],
	["wan_song", "song_verdance", "Verdance's part of the Engine's song is in the recording on top of the highest pillar in the pillar city. Climb it.", "verdance", "pillars", "The high pillar"],
	["wan_song", "song_nadir", "The Nadir's part of the Engine's song is in Abe Ferreira's log, aboard the Tern, 300 m over the black hole. Every minute there costs six outside.", "nadir", "abe", "Abe's log"],
	["ash_core", "wan_end", "Take the core to the Engine inside the Wanderer, the comet with two tails. Its stone door only opens between 20:00 and 21:15 on the clock (H or the map, M, shows the time). Early? Press E twice at the door to skip ahead to it.", "wanderer", "engine", "The Engine"],
	["ph_shrine", "ash_core", "Open the Aster's cargo vault on Ashfall (the code is 0412) and take the core inside. Follow the marker; keep out of the drones' searchlights.", "ashfall", "vault", "The cargo vault"],
	["ash_hale", "ash_core", "Open the Aster's cargo vault on Ashfall: the code is 0412. Follow the marker; keep out of the drones' searchlights.", "ashfall", "vault", "The cargo vault"],
	["verd_engine", "ash_core", "The Engine needs a core, and the Aster's cargo hummed like the Founders' recordings. Search the wreck on Ashfall, the dark moon with glowing cracks.", "ashfall", "wreck", "The Aster's wreck"],
	["hearth_songline", "wan_door", "Fly to the Wanderer, the comet with two tails, and play the Founders' recording beside its sealed door: walk up to it, look at it and press E. It says what the Engine inside needs. (The door itself only opens much later in the loop; nothing to wait for yet.)", "wanderer", "engine", "The Engine's door"],
	["verd_cargo", "ash_hale", "Find the Aster's bridge recorder on Ashfall, in the crater by the wreck: follow the marker. It is still talking; press E beside it.", "ashfall", "recorder", "The bridge recorder"],
	["hearth_vex", "ash_vex", "Fly to Ashfall, the dark moon with glowing cracks. Vex, a salvager, camps beside the Aster's wreck: follow the marker to her and press E. (With the sound on, the signalscope, X, picks up her drums.)", "ashfall", "vex", "Vex's camp"],
	["hearth_phantom", "ph_moves", "The Phantom, the purple moon nearest the star, jumps away whenever nobody watches it. Photograph it (P), then fly there keeping it in view.", "phantom", "shrine", "The Phantom"],
	["hearth_choir", "hearth_songline", "In the old mine past the lake, play the Founders' recording on the far wall: walk up to it, look at it and press E.", "hearthstone", "cave", "The old mine"],
	["hearth_codes", "hearth_lantern", "Okafor wants a word: set her down by the observatory, the glass dome on the hill, and press E to talk to him. (Isa's rings round the crater are there to fly any time.)", "hearthstone", "observatory", "Okafor"],
]

## The Nadir's own leads: shown first while you are there, else after
## every lead of the main story.
const NADIR_LEADS := [
	["nad_message", "nad_together", "Fly back up to the relay buoy and give Tock Pip's message. Climb gently: the Nadir pulls hard under the Tern.", "nadir", "tock", "Tock"],
	["nad_tern", "nad_gleam", "Abe's log is on the Tern's console, beside Pip, under the glass. Walk in through the doorway and press E on it. Be quick: six minutes pass outside for each one here.", "nadir", "abe", "Abe's log"],
	["nad_tock", "nad_tern", "Fly down to the Tern, the small light 300 m over the Nadir, and set her down on the deck in front of the glass cabin. Each minute there costs six outside. Never go below her.", "nadir", "tern", "The Tern"],
	["nad_well", "nad_tock", "Land on the relay buoy at the Nadir's lip (follow the marker) and talk to whoever keeps its beacon lit.", "nadir", "buoy", "The relay buoy"],
	["hearth_nadir", "nad_well", "Fly out to the ring of bent starlight at the Reach's edge, where the thread of gold from the Lantern ends: the Nadir. Follow the marker, look at it and press T to lock it, then G: the autopilot stops over the relay buoy.", "nadir", "buoy", "The relay buoy"],
]

func _lead_row() -> Array:
	if system and system.ref == "nadir":
		for l in NADIR_LEADS:
			if Lore.known(l[0]) and not Lore.known(l[1]):
				return l
	# The core in hand: the Engine, whatever else is known.
	if carrying_core and not Lore.known("wan_end") and (not Lore.known("wan_song") or WandererSite.song_missing().is_empty()):
		return ["", "", "The core came back through the morning with you: it is the Engine's, and outside time. Carry it to the Engine inside the Wanderer, the comet with two tails, while its door is open, 20:00 to 21:15 on the clock (H or M shows the time). Early? Press E twice at the door to skip ahead to it.", "wanderer", "engine", "The Engine"]
	for l in LEADS:
		if Lore.known(l[0]) and not Lore.known(l[1]):
			return l
	for l in NADIR_LEADS:
		if Lore.known(l[0]) and not Lore.known(l[1]):
			return l
	return []

## Into the Nadir's sphere: what it is, the first time, and that the clock
## outside now runs fast.
var _nadir_told := false
func _arrive_nadir() -> void:
	var first := Lore.learn("nad_well")
	if first:
		hud.toast("SHIP LOG UPDATED")
	if _nadir_told:
		return
	_nadir_told = true
	hud.guide("The Nadir", "A black hole: the Lantern's light runs into it along the gold thread, and bends round it.\n\nNear it, time runs slow. At the relay buoy a minute here is a minute and a half outside; at the Tern, 300 m over it, six. Watch the clock at the top.\n\nBelow the Tern it pulls harder than the Kestrel can push. Nothing comes back from there.", 22.0)

func _lead() -> String:
	var l := _lead_row()
	if not l.is_empty():
		return "Lead: " + String(l[2])
	return "Lead: Open the map (M), pick a world, look at it and press T to lock it, then G to fly there."

var _npcs := {}
func _face_view(who: String, d: float) -> void:
	var v: Village = (planets["hearthstone"] as Planet).sites[0]
	for i in 7200:
		var n := _npc(v, who)
		if n == null or player == null:
			return
		var up := n.global_transform.basis.y
		var fwd := -n.global_transform.basis.z
		var head := n.global_position + up * 1.55
		var eye := head + fwd * d
		player.place(Transform3D(Site.upright(up, head - eye), eye - up * 1.6), head - eye)
		player.set_pitch(-0.05)
		await get_tree().process_frame

func _npc(v: Node, key: String) -> Node3D:
	if not _npcs.has(key) or not is_instance_valid(_npcs[key]):
		_npcs[key] = v.find_child("Npc_" + key, true, false)
	return _npcs[key]

## Where the marker points now: {at: world position, label}, or {} for
## nothing. The first morning, the people and places in turn; after that,
## the spot the lead is about (the world itself while it is far off).
func goal_target() -> Dictionary:
	if not player or not ship or loop == null or loop.ending:
		return {}
	var home: ReachBody = system.bodies["hearthstone"]
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var on_home := func(local: Vector3) -> Vector3: return system.world("hearthstone") + local
	if not _launched and not (Lore.known("hearth_loop") and Lore.known("hearth_codes")):
		if not Lore.known("hearth_codes"):
			var mara := _npc(village, "mara")
			if mara:
				return {"at": mara.global_position + mara.global_basis.y * 2.1, "label": "Mara"}
		if ship.piloted:
			return {}
		if village.lift and village.lift.at_top():
			return {"at": ship.global_position - ship.global_basis.y * 0.6, "label": "Your ship (hatch underneath)"}
		if village.lift:
			return {"at": village.lift.global_transform * (TowerLift.SHAFT + Vector3(0, 2.0, -1.6)), "label": "The lift up the tower"}
		return {}
	var l := _lead_row()
	if l.is_empty():
		return {}
	var key: String = l[3]
	var b: ReachBody = system.bodies[key]
	var local := Vector3.ZERO
	if key == "nadir":
		if not nadir:
			return {}
		var cam0 := get_viewport().get_camera_3d()
		if cam0 and cam0.global_position.distance_to(system.world(key)) > 2400.0:
			return {"at": system.world(key), "label": b.title}
		return {"at": nadir.spot(l[4]), "label": l[5]}
	if l[4] == "recorder":
		local = ((planets["ashfall"] as Planet).sites[0] as AshfallSite).recorder_at
	else:
		var xf := Worlds.place(b, l[4])
		local = xf.origin + xf.basis.y * 2.0
	var at := system.world(key) + local
	var cam := get_viewport().get_camera_3d()
	# Far off, the world itself, named; near, the spot on it.
	if cam and cam.global_position.distance_to(system.world(key)) - b.radius > 1500.0:
		return {"at": system.world(key), "label": b.title}
	return {"at": at, "label": l[5]}

func _unhandled_input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo() or talking or _log or not player or finished:
		return
	if e.is_action_pressed("log"):
		_log = ShipLog.open(self)
		_log.closed.connect(func(): _log = null)
	elif e.is_action_pressed("map"):
		if _map:
			_map.close()
		else:
			_map = ReachMap.open(self)
			_map.closed.connect(func(): _map = null)
	elif e is InputEventKey and (e as InputEventKey).keycode == KEY_P:
		_photo()
	elif e is InputEventKey and (e as InputEventKey).keycode == KEY_H:
		# The next step on the visor again, and the help page.
		if hud:
			hud.show_goal(20.0)
		Hud.pause(true)
	elif e is InputEventKey and (e as InputEventKey).keycode == KEY_K:
		if echoes:
			echoes.wave()
	else:
		return
	get_viewport().set_input_as_handled()

## The village's instruments (the campfire's banjo, the signal sources
## near you) held while you fly: the flight has its own music, and the two
## at once were a muddle at every lift-off.
func village_music(on: bool) -> void:
	if campfire and campfire._song:
		campfire._song.stream_paused = not on
	if scope:
		for s in scope.sources:
			if s._here:
				s._here.stream_paused = not on

## The opening film again, from the pause menu. It takes over the clock
## and the star, so a fresh morning follows it.
func replay_film() -> void:
	if not loop or loop.ending or talking:
		return
	# The ship held where she is (a new morning puts her back on the
	# tower), the flight's music off.
	if ship:
		ship.freeze = true
	Flow.music(false)
	var film := ReachIntro.new()
	film.reach = self
	add_child(film)
	await film.play()
	reset_loop()
	loop.wake("")

## The pause menu's film, mid-flight: it plays to its end and a fresh
## morning follows, the Kestrel back on the tower.
func _film_replay_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	ship.launch()
	await get_tree().create_timer(6.0).timeout
	var t0 := Time.get_ticks_msec()
	var woke := [false]
	loop.woke.connect(func(_l, _f): woke[0] = true, CONNECT_ONE_SHOT)
	await replay_film()
	while not woke[0] and Time.get_ticks_msec() - t0 < 120000:
		await get_tree().process_frame
	var v: Village = (planets["hearthstone"] as Planet).sites[0]
	Report.line("FILMREPLAY played %.0f s, woke %s, ship home %s, clock %.0f, star %.2f" % [(Time.get_ticks_msec() - t0) / 1000.0, woke[0], ship.global_position.distance_to(v.ship_rest.origin) < 3.0, system.t, lantern.collapse])
	await _hush()
	get_tree().quit()

## H, a later morning: the help page leads with what to do now and the
## seat's steps, not the first morning's walk; the Engine's door says when.
func _help_test() -> void:
	await get_tree().create_timer(3.0).timeout
	for f in ["hearth_codes", "hearth_loop", "hearth_songline"]:
		Lore.learn(f)
	Hud.pause(true)
	await get_tree().process_frame
	var pz: ReachPause = Hud._reach_pause
	var w: WandererSite = (planets["wanderer"] as Planet).sites[0]
	var words := []
	for t in [600.0, 1230.0, 1300.0]:
		system.t = t
		words.append(w._door_words().substr(0, 40))
	Hud.pause(false)
	# Arrive at 3:00, as a player does. Without the core, E only explains
	# (no skipping the loop away); carrying it, E twice waits for the door.
	system.t = 180.0
	await _go("wanderer")
	await get_tree().create_timer(2.0).timeout
	_stand_before(w._door_use)
	await get_tree().physics_frame
	carrying_core = false
	w._use_door(player)
	w._use_door(player)
	var bare_skip := w._waiting
	if bare_skip:
		w._stop_wait(false)
	carrying_core = true
	var t0 := Time.get_ticks_msec()
	# The first E only explains; the second skips ahead.
	w._use_door(player)
	var asked_first := not w._waiting
	w._use_door(player)
	var waited := w._waiting and asked_first
	while w._waiting and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().physics_frame
	await get_tree().create_timer(4.0).timeout
	var stayed := player.global_position.distance_to(w.engine.global_position)
	Report.line("DOORWAIT without core %s, waited %s took %.0f s, t %.0f, open %.2f, warp %.0f, %.1f m from the Engine, alive %s" % ["skipped" if bare_skip else "explained", waited, (Time.get_ticks_msec() - t0) / 1000.0, system.t, w._open, system.warp, stayed, not loop.ending])
	Hud.pause(true)
	await get_tree().process_frame
	Report.line("HELPTEST head %s | steps %d | now %s | clock %s | door %s" % [pz._help_steps_head.text, pz._help_steps.get_child_count(), pz._help_goal.text.substr(0, 50), pz._help_clock.text, " / ".join(words)])
	Hud.pause(false)
	await _hush()
	get_tree().quit()

## Every sound stopped and let go, before a check quits: sounds still
## playing at exit are reported as leaks.
func _hush() -> void:
	for p in get_tree().root.find_children("*", "", true, false):
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D or p is AudioStreamPlayer2D:
			p.stop()
			p.stream = null
	# The mixer lets go of a stopped playback on its own thread.
	await get_tree().create_timer(1.0).timeout

## The season: starlight to tier five gives its rewards, the week's three
## challenges complete, a paint goes on the Kestrel, and the Homecoming runs
## to its end and leaves the ark parked and the clock running.
func _season_test() -> void:
	await get_tree().create_timer(3.0).timeout
	# From nothing (the check's own save keeps what earlier runs won).
	Flow.set_progress(Season._key("xp"), 0)
	Flow.set_progress(Season._week_key(), {})
	for kind in ["livery", "flame", "title"]:
		Flow.set_progress("season_owned_" + kind, [])
	Season.add(Season.TIER_XP * 4)
	var tier := Season.tier()
	var owned := "%s/%s/%s" % [",".join(Season.owned("livery")), ",".join(Season.owned("flame")), ",".join(Season.owned("title"))]
	var week := Season.this_week().slice(0, 3)
	var done := 0
	for id: String in week:
		var ch: Array = Season.CHALLENGES[id]
		for i in int(ch[1]):
			Season.note(ch[0])
		if Season.progress_of(id) >= int(ch[1]):
			done += 1
	Season.wear("livery", "pine")
	var painted := false
	for mi: MeshInstance3D in ship.model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(i) as ShaderMaterial
			var c = m.get_shader_parameter("tint") if m else null
			if c is Color and (c as Color).is_equal_approx(Season.LIVERIES["pine"][1]):
				painted = true
	homecoming.play()
	await get_tree().create_timer(1.0).timeout
	var paused := not system.running
	homecoming._run(Homecoming.RUN)
	var parked: bool = homecoming._ark.position.distance_to(homecoming.PARK) < 1.0
	# Every sound stopped and let go before quitting: the chimes and the
	# event's music still playing at exit are reported as leaks.
	await get_tree().create_timer(6.5).timeout
	for p in get_tree().root.find_children("*", "", true, false):
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D or p is AudioStreamPlayer2D:
			p.stop()
			p.stream = null
	# The mixer lets go of a stopped playback on its own thread.
	await get_tree().create_timer(1.0).timeout
	print("SEASONTEST tier %d owned %s week %d/%d painted %s paused %s parked %s running %s transmissions %d" % [tier, owned, done, week.size(), painted, paused, parked, system.running, Season.transmissions().size()])
	get_tree().quit()

## Once a session, after the first waking: a transmission come in.
func _season_news(_loop: int, _first: bool) -> void:
	var trs := Season.transmissions()
	if trs.is_empty() or Season.heard(trs.size()) or not hud:
		return
	await get_tree().create_timer(14.0).timeout
	# Not over the start of the morning: once off the ground and settled.
	var waited := 0.0
	while hud and not _launched and waited < 240.0:
		await get_tree().create_timer(2.0).timeout
		waited += 2.0
	await get_tree().create_timer(20.0).timeout
	if hud:
		hud.caption("A transmission from the Fold has come in (%d. %s). Read it on the Record page: Esc." % [trs[-1][0], trs[-1][1]], 8.0)
		Sfx.play("comm", -6.0)

## A photograph (P): the view as it is, kept in the corner of the visor
## and in the memories at the loop's end. (The Phantom is held by the
## Kestrel's target lock now, QuantumMoon.)
func _photo() -> void:
	if loop.ending:
		return
	var holds := quantum.observed() and get_viewport().get_camera_3d().global_position.distance_to(quantum.body.node.global_position) < 9000.0
	Sfx.play("shutter", -4.0)
	Season.note("photo")
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(int(img.get_width() * 180.0 / img.get_height()), 180, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	hud.show_photo(tex, holds)
	if memories:
		memories.add(tex)

## The core taken from the vault: carried, glowing at the edge of the view,
## for the rest of this loop.
func take_core() -> void:
	carrying_core = true
	if not _core_vis:
		_core_vis = load("res://art/site-core.glb").instantiate()
		Surfaces.apply(_core_vis)
		_core_vis.scale = Vector3.ONE * 0.6
		var l := OmniLight3D.new()
		l.light_color = Color(0.6, 0.85, 1.0)
		l.light_energy = 0.6
		l.omni_range = 2.5
		_core_vis.add_child(l)
		for mi: MeshInstance3D in _core_vis.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_vis.visible = true

func _carry() -> void:
	if not carrying_core or not _core_vis:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and _core_vis.get_parent() != cam:
		if _core_vis.get_parent():
			_core_vis.get_parent().remove_child(_core_vis)
		cam.add_child(_core_vis)
		_core_vis.position = Vector3(0.3, -0.24, -0.62)
	_core_vis.rotation.y += get_process_delta_time() * 0.8

## The Engine has the core: the end (ReachEnding).
## The end: `choice` is "engine" (the core in the socket: the loop stops and
## Hearth goes through the Fold) or "rook" (the core to Rook's drone).
var ending_choice := "engine"
func finish(site: WandererSite, choice := "engine") -> void:
	if finished:
		return
	finished = true
	if home:
		home.finished()
	loop.ending = true
	carrying_core = false
	player.enabled = false
	Flow.set_progress("reach_finished", true)
	ending_choice = choice
	if choice == "rook" and _core_vis:
		# Up into the dark, in a drone's claws.
		var at0 := _core_vis.global_transform
		_core_vis.get_parent().remove_child(_core_vis)
		site.add_child(_core_vis)
		_core_vis.global_transform = at0
		var up := (site.global_position - system.world("wanderer")).normalized()
		var tr := create_tween()
		tr.tween_property(_core_vis, "global_position", at0.origin + up * 40.0, 3.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		Sfx.play("missile", -6.0, 0.6)
	# The core leaves your hands for the socket.
	elif _core_vis:
		var at := _core_vis.global_transform
		_core_vis.get_parent().remove_child(_core_vis)
		site.add_child(_core_vis)
		_core_vis.global_transform = at
		var t := create_tween()
		t.tween_property(_core_vis, "transform", Transform3D(site.socket_at.basis, site.socket_at.origin), 2.0).set_trans(Tween.TRANS_SINE)
	Sfx.play("warp", -4.0, 0.6)
	if Lore.learn("wan_end"):
		hud.toast("SHIP LOG UPDATED")
	await get_tree().create_timer(1.5).timeout
	if _music:
		_music.stop()
	add_child(ReachEnding.new())

## Everything back to the morning: the clock, the frame, the Kestrel on her
## pad, the player by the fire.
func reset_loop() -> void:
	var t0 := Time.get_ticks_usec()
	_reset_loop()
	# How long the morning took to put back (it happens behind a black
	# screen; over a frame or two it would be heard in the music).
	reset_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if "--steps" in OS.get_cmdline_user_args():
		print("LOOP reset %.1f ms" % reset_ms)

var reset_ms := 0.0

## Turn the sky (sky.gdshader's `pano`) so the Milky Way's bright core stands
## toward `core` (a world direction) and its galaxy toward `up_hint` from it.
func aim_sky(core: Vector3, up_hint: Vector3) -> void:
	# Where they are in the panorama's own frame (art/godot/sky_reach.py).
	var p := _sky_frame(Vector3(0.873, -0.48, -0.044), Vector3(0.825, 0.55, 0.126))
	var w := _sky_frame(core, up_hint)
	(env.sky.sky_material as ShaderMaterial).set_shader_parameter("pano", p * w.transposed())

static func _sky_frame(a: Vector3, b: Vector3) -> Basis:
	var x := a.normalized()
	var y := (b - x * x.dot(b)).normalized()
	return Basis(x, y, x.cross(y))

func _reset_loop() -> void:
	var was := system.ref
	_arrived = {"hearthstone": true}
	for r in get_tree().get_nodes_in_group("fire_rest"):
		(r as FireRest).leave(false)
	system.warp = 1.0
	if lantern:
		lantern.reset()
	system.reset("hearthstone")
	Talk.this_loop.clear()
	if scope:
		scope.active = false
		scope.resync.call_deferred()
	Flow.music(false)
	village_music(true)
	if _music:
		_music.stream = load("res://audio/reach/wake.wav")
		_music.volume_db = -6.0 + Flow.music_db()
		_music.play()
	# The places put back, the Phantom loose. The core is the Engine's
	# heart and sits outside the morning: once you have carried it out of
	# the vault it comes back through the loop with you (so does Rook's
	# memory; he touched it too), and the vault is empty from then on.
	carrying_core = false
	if _core_vis:
		_core_vis.visible = false
	for key in planets:
		for site: Site in (planets[key] as Planet).sites:
			site.reset_loop()
	if nadir:
		nadir.reset_loop()
	_nadir_told = false
	if Lore.known("ash_core") and not finished:
		take_core()
		var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
		ash.core_gone()
	if quantum:
		quantum.reset()
	if hud:
		hud.show_photo(null)
	for key in planets:
		(planets[key] as Planet).set_ref(key == "hearthstone")
	var home: ReachBody = system.bodies["hearthstone"]
	# The Kestrel on the launch tower's deck, the lift at its foot.
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	ship.reset_to(village.ship_rest)
	village.lift.reset()
	_launched = false
	var fire := Worlds.place(home, "village")
	var at := fire.origin + fire.basis.x * 2.4 + fire.basis.y * 0.3
	player.place(Transform3D(fire.basis, at), -fire.basis.x)
	# The giant beyond the Reach (sky.gdshader): over the house, the way
	# you face on waking, high enough to clear the crater's wall.
	var sky_mat := env.sky.sky_material as ShaderMaterial
	var hb := home.node.global_basis
	var g_dir := (hb * (-fire.basis.x * 0.88 + fire.basis.y * 0.44 + fire.basis.z * 0.16)).normalized()
	sky_mat.set_shader_parameter("giant_dir", g_dir)
	giant_dir = g_dir
	# Its rings opened toward the village, tipped a little to the side.
	sky_mat.set_shader_parameter("giant_axis", (hb * fire.basis.y * 1.0 - g_dir * 0.62 + hb * fire.basis.z * 0.28).normalized())
	# The band's bright core low to the left of it; the galaxy above.
	aim_sky(hb * (-fire.basis.x * 0.72 + fire.basis.y * 0.18 + fire.basis.z * 0.66), hb * fire.basis.y)
	system.focus = player
	player.camera.make_current()
	if was != "hearthstone":
		for key in system.order:
			(system.bodies[key] as ReachBody).node.reset_physics_interpolation()

func _physics_process(_dt: float) -> void:
	if not loop or loop.ending or not system.focus:
		return
	# Too close to the Lantern: nothing survives that.
	if system.focus.global_position.distance_to(system.world("lantern")) < ReachSystem.STAR_RADIUS * 1.04:
		loop.die("lantern")
	# Past the Nadir's edge: nor that.
	if system.ref == "nadir":
		var dn := system.focus.global_position.distance_to(system.world("nadir"))
		if dn < ReachSystem.NADIR_RS * 1.25:
			loop.die("nadir")
		elif dn < 170.0 and hud:
			hud.caption("Too deep. The Nadir is pulling harder than the Kestrel can push.", 0.5)
	if hud:
		hud.dilation(system.dilation, system.t, home)

# --- For checks --------------------------------------------------------------

## Board, lift off, fly out of Hearthstone's sphere into the Lantern's
## frame, and check the ship's place in the Reach is continuous across the
## switch (the frame moves, the ship must not).
func _fly_test() -> void:
	await get_tree().create_timer(2.0).timeout
	var rested := ship.landed
	Lore.learn("hearth_codes")
	ship.board()
	await get_tree().create_timer(2.0).timeout
	# (A dictionary: lambdas capture locals by value.)
	var st := {"before": Vector3.ZERO, "vbefore": Vector3.ZERO, "jump": -1.0, "vjump": -1.0, "switched": false}
	system.frame_will_change.connect(func(from, _to):
		st.before = ship.global_position + system.helio(from)
		st.vbefore = ship.linear_velocity + system.helio_vel(from))
	system.frame_changed.connect(func(_a, to):
		st.switched = true
		st.jump = (ship.global_position + system.helio(to)).distance_to(st.before)
		st.vjump = (ship.linear_velocity + system.helio_vel(to)).distance_to(st.vbefore))
	Input.action_press("jump")
	var t := 0.0
	var space_down := true
	while t < 50.0 and not st.switched:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		# Up off the pad, then turn the nose up and burn.
		if t > 4.0 and space_down:
			space_down = false
		var up := ship.global_position.normalized()
		var fwd := -ship.global_basis.z
		var err := fwd.cross(up)
		ship.angular_velocity = err * 2.0 if t > 3.0 else Vector3.ZERO
		ship.apply_central_force((up * 12.0 if t < 3.0 else fwd * ReachShip.MAIN) * ship.mass)
	Input.action_release("jump")
	Report.line("REACHFLY rested on the pad %s, left Hearthstone %s after %.0f s, frame now %s, jump at switch %.4f m %.4f m/s, hull %d" % [rested, st.switched, t, system.ref, st.jump, st.vjump, int(ship.integrity)])
	Report.finish(get_tree())

## The whole chain, by teleport: the mine's songline, Hale's recorder, the
## vault (its code), the core, the Engine at 20:00, the end.
func _story_test() -> void:
	Lore.forget_all()
	# (The world was made with the facts before: the vault put back.)
	reset_loop()
	await get_tree().create_timer(1.5).timeout
	var log := func(what: String): Report.line("STORY " + what)
	# Every songline written is somewhere in the Reach.
	var placed := {}
	for sl: Songline in find_children("*", "Songline", true, false):
		placed[sl.id] = true
	var missing := Lore.SONGLINES.keys().filter(func(k): return not placed.has(k))
	log.call("songlines placed %d of %d %s" % [placed.size(), Lore.SONGLINES.size(), missing])
	# The mine's songline, read through.
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var mine: Songline = village.find_children("Songline_mine", "Songline", true, false)[0]
	_stand_before(mine.usable)
	await _use(mine.usable)
	log.call("songline mine read %s, learned %s" % [Lore.all_read("mine"), Lore.known("hearth_songline")])
	# To Ashfall: Hale's recorder.
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var rec: Usable = null
	for u: Usable in ash.find_children("*", "Usable", true, false):
		if u.prompt == "Play Hale's recorder":
			rec = u
	_stand_before(rec)
	await _use(rec)
	log.call("recorder learned %s" % Lore.known("ash_hale"))
	# The vault: the code, the door, the core.
	_stand_before(ash._keypad)
	await _use(ash._keypad)
	await get_tree().create_timer(2.6).timeout
	log.call("vault open %s" % (ash._door.position.x > 1.5))
	_stand_before(ash._core_use)
	await _use(ash._core_use)
	log.call("core carried %s, learned %s, cradle carving %s" % [carrying_core, Lore.known("ash_core"), Lore.known("song_ashfall")])
	# The Engine at 20:00, the door down, the socket.
	system.t = WandererSite.OPEN_FROM + 2.0
	await _go("wanderer")
	var wan: WandererSite = (planets["wanderer"] as Planet).sites[0]
	await get_tree().create_timer(3.5).timeout
	log.call("engine door open %s (t %.0f, open %.2f, door y %.2f, mode %d, ref %s)" % [wan._door.position.y < -3.5, system.t, wan._open, wan._door.position.y, wan.process_mode, system.ref])
	# The core alone: the Engine only hums, and asks for its song.
	_stand_before(wan._socket)
	await _use(wan._socket)
	await get_tree().create_timer(0.5).timeout
	log.call("song gate held %s, missing %s" % [not finished and Lore.known("wan_song"), WandererSite.song_missing()])
	var lit := tells.refresh()
	# (The other four parts are each their own trip; learned here.)
	for f in ["song_phantom", "song_hearth", "song_verdance", "song_nadir"]:
		Lore.learn(f)
	var kinds := ["step_grass", "step_grit", "step_wood", "step_metal"].filter(func(k): return Sfx._streams.has(k))
	log.call("boots on %d kinds, here %s" % [kinds.size(), player.footing()])
	var had := outpost.built.size()
	var pack_was: Dictionary = outpost.pack.duplicate()
	var ore_before: int = outpost.pack.ferrite + outpost.pack.lumen + outpost.pack.resin
	var cuts := 0
	for i in 12:
		for n in Outpost.YIELD + 1:
			if outpost.cut_once(i):
				cuts += 1
	outpost.pack.ferrite += 20
	var stood := outpost.place(1, player.global_transform)
	var poor := outpost.place(2, player.global_transform) if outpost.pack.resin < 4 else false
	var last: Dictionary = outpost.built[-1]
	outpost.dismantle(last)
	log.call("outpost lodes %d, cut %d, pack up %d, beacon %s, unpaid %s, taken down %s" % [Outpost.lodes(system.ruling()).size(), cuts, outpost.pack.ferrite + outpost.pack.lumen + outpost.pack.resin - ore_before, stood, poor, outpost.built.size() == had])
	outpost.pack = pack_was
	outpost._save()
	weather.strike()
	log.call("weather hearth %.2f %.2f %.2f, verdance %.2f, cloud first %s, strikes %d" % [Weather.rain_at("hearthstone", 60.0), Weather.rain_at("hearthstone", 480.0), Weather.rain_at("hearthstone", 1100.0), Weather.rain_at("verdance", 700.0), Weather.cloud_at("hearthstone", 370.0) > Weather.rain_at("hearthstone", 370.0), weather.strikes])
	log.call("air on the hull %.2f %.2f" % [EntryGlow.rushing(1.0, 100.0), EntryGlow.rushing(0.0, 100.0)])
	log.call("song lights %d then %d, entry glow %.1f %.1f %.1f, tuned %.3f %.3f" % [lit, tells.refresh(), EntryGlow.strength(1.0, 300.0), EntryGlow.strength(0.0, 300.0), EntryGlow.strength(1.0, 40.0), Sfx.tuned(1.08), Sfx.tuned(0.7)])
	# Out of order: the song breaks and the clock leaps on.
	system.t = 1000.0
	var t0 := system.t
	Talk.auto_pick = ["Glass", "Iron"]
	await _use(wan._socket)
	await get_tree().create_timer(0.5).timeout
	log.call("wrong song broke %s, clock leapt %.0f s" % [not finished and Lore.known("wan_broken"), system.t - t0])
	system.t = WandererSite.OPEN_FROM + 8.0
	Talk.auto_pick = ["Glass", "Ember", "Iron", "Rain", "Deep", "Give the Engine"]
	WandererSite.sung.clear()
	await _use(wan._socket)
	log.call("sung %s" % [WandererSite.sung])
	log.call("finished %s" % finished)
	if finished:
		await get_tree().create_timer(2.0).timeout
		var end: ReachEnding = find_children("*", "ReachEnding", false, false)[0]
		while not end._done:
			await get_tree().process_frame
	Report.finish(get_tree())

## The Wanderer at its door's hour, near the Lantern (when it moves
## fastest): from 500 m over it, Shift brings her down onto it; out, and the
## explorer stands on it. Reports the most she was pushed away on the way.
func _wander_test(at: float) -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	system.t = at
	ship.board()
	await ship.boarded
	var wb: ReachBody = system.bodies["wanderer"]
	system.switch("lantern")
	await get_tree().physics_frame
	var c := system.world("wanderer")
	var d := Vector3(0.2, 0.95, 0.25).normalized()
	ship.freeze = true
	ship.global_transform = Transform3D(Site.upright(d, d.cross(Vector3.UP)), c + d * (wb.radius + 500.0))
	ship.reset_physics_interpolation()
	ship.freeze = false
	ship.linear_velocity = system.world_vel("wanderer")
	ship._last_v = ship.linear_velocity
	ship.landed = false
	ship._lit = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	# At rest against the comet in whatever frame now rules (the switch into
	# it may have come between the placing and the first tick).
	ship.linear_velocity = system.world_vel("wanderer")
	ship._last_v = ship.linear_velocity
	await get_tree().physics_frame
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	k.pressed = true
	Input.parse_input_event(k)
	var t := 0.0
	var pushed := 0.0
	var frames := {}
	while t < 150.0 and not ship.landed and not ship._dead:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		frames[system.ref] = true
		var rel := ship.linear_velocity - system.world_vel("wanderer")
		var up := (ship.global_position - system.world("wanderer")).normalized()
		pushed = maxf(pushed, rel.dot(up))
	var k2 := k.duplicate() as InputEventKey
	k2.pressed = false
	Input.parse_input_event(k2)
	var landed := ship.landed
	var hull := int(ship.integrity)
	ship.leave()
	await ship.left_ship
	await get_tree().create_timer(6.0).timeout
	var r := player.global_position.distance_to(system.world("wanderer"))
	var ground := Worlds.height("wanderer", (player.global_position - system.world("wanderer")).normalized(), wb.radius) + wb.radius
	Report.line("WANDERTEST landed %s after %.0f s, pushed away at most %.1f m/s, frames %s, hull %d, standing %.1f m over the ground, frame %s, alive %s" % [landed, t, pushed, ",".join(frames.keys()), hull, r - ground, system.ref, not player._dead])
	Report.finish(get_tree())

## Standing all over a world: dropped from 2 m at points spread round the
## whole of it (and thickest round its landmarks, where its sites are),
## then a few steps on: nowhere may the explorer end up under the surface.
## Reports how many points, how many fell through, and where.
func _ground_test(key: String) -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	var b: ReachBody = system.bodies[key]
	system.switch(key)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dirs: Array[Vector3] = []
	var n := 40
	for i in n:
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var r := sqrt(1.0 - y * y)
		var a := i * 2.39996
		dirs.append(Vector3(cos(a) * r, y, sin(a) * r))
	for mark in Worlds.landmarks(key):
		var m := Worlds.place(b, mark)
		var md := m.origin.normalized()
		dirs.append(md)
		for k in 6:
			for dist: float in [8.0, 22.0]:
				var side := (m.basis.x * cos(k * TAU / 6.0) + m.basis.z * sin(k * TAU / 6.0))
				dirs.append((m.origin + side * dist).normalized())
	var bad := []
	var worst := INF
	var c := system.world(key)
	for d in dirs:
		var ground := b.radius + Worlds.height(key, d, b.radius)
		var fwd := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		# On whatever is there (a roof, the top of a crater rock), not inside it.
		var top := c + d * (ground + 2.0)
		var qd := PhysicsRayQueryParameters3D.create(c + d * (ground + 90.0), c + d * (ground - 3.0), 1, [player.get_rid(), ship.get_rid()])
		var hit_top := get_world_3d().direct_space_state.intersect_ray(qd)
		if not hit_top.is_empty():
			top = hit_top.position + d * 2.0
		player.place(Transform3D(Site.upright(d, fwd), top), fwd)
		await get_tree().physics_frame
		var lowest := INF
		var t := 0.0
		Input.action_press("forward")
		while t < 1.8:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			var off := player.global_position - system.world(key)
			var here := off.length() - (b.radius + Worlds.height(key, off.normalized(), b.radius))
			lowest = minf(lowest, here)
		Input.action_release("forward")
		worst = minf(worst, lowest)
		# Under the world's own surface is fine on a real floor (a tunnel,
		# the crater floor in front of its rock): a fall is under it with
		# nothing underfoot.
		var upn := (player.global_position - system.world(key)).normalized()
		var q := PhysicsRayQueryParameters3D.create(player.global_position + upn * 0.5, player.global_position - upn * 3.0, 1, [player.get_rid()])
		var floor_under := not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		# (In water, swimming, is not a fall either.)
		var offe := player.global_position - system.world(key)
		var end_depth := (b.radius + Worlds.height(key, offe.normalized(), b.radius)) - offe.length()
		if end_depth > 1.5 and not floor_under and player.wet <= 0.2:
			bad.append("%s(%.1f)" % [str(d.snapped(Vector3.ONE * 0.01)), lowest])
	# And through it anyway (as if a hole were there): caught how fast?
	var d0 := Worlds.place(b, Worlds.landmarks(key).keys()[0]).origin.normalized()
	var g0 := b.radius + Worlds.height(key, d0, b.radius)
	var f0 := d0.cross(Vector3.UP if absf(d0.y) < 0.95 else Vector3.RIGHT).normalized()
	player.place(Transform3D(Site.upright(d0, f0), system.world(key) + d0 * (g0 - 3.0)), f0)
	player.velocity = -d0 * 6.0
	var caught := -1.0
	var tc := 0.0
	while tc < 5.0:
		await get_tree().physics_frame
		tc += get_physics_process_delta_time()
		var o := player.global_position - system.world(key)
		if o.length() > b.radius + Worlds.height(key, o.normalized(), b.radius) - 0.5:
			caught = tc
			break
	Report.line("GROUNDTEST %s points %d fell %d worst %.1f m, through it caught after %.2f s %s" % [key, dirs.size(), bad.size(), worst, caught, " ".join(bad.slice(0, 6))])
	Report.finish(get_tree())

## What Hearthstone asks the GPU to draw while you stand in the village:
## visible meshes grouped by the piece they belong to, with their surface
## counts (each surface a draw, twice over with shadows).
func _draw_count() -> void:
	await get_tree().create_timer(3.0).timeout
	var pl: Planet = planets["hearthstone"]
	var groups := {}
	var tris := {}
	var total := 0
	for gi: GeometryInstance3D in pl.find_children("*", "GeometryInstance3D", true, false):
		if not gi.is_visible_in_tree():
			continue
		var n := 1
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			n = (gi as MeshInstance3D).mesh.get_surface_count()
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
			n = (gi as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
		if gi.visibility_range_end > 0.0 and gi.global_position.distance_to(player.global_position) > gi.visibility_range_end:
			continue
		var owner_node: Node = gi
		while owner_node.get_parent() and not owner_node.get_parent() is Site and not owner_node.get_parent() is Planet:
			owner_node = owner_node.get_parent()
		var key := String(owner_node.scene_file_path).get_file() if owner_node.scene_file_path != "" else owner_node.get_class() + ":" + String(gi.get_class())
		if gi is MultiMeshInstance3D:
			key = "mm:%s" % [gi.get_meta("kind", String(gi.get_parent().name) + "/" + String(gi.material_override.resource_name if gi.material_override else (gi.material_override.get_class() if gi.material_override else "")))]
			if not gi.material_override and (gi as MultiMeshInstance3D).multimesh.mesh:
				var mm0 := (gi as MultiMeshInstance3D).multimesh
				key += "%s x%d (%d tris)" % [mm0.mesh.resource_name, mm0.instance_count, mm0.mesh.get_faces().size() / 3]
			if gi.material_override is ShaderMaterial and (gi.material_override as ShaderMaterial).shader:
				key += ":" + (gi.material_override as ShaderMaterial).shader.resource_path.get_file()
		elif key == "Node3D:MeshInstance3D":
			key = "code:%s/%s" % [owner_node.get_class(), String(owner_node.get_parent().name) if owner_node.get_parent() else ""]
			if owner_node.get_child_count() > 0 and owner_node.get_script():
				key += ":" + String(owner_node.get_script().resource_path.get_file())
		groups[key] = int(groups.get(key, 0)) + n
		total += n
		var m: Mesh = (gi as MeshInstance3D).mesh if gi is MeshInstance3D else ((gi as MultiMeshInstance3D).multimesh.mesh if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh else null)
		if m:
			var f := m.get_faces().size() / 3
			if gi is MultiMeshInstance3D:
				var mm := (gi as MultiMeshInstance3D).multimesh
				f *= mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			tris[key] = int(tris.get(key, 0)) + f
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a] > groups[b])
	for k in keys.slice(0, 25):
		print("DRAWS %4d %s" % [groups[k], k])
	var tk := tris.keys()
	tk.sort_custom(func(a, b): return tris[a] > tris[b])
	for k in tk.slice(0, 15):
		print("TRIS %7d %s" % [tris[k], k])
	Report.line("DRAWCOUNT total surfaces %d in %d groups" % [total, keys.size()])
	Report.finish(get_tree())

## Taken from the vault, the core survives a death: you wake holding it, the
## vault's cradle is empty, and the lead goes to the Engine.
func _core_loop_test() -> void:
	Lore.learn("hearth_codes")
	# (An earlier check's ending may be in the test save.)
	Lore._facts().erase("wan_end")
	await get_tree().create_timer(2.0).timeout
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	ash._take_core()
	await get_tree().create_timer(3.0).timeout
	var had := carrying_core
	player.die("impact")
	await loop.woke
	await get_tree().create_timer(1.0).timeout
	Report.line("CORELOOP had %s, after death carrying %s, cradle empty %s, lead to engine %s" % [had, carrying_core, not ash._core.visible, _lead().contains("Engine")])
	Report.finish(get_tree())

## Home's clock: two minutes of flying cost Home months and bring Wren's
## first message; a death costs the salvage, and the next morning opens on
## the sortie's report.
func _home_test() -> void:
	Lore.learn("hearth_codes")
	home.years = 0.0
	home._next_msg = 0
	await get_tree().create_timer(2.0).timeout
	var y0 := home.years
	var got := [0]
	home.transmission.connect(func(_w, _t): got[0] += 1)
	# (A story message for what the test save already knows may have just
	# gone out; the relay is free again.)
	home._held.clear()
	home._deliver_in = 0.0
	for i in 12:
		system.t += 10.0
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var flown := home.years - y0
	var y1 := home.years
	player.die("impact")
	await loop.woke
	await get_tree().create_timer(1.0).timeout
	var cost := home.years - y1
	var title: String = hud._plaque_title.text
	Report.line("HOMETEST flown %.3f y, messages %d, death cost %.2f y, report %s, top %s" % [flown, got[0], cost, title.begins_with("Sortie"), hud._slow.text.begins_with("HOME")])
	Report.finish(get_tree())

## A morning after the first, with the launch codes known: you wake in the
## Kestrel's seat on the tower, and Space lifts her off.
func _cockpit_wake_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(2.0).timeout
	loop.wake("")
	await loop.woke
	await get_tree().create_timer(1.0).timeout
	var seated := ship.piloted and not player.visible and get_viewport().get_camera_3d() == ship.cam
	var k := InputEventKey.new()
	k.keycode = KEY_SPACE
	k.physical_keycode = KEY_SPACE
	k.pressed = true
	Input.parse_input_event(k)
	var h0 := ship.altitude
	await get_tree().create_timer(3.0).timeout
	var k2 := k.duplicate() as InputEventKey
	k2.pressed = false
	Input.parse_input_event(k2)
	Report.line("COCKPITWAKE loop %d seated %s, rose %.1f m, hull %d" % [loop.loops, seated, ship.altitude - h0, int(ship.integrity)])
	if "--walkout" in OS.get_cmdline_user_args():
		# Back down, out of the seat, a few steps on the deck, the lift down.
		ship.reset_to((planets["hearthstone"] as Planet).sites[0].ship_rest)
		await get_tree().create_timer(0.5).timeout
		loop.wake("")
		await loop.woke
		await get_tree().create_timer(1.0).timeout
		ship.leave()
		await ship.left_ship
		await get_tree().create_timer(1.0).timeout
		var p0 := player.global_position
		Input.action_press("forward")
		await get_tree().create_timer(1.5).timeout
		Input.action_release("forward")
		var walked := player.global_position.distance_to(p0)
		var vl: Village = (planets["hearthstone"] as Planet).sites[0]
		var top := vl.lift.at_top()
		vl.lift._ride(player)
		await get_tree().create_timer(TowerLift.SECONDS + 2.5).timeout
		var hb: ReachBody = system.bodies["hearthstone"]
		var off := player.global_position - system.world("hearthstone")
		var over := off.length() - hb.radius - Worlds.height("hearthstone", off.normalized(), hb.radius)
		Report.line("WALKOUTTEST walked %.1f m on the deck, lift waiting at the top %s, down to %.1f m over the ground, enabled %s" % [walked, top, over, player.enabled])
	Report.finish(get_tree())

## The first morning as a new player has it: the lids open on the Lantern
## over the rim and the Kestrel on her tower, the fire behind you; the
## morning hands over to a standing pilot by the fire; and it began at
## first light, not at midnight.
func _wake_test() -> void:
	await get_tree().create_timer(1.0).timeout
	loop.loops = 0
	loop.wake("")
	await get_tree().create_timer(1.2).timeout
	var w := get_tree().get_first_node_in_group("wake") as Wake
	if not w or not w.cam:
		Report.line("WAKETEST no morning")
		Report.finish(get_tree())
		return
	var cam := w.cam
	var eye := cam.global_position
	var fwd := -cam.global_basis.z
	var up := eye.normalized()
	var off := func(p: Vector3) -> int:
		return int(round(rad_to_deg(acos(clampf((p - eye).normalized().dot(fwd), -1.0, 1.0)))))
	var star: Vector3 = system.world("lantern")
	var ship_at: Vector3 = ship.global_position
	var fire_at: Vector3 = campfire.global_position
	var star_up := rad_to_deg(asin(clampf(up.dot((star - eye).normalized()), -1.0, 1.0)))
	# Whether the crater's own wall stands between the eye and the star (a
	# star eight degrees up can still be behind a forty-six metre rim).
	var blocked := false
	var home: ReachBody = system.bodies["hearthstone"]
	var to_star := (star - eye).normalized()
	for i in 240:
		var p := eye + to_star * (float(i) * 2.0)
		var d := p.normalized()
		if p.length() < home.radius + Worlds.height("hearthstone", d, home.radius):
			blocked = true
			break
	var began := system.t
	var star_off: int = off.call(star)
	var ship_off: int = off.call(ship_at)
	var fire_off: int = off.call(fire_at)
	# (The first morning is 14.5 s since 2026-12-19: it holds on the first
	# stone's cloud before you sit up.)
	await get_tree().create_timer(14.2).timeout
	var handed := player.enabled and not is_instance_valid(w)
	var stood := player.global_position.distance_to(campfire.global_position)
	Report.line("WAKETEST star %d ship %d fire %d at %.0f s, star above %.1f blocked %s, handed %s, stood %.1f m from the fire" % [star_off, ship_off, fire_off, began, star_up, blocked, handed, stood])
	Report.finish(get_tree())

## The Rim Run, flown ring by ring (the ship carried through each, a few
## metres a tick): the clock starts at the first, every ring counts in
## order, back through the first finishes, the best is kept.
func _race_test() -> void:
	# What a run changes (best, medal, runs) is put back after: a check must
	# not leave a gold-tuned ship for the next one, or a best in a save.
	var keep := {}
	for k in ["rimrun_best", "rimrun_medal", "rimrun_runs"]:
		keep[k] = Flow.progress(k, 0)
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	ship.launch()
	while ship._auto_lift > 0.0:
		await get_tree().physics_frame
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var rr: RimRun = village.get_node("RimRun")
	var pts := rr.ring_points()
	var order: Array = range(pts.size())
	order.append(0)
	var started := false
	for idx in order:
		var g: Node3D = rr._gates[idx]
		var dirz := g.global_basis.z.normalized()
		for k in 9:
			ship.freeze = true
			ship.global_position = g.global_position + dirz * (12.0 - k * 3.0)
			ship.freeze = false
			ship.linear_velocity = -dirz * 40.0 + system.world_vel(system.ref)
			await get_tree().physics_frame
		ship.linear_velocity = system.world_vel(system.ref)
		await get_tree().create_timer(0.3).timeout
		started = started or rr._running
	await get_tree().create_timer(0.5).timeout
	# Every ring open: nothing solid within its opening.
	var blocked := []
	var sq := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = RimRun.RADIUS - 2.0
	sq.shape = sph
	sq.collision_mask = 1
	sq.exclude = [ship.get_rid()]
	for i in rr._gates.size():
		sq.transform = Transform3D(Basis(), rr._gates[i].global_position)
		var hits := get_world_3d().direct_space_state.intersect_shape(sq, 4)
		if not hits.is_empty():
			blocked.append("%d(%s)" % [i, (hits[0].collider as Node).get_parent().name if hits[0].collider is Node else "?"])
	var length := 0.0
	for i in pts.size():
		length += pts[i].distance_to(pts[(i + 1) % pts.size()])
	print("RACE blocked: %s, course %.0f m" % [blocked, length])
	var medal := int(Flow.progress("rimrun_medal", 0))
	var tuned := ReachShip.tune()
	Report.line("RACETEST started %s, rings %d, splits %d, finished %s, best %.1f s, learned %s, medal %d, thrust x%.1f" % [started, pts.size(), rr._splits.size(), not rr._running and rr._splits.size() == pts.size(), float(Flow.progress("rimrun_best", 0.0)), Lore.known("hearth_rimrun"), medal, tuned])
	for k in keep:
		Flow.set_progress(k, keep[k])
	Report.finish(get_tree())

## Standing in the village in the morning's falling stones: they come down
## (some close), the craters glow, a starstone can be taken.
## Ashfall's dawn jets through a whole loop, every 10 s: how many vents
## blow at once (the dawn line should always have some), whether any blows
## with the Lantern not just risen over it, and whether the wreck's two
## fire at its sunrise (12:23).
func _jet_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var pl: Planet = planets["ashfall"]
	var jets: DawnJets = pl.get_node_or_null("DawnJets")
	if jets == null:
		Report.line("JETTEST no jets")
		Report.finish(get_tree())
		return
	system.running = false
	var least := 999
	var most := 0
	var stray := 0
	var wreck_at := -1.0
	var empty := 0
	var rise := -1.0
	var prev_ew := 1.0
	var t := 0.0
	while t < ReachSystem.LOOP:
		system.t = t
		system.place()
		var sun: Vector3 = (pl.global_basis.inverse() * (system.world("lantern") - pl.global_position)).normalized()
		var wk := Worlds.place(system.bodies["ashfall"], "wreck").origin.normalized()
		var ew := rad_to_deg(asin(clampf(wk.dot(sun), -1.0, 1.0)))
		if prev_ew < 0.0 and ew >= 0.0 and rise < 0.0:
			rise = t
		prev_ew = ew
		var n := 0
		for v: Array in jets._vents:
			var e := rad_to_deg(asin(clampf((v[1] as Vector3).dot(sun), -1.0, 1.0)))
			var s := DawnJets.strength(e, v[2], v[3])
			if s > 0.04:
				n += 1
				if e < 0.0 or e > float(v[2]) + float(v[3]) + 1.0:
					stray += 1
		least = mini(least, n)
		most = maxi(most, n)
		if n == 0:
			empty += 1
		# The wreck's are the last two made: the first time they blow after
		# the sun is up over the hull. (The wreck sits where the dawn line
		# crosses at a slant, so a vent a few tens of metres off its far side
		# dawned 700 s away from it, 2026-12-19.)
		var last: Array = jets._vents[jets._vents.size() - 1]
		var e2 := rad_to_deg(asin(clampf((last[1] as Vector3).dot(sun), -1.0, 1.0)))
		if rise >= 0.0 and wreck_at < 0.0 and DawnJets.strength(e2, last[2], last[3]) > 0.3:
			wreck_at = t
		t += 10.0
	# The Wanderer's: asleep out past the inner worlds, awake at periapsis.
	var cj: DawnJets = (planets["wanderer"] as Planet).get_node_or_null("DawnJets")
	var quiet := -1.0
	var awake := -1.0
	if cj:
		system.t = 600.0
		system.place()
		quiet = cj.warmth()
		system.t = 1230.0
		system.place()
		awake = cj.warmth()
	Report.line("JETTEST vents %d, at once %d to %d, stray %d, wreck's fire at %d s, sunrise there at %d s, empty %d of %d, comet %.2f at 10:00 and %.2f at 20:30" % [jets._vents.size(), least, most, stray, int(wreck_at), int(rise), empty, int(ReachSystem.LOOP / 10.0), quiet, awake])
	Report.finish(get_tree())

## The Lantern's light at the village through a loop: its colour with the
## sun 1 to 4 degrees up (orange), 8 to 12 (golden) and over 35 (white),
## and from 2 km up, out of the air (white).
## Debug (--bowtest): through one loop, every shower's bow on Verdance and
## how high the Lantern stands at each of its places while it is up (the
## bow shows with the sun from 0 to 42 degrees).
func _bow_test() -> void:
	await get_tree().create_timer(1.0).timeout
	system.running = false
	var pl: Planet = planets["verdance"]
	var b: ReachBody = system.bodies["verdance"]
	var out := "BOWTEST"
	var seen := 0
	for f: Array in Weather.FRONTS["verdance"]:
		var lo := {}
		var hi := {}
		var secs := 0.0
		var t := float(f[1]) - 120.0
		while t < float(f[1]) + 120.0:
			if Weather.bow_at("verdance", t) >= 0.5:
				secs += 2.0
				system.t = t
				system.place()
				var dir := (pl.global_position - system.world("lantern")).normalized()
				for k in ["renn", "pillars", "pod"]:
					var at := pl.global_transform * Worlds.place(b, k).origin
					var e := rad_to_deg(asin(clampf((at - pl.global_position).normalized().dot(-dir), -1.0, 1.0)))
					lo[k] = minf(lo.get(k, 90.0), e)
					hi[k] = maxf(hi.get(k, -90.0), e)
			t += 2.0
		out += " | ends %d: %d s" % [int(f[1]), int(secs)]
		var any := false
		for k in ["renn", "pillars", "pod"]:
			if lo.has(k):
				out += " %s %d..%d" % [k, int(lo[k]), int(hi[k])]
				any = any or (lo[k] > 2.0 and hi[k] < 38.0)
		if any and secs >= 30.0:
			seen += 1
	out += " | seen %d, mid-shower %.2f" % [seen, Weather.bow_at("verdance", 680.0)]
	Report.line(out)
	Report.finish(get_tree())

func _sun_test() -> void:
	await get_tree().create_timer(1.0).timeout
	system.running = false
	var pl: Planet = planets["hearthstone"]
	var b: ReachBody = system.bodies["hearthstone"]
	var v := Worlds.place(b, "village").origin
	var probe := Camera3D.new()
	add_child(probe)
	var found := {}
	var t := 0.0
	while t < ReachSystem.LOOP and found.size() < 3:
		system.t = t
		system.place()
		var at := pl.global_transform * (v + v.normalized() * 2.0)
		probe.global_position = at
		var dir := (pl.global_position - system.world("lantern")).normalized()
		var e := rad_to_deg(asin(clampf((at - pl.global_position).normalized().dot(-dir), -1.0, 1.0)))
		var band := "low" if e >= 1.0 and e <= 4.0 else ("golden" if e >= 8.0 and e <= 12.0 else ("high" if e > 35.0 else ""))
		if band != "" and not found.has(band):
			found[band] = _sunlight(probe, dir)
		t += 2.0
	probe.global_position = pl.global_transform * (v + v.normalized() * 2000.0)
	found["space"] = _sunlight(probe, (pl.global_position - system.world("lantern")).normalized())
	probe.queue_free()
	var out := "SUNTEST"
	for k in ["low", "golden", "high", "space"]:
		var c: Color = found.get(k, Color(0, 0, 0, 0))
		out += " %s %.2f %.2f %.2f x%.2f" % [k, c.r, c.g, c.b, c.a]
	Report.line(out)
	Report.finish(get_tree())

func _meteor_test() -> void:
	await get_tree().create_timer(1.0).timeout
	system.t = MeteorStorm.FROM + 2.0
	var storm: MeteorStorm = (planets["hearthstone"] as Planet).find_children("*", "MeteorStorm", false, false)[0]
	var impacts := 0
	var seen := 0
	var t := 0.0
	while t < 30.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if storm._craters.size() > seen:
			impacts += storm._craters.size() - seen
		seen = storm._craters.size()
	var stones: int = int(Flow.progress("starstones", 0))
	var took := false
	if storm._craters.size() > 0:
		var c: Array = storm._craters[0]
		if c[2] != null:
			storm._take(c[0], c[2])
			took = true
	await get_tree().physics_frame
	Flow.set_progress("starstones", stones)
	Report.line("METEORTEST impacts %d, craters %d, starstone taken %s, learned %s, explorer alive %s, health %.0f" % [impacts, storm._craters.size(), took, Lore.known("hearth_meteor"), not player._dead, player.health])
	Report.finish(get_tree())

## Into a body's frame, standing at its first landmark.
## Stand at the Nadir: on the buoy's deck, on the Tern's, or (far) out at
## its sphere's edge looking in, for looking at it and for its check.
func _at_nadir(where: String) -> void:
	if ship.piloted:
		await ship.leave()
		await get_tree().create_timer(1.5).timeout
		hud.end_guide("In the Kestrel, on the tower")
	if where != "sky":
		system.switch("nadir")
	system.place()
	await get_tree().physics_frame
	var hole := system.world("nadir")
	if where.begins_with("far"):
		var dist := float(where.trim_prefix("far:")) if where.begins_with("far:") else 1000.0
		var at := hole + nadir.global_basis * Vector3(0.0, 0.26, 1.0).normalized() * dist
		var up := nadir.global_basis.y
		player.place(Transform3D(Site.upright((at - hole).normalized(), up), at), up)
		await get_tree().physics_frame
		player.process_mode = Node.PROCESS_MODE_DISABLED
		# A camera of its own, held on the hole (the explorer's would turn
		# feet-down to it).
		var cam := Camera3D.new()
		cam.far = 60000.0
		cam.fov = 60.0
		add_child(cam)
		cam.global_transform = Transform3D(Basis.looking_at(hole - at, up), at)
		cam.make_current()
		return
	if where == "sky":
		# From high over Hearthstone: the gold thread out of the Lantern,
		# across the Reach, down into the Nadir.
		system.switch("hearthstone")
		system.place()
		var hs := system.world("hearthstone")
		var lan := system.world("lantern")
		var nd := system.world("nadir")
		var side := (nd - lan).cross(Vector3.UP).normalized()
		var at := (lan + nd) * 0.5 + side * 9000.0 + Vector3.UP * 3500.0
		var cam := Camera3D.new()
		cam.far = 60000.0
		cam.fov = 70.0
		add_child(cam)
		system.focus = cam
		cam.global_transform = Transform3D(Basis.looking_at((lan + nd) * 0.5 - at, Vector3.UP), at)
		cam.make_current()
		return
	if where == "ternview":
		# Off the Tern's beam, the hole and its disk under her.
		var tn: Node3D = nadir.tern
		var tup := tn.global_basis.y
		var at := tn.global_position + tup * 30.0 + tn.global_basis.x * 95.0 + tn.global_basis.z * 30.0
		player.place(Transform3D(Site.upright(tup, tn.global_basis.z), tn.global_transform * Vector3(0, 0.2, 3.0)), tn.global_basis.z)
		await get_tree().physics_frame
		var cam := Camera3D.new()
		cam.far = 60000.0
		cam.fov = 62.0
		add_child(cam)
		cam.global_transform = Transform3D(Basis.looking_at(tn.global_position - tup * 55.0 - at, tup), at)
		cam.make_current()
		return
	var deck: Node3D = nadir.tern if where == "tern" else nadir.buoy
	var up := deck.global_basis.y
	var spot := deck.global_transform * (Vector3(2.0, 0.15, -3.0) if where == "tern" else Vector3(-6.0, 0.15, 3.0))
	# Off the bow on the Tern (the hole's disk spread out below); toward
	# the hole's side on the buoy.
	var look := deck.global_basis.z if where == "tern" else nadir.tock.global_position - spot
	look = (look - up * look.dot(up)).normalized()
	player.place(Transform3D(Site.upright(up, look), spot), look)
	player.set_pitch(-0.45 if where == "tern" else -0.05)

## The Nadir by teleport: the buoy and Tock, the Tern and Pip and Abe's log,
## Tock's fall, the clock at six to one, and the edge.
func _nadir_test() -> void:
	await get_tree().create_timer(3.0).timeout
	var out := []
	system.t = 60.0
	await _at_nadir("buoy")
	await get_tree().create_timer(3.0).timeout
	var bd := player.global_position.distance_to(nadir.buoy.global_position)
	out.append("buoy stand %s (%.1f m, floor %s) slow %.2f" % [bd < 11.0 and player.is_on_floor(), bd, player.is_on_floor(), system.dilation])
	await nadir._talk("tock", null, player)
	out.append("tock %s" % Lore.known("nad_tock"))
	await _at_nadir("tern")
	await get_tree().create_timer(2.0).timeout
	var t0 := system.t
	var w0 := Time.get_ticks_msec()
	await get_tree().create_timer(2.0).timeout
	var rate := (system.t - t0) / ((Time.get_ticks_msec() - w0) / 1000.0)
	var td := player.global_position.distance_to(nadir.tern.global_position)
	out.append("tern stand %s (%.1f m) slow %.1f clock x%.1f" % [td < 6.0 and player.is_on_floor(), td, system.dilation, rate])
	await nadir._talk("pip", nadir.pip, player)
	await nadir._talk("abe_log", null, player)
	out.append("pip %s gleam %s message %s" % [Lore.known("nad_tern"), Lore.known("nad_gleam"), Lore.known("nad_message")])
	await _at_nadir("buoy")
	await get_tree().create_timer(1.0).timeout
	await nadir._talk("tock", null, player)
	await get_tree().create_timer(6.0).timeout
	out.append("together %s falling %s" % [Lore.known("nad_together"), nadir._falling > 0.0 or nadir._falling == -2.0])
	# Over the edge.
	var hole := system.world("nadir")
	player.place(Transform3D(Basis(), hole + Vector3(0, 60.0, 0)), Vector3.FORWARD)
	var w1 := Time.get_ticks_msec()
	while not loop.ending and Time.get_ticks_msec() - w1 < 15000:
		await get_tree().physics_frame
	out.append("edge %s" % loop.ending)
	Report.line("NADIRTEST " + " | ".join(out))
	await _hush()
	get_tree().quit()

## Set the Kestrel down on the buoy's deck and on the Tern's, by the
## assist: forty metres over each, held, then Shift until she sits.
func _nadir_land_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	await get_tree().create_timer(0.5).timeout
	var out := []
	for where in ["buoy", "tern"]:
		system.switch("nadir")
		system.place()
		var deck: Node3D = nadir.buoy if where == "buoy" else nadir.tern
		var up := deck.global_basis.y
		var spot := deck.global_transform * (Vector3(0, 0, 0) if where == "buoy" else Vector3(0, 0, 5.5))
		ship.freeze = true
		ship.global_transform = Transform3D(Site.upright(up, deck.global_basis.z), spot + up * 40.0)
		ship.reset_physics_interpolation()
		ship.freeze = false
		ship.linear_velocity = Vector3.ZERO
		ship.landed = false
		# Torn off the tower by the teleport: that knock is not the landing's.
		await get_tree().create_timer(0.5).timeout
		ship.integrity = 100.0
		await get_tree().create_timer(3.5).timeout
		var held := absf(ship.linear_velocity.dot(up))
		var hull0 := int(ship.integrity)
		var k := InputEventKey.new()
		k.keycode = KEY_SHIFT
		k.physical_keycode = KEY_SHIFT
		k.pressed = true
		Input.parse_input_event(k)
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 40000 and not ship.landed and not loop.ending:
			await get_tree().physics_frame
		k = k.duplicate()
		k.pressed = false
		Input.parse_input_event(k)
		await get_tree().create_timer(2.0).timeout
		var off := (ship.global_position - spot).dot(up)
		out.append("%s held %.1f m/s landed %s %.1f m over the deck hull %d to %d" % [where, held, ship.landed, off, hull0, int(ship.integrity)])
	Report.line("NADIRLAND " + " | ".join(out))
	await _hush()
	get_tree().quit()

func _go(key: String) -> void:
	system.switch(key)
	var b: ReachBody = system.bodies[key]
	var mark := Worlds.place(b, Worlds.landmarks(key).keys()[0])
	player.place(Transform3D(mark.basis, mark.origin + mark.basis.y * 30.0 + mark.basis.z * 18.0))
	await get_tree().physics_frame

func _beat_keeper(mended: bool) -> void:
	await get_tree().create_timer(2.0).timeout
	if mended:
		keeper.awake = true
		keeper._pose()
		await get_tree().create_timer(3.0).timeout
		# Stand back and look at it.
		var k := keeper.global_position
		var up := system.up_at(k)
		var from := k + player.global_basis.z * 5.5 - player.global_basis.x * 1.0
		player.place(Transform3D(Site.upright(up, k - from), from), k - from)
		keeper.waiting = true
		player._pitch = 0.12
	else:
		var k := keeper.global_position
		var up := system.up_at(k)
		var v: Village = (planets["hearthstone"] as Planet).sites[0]
		var back := (v.mine_piece.global_basis.z).normalized()
		var from := k + back * 6.0 + up * 0.6
		player.place(Transform3D(Site.upright(up, k - from), from), k - from)
		player._pitch = -0.15

func _beat_lode(kind: String) -> void:
	var b: ReachBody = system.bodies["hearthstone"]
	var home := Worlds.place(b, "village").origin
	var best: Dictionary = {}
	for l: Dictionary in Outpost.lodes(b):
		if l.kind == kind and (best.is_empty() or (l.d as Vector3).distance_to(home.normalized()) < (best.d as Vector3).distance_to(home.normalized())):
			best = l
	if best.is_empty():
		return
	var up: Vector3 = best.d
	var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	var at := up.rotated(side, 2.6 / b.radius)
	var h := Worlds.height("hearthstone", at, b.radius)
	var foot: Vector3 = (planets["hearthstone"] as Node3D).to_global(at * (b.radius + h + 0.3))
	var lode: Vector3 = (planets["hearthstone"] as Node3D).to_global(up * (b.radius + float(best.h)))
	var g_up := (foot - (planets["hearthstone"] as Node3D).global_position).normalized()
	player.place(Transform3D(Site.upright(g_up, lode - foot), foot), lode - foot)
	player._pitch = -0.3

func _beat_hold() -> void:
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var at := ash.global_transform * ash.hold_at.origin
	var look := ash.global_transform * ash.hold_look
	var up := (at - (planets["ashfall"] as Node3D).global_position).normalized()
	player.place(Transform3D(Site.upright(up, look - at), at), look - at)
	player._pitch = -0.25
	player.flashlight.visible = true

func _beat_ashat(place: String, at2: Vector2, look2: Vector2) -> void:
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var mark := Worlds.place(system.bodies["ashfall"], place)
	var at := ash.ground(at2, mark)
	var to := ash.ground(look2, mark).origin + at.basis.y * 2.0
	player.place(Transform3D(Site.upright(at.basis.y, to - at.origin), at.origin + at.basis.y * 0.2), to - at.origin)
	player._pitch = 0.0
	player.flashlight.visible = true

func _beat_vexcamp() -> void:
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var mark := Worlds.place(system.bodies["ashfall"], "vex")
	var at := ash.ground(Vector2(4.5, -5.5), mark)
	var to := ash.ground(Vector2(-0.5, 0.5), mark).origin
	player.place(Transform3D(Site.upright(at.basis.y, to - at.origin), at.origin + at.basis.y * 0.2), to - at.origin)
	player._pitch = -0.18
	player.flashlight.visible = true

func _beat_ashpit() -> void:
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var pit: AshSink = ash.sinks[0]
	var up := system.up_at(pit.global_position)
	var out := pit.global_basis.z
	player.place(Transform3D(Site.upright(up, out), pit.global_position + out * (pit.radius + 4.0) + up * 0.6), -out)
	player._pitch = -0.35
	player.flashlight.visible = true

## The Keeper: found by the mine, mended with ore, follows, warns of the
## ash, hauls you out of it, and strikes a hunting drone dark.
func _keeper_test() -> void:
	await get_tree().create_timer(3.0).timeout
	Lore.forget_all()
	keeper.new_loop()
	await get_tree().create_timer(0.5).timeout
	var v: Village = (planets["hearthstone"] as Planet).sites[0]
	var by_mine := keeper.global_position.distance_to(v.mine_piece.global_position)
	var asleep := not keeper.awake and keeper.visible
	keeper._used(player)
	var poor := not keeper.awake and Lore.known("keep_found")
	outpost.saving = false
	outpost.pack = {"ferrite": 6, "lumen": 3, "resin": 0}
	keeper._used(player)
	var paid: bool = keeper.awake and outpost.pack.ferrite == 0 and outpost.pack.lumen == 0
	var up := system.up_at(player.global_position)
	player.place(Transform3D(player.global_basis, player.global_position + player.global_basis.z * 30.0 + up * 0.5))
	await get_tree().create_timer(5.0).timeout
	var followed := keeper.global_position.distance_to(player.global_position)
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var pit: AshSink = ash.sinks[0]
	up = system.up_at(pit.global_position)
	var out := pit.global_basis.z
	player.place(Transform3D(Site.upright(up, out), pit.global_position + out * (pit.radius + 3.0) + up * 0.5), -out)
	await get_tree().create_timer(2.5).timeout
	var came := keeper.visible and keeper.global_position.distance_to(player.global_position) < 8.0
	var warned := keeper.warned
	player.place(Transform3D(Site.upright(up, out), pit.global_position + up * 0.5))
	await get_tree().create_timer(6.0).timeout
	var hauled := keeper.hauled
	var alive := not player._dead
	player.place(Transform3D(Site.upright(up, out), pit.global_position + out * (pit.radius + 8.0) + up * 0.5))
	var d: HollowDrone = ash.drones[0]
	d.join_hunt()
	await get_tree().create_timer(4.0).timeout
	Report.line("KEEPERTEST by the mine %.0f m, asleep %s, unpaid %s, mended %s, followed to %.1f m, came to Ashfall %s, warned %d, hauled %d alive %s, struck %d dark %s, facts %s" % [by_mine, asleep, poor, paid, followed, came, warned, hauled, alive, keeper.struck, d.stunned > 0.0, Lore.known("keep_mended")])
	await _hush()
	get_tree().quit()

## Ashfall's dangers: the ash pulls a still walker under and lets go of
## one who gets out; a drone that is called comes after you.
## On foot from the ground outside the Aster's bridge, in at its hatch:
## the deck sits clear of the ash inside (the set was lifted, 2026-12-19),
## so the sill is a step up, which the walker must still climb.
func _hatch_test() -> void:
	HollowDrone.calm = true
	await get_tree().create_timer(3.0).timeout
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var bx: Transform3D = ash.global_transform * ash.bridge_xf
	var up := bx.basis.y.normalized()
	var inward := -bx.basis.x.normalized()
	var start := bx * Vector3(7.6, 0.0, -3.7)
	var pl: Planet = planets["ashfall"]
	var lp := (pl.global_transform.affine_inverse() * start).normalized()
	var abody: ReachBody = system.bodies["ashfall"]
	var ground: Vector3 = pl.global_transform * (lp * (abody.radius + Worlds.height("ashfall", lp, abody.radius)))
	player.place(Transform3D(Site.upright(up, -inward), ground + up * 0.6), inward)
	await get_tree().create_timer(1.5).timeout
	var sill: float = (bx * Vector3(5.2, 0.0, -3.7) - ground).dot(up)
	Input.action_press("forward")
	await get_tree().create_timer(4.0).timeout
	Input.action_release("forward")
	await get_tree().create_timer(0.5).timeout
	var local := bx.affine_inverse() * player.global_position
	var inside := local.x < 4.6 and local.x > -5.0 and local.z < 0.0 and local.z > -9.0
	Report.line("HATCHTEST sill %.2f m over the ground, walker at x %.2f, %.2f m over the deck, inside %s" % [sill, local.x, local.y, inside])
	await _hush()
	get_tree().quit()

func _ash_test() -> void:
	await get_tree().create_timer(3.0).timeout
	await _go("ashfall")
	var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
	var pit: AshSink = ash.sinks[0]
	var up := system.up_at(pit.global_position)
	player.place(Transform3D(Site.upright(up, pit.global_basis.z), pit.global_position + up * 0.5))
	await get_tree().create_timer(3.0).timeout
	var sunk_still := player.sunk
	var pull := AshSink.pull(pit.global_position)
	player.place(Transform3D(Site.upright(up, pit.global_basis.z), pit.global_position + pit.global_basis.z * (pit.radius + 6.0) + up * 0.5))
	await get_tree().create_timer(3.0).timeout
	var after := player.sunk
	var d: HollowDrone = ash.drones[2]
	var far0 := d.global_position.distance_to(player.global_position)
	d.join_hunt()
	await get_tree().create_timer(3.0).timeout
	var far1 := d.global_position.distance_to(player.global_position)
	Report.line("ASHTEST pits %d, pull %.2f, sank %.2f m in 3 s standing, out %.2f, drones %d, hunter closed %.0f to %.0f m, alive %s" % [ash.sinks.size(), pull, sunk_still, after, ash.drones.size(), far0, far1, not player._dead])
	await _hush()
	get_tree().quit()

## Stand the explorer a metre and a half in front of a usable thing, looking
## at it, on the ground there.
func _stand_before(u: Usable) -> void:
	var at := u.global_position
	var up := system.up_at(at)
	var out := (u.global_basis.z - up * u.global_basis.z.dot(up)).normalized()
	player.place(Transform3D(Site.upright(up, -out), at + out * 1.4 - up * 1.3), -out)

## Use a thing as the explorer would, and wait for what it opens to close.
func _use(u: Usable) -> void:
	u.use(player)
	await get_tree().process_frame
	while talking:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout

## Talk to someone in the village, every line and the first choice each
## time, and report what was learned.
func _talk_test(key: String) -> void:
	Lore.forget_all()
	await get_tree().create_timer(1.5).timeout
	player.enabled = true
	var npc: Npc = null
	for n in get_tree().get_nodes_in_group("reach_root")[0].find_children("Npc_" + key, "Npc", true, false):
		npc = n
	if not npc:
		Report.line("TALKTEST no one called %s" % key)
		Report.finish(get_tree())
		return
	npc.usable.use(player)
	while not talking:
		await get_tree().process_frame
	while talking:
		await get_tree().process_frame
	Report.line("TALKTEST %s learned %s, player enabled %s" % [key, Lore._facts(), player.enabled])
	Report.finish(get_tree())

## Walk straight at every solid piece of the village (and the nearest trees
## and rocks) from 6 m away for 3 s; report any time the explorer's chest
## was inside something solid (it must never be).
func _wall_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var targets := []
	for n in village.get_children():
		if n is Node3D and not n is Npc and (n as Node3D).find_children("*", "CollisionShape3D", true, false).size() > 0:
			# Walked at from just past its own front (the crater's rock faces
			# are tens of metres deep: seven metres out was inside them).
			var reach_z := 0.0
			for mi: MeshInstance3D in (n as Node3D).find_children("*", "MeshInstance3D", true, false):
				var b := (n as Node3D).global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
				reach_z = maxf(reach_z, b.end.z * (n as Node3D).global_basis.z.length())
			targets.append([String(n.name) + ":" + String(n.scene_file_path).get_file(), (n as Node3D).global_position, (n as Node3D).global_basis.z, maxf(7.0, reach_z + 2.0)])
	# The fire too: walked round, not through.
	targets.append(["campfire", campfire.global_position, campfire.global_basis.x])
	var pl: Planet = planets["hearthstone"]
	var near := pl._solids.duplicate()
	var here := village.center.origin
	near.sort_custom(func(a, b): return (a[1] as Transform3D).origin.distance_to(here) < (b[1] as Transform3D).origin.distance_to(here))
	var trunks := 0
	for item in near:
		if trunks >= 6:
			break
		if item[0] in ["pine", "rock"]:
			trunks += 1
			var xf: Transform3D = item[1]
			targets.append([String(item[0]), xf.origin, xf.basis.y.cross(Vector3.RIGHT).normalized()])
	var probe := SphereShape3D.new()
	probe.radius = 0.12
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	var inside := []
	var space := get_world_3d().direct_space_state
	for t in targets:
		var at: Vector3 = t[1]
		var up := at.normalized()
		var out: Vector3 = t[2]
		out = (out - up * out.dot(up)).normalized()
		var start := at + out * (float(t[3]) if t.size() > 3 else 7.0)
		var d := start.normalized()
		start = d * (system.ruling().radius + Worlds.height("hearthstone", d, system.ruling().radius) + 0.15)
		player.place(Transform3D(Site.upright(d, -out), start), -out)
		await get_tree().physics_frame
		Input.action_press("forward")
		var s := 0.0
		var hit := false
		while s < 3.0:
			await get_tree().physics_frame
			s += get_physics_process_delta_time()
			q.transform = Transform3D(Basis(), player.global_position + player.global_basis.y * 1.2)
			var inside_of := space.intersect_shape(q, 1)
			if not inside_of.is_empty():
				if not hit:
					var col: Object = inside_of[0].collider
					print("WALLHIT %s in %s (%s)" % [t[0], col, String((col as Node).get_parent().get_parent().scene_file_path) if col is Node and (col as Node).get_parent() and (col as Node).get_parent().get_parent() else "?"])
				hit = true
		Input.action_release("forward")
		if hit:
			inside.append(t[0])
	# The control: with the explorer's own collision off it walks into a
	# house, and the probe must notice (else the test proves nothing).
	var control := false
	for t in targets:
		if String(t[0]).begins_with("valley-house") or String(t[0]).contains("home_"):
			var at: Vector3 = t[1]
			var up := at.normalized()
			var out: Vector3 = t[2]
			out = (out - up * out.dot(up)).normalized()
			var start := at + out * (float(t[3]) if t.size() > 3 else 7.0)
			var d := start.normalized()
			start = d * (system.ruling().radius + Worlds.height("hearthstone", d, system.ruling().radius) + 3.0)
			player.collision_mask = 0
			player.place(Transform3D(Site.upright(d, -out), start), -out)
			Input.action_press("forward")
			var s2 := 0.0
			while s2 < 3.0:
				await get_tree().physics_frame
				s2 += get_physics_process_delta_time()
				q.transform = Transform3D(Basis(), player.global_position + player.global_basis.y * 1.2)
				if not space.intersect_shape(q, 1).is_empty():
					control = true
			Input.action_release("forward")
			player.collision_mask = 1
			break
	Report.line("WALLTEST tried %d inside %d %s control %s" % [targets.size(), inside.size(), inside, control])
	Report.finish(get_tree())

## A tapped jump, a jump charged a full second, and the jetpack fired in
## the air after one: report each apex above the ground.
func _jump_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var key := func(code: Key, down: bool):
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = down
		Input.parse_input_event(k)
	var apex := func() -> float:
		var base := player.global_position.length()
		var best := 0.0
		var t := 0.0
		while t < 4.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			best = maxf(best, player.global_position.length() - base)
			if t > 0.4 and player.is_on_floor():
				break
		return best
	var results := []
	for hold in [0.05, 1.0]:
		key.call(KEY_SPACE, true)
		await get_tree().create_timer(hold).timeout
		key.call(KEY_SPACE, false)
		results.append(await apex.call())
		await get_tree().create_timer(0.6).timeout
	# The jetpack: a tap jump, then Space held again in the air.
	var fuel0 := player.fuel
	key.call(KEY_SPACE, true)
	await get_tree().create_timer(0.05).timeout
	key.call(KEY_SPACE, false)
	await get_tree().create_timer(0.3).timeout
	key.call(KEY_SPACE, true)
	var base := player.global_position.length()
	var best := 0.0
	var t2 := 0.0
	while t2 < 1.5:
		await get_tree().physics_frame
		t2 += get_physics_process_delta_time()
		best = maxf(best, player.global_position.length() - base)
	key.call(KEY_SPACE, false)
	Report.line("JUMPTEST tap %.2f m charged %.2f m jetpack %.2f m fuel used %.0f" % [results[0], results[1], best, fuel0 - player.fuel])
	Report.finish(get_tree())

## Space on the tower's deck: the dust, the climb, and control handed back
## at the top of it with the speed she had.
func _launch_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	await get_tree().create_timer(0.5).timeout
	var y0 := ship.global_position.length()
	# Space held for three seconds, as a player lifts off.
	ship.launch()
	var fx := 0
	var t := 0.0
	var peak := 0.0
	var trace := PackedStringArray()
	var next := 0.0
	var up0 := ship.global_position.normalized()
	while t < (9.0 if "--trace" in OS.get_cmdline_user_args() else 3.5):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		fx = maxi(fx, get_tree().get_nodes_in_group("launch_fx").size())
		peak = maxf(peak, ship.global_position.length() - y0)
		if "--trace" in OS.get_cmdline_user_args() and t >= next:
			next += 0.25 if t < 4.0 else 1.0
			var v := ship.linear_velocity
			var nose := -ship.global_basis.z
			trace.append("t %.2f h %.1f up %.1f fwd %.1f pitch %.0f felt %s room %s" % [t, ship.global_position.length() - y0, v.dot(up0), (v - up0 * v.dot(up0)).length(), rad_to_deg(asin(clampf(nose.dot(up0), -1, 1))), ship._felt.snapped(Vector3.ONE * 0.1), ship._kick_room])
	for l in trace:
		Report.line("TRACE " + l)
	var climb := ship.linear_velocity.dot(ship.global_position.normalized())
	var flying := ship.linear_velocity.length()
	# Let go, she glides on (the kick throws her forward) and comes to rest.
	await get_tree().create_timer(8.0).timeout
	var held := ship.linear_velocity.length()
	Report.line("LAUNCHTEST dust %d, rose %.1f m in 3 s, climbing %.1f m/s, flying %.1f m/s, then held at %.2f m/s, gear up %s, airborne %s, hull %d" % [fx, peak, climb, flying, held, ship._gear_k < 0.5, not ship.landed, int(ship.integrity)])
	Report.finish(get_tree())

## She lifts off the deck, is let go, and sets down again: the grit thrown
## out from under the gear, the thud through the hull, and her resting on
## the deck afterwards (the dust is a one-shot, so it is counted as it happens).
func _land_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	await get_tree().create_timer(0.5).timeout
	var up := ship.global_basis.y.normalized()
	# Forty metres over the deck, falling at 6 m/s, nothing pressed: the
	# assist should catch her and hold her.
	ship.freeze = true
	ship.global_position += up * 40.0
	ship.reset_physics_interpolation()
	ship.freeze = false
	ship.linear_velocity = -up * 6.0
	ship.landed = false
	await get_tree().create_timer(4.0).timeout
	var held := absf(ship.linear_velocity.dot(up))
	var hover_alt := ship.altitude
	# Then Shift held: a descent that slows as she nears the deck.
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	k.pressed = true
	Input.parse_input_event(k)
	var start := Time.get_ticks_msec()
	var dust := 0
	var touch := 0.0
	while Time.get_ticks_msec() - start < 30000:
		await get_tree().physics_frame
		for n in get_tree().get_nodes_in_group("launch_fx"):
			dust = maxi(dust, n.get_child_count())
		if ship.get_contact_count() > 0 and touch == 0.0:
			touch = maxf(ship.sink, 0.01)
		if ship.landed:
			break
	k = k.duplicate()
	k.pressed = false
	Input.parse_input_event(k)
	var t := (Time.get_ticks_msec() - start) / 1000.0
	Report.line("LANDTEST held %.2f m/s at %.0f m, landed %s after %.1f s, touched at %.1f m/s, dust %d, hull %d%%" % [held, hover_alt, ship.landed, t, touch, dust, int(maxf(ship.integrity, 0.0))])
	Report.finish(get_tree())

## The Founders' dome: you stand in it, and its recording gives Hearth's
## part of the song.
func _zerog_test() -> void:
	Lore.forget_all()
	await get_tree().create_timer(1.5).timeout
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var z := village.zerog
	var mid := z.global_transform * Vector3(0, 0.6, 2.0)
	var up := (mid - system.world("hearthstone")).normalized()
	player.place(Transform3D(Site.upright(up, z.global_basis.z), mid), -z.global_basis.z)
	await get_tree().create_timer(2.0).timeout
	var standing := player.is_on_floor() and not player.free_fall
	var dome: Songline = village.find_children("Songline_dome", "Songline", true, false)[0]
	_stand_before(dome.usable)
	await _use(dome.usable)
	Report.line("ZEROGTEST standing %s, recording read %s, learned %s" % [standing, Lore.all_read("dome"), Lore.known("song_hearth") and Lore.known("hearth_zerog")])
	Report.finish(get_tree())

## Walk (no jumping) from the path up the observatory's steps and in
## through its door: the floor inside is 0.6 m up.
func _stair_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var home: ReachBody = system.bodies["hearthstone"]
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var o: Node3D = null
	for c in village.get_children():
		if c is Node3D and String((c as Node3D).scene_file_path).contains("observatory2"):
			o = c
	var up := o.global_basis.y.normalized()
	# Blender -Y (the door's side) is Godot +Z.
	var out := o.global_basis.z.normalized()
	var start := o.global_position + out * 13.0
	var d := (start - system.world("hearthstone")).normalized()
	start = system.world("hearthstone") + d * (home.radius + Worlds.height("hearthstone", d, home.radius) + 0.2)
	player.place(Transform3D(Site.upright(up, -out), start), -out)
	await get_tree().physics_frame
	Input.action_press("forward")
	var t := 0.0
	var inside := false
	var h0 := (player.global_position - o.global_position).dot(up)
	while t < 8.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var rel := player.global_position - o.global_position
		if (rel - up * rel.dot(up)).length() < 6.0 and rel.dot(up) > 0.4:
			inside = true
			break
	Input.action_release("forward")
	var rel2 := player.global_position - o.global_position
	Report.line("STAIRTEST inside %s after %.1f s, height %.2f m (started %.2f), distance to centre %.1f m" % [inside, t, rel2.dot(up), h0, (rel2 - up * rel2.dot(up)).length()])
	Report.finish(get_tree())

## Landing on the Phantom as a player does: in from 600 m with the nose
## not on it, Shift down onto it, out of the seat, then looking away at the
## sky for a while. It must stay under your feet the whole time.
func _phantom_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	var ph: ReachBody = system.bodies["phantom"]
	system.switch("lantern")
	await get_tree().physics_frame
	var c := system.world("phantom")
	var d := Vector3(0.3, 0.9, 0.2).normalized()
	var log := func(what: String) -> void:
		print("PHANTOM %s ref %s dist %.0f landed %s" % [what, system.ref, (system.focus as Node3D).global_position.distance_to(system.world("phantom")), ship.landed])
	ship.freeze = true
	ship.global_transform = Transform3D(Site.upright(d, d.cross(Vector3.UP)), c + d * (ph.radius + 600.0))
	ship.reset_physics_interpolation()
	ship.freeze = false
	ship.linear_velocity = system.world_vel("phantom")
	ship._last_v = ship.linear_velocity
	ship.landed = false
	ship._lit = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	k.pressed = true
	Input.parse_input_event(k)
	var t := 0.0
	var jumped := 0
	var m0 := ph.orbit.m0
	while t < 120.0 and not ship.landed:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if ph.orbit.m0 != m0:
			jumped += 1
			m0 = ph.orbit.m0
	var k2 := k.duplicate() as InputEventKey
	k2.pressed = false
	Input.parse_input_event(k2)
	log.call("down after %.0f s" % t)
	ship.leave()
	await ship.left_ship
	# Looking away, straight up at the sky, for twenty seconds.
	player.set_pitch(1.4)
	var t2 := 0.0
	var lowest := INF
	while t2 < 20.0:
		await get_tree().physics_frame
		t2 += get_physics_process_delta_time()
		if ph.orbit.m0 != m0:
			jumped += 1
			m0 = ph.orbit.m0
		var h := player.global_position.distance_to(system.world("phantom")) - ph.radius
		lowest = minf(lowest, h)
	log.call("after looking away")
	Report.line("PHANTOMTEST landed %s, moon jumped %d times, frame %s, lowest %.1f m over its middle radius, player alive %s" % [ship.landed, jumped, system.ref, lowest, not player._dead])
	Report.finish(get_tree())

## Arriving at Verdance as a player does: 1.5 km up, sliding across it at
## 40 m/s. Hands off, she should stop sliding and hold; then Shift held
## should bring her down onto her feet, whole.
func _arrive_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	var vd: ReachBody = system.bodies["verdance"]
	system.switch("verdance")
	await get_tree().physics_frame
	var d := Worlds.place(vd, "renn").origin.normalized().rotated(Vector3.UP, 0.25).normalized()
	var start := d * (vd.radius + 1500.0)
	var side := d.cross(Vector3.UP).normalized()
	ship.freeze = true
	ship.global_transform = Transform3D(Basis.looking_at(side, d), start)
	ship.reset_physics_interpolation()
	ship.freeze = false
	ship.landed = false
	ship.linear_velocity = side * 40.0
	ship._last_v = ship.linear_velocity
	var t := 0.0
	var held_at := -1.0
	while t < 40.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if held_at < 0.0 and ship.linear_velocity.length() < 1.0:
			held_at = t
	var drift := ship.linear_velocity.length()
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	k.pressed = true
	Input.parse_input_event(k)
	var t2 := 0.0
	var crashed := {"v": false}
	ship.destroyed.connect(func(_c): crashed.v = true)
	while t2 < 240.0 and not ship.landed and not crashed.v:
		await get_tree().physics_frame
		t2 += get_physics_process_delta_time()
	var k2 := k.duplicate() as InputEventKey
	k2.pressed = false
	Input.parse_input_event(k2)
	Report.line("ARRIVETEST still after %.1f s (drift %.2f m/s), landed %s after %.0f s, crashed %s, hull %d" % [held_at, drift, ship.landed, t2, crashed.v, int(ship.integrity)])
	Report.finish(get_tree())

## Script time per frame, standing at the fire and flying low over the
## village: what the scripts cost before anything is drawn.
func _prof_test() -> void:
	await get_tree().create_timer(2.0).timeout
	var measure := func() -> float:
		var tot := 0.0
		var n := 0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 1200:
			await get_tree().process_frame
			tot += Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			n += 1
		return tot / n * 1000.0
	var base: float = await measure.call()
	Report.line("PROF base %.2f ms" % base)
	var groups := {}
	var walk := [get_tree().root]
	while not walk.is_empty():
		var node: Node = walk.pop_back()
		walk.append_array(node.get_children())
		var script: Script = node.get_script()
		if script and (node.is_processing() or node.is_physics_processing()) and node != self:
			var k := script.resource_path.get_file()
			if not groups.has(k):
				groups[k] = []
			groups[k].append(node)
	for k in groups:
		if k in ["flow.gd", "updater.gd", "shot.gd", "reach_loop.gd"]:
			continue
		# Paired and repeated: on, off, on, off..., and the median of the
		# differences, so drift and one slow second do not read as cost.
		var diffs := []
		var t := 0.0
		for rep in 4:
			var here: float = await measure.call()
			for node: Node in groups[k]:
				if is_instance_valid(node):
					node.set_process(false)
					node.set_physics_process(false)
			t = await measure.call()
			for node: Node in groups[k]:
				if is_instance_valid(node):
					node.set_process(true)
					node.set_physics_process(true)
			diffs.append(here - t)
		diffs.sort()
		Report.line("PROF without %-20s %.2f ms (saves %.2f, spread %.2f to %.2f)" % [k, t, (diffs[1] + diffs[2]) * 0.5, diffs[0], diffs[3]])
		for node: Node in groups[k]:
			node.set_process(true)
			node.set_physics_process(true)
	# And this script's own.
	set_process(false)
	set_physics_process(false)
	var t2: float = await measure.call()
	Report.line("PROF without reach.gd %.2f ms (saves %.2f)" % [t2, base - t2])
	set_process(true)
	set_physics_process(true)
	Report.finish(get_tree())

## At the crater's wall at 45 m/s, W held: with the assist she stops short
## of it; without, she hits it (the control), and either way she does not
## bounce back off it.
func _fly_wall_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	var out := []
	for with_assist in [true, false]:
		var home: ReachBody = system.bodies["hearthstone"]
		var v := Worlds.place(home, "village")
		var wall := Worlds.crater_dir(160.0, 112.5)
		var start_d := v.origin.normalized().slerp(wall, 0.45)
		var up := start_d
		var start := start_d * (home.radius + Worlds.height("hearthstone", start_d, home.radius) + 22.0)
		var to := wall * (home.radius + 20.0) - start
		to = (to - up * to.dot(up)).normalized()
		ship.freeze = true
		ship.global_transform = Transform3D(Basis.looking_at(to, up), start)
		ship.reset_physics_interpolation()
		ship.freeze = false
		ship.landed = false
		ship.integrity = 100.0
		ship.assist = with_assist
		ship.linear_velocity = to * 45.0
		ship.angular_velocity = Vector3.ZERO
		# (Teleported: the speed is not a knock.)
		ship._last_v = ship.linear_velocity
		await get_tree().physics_frame
		ship._last_v = ship.linear_velocity
		var k := InputEventKey.new()
		k.keycode = KEY_W
		k.physical_keycode = KEY_W
		k.pressed = true
		Input.parse_input_event(k)
		var crashed := {"v": false}
		var on_crash := func(_c): crashed.v = true
		ship.destroyed.connect(on_crash)
		var hit_speed := 0.0
		var fwd_was := 45.0
		var back := 0.0
		var t := 0.0
		var warned := false
		while t < 9.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			warned = warned or ship.assist_doing == "TERRAIN"
			if ship.get_contact_count() > 0:
				hit_speed = maxf(hit_speed, fwd_was)
			fwd_was = ship.linear_velocity.dot(to)
			back = maxf(back, -ship.linear_velocity.dot(to))
		var k2 := k.duplicate() as InputEventKey
		k2.pressed = false
		Input.parse_input_event(k2)
		ship.destroyed.disconnect(on_crash)
		out.append("%s: warned %s, touched at %.1f m/s, bounced back %.1f m/s, crashed %s" % ["assist" if with_assist else "no assist", warned, hit_speed, back, crashed.v])
		if crashed.v:
			await loop.woke
			ship.board()
			await ship.boarded
		await get_tree().create_timer(0.5).timeout
	ship.assist = true
	Report.line("FLYWALL " + "; ".join(out))
	Report.finish(get_tree())

## Into the pond from a height: a splash, then floating with the head out;
## Shift dives (the eyes go under, the view with them); let go and she
## comes back up.
func _swim_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var home: ReachBody = system.bodies["hearthstone"]
	var pond := Worlds.place(home, "pond")
	var up := pond.basis.y
	var level := home.radius + home.sea
	# Clear of the pier, which runs out over the middle.
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var away := pond.origin - village.pier_xf.origin
	away = (away - up * away.dot(up)).normalized()
	var spot := (pond.origin + up.cross(away).normalized() * 9.0).normalized()
	up = spot
	player.place(Transform3D(Site.upright(spot, pond.basis.z), spot * (level + 3.0)), pond.basis.z)
	var splashed := false
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 4000:
		await get_tree().physics_frame
		if player.wet > 0.05:
			splashed = splashed or player._was_wet > 0.05
	var head := (player.camera.global_position - home.node.global_position).length() - level
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().create_timer(2.0).timeout
	var dived := player.underwater
	var fogged := env.fog_density > 0.05
	var k2 := k.duplicate() as InputEventKey
	k2.pressed = false
	Input.parse_input_event(k2)
	await get_tree().create_timer(4.0).timeout
	var back := not player.underwater
	Report.line("SWIMTEST floating head %.2f m over the water, dived %s, fog %s, back up %s, alive %s" % [head, dived, fogged, back, not player._dead])
	Report.finish(get_tree())

## What arriving at each world costs: its collision, its sites waking.
func _ref_test() -> void:
	await get_tree().create_timer(1.0).timeout
	for key in ["verdance", "ashfall", "phantom", "wanderer", "hearthstone"]:
		var t0 := Time.get_ticks_usec()
		system.switch(key)
		var t1 := Time.get_ticks_usec()
		await get_tree().physics_frame
		var t2 := Time.get_ticks_usec()
		await get_tree().physics_frame
		var t3 := Time.get_ticks_usec()
		Report.line("REFTEST %s switch %.1f ms, next tick %.1f ms, then %.1f ms" % [key, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
		await get_tree().create_timer(0.5).timeout
	Report.finish(get_tree())

## Off the deck, lock a world, G: the autopilot flies her there, round
## anything in the way, and holds her over it. Run at three times speed.
func _autopilot_test(to: String) -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	await get_tree().create_timer(0.5).timeout
	ship.launch()
	while ship._auto_lift > 0.0:
		await get_tree().physics_frame
	Engine.time_scale = 3.0
	ship.target = to
	ship.start_autopilot()
	var t0 := system.t
	var closest := INF
	var star := INF
	while ship.autopilot and system.t - t0 < 400.0 and not ship._dead:
		await get_tree().physics_frame
		star = minf(star, ship.global_position.distance_to(system.world("lantern")))
	Engine.time_scale = 1.0
	var tb: ReachBody = system.bodies[to]
	var alt := ship.global_position.distance_to(system.world(to)) - tb.radius
	var rel := (ship.linear_velocity - system.world_vel(to)).length()
	# Then hands off: the assist should hold her there.
	await get_tree().create_timer(3.0).timeout
	var rel2 := (ship.linear_velocity - system.world_vel(to)).length()
	Report.line("APTEST to %s arrived %s in %.0f s, %.0f m over it, %.1f m/s, then %.1f m/s held, frame %s, nearest the Lantern %.0f m, hull %d" % [to, not ship.autopilot and not ship._dead, system.t - t0, alt, rel, rel2, system.ref, star, int(ship.integrity)])
	Report.finish(get_tree())

## Night over Hearth: the sky goes dark as the Lantern sets, a stone falls
## through it, and the lamps burn only where they are worth burning.
func _sky_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var home: ReachBody = system.bodies["hearthstone"]
	var up := Worlds.place(home, "village").origin.normalized()
	var dark_at := 0.0
	var low := INF
	var day_at := 0.0
	var high := -INF
	var t := 0.0
	while t < ReachSystem.LOOP:
		var el: float = up.dot((system.helio("lantern", t) - system.helio("hearthstone", t)).normalized())
		if el < low:
			low = el
			dark_at = t
		if el > high:
			high = el
			day_at = t
		t += 5.0
	system.running = false
	system.t = dark_at
	system.place()
	await get_tree().process_frame
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var near := Lamp.pump(cam)
	night.shoot()
	await get_tree().process_frame
	var stars := night.visible and night.star_shown() and night._streak.visible
	var dark := night.night
	# Three kilometres up: not one lamp is lit.
	var away := Camera3D.new()
	add_child(away)
	away.global_position = cam.global_position + up * 3000.0
	var far := Lamp.pump(away)
	away.queue_free()
	system.t = day_at
	system.place()
	await get_tree().process_frame
	await get_tree().process_frame
	Report.line("SKYTEST night %.2f stars %s day %.2f lamps near %d/%d far %d/%d at %.0f s" % [dark, stars, night.night, near.lit, near.lit + near.dark, far.lit, far.lit + far.dark, dark_at])
	Report.finish(get_tree())

## Codes known: ride the lift up the tower, walk to the Kestrel, board her;
## report the height reached and whether she is flown.
func _lift_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.5).timeout
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var lift := village.lift
	var car_at := lift.car.global_position
	var up := car_at.normalized()
	var out := village.tower.global_basis.z
	out = (out - up * out.dot(up)).normalized()
	player.place(Transform3D(Site.upright(up, -out), car_at + out * 2.6 + up * 0.1), -out)
	await get_tree().create_timer(0.5).timeout
	var ground := player.global_position.length()
	lift._ride(player)
	while not lift.at_top() or lift._moving:
		await get_tree().physics_frame
	await get_tree().create_timer(0.5).timeout
	var risen := player.global_position.length() - ground
	# Walk to the Kestrel's side and board.
	var on_deck := player.is_on_floor()
	ship.board()
	await get_tree().create_timer(4.0).timeout
	Report.line("LIFTTEST risen %.1f m, on deck %s, piloted %s" % [risen, on_deck, ship.piloted])
	Report.finish(get_tree())

## Sit at Hearth's fire, roast a marshmallow, eat it, sleep a while, wake,
## stand, and report each.
func _fire_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var key := func(code: Key, down: bool):
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = down
		Input.parse_input_event(k)
	FireRest.sit(campfire, player)
	await get_tree().process_frame
	var rest: FireRest = get_tree().get_first_node_in_group("fire_rest")
	if not rest:
		Report.line("FIRETEST no seat")
		Report.finish(get_tree())
		return
	await get_tree().create_timer(0.8).timeout
	var t0 := system.t
	key.call(KEY_Q, true)
	await get_tree().process_frame
	key.call(KEY_Q, false)
	await get_tree().create_timer(3.0).timeout
	var slept := system.t - t0
	key.call(KEY_W, true)
	await get_tree().process_frame
	key.call(KEY_W, false)
	await get_tree().create_timer(2.0).timeout
	var warp := system.warp
	key.call(KEY_SPACE, true)
	await get_tree().process_frame
	key.call(KEY_SPACE, false)
	await get_tree().create_timer(0.5).timeout
	Report.line("FIRETEST slept %.0f s warp after %.0f stood %s talking %s" % [slept, warp, player.enabled, talking])
	Report.finish(get_tree())

## Burn the loop's clock forward and report what the campfire does: the
## logs sink and char, the twigs go, the flames die to embers, the light
## falls, and the next morning puts it back.
func _burn_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var fire := campfire
	var start := fire._logs.scale
	var start_light := fire._light.light_energy
	var start_twigs := fire._twigs.visible
	system.t = Campfire.BURN * 0.5
	await get_tree().create_timer(0.15).timeout
	var mid := fire._logs.scale
	var mid_t := system.t
	system.t = ReachSystem.LOOP * 0.92
	await get_tree().create_timer(0.15).timeout
	var end := fire._logs.scale
	var flames := fire._outer.emitting
	var dim := fire._light.light_energy
	var twigs := fire._twigs.visible
	system.t = 0.0
	await get_tree().create_timer(0.15).timeout
	var reset := fire._logs.scale
	var relit := fire._outer.emitting
	Report.line("BURNTEST logs %.2f %.2f %.2f twigs %s %s flames %s light %.2f %.2f reset %.2f relit %s at %.0f" % [
		start.y, mid.y, end.y, start_twigs, twigs, flames, start_light, dim, reset.y, relit, mid_t])
	Report.finish(get_tree())

## Let the village live: the people walk their own errands, come back to
## their post, stay on the ground, and do not stare at a pilot for ever.
func _npc_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var npcs: Array = get_tree().get_nodes_in_group("reach_root")[0].find_children("Npc_*", "Npc", true, false)
	var start := {}
	var far := {}
	for n: Npc in npcs:
		start[n.name] = n.global_position
		far[n.name] = 0.0
	# No one stops to talk while the village is being watched.
	player.enabled = false
	for i in 320:
		for n: Npc in npcs:
			n._process(0.2)
			far[n.name] = maxf(far[n.name], n.global_position.distance_to(start[n.name]))
	var moved := 0
	var grounded := 0
	var notes := []
	for n: Npc in npcs:
		var walked: float = far[n.name]
		if n.roam.size() > 1 and walked > 2.0:
			moved += 1
		var above := 0.0
		if n.site == null:
			# Placed by hand indoors (Okafor): never walks the ground.
			grounded += 1
		else:
			var b: ReachBody = n.site.body
			var off := n.global_position - b.node.global_position
			above = off.length() - b.radius - Worlds.height(b.key, off.normalized(), b.radius)
			if absf(above) < 0.8:
				grounded += 1
		notes.append("%s/%.1f/%.1f/%d" % [n.key, walked, above, n.roam.size()])
	# Now stand by Mara: she should look up (and likely say something), then
	# go back to her day instead of holding the stare for ever.
	var mara: Npc = npcs[0]
	for n: Npc in npcs:
		if n.key != "mara":
			continue
		mara = n
	var at := mara.global_position + mara.global_basis.z * 1.5
	player.place(Transform3D(Site.upright(system.up_at(at), mara.global_position - at), at), mara.global_position - at)
	player.enabled = true
	mara._greet_cool = 0.0
	mara._cool = 0.0
	mara._notice = 0.0
	var held := 0
	for i in 150:
		mara._process(0.2)
		if mara._notice > 0.0:
			held += 1
	var greeted := mara._greet_cool > 0.0
	Report.line("NPCTEST people %d moved %d grounded %d greeted %s held %d/150 [%s]" % [npcs.size(), moved, grounded, greeted, held, ", ".join(notes)])
	Report.finish(get_tree())

## Set the Kestrel down on Ashfall's rough floor and step out: the frame
## must stay Ashfall, the ground must be under the explorer's feet, and the
## planet must still be solid (its shell stops a fall from either side).
func _leave_test() -> void:
	Lore.learn("hearth_codes")
	await get_tree().create_timer(1.0).timeout
	ship.board()
	await ship.boarded
	await get_tree().create_timer(0.5).timeout
	var body: ReachBody = system.bodies["ashfall"]
	system.switch("ashfall")
	await get_tree().physics_frame
	var wreck := Worlds.place(body, "wreck")
	var d := (wreck.origin + wreck.basis.z * 60.0).normalized()
	var up := d
	var ground := d * (body.radius + Worlds.height("ashfall", d, body.radius))
	# Ashfall is far from Hearthstone: after the frame swap the ship is out
	# in the open, so put her at the world first and let the frame come to
	# her, as it does when a pilot flies in.
	var c := system.world("ashfall")
	ship.global_basis = Site.upright(up, wreck.basis.z)
	ship.global_position = c + ground + up * 1.86
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	ship._last_v = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Set down on her feet (the gear reaches 1.8 m under her origin) and
	# held there, as she is on a real landing: no drop, no impact.
	ship.freeze = true
	ship.global_transform = Transform3D(Site.upright(up, wreck.basis.z), ground + up * 1.86)
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	ship.landed = true
	ship.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	ship.leave()
	await get_tree().create_timer(3.6).timeout
	await get_tree().create_timer(1.2).timeout
	var off := player.global_position - body.node.global_position
	var above := off.length() - body.radius - Worlds.height("ashfall", off.normalized(), body.radius)
	var planet: Planet = planets["ashfall"]
	# And the last resort: dropped far under the shell (the old way of
	# falling through), the explorer comes back to the surface rather than
	# falling for ever.
	var deep := body.node.global_position + off.normalized() * (body.radius + Worlds.height("ashfall", off.normalized(), body.radius) - 15.0)
	player.place(Transform3D(Site.upright(off.normalized(), -player.global_basis.z), deep), -player.global_basis.z)
	await get_tree().create_timer(4.0).timeout
	var off2 := player.global_position - body.node.global_position
	var above2 := off2.length() - body.radius - Worlds.height("ashfall", off2.normalized(), body.radius)
	Report.line("LEAVETEST ref %s planet %s above %.2f under %.2f on floor %s enabled %s died %s solid %s" % [
		system.ref, planet.is_ref, above, above2, player.is_on_floor(), player.enabled, player._dead, not planet._shape.disabled])
	Report.finish(get_tree())

## Open the map for a moment and close it: its paint has to run without an
## error, at whatever the window is, and leave the player able to move.
func _map_ui_test() -> void:
	await get_tree().create_timer(1.0).timeout
	_map = ReachMap.open(self)
	_map.closed.connect(func(): _map = null)
	await get_tree().create_timer(1.2).timeout
	var painted := _map._screen_cache != ""
	_map.close()
	await get_tree().create_timer(0.3).timeout
	Report.line("MAPUI opened %s painted %s closed %s enabled %s" % [true, painted, _map == null, player.enabled])
	Report.finish(get_tree())

## Press L once awake and report whether the ship's log opened.
func _log_test() -> void:
	await get_tree().create_timer(2.0).timeout
	var k := InputEventKey.new()
	k.keycode = KEY_L
	k.physical_keycode = KEY_L
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	await get_tree().process_frame
	Report.line("LOGTEST open %s talking %s player %s" % [_log != null, talking, player != null])
	if _log:
		get_tree().paused = false
	Report.finish(get_tree())

## Open the map mid-air and report: how long the predicted fall is, how many
## sphere-of-influence crossings it marks, and which sphere holds the player.
func _map_test() -> void:
	await get_tree().create_timer(1.5).timeout
	var hb: ReachBody = system.bodies["hearthstone"]
	var mark := Worlds.place(hb, Worlds.landmarks("hearthstone").keys()[0])
	player.place(Transform3D(mark.basis, mark.origin + mark.basis.y * 500.0))
	await get_tree().physics_frame
	var m := ReachMap.open(self)
	ship.target = "wanderer"
	await get_tree().create_timer(1.5).timeout
	Report.line("MAPTEST path %d crossings %d inside '%s'" % [m._path.size(), m._crossings.size(), m._inside_now])
	# Outside Hearthstone's sphere, falling toward it: the fall must cross
	# the sphere and say so.
	player.place(Transform3D(mark.basis, mark.origin + mark.basis.y * 1450.0))
	await get_tree().physics_frame
	var hp: Vector3 = system.world("hearthstone")
	var inward: Vector3 = (hp - player.global_position).normalized()
	player.velocity = system.world_vel("hearthstone") + inward * 10.0
	await get_tree().create_timer(1.5).timeout
	var first := String(m._crossings[0][1]) if m._crossings.size() > 0 else "none"
	Report.line("MAPTEST far path %d crossings %d first '%s' inside '%s'" % [m._path.size(), m._crossings.size(), first, m._inside_now])
	var keys := []
	for a in m._approaches:
		keys.append(String(a[0]))
	Report.line("MAPTEST approaches %d [%s]" % [m._approaches.size(), ", ".join(keys)])
	m.close()
	Report.finish(get_tree())

## Walk the player in a straight line round Hearthstone and report: how far,
## the lowest it got below the surface (it must never fall through), and
## whether it is still standing on something.
func _walk_test() -> void:
	await get_tree().create_timer(1.5).timeout
	# Along the path from the fire toward the old mine.
	var hb0: ReachBody = system.bodies["hearthstone"]
	var cave := Worlds.place(hb0, "cave").origin
	var here := player.global_position
	var up0 := here.normalized()
	var toward := cave - here
	toward -= up0 * toward.dot(up0)
	player.place(Transform3D(Site.upright(up0, toward), here), toward)
	await get_tree().physics_frame
	var lowest := INF
	var walked := 0.0
	var last := player.global_position
	var t := 0.0
	Input.action_press("forward")
	while t < 40.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		walked += last.distance_to(player.global_position)
		last = player.global_position
		var d := player.global_position.normalized()
		var hb: ReachBody = system.bodies["hearthstone"]
		var ground := hb.radius + Worlds.height("hearthstone", d, hb.radius)
		lowest = minf(lowest, player.global_position.length() - ground)
	Input.action_release("forward")
	Report.line("REACHWALK walked %.0f m, lowest %.2f m above ground, on floor %s, health %d, dead %s" % [walked, lowest, player.is_on_floor(), int(player.health), player._dead])
	Report.finish(get_tree())

# --- For checks --------------------------------------------------------------

# --- The title's backdrop ---------------------------------------------------

var _drift: Camera3D
var _drift_t := 0.0

## Behind the title (title.gd): Hearth's lake in the Lantern's low light,
## from out by the end of the pier looking back along it to the shore, the
## village and the crater wall beyond under the nebulae, Mara's banjo and
## Okafor's flute; the camera breathing a little.
var _drift_base: Transform3D

func _backdrop() -> void:
	system.running = false
	system.switch("hearthstone")
	var village: Village = (planets["hearthstone"] as Planet).sites[0]
	var up := village.pier_xf.basis.y
	var out := -village.pier_xf.basis.z
	var side := village.pier_xf.basis.x
	# Behind Isa's left shoulder at the pier's end, looking back along it
	# toward the shore, she and the water to the right.
	var eye := village.pier_xf.origin + out * 26.0 + side * 2.2 + up * 2.6
	var look := village.pier_xf.origin + out * 4.0 - side * 2.6 + up * 5.5
	var fwd := (look - eye).normalized()
	# The hour: the Lantern low (8 to 16 degrees up), off to the side of the
	# view, a little behind.
	var home: ReachBody = system.bodies["hearthstone"]
	var best_t := 0.0
	var best := -INF
	var t := 0.0
	while t < ReachSystem.LOOP:
		var sun := (-(home.orbit.position(t))).normalized()
		var el := rad_to_deg(asin(clampf(sun.dot(up), -1.0, 1.0)))
		var flat := (sun - up * sun.dot(up)).normalized()
		# High enough to clear the crater's rim; from the side and behind.
		var score := -absf(el - 34.0) * 1.5 - absf(flat.dot(fwd) - 0.35) * 25.0 + flat.dot(side) * 4.0
		if el > 20.0 and score > best:
			best = score
			best_t = t
		t += 4.0
	system.t = best_t
	system.place()
	_drift = Camera3D.new()
	_drift.fov = 52.0
	_drift.near = 0.1
	_drift.far = 60000.0
	_drift.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_drift)
	_drift.make_current()
	system.focus = _drift
	_drift_base = Transform3D(Basis.looking_at(fwd, up), eye)
	# Turn the sky so the band's bright core stands behind the scene, a
	# little above the view's middle, the galaxy higher.
	aim_sky((fwd + up * 0.3).normalized(), up)
	_drift.fov = 60.0
	# A warmer, richer light for the picture.
	sun_white = Color(1.0, 0.84, 0.64)
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.08
	for part in ["banjo", "flute"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/reach/%s.wav" % part)
		p.volume_db = -60.0
		add_child(p)
		p.play()
		create_tween().tween_property(p, "volume_db", -9.0 + Flow.music_db(), 4.0)
	_place_drift()
	# The title's picture is made: the browser's loading screen can go.
	Flow.web_ready()

func _place_drift() -> void:
	var b := _drift_base.basis
	var sway := Vector3(sin(_drift_t * 0.11) * 0.25, sin(_drift_t * 0.17) * 0.12, 0.0)
	_drift.global_transform = Transform3D(b.rotated(b.y, sin(_drift_t * 0.07) * 0.025), _drift_base.origin + b * sway)

func _view(what: String) -> void:
	var parts := what.split("/")
	var key := parts[0]
	_view_cam = Camera3D.new()
	_view_cam.far = 60000.0
	_view_cam.near = 0.1
	_view_cam.fov = 60.0
	add_child(_view_cam)
	_view_cam.make_current()
	set_meta("view", parts)
	system.focus = _view_cam
	_place_view.call_deferred()

func _place_view() -> void:
	var parts: PackedStringArray = get_meta("view")
	var key := parts[0]
	if key == "fold":
		# view:fold (inside it, looking in) or view:fold:out (from afar).
		system.switch("lantern")
		system.place()
		var c := fold.global_position
		var from := c + Vector3(-0.35, 0.05, 0.3).normalized() * (Fold.RADIUS * (3.2 if parts.size() > 1 and parts[1] == "out" else 0.55))
		_view_cam.global_position = from
		_view_cam.look_at(c, Vector3.UP)
		return
	var b: ReachBody = system.bodies[key]
	# view:<body>:<landmark>:<metres>:<degrees>:<loop seconds>
	if parts.size() > 4 and not parts[1] in ["eye", "from"]:
		system.t = float(parts[4])
		system.running = false
	system.switch(key)
	# A view of the body it already is swaps nothing, so nothing would wake
	# its detail, its collision or its places: wake them here.
	if system.ref == key and planets.has(key):
		(planets[key] as Planet).set_ref(true)
	system.place()
	if parts.size() > 7 and parts[1] == "site":
		# view:<body>:site:<x>:<y>:<z>:<lx>:<ly>:<lz>[:<loop s>]: in the
		# body's first site's own space (the Engine's chamber from inside).
		if parts.size() > 8:
			system.t = float(parts[8])
			system.running = false
		var pl2: Planet = planets[key]
		while pl2.sites.is_empty() or not pl2.sites[0].is_node_ready():
			await get_tree().process_frame
		system.switch(key)
		system.place()
		var site: Site = pl2.sites[0]
		var anchor: Node3D = site
		if site is WandererSite:
			anchor = (site as WandererSite).engine
		var eye2 := anchor.global_transform * Vector3(float(parts[2]), float(parts[3]), float(parts[4]))
		var at2 := anchor.global_transform * Vector3(float(parts[5]), float(parts[6]), float(parts[7]))
		_view_cam.global_position = eye2
		_view_cam.look_at(at2, anchor.global_basis.y.normalized())
		return
	if parts.size() > 2 and parts[1] == "deco":
		# view:<body>:deco:<kind>[:<loop s>[:<metres>[:<which>]]]: a few
		# metres from one of its plants or rocks of that kind.
		if parts.size() > 3:
			system.t = float(parts[3])
			system.running = false
		var pl: Planet = planets[key]
		var want := int(parts[5]) if parts.size() > 5 else 0
		var seen := 0
		for item in pl._solids:
			if item[0] != parts[2]:
				continue
			if seen < want:
				seen += 1
				continue
			var xf: Transform3D = item[1]
			var up := xf.origin.normalized()
			var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
			var m := float(parts[4]) if parts.size() > 4 else 6.0
			var eye := xf.origin + side * m + up * (m * 0.3 + 1.5)
			_view_cam.global_position = system.world(key) + eye
			_view_cam.look_at(system.world(key) + xf.origin + up * 1.2, up)
			break
		return
	if parts.size() > 5 and parts[1] == "from":
		# view:<body>:from:<landmark>:<landmark>:<height>:<look height>[:<loop s>[:<metres along>]]
		# Standing at one landmark (or some metres along the way from it),
		# looking at another.
		var a := Worlds.place(b, parts[2]).origin
		var z := Worlds.place(b, parts[3]).origin
		if parts.size() > 6:
			system.t = float(parts[6])
			system.running = false
		if parts.size() > 7:
			var d0 := a.normalized().slerp(z.normalized(), float(parts[7]) / maxf(a.distance_to(z), 1.0))
			a = d0 * (b.radius + Worlds.height(key, d0, b.radius))
		var eye0 := a + a.normalized() * float(parts[4])
		_view_cam.global_position = eye0
		_view_cam.look_at(z + z.normalized() * float(parts[5]), eye0.normalized())
		return
	if parts.size() > 8 and parts[1] == "eye":
		# view:<body>:eye:<landmark>:<east>:<north>:<height>:<look east>:<look north>:<look height>[:<loop s>]
		# A standing eye on the ground near a landmark, looking at a point
		# near it, each (east, north) metres along the ground from it.
		var mark := Worlds.place(b, parts[2])
		var gnd := func(e: float, n: float) -> Vector3:
			var d := (mark.origin + mark.basis.x * e - mark.basis.z * n).normalized()
			return d * (b.radius + Worlds.height(key, d, b.radius))
		if parts.size() > 9:
			system.t = float(parts[9])
			system.running = false
		var eye: Vector3 = gnd.call(float(parts[3]), float(parts[4]))
		eye += eye.normalized() * float(parts[5])
		var at: Vector3 = gnd.call(float(parts[6]), float(parts[7]))
		at += at.normalized() * float(parts[8])
		_view_cam.global_position = eye
		_view_cam.look_at(at, eye.normalized())
		return
	if parts.size() > 2 and parts[1] == "jet":
		# view:<body>:jet:<loop s>[:<metres>]: on the ground near the dawn
		# vent blowing hardest then, looking at it.
		system.t = float(parts[2])
		system.running = false
		# The worlds turned to that hour first: the vents blowing are
		# found by where the Lantern is from each.
		system.place()
		var pl3: Planet = planets[key]
		var jets: DawnJets = pl3.get_node_or_null("DawnJets")
		var vent := jets.strongest() if jets else Vector3.ZERO
		if vent == Vector3.ZERO:
			return
		var vup := vent.normalized()
		var side := vup.cross(Vector3.UP if absf(vup.y) < 0.9 else Vector3.RIGHT).normalized()
		var m := float(parts[3]) if parts.size() > 3 else 70.0
		var d0 := vup.rotated(vup.cross(side).normalized(), m / b.radius)
		var eye := d0 * (b.radius + Worlds.height(key, d0, b.radius) + 2.0)
		_view_cam.global_position = system.world(key) + eye
		# A comet's go up out of sight: look up its column.
		_view_cam.look_at(system.world(key) + vent + vup * (30.0 if jets._escapes else 18.0), eye.normalized())
		return
	if parts.size() > 2 and parts[1] == "wreckjet":
		# view:ashfall:wreckjet:<loop s>: from off the Aster's flank,
		# looking at the first of its two dawn vents.
		system.t = float(parts[2])
		system.running = false
		system.place()
		var jw: DawnJets = (planets[key] as Planet).get_node_or_null("DawnJets")
		if jw == null or jw._vents.size() < 2:
			return
		var vent: Vector3 = ((jw._vents[jw._vents.size() - 2] as Array)[0] as Node3D).position
		var wk := Worlds.place(b, "wreck")
		var wup := wk.origin.normalized()
		var flat := vent - wk.origin
		flat = (flat - wup * flat.dot(wup)).normalized()
		# Off the hull's flank, clear of it.
		var at := (wk.origin + wup.cross(flat).normalized() * 30.0 - flat * 6.0).normalized()
		var eye := at * (b.radius + Worlds.height(key, at, b.radius) + 1.7)
		_view_cam.global_position = system.world(key) + eye
		_view_cam.look_at(system.world(key) + vent + wup * 14.0, eye.normalized())
		return
	if parts.size() > 3 and parts[1] == "kestrel":
		# view:<body>:kestrel:<t>:<bearing>[:<metres>[:<pitch>]]: the Kestrel
		# on her deck at Hearth, seen from <bearing> degrees off her nose.
		system.t = float(parts[2]); system.running = false
		system.switch("hearthstone"); system.place()
		var kv: Village = (planets["hearthstone"] as Planet).sites[0]
		# (A view starts no player, so no ship: one for the picture.)
		var ks := ReachShip.new()
		ks.system = system
		add_child(ks)
		ks.reset_to(kv.global_transform * kv.ship_rest)
		ks.freeze = true
		var kx := kv.global_transform * kv.ship_rest
		var kup := kx.basis.y.normalized()
		var nose := (-kx.basis.z).normalized()
		var dist := float(parts[4]) if parts.size() > 4 else 22.0
		var pitch := deg_to_rad(float(parts[5]) if parts.size() > 5 else 12.0)
		var dir := nose.rotated(kup, deg_to_rad(float(parts[3])))
		_view_cam.fov = 40.0
		_view_cam.global_position = kx.origin + (dir * cos(pitch) + kup * sin(pitch)) * dist
		_view_cam.look_at(kx.origin + kup * 0.4, kup)
		return
	if parts.size() > 2 and parts[1] == "bridge":
		# view:ashfall:bridge:<loop s>[:<bearing>]: inside the Aster's bridge,
		# standing at its aft entry, looking forward to the window band
		# (turned <bearing> degrees).
		system.t = float(parts[2])
		system.running = false
		system.switch(key)
		system.place()
		var ashb: AshfallSite = (planets["ashfall"] as Planet).sites[0]
		var bx: Transform3D = ashb.global_transform * ashb.bridge_xf
		var bup := bx.basis.y.normalized()
		var bfw := (-bx.basis.z).normalized().rotated(bup, deg_to_rad(float(parts[3]) if parts.size() > 3 else 0.0))
		_view_cam.fov = 75.0
		_view_cam.global_position = bx * Vector3(0.0, 1.65, -0.9)
		_view_cam.look_at(_view_cam.global_position + bfw - bup * 0.12, bup)
		if parts.size() > 4 and parts[4] == "out":
			# :out: on the ground off her starboard hatch, looking at it.
			_view_cam.global_position = bx * Vector3(9.5, 1.9, -1.2)
			_view_cam.look_at(bx * Vector3(5.2, 0.9, -3.7), bup)
		return
	if parts.size() > 3 and parts[1] == "drone":
		# view:ashfall:drone:<index>:<loop s>[:<metres>]: off one of Rook's
		# drones' front quarter, a little below it, the drone held where it is.
		system.t = float(parts[3])
		system.running = false
		system.switch(key)
		system.place()
		var ashd: AshfallSite = (planets["ashfall"] as Planet).sites[0]
		var dr: HollowDrone = ashd.drones[clampi(int(parts[2]), 0, ashd.drones.size() - 1)]
		dr.set_physics_process(false)
		var dmm := float(parts[4]) if parts.size() > 4 else 4.0
		var du := system.up_at(dr.global_position)
		var dfw: Vector3 = dr._model.global_basis.z
		var dsd := du.cross(dfw).normalized()
		_view_cam.fov = 60.0
		_view_cam.global_position = dr._model.global_position + (dfw * 0.9 + dsd * 0.8 - du * 0.2).normalized() * dmm
		_view_cam.look_at(dr._model.global_position, du)
		return
	if parts.size() > 3 and parts[1] == "pit":
		# view:ashfall:pit:<index>:<loop s>: at an ash pit's edge on the
		# side away from the Lantern, looking down into it.
		system.t = float(parts[3])
		system.running = false
		system.switch(key)
		system.place()
		var ash: AshfallSite = (planets["ashfall"] as Planet).sites[0]
		var pit: AshSink = ash.sinks[clampi(int(parts[2]), 0, ash.sinks.size() - 1)]
		var pu := system.up_at(pit.global_position)
		var tsun := system.world("lantern") - pit.global_position
		var away := -(tsun - pu * tsun.dot(pu)).normalized()
		_view_cam.fov = 70.0
		_view_cam.global_position = pit.global_position + away * (pit.radius + 2.5) + pu * 1.7
		_view_cam.look_at(pit.global_position + pu * 0.3, pu)
		return
	if parts.size() > 5 and parts[1] == "look":
		# view:<body>:look:<place>:<bearing>:<pitch>[:<loop s>]: standing at
		# a named place, turned <bearing> degrees from its own forward and
		# tipped <pitch> degrees up.
		if parts.size() > 5:
			system.t = float(parts[5])
			system.running = false
		system.switch(key)
		system.place()
		# <bearing> may be "sun" (toward the Lantern, or "sun<degrees>" from
		# it), and <place> may end
		# in ~<metres>: stand that far back from it along the ground (less
		# than 0: that far ahead).
		var pll: Planet = planets[key]
		var pn := parts[2].get_slice("~", 0)
		var back := float(parts[2].get_slice("~", 1)) if "~" in parts[2] else 0.0
		var xf := pll.global_transform * Worlds.place(b, pn)
		var upl := xf.basis.y.normalized()
		var ahead := (-xf.basis.z).normalized()
		if parts[3].begins_with("sun"):
			var ts := system.world("lantern") - xf.origin
			ahead = (ts - upl * ts.dot(upl)).normalized().rotated(upl, deg_to_rad(float(parts[3].trim_prefix("sun"))))
		else:
			ahead = ahead.rotated(upl, deg_to_rad(float(parts[3])))
		if back != 0.0:
			var c := pll.global_position
			var dl := (xf.origin - c).normalized().rotated(upl.cross(ahead).normalized(), -back / b.radius)
			var local := pll.global_transform.basis.inverse() * dl
			upl = dl
			ahead = (ahead - upl * ahead.dot(upl)).normalized()
			xf.origin = c + dl * (b.radius + Worlds.height(key, local.normalized(), b.radius))
		_view_cam.fov = 70.0
		_view_cam.global_position = xf.origin + upl * 1.7
		_view_cam.look_at(_view_cam.global_position + ahead + upl * tan(deg_to_rad(float(parts[4]))), upl)
		return
	if parts.size() > 3 and parts[1] == "bow":
		# view:<body>:bow:<place>:<loop s>[:run]: standing at a named place,
		# looking away from the Lantern, framed for the rainbow (with run,
		# the clock goes on: to see one come and go).
		system.t = float(parts[3])
		system.running = parts.size() > 4 and parts[4] == "run"
		system.switch(key)
		system.place()
		var plb: Planet = planets[key]
		var at := plb.global_transform * Worlds.place(b, parts[2]).origin
		var upb := (at - plb.global_position).normalized()
		var away := (at - system.world("lantern")).normalized()
		var flat := (away - upb * away.dot(upb)).normalized()
		var e := rad_to_deg(asin(clampf(upb.dot(-away), -1.0, 1.0)))
		_view_cam.fov = 75.0
		_view_cam.global_position = at + upb * 1.7
		_view_cam.look_at(_view_cam.global_position + flat + upb * tan(deg_to_rad(clampf((42.0 - e) * 0.5, 4.0, 30.0))), upb)
		return
	if parts.size() > 2 and parts[1] == "dawn":
		# view:<body>:dawn:<loop s>[:<metres>[:<degrees>]]: from space over
		# the line between night and day, the world half lit.
		system.t = float(parts[2])
		system.running = false
		system.focus = null
		system.place()
		var sdir := (system.world("lantern") - system.world(key)).normalized()
		var across := sdir.cross(Vector3.UP).normalized()
		var m := float(parts[3]) if parts.size() > 3 else b.radius * 4.5
		var turn := deg_to_rad(float(parts[4])) if parts.size() > 4 else 0.0
		var from := across.rotated(sdir, turn) * m + Vector3.UP * m * 0.25 - sdir * m * 0.2
		_view_cam.global_position = system.world(key) + from
		_view_cam.look_at(system.world(key), Vector3.UP)
		for p in planets.values():
			(p as Planet).light(system.world("lantern"), 1.0)
		return
	if parts.size() > 2 and parts[1] == "orbit":
		# view:<body>:orbit:<loop s>: side-on to the Lantern (a comet's tail
		# in profile), at that moment.
		system.t = float(parts[2])
		system.running = false
		# A camera this far out would switch the frame under itself: hold it.
		system.focus = null
		system.place()
		var star := system.world("lantern") - system.world(key)
		var side := star.normalized().cross(Vector3.UP).normalized()
		var cpos := system.world(key) + side * 2600.0 - star.normalized() * 900.0 + Vector3.UP * 300.0
		_view_cam.global_position = cpos
		_view_cam.look_at(system.world(key) - star.normalized() * 900.0, Vector3.UP)
		for p in planets.values():
			(p as Planet).light(system.world("lantern"), 1.0)
		return
	if parts.size() > 1 and parts[1] == "sky":
		# Standing in the village, looking up: what the night does.
		var v := Worlds.place(b, "village")
		var vup := v.basis.y
		_view_cam.global_position = v.origin + vup * 2.0
		_view_cam.look_at(v.origin + vup * 2.0 + (v.basis.z + vup * 1.5).normalized(), vup)
		return
	if parts.size() > 1:
		# view:<body>:surface (its first landmark) or view:<body>:<landmark>,
		# then :top (from overhead), :<metres> away along the ground, and
		# :<degrees> round it.
		var marks := Worlds.landmarks(key)
		var name: String = marks.keys()[0] if parts[1] == "surface" else parts[1]
		var xf := Worlds.place(b, name)
		if parts.size() > 2 and parts[2] == "in":
			# Inside a building at the landmark: from near its door, looking in.
			var door := xf.origin + xf.basis.y * 2.2
			var to_c := (Worlds.place(b, "village").origin - xf.origin)
			to_c = (to_c - xf.basis.y * to_c.dot(xf.basis.y)).normalized()
			_view_cam.global_position = door + to_c * 6.0
			_view_cam.look_at(xf.origin + xf.basis.y * 1.6, xf.basis.y)
		elif parts.size() > 2 and parts[2] == "top":
			_view_cam.global_position = xf.origin + xf.basis.y * 75.0 + xf.basis.z * 20.0
			_view_cam.look_at(xf.origin, -xf.basis.z)
		else:
			var dist := float(parts[2]) if parts.size() > 2 else 30.0
			var turn := deg_to_rad(float(parts[3])) if parts.size() > 3 else 0.0
			var off := xf.basis.z.rotated(xf.basis.y, turn) * dist
			_view_cam.global_position = xf.origin + xf.basis.y * 1.7 + off
			_view_cam.look_at(xf.origin + xf.basis.y * 4.0, xf.basis.y)
	else:
		# From the lit side, the Lantern behind the camera's shoulder.
		var star := system.world("lantern")
		var toward := (star - Vector3.ZERO).normalized()
		var side := toward.cross(Vector3.UP).normalized()
		_view_cam.global_position = (toward * 0.75 + side * 0.55 + Vector3.UP * 0.3).normalized() * b.radius * 3.6
		_view_cam.look_at(Vector3.ZERO, Vector3.UP)
