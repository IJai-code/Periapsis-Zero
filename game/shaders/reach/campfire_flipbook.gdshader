shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A campfire's flame from a simulated fire (art/godot/fire_flipbook.py):
// 64 frames of a Mantaflow fire rendered in Cycles, 8 x 8 on one sheet,
// played on an upright card that turns to face you. Two frames blended so
// it never steps; each card its own phase (seed) and some mirrored, so the
// crown of cards is never one flame repeated. As the fire burns down
// (heat) the flame shortens and dims.

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform float heat = 1.0;
uniform float seed = 0.0;
uniform float speed = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
const float FRAMES = 64.0;
const float COLS = 8.0;
const float FPS = 24.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], MODEL_MATRIX[1], vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec3 frame_at(float f, vec2 uv) {
	float i = mod(floor(f), FRAMES);
	vec2 cell = vec2(mod(i, COLS), floor(i / COLS));
	return texture(sheet, (cell + uv) / vec2(COLS, FRAMES / COLS)).rgb;
}

void fragment() {
	float h = clamp(heat, 0.2, 1.0);
	vec2 uv = UV;
	if (fract(seed * 0.37) > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	// Shorter as it burns down: the bottom stays, the top is cut away.
	uv.y = 1.0 - (1.0 - uv.y) / h;
	float f = TIME * FPS * speed + seed * 13.0;
	vec3 c = vec3(0.0);
	if (uv.y >= 0.0) {
		c = mix(frame_at(f, uv), frame_at(f + 1.0, uv), fract(f));
	}
	// Soft at the card's sides, whatever the sim did near the domain's wall.
	c *= smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	// The sim's faint outer glow and grain go; the tongues stay. (A power
	// curve on black-body light also deepens it toward orange.)
	c = pow(c, vec3(1.45)) * 3.4;
	ALBEDO = c * tint * gain * mix(0.55, 1.0, h);
}
