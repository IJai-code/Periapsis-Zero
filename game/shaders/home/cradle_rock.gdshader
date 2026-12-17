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

// Three-way projection of a scan and its normal map (whiteout blend). An
// axis that adds under 2% is not read at all: on a wall that is most of
// them, a third of the reads saved.
void tri(sampler2D col_t, sampler2D nor_t, vec3 p, vec3 n, float s, out vec3 col, out vec3 nrm) {
	vec3 w = pow(abs(n), vec3(5.0));
	w /= (w.x + w.y + w.z);
	w = max(w - 0.02, 0.0);
	w /= (w.x + w.y + w.z);
	col = vec3(0.0);
	vec3 tx = vec3(0.0);
	vec3 ty = vec3(0.0);
	vec3 tz = vec3(0.0);
	if (w.x > 0.0) {
		vec2 ux = vec2(p.z, -p.y) / s;
		col += texture(col_t, ux).rgb * w.x;
		tx = texture(nor_t, ux).xyz * 2.0 - 1.0;
		tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	}
	if (w.y > 0.0) {
		vec2 uy = p.xz / s;
		col += texture(col_t, uy).rgb * w.y;
		ty = texture(nor_t, uy).xyz * 2.0 - 1.0;
		ty.y = -ty.y;
		ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	}
	if (w.z > 0.0) {
		vec2 uz = vec2(p.x, -p.y) / s;
		col += texture(col_t, uz).rgb * w.z;
		tz = texture(nor_t, uz).xyz * 2.0 - 1.0;
		tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	}
	nrm = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z + n * 1e-4);
}

// The same, colour only.
vec3 tri_col(sampler2D col_t, vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(5.0));
	w /= (w.x + w.y + w.z);
	w = max(w - 0.02, 0.0);
	w /= (w.x + w.y + w.z);
	vec3 col = vec3(0.0);
	if (w.x > 0.0) col += texture(col_t, vec2(p.z, -p.y) / s).rgb * w.x;
	if (w.y > 0.0) col += texture(col_t, p.xz / s).rgb * w.y;
	if (w.z > 0.0) col += texture(col_t, vec2(p.x, -p.y) / s).rgb * w.z;
	return col;
}

void fragment() {
	vec3 n = normalize(wnorm);
	// The face's own normal: on the far mesh's twenty-metre faces the
	// smoothed normal leans up at a rim, and a wall lit as ground showed
	// pale wedges hanging from every mesa top.
	vec3 fn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	fn *= sign(dot(fn, n) + 1e-4);
	float steep = 1.0 - smoothstep(0.35, 0.7, fn.y);
	n = normalize(mix(n, fn, steep * 0.45));
	float alb = 0.5;
	sunvis = 1.0;
	if (use_map) {
		vec2 muv = (wpos.xz - map_rect.xy) / map_rect.zw;
		vec4 m = texture(macro_map, muv);
		if (m.a < 0.5) discard;
		vec2 nxz = m.rg * 2.0 - 1.0;
		vec3 mn = normalize(vec3(nxz.x, sqrt(max(1.0 - dot(nxz, nxz), 0.02)), nxz.y));
		n = normalize(mix(n, mn, smoothstep(0.2, 0.6, n.y) * (1.0 - steep)));
		alb = 0.55;
		// The baked shadow is a map seen from above, a texel a metre and a
		// half: on a wall each rim texel ran down the face as a drip. Walls
		// read it soft (a mesa's shadow on another, not its own edge).
		float lie = smoothstep(0.45, 0.8, n.y);
		sunvis = m.b;
		if (lie < 1.0) {
			sunvis = mix(textureLod(macro_map, muv, 4.5).b, m.b, lie);
		}
	}
	float y = use_map ? wpos.y : opos.y;
	// The wall is a real canyon wall, photographed (Poly Haven cliff_side,
	// CC0): its own colour, read at three sizes so it holds from a hand's
	// width to the far mesas. Up close the stone; at thirty metres a repeat
	// its beds; at two hundred the cliff's big bands. The bands are the
	// rock's, not a gradient laid over it (that read as a layer cake).
	float dcam = length(wpos - CAMERA_POSITION_WORLD);
	float near1 = 1.0 - smoothstep(60.0, 260.0, dcam);
	float near2 = 1.0 - smoothstep(500.0, 2200.0, dcam);
	vec3 c1 = vec3(0.36);
	vec3 n1 = n;
	if (near1 > 0.0) {
		tri(wall_tex, wall_nor, wpos, n, detail_m * 0.45, c1, n1);
	}
	vec3 c2;
	vec3 n2;
	tri(wall_tex, wall_nor, wpos + vec3(37.0, 11.0, 53.0), n, detail_m * 3.4, c2, n2);
	vec3 c3 = tri_col(wall_tex, wpos + vec3(-210.0, 0.0, 90.0), n, detail_m * 24.0);
	vec3 n3 = n;
	float l1 = dot(c1, vec3(0.3, 0.5, 0.2));
	float l2 = dot(c2, vec3(0.3, 0.5, 0.2));
	// Colour from the big read, the finer reads as light and shade on it
	// (each fades out where it would only shimmer).
	vec3 wall = c3 * mix(1.0, l2 / 0.36, 0.75 * near2) * mix(1.0, l1 / 0.36, 0.7 * near1);
	// A hint of the old strata texture, for colour drift from bed to bed.
	float warp = (vnoise(wpos.xz * 0.003) - 0.5) * 40.0;
	vec3 band = texture(strata, vec2((y + warp) / band_m + band_offset, 0.5)).rgb;
	wall *= mix(vec3(1.0), band / max(dot(band, vec3(0.333)), 0.05), 0.12);
	// Dust only where it can lie: a steep face never takes the top's colour
	// (it ran down the walls in streaks).
	// Judged by the face itself, not the smoothed normal: on the far
	// mesh's twenty-metre faces a rim vertex's normal leans up and dust
	// ran down the wall from it in wedges.
	float flatness = smoothstep(0.78, 0.93, min(n.y, fn.y + 0.06) + (vnoise(wpos.xz * 0.07) - 0.5) * 0.08);
	vec3 tc = vec3(0.36);
	vec3 tnrm = n;
	if (flatness > 0.0) {
		tri(top_tex, top_nor, wpos, n, detail_m * 0.6, tc, tnrm);
	}
	// Tops: the rubble scan's detail, in the colour of the wall's dust.
	float tl = dot(tc, vec3(0.3, 0.5, 0.2));
	vec3 top = mix(c3, vec3(0.6, 0.47, 0.36), 0.5) * (0.4 + tl * 1.7);
	vec3 col = mix(wall, top, flatness);
	col *= alb * 2.0;
	// Sandstone under a white sun is less saturated than a photo's colour
	// multiplied up: pulled a fifth of the way to grey.
	col = mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 0.78);
	// Undersides, out of reach of weather: darker, cooler.
	col *= mix(1.0, 0.72, smoothstep(0.0, -0.7, n.y));
	vec3 wn = normalize(mix(n3, mix(n2, n1, near1), near2));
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
