shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, skip_vertex_transform, fog_disabled;
// A film camera, as one pass over the finished frame (Film puts a quad on
// the camera): focus from the depth buffer (things off the focal plane go
// soft, the way a wide-open lens does), a little colour fringing toward the
// edges, red halation round the brightest things, grain that moves, the
// corners falling off, and black bars when the story takes the frame.
// One pass, twelve taps: cheap enough for a weak laptop.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float focus = 1.0;       // metres
uniform float aperture = 0.0;    // 0 = everything sharp; 1 ~ f/1.4 at 35 mm
uniform float max_blur = 0.006;  // of the frame's height
uniform float grain = 0.045;
uniform float fringe = 0.0009;
uniform float halation = 0.18;
uniform float vignette = 0.32;
uniform float bars = 0.0;        // 0..1, eases the 2.39:1 bars in

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float view_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return -v.z / v.w;
}

// Circle of confusion, as a fraction of the frame height.
float coc(float z) {
	return clamp(aperture * abs(z - focus) / (z * max(focus, 0.05)) * 0.008, 0.0, max_blur);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 c = uv - 0.5;
	float r2 = dot(c * vec2(aspect, 1.0), c * vec2(aspect, 1.0));

	// Colour fringing: red and blue land a touch apart, more at the edges.
	vec2 f = c * fringe * r2 * 4.0;
	vec3 col;
	col.r = texture(screen, uv + f).r;
	col.g = texture(screen, uv).g;
	col.b = texture(screen, uv - f).b;

	if (aperture > 0.0) {
		float z = view_depth(uv, INV_PROJECTION_MATRIX);
		float b = coc(z);
		if (b > px.y * 1.5) {
			// A ring of taps the size of the blur circle, plus the screen's
			// own mip at that size so it stays smooth with few taps.
			float lod = log2(max(b * VIEWPORT_SIZE.y * 0.18, 1.0));
			vec3 acc = textureLod(screen, uv, lod).rgb;
			float w = 1.0;
			float a0 = hash(uv * VIEWPORT_SIZE + TIME) * 6.2832;
			for (int i = 0; i < 12; i++) {
				float a = a0 + float(i) * 2.39996;
				float rr = sqrt((float(i) + 0.5) / 12.0);
				vec2 o = vec2(cos(a), sin(a)) * rr * b * vec2(1.0 / aspect, 1.0);
				// Nearer, sharper things do not bleed into a blurred background.
				float zt = view_depth(uv + o, INV_PROJECTION_MATRIX);
				float ok = zt < z - 0.25 ? smoothstep(0.0, b, coc(zt)) : 1.0;
				acc += textureLod(screen, uv + o, lod * 0.6).rgb * ok;
				w += ok;
			}
			col = mix(col, acc / w, smoothstep(px.y * 1.5, px.y * 5.0, b));
		}
	}

	// Halation: the film's red layer glowing round the brightest light.
	vec3 hi = textureLod(screen, uv, 5.0).rgb;
	float l = max(max(hi.r, hi.g), hi.b);
	col += vec3(1.0, 0.32, 0.12) * smoothstep(0.75, 1.6, l) * halation * l;

	col *= mix(1.0, smoothstep(1.15, 0.15, r2), vignette);

	// Grain: finer in the light, heavier in the shadows, new every frame.
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float g = hash(floor(uv * VIEWPORT_SIZE / 1.5) + fract(TIME * 23.0) * 97.0) - 0.5;
	col += g * grain * mix(1.0, 0.35, clamp(lum, 0.0, 1.0));

	// 2.39:1 bars.
	float keep = aspect / 2.39 * 0.5;
	float edge = mix(0.5, keep, bars);
	col *= step(abs(c.y), edge);

	ALBEDO = col;
}
