shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// What a fireball leaves in the sky: right behind it a white-hot wake of
// glowing air that dies in a second, and after it a train of smoke and
// dust that hangs where it passed, spreads, and is pulled about by the
// wind, lit by the sky for half a minute.
//
// The mesh is a strip along the path (UV.x from where it came in, 0, to
// the ground, 1; UV.y across); it is turned to face you here. The head
// moved along it as s = 0.75 k + 0.25 k^2 (k its time over dur), so each
// point knows when it was passed.

uniform float t = 0.0;
uniform float dur = 2.4;
// Seconds the smoke train hangs.
uniform float life = 24.0;
// Metres: the wake's width, and the train's when it is new.
uniform float width = 6.0;
uniform vec3 dir = vec3(0.0, -1.0, 0.0);
uniform vec3 wind = vec3(1.0, 0.0, 0.0);
uniform vec3 hot : source_color = vec3(1.0, 0.62, 0.3);
// The light on the smoke (the sky's), and the sun's, from where.
uniform vec3 sky : source_color = vec3(0.5, 0.55, 0.65);
uniform vec3 sun_col : source_color = vec3(1.0, 0.75, 0.55);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float seed = 0.0;
uniform float length_m = 1000.0;

varying float v_age;
varying float v_s;
varying vec3 v_view;

float passed(float s) {
	return (-0.75 + sqrt(0.5625 + s)) / 0.5 * dur;
}

void vertex() {
	float s = UV.x;
	float age = t - passed(s);
	v_age = age;
	v_s = s;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = normalize((MODEL_MATRIX * vec4(dir, 0.0)).xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 side = normalize(cross(d, cam - wp));
	float a = max(age, 0.0);
	// The wind at each height its own: the train kinks and drifts.
	float h = s * length_m;
	vec3 w = normalize((MODEL_MATRIX * vec4(wind, 0.0)).xyz);
	vec3 drift = w * (sin(h * 0.011 + seed) * 1.6 + sin(h * 0.027 + seed * 2.3) * 0.8 + 0.6) * a * 0.9;
	drift += cross(w, d) * sin(h * 0.017 + seed * 1.7) * a * 0.5;
	// It spreads as it ages; the wake is thin.
	float wd = width * (0.35 + 0.9 * sqrt(a) + a * 0.12);
	wp += drift + side * (UV.y - 0.5) * wd;
	v_view = wp - cam;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = noise(p) * 0.55;
	v += noise(p * 2.1 + 3.7) * 0.28;
	v += noise(p * 4.3 + 7.1) * 0.17;
	return v;
}

void fragment() {
	float age = v_age;
	if (age < 0.0) {
		discard;
	}
	float across = UV.y * 2.0 - 1.0;
	float h = v_s * length_m;
	// The wake: white-hot at the head, orange, gone in about a second.
	// (A short tapering tail, not a beam: it went on glowing for a second
	// and stood in the sky like a pillar, 2026-12-19.)
	float core = exp(-across * across * 18.0);
	float wake = exp(-age * 7.5) * core;
	vec3 glow = mix(hot, vec3(1.0, 0.95, 0.85), exp(-age * 16.0)) * wake * 5.0;
	// The train: lumpy along its length (puffs where the stone shed more),
	// soft across, thinning as it spreads and as it goes.
	float puff = fbm(vec3(h * 0.045, across * 1.4, age * 0.12 + seed));
	float lumps = smoothstep(0.25, 0.75, fbm(vec3(h * 0.012 + seed, 0.0, age * 0.05)));
	float body = (1.0 - smoothstep(0.35, 1.0, abs(across) + (puff - 0.5) * 0.7));
	float thin = 1.0 / (1.0 + age * 0.35);
	float gone = 1.0 - smoothstep(life * 0.55, life, age);
	float born = smoothstep(0.0, 0.25, age);
	float a = clamp(body * (0.3 + 0.7 * lumps) * thin * gone * born * 0.62, 0.0, 1.0);
	// Lit: sunward edges brighter, a little light through it toward the sun.
	vec3 view = normalize(v_view);
	float fwd = pow(max(dot(view, normalize(sun_dir)), 0.0), 6.0);
	vec3 lit = sky * 0.75 + sun_col * (0.25 + 0.25 * puff + fwd * 1.4);
	vec3 smoke = lit * mix(vec3(0.55, 0.5, 0.46), vec3(0.75, 0.7, 0.66), puff);
	// Still warm low down, early: the bottom of the train glows a moment.
	// Mixed, not premultiplied (the web renderer added those): the wake's
	// light covers what is behind it as far as it outshines it.
	float cover = clamp(max(a, wake * 0.95), 0.0, 1.0);
	ALBEDO = (smoke * a + glow) / max(cover, 0.02);
	ALPHA = cover;
}
