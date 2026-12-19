shader_type spatial;
render_mode cull_back;
// A rock thrown out of a landing, glowing as it flies and cooling to
// black: the particle's colour (red) is its heat, 1 white-hot to 0 cold.
// Hot rock goes yellow, orange, dull red, then dark (a black body).

uniform vec3 rock : source_color = vec3(0.16, 0.13, 0.11);

void fragment() {
	float heat = clamp(COLOR.r, 0.0, 1.0);
	vec3 body = mix(vec3(0.55, 0.06, 0.01), vec3(1.0, 0.45, 0.12), smoothstep(0.25, 0.7, heat));
	body = mix(body, vec3(1.0, 0.85, 0.6), smoothstep(0.75, 1.0, heat));
	ALBEDO = rock * (1.0 - heat * 0.8);
	ROUGHNESS = 0.92;
	EMISSION = body * heat * heat * 7.0;
}
