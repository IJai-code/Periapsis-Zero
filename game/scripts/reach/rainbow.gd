class_name Rainbow
extends MeshInstance3D
## The bow opposite the Lantern when it shines on falling rain: on Verdance
## at the back of a shower, as the cloud breaks over the last of the rain.
##
## The angles are water's. With a refractive index of 1.343 at 405 nm and
## 1.330 at 700 nm (measured, 20 C), the rays that leave a drop after one
## internal reflection pile up at 40.7 to 42.5 degrees from the point
## opposite the sun (violet inside, red outside), and after two at 50.1 to
## 53.4 degrees (reversed, and about 43% as bright). Between them the sky is
## darker. Our Sun is half a degree across and the colours stay apart; the
## Lantern is 6.4 degrees across from Verdance, which blurs them into one
## broad pale arc with a copper rim, as a big sun really would.
##
## PROFILE is that blurred brightness, linear RGB, every half degree from 0
## to 64 degrees, worked out offline by art/godot/rainbow_profile.py: nine
## wavelengths from 405 to 700 nm, each a caustic at its own angle
## (brightness 1/sqrt(depth inside the bow), easing over 6 degrees), turned
## into colour by the CIE 1931 curves and smeared over the Lantern's disc.

## How far out the bow hangs: ground nearer than this hides it.
const SHELL := 220.0

const PROFILE := [
	0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.001,
	0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001,
	0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.001, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002, 0.002,
	0.002, 0.002, 0.002, 0.003, 0.002, 0.003, 0.003, 0.003, 0.003, 0.003, 0.003, 0.003, 0.003, 0.003, 0.003, 0.004, 0.003, 0.004, 0.004, 0.004, 0.004, 0.004, 0.004, 0.005,
	0.005, 0.005, 0.005, 0.005, 0.005, 0.005, 0.006, 0.005, 0.006, 0.006, 0.006, 0.007, 0.007, 0.007, 0.007, 0.008, 0.007, 0.008, 0.008, 0.008, 0.009, 0.009, 0.009, 0.010,
	0.010, 0.010, 0.011, 0.011, 0.011, 0.012, 0.012, 0.012, 0.013, 0.014, 0.013, 0.014, 0.015, 0.014, 0.016, 0.016, 0.016, 0.017, 0.018, 0.017, 0.019, 0.020, 0.019, 0.021,
	0.022, 0.021, 0.023, 0.024, 0.023, 0.026, 0.027, 0.026, 0.028, 0.030, 0.028, 0.031, 0.033, 0.031, 0.034, 0.036, 0.034, 0.038, 0.040, 0.038, 0.042, 0.044, 0.042, 0.047,
	0.049, 0.047, 0.052, 0.054, 0.052, 0.058, 0.060, 0.057, 0.064, 0.066, 0.064, 0.071, 0.074, 0.071, 0.079, 0.082, 0.079, 0.088, 0.091, 0.088, 0.099, 0.102, 0.098, 0.110,
	0.113, 0.109, 0.123, 0.127, 0.122, 0.139, 0.142, 0.137, 0.156, 0.159, 0.154, 0.176, 0.179, 0.174, 0.199, 0.201, 0.196, 0.226, 0.227, 0.222, 0.258, 0.258, 0.253, 0.297,
	0.294, 0.289, 0.343, 0.336, 0.333, 0.403, 0.388, 0.387, 0.481, 0.452, 0.456, 0.597, 0.522, 0.561, 0.703, 0.632, 0.721, 0.766, 0.850, 0.790, 0.809, 0.983, 0.840, 0.785,
	1.000, 0.799, 0.797, 0.933, 0.834, 0.664, 0.965, 0.741, 0.641, 0.933, 0.720, 0.602, 0.797, 0.640, 0.489, 0.684, 0.548, 0.311, 0.615, 0.481, 0.218, 0.553, 0.308, 0.125,
	0.338, 0.177, 0.000, 0.178, 0.045, 0.000, 0.028, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.022, 0.000, 0.000,
	0.120, 0.006, 0.000, 0.209, 0.057, 0.000, 0.243, 0.109, 0.006, 0.265, 0.186, 0.022, 0.347, 0.214, 0.065, 0.394, 0.278, 0.106, 0.404, 0.291, 0.183, 0.388, 0.350, 0.230,
	0.384, 0.351, 0.253, 0.409, 0.345, 0.271, 0.392, 0.366, 0.285, 0.330, 0.345, 0.356, 0.244, 0.327, 0.347, 0.196, 0.265, 0.336, 0.173, 0.212, 0.313, 0.158, 0.171, 0.294,
	0.137, 0.148, 0.233, 0.119, 0.129, 0.191, 0.105, 0.113, 0.162, 0.092, 0.099, 0.139, 0.082, 0.087, 0.120, 0.073, 0.077, 0.105, 0.065, 0.068, 0.092, 0.058, 0.061, 0.081,
	0.052, 0.054, 0.072, 0.046, 0.049, 0.064, 0.042, 0.043, 0.057, 0.037, 0.039, 0.051, 0.034, 0.035, 0.045, 0.030, 0.031, 0.040, 0.027, 0.028, 0.036, 0.025, 0.025, 0.033,
]

var _mat: ShaderMaterial

static func make() -> Rainbow:
	var r := Rainbow.new()
	r.name = "Rainbow"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 48
	sm.rings = 24
	r.mesh = sm
	r.scale = Vector3.ONE * SHELL
	var img := Image.create_empty(128, 1, false, Image.FORMAT_RGBF)
	for i in 128:
		img.set_pixel(i, 0, Color(PROFILE[i * 3], PROFILE[i * 3 + 1], PROFILE[i * 3 + 2]))
	r._mat = ShaderMaterial.new()
	r._mat.shader = load("res://shaders/reach/rainbow.gdshader")
	r._mat.set_shader_parameter("bow", ImageTexture.create_from_image(img))
	# With the rain, after the sky, the air and the clouds.
	r._mat.render_priority = 6
	r.material_override = r._mat
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.ignore_occlusion_culling = true
	r.extra_cull_margin = SHELL
	r.visible = false
	return r

## Where the camera is, with the sunlight toward the sun and how bright the
## bow is (0 hides it).
func show_at(at: Vector3, to_sun: Vector3, light: Color, strength: float) -> void:
	visible = strength > 0.003
	if not visible:
		return
	global_position = at
	global_basis = Basis.IDENTITY.scaled(Vector3.ONE * SHELL)
	_mat.set_shader_parameter("sun_dir", to_sun.normalized())
	_mat.set_shader_parameter("light", Vector3(light.r, light.g, light.b) * strength)
