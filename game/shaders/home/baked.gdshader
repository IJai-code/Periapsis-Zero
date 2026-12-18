shader_type spatial;
// A surface lit by path tracing ahead of time (art/godot/wren_room.py):
// its own scanned colour times the light baked into the shared light map
// (UV2), so it reads as a photograph for the cost of two texture reads.
// The game's lights add only their highlights (albedo is black to them).
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_depth = 1.0;
uniform bool has_normal = false;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform sampler2D lightmap : filter_linear, repeat_disable;
// Stored as (L / lm_max) ^ (1 / lm_gamma).
uniform float lm_max = 24.0;
uniform float lm_gamma = 3.0;
uniform float exposure = 1.0;
uniform float alpha_cut = 0.0;
// One moving light the bake could not know: the Kestrel's engines going up
// past the window, its flashing lights. Plain Lambert, no shadow (its light
// comes through the window, onto what faces it).
uniform vec3 flash_pos = vec3(0.0, 0.0, 100.0);
uniform vec3 flash_color = vec3(0.0);

void fragment() {
	vec4 a = texture(albedo_tex, UV) * albedo_color;
	if (alpha_cut > 0.0 && a.a < alpha_cut) {
		discard;
	}
	vec3 l = pow(texture(lightmap, UV2).rgb, vec3(lm_gamma)) * lm_max;
	if (dot(flash_color, flash_color) > 0.0) {
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 to = flash_pos - wp;
		float d2 = dot(to, to);
		// Through the window only: the light is outside (+z), so nothing
		// behind the window wall's plane that faces away is lit.
		l += flash_color * max(dot(wn, to * inversesqrt(d2)), 0.0) / max(d2, 1.0);
	}
	ALBEDO = vec3(0.0);
	EMISSION = a.rgb * l * exposure;
	vec3 orm = texture(orm_tex, UV).rgb;
	// (Only the live lights' highlights come from here, on top of the baked
	// light: kept soft, so a scanned surface does not glitter.)
	ROUGHNESS = clamp(orm.g * roughness, 0.45, 1.0);
	METALLIC = orm.b * metallic;
	SPECULAR = 0.25;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
}
