extends Node
## The game's spine: scene changes behind a fade, settings, music, progress,
## and the handoff to Act One on periapsiszero.dev.

const SETTINGS := "user://settings.cfg"
const PROGRESS_FILE := "user://progress.cfg"
## Automated runs (they pass --result) keep their own save, so a check never
## touches a player's progress on the same machine.
var PROGRESS := "user://progress-test.cfg" if "--result" in OS.get_cmdline_user_args() else PROGRESS_FILE
const ACT_ONE := "https://periapsiszero.dev/#game"
const SCENES := {
	"title": "res://scenes/title.tscn",
	"wren": "res://scenes/wren.tscn",
	"lasthouse": "res://scenes/lasthouse.tscn",
	"slope": "res://scenes/slope.tscn",
	"intro": "res://scenes/prologue_intro.tscn",
	"corridor": "res://scenes/prologue_corridor.tscn",
	"bridge": "res://scenes/prologue_bridge.tscn",
	"hangar": "res://scenes/prologue_hangar.tscn",
	"flight": "res://scenes/prologue_flight.tscn",
	"arrival": "res://scenes/prologue_arrival.tscn",
	"hearth": "res://scenes/act1_hearth.tscn",
	"hearth_bay": "res://scenes/act1_bay.tscn",
	"test_flight": "res://scenes/act1_test_flight.tscn",
	"blackbox": "res://scenes/act1_blackbox.tscn",
	"descent": "res://scenes/act1_descent.tscn",
	"act1_end": "res://scenes/act1_end.tscn",
	"lowdeck": "res://scenes/act2_lowdeck.tscn",
	"rim": "res://scenes/act2_rim.tscn",
	"reach": "res://scenes/reach.tscn",
	"home": "res://scenes/home.tscn",
}

var settings := {"music": 0.6, "sfx": 0.8, "mouse": 1.0, "invert": false, "cinematic": false, "tier_web": -1, "tier_desktop": -1, "tier_lite": -1, "echoes": true,
	# Comfort and reading: camera shake 0 to 1, interface and text size, and
	# the film's grain and vignette.
	"shake": 1.0, "text": 1.0, "film": false,
	# Rebound keys: action -> physical keycode (Controls, in Settings).
	"keys": {}}
var _music: AudioStreamPlayer
var _busy := false
## A chapter's starting beat, from a test link or `-- --beat`.
var beat := ""
## A chapter the address asks for, read before the first scene is made, so
## the title does not build its Reach backdrop only to throw it away.
var start_scene := ""

## Keys, defined here rather than in project.godot so they read as a list.
## Flight matches the web game: W/S thrust, A/D strafe, Q/E roll, mouse aims.
const KEYS := {
	"forward": [KEY_W], "back": [KEY_S],
	"left": [KEY_A], "right": [KEY_D],
	"look_up": [KEY_UP], "look_down": [KEY_DOWN], "look_left": [KEY_LEFT], "look_right": [KEY_RIGHT],
	"roll_left": [KEY_Q], "roll_right": [KEY_E],
	"up": [KEY_SPACE], "down": [KEY_C],
	"interact": [KEY_E], "boost": [KEY_SHIFT], "light": [KEY_F], "descend": [KEY_SHIFT],
	"match": [KEY_F], "view": [KEY_V], "assist": [KEY_R], "log": [KEY_L], "map": [KEY_M],
	"fire": [KEY_K], "pause": [KEY_ESCAPE, KEY_P], "skip": [KEY_ENTER],
	"crouch": [KEY_C, KEY_CTRL], "jump": [KEY_SPACE],
	"lock": [KEY_T], "missile": [KEY_R], "warp": [KEY_G],
}

## The same actions on a gamepad (Godot's standard layout: A, B, X, Y as on
## an Xbox pad). Sticks are [axis, sign]; buttons are ints.
const PAD := {
	"forward": [[JOY_AXIS_LEFT_Y, -1]], "back": [[JOY_AXIS_LEFT_Y, 1]],
	"left": [[JOY_AXIS_LEFT_X, -1]], "right": [[JOY_AXIS_LEFT_X, 1]],
	"look_up": [[JOY_AXIS_RIGHT_Y, -1]], "look_down": [[JOY_AXIS_RIGHT_Y, 1]],
	"look_left": [[JOY_AXIS_RIGHT_X, -1]], "look_right": [[JOY_AXIS_RIGHT_X, 1]],
	"up": [JOY_BUTTON_A], "jump": [JOY_BUTTON_A], "descend": [[JOY_AXIS_TRIGGER_LEFT, 1]],
	"boost": [JOY_BUTTON_LEFT_STICK], "crouch": [JOY_BUTTON_B], "down": [JOY_BUTTON_B],
	"interact": [JOY_BUTTON_X], "light": [JOY_BUTTON_Y], "skip": [JOY_BUTTON_B],
	"roll_left": [JOY_BUTTON_LEFT_SHOULDER], "roll_right": [JOY_BUTTON_RIGHT_SHOULDER],
	"pause": [JOY_BUTTON_START], "map": [JOY_BUTTON_BACK], "log": [JOY_BUTTON_DPAD_UP],
	"warp": [JOY_BUTTON_DPAD_RIGHT], "lock": [JOY_BUTTON_DPAD_LEFT], "view": [JOY_BUTTON_DPAD_DOWN],
	"match": [JOY_BUTTON_RIGHT_STICK], "assist": [JOY_BUTTON_Y],
	"fire": [[JOY_AXIS_TRIGGER_RIGHT, 1]],
}
## What the Controls screen lets a player rebind, in its order, with names.
const REBIND := [["forward", "Forward"], ["back", "Back"], ["left", "Left"], ["right", "Right"],
	["jump", "Jump / climb"], ["boost", "Run"], ["interact", "Talk, use, read"], ["light", "Flashlight"],
	["descend", "Ship: descend"], ["roll_left", "Roll left"], ["roll_right", "Roll right"],
	["map", "Map"], ["log", "Ship's log"], ["warp", "Autopilot"], ["lock", "Lock target"],
	["match", "Match speed"], ["view", "Ship: view"], ["assist", "Ship: flight assist"]]

## The key on an action now (its first keyboard key), as a name.
func key_name(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return "-"

## Put `key` on `action` in place of its keyboard keys; saved.
func rebind(action: String, key: Key) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	var k := InputEventKey.new()
	k.physical_keycode = key
	InputMap.action_add_event(action, k)
	var keys: Dictionary = settings.keys.duplicate()
	keys[action] = int(key)
	settings.keys = keys
	apply_settings()

## Every key back as it shipped.
func reset_keys() -> void:
	settings.keys = {}
	for action in REBIND:
		var a: String = action[0]
		for e in InputMap.action_get_events(a):
			if e is InputEventKey:
				InputMap.action_erase_event(a, e)
		for k in KEYS[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	apply_settings()

## The mouse belongs to the game whenever something that steers by it is
## active (the walking pilot, the ship: group "mouse_look", `wants_mouse()`)
## and the game is not paused. The cursor shows only in menus. On the
## desktop it is captured again at once; a browser needs a click for that,
## so the HUD asks for one.
func _process(_dt: float) -> void:
	_adapt(_dt)
	var want := false
	if not get_tree().paused and not _busy:
		for n in get_tree().get_nodes_in_group("mouse_look"):
			if n.is_inside_tree() and n.wants_mouse():
				want = true
				break
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if want and not captured and not on_web():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		captured = true
	elif not want and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		captured = false
	# In a cutscene, no cursor over the picture.
	if not want and not captured and not get_tree().paused:
		var hide := Hud.cinematic
		if hide and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		elif not hide and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Hud.click_hint(want and not captured)

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		for n in get_tree().get_nodes_in_group("mouse_look"):
			if n.is_inside_tree() and n.wants_mouse():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in KEYS:
		InputMap.add_action(action)
		for k in KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", click)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("missile", right)
	for action in PAD:
		for p in PAD[action]:
			if p is Array:
				var ax := InputEventJoypadMotion.new()
				ax.axis = p[0]
				ax.axis_value = float(p[1])
				InputMap.action_add_event(action, ax)
			else:
				var b := InputEventJoypadButton.new()
				b.button_index = p
				InputMap.action_add_event(action, b)
		InputMap.action_set_deadzone(action, 0.2)
	var c := ConfigFile.new()
	if c.load(SETTINGS) == OK:
		for k in settings:
			settings[k] = c.get_value("s", k, settings[k])
	_music = AudioStreamPlayer.new()
	var m: AudioStream = load("res://assets/audio/monume-space-ambient.mp3")
	if m is AudioStreamMP3:
		m.loop = true
	_music.stream = m
	add_child(_music)
	apply_settings()
	if lite():
		_web_quality()
	else:
		_desktop_quality()
	# The light renderer on a desktop is a weak PC: no faster than it needs.
	if lite() and not on_web():
		Engine.max_fps = 60
	get_tree().node_added.connect(_tune)
	_later_start()
	var q := str(JavaScriptBridge.eval("location.search", true)) if on_web() else ""
	if q.contains("costs") or "--cpucosts" in OS.get_cmdline_user_args():
		var probe := CostProbe.new()
		probe.cpu = q.contains("cpucosts") or "--cpucosts" in OS.get_cmdline_user_args()
		add_child(probe)
	# A link straight to a chapter, for testing: /play/#flight, #flight/strike.
	# Read before the first frame: the title's backdrop is the whole Reach,
	# and building it only to change scene is the slowest part of getting
	# into the game on a small machine.
	if on_web():
		var hash := str(JavaScriptBridge.eval("location.hash", true)).trim_prefix("#")
		var parts := hash.split("/")
		if SCENES.has(parts[0]) and parts[0] != "title":
			beat = parts[1] if parts.size() > 1 else ""
			start_scene = parts[0]
	await get_tree().process_frame
	if start_scene != "":
		go(start_scene)
		return
	# Whatever scene the game opened on fades up from black.
	var title := get_tree().current_scene and get_tree().current_scene.scene_file_path == SCENES.title
	Hud.fade_in(2.0 if title else 0.6)

## The browser draws on whatever the visitor has, often a laptop's
## integrated GPU at twice the screen's pixels: no MSAA, hard shadows from a
## smaller map, and the 3D drawn at a resolution that follows the frame
## rate (the 2D overlay stays sharp).
var _res := 1.0
## A slow backdrop behind a menu (the title) renders at a fraction of the
## 3D resolution: it drifts, nobody inspects it, and the menu is drawn sharp
## over it at full size.
var backdrop_k := 1.0:
	set(v):
		backdrop_k = v
		if is_inside_tree():
			get_viewport().scaling_3d_scale = _res * _hidpi_k() * backdrop_k
var _pinned := false
## Set when this machine cannot hold the frame rate even at the lowest
## resolution: global illumination goes, in this scene and every later one.
var _gi_off := false
var _strain := 0
var _fps_t := 0.0
var _fps_n := 0
## The worst frame since the last report, and how many have been long enough
## to be felt (the browser's own shader compiles, a scene built): for
## judging smoothness rather than an average.
var _worst_ms := 0.0
var _hitches := 0

func _web_quality() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_start_tier()

## The desktop: a retina laptop's window is four times the pixels of
## 1080p, so the 3D is drawn nearer 1080p and upscaled with FSR 2 (which also
## does the antialiasing), its resolution following the frame rate. Global
## illumination at half resolution, lighter fog volumes and ambient
## occlusion: most of the look at a fraction of the cost.
func _desktop_quality() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	# FSR 2 is temporal: fine detail (grass, leaves, far rock) holds still
	# instead of crawling, and it is the antialiasing too.
	# Cinematic: FSR 2. Otherwise FSR 1 with Godot's temporal antialiasing,
	# which holds fine detail nearly as still for less than half the cost.
	if settings.cinematic:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.use_taa = not "--notaa" in OS.get_cmdline_user_args()
	RenderingServer.gi_set_use_half_resolution(true)
	RenderingServer.environment_set_volumetric_fog_volume_size(96, 48)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_32)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_30_FRAMES)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES)
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	_start_tier()

## Every environment that enters the game is trimmed of what costs most for
## least: screen-space indirect light and reflections.
func _tune(n: Node) -> void:
	var spec: Array = _tiers()[tier]
	if n is DirectionalLight3D:
		if not n.has_meta("shadow_wanted"):
			n.set_meta("shadow_wanted", (n as DirectionalLight3D).shadow_enabled)
		(n as DirectionalLight3D).shadow_enabled = bool(n.get_meta("shadow_wanted")) and spec[1]
	if n is WorldEnvironment and (n as WorldEnvironment).environment:
		var env := (n as WorldEnvironment).environment
		if not env.has_meta("glow_wanted"):
			env.set_meta("glow_wanted", env.glow_enabled)
		env.glow_enabled = bool(env.get_meta("glow_wanted")) and spec[2]
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.sdfgi_cascades = mini(env.sdfgi_cascades, 4)
		# Global illumination is the cinematic setting; without it the
		# ambient light makes up the bounce (as the browser build does).
		if env.sdfgi_enabled and (_gi_off or not settings.cinematic):
			env.sdfgi_enabled = false
			env.ambient_light_energy *= 2.0
		if not settings.cinematic and not on_web():
			env.ssao_enabled = false
		# Volumetric fog is cinematic too; plain depth haze stands in for it.
		if env.volumetric_fog_enabled and not settings.cinematic:
			env.volumetric_fog_enabled = false
			if not env.fog_enabled:
				env.fog_enabled = true
				env.fog_light_color = Color(0.55, 0.58, 0.66)
				env.fog_density = 0.006
				env.fog_sky_affect = 0.0
		# For measuring what each effect costs.
		var args := OS.get_cmdline_user_args()
		if "--nogi" in args:
			env.sdfgi_enabled = false
		if "--nofog" in args:
			env.volumetric_fog_enabled = false
		if "--noao" in args:
			env.ssao_enabled = false
	# A shadowed point light renders its room six times over: only the
	# Sun casts shadows unless lighting is cinematic.
	if n is OmniLight3D and not settings.cinematic:
		(n as OmniLight3D).shadow_enabled = false
	if "--noshadow" in OS.get_cmdline_user_args() and n is Light3D:
		(n as Light3D).shadow_enabled = false

## Quality tiers, stepped through slowly so the picture never churns: a
## tier goes down after a few seconds below the floor frame rate and up only
## after ten smooth seconds, with a long wait between changes (changing the
## render size reallocates the frame's buffers: done every second it is
## itself the stutter, and in a browser can flash a frame of garbage). A
## tier that has failed twice is not tried again; the tier reached is
## remembered for this machine. Lower tiers also drop shadows, bloom and
## the heavier effects (see `fx_low`).
# Steps down cost resolution first; shadows go only at the last two and the
# glow never does (a whole-screen change mid-play reads as a flash).
# Each tier: [3D resolution, sun shadows, glow, mesh detail threshold (how
# soon models drop to their coarser forms: 1 is the importer's own), share
# of the scattered detail drawn (grass, plants, rocks, rain, mist)]. The
# lowest tiers cut the scene itself, not only the pixels: on a built-in
# chip the triangles and draw calls are what is left once the resolution
# is down.
# The last web tier is the floor for a Chromebook or software drawing: a
# small picture scaled up, no bloom (a whole-screen pass a weak chip pays
# for twice), coarse models and a fifth of the scattered detail. Weak
# machines start there, so there is no flash of bloom going.
const TIERS_WEB := [[1.0, true, true, 1.0, 1.0], [0.85, true, true, 1.5, 0.85], [0.72, true, true, 2.5, 0.65], [0.6, false, true, 4.0, 0.45], [0.5, false, true, 6.0, 0.3], [0.4, false, false, 8.0, 0.2]]
const TIERS_DESKTOP := [[1.0, true, true, 1.0, 1.0], [0.85, true, true, 1.3, 0.9], [0.72, true, true, 2.0, 0.75], [0.6, true, true, 3.0, 0.55], [0.5, false, true, 5.0, 0.4]]
var tier := 0
var _floor_tier := 0
var _fails := {}
var _low_t := 0.0
var _crawl_t := 0.0
var _high_t := 0.0
var _cool := 0.0

func _tiers() -> Array:
	return TIERS_WEB if lite() else TIERS_DESKTOP

## Effects keep to the essentials on the lower tiers.
func fx_low() -> bool:
	return tier >= (2 if lite() else 3)

## Where the tier reached is remembered: per renderer.
func _tier_key() -> String:
	return "tier_web" if on_web() else ("tier_lite" if lite() else "tier_desktop")

func _on_resize() -> void:
	if not _pinned:
		get_viewport().scaling_3d_scale = _res * _hidpi_k() * backdrop_k
		if lite() and tier == 0:
			get_viewport().msaa_3d = Viewport.MSAA_2X if _hidpi_k() < 0.95 else Viewport.MSAA_4X

## In the browser the page is drawn at the screen's own pixels (so text is
## sharp on a Retina screen); the 3D is drawn at about the pixel count it
## always was, and scaled up, so sharp words cost no frame rate.
func _hidpi_k() -> float:
	if not on_web():
		return 1.0
	var vp := get_viewport()
	var px := float(vp.size.x * vp.size.y)
	return clampf(sqrt(2_300_000.0 / maxf(px, 1.0)), 0.5, 1.0)

func _start_tier() -> void:
	var a := OS.get_cmdline_user_args().find("--res")
	if a >= 0:
		_pinned = true
		_res = float(OS.get_cmdline_user_args()[a + 1])
		get_viewport().scaling_3d_scale = _res * _hidpi_k() * backdrop_k
		return
	var key := _tier_key()
	var vp := get_viewport()
	if on_web() and not vp.size_changed.is_connected(_on_resize):
		vp.size_changed.connect(_on_resize)
	var px := float(vp.size.x * vp.size.y) * _hidpi_k() * _hidpi_k()
	var guess := 1 if px > 2_400_000.0 else 0
	# The browser's graphics: a built-in chip (Intel, AMD's APUs) starts two
	# notches down, software drawing at the bottom; climbing back after
	# thirty smooth seconds costs a hitch, starting too high costs minutes
	# of slideshow first.
	if on_web():
		var gpu := web_gpu().to_lower()
		# A Chromebook, a phone or a tablet: memory and graphics shared and
		# small. Start at the lightest; it climbs if the machine copes.
		var ua := str(JavaScriptBridge.eval("navigator.userAgent", true)).to_lower()
		if "cros" in ua or "android" in ua or "iphone" in ua or "ipad" in ua or "mali" in gpu or "adreno" in gpu or "powervr" in gpu:
			guess = _tiers().size() - 1
		if "swiftshader" in gpu or "llvmpipe" in gpu or "basic render" in gpu or "software" in gpu:
			guess = _tiers().size() - 1
		elif "intel" in gpu or "uhd" in gpu or "iris" in gpu or "radeon(tm) graphics" in gpu or "vega" in gpu or "mali" in gpu or "adreno" in gpu:
			guess = maxi(guess, 2)
	elif _integrated(RenderingServer.get_video_adapter_name().to_lower()):
		# The desktop build on a built-in chip: start two notches down too.
		guess = maxi(guess, 2)
	var saved := int(settings.get(key, -1))
	# For measuring a tier: `-- --tier N` holds it there.
	var forced := OS.get_cmdline_user_args().find("--tier")
	if forced >= 0:
		_pinned = true
		set_tier(int(OS.get_cmdline_user_args()[forced + 1]))
		return
	set_tier(saved if saved >= 0 else guess)
	if on_web():
		JavaScriptBridge.eval("window.pzGpu=%s;window.pzStartTier=%d;window.pzGuess=%d" % [JSON.stringify(web_gpu()), tier, guess], true)

## A graphics chip built into the processor (shares its memory and power).
static func _integrated(gpu: String) -> bool:
	return "intel" in gpu or "uhd" in gpu or "iris" in gpu or "radeon(tm) graphics" in gpu or "vega" in gpu or "mali" in gpu or "adreno" in gpu

## The browser's graphics chip. WebGL reports "WebKit WebGL" to the
## engine; the chip's real name has to be asked for through the debug
## extension (Chrome, Edge and Firefox still answer).
var _web_gpu := ""
func web_gpu() -> String:
	if _web_gpu == "" and on_web():
		var r = JavaScriptBridge.eval("(()=>{try{if(window.pzGpu)return String(window.pzGpu);const c=document.createElement('canvas');const g=c.getContext('webgl2')||c.getContext('webgl');if(!g)return '';const e=g.getExtension('WEBGL_debug_renderer_info');return String(e?g.getParameter(e.UNMASKED_RENDERER_WEBGL):g.getParameter(g.RENDERER))}catch(x){return ''}})()", true)
		_web_gpu = str(r) if r != null else ""
		if _web_gpu == "":
			_web_gpu = RenderingServer.get_video_adapter_name()
	return _web_gpu

func set_tier(t: int) -> void:
	tier = clampi(t, 0, _tiers().size() - 1)
	var spec: Array = _tiers()[tier]
	_res = spec[0]
	get_viewport().scaling_3d_scale = _res * _hidpi_k() * backdrop_k
	get_viewport().mesh_lod_threshold = spec[3]
	# The two lightest browser tiers are slow machines: there, physics steps
	# thirty times a second, not sixty (drawn frames are interpolated
	# between steps). A frame running late at sixty owed two or three steps,
	# which made the next frame later still: 9 to 34 ms of physics a frame on
	# a throttled Chromebook.
	if on_web():
		Engine.physics_ticks_per_second = 30 if tier >= _tiers().size() - 2 else 60
		Engine.max_physics_steps_per_frame = 3 if tier >= _tiers().size() - 2 else 8
	# Edges: without antialiasing every rail, roof line and branch stairs
	# and crawls (it read as "choppy"). MSAA in the browser on the top two
	# tiers, where the GPU has room for it; none below, where it has not.
	if lite():
		# (A Retina screen's pixels are small enough that 2x reads as 4x,
		# for half the cost: 1.75 ms of a hall's 11 at 2560 x 1664.)
		var dense := _hidpi_k() < 0.95
		get_viewport().msaa_3d = (Viewport.MSAA_2X if dense else Viewport.MSAA_4X) if tier == 0 else (Viewport.MSAA_2X if tier == 1 else Viewport.MSAA_DISABLED)
	for mi in get_tree().get_nodes_in_group("pz_detail"):
		_thin(mi as MultiMeshInstance3D)
	for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		_tune(n)
	for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		_tune(n)

## Scattered detail (a field of grass, a chunk of plants, the rain): drawn
## in full on the top tier, thinned on the lower ones. Its instances are
## laid at random, so drawing the first part of them thins it evenly.
func detail(mi: MultiMeshInstance3D) -> void:
	if mi == null or mi.multimesh == null:
		return
	mi.set_meta("pz_full", mi.multimesh.instance_count)
	mi.add_to_group("pz_detail")
	_thin(mi)

## The share of scattered detail the current tier draws.
func detail_share() -> float:
	return float(_tiers()[tier][4])

func _thin(mi: MultiMeshInstance3D) -> void:
	if not is_instance_valid(mi) or mi.multimesh == null:
		return
	var full := int(mi.get_meta("pz_full", mi.multimesh.instance_count))
	mi.multimesh.visible_instance_count = -1 if detail_share() >= 0.999 else maxi(1, int(full * detail_share()))

## Held while a film plays: a tier step is itself a hitch, and the film's
## heaviest seconds should not decide the game's quality.
var hold_tier := false

## Even frames. A 120 Hz screen (most new laptops) asks for 120 frames a
## second; a scene that manages 70 to 100 then lands frames on uneven
## vsyncs, which reads as stutter however high the average. Where the
## screen is faster than 60 and the game does not keep up with it, the web
## build holds a steady 60 (every other refresh) instead. Physics is
## interpolated, so 60 drawn frames move as smoothly as they can.
var _pace_t := 0.0
var _paced := false
func _pace(fps: float, span: float) -> void:
	if not on_web() or _paced or _busy or "--nopace" in OS.get_cmdline_user_args():
		return
	# (Measuring uncapped: `?nopace` in the address.)
	if _pace_t == 0.0 and str(JavaScriptBridge.eval("location.search", true)).contains("nopace"):
		_paced = true
		return
	_pace_t = _pace_t + span if fps > 63.0 and fps < 112.0 else 0.0
	if _pace_t >= 2.0:
		_paced = true
		Engine.max_fps = 60
		JavaScriptBridge.eval("window.pzPaced=true", true)

var _longframes := -1

func _adapt(dt: float) -> void:
	if _longframes < 0:
		_longframes = 1 if "--longframes" in OS.get_cmdline_user_args() or (on_web() and str(JavaScriptBridge.eval("location.search", true)).contains("longframes")) else 0
	if dt > 0.05 and _longframes == 1:
		var r := get_tree().get_first_node_in_group("reach_root")
		print("LONGFRAME %d ms at %d ms, loop t %.1f" % [int(dt * 1000.0), Time.get_ticks_msec(), r.system.t if r and r.get("system") else -1.0])
	if _busy or get_tree().paused or _pinned:
		_fps_t = 0.0
		_fps_n = 0
		return
	_fps_t += dt
	_fps_n += 1
	_worst_ms = maxf(_worst_ms, dt * 1000.0)
	if dt > 0.05:
		_hitches += 1
	if _fps_t < 0.5:
		return
	var fps := _fps_n / _fps_t
	var span := _fps_t
	_fps_t = 0.0
	_fps_n = 0
	# The page can read the frame rate and what it costs (scripts/godot-webshot.mjs).
	# Draw calls and primitives say whether a stutter is the scene's geometry;
	# the two times say whether it is the scripts.
	if on_web():
		JavaScriptBridge.eval("window.pzFps=%d;window.pzTier=%d;window.pzPerf={dc:%d,pr:%d,ob:%d,tp:%d,tq:%d,vm:%d,worst:%d,hitches:%d}" % [roundi(fps), tier,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
			int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
			int(_worst_ms), _hitches], true)
		_worst_ms = 0.0
		_hitches = 0
	_pace(fps, span)
	if hold_tier:
		_low_t = 0.0
		_high_t = 0.0
		_crawl_t = 0.0
		return
	_cool -= span
	# Smooth is the point (a flight game at 35 fps reads as lag), so the
	# floor is high. On a 60 Hz screen anything short of 60 lands frames on
	# uneven refreshes: at 50 every fifth one is shown twice, which reads as
	# lag ("a bit laggy", 2026-12-19, when the floor was 46 and a machine at
	# 47 to 57 kept its quality and its judder). Under 54 for three seconds
	# steps the quality down.
	var floor_fps := 54.0
	_low_t = _low_t + span if fps < floor_fps else 0.0
	_high_t = _high_t + span if fps > 57.0 else 0.0
	# A real crawl on the web (not a load): straight to the lightest, rather
	# than half a minute a step while the game is unplayable.
	_crawl_t = _crawl_t + span if fps < 20.0 and not _busy and lite() else 0.0
	if _crawl_t >= 4.0 and tier < _tiers().size() - 1:
		set_tier(_tiers().size() - 1)
		settings[_tier_key()] = tier
		apply_settings()
		_crawl_t = 0.0
		_low_t = 0.0
		_cool = 20.0
	# Three seconds under the floor is a slideshow, not a moment: relieve it
	# then, and not again for twelve (each step is itself a hitch, so steps
	# must be rare; at twenty a slow machine took 80 s to reach a steady 60,
	# and the step it lands on is kept for the next start), and only climb
	# back after thirty smooth ones.
	if _low_t >= 3.0 and _cool <= 0.0 and tier < _tiers().size() - 1:
		_fails[tier] = int(_fails.get(tier, 0)) + 1
		if _fails[tier] >= 2:
			_floor_tier = maxi(_floor_tier, tier + 1)
		set_tier(tier + 1)
		settings[_tier_key()] = tier
		apply_settings()
		_low_t = 0.0
		_cool = 12.0
	elif _high_t >= 30.0 and tier > _floor_tier and _cool <= 0.0:
		set_tier(tier - 1)
		_high_t = 0.0
		_cool = 25.0
	# Still struggling on the full renderer's lowest tier: this PC wants the
	# light renderer (Updater), from the next start.
	if not lite() and tier == _tiers().size() - 1 and _low_t >= 6.0 and Graphics.request_light("frame rate"):
		Hud.prompt("This PC is struggling. The game switches to performance graphics the next time you start it (Settings, Graphics).", 9.0)
	# Global illumination goes before anything else on a struggling desktop.
	if not on_web() and not _gi_off and _low_t >= 2.0:
		_gi_off = true
		for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = (we as WorldEnvironment).environment
			if env and env.sdfgi_enabled:
				env.sdfgi_enabled = false
				env.ambient_light_energy *= 2.0

## Forward+ on desktop; the browser runs the Compatibility renderer, which has
## no SDFGI, volumetric fog or screen-space effects. Scenes ask this.
func high_quality() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"

## The light renderer, in the browser or on a weak PC: the browser's tiers
## and quality settings, and the scenes' lighter content.
func lite() -> bool:
	return not high_quality()

func on_web() -> bool:
	return OS.has_feature("web")

## The web game comes in two packs (scripts/godot-split-pack.mjs): the first
## holds the title and Home, all the first minutes load; the rest streams in
## from the first frame while you are at Home, and any other scene waits for
## it (with how far it has got) if it has not come yet. Desktop: one pack.
const LATER_MARK := "res://later_pack.cfg"
var _later_file := ""
var later_ready := true
var _later_req: HTTPRequest
var _later_size := 1
var _later_url := ""
var _later_tries := 0

func _later_start() -> void:
	if not on_web() or not FileAccess.file_exists(LATER_MARK):
		return
	var cfg := ConfigFile.new()
	if cfg.load(LATER_MARK) != OK:
		return
	later_ready = false
	var name := str(cfg.get_value("pack", "file", "later.pck"))
	var bytes := int(cfg.get_value("pack", "bytes", 0))
	_later_size = maxi(bytes, 1)
	# Kept in the browser's storage: a second visit to the same build mounts
	# it at once. Another build's copy is deleted.
	_later_file = "user://" + name
	var kept := DirAccess.open("user://")
	if kept:
		for f in kept.get_files():
			if f.begins_with("later-") and f.ends_with(".pck") and f != name:
				kept.remove(f)
	var have := FileAccess.open(_later_file, FileAccess.READ)
	if have and have.get_length() == bytes and bytes > 0:
		have.close()
		if ProjectSettings.load_resource_pack(_later_file, false):
			later_ready = true
			return
	var href := str(JavaScriptBridge.eval("location.href.split('#')[0].split('?')[0]", true))
	_later_url = href.substr(0, href.rfind("/") + 1) + name
	# The page fetches it (game/web/shell.html), at the network's speed.
	if str(JavaScriptBridge.eval("typeof window.pzFetchLater", true)) == "function":
		_later_by_page()
		return
	_later_req = HTTPRequest.new()
	# The browser has already undone the site's gzip; Godot undoing it again
	# failed every time (result 8), and the Reach waited for ever.
	_later_req.accept_gzip = false
	# (Into memory, then written: on the web a download_file reported
	# success and wrote nothing.)
	_later_req.download_chunk_size = 1 << 20
	add_child(_later_req)
	_later_req.request_completed.connect(_later_done)
	_later_req.request(_later_url)

func _later_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var whole := result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.size() == _later_size
	if whole:
		var f := FileAccess.open(_later_file, FileAccess.WRITE)
		if f:
			f.store_buffer(body)
			f.close()
	body = PackedByteArray()
	if whole and ProjectSettings.load_resource_pack(_later_file, false):
		later_ready = true
		_later_req.queue_free()
		_later_req = null
		return
	# A dropped connection: try again, a little later each time.
	_later_tries += 1
	var why := "later pack: result %d code %d bytes %d of %d retry %d" % [result, code, body.size(), _later_size, _later_tries]
	push_warning(why)
	JavaScriptBridge.eval("window.pzLaterErr = %s" % JSON.stringify(why), true)
	await get_tree().create_timer(minf(2.0 * _later_tries, 20.0), true).timeout
	_later_req.request(_later_url)

var _later_page := false

## The later pack, fetched by the page and written into user://; then kept
## in the browser's storage (a file closed after writing is what makes Godot
## save its files) and mounted.
func _later_by_page() -> void:
	_later_page = true
	var path := ProjectSettings.globalize_path(_later_file)
	var call := "window.pzFetchLater(%s, %s, %d)" % [JSON.stringify(_later_url), JSON.stringify(path), _later_size]
	JavaScriptBridge.eval(call, true)
	while true:
		await get_tree().create_timer(0.25, true).timeout
		# (A number: the bridge hands a JS false back as 0, and 0 == true
		# stops a script.)
		if int(JavaScriptBridge.eval("window.pzLater.done ? 1 : 0", true)) == 1:
			var f := FileAccess.open(_later_file, FileAccess.READ_WRITE)
			if f:
				f.close()
			if ProjectSettings.load_resource_pack(_later_file, false):
				later_ready = true
				return
			JavaScriptBridge.eval("window.pzLater.error = 'mount failed'", true)
		var err := str(JavaScriptBridge.eval("window.pzLater.error", true))
		if err != "":
			_later_tries += 1
			var why := "later pack: %s, retry %d" % [err, _later_tries]
			push_warning(why)
			JavaScriptBridge.eval("window.pzLaterErr = %s" % JSON.stringify(why), true)
			await get_tree().create_timer(minf(2.0 * _later_tries, 20.0), true).timeout
			JavaScriptBridge.eval(call, true)

## How much of the rest of the game has come, 0 to 1.
func later_progress() -> float:
	if later_ready:
		return 1.0
	if _later_page:
		return clampf(float(JavaScriptBridge.eval("window.pzLater.got", true)) / _later_size, 0.0, 0.99)
	return clampf(float(_later_req.get_downloaded_bytes()) / _later_size, 0.0, 0.99) if _later_req else 0.0

func _await_later() -> void:
	while not later_ready:
		var pct := int(later_progress() * 100.0)
		var again := "  (CONNECTION DROPPED, TRYING AGAIN)" if _later_tries > 0 else ""
		Hud.loading_text("READYING THE REACH  %d%%%s" % [pct, again])
		load_note("Readying the Reach… %d%%" % pct)
		await get_tree().create_timer(0.25, true).timeout
	Hud.loading_text("LOADING")

func go(scene: String) -> void:
	if _busy:
		return
	_busy = true
	await Hud.fade_out(0.8)
	Hud.reset()
	Hud.loading(true)
	if not later_ready and not scene in ["title", "lasthouse", "wren"]:
		await _await_later()
	await get_tree().process_frame
	get_tree().paused = false
	get_tree().change_scene_to_file(SCENES[scene])
	# Remember the furthest chapter reached, for "Continue the journey".
	if scene in ["corridor", "bridge", "hangar", "flight", "arrival", "hearth", "hearth_bay", "test_flight", "blackbox", "descent", "lowdeck", "rim"]:
		set_progress("chapter", scene)
	ambience(scene in ["corridor", "bridge", "hangar", "arrival", "hearth", "hearth_bay"])
	await get_tree().process_frame
	await get_tree().process_frame
	# The Reach builds across several frames (so a slow browser stays
	# answerable); it says when it is ready, and until then the loading
	# screen stays up rather than showing a black canvas.
	if scene == "reach":
		return
	_busy = false
	Hud.loading(false)
	Hud.fade_in(1.2)
	web_ready()

## A scene that builds itself a piece at a time says when it is done
## (Reach does): the loading screen can go and control can pass.
## Timing marks for finding what blocks loading: `?steps` in the browser's
## address (or `-- --steps`) prints "STEP <name> <ms>" at each.
var _steps := -1
const LOAD_NOTES := {"planet": "Shaping the worlds…", "village": "Building the village…", "ship": "Fuelling the Kestrel…", "signals": "Tuning the signals…"}
var _step_last := 0
## What the loading page says it is doing, while the game builds itself.
func load_note(text: String) -> void:
	if on_web():
		JavaScriptBridge.eval("window.pzStep&&pzStep(%s)" % JSON.stringify(text), true)

func step(name: String) -> void:
	for k: String in LOAD_NOTES:
		if name.begins_with(k):
			load_note(LOAD_NOTES[k])
	if _steps < 0:
		_steps = 1 if "--steps" in OS.get_cmdline_user_args() or (OS.has_feature("web") and str(JavaScriptBridge.eval("location.search", true)).contains("steps")) else 0
	if _steps == 1:
		var now := Time.get_ticks_msec()
		print("STEP %s +%d ms (at %d) mem %d MB" % [name, now - _step_last, now, OS.get_static_memory_usage() / 1048576])
		_step_last = now

func scene_ready() -> void:
	_busy = false
	Hud.loading(false)
	Hud.fade_in(1.2)
	web_ready()

## The flight missions: skipping one marks it done (its pay is not paid), so
## the save and the chain of chapters agree.
const DONE_FLAG := {"test_flight": "act1_test_flight", "blackbox": "act1_blackbox", "descent": "act1_descent"}

## The chapter after this one, or "" when there is none.
func next_scene() -> String:
	var here := scene_key()
	var order := ["intro", "corridor", "bridge", "hangar", "flight", "arrival", "hearth", "hearth_bay", "test_flight", "blackbox", "descent", "act1_end", "reach"]
	for i in order.size() - 1:
		if order[i] == here:
			return order[i + 1]
	return ""

## The key (as in SCENES) of the scene on screen, or "".
func scene_key() -> String:
	var path := get_tree().current_scene.scene_file_path if get_tree().current_scene else ""
	for k in SCENES:
		if SCENES[k] == path:
			return k
	return ""

## "Skip this part" from the pause menu: a flight mission counts as done,
## then the next chapter.
func skip() -> void:
	var here := scene_key()
	if DONE_FLAG.has(here):
		set_progress(DONE_FLAG[here], true)
	var n := next_scene()
	if n != "":
		go(n)

func in_title() -> bool:
	return get_tree().current_scene != null and get_tree().current_scene.scene_file_path == SCENES.title

var _hum: AudioStreamPlayer

## The low hum of a ship's interior: air handlers and the reactor far off.
func ambience(on: bool) -> void:
	if not _hum:
		_hum = AudioStreamPlayer.new()
		_hum.stream = Sfx.hum_stream()
		add_child(_hum)
	if on and not _hum.playing:
		_hum.volume_db = -40.0
		_hum.play()
		create_tween().tween_property(_hum, "volume_db", -17.0 + sfx_db(), 2.0)
	elif not on and _hum.playing:
		var t := create_tween()
		t.tween_property(_hum, "volume_db", -40.0, 1.0)
		t.tween_callback(_hum.stop)

func music(on: bool) -> void:
	if on and not _music.playing:
		_music.volume_db = -40.0
		_music.play()
		create_tween().tween_property(_music, "volume_db", _db(settings.music), 3.0)
	elif not on and _music.playing:
		var t := create_tween()
		t.tween_property(_music, "volume_db", -40.0, 2.0)
		t.tween_callback(_music.stop)

func sfx_db() -> float:
	return _db(settings.sfx)

## The music setting as a level (the Reach's songs and signals use it).
func music_db() -> float:
	return _db(settings.music)

func apply_settings() -> void:
	for a in settings.get("keys", {}):
		if InputMap.has_action(a):
			for e in InputMap.action_get_events(a):
				if e is InputEventKey:
					InputMap.action_erase_event(a, e)
			var k := InputEventKey.new()
			k.physical_keycode = int(settings.keys[a])
			InputMap.action_add_event(a, k)
	if _music.playing:
		_music.volume_db = _db(settings.music)
	get_tree().root.content_scale_factor = clampf(float(settings.get("text", 1.0)), 0.8, 1.5)
	for n in get_tree().get_nodes_in_group("film_fx"):
		film_fx(n)
	var c := ConfigFile.new()
	for k in settings:
		c.set_value("s", k, settings[k])
	c.save(SETTINGS)

## The film over the picture: grain and vignette, or neither.
func film_fx(n: Node) -> void:
	var m := (n as CanvasItem).material as ShaderMaterial if n is CanvasItem else null
	if m:
		var on := bool(settings.get("film", false))
		m.set_shader_parameter("grain", 0.035 if on else 0.0)
		m.set_shader_parameter("vignette", 0.32 if on else 0.0)

## How much the camera may shake, 0 to 1.
func shake() -> float:
	return clampf(float(settings.get("shake", 1.0)), 0.0, 1.0)

func _db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)

## The save, read from disk once and kept: progress() used to parse the
## whole file on every call, dozens of times a frame in places, which was
## script time a slow machine could not spare. Only these two touch it.
var _prog: ConfigFile

func _progress_file() -> ConfigFile:
	if _prog == null:
		_prog = ConfigFile.new()
		_prog.load(PROGRESS)
	return _prog

func progress(key: String, default = null):
	var v = _progress_file().get_value("p", key, default)
	# A copy, as a fresh read gave: callers change what they get back.
	return v.duplicate(true) if v is Array or v is Dictionary else v

func has_progress(key: String) -> bool:
	return _progress_file().has_section_key("p", key)

func set_progress(key: String, value) -> void:
	var c := _progress_file()
	c.set_value("p", key, value)
	c.save(PROGRESS)

## Act One is the web game. In the browser this is the same site, so the
## prologue tells it the pilot has already lived through the Aster.
## The pilot's money: credits in hand, and what is still owed to Rook.
func credits() -> int:
	return int(progress("credits", 0))

func debt() -> int:
	return int(progress("debt", 40000))

## Pay the pilot; half of every job goes straight to Rook until the debt is
## cleared. Returns [paid to the pilot, paid off the debt].
func earn(amount: int) -> Array:
	var to_debt := mini(debt(), amount / 2)
	set_progress("debt", debt() - to_debt)
	set_progress("credits", credits() + amount - to_debt)
	return [amount - to_debt, to_debt]

## Pay out of the pilot's own pocket. False (and nothing spent) when there
## is not enough.
func spend(amount: int) -> bool:
	if credits() < amount:
		return false
	set_progress("credits", credits() - amount)
	return true

## The simulator: the real solar system to explore (the site's #sim). In
## the browser it opens in place; from the desktop app, in a browser.
## The browser's loading screen (web/shell.html) waits for this: the game
## has built what it needs and has a frame to show, so the picture can
## replace the progress bar rather than a black canvas.
func web_ready() -> void:
	if on_web():
		JavaScriptBridge.eval("window.pzReady && window.pzReady()", true)

func open_sim() -> void:
	if on_web():
		JavaScriptBridge.eval("location.href = '/#sim'", true)
	else:
		OS.shell_open("https://periapsiszero.dev/#sim")

func open_act_one() -> void:
	set_progress("prologue_done", true)
	if on_web():
		JavaScriptBridge.eval("try { localStorage.setItem('pz-prologue-done', '1') } catch (e) {}; location.href = '/#game'", true)
	else:
		OS.shell_open(ACT_ONE)
