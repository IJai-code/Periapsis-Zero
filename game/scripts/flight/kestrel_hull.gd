class_name KestrelHull
## The Kestrel's outside in its baked paint (art/godot/kestrel_bake.py):
## one atlas over her six big pieces, with the panel tones, grime, streaks,
## worn edges, the scorched belly and the bells' heat tint painted in, in
## place of scans projected across her. Lamps, glass and the pitot keep
## their own materials (Surfaces).
##
## The paint is baked a neutral grey (0.8, linear) so a livery tints it.

const PARTS := ["fuselage", "pod_L", "pod_R", "wing_L", "wing_R", "canopy_frame"]
const ALBEDO := "res://art/kestrel/hull_albedo.png"
const ORM := "res://art/kestrel/hull_orm.png"
const NORMAL := "res://art/kestrel/hull_normal.png"
## Materials left to Surfaces: they glow or are glass.
const KEEP := ["canopy", "glass", "glow_engine", "nav_red", "nav_green", "nav_white"]
const PAINTS := ["paint_grey", "paint_dark"]

static var _made := {}

static func ready() -> bool:
	return ResourceLoader.exists(ALBEDO) and ResourceLoader.exists(ORM) and ResourceLoader.exists(NORMAL)

## Puts the baked paint on a model from Hull.model("kestrel"), in the
## livery given (Season.LIVERIES' second and third colours), or the
## first season's when none is.
static func apply(root: Node, paint := Color(0.47, 0.48, 0.47), stripe := Color(0.66, 0.34, 0.16)) -> void:
	if not ready():
		return
	for name in PARTS:
		var mi := root.find_child(name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := String(src.resource_name).get_slice(".", 0)
			if key in KEEP:
				continue
			var tint := Color.WHITE
			if key == "paint_grey":
				tint = _tint(paint)
			elif key == "paint_dark":
				tint = _tint(stripe)
			mi.set_surface_override_material(i, _material(tint))

## The colour that turns the baked neutral into `c`: (c in linear) / 0.8,
## back in sRGB as a material's colour is given.
static func _tint(c: Color) -> Color:
	var l := c.srgb_to_linear()
	return Color(l.r / 0.8, l.g / 0.8, l.b / 0.8).linear_to_srgb()

static func _material(tint: Color) -> ORMMaterial3D:
	var k := tint.to_html(false)
	if _made.has(k):
		return _made[k]
	var m := ORMMaterial3D.new()
	m.resource_name = "kestrel_hull"
	m.albedo_texture = load(ALBEDO)
	m.albedo_color = tint
	m.orm_texture = load(ORM)
	# The texture's channels are the values: these only multiply them.
	m.metallic = 1.0
	m.roughness = 1.0
	m.ao_enabled = true
	m.ao_light_affect = 0.25
	m.normal_enabled = true
	m.normal_texture = load(NORMAL)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_made[k] = m
	return m
