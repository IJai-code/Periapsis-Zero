shader_type spatial;
// The Reach's people in work gear (art/godot/crew_people.py): a quilted
// parka or woven trousers in the person's own colour. The garment's own
// normal map keeps its folds; a fabric scan (ambientCG, CC0) tiles over
// it; the vertex colours' red is reflective tape.

uniform vec3 color : source_color = vec3(0.6, 0.3, 0.2);
uniform sampler2D fabric_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fabric_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D fold_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D fold_ao : hint_default_white, filter_linear_mipmap;
uniform float tiling = 5.0;
uniform float tape = 1.0;
uniform float rough = 0.7;

void fragment() {
	vec2 fuv = UV * tiling;
	float f = dot(texture(fabric_albedo, fuv).rgb, vec3(0.333));
	float ao = texture(fold_ao, UV).r;
	float t = tape * COLOR.r;
	vec3 c = color * mix(0.72, 1.12, f) * mix(0.55, 1.0, ao);
	ALBEDO = mix(c, vec3(0.6, 0.62, 0.64), t);
	ROUGHNESS = mix(rough, 0.32, t);
	vec3 n1 = texture(fold_normal, UV).xyz * 2.0 - 1.0;
	vec3 n2 = texture(fabric_normal, fuv).xyz * 2.0 - 1.0;
	NORMAL_MAP = normalize(vec3(n1.xy + n2.xy * 0.9, n1.z)) * 0.5 + 0.5;
	// Retroreflective tape catches a little of any light at all.
	EMISSION = vec3(0.7, 0.72, 0.75) * t * 0.05;
}
