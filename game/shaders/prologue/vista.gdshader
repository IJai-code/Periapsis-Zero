shader_type sky;
// The view from Wren's window (art/godot/cradle_vista.py): everything far
// away, path traced once into a panorama. The room faces +Z; the render
// holds the half of the sphere round that (u 0.2..0.8 of the full
// equirectangular image), stored as (L / vmax) ^ (1 / vgamma).

uniform sampler2D vista : filter_linear, repeat_disable;
uniform float vmax = 16.0;
uniform float vgamma = 3.0;
uniform float gain = 3.6;
uniform float u0 = 0.2;
uniform float u1 = 0.8;

void sky() {
	vec3 d = normalize(EYEDIR);
	float u = 0.5 - atan(d.x, d.z) / TAU;
	float v = acos(clamp(d.y, -1.0, 1.0)) / PI;
	float uu = (u - u0) / (u1 - u0);
	vec3 c = vec3(0.0);
	if (uu > 0.0 && uu < 1.0) {
		c = pow(texture(vista, vec2(uu, v)).rgb, vec3(vgamma)) * vmax;
	}
	COLOR = c * gain;
}
