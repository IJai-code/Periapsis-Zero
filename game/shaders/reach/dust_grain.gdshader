// A grain of dust thrown up by a dawn jet (DawnJets), drawn as a soft
// billboard. Lit by the Lantern only where the grain is out of its world's
// shadow; brightest looking toward the sun (dust throws light forward).
// Added to what is behind it: sunlit dust is light.
// Far off, a grain is never smaller than a couple of pixels: it grows and
// fades together, so a plume reads from space as a lit fountain rather
// than vanishing, and its light does not grow with it.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.55, 0.5, 0.45);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 world_center = vec3(0.0);
uniform float world_r = 170.0;
uniform float gain = 2.4;
// The smallest size a grain is drawn at, as a share of its distance.
uniform float min_angle = 0.0016;

varying float lit;
varying float fade;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float dist = length(centre - CAMERA_POSITION_WORLD);
	float grow = max(1.0, dist * min_angle / max(size, 1e-3));
	fade = 1.0 / grow;
	mat4 bb = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), vec4(centre, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb * mat4(vec4(size * grow, 0.0, 0.0, 0.0), vec4(0.0, size * grow, 0.0, 0.0), vec4(0.0, 0.0, size * grow, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// In the world's shadow: the sun below this point's horizon, allowing
	// for its height (a grain high over the dawn line catches the light
	// before the ground under it does).
	vec3 p = centre - world_center;
	float r = length(p);
	float horizon = -sqrt(max(1.0 - world_r * world_r / (r * r), 0.0));
	lit = smoothstep(horizon - 0.02, horizon + 0.03, dot(p / r, normalize(sun_dir)));
	vec3 view = normalize(centre - CAMERA_POSITION_WORLD);
	float fwd = pow(max(dot(view, normalize(sun_dir)), 0.0), 6.0);
	lit *= 0.55 + 2.2 * fwd;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = exp(-dot(q, q) * 3.2) * smoothstep(1.0, 0.7, length(q));
	ALBEDO = tint * COLOR.rgb * lit * gain;
	ALPHA = a * COLOR.a * mix(fade, 1.0, 0.25);
}
