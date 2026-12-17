shader_type spatial;
// What is left of the towns that rode the pieces away: dark blocks, most
// windows dead, a few still lit (someone is still there, or a lamp was
// never switched off). Windows on the walls by world position, so a
// block of any size gets them at their own size.

uniform sampler2D wall_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float lit = 0.06;
uniform float seed = 0.0;

varying vec3 opos;
varying vec3 onrm;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 n = abs(onrm);
	vec2 uv = n.x > 0.5 ? opos.zy : (n.z > 0.5 ? opos.xy : opos.xz);
	vec3 w = texture(wall_tex, uv * 0.08).rgb;
	ALBEDO = w * 0.32;
	ROUGHNESS = 0.92;
	if (n.y < 0.5) {
		// A window every 3 m across and 3.6 m up, set in from the frame.
		vec2 cell = floor(uv / vec2(3.0, 3.6));
		vec2 f = fract(uv / vec2(3.0, 3.6));
		float pane = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
		float h = hash(vec3(cell, seed + floor(onrm.x * 3.0 + onrm.z * 7.0)));
		float on = step(1.0 - lit, h);
		vec3 warm = mix(vec3(1.0, 0.62, 0.3), vec3(0.75, 0.85, 1.0), step(0.6, hash(vec3(cell.yx, seed))));
		ALBEDO = mix(ALBEDO, vec3(0.02), pane * 0.8);
		EMISSION = warm * pane * on * 2.6;
	}
}
