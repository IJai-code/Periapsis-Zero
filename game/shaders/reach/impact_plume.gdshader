shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A stone's landing from a simulated ground burst (art/godot/impact_flipbook.py):
// 64 frames of a Mantaflow fire-and-dust sim rendered in Cycles, 8 x 8 on
// one sheet, played once on an upright card that turns to face you. The
// sheet holds light, premultiplied: the fire adds, the dust covers. Its
// values are light over HDR, sRGB-encoded. Drawn mixed, the light divided
// back out by the cover (the web renderer added premultiplied blends, so
// the dark dust covered nothing, 2026-12-19).

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
// Which cell, with the fraction between it and the next.
uniform float frame = 0.0;
uniform float fade = 1.0;
// The light on the dust where it stands (the sky's and the sun's).
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
// The dust's own darkness against the land (thick dust is darker than the
// air it stands in; at 1 it was as pale as the haze behind it).
uniform float dust = 0.72;
uniform bool mirror = false;
const float HDR = 4.0;
const float COLS = 8.0;
const float CELLS = 64.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), MODEL_MATRIX[1], vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec4 cell(float i, vec2 uv) {
	i = clamp(i, 0.0, CELLS - 1.0);
	vec2 c = vec2(mod(i, COLS), floor(i / COLS));
	return texture(sheet, (c + uv) / COLS);
}

void fragment() {
	vec2 uv = UV;
	if (mirror) {
		uv.x = 1.0 - uv.x;
	}
	// Half a texel in from the cell's edge, so the next cell never bleeds in.
	uv = clamp(uv, vec2(0.004), vec2(0.996));
	float f = clamp(frame, 0.0, CELLS - 1.0);
	vec4 c = mix(cell(floor(f), uv), cell(floor(f) + 1.0, uv), fract(f));
	// The sim's open sides: what blew out of the box thins away, not cut.
	float edge = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x) * smoothstep(0.0, 0.1, UV.y);
	float k = edge * fade;
	float a = c.a * k;
	vec3 light = c.rgb * HDR * gain * k;
	// Fire is the part brighter than lit dust can be: it keeps its light;
	// the dust takes the place's light and its own darkness.
	float hot = smoothstep(0.35, 1.2, max(light.r, max(light.g, light.b)) / max(a, 0.05));
	light *= mix(tint * dust, vec3(1.0), hot);
	// Fire with little dust in front of it still shows (it is light).
	float cover = clamp(max(a, dot(light, vec3(0.3)) * 0.6), 0.0, 1.0);
	// (Divided by no less than a third: thin edges amplified every error
	// in the sheet into coloured speckle.)
	ALBEDO = light / max(cover, 0.33);
	ALPHA = cover;
}
