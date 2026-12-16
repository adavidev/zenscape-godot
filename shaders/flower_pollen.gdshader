shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Pollen off a flower drift (scripts/endless/flower_pollen.gd): a tiny bright
// speck whose whole flight is worked out here from what it was born with.
//   MODEL_MATRIX[0]  x size (m), y life (s), z its own phase
//   MODEL_MATRIX[1]  the wind's carry (world m/s)
//   MODEL_MATRIX[2]  x how high it rises (m), y its spread across (m/s^0.5)
//   MODEL_MATRIX[3]  where it was born (world)
//   INSTANCE_CUSTOM  x when it was born (the script's clock), y a phase
//   COLOR            its tint and opacity
// It is lifted by a gust (picking up the air's speed over PICKUP s), rises a
// little and levels off, spreads across the wind as it goes, wanders, and
// fades out over its last share of life. A speck is never drawn smaller than
// MIN_PX pixels: farther it keeps that size and fades instead, so a wisp far
// ahead reads as a faint glitter rather than vanishing. It glows, the more
// the lower the sun and the more it is seen against the sun (backlit).
#include "res://shaders/reference_globals.gdshaderinc"

uniform float now = 0.0;
// The 3D view's height in pixels (set by the script each frame: the
// shader's VIEWPORT_SIZE read wrong in the vertex stage here).
uniform float screen_h = 900.0;
const float PICKUP = 0.7;
const float RISE_TIME = 1.4;
const float MIN_PX = 2.5;
const float HAZE = 900.0;

varying float opacity;
varying vec3 tint;

void vertex() {
	vec3 born = MODEL_MATRIX[3].xyz;
	float size = MODEL_MATRIX[0].x;
	float life = MODEL_MATRIX[0].y;
	float ph = MODEL_MATRIX[0].z;
	vec3 carry = MODEL_MATRIX[1].xyz;
	float rise = MODEL_MATRIX[2].x;
	float spread = MODEL_MATRIX[2].y;
	float t = now - INSTANCE_CUSTOM.x;
	if (t < 0.0 || t > life) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
		opacity = 0.0;
		tint = vec3(0.0);
	} else {
		float ease = exp(-t / PICKUP);
		vec3 across = normalize(vec3(-carry.z, 0.0, carry.x) + vec3(1.0e-4, 0.0, 0.0));
		float side = sin(ph * 3.7);
		vec3 centre = born + carry * (t - PICKUP * (1.0 - ease));
		centre.y += rise * (1.0 - exp(-t / RISE_TIME)) + 0.18 * sin(t * 1.9 + ph);
		centre += across * (side * spread * sqrt(t) + 0.22 * sin(t * 1.3 + ph * 2.1));
		vec3 moving = carry * (1.0 - ease) + vec3(0.0, rise / RISE_TIME * exp(-t / RISE_TIME), 0.0);

		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 forward = INV_VIEW_MATRIX[2].xyz;
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		float dist = length(centre - cam);
		float least = MIN_PX * 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * screen_h);
		float fade = 1.0;
		if (size < least) {
			fade = size / least;
			size = least;
		}
		moving -= forward * dot(moving, forward);
		float speed = length(moving);
		vec3 along = speed > 0.001 ? moving / speed : right;
		vec3 wide = normalize(cross(forward, along));
		float stretch = 1.0 + clamp(speed * 0.12, 0.0, 1.2);
		vec3 world = centre + (along * VERTEX.x * stretch + wide * VERTEX.y / sqrt(stretch)) * size;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);

		float in_ = smoothstep(0.0, 0.4, t);
		float out_ = 1.0 - smoothstep(life * 0.5, life, t);
		// Farther, faded less than its shrink would ask (a glitter, not gone),
		// and hazed with the distance.
		opacity = COLOR.a * in_ * out_ * pow(fade, 0.25) * exp(-dist / HAZE);
		vec3 sun = normalize(zs_sun_direction);
		vec3 view = (centre - cam) / max(dist, 1.0e-3);
		float low = 1.0 - smoothstep(0.18, 0.75, sun.y);
		float back = pow(max(dot(view, sun), 0.0), 4.0);
		// Fainter at noon, glowing in a low sun and most against it.
		opacity *= mix(0.5, 1.0, low);
		tint = COLOR.rgb * (1.0 + low * (0.8 + 2.5 * back));
	}
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float soft = (exp(-d * d * 3.0) * 0.6 + exp(-d * d * 12.0) * 0.8) * (1.0 - smoothstep(0.75, 1.0, d));
	vec3 light = zs_key_irradiance / PI * zs_celestial_clear + zs_hemi_sky * zs_hemi_energy / PI;
	float bright = dot(light, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = tint * (0.55 + 0.6 * bright);
	ALPHA = clamp(soft * opacity * 1.3, 0.0, 1.0);
}
