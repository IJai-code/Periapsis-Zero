// The campfire's bed of embers (campfire.gd): lumps of char with the fire
// showing in the cracks between them, hottest under the logs, fading to
// ash at the rim. Unshaded: it is a light. Replaces a flat orange disc
// (2026-12-19).
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 hot : source_color = vec4(1.0, 0.36, 0.08, 1.0);
uniform float energy = 3.0;
uniform float t = 0.0;

varying vec2 at;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distance to the nearest edge between Voronoi cells.
float edge(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 r = g + hash2(n + g) - f;
		float d = dot(r, r);
		if (d < md) { md = d; mr = r; }
	}
	md = 8.0;
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 r = g + hash2(n + g) - f;
		if (dot(mr - r, mr - r) > 0.0001)
			md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
	}
	return md;
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float r = length(at) / 0.3;
	float e = edge(at * 22.0);
	float e2 = edge(at * 47.0 + 3.1);
	float crack = 1.0 - smoothstep(0.015, 0.1, e);
	float fine = 1.0 - smoothstep(0.01, 0.06, e2);
	float fall = 1.0 - smoothstep(0.25, 0.95, r);
	// A slow breathing, different across the bed.
	float breath = 0.75 + 0.25 * sin(t * 1.7 + at.x * 17.0 + at.y * 11.0);
	float g = clamp(crack * fall + fine * fall * 0.45, 0.0, 1.0) * breath;
	vec3 charcoal = mix(vec3(0.035, 0.03, 0.027), vec3(0.11, 0.1, 0.095), smoothstep(0.6, 1.0, r));
	ALBEDO = mix(charcoal, hot.rgb * energy, g);
	// Thinning into the ash: char only in lumps toward the rim.
	float lumps = smoothstep(0.35, 0.65, hash2(floor(at * 22.0)).x);
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * mix(lumps, 1.0, 1.0 - smoothstep(0.3, 0.7, r));
	ALPHA = max(ALPHA, g * fall);
}
