shader_type spatial;
// A rainbow: sunlight sent back by falling drops, one internal reflection
// for the primary bow and two for the secondary, at the angles water's
// refractive index gives (Rainbow has the numbers). Drawn on a shell
// round the camera, so ground nearer than the shell hides it and the sky,
// hills and rain beyond it carry it.
render_mode unshaded, blend_add, depth_draw_never, cull_front, fog_disabled, shadows_disabled, ambient_light_disabled;

// Brightness against the angle from the point opposite the sun, 0 to
// 64 degrees, linear: already blurred by the sun's own disc.
uniform sampler2D bow : hint_default_black, filter_linear, repeat_disable;
// Toward the sun.
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
// The sunlight's colour times how much of it reaches the rain.
uniform vec3 light = vec3(0.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(wpos - CAMERA_POSITION_WORLD);
	float th = degrees(acos(clamp(dot(d, -sun_dir), -1.0, 1.0)));
	ALBEDO = texture(bow, vec2(th / 64.0, 0.5)).rgb * light * (1.0 - step(63.5, th));
}
