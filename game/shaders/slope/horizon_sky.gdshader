shader_type sky;
// The sky from the Ladder: what someone hanging still just above a black
// hole's horizon sees.
//
// All of the universe's light that reaches them arrives inside one cone
// straight overhead (the escape cone); everything outside it is the hole.
// The deeper they hang, the narrower the cone: near the horizon its
// half-angle goes as the square root of the height above it. Inside the
// cone the whole sky is packed in: the zenith shows the stars directly
// overhead, and toward the cone's rim come light paths bent ever further
// round the hole, until at the rim the light has circled it (the photon
// ring), and the sky repeats in thinner and thinner rings. And light
// falling in is blueshifted and brightened by the same factor that slows
// the clocks: the stars go blue-white and hard.
//
// `cone` is the escape cone's half-angle in radians; `boost` the factor by
// which light falling from far away gains energy (the dilation the eye
// sees, softened for a screen). The star field is the Reach's own
// panorama (NASA's Deep Star Maps, art/godot/sky_reach.py).

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform float cone = 0.9;
uniform float boost = 1.5;
// The direction of "up" (away from the hole), in world space.
uniform vec3 outward = vec3(0.0, 1.0, 0.0);
// Turns the star field about `outward` (the Ladder's slow swing).
uniform float spin = 0.0;
// Tips the star field so what is overhead is the galaxy's bright core and
// not the panorama's empty pole.
uniform float tilt = 1.45;
uniform float turn = 0.0;
uniform float exposure = 1.0;


vec3 star_field(vec3 d) {
	float ct = cos(tilt), st = sin(tilt);
	d = vec3(d.x, ct * d.y - st * d.z, st * d.y + ct * d.z);
	float cr = cos(turn), sr = sin(turn);
	d = vec3(cr * d.x - sr * d.z, d.y, sr * d.x + cr * d.z);
	float u = atan(d.x, -d.z) / (2.0 * PI) + 0.5 + spin;
	float v = acos(clamp(d.y, -1.0, 1.0)) / PI;
	return texture(panorama, vec2(u, v)).rgb;
}

void sky() {
	vec3 up = normalize(outward);
	vec3 d = normalize(EYEDIR);
	float beta = acos(clamp(dot(d, up), -1.0, 1.0));
	// A tangent frame round `up`, for the azimuth.
	vec3 t1 = normalize(abs(up.y) < 0.99 ? cross(up, vec3(0.0, 1.0, 0.0)) : cross(up, vec3(1.0, 0.0, 0.0)));
	vec3 t2 = cross(up, t1);
	float phi = atan(dot(d, t2), dot(d, t1));

	// u: the ray's impact parameter as a fraction of the critical one.
	// (By angle, not its sine: high up the cone is wider than a hemisphere.)
	float u = clamp(beta / cone, 0.0, 1.0);
	// How far round the hole the light came: straight down the middle,
	// the far sky behind the zenith; near the rim, bent without limit
	// (logarithmically, as light just outside the photon sphere is).
	float bend = PI * u * u + 0.55 * max(-log(max(1.0 - u, 1e-4)) - 0.2, 0.0) * u * u * u;
	vec3 far = cos(bend) * up + sin(bend) * (cos(phi + spin) * t1 + sin(phi + spin) * t2);
	vec3 c = star_field(far);

	// Blueshift: more energy per photon. A warm-to-blue swing of the
	// colour, and the light brighter by the same factor squared.
	float g = boost;
	vec3 shifted = c * mix(vec3(1.0), vec3(0.62, 0.85, 1.35), clamp(log(g) * 0.55, 0.0, 1.0));
	c = shifted * g * g;
	// The rim: the photon ring, thin and hot, then the hole.
	float rim = smoothstep(cone - 0.012, cone, beta) * (1.0 - smoothstep(cone, cone + 0.004, beta));
	c += vec3(0.85, 0.92, 1.0) * rim * 0.6 * g;
	float inside = 1.0 - smoothstep(cone, cone + 0.0025, beta);
	COLOR = c * inside * exposure;
}
