shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
// A body's air, on a sphere at the top of it, drawn from the inside (its far
// side). Along each view ray through the air the shader sums thickness
// (densest low down) and how lit each sample is: blue by day, gold to red
// where the light comes in low, dark by night. Opaque where bright, clear
// where dark, so stars show at night and the limb glows from space.

uniform vec3 center = vec3(0.0);
uniform float planet_r = 280.0;
uniform float air_r = 420.0;
uniform vec3 star_pos = vec3(0.0);
uniform vec3 day : source_color = vec3(0.36, 0.58, 1.0);
uniform vec3 dusk : source_color = vec3(1.0, 0.45, 0.2);
uniform float strength = 1.0;
uniform float star_power = 1.0;
// How much of the sky overhead the air hides, from inside it (1: a blue
// day; less: space and its nebulae show through by day, the air a haze that
// thickens toward the horizon).
uniform float veil = 1.0;
// Samples along the ray. Six on a desktop, fewer where every fragment of a
// full-screen shell costs a browser its frame (Flow sets it).
uniform int steps = 6;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hit(vec3 o, vec3 d, float r) {
	float b = dot(o, d);
	float c = dot(o, o) - r * r;
	float h = b * b - c;
	if (h < 0.0) return vec2(-1.0);
	h = sqrt(h);
	return vec2(-b - h, -b + h);
}

// Scattering, as real air does it (Rayleigh for the blue, Mie for the
// haze round the sun), scaled to a small world: the optical depths are set
// at the zenith (`tau_r`, `tau_m`), and the long low paths at the horizon
// redden the light on their own. Sunlight reaching each sample is dimmed
// along its own path to the Lantern (a short march), so a low sun lights
// the air orange and the far side of the sky pink and violet; below the
// horizon the world's shadow climbs the sky.
uniform vec3 tau_r = vec3(0.05, 0.12, 0.3);
uniform float tau_m = 0.04;
uniform float sun_power = 34.0;

float dens(float hgt, float h) {
	return exp(-max(hgt, 0.0) / h);
}

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD - center;
	vec3 dir = normalize(wpos - CAMERA_POSITION_WORLD);
	vec2 a = hit(cam, dir, air_r);
	float t0 = max(a.x, 0.0);
	float t1 = a.y;
	vec2 g = hit(cam, dir, planet_r);
	if (g.x > 0.0) t1 = min(t1, g.x);
	float len = max(t1 - t0, 0.0);
	vec3 sun = normalize(star_pos - center);
	vec3 sun_dir = normalize(star_pos - CAMERA_POSITION_WORLD);
	float shell = air_r - planet_r;
	float hr = shell * 0.25;
	float hm = shell * 0.07;
	// Extinction per unit length at the ground, from the zenith depths.
	vec3 br = tau_r / hr;
	float bm = tau_m / hm;
	float mu = dot(dir, sun_dir);
	float ph_r = 0.0597 * (1.0 + mu * mu);
	float gg = 0.76;
	float ph_m = 0.0796 * (1.0 - gg * gg) / pow(1.0 + gg * gg - 2.0 * gg * mu, 1.5);
	float ds = len / float(steps);
	float od_r = 0.0;
	float od_m = 0.0;
	vec3 sum_r = vec3(0.0);
	vec3 sum_m = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		vec3 p = cam + dir * (t0 + ds * (float(i) + 0.5));
		float r = length(p);
		float hgt = r - planet_r;
		float dr = dens(hgt, hr) * ds;
		float dm = dens(hgt, hm) * ds;
		od_r += dr * 0.5;
		od_m += dm * 0.5;
		// The world's shadow: the sun under this sample's horizon.
		vec3 up = p / r;
		float smu = dot(up, sun);
		float horizon = -sqrt(max(1.0 - planet_r * planet_r / (r * r), 0.0));
		float lit = smoothstep(horizon - 0.06, horizon + 0.04, smu);
		// Depth toward the sun, in closed form (Chapman's airmass, fitted to
		// this world's radius over its scale height): one at the zenith,
		// about three and a half along the horizon. Marching it cost a
		// Chromebook a fifth of its frame.
		float air_m = 1.0 / (max(smu, -0.1) * 0.72 + 0.28);
		float sr = dens(hgt, hr) * hr * air_m;
		float sm = dens(hgt, hm) * hm * air_m;
		vec3 tr = exp(-(br * (od_r + sr) + bm * 1.1 * (od_m + sm)));
		sum_r += tr * dr * lit;
		sum_m += tr * dm * lit;
		od_r += dr * 0.5;
		od_m += dm * 0.5;
	}
	vec3 col = (sum_r * br * ph_r + sum_m * bm * ph_m) * sun_power;
	// What the air leaves of the space behind it.
	vec3 view_t = exp(-(br * od_r + bm * 1.1 * od_m));
	// Seen from outside, the limb is a long path through the air: softer.
	float inside = 1.0 - smoothstep(air_r * 0.98, air_r * 1.02, length(cam));
	col *= strength * star_power * mix(0.5, 1.0, inside);
	// A bright sky hides the stars (the eye's adaptation, which no blend
	// can give): opacity from the light as well as from the extinction.
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float up_view = dot(dir, normalize(cam));
	float thin = mix(1.0, mix(veil, 1.0, smoothstep(0.3, -0.02, up_view)), inside);
	float alpha = clamp(max(1.0 - dot(view_t, vec3(0.333)), lum * 2.2), 0.0, 1.0) * thin;
	ALBEDO = col / max(alpha, 0.02);
	ALPHA = alpha;
}
