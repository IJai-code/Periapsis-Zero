class_name BakedSet
extends Node3D
## A set lit by path tracing ahead of time (art/godot/bake_kit.py): every
## surface with a second UV set reads its light from one shared light map
## (game/shaders/home/baked.gdshader); the small things without one are lit
## live and cast their own shadows; glass is drawn as thick glass; and what
## glows (named "tube...") keeps its own emissive material.
##
## Subclasses set `glb` and `lightmap` before entering the tree.

var glb := ""
var lightmap := ""
## How bright the baked light is drawn.
var exposure := 1.0
var root: Node3D
var glass: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []

func _ready() -> void:
	root = (load(glb) as PackedScene).instantiate()
	add_child(root)
	var lm: Texture2D = load(lightmap)
	var shader: Shader = load("res://shaders/home/baked.gdshader")
	var by_mat := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n := String(mi.name)
		if n.begins_with("glass"):
			glass.append(mi)
			mi.material_override = _glass()
			continue
		if n.begins_with("tube"):
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null:
				continue
			if not (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV2):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				continue
			if not by_mat.has(src):
				by_mat[src] = _baked(src, shader, lm)
			mi.set_surface_override_material(s, by_mat[src])
	set_exposure(exposure)

func part(name: String) -> MeshInstance3D:
	return root.find_child(name, true, false) as MeshInstance3D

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

## Thick glass: a faint reflection, the world seen through it.
func _glass() -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.6, 0.66, 0.7, 0.07)
	g.roughness = 0.05
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	return g

func set_exposure(e: float) -> void:
	exposure = e
	for m in _mats:
		m.set_shader_parameter("exposure", e)

## A light that is not in the bake (a flash, a swinging lamp), added to
## every baked surface (world position, colour times energy).
func flash(at: Vector3, colour: Color) -> void:
	for m in _mats:
		m.set_shader_parameter("flash_pos", at)
		m.set_shader_parameter("flash_color", Vector3(colour.r, colour.g, colour.b))

## A solid box (world-aligned in this set's space), for walls and floors.
func solid(lo: Vector3, hi: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (hi - lo).abs()
	cs.shape = bs
	body.position = (lo + hi) / 2.0
	body.add_child(cs)
	add_child(body)
