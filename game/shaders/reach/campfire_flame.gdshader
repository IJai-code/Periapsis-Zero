shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A campfire's flame on one upright card that turns to face you: rising,
// domain-warped noise cut by a tongue-shaped mask, coloured along a
// black-body ramp (deep red at the ragged edges, orange, yellow, a pale
// core low down), so it reads as fire and not as a glowing blob.

uniform float heat = 1.0;
uniform float seed = 0.0;
uniform float speed = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	// Upright, turned to the camera round its own vertical.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], MODEL_MATRIX[1], vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float t = TIME * speed;
	float v = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	vec2 sp = vec2(seed * 7.1, seed * 3.3);
	// The air twisting the flame, more the higher it gets.
	float w = fbm(vec2(x * 1.4, v * 2.0 - t * 1.1) + sp) - 0.5;
	float xs = x + w * (0.25 + 0.9 * v);
	// Its body: wide at the root, drawing to tongues.
	// (Full at the root and through the middle: a ribbon read as a prop.)
	float width = mix(0.95, 0.1, pow(clamp(v / max(heat, 0.2), 0.0, 1.0), 1.35));
	float body = 1.0 - abs(xs) / max(width, 0.02);
	// Split into tongues above the root, each leaning its own way.
	float tongues = 0.5 + 0.5 * sin(xs * 7.5 + fbm(vec2(xs * 1.3, t * 0.7) + sp) * 5.0);
	body -= smoothstep(0.15, 0.6, v) * (1.0 - tongues) * 0.55;
	// Licks: noise rising fast, eating the flame from above.
	float n = fbm(vec2(xs * 2.6, v * 3.2 - t * 2.6) + sp * 1.3);
	float f = body * 1.35 - v * (1.05 / max(heat, 0.25)) - n * 0.65 + 0.18;
	f = clamp(f, 0.0, 1.0);
	f *= smoothstep(0.0, 0.07, v);
	// Black-body: deep red, orange, yellow, a pale core at the root.
	vec3 c = mix(vec3(0.45, 0.04, 0.0), vec3(1.0, 0.32, 0.04), smoothstep(0.0, 0.35, f));
	c = mix(c, vec3(1.0, 0.68, 0.22), smoothstep(0.35, 0.7, f));
	c = mix(c, vec3(1.0, 0.9, 0.62), smoothstep(0.72, 1.0, f) * (1.0 - v));
	ALBEDO = c * tint * gain;
	ALPHA = smoothstep(0.0, 0.25, f) * 0.92;
}
