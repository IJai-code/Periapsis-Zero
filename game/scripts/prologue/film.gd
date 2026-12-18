class_name Film
extends MeshInstance3D
## The film camera (shaders/prologue/film.gdshader) on a Camera3D: a quad
## covering the frame. The focus follows whatever is in the middle of the
## frame, eased the way a focus puller would; `cinematic(true)` brings in
## the bars and opens the lens for the story's moments, `false` gives the
## frame back (the lens stops down so play stays sharp).

var mat: ShaderMaterial
var _focus := 1.5
var _aperture := 0.25
var _bars := 0.0
var _want_aperture := 0.25
var _want_bars := 0.0
## A point to hold focus on (a face) instead of the middle of the frame.
var subject: Node3D

func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mesh = q
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/prologue/film.gdshader")
	mat.render_priority = 100
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	position = Vector3(0, 0, -0.5)

func cinematic(on: bool, aperture := 0.9) -> void:
	_want_bars = 1.0 if on else 0.0
	_want_aperture = aperture if on else 0.25

func _process(dt: float) -> void:
	var cam := get_parent() as Camera3D
	if not cam:
		return
	var want := _focus
	if subject and is_instance_valid(subject):
		want = cam.global_position.distance_to(subject.global_position)
	else:
		var space := cam.get_world_3d().direct_space_state
		var from := cam.global_position
		var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 60.0)
		var hit := space.intersect_ray(q)
		want = from.distance_to(hit.position) if hit else 40.0
	_focus = lerpf(_focus, want, 1.0 - exp(-dt * 4.0))
	_aperture = lerpf(_aperture, _want_aperture, 1.0 - exp(-dt * 1.5))
	_bars = move_toward(_bars, _want_bars, dt * 0.6)
	mat.set_shader_parameter("focus", _focus)
	mat.set_shader_parameter("aperture", _aperture)
	mat.set_shader_parameter("bars", smoothstep(0.0, 1.0, _bars))
