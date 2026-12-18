class_name LastHouse
extends Node3D
## The Last House's set (art/godot/last_house.py): the pilot's family's
## quarters on Cradle's Shelf, its light baked into one map and drawn as
## Wren's room is (game/shaders/home/baked.gdshader). What moves is left
## live: the four pressure doors, the window's glass (frost grows on it),
## the core, the wall clocks' faces, the roof hatch.
##
## Blender's (x, y, z) is (x, z, -y) here: the window wall faces +Z.

## Where things are, in this node's space (from the build script).
const CORE := Vector3(3.7, -2.08, -9.3)
const WATER := Vector3(1.27, -1.33, -9.52)
const LADDER := Vector3(-0.4, 0.0, -10.03)
const START := Vector3(0.9, 0.0, -1.2)
const CLOCKS := {"clock_cr": [Vector3(0.0, 2.15, -4.96), Vector3(0, 0, 1)], "clock_hall": [Vector3(0.67, 1.95, -8.9), Vector3(-1, 0, 0)],
		"clock_cellar": [Vector3(4.87, -0.95, -9.3), Vector3(-1, 0, 0)]}

var glass: MeshInstance3D
var core: MeshInstance3D
var doors := {}
var clocks := {}
var exposure := 1.0
var _mats: Array[ShaderMaterial] = []
var _frost: StandardMaterial3D

func _ready() -> void:
	var scene: Node3D = (load("res://art/lasthouse/last_house.glb") as PackedScene).instantiate()
	add_child(scene)
	var lm: Texture2D = load("res://art/lasthouse/last_house_lightmap.png")
	var shader: Shader = load("res://shaders/home/baked.gdshader")
	var by_mat := {}
	var solid := StaticBody3D.new()
	solid.name = "solid"
	add_child(solid)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.begins_with("glass"):
			glass = mi
			_glass(mi)
			continue
		if nm == "core":
			core = mi
			continue
		if nm.begins_with("door_"):
			doors[nm] = mi
			_door_body(mi)
			continue
		if nm.begins_with("clock_"):
			clocks[nm] = mi
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null or not (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV2):
				continue
			if not by_mat.has(src):
				by_mat[src] = _baked(src, shader, lm)
			mi.set_surface_override_material(s, by_mat[src])
		# Walls, floors, ceilings, steps and the big furniture are solid; the
		# small things are not (you brush past a thermos).
		if _is_structure(nm):
			_solid(solid, mi)
	_ramp(solid)
	_lights()
	_core_glow()
	set_exposure(exposure)

static func _is_structure(nm: String) -> bool:
	for p in ["cr_", "hall_", "stair", "cellar_", "kitchen", "win_", "table", "daybed", "bookshelf", "cradle", "crate_", "chair"]:
		if nm.begins_with(p):
			return true
	return false

## A mesh's own shape for the big flat things; a box round the rest.
func _solid(body: StaticBody3D, mi: MeshInstance3D) -> void:
	var xf := global_transform.affine_inverse() * mi.global_transform
	var nm := String(mi.name)
	var cs := CollisionShape3D.new()
	if nm.begins_with("table") or nm.begins_with("daybed") or nm.begins_with("bookshelf") or nm.begins_with("crate_") or nm.begins_with("chair"):
		var aabb := mi.get_aabb()
		var b := BoxShape3D.new()
		b.size = aabb.size
		cs.shape = b
		cs.transform = xf * Transform3D(Basis.IDENTITY, aabb.get_center())
	else:
		cs.shape = mi.mesh.create_trimesh_shape()
		cs.transform = xf
	body.add_child(cs)

## The stair down: walked as a slope (the steps are drawn, the ramp is felt).
func _ramp(body: StaticBody3D) -> void:
	var top := Vector3(0.75, 0.0, -7.6)
	var bottom := Vector3(3.35, -2.7, -7.6)
	var run := bottom - top
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(run.length(), 0.1, 1.2)
	cs.shape = b
	cs.transform = Transform3D(Basis(Vector3.BACK, atan2(run.y, run.x)), (top + bottom) / 2.0 + Vector3(0, -0.05, 0))
	body.add_child(cs)

func _door_body(mi: MeshInstance3D) -> void:
	var sb := StaticBody3D.new()
	sb.name = "solid_" + mi.name
	mi.add_child(sb)
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_convex_shape()
	sb.add_child(cs)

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
	_mats.append(m)
	return m

## The window: pressure glass, and the frost that grows on its inside as
## the house goes wrong (frost 0..1).
func _glass(mi: MeshInstance3D) -> void:
	_frost = StandardMaterial3D.new()
	_frost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frost.albedo_color = Color(0.6, 0.66, 0.7, 0.07)
	_frost.roughness = 0.05
	_frost.metallic_specular = 0.9
	_frost.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = _frost

func set_frost(k: float) -> void:
	if _frost:
		_frost.albedo_color = Color(0.6, 0.66, 0.7, 0.07).lerp(Color(0.86, 0.9, 0.95, 0.78), clampf(k, 0.0, 1.0))
		_frost.roughness = lerpf(0.05, 0.85, k)

## Live light for what is not baked (the small scanned things, the
## people): each matches a lamp in the bake (art/godot/last_house.py).
func _lights() -> void:
	var g := DirectionalLight3D.new()
	g.basis = Basis.looking_at(-Vector3(0.0, 0.25, 1.0).normalized(), Vector3.UP)
	g.light_color = Color(0.74, 0.84, 1.0)
	g.light_energy = 0.9
	g.shadow_enabled = true
	g.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	g.directional_shadow_max_distance = 10.0
	g.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(g)
	for spec in [[Vector3(-1.4, 2.4, -2.2), Color(1.0, 0.91, 0.8), 1.6, 4.5], [Vector3(1.4, 2.4, -2.2), Color(1.0, 0.91, 0.8), 1.6, 4.5],
			[Vector3(0.45, 1.95, -5.8), Color(1.0, 0.78, 0.55), 0.8, 3.0], [Vector3(0.45, 1.95, -9.0), Color(1.0, 0.78, 0.55), 0.8, 3.0],
			[Vector3(3.0, -0.5, -8.6), Color(0.85, 0.92, 1.0), 0.9, 4.5],
			[Vector3(-3.0, 1.25, -7.75), Color(1.0, 0.62, 0.34), 1.2, 3.5]]:
		var l := OmniLight3D.new()
		l.position = spec[0]
		l.light_color = spec[1]
		l.light_energy = spec[2]
		l.omni_range = spec[3]
		l.shadow_enabled = false
		add_child(l)

## The core: a cold light that breathes, lighting the cellar live.
var _core_light: OmniLight3D
func _core_glow() -> void:
	if core == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.5, 0.6)
	m.emission_enabled = true
	m.emission = Color(0.35, 0.85, 1.0)
	m.emission_energy_multiplier = 3.0
	core.material_override = m
	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(0.4, 0.85, 1.0)
	_core_light.light_energy = 0.6
	_core_light.omni_range = 4.0
	_core_light.shadow_enabled = false
	core.add_child(_core_light)

func set_exposure(e: float) -> void:
	exposure = e
	for m in _mats:
		m.set_shader_parameter("exposure", e)
