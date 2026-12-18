shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Light falling through the skylight into dusty air: brightest at its core
// and near the skylight, soft at its edges, fading toward the floor, and
// never quite still (the dust in it moving).

uniform vec3 colour : source_color = vec3(0.7, 0.82, 1.0);
uniform float strength = 0.08;

void fragment() {
	// UV.y: 0 at the top of a CylinderMesh, 1 at the bottom.
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	float fall = mix(1.0, 0.25, UV.y) * smoothstep(1.0, 0.85, UV.y);
	float drift = 0.85 + 0.15 * sin(TIME * 0.4 + UV.x * 18.0 + UV.y * 7.0);
	ALBEDO = colour * strength * edge * fall * drift;
}
