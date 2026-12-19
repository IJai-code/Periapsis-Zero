class_name KestrelSkin
## The Kestrel's cockpit in real materials: scans (ambientCG, CC0) laid on
## its parts by their material names, mapped in the cockpit's own space
## (triplanar, local), so they ride with her as she turns. Its shape is
## art/godot/kestrel_cockpit.py's, untouched: the screens, dials and seat
## the ship's code knows by name stay where they are.
##
## [scan, tint, metallic, scale (repeats per metre)]
const SKIN := {
	"cockpit_paint": ["MetalPlates013", Color(0.62, 0.64, 0.62), 0.25, 1.2],
	"beam": ["MetalPlates013", Color(0.3, 0.31, 0.32), 0.45, 1.4],
	"bezel_inner": ["Metal027", Color(0.26, 0.27, 0.28), 0.7, 3.0],
	"metal": ["Metal027", Color(0.75, 0.75, 0.74), 0.85, 2.0],
	"metal_dark": ["Metal027", Color(0.22, 0.22, 0.23), 0.8, 2.0],
	"anodized": ["Metal027", Color(0.34, 0.4, 0.46), 0.75, 2.5],
	"pipe_steel": ["Metal027", Color(0.6, 0.6, 0.6), 0.85, 3.0],
	"guard": ["Metal027", Color(0.4, 0.4, 0.4), 0.8, 2.0],
	"floor": ["DiamondPlate008C", Color(0.5, 0.5, 0.5), 0.8, 1.6],
	"grate": ["DiamondPlate008C", Color(0.35, 0.35, 0.35), 0.8, 2.2],
	"padding": ["Fabric030", Color(0.32, 0.3, 0.28), 0.0, 2.6],
	# The roof's quilted lining: the same cloth in the light grey of an
	# aircraft's headliner, so its pillows read in the light from the canopy.
	"headliner": ["Fabric030", Color(0.62, 0.61, 0.58), 0.0, 3.2],
	"harness": ["Fabric030", Color(0.5, 0.36, 0.18), 0.0, 4.0],
	"rubber": ["Rubber004", Color(0.25, 0.25, 0.25), 0.0, 3.0],
	"cable": ["Rubber004", Color(0.2, 0.2, 0.2), 0.0, 5.0],
	"paint_ember": ["PaintedMetal004", Color(0.95, 0.9, 0.85), 0.3, 1.6],
	"extinguisher": ["PaintedMetal004", Color(1.0, 0.95, 0.95), 0.3, 2.5],
}

static var _made := {}
## The cockpit's baked occlusion (art/godot/kestrel_cockpit.py), on the
## second UV set of every part that has one.
const AO := "res://art/kestrel/cockpit_ao.png"

static func apply(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := String(src.resource_name).trim_prefix("cockpit_")
			if not SKIN.has(key) and SKIN.has("cockpit_" + key):
				key = "cockpit_" + key
			if not SKIN.has(key):
				continue
			var ao: bool = mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2 and ResourceLoader.exists(AO)
			var made := key + ("/ao" if ao else "")
			if not _made.has(made):
				_made[made] = _material(SKIN[key], ao)
			mi.set_surface_override_material(i, _made[made])

static func _material(spec: Array, ao := false) -> StandardMaterial3D:
	var id: String = spec[0]
	var m := StandardMaterial3D.new()
	m.resource_name = "kestrel_" + id
	m.albedo_texture = load("res://art/kestrel/tex/%s_col.jpg" % id)
	m.albedo_color = spec[1]
	m.normal_enabled = true
	m.normal_texture = load("res://art/kestrel/tex/%s_nrm.jpg" % id)
	m.normal_scale = 0.8
	m.roughness_texture = load("res://art/kestrel/tex/%s_rgh.jpg" % id)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.metallic = spec[2]
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 2.0
	m.uv1_scale = Vector3.ONE * float(spec[3])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ao:
		m.ao_enabled = true
		m.ao_texture = load(AO)
		m.ao_on_uv2 = true
		# Mostly the sky's light it takes away; a little of the sun's and
		# the lamps', as a corner shades a direct light too.
		m.ao_light_affect = 0.4
	return m
