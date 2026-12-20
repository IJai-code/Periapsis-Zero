shader_type spatial;
render_mode cull_back;
// The body you are on: lit by the engine (shadows, the flashlight).
#include "res://shaders/reach/planet_inc.gdshaderinc"

// Rain on it (Weather): darker, and shining where it lies flat.
uniform float wet = 0.0;
// Pits of sinking ash (AshSink): centre in the world's own space, radius.
uniform vec4 pits[8];
uniform int pit_count = 0;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	tint = COLOR;
}

void fragment() {
	ALBEDO = surface_albedo(length(VERTEX));
	ROUGHNESS = mix(0.95, 0.8, tint.a);
	SPECULAR = 0.25;
	EMISSION = veins();
	// Close up, the scans' light and dark as relief: the normal tipped by
	// how their brightness changes across the pixel.
	float near = 1.0 - smoothstep(10.0, 70.0, length(VERTEX));
	if (near > 0.0) {
		vec3 nn = normalize(lnrm);
		vec3 ww = pow(abs(nn), vec3(4.0));
		ww /= (ww.x + ww.y + ww.z);
		vec3 pp = lpos * detail_scale;
		float h = dot(mix(tri(ground_map, pp, ww), tri(rock_map, pp * 0.6, ww), tint.a), vec3(0.333));
		// Within a few steps, a second, finer layer of the same scans:
		// grains, grit and crumbs of soil at the scale of a boot, so the
		// ground holds up when you look straight down at it.
		float close = 1.0 - smoothstep(2.5, 9.0, length(VERTEX));
		if (close > 0.0) {
			float fine = dot(mix(tri(ground_map, pp * 5.3, ww), tri(rock_map, pp * 3.7, ww), tint.a), vec3(0.333));
			ALBEDO *= mix(1.0, clamp(0.55 + fine * 1.1, 0.6, 1.35), close * 0.6);
			h += fine * 0.35 * close;
		}
		vec3 bump = vec3(dFdx(h), dFdy(h), 0.0) * (1.6 + tint.a * 2.4) * near;
		NORMAL = normalize(NORMAL + vec3(-bump.x, -bump.y, 0.0));
		// The dark of the scan is the damp and the packed: a little
		// smoother there, so low light picks the ground out in patches.
		ROUGHNESS -= (1.0 - smoothstep(0.2, 0.55, h)) * 0.22 * near;
	}
	if (wet > 0.0) {
		ALBEDO *= mix(1.0, 0.58, wet);
		ROUGHNESS = mix(ROUGHNESS, 0.22, wet * 0.85);
		SPECULAR = mix(SPECULAR, 0.6, wet);
	}
	for (int i = 0; i < pit_count; i++) {
		float r = length(lpos - pits[i].xyz) / pits[i].w;
		if (r < 1.0) {
			vec3 to = lpos - pits[i].xyz;
			vec3 n0 = normalize(pits[i].xyz);
			vec3 t1 = normalize(cross(n0, abs(n0.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
			vec3 t2 = cross(n0, t1);
			float a = atan(dot(to, t2), dot(to, t1));
			float edge = 1.0 - smoothstep(0.82, 1.0, r);
			// Gas rising through loose ash fluidises it: it flows like
			// quicksand and drains to a hollow, as on fumarole fields. Drawn
			// as a funnel (the ground's normal bent toward the middle,
			// steepest part way down, where fine ash stands at about 30°),
			// the fines the gas sorts out paler than the scoria round it in
			// streaks sliding down, broken arcs where the ground has slumped
			// toward the hole (ring faults), and a dark throat with the dull
			// red of heat at its bottom. It was a glowing spiral of embers,
			// rings of neon from a distance (2026-12-19).
			float slope = sin(r * 3.14159) * 0.6 * edge;
			vec3 flat_to = to - n0 * dot(to, n0);
			vec3 inward = -flat_to / max(length(flat_to), 1e-4);
			vec3 inward_v = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(inward, 0.0))).xyz);
			NORMAL = normalize(NORMAL + inward_v * slope);
			float streak = 0.5 + 0.5 * sin(a * 19.0 + sin(a * 7.0 + r * 5.0) * 1.5);
			float slide = 0.5 + 0.5 * sin((r + TIME * 0.015) * 40.0 + a * 3.0);
			vec3 c = vec3(0.27, 0.25, 0.23) * (0.82 + 0.18 * streak) * (0.93 + 0.07 * slide);
			float arcs = 0.0;
			float hot = 0.0;
			for (int k = 0; k < 3; k++) {
				float fk = float(k);
				float rk = 0.42 + 0.18 * fk + 0.04 * sin(a * 2.0 + fk * 2.1) + 0.025 * sin(a * 5.0 + fk * 1.3) + 0.012 * sin(a * 11.0 + fk);
				float gate = smoothstep(0.15, 0.55, sin(a * (2.0 + fk) + fk * 1.7 + 0.6));
				float line = (1.0 - smoothstep(0.0, 0.014, abs(r - rk))) * gate;
				arcs = max(arcs, line);
				// The gas leaks hottest through the cracks nearest the throat.
				hot = max(hot, line * max(1.0 - fk * 0.75, 0.0));
			}
			c = mix(c, vec3(0.03), arcs * 0.7);
			c = mix(c, vec3(0.012), 1.0 - smoothstep(0.08, 0.3, r));
			// A third of the scan's own grain kept in the fines.
			ALBEDO = mix(ALBEDO, mix(c, ALBEDO * 1.3, 0.33), edge);
			ROUGHNESS = mix(ROUGHNESS, 1.0, edge);
			float boil = 0.75 + 0.25 * sin(TIME * 0.9 + a * 2.0) * sin(TIME * 1.37 - r * 9.0);
			// Dull red, the colour of rock at about 600 °C: the throat, and
			// the cracks the gas leaks through. Enough to see a pit by at
			// night, as the spiral was; not lit paint.
			float throat = 1.0 - smoothstep(0.0, 0.3, r);
			EMISSION += vec3(1.0, 0.28, 0.05) * (throat * throat * 1.1 * boil + hot * 0.4 * (0.8 + 0.2 * boil));
		}
	}
}
