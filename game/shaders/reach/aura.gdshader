shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;
// A glow round a world (WorldLook): brightest at its edge, breathing, and
// wavering, the Phantom's quantum shimmer. Or (coma 1) a comet's coma: the
// gas and dust you look through, thickest toward the nucleus (about one
// over the distance from it, a cloud thinning as the square) and nothing
// at its edge. As a rim it read as a glass bubble round the Wanderer
// (2026-12-19).

uniform vec4 color : source_color = vec4(0.6, 0.4, 1.0, 1.0);
uniform float strength = 1.0;
uniform float pulse = 0.6;
uniform float coma = 0.0;
// The nucleus's radius over the coma's: over its disk only the near half
// of the coma is in front of it, and the sunlit rock outshines it.
uniform float core = 0.33;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - nv, 2.4);
	// How far off the centre this line of sight passes, over the radius
	// (from the ray itself: close to, the surface's own slant is not it).
	vec3 centre = MODEL_MATRIX[3].xyz;
	float r = length(wpos - centre);
	vec3 ray = normalize(wpos - CAMERA_POSITION_WORLD);
	float b = length(cross(ray, centre - CAMERA_POSITION_WORLD)) / max(r, 0.001);
	float through = max((1.0 / (b + 0.2) - 1.0 / 1.2) / (5.0 - 1.0 / 1.2), 0.0) * 0.45;
	through *= mix(0.4, 1.0, smoothstep(core * 0.92, core * 1.08, b));
	// Coming into it, it thins away (from inside, a coma this faint is
	// no glow you would see).
	through *= smoothstep(1.0, 1.4, length(CAMERA_POSITION_WORLD - centre) / max(r, 0.001));
	float breathe = mix(0.7 + 0.3 * sin(TIME * pulse * 6.2831), 1.0, coma);
	float waver = mix(0.85 + 0.15 * sin(UV.x * 40.0 + TIME * 2.0) * sin(UV.y * 31.0 - TIME * 1.3), 1.0, coma);
	ALBEDO = color.rgb * mix(rim, through, coma) * strength * breathe * waver;
}
