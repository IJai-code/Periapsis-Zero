class_name WrenRoom
extends Node3D
## Wren's quarters (art/godot/wren_room.py): every surface photo-scanned and
## lit by path tracing ahead of time, that light read back from one shared
## light map (game/shaders/home/baked.gdshader). Its local axes are the
## Blender file's turned into Godot's: the window wall at z = 0 facing +z,
## the room running to the door at z = -DEPTH; Home turns it to face west.

const W := 4.4
const DEPTH := 5.0
const H := 2.55
const WIN_W := 3.2
const WIN_H := 1.85
const SILL := 0.42
const WIN_DEPTH := 0.42
const DOOR_X0 := 0.55
const DOOR_X1 := 1.5
const DOOR_H := 2.08

## How bright the baked light is drawn (the camera's exposure, for a night
## room lit by a giant planet and a desk lamp).
var exposure := 1.0
var door: Node3D
var glass: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _door_open := 0.0
var _door_target := 0.0
var _door_closed := Vector3.ZERO

func _ready() -> void:
	var scene: Node3D = (load("res://art/wren/wren_room.glb") as PackedScene).instantiate()
	add_child(scene)
	var lm: Texture2D = load("res://art/wren/wren_room_lightmap.png")
	var shader: Shader = load("res://shaders/home/baked.gdshader")
	var by_mat := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name.begins_with("glass"):
			glass = mi
			_glass(mi)
			continue
		if mi.name.begins_with("door"):
			door = mi
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null:
				continue
			# The small things have no light map: they are lit live (the
			# lamp, the window, the shared ambient), as the people are, and
			# cast their own small shadows.
			if not (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV2):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				continue
			if not by_mat.has(src):
				by_mat[src] = _baked(src, shader, lm)
			mi.set_surface_override_material(s, by_mat[src])
	if door:
		_door_closed = door.position
	set_exposure(exposure)
	_colliders()

func _baked(src: StandardMaterial3D, shader: Shader, lm: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo_color", src.albedo_color)
	if src.normal_enabled and src.normal_texture:
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("has_normal", true)
		m.set_shader_parameter("normal_depth", src.normal_scale)
	if src.roughness_texture:
		m.set_shader_parameter("orm_tex", src.roughness_texture)
	m.set_shader_parameter("roughness", src.roughness)
	m.set_shader_parameter("metallic", src.metallic)
	m.set_shader_parameter("lightmap", lm)
	if src.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]:
		m.set_shader_parameter("alpha_cut", 0.5)
		m.render_priority = 0
	if src.cull_mode == BaseMaterial3D.CULL_DISABLED:
		pass
	_mats.append(m)
	return m

## The window: thick pressure glass, a faint reflection of the room, a
## little dust; the world outside seen through it.
func _glass(mi: MeshInstance3D) -> void:
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.6, 0.66, 0.7, 0.07)
	g.roughness = 0.05
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = g

## The launch's light on the room (world position, colour times energy).
func flash(at: Vector3, colour: Color) -> void:
	for m in _mats:
		m.set_shader_parameter("flash_pos", at)
		m.set_shader_parameter("flash_color", Vector3(colour.r, colour.g, colour.b))

func set_exposure(e: float) -> void:
	exposure = e
	for m in _mats:
		m.set_shader_parameter("exposure", e)

## Slide the door into the wall (1) or shut it (0).
func open_door(open: bool) -> void:
	_door_target = 1.0 if open else 0.0
	set_process(true)

func _process(dt: float) -> void:
	if door == null:
		set_process(false)
		return
	_door_open = move_toward(_door_open, _door_target, dt / 1.1)
	var k := _door_open * _door_open * (3.0 - 2.0 * _door_open)
	door.position = _door_closed + Vector3((DOOR_X1 - DOOR_X0 + 0.05) * k, 0, 0)
	var shut := get_node_or_null("doorway") as StaticBody3D
	if shut:
		shut.process_mode = Node.PROCESS_MODE_DISABLED if _door_open > 0.6 else Node.PROCESS_MODE_INHERIT
	if _door_open == _door_target:
		set_process(false)

## Solid where a child would walk into something: walls, the bed, the
## desk, the shelf, the seedlings' ledge (boxes, not the scanned meshes).
func _colliders() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var x0 := -W / 2.0
	var x1 := W / 2.0
	var boxes := [
		[Vector3(x0 - 0.3, -0.3, -DEPTH - 2.5), Vector3(x1 + 0.3, 0.0, 0.6)],      # floor
		[Vector3(x0 - 0.3, H, -DEPTH - 2.5), Vector3(x1 + 0.3, H + 0.3, 0.6)],      # ceiling
		[Vector3(x0 - 0.3, 0, -DEPTH), Vector3(x0, H, 0.0)],                       # left wall
		[Vector3(x1 - 0.05, 0, -DEPTH), Vector3(x1 + 0.3, H, 0.0)],                # rock
		[Vector3(x0, 0, 0.0), Vector3(x1, H, 0.6)],                                # window wall
		[Vector3(x0, 0, -DEPTH - 0.25), Vector3(DOOR_X0, H, -DEPTH)],              # door wall
		[Vector3(DOOR_X1, 0, -DEPTH - 0.25), Vector3(x1, H, -DEPTH)],
		[Vector3(-1.6, 0, -1.05), Vector3(0.5, 0.48, -0.15)],                      # bed
		[Vector3(1.35, 0, -3.15), Vector3(x1, 0.76, -2.35)],                       # desk
		[Vector3(x0, 0, -3.5), Vector3(x0 + 0.42, 1.9, -2.5)],                     # shelf
		[Vector3(1.3, 0, -0.62), Vector3(x1, 0.78, 0.0)],                          # seedlings
		[Vector3(0.7, 0, -1.15), Vector3(1.2, 0.6, -0.65)],                        # chess table
	]
	for b in boxes:
		var lo: Vector3 = b[0]
		var hi: Vector3 = b[1]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = hi - lo
		cs.shape = sh
		cs.position = (lo + hi) / 2.0
		body.add_child(cs)
	# The doorway, shut until the door slides.
	var shut := StaticBody3D.new()
	shut.name = "doorway"
	add_child(shut)
	var cs2 := CollisionShape3D.new()
	var sh2 := BoxShape3D.new()
	sh2.size = Vector3(DOOR_X1 - DOOR_X0, DOOR_H, 0.25)
	cs2.shape = sh2
	cs2.position = Vector3((DOOR_X0 + DOOR_X1) / 2.0, DOOR_H / 2.0, -DEPTH - 0.12)
	shut.add_child(cs2)
