// Shared by planet.gdshader (the body you are on, lit by the engine) and
// planet_far.gdshader (every other body, lit by hand from the Lantern).
// Vertex colour carries the art (rgb) and how much is bare rock (a); two
// photo-scanned materials add detail, mapped from three sides in the body's
// own space so nothing slides as it moves.

uniform sampler2D ground_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.12;
// The scans' own colour (1) rather than the baked tint's (0): the baked
// colour keeps only its light and dark. Hearthstone's tundra, moss and
// lichen are photographed, not painted.
uniform float scan_color = 0.0;
// The ground scan's own brightness and how green it stays (a lawn's
// photograph is shot brighter than grass in the open reads).
uniform float scan_gain = 1.0;
uniform float scan_sat = 1.0;
// Frost in the hollows and on the flats facing away from the light, by
// how much (cold worlds).
uniform float frost = 0.0;
// Glowing veins (Ashfall's lava, the Phantom's light): thin bright lines
// along the ridges of a scan sampled large, more of them in the low ground.
// A photograph of the same ground from the air (Hearthstone: grass broken
// by stone, 15 m across), laid under the close scan: patches of moss, bare
// stone and soil at the scale a person walks between, so the ground never
// repeats one tile. Its colour against its own mean tints the close scan.
uniform sampler2D macro_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float macro_scale = 0.0667;
uniform float macro_mix = 0.0;
uniform vec3 vein_color : source_color = vec3(1.0, 0.35, 0.08);
uniform float vein_amount = 0.0;

varying vec3 lpos;
varying vec3 lnrm;
varying vec4 tint;

vec3 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

vec3 surface_albedo(float dist) {
	vec3 n = normalize(lnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = lpos * detail_scale;
	float fade = 1.0 - smoothstep(80.0, 600.0, dist);
	vec3 g = tri(ground_map, p, w);
	vec3 r = tri(rock_map, p * 0.6, w);
	vec3 tex = mix(g, r, tint.a);
	float lum = dot(tex, vec3(0.333));
	vec3 c = tint.rgb;
	// Big patches across the land (the ground scan sampled metres wide):
	// darker, lusher hollows and drier, yellower rises, so a plain of grass
	// is never one colour from the air.
	float macro = dot(tri(ground_map, lpos * 0.011, w), vec3(0.333));
	float macro2 = dot(tri(rock_map, lpos * 0.0043 + vec3(0.37), w), vec3(0.333));
	float patch = smoothstep(0.3, 0.7, macro * 0.6 + macro2 * 0.8 - 0.1);
	vec3 lush = c * vec3(0.58, 0.72, 0.6);
	vec3 dry = c * vec3(1.16, 1.06, 0.7);
	c = mix(c, mix(lush, dry, patch), (1.0 - tint.a) * 0.9);
	// Grass that green is a cartoon: a little of its saturation out.
	float gl = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(gl), 0.18 * (1.0 - tint.a));
	// Rock: beds in bands up the faces (wavering, not ruled), each a little
	// warmer or cooler; dark streaks of water running down; cracks.
	float rad = length(lpos);
	float wob = (macro - 0.5) * 6.0;
	float bed = sin(rad * 0.55 + wob) * 0.5 + 0.5;
	float bed2 = sin(rad * 1.7 + wob * 2.3) * 0.5 + 0.5;
	vec3 band = mix(vec3(0.84, 0.76, 0.66), vec3(1.08, 0.98, 0.86), bed) * mix(0.9, 1.05, bed2);
	float streak = smoothstep(0.55, 0.85, dot(tri(rock_map, vec3(lpos.x * 0.09, rad * 0.008, lpos.z * 0.09), w), vec3(0.333)));
	vec3 rock = c * band * (1.0 - streak * 0.28);
	c = mix(c, rock, tint.a);
	// Fine detail as light and dark round the colour, fading with range.
	c *= mix(1.0, clamp(lum * 2.2, 0.35, 1.7), fade * 0.8);
	if (scan_color > 0.0) {
		// The photographs' own colour, lit and shaded by the bake's own
		// light and dark; far off (where the scans are a blur) a mean of
		// them, so the world from orbit is the same tundra.
		float tl = dot(tint.rgb, vec3(0.3, 0.55, 0.15));
		vec3 mean_g = textureLod(ground_map, vec2(0.5), 12.0).rgb;
		vec3 mean_r = textureLod(rock_map, vec2(0.5), 12.0).rgb;
		vec3 gg = mix(mean_g, g, fade) * scan_gain;
		if (macro_mix > 0.0) {
			vec3 am = tri(macro_map, lpos * macro_scale, w);
			vec3 mean_a = textureLod(macro_map, vec2(0.5), 12.0).rgb;
			gg *= mix(vec3(1.0), clamp(am / max(mean_a, vec3(0.03)), vec3(0.45), vec3(1.7)), macro_mix);
		}
		gg = mix(vec3(dot(gg, vec3(0.3, 0.55, 0.15))), gg, scan_sat);
		vec3 own = mix(gg, mix(mean_r, r, fade), tint.a);
		// Patches: the ground scan large, so moss and gravel come in drifts.
		own *= mix(0.78, 1.18, patch);
		own *= clamp(0.55 + tl * 1.9, 0.45, 1.35);
		own = mix(own, own * band * (1.0 - streak * 0.28), tint.a);
		c = mix(c, own, scan_color);
	}
	if (frost > 0.0) {
		// Rime where the ground is flat and low (the macro scan's dark),
		// thin on the rises, never on the cliffs.
		float flat_ = smoothstep(0.75, 0.95, dot(n, normalize(lpos)));
		float hollow = 1.0 - smoothstep(0.18, 0.36, macro * 0.7 + macro2 * 0.6 - 0.12);
		float f = clamp(hollow * flat_ * (1.0 - tint.a) * frost, 0.0, 1.0);
		vec3 rime = vec3(0.7, 0.74, 0.8) * clamp(0.7 + lum * 0.5, 0.65, 1.1);
		// Rime catches on the grains' tops first: speckled at its edge.
		c = mix(c, rime, f * smoothstep(0.35, 0.7, lum + f * 0.35));
	}
	return c;
}

vec3 tri_lod(sampler2D t, vec3 p, vec3 w, float lod) {
	return textureLod(t, p.zy, lod).rgb * w.x + textureLod(t, p.xz, lod).rgb * w.y + textureLod(t, p.xy, lod).rgb * w.z;
}

vec3 veins() {
	if (vein_amount <= 0.0) {
		return vec3(0.0);
	}
	// Weighted by the way up, not the faceted mesh's normal: a crack bent
	// at every triangle's edge (straight runs and sharp corners, like a
	// lit wire, 2026-12-19).
	vec3 n = normalize(lpos);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	// Long winding rifts: where a smooth field (a scan sampled very large)
	// crosses its own middle value, a thin line; only where a second, slower
	// field lets it through, so they come in regions, not a net. A finer
	// octave makes them wander as cracks do.
	float mid = dot(textureLod(rock_map, vec2(0.5), 12.0).rgb, vec3(0.333));
	float a = dot(tri_lod(rock_map, lpos * 0.006, w, 6.0), vec3(0.333));
	a += (dot(tri_lod(rock_map, lpos * 0.031 + vec3(0.37), w, 4.5), vec3(0.333)) - mid) * 0.09;
	float gate = dot(tri_lod(ground_map, lpos * 0.0025 + vec3(0.5), w, 7.0), vec3(0.333));
	float gmid = dot(textureLod(ground_map, vec2(0.5), 12.0).rgb, vec3(0.333));
	// Real lava in a crack, seen at night: a hairline of yellow heat in a
	// wider dull red glow, not a band (they were metres wide and bright as
	// paint, 2026-12-19).
	float off = abs(a - mid);
	float gated = smoothstep(gmid - 0.01, gmid + 0.05, gate);
	float glow = (1.0 - smoothstep(0.0003, 0.0016, off)) * gated;
	float core = (1.0 - smoothstep(0.0, 0.00045, off)) * gated;
	float flick = 0.8 + 0.2 * sin(TIME * 1.3 + a * 30.0);
	vec3 dull = vein_color * vec3(0.75, 0.32, 0.22);
	return (dull * glow * 0.55 + vein_color * vec3(1.0, 1.1, 1.3) * core * 1.4) * vein_amount * flick;
}
