shader_type canvas_item;
render_mode blend_premul_alpha;
// The camera's own look over every scene: a soft vignette and a fine,
// moving grain, the way a lens and film would leave it. Under the HUD.
// Drawn over the picture by blending, not by reading it back: a copy of
// the whole screen every frame cost a millisecond on a Retina laptop.

uniform float vignette = 0.32;
uniform float grain = 0.035;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 q = (SCREEN_UV - 0.5) * vec2(1.25, 1.0);
	float v = vignette * smoothstep(0.25, 0.85, length(q));
	float n = hash(SCREEN_UV * 1000.0 + fract(TIME * 7.3) * 91.0) - 0.5;
	// Each grain a step toward white or toward black.
	float g = abs(n) * grain * 1.6;
	float w = n > 0.0 ? g : 0.0;
	// out = w + picture * (1 - v) * (1 - g)
	COLOR = vec4(vec3(w), 1.0 - (1.0 - v) * (1.0 - g));
}
