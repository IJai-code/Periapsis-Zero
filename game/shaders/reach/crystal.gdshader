shader_type spatial;
render_mode specular_schlick_ggx;
// Crystal, as quartz is: a clear body coloured from within (amethyst's
// violet, smoky quartz's amber), deepest at the points and milky toward
// the base where it grew from the rock, with veils and flaws deeper in
// (a pattern seen along the refracted view, so it shifts as you move
// round it). It lights only by the light it is given: the sun through it
// (transmission) and sharp glints off each facet (quartz, n 1.54: about
// 4.5% reflected face on). It glowed from inside like a lamp (2026-12-19).
uniform vec3 tint : source_color = vec3(0.6, 0.45, 1.0);
uniform float glow = 0.35;
uniform float clarity = 0.5;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

varying vec3 obj;

void vertex() {
	obj = VERTEX;
}

void fragment() {
	// Into the stone along the bent view: veils and flaws deeper in.
	vec3 r = refract(-VIEW, NORMAL, 0.65);
	vec3 rw = (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz;
	vec3 p = obj * 2.2 + rw * 1.6;
	float veil = noise3(p * 1.7) * 0.6 + noise3(p * 4.3) * 0.4;
	float flaw = smoothstep(0.72, 0.9, noise3(p * 3.1 + 7.0));
	// Colour zoned: the points deepest, the base milky.
	float tipk = smoothstep(0.2, 2.6, obj.y);
	vec3 milky = mix(vec3(0.8, 0.79, 0.78), tint, 0.22);
	// (Deeper is redder: amethyst's violet, not blue.)
	vec3 deep = tint * vec3(0.62, 0.36, 0.5);
	vec3 body = mix(milky * 0.42, deep, tipk) * (0.6 + 0.4 * veil);
	ALBEDO = body + vec3(flaw) * 0.1 * clarity;
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.55;
	BACKLIGHT = mix(milky * 0.5, tint * 0.75, tipk) * (0.7 + 0.3 * veil);
	// A trace of the old glow, so a cluster in shadow is not a black hole.
	EMISSION = tint * glow * 0.03 * (0.5 + veil);
}
