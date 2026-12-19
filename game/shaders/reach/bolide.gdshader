shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A fireball's head: too bright to have a shape. A white core with a
// green edge (the metal in it burning), an orange glare round that, drawn
// out along the way it goes; never smaller than a few pixels however far,
// and flickering as it sheds.

uniform vec3 dir = vec3(0.0, -1.0, 0.0);
// Metres across, and how many times longer than wide.
uniform float size = 6.0;
uniform float stretch = 3.0;
// Radians: the least it may look (bright things are never sub-pixel).
uniform float min_angle = 0.012;
uniform float gain = 1.0;
uniform float flick = 0.0;

// Where on it, in sizes: across, and along (ahead of the head positive).
varying vec2 v_at;
varying float v_st;

void vertex() {
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 d = (VIEW_MATRIX * vec4(normalize(dir), 0.0)).xyz;
	vec2 along = length(d.xy) > 0.001 ? normalize(d.xy) : vec2(0.0, 1.0);
	vec2 perp = vec2(-along.y, along.x);
	float dist = max(-c.z, 0.1);
	float s = max(size, dist * min_angle);
	// More drawn out the more it crosses your view.
	float st = mix(1.0, stretch, length(d.xy));
	// The head at the front, the glare behind it.
	vec2 q = VERTEX.xy;
	vec2 off = perp * q.x * s + along * (q.y - 0.32) * s * st;
	v_at = vec2(q.x, (q.y - 0.32) * st);
	v_st = st;
	c.xy += off;
	POSITION = PROJECTION_MATRIX * vec4(c, 1.0);
}

void fragment() {
	// Round at the front, drawn out behind.
	vec2 p = v_at * 2.0;
	if (p.y < 0.0) {
		p.y /= max(v_st, 1.0) * 0.8;
	}
	float r = length(p);
	// The quad's own edge never shows.
	float edge = smoothstep(0.5, 0.42, abs(v_at.x)) * smoothstep(-0.82 * v_st, -0.6 * v_st, v_at.y);
	float core = exp(-r * r * 60.0);
	float rim = exp(-r * r * 14.0);
	float glare = exp(-r * 3.2);
	vec3 col = vec3(1.0, 1.0, 0.96) * core * 9.0
		+ vec3(0.55, 1.0, 0.7) * (rim - core) * 2.6
		+ vec3(1.0, 0.52, 0.2) * glare * 0.9;
	ALBEDO = col * gain * edge * (1.0 + flick * 0.25);
}
