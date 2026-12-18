shader_type spatial;
// A worn garment recoloured: the texture's light and shade (seams, folds,
// pockets, wear) kept, its hue replaced by the cloth's. A MakeHuman work
// suit (blue denim over a grey shirt) becomes a flight suit.

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform vec3 cloth : source_color = vec3(0.36, 0.38, 0.32);
// How much the denim's darkness is evened out against the shirt's: a suit
// is one cloth, so the two halves should be one tone.
uniform float even = 0.6;

void fragment() {
	vec3 t = texture(tex, UV).rgb;
	float lum = dot(t, vec3(0.2126, 0.7152, 0.0722));
	// Denim is about 0.12, the shirt about 0.4: lift the dark side.
	float l = mix(lum, sqrt(lum * 0.35), even);
	ALBEDO = cloth * l * 2.4;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
