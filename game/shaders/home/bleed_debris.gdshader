shader_type spatial;
render_mode world_vertex_coords;
// Rock torn off Cradle, carried up the Bleed toward the giant: each piece
// rides the stream's curve (a quadratic from a through c to b), placed and
// tumbled on the GPU, so a sky full of it costs no script a frame.
// INSTANCE_CUSTOM: r = where along (0..1), g/b = across the stream (-1..1),
// a = its own speed and spin.

uniform vec3 a;
uniform vec3 b;
uniform vec3 c;
uniform float trip_s = 2400.0;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;

varying float lit_k;

vec3 curve(float t) {
	return mix(mix(a, c, t), mix(c, b, t), t);
}

void vertex() {
	float k = INSTANCE_CUSTOM.a;
	float t = fract(INSTANCE_CUSTOM.r + TIME / (trip_s * mix(0.7, 1.4, k)));
	vec3 p = curve(t);
	vec3 fwd = normalize(curve(min(t + 0.01, 1.0)) - curve(max(t - 0.01, 0.0)));
	vec3 side = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, fwd);
	float w = mix(420.0, 2600.0, t);
	// Tumbling, slowly, about its own middle (VERTEX is already turned and
	// scaled by the instance; the instance's origin is the world's).
	float s = TIME * mix(0.02, 0.09, k);
	mat3 spin = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s)));
	VERTEX = spin * VERTEX + p + side * INSTANCE_CUSTOM.g * w + up * INSTANCE_CUSTOM.b * w * 0.6;
	NORMAL = spin * NORMAL;
	// Deep in the stream's body: lit by it, from inside.
	lit_k = 1.0 - clamp(length(vec2(INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.b)), 0.0, 1.0);
}

void fragment() {
	vec3 r = texture(rock_tex, UV * 2.0).rgb;
	ALBEDO = r * vec3(0.62, 0.52, 0.5);
	ROUGHNESS = 0.95;
	// The Bleed's own light on the side facing into it.
	EMISSION = vec3(0.55, 0.32, 0.7) * lit_k * 0.08;
}
