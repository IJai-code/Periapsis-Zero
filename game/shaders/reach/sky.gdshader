shader_type sky;
// The sky over the Reach. The stars and the Milky Way are a real star map
// (NASA's Deep Star Maps, Gaia and Hipparcos) with a nebula complex and a
// galaxy drawn over it (art/godot/sky_reach.py -> art/sky/space-reach.jpg),
// turned by `pano` so the band and the galaxy stand where the game wants
// them. Over that, a few stars drawn live so they stay pin-sharp, and the
// giant beyond the Reach with its rings. (No TIME here: a sky that uses it is
// relit every frame.) The air of a world covers it by day (atmosphere.gdshader).

uniform sampler2D panorama : source_color, hint_default_black, filter_linear_mipmap;
uniform float panorama_gain = 1.0;
uniform float star_gain = 1.0;
// World direction -> the panorama's own (set by Reach.aim_sky).
uniform mat3 pano = mat3(1.0);
uniform float brightness = 1.0;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec3 stars(vec3 d, float scale, float density, float size, float gain) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	vec3 h = hash33(cell);
	if (h.x > density) return vec3(0.0);
	vec3 c = cell + 0.25 + 0.5 * hash33(cell + 7.1);
	float r = length(p - c);
	float s = size * mix(0.6, 1.3, h.y);
	float core = smoothstep(s, 0.0, r);
	float glow = exp(-r * r / (s * s * 2.5)) * 0.3 * h.y * h.y * (1.0 - smoothstep(0.1, 0.24, r));
	vec3 tint = mix(vec3(1.0, 0.72, 0.5), vec3(0.74, 0.85, 1.0), h.z);
	return tint * (core + glow) * gain * mix(0.6, 3.0, pow(h.y, 4.0));
}

// The giant beyond the Reach's edge: a banded world far bigger than any in
// the Reach, too far to fly to, hanging over every world, ringed. Lit from
// the Lantern (the sun light's direction): its night side nearly black, the
// rings' shadow across its face, its own shadow across the rings, the rings
// lit from below as a faint glow where the Lantern is behind them.
// (World space: set once by the game, over the village's fire.)
uniform vec3 giant_dir = vec3(0.42, 0.2, -0.88);
uniform float giant_size = 0.27;
uniform float giant_gain = 0.85;
uniform sampler2D giant_map : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
// Across the rings, inner edge to outer: colour, and how much they stop.
uniform sampler2D ring_map : source_color, hint_default_transparent, filter_linear;
uniform vec3 giant_axis = vec3(0.25, 1.0, 0.15);
uniform float ring_in = 1.32;
uniform float ring_out = 2.4;

float ring_alpha_at(float rho) {
	if (rho < ring_in || rho > ring_out) return 0.0;
	return texture(ring_map, vec2((rho - ring_in) / (ring_out - ring_in), 0.5)).a;
}

// The giant where the view meets it: rgb, and how much of it covers the sky.
vec4 giant(vec3 d, vec3 sun) {
	vec3 g = normalize(giant_dir);
	vec3 ax = normalize(giant_axis);
	float R = giant_size;
	float b = dot(d, g);
	float disc = b * b - (1.0 - R * R);
	float ts = disc > 0.0 ? b - sqrt(disc) : 1e9;
	vec3 base = vec3(0.0);
	float cover = 0.0;
	if (disc > 0.0) {
		vec3 n = normalize(d * ts - g);
		// Its face: longitude round the axis, latitude from it.
		vec3 m0 = normalize(cross(ax, vec3(0.31, 0.0, 0.95)));
		vec3 m1 = cross(ax, m0);
		float lat = asin(clamp(dot(n, ax), -1.0, 1.0));
		float lon = atan(dot(n, m1), dot(n, m0));
		vec2 uv = vec2(lon / 6.2831853 + 0.5, 0.5 - lat / 3.1415927);
		vec2 gx = dFdx(uv);
		vec2 gy = dFdy(uv);
		gx.x -= round(gx.x);
		gy.x -= round(gy.x);
		vec3 albedo = textureGrad(giant_map, uv, gx, gy).rgb;
		// Richer than the map: the tonemapper and the film grade wash pale
		// colours out, and a giant this close to the eye wants its bands.
		// (The map is a photograph, Cassini's: its colours are right as
		// they are, only a touch fuller for the tonemapper.)
		albedo = max(mix(vec3(dot(albedo, vec3(0.3, 0.55, 0.15))), albedo, 1.1), 0.0);
		float ndl = dot(n, sun);
		float mu = clamp(dot(n, -d), 0.0, 1.0);
		// A soft terminator (deep air), limb darkening toward the edge.
		float lit = smoothstep(-0.12, 0.35, ndl) * (0.18 + 0.82 * clamp(ndl * 0.8 + 0.25, 0.0, 1.0));
		vec3 col = albedo * lit * (0.5 + 0.5 * pow(mu, 0.45));
		// The rings' shadow on its face.
		float dl = dot(sun, ax);
		if (abs(dl) > 1e-3) {
			vec3 p = d * ts;
			float t = dot(g - p, ax) / dl;
			if (t > 0.0) {
				float rho = length(p + sun * t - g) / R;
				col *= 1.0 - ring_alpha_at(rho) * 0.82;
			}
		}
		// Haze at the limb, lit; ringshine on the night side.
		float rim = pow(1.0 - mu, 3.5) * smoothstep(-0.25, 0.3, ndl);
		col += vec3(0.62, 0.58, 0.52) * rim * 0.35;
		col += albedo * 0.012;
		base = col;
		cover = smoothstep(0.0, 0.003, disc);
	}
	// The rings: a plane through the giant's centre, across its axis.
	float dv = dot(d, ax);
	if (abs(dv) > 1e-4) {
		float tr = dot(g, ax) / dv;
		if (tr > 0.0 && tr < ts) {
			vec3 q = d * tr;
			float rho = length(q - g) / R;
			if (rho > ring_in && rho < ring_out) {
				vec4 rs = texture(ring_map, vec2((rho - ring_in) / (ring_out - ring_in), 0.5));
				float a = rs.a;
				// Lit face toward the Lantern; from the other side, light through.
				float facing = sign(dot(sun, ax)) * sign(-dv);
				float through = pow(max(dot(d, sun), 0.0), 3.0);
				float lit = facing > 0.0 ? 0.25 + 0.75 * abs(dot(sun, ax)) : (0.08 + 0.6 * through) * (1.0 - a * 0.6);
				// The giant's shadow across the rings.
				vec3 oc = q - g;
				float bb = dot(sun, oc);
				float cc = dot(oc, oc) - R * R;
				if (bb < 0.0 && bb * bb - cc > 0.0) lit *= 0.04;
				vec3 rc = rs.rgb * lit;
				base = mix(base, rc, a * 0.92);
				cover = max(cover, a * 0.92);
			}
		}
	}
	return vec4(base, cover);
}

// The giant's air past its edge: a thin lit shell that the sun shines
// through, brightest on the day side's limb, a faint ring round the night
// side where it is backlit. (Without it the disc was cut out of the sky.)
vec3 giant_halo(vec3 d, vec3 sun) {
	vec3 g = normalize(giant_dir);
	float R = giant_size;
	float b = dot(d, g);
	if (b <= 0.0) return vec3(0.0);
	float h = sqrt(max(1.0 - b * b, 0.0));
	if (h < R) return vec3(0.0);
	float over = (h - R) / R;
	if (over > 0.06) return vec3(0.0);
	vec3 limb = normalize(d * b - g);
	float day = smoothstep(-0.3, 0.4, dot(limb, sun));
	float back = pow(max(dot(d, sun), 0.0), 4.0);
	float k = exp(-over / 0.008) + 0.25 * exp(-over / 0.03);
	return vec3(0.72, 0.68, 0.6) * k * (0.06 + 0.5 * day + 0.6 * back);
}

void sky() {
	vec3 d = pano * EYEDIR;
	vec2 uv = vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.1415927);
	vec3 col;
	if (AT_CUBEMAP_PASS) {
		col = textureLod(panorama, uv, 4.0).rgb * panorama_gain;
	} else {
		// Mips by the gradient, unwrapped where the longitude rolls over (no seam).
		vec2 gx = dFdx(uv);
		vec2 gy = dFdy(uv);
		gx.x -= round(gx.x);
		gy.x -= round(gy.x);
		col = textureGrad(panorama, uv, gx, gy).rgb * panorama_gain;
	}
	// The Lantern's light on the giant, with most of its part along our line
	// of sight taken out: from any world it shows a strong terminator, half
	// lit, its bands readable (a full or new giant reads as a flat disc).
	vec3 gl = normalize(LIGHT0_DIRECTION);
	vec3 gd = normalize(giant_dir);
	gl = normalize(gl - gd * dot(gl, gd) * 0.75 + 1e-4);
	vec4 gi = giant(EYEDIR, gl);
	if (AT_CUBEMAP_PASS) {
		col = mix(col, gi.rgb * giant_gain, gi.a);
		COLOR = col * 1.5 * brightness;
	} else {
		col += stars(EYEDIR, 160.0, 0.2, 0.11, 0.7) * star_gain;
		col += stars(EYEDIR, 60.0, 0.1, 0.05, 3.0) * star_gain;
		// The giant and its rings cover the stars and the band behind them.
		col = mix(col, gi.rgb * giant_gain, gi.a);
		col += giant_halo(EYEDIR, gl) * giant_gain;
		COLOR = col * brightness;
	}
}
