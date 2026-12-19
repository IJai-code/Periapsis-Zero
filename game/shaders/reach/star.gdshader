shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, shadows_disabled;
// The Lantern: a boiling surface of hot cells and darker lanes, brightest at
// the centre of its disc. `heat` reddens it as it ages; `flicker` makes it
// stutter before the collapse. Drawn after the air, so it shows through.

uniform float heat = 0.0;
uniform float flicker = 0.0;
uniform float power = 1.0;

varying vec3 lpos;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lpos = normalize(VERTEX);
}

void fragment() {
	// Limb darkening: toward the edge of the disc you see higher, cooler
	// gas, so the edge is darker, and darker in blue than in red (the
	// linear law I = 1 - u (1 - mu), u per channel after Neckel and Labs'
	// solar measurements: about 45% of the centre at the edge in red, 20%
	// in violet). The cells are the big convection pattern, faint (a few
	// per cent), with bright faculae showing toward the limb as on the Sun.
	// It was four times over white with no limb: a flat disc (2026-12-19).
	vec3 p = lpos * 14.0;
	float cells = noise(p + TIME * 0.06) * 0.6 + noise(p * 2.7 - TIME * 0.09) * 0.4;
	float mu = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 limb = 1.0 - vec3(0.56, 0.7, 0.84) * (1.0 - mu);
	vec3 hot = mix(vec3(1.0, 0.86, 0.66), vec3(1.0, 0.42, 0.18), heat);
	float mottle = 1.0 + (cells - 0.5) * 0.08 + smoothstep(0.6, 0.85, cells) * 0.18 * (1.0 - mu);
	vec3 c = hot * limb * mottle * 0.55;
	// A dying star stutters slowly (a strobe would be hard to look at).
	float fl = 1.0 - flicker * 0.3 * (0.5 + 0.5 * sin(TIME * 2.4) * sin(TIME * 0.9 + 1.0));
	ALBEDO = c * 4.0 * power * fl;
	ALPHA = 1.0;
}
