class_name LiftCar
extends BakedSet
## The Ladder's lift car (art/godot/lift_car.py): steel to the waist, a band
## of windows all round, a skylight, a glass port in the floor, the tether
## outside the starboard (+x) windows. In Godot's axes the door wall faces
## +z (Blender -y), the floor at y = 0.

const D := 1.4
const H := 2.5
const T := 0.08
const DOOR := 0.5
## How far out from the starboard wall the tether runs (its axis).
const TETHER_OUT := 2.6

var door: MeshInstance3D
var tether: MeshInstance3D
var _door_closed := Vector3.ZERO
var _door_open := 0.0
var _door_target := 0.0

func _init() -> void:
	glb = "res://art/slope/lift_car.glb"
	lightmap = "res://art/slope/lift_car_lightmap.png"

func _ready() -> void:
	super._ready()
	door = part("door")
	tether = part("tether")
	if door:
		_door_closed = door.position
	# The tether rides on a boom, out from the starboard wall (closer, it
	# filled the windows).
	if tether:
		tether.position.x += TETHER_OUT - 0.9
	# The tether: steel cable, rough with wear. (As made it is polished
	# metal, and polished metal in the black outside here shows only black.)
	if tether:
		var tm := StandardMaterial3D.new()
		var src := tether.get_active_material(0) as StandardMaterial3D
		if src:
			tm.albedo_texture = src.albedo_texture
			tm.normal_enabled = src.normal_enabled
			tm.normal_texture = src.normal_texture
		tm.albedo_color = Color(1.9, 1.85, 1.8)
		tm.metallic = 0.35
		tm.roughness = 0.55
		tm.uv1_scale = Vector3(1, 1, 1)
		tether.material_override = tm
		tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The car's work lights on the tether outside: two lamps on the roof's
	# edge, one up the cable and one down it, so it reads in the dark as a
	# cable running out of sight both ways.
	for down in [false, true]:
		var l := SpotLight3D.new()
		l.position = Vector3(D + TETHER_OUT - 0.7, H + 0.1, 0.0)
		l.rotation_degrees = Vector3(-80.0 if down else 80.0, -90.0, 0)
		l.light_color = Color(1.0, 0.86, 0.66)
		l.light_energy = 6.0
		l.spot_range = 40.0
		l.spot_angle = 18.0
		l.spot_attenuation = 1.4
		add_child(l)
	# The glass: a faint sheen and the grime of a century on it.
	for g in glass:
		var gm := g.material_override as StandardMaterial3D
		gm.albedo_color = Color(0.5, 0.54, 0.58, 0.06)
	# The strip lights again, live, for the small things the bake leaves
	# out (the radio, the bag, the people): no shadows, the same cool white.
	for z in [-0.95, 0.95]:
		var o := OmniLight3D.new()
		o.position = Vector3(0, H - 0.25, z)
		o.light_color = Color(0.86, 0.92, 1.0)
		o.light_energy = 0.9
		o.omni_range = 3.6
		o.light_specular = 0.4
		add_child(o)
	# Floor, roof, the three window walls (to the head of the windows: the
	# glass holds), the door wall either side of the doorway, the bench,
	# the console.
	solid(Vector3(-D, -0.2, -D), Vector3(D, 0.0, D))
	solid(Vector3(-D, H, -D), Vector3(D, H + 0.2, D))
	solid(Vector3(-D - T, 0, -D), Vector3(-D, H, D))
	solid(Vector3(D, 0, -D), Vector3(D + T, H, D))
	solid(Vector3(-D, 0, -D - T), Vector3(D, H, -D))
	solid(Vector3(-D, 0, D), Vector3(-DOOR, H, D + T))
	solid(Vector3(DOOR, 0, D), Vector3(D, H, D + T))
	_door_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(DOOR * 2.0, 2.05, 0.1)
	cs.shape = bs
	_door_body.position = Vector3(0, 1.02, D + T * 0.5)
	_door_body.add_child(cs)
	add_child(_door_body)
	solid(Vector3(-1.1, 0, -D), Vector3(1.1, 0.5, -D + 0.5))
	solid(Vector3(-D, 0, -0.4), Vector3(-D + 0.45, 0.92, 0.8))
	set_process(false)

var _door_body: StaticBody3D

## Slide the door aside (1) or shut it (0).
func open_door(open: bool) -> void:
	_door_target = 1.0 if open else 0.0
	set_process(true)

func _process(dt: float) -> void:
	_door_open = move_toward(_door_open, _door_target, dt * 0.6)
	var k := smoothstep(0.0, 1.0, _door_open)
	if door:
		door.position = _door_closed + Vector3((DOOR * 2.0 + 0.05) * k, 0, 0)
	_door_body.process_mode = Node.PROCESS_MODE_DISABLED if _door_open > 0.6 else Node.PROCESS_MODE_INHERIT
	_door_body.get_child(0).disabled = _door_open > 0.6
	if _door_open == _door_target:
		set_process(false)
