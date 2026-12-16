shader_type spatial;
// The Kestrel's printed panels (art/godot/kestrel_cockpit.py bakes them into
// one texture): dark paint, its legends lit from behind the way real
// instrument panels are. Light print glows; the paint, the dim legends and
// the data plate only take the cabin's light.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float backlight = 1.6;
// The pilot's panel dimmer (the game turns it down on the ground in daylight).
uniform float dimmer = 1.0;

void fragment() {
	vec3 c = texture(atlas, UV).rgb;
	float hi = max(c.r, max(c.g, c.b));
	float lit = smoothstep(0.66, 0.86, hi);
	ALBEDO = c;
	// Painted metal: satin, a little rougher where the paint is darker.
	ROUGHNESS = mix(0.72, 0.5, smoothstep(0.04, 0.2, hi));
	METALLIC = 0.0;
	SPECULAR = 0.4;
	EMISSION = c * lit * backlight * dimmer;
}
