shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A searchlight through ash and dust: soft, brightest along its axis and
// near the lamp, gone at its edges and its far end. (A flat cone with one
// alpha read as a paper triangle.)
uniform vec4 color : source_color = vec4(1.0, 0.85, 0.6, 0.07);

void fragment() {
	float face = abs(dot(NORMAL, VIEW));
	// The cylinder's UV.y runs along the beam, lamp at the top (0).
	float along = 1.0 - smoothstep(0.0, 1.0, UV.y);
	float k = pow(face, 2.5) * along * along;
	ALBEDO = color.rgb * color.a * k * 2.2;
}
