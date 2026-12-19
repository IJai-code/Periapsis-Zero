class_name HomeLaunch
extends Node3D
## Leaving Cradle: from the Kestrel's seat on top of the tower, out over the
## Shelf's edge, low over a drifting fragment, up through the Bleed and into
## the Fold. You light the engines (hold Space); the Kestrel flies the
## route the Council filed (the Fold will not wait for a pilot's tour), and
## you can look round the cockpit as she goes.

signal entered_fold

## The Fold, beyond the Bleed and up: from the hall's window a glow low
## over the giant's right.
const FOLD := Vector3(-24000.0, 6200.0, -5200.0)
const EYE := Vector3(0.0, 1.3, -3.35)

var home: Home
var ship: Node3D
var cam: Camera3D
var _pts: PackedVector3Array = []
var _len: PackedFloat32Array = []
var _s := 0.0
var _t := 0.0
var _speed := 0.0
var _lit := 0.0
var _flying := false
var _done := false
var _rest: Transform3D
var _yaw := 0.0
var _pitch := 0.0
var _said := {}
var _auto := false
var _music: AudioStreamPlayer
var fold: Fold

func wants_mouse() -> bool:
	return not _done

func _ready() -> void:
	add_to_group("mouse_look")
	_auto = "--hometour" in OS.get_cmdline_user_args()
	ship = home.kestrel
	_rest = ship.global_transform
	# From the seat: the cockpit, and of the hull only the canopy's frame.
	var cockpit: Node3D = load("res://art/kestrel-cockpit.glb").instantiate()
	Surfaces.apply(cockpit)
	ship.add_child(cockpit)
	# As ReachShip draws it from the seat: the fuselage's top skin would
	# hide the dash, so it goes; wings, nose and canopy stay.
	for mi: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name == "fuselage" or mi.name == "canopy":
			mi.visible = false
	var glow := func(c: Color, e: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c * 0.3
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = e
		return m
	var named := {"screen_main": glow.call(Color(0.04, 0.1, 0.16), 1.0), "screen_status": glow.call(Color(0.03, 0.12, 0.06), 1.0),
		"screen_nav": glow.call(Color(0.02, 0.06, 0.1), 1.0), "screen_log": glow.call(Color(0.06, 0.3, 0.14), 1.4),
		"cabin_lamp": glow.call(Color(1.0, 0.7, 0.4), 2.4), "alarm_lamp": glow.call(Color(0.5, 0.06, 0.04), 1.0),
		"dome_lamp": glow.call(Color(1.0, 0.86, 0.66), 0.8)}
	for key in named:
		var smi := cockpit.find_child(key, true, false) as MeshInstance3D
		if smi:
			smi.material_override = named[key]
	var lamp := OmniLight3D.new()
	lamp.position = EYE + Vector3(0, 0.5, -0.4)
	lamp.light_color = Color(1.0, 0.72, 0.45)
	lamp.light_energy = 0.6
	lamp.omni_range = 2.5
	ship.add_child(lamp)
	cam = Camera3D.new()
	cam.position = EYE
	cam.near = 0.05
	cam.far = 60000.0
	cam.fov = 72.0
	ship.add_child(cam)
	cam.make_current()
	_route()
	fold = Fold.new()
	add_child(fold)
	fold.position = FOLD
	_music = AudioStreamPlayer.new()
	_music.stream = load("res://audio/reach/launch.wav")
	_music.volume_db = -6.0 + Flow.music_db()
	add_child(_music)
	Hud.objective("Light the engines", "Hold [Space]")
	Hud.prompt("Hold [Space] to light the engines\n[Mouse] Look round the cockpit", 0.0)
	Hud.say("Council", "Kestrel, Cradle. The Fold is open and holding. You are clear to leave.", 6.0)

## The filed route: straight up off the tower, out over the edge, low over
## the nearest big fragment, into the Bleed and on to the Fold.
func _route() -> void:
	var t0 := _rest.origin
	var a := CradleWorld.bleed_point(0.45)
	var keys: Array[Vector3] = [t0, t0 + Vector3(0, 25, 0), t0 + Vector3(-60, 110, -20), Vector3(-700, 260, -320),
		Vector3(-2100, 420, -1050), Vector3(-6500, 900, -600), a, a.lerp(FOLD, 0.5) + Vector3(0, 600, 0), FOLD]
	# Catmull-Rom through the keys, sampled every few metres.
	for i in keys.size() - 1:
		var p0 := keys[maxi(i - 1, 0)]
		var p1 := keys[i]
		var p2 := keys[i + 1]
		var p3 := keys[mini(i + 2, keys.size() - 1)]
		var n := maxi(4, int(p1.distance_to(p2) / 15.0))
		for k in n:
			var t := float(k) / n
			var t2 := t * t
			var t3 := t2 * t
			_pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	_pts.append(keys[-1])
	var acc := 0.0
	_len.append(0.0)
	for i in range(1, _pts.size()):
		acc += _pts[i].distance_to(_pts[i - 1])
		_len.append(acc)

func _at(s: float) -> Vector3:
	s = clampf(s, 0.0, _len[-1])
	var i := _len.bsearch(s)
	i = clampi(i, 1, _pts.size() - 1)
	var a := _len[i - 1]
	var b := _len[i]
	return _pts[i - 1].lerp(_pts[i], (s - a) / maxf(b - a, 0.001))

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = clampf(_yaw - e.relative.x * 0.0025, -1.4, 1.4)
		_pitch = clampf(_pitch - e.relative.y * 0.0025, -0.7, 0.8)

func _process(dt: float) -> void:
	if _done:
		return
	var hold := Input.is_physical_key_pressed(KEY_SPACE) or _auto
	if not _flying:
		_lit = clampf(_lit + (dt / 2.2 if hold else -dt), 0.0, 1.0)
		Hud.objective_extra("Engines %d%%" % int(_lit * 100.0))
		_shake(_lit * 0.012)
		if _lit >= 1.0:
			_flying = true
			Hud.clear_prompt()
			Hud.objective("Into the Fold", "The Kestrel flies the filed route")
			_music.play()
			Sfx.play("gate", -6.0, 0.7)
		_aim()
		return
	_t += dt
	# Slow off the tower, then faster and faster: the Fold is 26 km off.
	var target := lerpf(12.0, 900.0, pow(smoothstep(1.0, 38.0, _t), 1.6))
	_speed = lerpf(_speed, target, minf(dt * 1.5, 1.0))
	_s += _speed * dt
	var p := _at(_s)
	var ahead := _at(_s + maxf(_speed * 1.2, 40.0)) - p
	var b := _rest.basis.orthonormalized()
	if ahead.length() > 0.1:
		var fly := Basis.looking_at(ahead.normalized(), Vector3.UP)
		# Bank into the turn.
		var turn := _at(_s + maxf(_speed * 2.4, 80.0)) - _at(_s + maxf(_speed * 1.2, 40.0))
		var lean := clampf(fly.x.dot(turn.normalized()) * -0.9, -0.6, 0.6) if turn.length() > 1.0 else 0.0
		fly = fly.rotated(fly.z, lean)
		b = b.slerp(fly, smoothstep(2.5, 7.0, _t))
	ship.global_transform = Transform3D(b, p)
	_shake(0.01 + 0.02 * smoothstep(0.0, 4.0, _t) * (1.0 - smoothstep(10.0, 20.0, _t)) + _bleed_k(p) * 0.03)
	_aim()
	_story(p)
	if _s > _len[-1] - 1400.0:
		_done = true
		entered_fold.emit()

func _aim() -> void:
	cam.rotation = Vector3(_pitch, _yaw, 0.0)

func _shake(k: float) -> void:
	k *= Flow.shake()
	var t := Time.get_ticks_msec() * 0.001
	cam.position = EYE + Vector3(sin(t * 37.0) * k, sin(t * 43.0 + 1.0) * k, 0.0)

## How deep in the Bleed (0 outside, 1 at its spine).
func _bleed_k(p: Vector3) -> float:
	var q := CradleWorld.bleed_point(0.45)
	return clampf(1.0 - p.distance_to(q) / 2600.0, 0.0, 1.0)

func _story(p: Vector3) -> void:
	var lines := [
		[3.0, "Wren", "I can see you! You're the brightest thing in the sky."],
		[12.0, "Council", "Kestrel, you're over the edge. Route locked. Mind the drift off Shelf Four."],
		[22.0, "Wren", "Teacher let the whole class watch. I told them that's ours up there."],
		[34.0, "Council", "Into the Bleed. You'll lose us for a minute in the static. Hold on."],
	]
	for l in lines:
		if _t > l[0] and not _said.has(l[0]):
			_said[l[0]] = true
			Hud.say(l[1], l[2], 5.5)
	if _bleed_k(p) > 0.4 and not _said.has("bleed"):
		_said["bleed"] = true
		Sfx.play("warn", -10.0, 0.6)
	if _s > _len[-1] - 9000.0 and not _said.has("fold"):
		_said["fold"] = true
		Hud.say("Wren", "Come back before I'm old. Promise.", 6.0)
