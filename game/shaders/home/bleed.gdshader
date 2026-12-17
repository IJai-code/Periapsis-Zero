shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;
// The Bleed: Cradle's air and dust, torn off the broken world by the giant
// and drawn up across the sky to it. UV.x runs along it (0 deep in the
// void, 1 at the giant), UV.y across.
// Drawn as dust, not light (it was an additive pink glow, which read as an
// effect): it hides the stars behind it, thick in the middle and in dark
// lanes, lit warm at its thin edges, and bright looking toward the sun as
// dust is (forward scattering: a comet's tail, a dusty window at sunset).

uniform vec3 lit_color : source_color = vec3(1.0, 0.86, 0.7);
uniform vec3 shade_color : source_color = vec3(0.2, 0.17, 0.15);
uniform vec3 deep_color : source_color = vec3(1.0, 0.5, 0.22);
uniform vec3 sun_dir = vec3(-0.5525, 0.2210, -0.8037);
uniform float gain = 1.25;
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

// Each vertex sits on the spine; out to its edge across the view.
void vertex() {
	vec3 side = normalize(cross(NORMAL, CAMERA_POSITION_WORLD - VERTEX));
	VERTEX += side * UV2.x * UV2.y;
	NORMAL = normalize(cross(side, NORMAL));
}

void fragment() {
	float u = UV.x;
	float v = UV.y * 2.0 - 1.0;
	float t = TIME * flow;
	// Billows that move up it, and the stream's edge torn by them.
	vec2 p = vec2(u * 9.0 - t * 9.0, v * 1.5);
	float w = fbm(p + vec2(0.0, fbm(p * 0.6 + 4.0) * 1.8));
	float billow = fbm(vec2(u * 24.0 - t * 28.0, v * 2.6 + w * 2.0));
	float body = smoothstep(1.0, 0.15, abs(v) + (w - 0.5) * 0.9);
	// Streaks along the flow: dust pulled out long, the stream's speed.
	float streak = fbm(vec2(u * 4.0 - t * 5.0, v * 16.0 + w * 2.5));
	float dens = body * (0.2 + 0.9 * billow) * (0.45 + 0.85 * streak);
	// Dust lanes: long dark filaments along the flow.
	float lane = smoothstep(0.52, 0.72, fbm(vec2(u * 12.0 - t * 12.0, v * 6.0 + w * 1.5)));
	// Faint at both ends: born in the dark, lost in the giant's glare.
	float ends = smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.45, u);
	vec3 vdir = normalize(VERTEX);
	vec3 sunv = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	float g = max(dot(vdir, sunv), 0.0);
	float scatter = 0.85 + 0.9 * g * g + 2.6 * pow(g, 12.0);
	// Thick dust shades itself; thin dust and the edges catch the light.
	float self_shade = clamp(smoothstep(0.25, 0.95, dens) * 0.75 + lane * 0.55, 0.0, 1.0);
	vec3 col = mix(lit_color, shade_color, self_shade);
	col = mix(deep_color * 0.8, col, smoothstep(0.02, 0.3, u));
	ALBEDO = col * scatter * gain;
	ALPHA = clamp((pow(dens, 1.3) * 0.85 + lane * body * 0.2) * ends, 0.0, 0.8);
}
