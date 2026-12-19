// The part of a dawn jet too fine to see grain by grain (DawnJets): a
// soft fan of lit dust standing over the vent, narrow at the vent and
// opening upward as the grains spread, thinning with height as they fall
// back; or, for a comet's (falls 0), a straight column streaming away,
// widening and fading as it goes. An upright card turned to face you round the vent's own up.
// Lit only where it is out of its world's shadow, brightest looking
// toward the sun (dust throws light forward). Added light: sunlit dust
// against an airless sky.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.55, 0.5, 0.45);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 world_center = vec3(0.0);
uniform float world_r = 170.0;
// How hard the vent is blowing (0 to 1).
uniform float strength = 0.0;
uniform float gain = 0.9;
// 1: a fountain whose grains come back down. 0: a jet that escapes.
uniform float falls = 1.0;

varying float lit_lo;
varying float lit_hi;

float sunlit(vec3 at) {
	vec3 p = at - world_center;
	float r = length(p);
	float horizon = -sqrt(max(1.0 - world_r * world_r / (r * r), 0.0));
	return smoothstep(horizon - 0.02, horizon + 0.03, dot(p / r, normalize(sun_dir)));
}

void vertex() {
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - base;
	vec3 side = normalize(cross(up, to_cam));
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 world = base + side * VERTEX.x * w + up * (VERTEX.y + 0.5) * h;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	// The light at its foot and at its top (a jet's top catches the dawn
	// before the ground under it does).
	lit_lo = sunlit(base + up * 0.5);
	lit_hi = sunlit(base + up * h);
	vec3 view = normalize(base - CAMERA_POSITION_WORLD);
	float fwd = pow(max(dot(view, normalize(sun_dir)), 0.0), 6.0);
	float k = 0.55 + 2.2 * fwd;
	lit_lo *= k;
	lit_hi *= k;
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	// Opening upward: a cone of spread, rounded over at the top where the
	// grains turn back.
	float half_w = mix(mix(0.04, 0.95, y), mix(0.05, 0.9, pow(y, 0.7)), falls);
	float across = exp(-pow(x / max(half_w, 0.02), 2.0) * 2.2);
	float fountain = smoothstep(0.0, 0.05, y) * (1.0 - smoothstep(0.45, 1.0, y)) * mix(1.0, 0.35, y);
	float stream = smoothstep(0.0, 0.02, y) * pow(1.0 - y, 1.6);
	float along = mix(stream, fountain, falls);
	// Denser at the middle, where the column is: thinner where fewer go.
	float dense = across * along / max(half_w * 2.4, 0.3);
	float lit = mix(lit_lo, lit_hi, y);
	ALBEDO = tint * lit * dense * strength * gain;
}
