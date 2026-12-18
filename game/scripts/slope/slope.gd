class_name Slope
extends Node3D
## The Slope: the Founders' Ladder, a tether hung from a station over the
## Nadir down toward its horizon, ridden stop by stop. Each stop deeper the
## sky closes to a cone overhead and home's clock runs faster
## (docs/periapsis-zero.md).
##
## Beats (Flow.beat): "view:<stop>:<yaw>:<pitch>[:fov]" a still for shots.

## Per stop: the escape cone's half-angle (radians), the blueshift the eye
## sees, home time per pilot minute (in days).
const STOPS := [
	{"name": "the Spindle", "cone": 1.25, "boost": 1.15, "home_days": 61.0},
	{"name": "Stop one", "cone": 0.8, "boost": 1.5, "home_days": 365.0},
	{"name": "Stop two", "cone": 0.42, "boost": 2.2, "home_days": 2920.0},
	{"name": "Stop three", "cone": 0.17, "boost": 3.4, "home_days": 14600.0},
]

var env: Environment
var sky_mat: ShaderMaterial
var cam: Camera3D

func _ready() -> void:
	_environment()
	var beat := String(Flow.beat)
	if beat.begins_with("view:"):
		var p := beat.split(":")
		set_stop(int(p[1]) if p.size() > 1 else 0)
		cam = Camera3D.new()
		cam.fov = float(p[4]) if p.size() > 4 else 75.0
		add_child(cam)
		cam.rotation_degrees = Vector3(float(p[3]) if p.size() > 3 else 20.0, float(p[2]) if p.size() > 2 else 0.0, 0.0)
		cam.position = Vector3(0, 1.7, 0)
		cam.make_current()
	Flow.scene_ready()

func set_stop(i: int) -> void:
	var s: Dictionary = STOPS[clampi(i, 0, STOPS.size() - 1)]
	sky_mat.set_shader_parameter("cone", s.cone)
	sky_mat.set_shader_parameter("boost", s.boost)

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/slope/horizon_sky.gdshader")
	sky_mat.set_shader_parameter("panorama", load("res://art/sky/space-reach.jpg"))
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.7, 0.9)
	env.ambient_light_energy = 0.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
