class_name Wake
extends Node
## The first morning of a loop: you are lying on the ground on the edge of
## Hearth's square with your eyes shut. The lids open slowly, twice, on the
## launch tower and the Kestrel on top of it, the village's lamps and
## string lights still burning, the crater's rim in the Lantern's first
## light. Then you sit up, turn, and the fire and Mara come into the world,
## and you stand.

## Metres: the eye while lying, while sitting, and standing (the suit's own).
const LIE := 0.30
const SIT := 0.95
## Seconds into the loop at which the first morning begins: the Lantern is
## just clear of the rim, the sky has its colour back, and the crater's
## wall still keeps the village floor in shadow — so the village is lit by
## its own lamps and windows. (The loop is no longer; it starts a little
## into the day.)
const FIRST_LIGHT := 44.0

var reach: Node
var cam: Camera3D
## How shut the eyes are: 0 open, 1 shut.
var lid: float:
	get: return _lid
	set(v): _set_lid(v)
var _lid := 1.0
## The path along the morning, 0 lying to 1 standing. Driven by a tween.
var p := 0.0

var _keys: Array = []
var _overlay: ColorRect
var _mat: ShaderMaterial
var _up := Vector3.UP
var _roll := 0.0
var _t := 0.0
var _done := false
var _saved_exposure := 1.0

func _ready() -> void:
	add_to_group("wake")
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/reach/blink.gdshader")
	_overlay.material = _mat
	layer.add_child(_overlay)

func _set_lid(v: float) -> void:
	_lid = clampf(v, 0.0, 1.0)
	if _mat:
		_mat.set_shader_parameter("lid", _lid)
	if _overlay:
		_overlay.visible = _lid > 0.002

## A later morning: in the Kestrel's seat on the launch tower. The lids
## open twice on the cockpit's screens and the sky over the canopy.
func in_cockpit() -> void:
	var ship: ReachShip = reach.ship
	ship.seat_now()
	var v: Village = (reach.planets["hearthstone"] as Planet).sites[0]
	if v.lift:
		v.lift.park_top()
	lid = 1.0
	reach.hud.fade_to(Color(0, 0, 0, 0), 0.6)
	var t := create_tween()
	t.tween_property(self, "lid", 0.35, 1.4).set_trans(Tween.TRANS_SINE)
	t.tween_property(self, "lid", 0.8, 0.5).set_trans(Tween.TRANS_SINE)
	t.tween_property(self, "lid", 0.0, 1.2).set_trans(Tween.TRANS_SINE)
	await t.finished
	if reach.hud:
		reach.cockpit_guide()
	queue_free()

## The morning. `first` is the true first waking, which opens slower and
## says the loop number afterwards; every later loop wakes the same way.
func morning(first: bool) -> void:
	var ex: Explorer = reach.player
	var home: ReachBody = reach.system.bodies["hearthstone"]
	var fire := Worlds.place(home, "village")
	_up = fire.basis.y
	var pad := fire.basis.x
	# The true first morning begins at first light, not at midnight.
	if first:
		var sys: ReachSystem = reach.system
		if sys.t < FIRST_LIGHT:
			sys.t = FIRST_LIGHT
			sys.place()
	# Where you were lying: a couple of paces from the fire, head away from
	# it, so the fire is behind you until you turn.
	var lie_at := fire.origin + pad * 2.15 + _up * LIE
	var sit_at := fire.origin + pad * 1.55 + _up * SIT
	var stand_at := fire.origin + pad * 2.4 + _up * 0.0
	# What the eyes open on: the launch tower with the Kestrel on top of it,
	# the square's string lights and cabins round the foot, the crater's rim
	# and the sky behind — not the fire. The fire is behind you, its light
	# in the grass, its smoke drifting across.
	var village: Village = (reach.planets["hearthstone"] as Planet).sites[0]
	var tower_at: Vector3 = village.tower.global_position + _up * 10.0
	var up_sky := (tower_at - lie_at).normalized()
	# The turn, in the order you find it: the fire, then Mara by it.
	var to_fire := (-pad * 0.94 - _up * 0.20).normalized()
	var to_mara := (-pad * 0.62 - fire.basis.z * 0.72 - _up * 0.14).normalized()
	# Stand first (hidden), so the final pose is the player's own camera and
	# control is handed over without a single frame of movement.
	ex.place(Transform3D(fire.basis, stand_at), -pad)
	ex.enabled = false
	await get_tree().process_frame
	var stand_eye := ex.camera.global_transform
	var stand_look := -stand_eye.basis.z
	# Held on the tower and the sky while the lids open and the first stone
	# comes down beside it; the head turns a little after it to the cloud,
	# then you sit up to the fire, find Mara, and stand. One smooth path
	# through the poses (it stopped dead at each before 2026-12-19).
	var land_at := lie_at + up_sky.rotated(_up, 0.36) * 60.0
	var to_land := (land_at - lie_at).normalized()
	var watch := (up_sky * 0.55 + (to_land - _up * to_land.dot(_up)).normalized() * 0.45 + _up * 0.08).normalized()
	_keys = [
		[0.00, lie_at, up_sky, 0.0],
		[0.15, lie_at, up_sky, 0.02],
		[0.25, lie_at + _up * 0.35, watch, 0.06],
		[0.50, lie_at + _up * 0.45, watch, 0.04],
		[0.62, sit_at, to_fire, -0.04],
		[0.70, sit_at, to_fire, 0.0],
		[0.80, sit_at + _up * 0.05, to_mara, 0.0],
		[0.93, stand_at + _up * 1.62, stand_look, 0.0],
		[1.00, stand_eye.origin, stand_look, 0.0],
	]
	_final = stand_eye
	# The camera you wake through.
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.05
	cam.far = 60000.0
	cam.top_level = true
	reach.add_child(cam)
	cam.global_transform = _at(0.0)
	cam.make_current()
	# Focus comes back with the eyes: a far blur that clears as you wake,
	# and low exposure at first. Depth of field lives on the camera's own
	# attributes, so it ends when this camera does.
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = 26.0
	attr.dof_blur_far_transition = 18.0
	attr.dof_blur_amount = 0.09
	cam.attributes = attr
	var env: Environment = reach.env
	_saved_exposure = env.tonemap_exposure
	env.tonemap_exposure = _saved_exposure * 0.55
	_set_lid(1.0)
	_overlay.visible = true
	# The morning's black is the eyelids, not the HUD's fade: give the fade
	# back so the first thing that opens is the sky. Nothing of the HUD's
	# over it but words until you are on your feet.
	if reach.hud:
		reach.hud.fade_to(Color(0, 0, 0, 0), 0.5)
		reach.hud.cinema_now()
	# The music of waking, quiet under the fire.
	var total := 14.5 if first else 13.0
	var tw := create_tween()
	tw.tween_property(self, "p", 1.0, total).set_trans(Tween.TRANS_LINEAR)
	var fe := create_tween()
	fe.tween_property(env, "tonemap_exposure", _saved_exposure, total * 0.55).set_trans(Tween.TRANS_SINE)
	fe.parallel().tween_property(attr, "dof_blur_amount", 0.0, total * 0.7).set_trans(Tween.TRANS_SINE)
	_eyes(first)
	_herald(fire, pad, up_sky)
	await tw.finished
	if _done:
		return
	_hand_over()

## The hook: the eyes open on a fireball coming down out of the sky beside
## the tower; it lands a hundred metres off as they clear (the flash, the
## boom, the ground jumping, Mara shouting), and two more come down
## farther off as you sit up: the stones are early today.
var _shake := 0.0
const MARA_UP := "Mara: Up, pilot! Up! They are coming down early today."
func _herald(fire: Transform3D, pad: Vector3, sky: Vector3) -> void:
	var storm: MeteorStorm = null
	for n in (reach.planets["hearthstone"] as Planet).find_children("*", "MeteorStorm", false, false):
		storm = n
	if storm == null:
		return
	var eye := fire.origin + pad * 2.15
	# Beside the tower, not on it (nor on the Kestrel on top of it).
	var ahead := sky.rotated(_up, 0.36)
	# Its shaders compiled behind the shut lids, not on its first frame;
	# and Mara's line drawn once there too (the lids, layer 9, are over
	# the HUD's 6), so its letters are made before they are needed.
	if not storm._warmed:
		storm._warm()
	if reach.hud:
		reach.hud.caption(MARA_UP, 0.05)
	await get_tree().create_timer(0.2).timeout
	if _done or not is_instance_valid(storm):
		return
	var dist := 95.0
	var land := storm.herald(eye, ahead, dist, 2.4, 3.6)
	# The head turns after it, to where it really comes down.
	if storm.last_herald != Vector3.ZERO and _keys.size() > 3:
		var lie: Vector3 = (_keys[0] as Array)[1]
		var to := storm.last_herald + _up * 14.0 - lie
		var sky_dir: Vector3 = (_keys[0] as Array)[2]
		var w := (sky_dir * 0.35 + to.normalized() * 0.65).normalized()
		(_keys[2] as Array)[2] = w
		(_keys[3] as Array)[2] = (w + to.normalized() * 0.15).normalized()
	await get_tree().create_timer(land).timeout
	# The light is at once; the sound and the ground's jump come after it,
	# at the speed of sound (a sixth of a second at fifty metres).
	if reach.hud:
		reach.hud.flash(Color(1.0, 0.93, 0.84), 0.16, 0.02, 0.35)
	var heard := eye.distance_to(storm.last_herald) if storm.last_herald != Vector3.ZERO else dist
	await get_tree().create_timer(heard / 343.0).timeout
	_shake = 1.0
	await get_tree().create_timer(0.9).timeout
	if reach.hud and not _done:
		reach.hud.caption(MARA_UP, 4.5)
	await get_tree().create_timer(1.2).timeout
	if _done or not is_instance_valid(storm):
		return
	storm.herald(eye, sky.rotated(_up, -0.7), 320.0, 2.2, 1.3)
	await get_tree().create_timer(1.6).timeout
	if _done or not is_instance_valid(storm):
		return
	storm.herald(eye, -pad.rotated(_up, 0.9), 260.0, 2.0, 1.2)

## The lids: a slow first crack, then two blinks that settle into open.
func _eyes(first: bool) -> void:
	var t := create_tween()
	t.tween_method(_set_lid, 1.0, 0.72, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_method(_set_lid, 0.72, 0.94, 0.10)
	t.tween_method(_set_lid, 0.94, 0.30, 0.16).set_trans(Tween.TRANS_SINE)
	t.tween_method(_set_lid, 0.30, 0.88, 0.09)
	if first:
		t.tween_interval(0.35)
		t.tween_method(_set_lid, 0.88, 0.24, 0.13)
	t.tween_method(_set_lid, 0.24, 0.0, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _hand_over() -> void:
	if _done:
		return
	_done = true
	_set_lid(0.0)
	if reach.hud:
		reach.hud.cinema = false
	if is_instance_valid(cam):
		cam.queue_free()
	var ex: Explorer = reach.player
	ex.camera.make_current()
	ex.enabled = true
	queue_free()

## Skip the morning (a test, or a link straight into the Reach).
func skip() -> void:
	if _done:
		return
	_hand_over()

func _pose(at: Vector3, look: Vector3, roll: float) -> Transform3D:
	var b := Basis.looking_at(look.normalized(), _up)
	if absf(roll) > 0.0001:
		b = b.rotated(look.normalized(), roll)
	return Transform3D(b, at)

## The path, with breathing: still while lying, more as you sit and stand.
## Keys are [when, where, looking, roll]; between them a Hermite curve
## through each (the pace carries through a key, it does not stop there
## unless the next pose is the same), and the last is the player's own eye.
var _final := Transform3D.IDENTITY
func _at(q: float) -> Transform3D:
	if _keys.is_empty():
		return Transform3D.IDENTITY
	if q >= 1.0 and _final != Transform3D.IDENTITY:
		return _final
	var n := _keys.size()
	var i := 0
	while i < n - 2 and q > float((_keys[i + 1] as Array)[0]):
		i += 1
	var k0: Array = _keys[maxi(i - 1, 0)]
	var k1: Array = _keys[i]
	var k2: Array = _keys[i + 1]
	var k3: Array = _keys[mini(i + 2, n - 1)]
	var t1 := float(k1[0])
	var t2 := float(k2[0])
	var span := maxf(t2 - t1, 0.0001)
	var u := clampf((q - t1) / span, 0.0, 1.0)
	var pos := _hermite(k0, k1, k2, k3, 1, u, span)
	var look := (_hermite(k0, k1, k2, k3, 2, u, span) as Vector3).normalized()
	var roll := lerpf(float(k1[3]), float(k2[3]), u * u * (3.0 - 2.0 * u))
	var xf := _pose(pos, look, roll)
	# The last stretch eases into the player's own camera exactly.
	if i == n - 2 and _final != Transform3D.IDENTITY:
		xf = xf.interpolate_with(_final, smoothstep(0.6, 1.0, u))
	var sway := sin(_t * 1.7) * 0.004 + sin(_t * 0.61) * 0.002
	var lift := sin(_t * 1.7) * (0.003 + q * 0.004)
	xf.origin += _up * lift + xf.basis.x * sway
	return xf

func _hermite(k0: Array, k1: Array, k2: Array, k3: Array, f: int, u: float, span: float) -> Vector3:
	var p0: Vector3 = k0[f]
	var p1: Vector3 = k1[f]
	var p2: Vector3 = k2[f]
	var p3: Vector3 = k3[f]
	var m1 := (p2 - p0) / maxf(float(k2[0]) - float(k0[0]), 0.0001) * span
	var m2 := (p3 - p1) / maxf(float(k3[0]) - float(k1[0]), 0.0001) * span
	# A pose held (the same as the one before or after) is a stop.
	if p1.is_equal_approx(p0):
		m1 = Vector3.ZERO
	if p2.is_equal_approx(p3):
		m2 = Vector3.ZERO
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p1 + (u3 - 2.0 * u2 + u) * m1 + (-2.0 * u3 + 3.0 * u2) * p2 + (u3 - u2) * m2

func _process(dt: float) -> void:
	_t += dt
	if cam and not _done:
		cam.global_transform = _at(p)
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - dt * 0.7)
			var k := _shake * _shake * 0.05
			cam.global_transform.origin += Vector3(sin(_t * 41.0), sin(_t * 53.0 + 1.3), sin(_t * 37.0 + 2.1)) * k
			cam.rotate_object_local(Vector3.FORWARD, sin(_t * 29.0) * k * 0.6)
