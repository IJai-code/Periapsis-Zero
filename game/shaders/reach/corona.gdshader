shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
// The Lantern's glare: a soft halo on a camera-facing quad, with faint rays.
// Depth-tested at the star (whose sphere writes no depth): the halo stands
// in the sky round it, and a hill, a wall or a world in front hides it as
// it hides the star. Drawn over everything, it shone through the Phantom's
// shrine and through the ground at night (2026-12-19).

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.4);
uniform float power = 1.0;
// How much of the disc is in view: the halo is the disc's own light
// scattered in the eye or lens, and goes as the disc goes.
uniform float glare = 1.0;
// The corona, where there is no air to drown it: when the ground (or a
// world, from space) hides the disc, its pearly outer atmosphere stands
// above the horizon in streamers, as Apollo crews drew it from lunar orbit
// before sunrise. Brightness falls about as the cube of the distance from
// the star (the K corona), the streamers more slowly, out to the quad's
// edge at three and a half star radii.
uniform float streamers = 0.0;
// The star's radius over the quad's half-size (the quad is 7 radii wide).
uniform float limb_r = 0.2857;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float rays = 0.8 + 0.2 * sin(a * 9.0 + TIME * 0.2) * sin(a * 5.0 - TIME * 0.13);
	float glow = exp(-r * 5.0) * 1.4 + exp(-r * 1.6) * 0.25 * rays;
	vec3 c = color * glow * glare;
	if (streamers > 0.001) {
		float rho = max(r / limb_r, 1.0);
		// Broad helmet streamers, a few, slowly turning, and fine plumes.
		float st = 0.5 + 0.5 * sin(a * 3.0 + 0.7 + TIME * 0.004) * sin(a * 5.0 - 1.1 - TIME * 0.003);
		st = st * st * st;
		float fine = 0.8 + 0.2 * sin(a * 37.0 + 2.0 * sin(a * 11.0));
		float k = pow(rho, -3.2) * fine + st * pow(rho, -2.1) * 0.9;
		c += vec3(1.0, 0.93, 0.84) * k * 2.0 * streamers;
	}
	ALBEDO = c * power * smoothstep(1.0, 0.85, r);
}
