class_name WrenPlayer
extends CharacterBody3D
## Wren, nine, in first person: a child's eye height and a child's pace,
## and your own body under you (look down: your legs and shoes, your hands
## at your sides). The head is left off the body so the eye can sit where
## it is; everything else is drawn and casts its shadow.

signal used(target: Node)

## Whose body: "wren" (nine: a child's eye height and pace) or "pilot"
## (grown). Set before the player enters the tree.
var who := "wren"
var WALK := 1.25
var RUN := 2.6
var EYE := 1.2

var enabled := true
var camera: Camera3D
var body: Person
var _yaw := 0.0
var _pitch := 0.0
var _focus: Node = null
var _step := 0.0
var _bob := 0.0
var _look_lock := false

func wants_mouse() -> bool:
	return enabled

func _ready() -> void:
	add_to_group("mouse_look")
	add_to_group("player")
	if who == "pilot":
		WALK = 1.35
		RUN = 3.2
		EYE = 1.66
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.22 if who == "pilot" else 0.2
	cap.height = 1.75 if who == "pilot" else 1.3
	cs.shape = cap
	cs.position.y = cap.height / 2.0
	add_child(cs)
	body = Person.make(who)
	body.scan = true
	if who == "pilot":
		# The flight suit Wren saw them in (Prologue._place_pilot).
		body.suit_tint = Color(0.36, 0.38, 0.32)
	body.solid = false
	add_child(body)
	_headless.call_deferred()
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.04
	camera.far = 2000.0
	camera.position = Vector3(0, EYE, 0)
	# The look is turned every frame (the mouse, the scripted turns), not on
	# the physics tick: the camera is not interpolated, the body under it is.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	_yaw = rotation.y
	rotation = Vector3.ZERO

## The head and what grows on it are not drawn for the one inside it (they
## would fill the view); the body still casts a whole shadow.
func _headless() -> void:
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name).to_lower()
		for h in ["eye", "lash", "brow", "teeth", "tongue", "short0", "poly"]:
			if part.contains(h):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sks := body.find_children("*", "Skeleton3D", true, false)
	if sks.size() > 0:
		var hide := HeadHider.new()
		sks[0].add_child(hide)

func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _look_lock:
		var s := 0.0022 * float(Flow.settings.mouse)
		_yaw -= e.relative.x * s
		_pitch -= e.relative.y * s * (-1.0 if Flow.settings.invert else 1.0)
		_pitch = clampf(_pitch, -1.35, 1.2)
	elif e.is_action_pressed("interact") and _focus:
		Sfx.play("click", -10.0)
		_focus.interact()
		used.emit(_focus)

func _physics_process(dt: float) -> void:
	var input := Vector2.ZERO
	if enabled:
		input = Input.get_vector("left", "right", "forward", "back")
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_yaw -= look.x * 2.2 * dt
		_pitch = clampf(_pitch - look.y * 1.5 * dt, -1.35, 1.2)
	var run := Input.is_action_pressed("boost")
	var dir := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * (RUN if run else WALK)
	velocity.x = move_toward(velocity.x, target.x, 8.0 * dt)
	velocity.z = move_toward(velocity.z, target.z, 8.0 * dt)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * dt
	move_and_slide()
	var speed := Vector2(velocity.x, velocity.z).length()
	body.locomote(speed)
	_step += speed * dt
	if _step > 0.55:
		_step = 0.0
		Sfx.play("step", -24.0, randf_range(1.15, 1.35))

func _process(dt: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_bob += dt * speed * 5.2
	# The body turns with the view, the hips lagging a little.
	body.rotation.y = lerp_angle(body.rotation.y, _yaw + PI, minf(1.0, dt * 6.0))
	# Looking down, the eye leans forward over the chest (as a neck does), so
	# you see your legs and feet, not the inside of your collar.
	var lean := clampf(-_pitch, 0.0, 1.4) / 1.4
	var fwd := Basis(Vector3.UP, _yaw) * Vector3(0, 0, -1)
	camera.position = Vector3(0, EYE - 0.07 * lean + sin(_bob) * 0.012, 0) + fwd * (0.1 + 0.12 * lean)
	camera.rotation = Vector3(_pitch, _yaw, sin(_bob * 0.5) * 0.004)
	_look()

func _look() -> void:
	var target: Interactable = null
	var best := 0.0
	if enabled:
		var ray := -camera.global_basis.z
		for n in get_tree().get_nodes_in_group("interactable"):
			var it := n as Interactable
			if not it or it.prompt_text() == "" or not it.is_inside_tree():
				continue
			var to := it.global_position - camera.global_position
			if to.length() > it.reach + 0.6:
				continue
			var k := ray.dot(to.normalized())
			if k > 0.86 and k > best:
				best = k
				target = it
	if target != _focus:
		_focus = target
		Hud.focus(target)

## Turn to face a point (scripted).
func face(point: Vector3) -> void:
	var d := point - camera.global_position
	_yaw = atan2(-d.x, -d.z)
	_pitch = atan2(d.y, Vector2(d.x, d.z).length())

## Ease the view toward a point over `secs` (the camera is the child's
## eyes: a scripted look is a turn of the head, never a cut).
func turn_to(point: Vector3, secs := 1.2) -> void:
	_look_lock = true
	var d := point - camera.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := _yaw
	var p0 := _pitch
	var dy := wrapf(yaw - y0, -PI, PI)
	var t := 0.0
	while t < secs:
		t += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, t / secs)
		_yaw = y0 + dy * k
		_pitch = lerpf(p0, pitch, k)
		await get_tree().process_frame
	_look_lock = false
