shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Cradle's crust (art/godot/cradle.py): sandstones and shales laid down
// over a billion years and broken open when the world came apart.
//
// The walls are a scanned stratified rock (Poly Haven dark_rock_02) and
// the tops a scanned rubble ground (rocks_ground_06), projected three ways
// with their normal maps; over the walls, the bands: each a slightly
// different sandstone, warped so no line runs straight, drifting in colour
// along their length, a few dark shales and pale ash beds among them. Dark
// streaks run down the walls where water once did (desert varnish). Dust
// lies on whatever is flat. On the Shelf the baked map gives the top's
// shape, how much of the low sun reaches it, and where the Shelf ends.

uniform sampler2D strata : source_color, filter_linear, repeat_enable;
uniform sampler2D macro_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_map = false;
uniform vec4 map_rect = vec4(-400.0, -1600.0, 3200.0, 3200.0);
uniform float band_m = 160.0;
uniform float band_offset = 0.0;
uniform vec3 sun_world = vec3(-0.5525, 0.221, -0.8037);
// Metres per repeat of the scans (scaled fragments pass their scale in).
uniform float detail_m = 9.0;

varying vec3 wpos;
varying vec3 opos;
varying vec3 wnorm;
varying float sunvis;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	opos = VERTEX;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Three-way projection of a scan and its normal map (whiteout blend).
void tri(sampler2D col_t, sampler2D nor_t, vec3 p, vec3 n, float s, out vec3 col, out vec3 nrm) {
	vec3 w = pow(abs(n), vec3(5.0));
	w /= (w.x + w.y + w.z);
	vec2 ux = vec2(p.z, -p.y) / s;
	vec2 uy = p.xz / s;
	vec2 uz = vec2(p.x, -p.y) / s;
	col = texture(col_t, ux).rgb * w.x + texture(col_t, uy).rgb * w.y + texture(col_t, uz).rgb * w.z;
	vec3 tx = texture(nor_t, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(nor_t, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(nor_t, uz).xyz * 2.0 - 1.0;
	ty.y = -ty.y;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	nrm = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 n = normalize(wnorm);
	float alb = 0.5;
	sunvis = 1.0;
	if (use_map) {
		vec2 muv = (wpos.xz - map_rect.xy) / map_rect.zw;
		vec4 m = texture(macro_map, muv);
		if (m.a < 0.012) discard;
		vec2 nxz = m.rg * 2.0 - 1.0;
		vec3 mn = normalize(vec3(nxz.x, sqrt(max(1.0 - dot(nxz, nxz), 0.02)), nxz.y));
		n = normalize(mix(n, mn, smoothstep(0.2, 0.6, n.y)));
		alb = m.a;
		sunvis = m.b;
	}
	float y = use_map ? wpos.y : opos.y;
	// The bands, warped a lot at large scale and a little at small.
	float warp = (vnoise(wpos.xz * 0.003) - 0.5) * 40.0 + (vnoise(wpos.xz * 0.02 + 7.0) - 0.5) * 6.0;
	float b = (y + warp) / band_m + band_offset;
	vec3 band = texture(strata, vec2(b, 0.5)).rgb;
	// Each bed drifts in colour along its length.
	float drift = vnoise(vec2(wpos.x * 0.004 + b * 13.0, wpos.z * 0.004));
	band *= mix(vec3(0.88, 0.92, 1.0), vec3(1.08, 1.0, 0.92), drift);
	vec3 wc;
	vec3 wn;
	tri(wall_tex, wall_nor, wpos, n, detail_m, wc, wn);
	vec3 tc;
	vec3 tnrm;
	tri(top_tex, top_nor, wpos, n, detail_m * 0.6, tc, tnrm);
	float flatness = smoothstep(0.62, 0.86, n.y + (vnoise(wpos.xz * 0.07) - 0.5) * 0.2);
	// The scans keep their light and dark; the bands give the colour.
	float wl = dot(wc, vec3(0.3, 0.5, 0.2));
	vec3 wall = band * (0.35 + wl * 2.2);
	// Desert varnish: long dark streaks down the walls, from the ledges.
	float streak = vnoise(vec2((wpos.x + wpos.z) * 0.35, y * 0.012)) * vnoise(vec2((wpos.x - wpos.z) * 0.11, y * 0.004 + 3.0));
	wall *= 1.0 - smoothstep(0.25, 0.6, streak) * 0.45 * (1.0 - flatness);
	float tl = dot(tc, vec3(0.3, 0.5, 0.2));
	vec3 top = mix(band, vec3(0.66, 0.56, 0.46), 0.6) * (0.45 + tl * 1.6);
	vec3 col = mix(wall, top, flatness);
	col *= alb * 2.0;
	// Undersides, out of reach of weather: darker, cooler.
	col *= mix(1.0, 0.72, smoothstep(0.0, -0.7, n.y));
	ALBEDO = col;
	ROUGHNESS = 0.9;
	vec3 nw = normalize(mix(wn, tnrm, flatness));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}

void light() {
	vec3 lw = normalize((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz);
	float vis = (LIGHT_IS_DIRECTIONAL && dot(lw, normalize(sun_world)) > 0.99) ? sunvis : 1.0;
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float wrap = max((dot(NORMAL, LIGHT) + 0.2) / 1.2, 0.0);
	DIFFUSE_LIGHT += mix(ndl, wrap, 0.35) * vis * ATTENUATION * LIGHT_COLOR / PI;
}
