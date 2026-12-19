// The Kestrel's windscreen from inside (ReachShip): the dust, salt and
// smears on real glass, which you only see when light comes through it
// toward you. Looking toward the sun (or a lamp) they light up and haze
// the view; looking away the glass is clear. Nothing of its own: lit
// only, added to what is behind. The marks are fixed to the glass (in the
// mesh's own space), so they stay put as you turn your head.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

uniform float amount = 1.0;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// On each pane's own surface: the two axes it spans (the windscreen
	// faces ahead, the side windows sideways, the overhead panes up).
	vec3 an = abs(normalize(ln));
	vec2 g = an.y >= max(an.x, an.z) ? lp.xz : (an.x >= an.z ? lp.yz : lp.xy);
	// A film thick in patches (a few centimetres to half a metre).
	float film = noise(g * 4.0) * 0.6 + noise(g * 13.0) * 0.3 + noise(g * 37.0) * 0.1;
	film = smoothstep(0.35, 0.85, film);
	// Specks: grit a millimetre or two, scattered.
	vec2 c = g * 170.0;
	float speck = step(0.965, hash(floor(c))) * smoothstep(0.45, 0.1, length(fract(c) - 0.5));
	// Dried drops (rings a few millimetres across, where the water left
	// its salt at the edge) in a band along the bottom, where rain ran off.
	float low = 1.0 - smoothstep(0.95, 1.25, lp.z);
	vec2 dc = g * vec2(150.0, 170.0);
	float drop = step(0.95, hash(floor(dc) + 7.0)) * smoothstep(0.5, 0.35, length(fract(dc) - 0.5)) * smoothstep(0.3, 0.45, length(fract(dc) - 0.5) + 0.12) * low;
	ALBEDO = vec3(0.04 + film * 0.22 + speck * 0.7 + drop * 0.22) * amount;
}

void light() {
	// Toward the light: dust throws it forward, in a hot core round the
	// light's direction and a wide faint veil.
	float toward = max(dot(LIGHT, -VIEW), 0.0);
	// (LIGHT_COLOR comes with the light's energy and pi in it: a noon
	// Lantern is about 5 here.)
	float s = pow(toward, 24.0) * 0.5 + pow(toward, 4.0) * 0.05;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * s;
}
