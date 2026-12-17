class_name CradleWorld
extends Node3D
## Cradle, the broken world that is Home (art/godot/cradle.py): the Shelf
## the last city stands on, the fragments drifting round it, the debris,
## the glow of the core far below, the giant that is pulling it all apart
## and the Bleed, Cradle's air streaming up into the sky toward it.
##
## Godot axes: the colony's hall at the origin, its window wall facing
## west (-x) over the Shelf's edge; the pad on the ledge below it.

const SUN := Vector3(-0.5525, 0.2210, -0.8037)
const GIANT := Vector3(-0.86, 0.5, 0.1)
const PAD := Vector3(-70.0, -8.0, -80.0)
const SHELF_CENTRE := Vector3(1250.0, 0.0, 0.0)

var rock: ShaderMaterial
var bleed: MeshInstance3D
var _frags: Array = []

## The bands of Cradle's crust, bottom to top within one pass (each repeats
## every band_m metres): [colour, thickness].
const BANDS := [
	[Color(0.6, 0.42, 0.31), 6.0], [Color(0.64, 0.47, 0.34), 3.0], [Color(0.3, 0.24, 0.24), 1.2],
	[Color(0.7, 0.56, 0.42), 5.0], [Color(0.58, 0.38, 0.28), 7.0], [Color(0.76, 0.66, 0.53), 1.5],
	[Color(0.62, 0.45, 0.33), 4.0], [Color(0.52, 0.36, 0.29), 6.0], [Color(0.42, 0.36, 0.36), 2.0],
	[Color(0.68, 0.52, 0.38), 8.0], [Color(0.6, 0.4, 0.3), 3.0], [Color(0.74, 0.62, 0.48), 2.5],
	[Color(0.56, 0.4, 0.31), 5.0], [Color(0.34, 0.27, 0.26), 1.0], [Color(0.66, 0.5, 0.37), 6.0],
]

func _ready() -> void:
	rock = ShaderMaterial.new()
	rock.shader = load("res://shaders/home/cradle_rock.gdshader")
	rock.set_shader_parameter("strata", _strata())
	rock.set_shader_parameter("wall_tex", load("res://art/home/tex/dark_rock_02_diff_1k.jpg"))
	rock.set_shader_parameter("wall_nor", load("res://art/home/tex/dark_rock_02_nor_gl_1k.jpg"))
	rock.set_shader_parameter("top_tex", load("res://art/home/tex/rocks_ground_06_diff_1k.jpg"))
	rock.set_shader_parameter("top_nor", load("res://art/home/tex/rocks_ground_06_nor_gl_1k.jpg"))
	rock.set_shader_parameter("sun_world", SUN)
	var top := rock.duplicate() as ShaderMaterial
	top.set_shader_parameter("use_map", true)
	top.set_shader_parameter("macro_map", load("res://art/home/shelf_map.png"))
	for part in ["shelf_near", "shelf_far", "shelf_skirt"]:
		_place(part, Transform3D.IDENTITY, top if part != "shelf_skirt" else rock)
	# Fragments: near enough to see their strata, far enough to be scenery,
	# and a few vast ones far out (scaled: the same rock, bigger).
	var frags := [
		["frag_c", Vector3(-900, -260, -340), 1.0, 0.4],
		["frag_a", Vector3(-2300, -120, -1000), 1.0, 1.9],
		["frag_b", Vector3(-1500, 240, 1150), 0.9, 4.0],
		["frag_c", Vector3(-4200, 900, -2600), 1.6, 2.2],
		["frag_a", Vector3(-7600, 650, 2700), 2.4, 0.3],
		["frag_b", Vector3(-9400, -1300, -4300), 3.0, 5.1],
		["frag_b", Vector3(4600, 450, -2300), 2.0, 1.2],
		["frag_a", Vector3(3800, -700, 3100), 1.7, 3.3],
		["frag_c", Vector3(-2600, -1600, 1800), 1.2, 0.9],
	]
	var i := 0
	for f in frags:
		# Tilted: broken pieces do not float level.
		var tilt := deg_to_rad(6.0 + 16.0 * absf(sin(i * 2.3 + 0.4)))
		var b := Basis(Vector3.UP, f[3]).rotated(Vector3(cos(i * 1.9), 0, sin(i * 1.9)), tilt).scaled(Vector3.ONE * f[2])
		var n := _place(f[0], Transform3D(b, f[1]), rock)
		_frags.append([n, n.transform, 0.004 + 0.003 * (i % 3), i * 1.3])
		i += 1
	_debris()
	_core()
	_bleed()

func _strata() -> Texture2D:
	var g := Gradient.new()
	var total := 0.0
	for b in BANDS:
		total += b[1]
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	var at := 0.0
	for b in BANDS:
		# A hard edge each side (strata are laid down, not blended).
		offs.append(at / total + 0.0005)
		cols.append(b[0])
		at += b[1]
		offs.append(at / total - 0.0005)
		cols.append(b[0])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 512
	return t

func _place(part: String, xf: Transform3D, mat: Material) -> Node3D:
	var n: Node3D = (load("res://art/home/%s.glb" % part) as PackedScene).instantiate()
	n.transform = xf
	add_child(n)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		# Fragments far off throw no shadow anyone can see.
		if not part.begins_with("shelf"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part != "shelf_near":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func _process(_dt: float) -> void:
	# The fragments drift, as a big thing does: a fraction of a degree a
	# minute, and a slow bob.
	var t := Time.get_ticks_msec() * 0.001
	for f in _frags:
		var n: Node3D = f[0]
		var xf: Transform3D = f[1]
		n.transform = Transform3D(xf.basis.rotated(Vector3.UP, t * f[2] * 0.02), xf.origin + Vector3(0, sin(t * 0.05 + f[3]) * 6.0, 0))

## Rock torn off when Cradle broke: a cloud of it in the void off the
## Shelf's edge, from car-sized to hill-sized.
func _debris() -> void:
	var src: Node3D = (load("res://art/ph/ph-moon_rock_01.glb") as PackedScene).instantiate()
	var mi0: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mi0.mesh
	var count := 260 if not Flow.lite() else 150
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for k in count:
		var d := rng.randf_range(260.0, 3200.0)
		var a := rng.randf_range(PI * 0.55, PI * 1.45)
		var p := Vector3(cos(a) * d, rng.randf_range(-900.0, 500.0) * (d / 3200.0) - 60.0, sin(a) * d)
		var s := pow(rng.randf(), 3.0) * 45.0 + 2.0
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * s)
		mm.set_instance_transform(k, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = rock
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	src.free()

## The core, far below: a disc of light under everything.
func _core() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(26000, 26000)
	q.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/home/core_glow.gdshader")
	q.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(-3000, -7000, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## The Bleed: a ribbon (two crossed strips, so it has body from any side)
## along a curve from deep in the void below the Shelf's west edge, up
## across the sky into the giant.
const BLEED_A := Vector3(-9000, -9000, -4200)
const BLEED_C := Vector3(-15000, 1500, 2600)

static func bleed_end() -> Vector3:
	return GIANT.normalized() * 30000.0 + Vector3(0, 0, 2000)

## A point along the Bleed's spine (0 deep below, 1 at the giant).
static func bleed_point(t: float) -> Vector3:
	return BLEED_A.lerp(BLEED_C, t).lerp(BLEED_C.lerp(bleed_end(), t), t)

func _bleed() -> void:
	var a := BLEED_A
	var c := BLEED_C
	var b := bleed_end()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 160
	var pts: Array[Vector3] = []
	for k in seg + 1:
		var t := float(k) / seg
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	for strip in 2:
		for k in seg:
			var t0 := float(k) / seg
			var t1 := float(k + 1) / seg
			var p0 := pts[k]
			var p1 := pts[k + 1]
			var along := (p1 - p0).normalized()
			var side := along.cross(Vector3.UP).normalized()
			if strip == 1:
				side = along.cross(side).normalized()
			var w0 := lerpf(900.0, 5200.0, pow(t0, 1.2))
			var w1 := lerpf(900.0, 5200.0, pow(t1, 1.2))
			var q := [p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1]
			var uv := [Vector2(t0, 0), Vector2(t0, 1), Vector2(t1, 1), Vector2(t1, 0)]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uv[idx])
				st.add_vertex(q[idx])
	bleed = MeshInstance3D.new()
	bleed.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/home/bleed.gdshader")
	bleed.material_override = mat
	bleed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bleed.extra_cull_margin = 40000.0
	add_child(bleed)

## The sky: the Reach's own star map and its giant, here huge and close.
static func sky_material() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/reach/sky.gdshader")
	sm.set_shader_parameter("panorama", load("res://art/sky/space-reach.jpg"))
	sm.set_shader_parameter("giant_map", load("res://art/sky/giant.jpg"))
	sm.set_shader_parameter("ring_map", load("res://art/sky/giant-rings.png"))
	sm.set_shader_parameter("giant_dir", GIANT.normalized())
	sm.set_shader_parameter("giant_size", 0.36)
	sm.set_shader_parameter("giant_gain", 1.1)
	sm.set_shader_parameter("giant_axis", Vector3(0.35, 1.0, -0.2))
	sm.set_shader_parameter("panorama_gain", 0.9)
	return sm
