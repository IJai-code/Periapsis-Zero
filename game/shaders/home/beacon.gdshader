shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// A warning light on a mast or a roof: a soft point that blinks on its own
// clock, seen from kilometres off (it grows with distance to stay a point).

uniform vec3 color : source_color = vec3(1.0, 0.18, 0.08);
uniform float period = 2.2;
uniform float phase = 0.0;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float d = length(centre - CAMERA_POSITION_WORLD);
	// Facing the camera, and at least a few pixels wide however far.
	VERTEX *= max(1.0, d * 0.0035);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float t = fract(TIME / period + phase);
	// period 0: a burning flare, steady with a flicker, not a blink.
	float on = period > 0.0 ? smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.12, 0.3, t)) : 0.82 + 0.18 * sin(TIME * 27.0 + phase * 40.0) * sin(TIME * 11.0 + phase * 7.0);
	float k = (exp(-r * r * 9.0) + exp(-r * 3.5) * 0.25) * (0.15 + 0.85 * on);
	ALBEDO = color * k * 3.0;
	ALPHA = clamp(k, 0.0, 1.0);
}
