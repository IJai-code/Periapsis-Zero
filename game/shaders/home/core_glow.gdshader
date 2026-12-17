shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Far below every fragment, what is left of Cradle's core: still molten, a
// sea of light seen through the debris and the haze. A big disc facing up,
// UV centred: a hot heart, cooling rings, slow convection cells.

uniform float gain = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float t = TIME * 0.01;
	float cells = vnoise(c * 9.0 + vec2(t, -t)) * 0.6 + vnoise(c * 23.0 - vec2(t * 2.0, t)) * 0.4;
	float heat = exp(-r * r * 2.4) * (0.6 + 0.6 * cells);
	heat += exp(-r * r * 0.7) * 0.15;
	heat *= smoothstep(1.0, 0.6, r);
	vec3 col = mix(vec3(0.55, 0.08, 0.02), vec3(1.0, 0.55, 0.18), smoothstep(0.2, 0.9, heat));
	col = mix(col, vec3(1.0, 0.9, 0.7), smoothstep(0.85, 1.2, heat));
	ALBEDO = col * heat * gain;
}
