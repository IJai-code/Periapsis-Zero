shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The Bleed: Cradle's air and dust, torn off the broken world by the giant
// and drawn up across the sky to it in one slow river of light. UV.x runs
// along it (0 deep in the void, 1 at the giant), UV.y across. Brightest at
// its spine, ragged at its edges, knotted with eddies that flow up it.

uniform vec3 core_color : source_color = vec3(0.85, 0.93, 1.0);
uniform vec3 edge_color : source_color = vec3(1.0, 0.42, 0.62);
uniform vec3 deep_color : source_color = vec3(1.0, 0.55, 0.2);
uniform float gain = 0.55;
uniform float flow = 0.006;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += vnoise(p) * a;
		p = p * 2.07 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return s;
}

void fragment() {
	float u = UV.x;
	float v = UV.y * 2.0 - 1.0;
	float t = TIME * flow;
	// Eddies: the stream's coordinates warped by noise that moves up it.
	vec2 p = vec2(u * 60.0 - t * 60.0, v * 2.2);
	float w = fbm(p * vec2(1.0, 1.0) + vec2(0.0, fbm(p * 0.7 + 4.0) * 1.6));
	float spine = exp(-v * v * 9.0);
	float body = smoothstep(1.0, 0.25, abs(v) + (w - 0.5) * 0.7);
	float threads = pow(fbm(vec2(u * 140.0 - t * 150.0, v * 9.0 + w * 3.0)), 2.2) * 2.4;
	// Faint at both ends: born in the dark, lost in the giant's glare.
	float ends = smoothstep(0.0, 0.08, u) * smoothstep(1.0, 0.82, u);
	vec3 col = mix(edge_color, core_color, spine);
	col = mix(deep_color, col, smoothstep(0.02, 0.25, u));
	float a = (body * (0.25 + threads * 0.8) + spine * 0.18) * ends * (0.55 + 0.45 * w);
	ALBEDO = col * a * gain;
}
