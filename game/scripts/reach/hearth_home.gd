class_name HearthHome
## A home in Hearth (art/godot/hearth_home.py): crater stone, timber, a
## steel vault. Lit live (the sun moves over Hearth), with its ambient
## occlusion baked to a second UV set and laid on its materials here;
## solid as a few plain shapes, not its every triangle; smoke from the
## stove's flue; the lamp over the door.

const SIZE := {"a": Vector2(7.0, 5.0), "b": Vector2(8.4, 5.0)}
## Materials already given their occlusion, per source material.
static var _done := {}

static func dress(n: Node3D, variant: String) -> void:
	occlusion(n, "res://art/hearth/home_%s_ao.png" % variant, variant)
	_solid(n, variant)
	_smoke(n, variant)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.35, SIZE[variant].y / 2 + 0.45)
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 0.9
	lamp.omni_range = 6.0
	lamp.shadow_enabled = false
	n.add_child(lamp)

## Any Hearth piece's baked occlusion (its second UV set) laid on its own
## materials, once per piece and material.
static func occlusion(n: Node3D, path: String, key_prefix: String) -> void:
	var ao: Texture2D = load(path)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			if not (mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2):
				continue
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null:
				continue
			var key := "%s/%d" % [key_prefix, src.get_instance_id()]
			if not _done.has(key):
				var m := src.duplicate() as StandardMaterial3D
				m.ao_enabled = true
				m.ao_texture = ao
				m.ao_on_uv2 = true
				m.ao_light_affect = 0.35
				_done[key] = m
			mi.set_surface_override_material(i, _done[key])
		if mi.name.ends_with("_glass") or mi.name.contains("hh_glow"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The rooms behind the windows: a lamp's warmth, not a light box.
		if mi.name.contains("hh_glow"):
			mi.material_override = _room()

static var _room_mat: StandardMaterial3D
static func _room() -> StandardMaterial3D:
	if _room_mat == null:
		_room_mat = StandardMaterial3D.new()
		_room_mat.albedo_color = Color(0.05, 0.035, 0.025)
		_room_mat.emission_enabled = true
		_room_mat.emission = Color(1.0, 0.62, 0.32)
		_room_mat.emission_energy_multiplier = 0.35
		_room_mat.roughness = 1.0
	return _room_mat

## The walls as one box, the porch a deck with a lip to step up, the tank.
static func _solid(n: Node3D, variant: String) -> void:
	var s: Vector2 = SIZE[variant]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	n.add_child(body)
	var add := func(shape: Shape3D, at: Vector3) -> void:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = at
		body.add_child(cs)
	var walls := BoxShape3D.new()
	walls.size = Vector3(s.x, 3.8, s.y)
	add.call(walls, Vector3(0, 1.9, 0))
	var px := 2.7 if variant == "a" else 3.2
	var deck := BoxShape3D.new()
	deck.size = Vector3(px * 2.0, 0.3, 2.1)
	add.call(deck, Vector3(0, 0.15, s.y / 2 + 1.05))
	# A wedge up onto the deck's front edge, so it is walked onto.
	var lip := ConvexPolygonShape3D.new()
	var z0 := s.y / 2 + 2.1
	lip.points = PackedVector3Array([Vector3(-px, 0.0, z0), Vector3(px, 0.0, z0), Vector3(-px, 0.3, z0), Vector3(px, 0.3, z0),
		Vector3(-px, 0.0, z0 + 0.7), Vector3(px, 0.0, z0 + 0.7)])
	add.call(lip, Vector3.ZERO)
	var tank := CylinderShape3D.new()
	tank.radius = 0.75
	tank.height = 2.0
	add.call(tank, Vector3(s.x / 2 + 0.85, 1.0, -0.9))

static func _smoke(n: Node3D, variant: String) -> void:
	var s: Vector2 = SIZE[variant]
	var p := VerdanceSite._mist(Vector3(s.x / 2 - 1.4, 5.2, -1.1))
	p.amount = 14
	p.lifetime = 7.0
	p.emission_box_extents = Vector3(0.08, 0.05, 0.08)
	p.spread = 12.0
	p.gravity = Vector3(0.12, 0.35, 0.0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.2
	((p.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(0.7, 0.7, 0.72, 0.2)
	n.add_child(p)
