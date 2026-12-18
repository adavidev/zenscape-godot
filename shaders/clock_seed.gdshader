shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A seed off a seed clock (scripts/endless/clock_seeds.gd): a thin parachute,
// a fan of fine hairs over a stalk and its small brown seed, its whole flight
// worked out here from what it was born with.
//   MODEL_MATRIX[0]  x size (m across), y life (s), z its own phase
//   MODEL_MATRIX[1]  the wind's carry (world m/s)
//   MODEL_MATRIX[2]  x how high it rises (m), y its spread across (m/s^0.5),
//                    z the wash's throw up (m/s)
//   MODEL_MATRIX[3]  where it was born (world)
//   INSTANCE_CUSTOM  x when it was born (the script's clock), y a phase,
//                    zw the wash's throw along the ground (m/s, xz)
//   COLOR            its hairs' colour and opacity
// The wash throws it back and up (dying away over THROW_TIME s), the air picks
// it up (PICKUP), it rises a little and settles slowly, rocking and wandering
// across the wind, and fades over its last half. Never drawn under MIN_PX
// pixels: farther it keeps that size and fades.
#include "res://shaders/reference_globals.gdshaderinc"

uniform float now = 0.0;
uniform float screen_h = 900.0;
const float THROW_TIME = 0.55;
const float THROW_UP_TIME = 0.8;
const float PICKUP = 1.0;
const float RISE_TIME = 1.8;
const float SETTLE = 0.16;
const float MIN_PX = 1.5;
const float HAZE = 700.0;

varying float opacity;
varying vec3 tint;
varying float backlit;

void vertex() {
	vec3 born = MODEL_MATRIX[3].xyz;
	float size = MODEL_MATRIX[0].x;
	float life = MODEL_MATRIX[0].y;
	float ph = MODEL_MATRIX[0].z;
	vec3 carry = MODEL_MATRIX[1].xyz;
	float rise = MODEL_MATRIX[2].x;
	float spread = MODEL_MATRIX[2].y;
	float throw_up = MODEL_MATRIX[2].z;
	vec2 throw = INSTANCE_CUSTOM.zw;
	float t = now - INSTANCE_CUSTOM.x;
	if (t < 0.0 || t > life) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
		opacity = 0.0;
		tint = vec3(0.0);
		backlit = 0.0;
	} else {
		float pick = exp(-t / PICKUP);
		vec3 centre = born + carry * (t - PICKUP * (1.0 - pick));
		centre.xz += throw * THROW_TIME * (1.0 - exp(-t / THROW_TIME));
		centre.y += throw_up * THROW_UP_TIME * (1.0 - exp(-t / THROW_UP_TIME));
		centre.y += rise * (1.0 - exp(-t / RISE_TIME)) - SETTLE * t * t / (t + 3.0) + 0.1 * sin(t * 2.1 + ph);
		vec3 across = normalize(vec3(-carry.z, 0.0, carry.x) + vec3(1.0e-4, 0.0, 0.0));
		centre += across * (sin(ph * 3.7) * spread * sqrt(t) + 0.15 * sin(t * 1.4 + ph * 2.1));

		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		float dist = length(centre - cam);
		float least = MIN_PX * 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * screen_h);
		float fade = 1.0;
		if (size < least) {
			fade = size / least;
			size = least;
		}
		// Upright, rocking as it rides.
		float rock = 0.4 * sin(t * 1.9 + ph) + 0.15 * sin(t * 3.3 + ph * 1.7);
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec3 r = right * cos(rock) + up * sin(rock);
		vec3 u = up * cos(rock) - right * sin(rock);
		vec3 world = centre + (r * VERTEX.x + u * VERTEX.y) * size;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);

		float in_ = smoothstep(0.0, 0.25, t);
		float out_ = 1.0 - smoothstep(life * 0.5, life, t);
		opacity = COLOR.a * in_ * out_ * pow(fade, 0.5) * exp(-dist / HAZE);
		tint = COLOR.rgb;
		vec3 view = (centre - cam) / max(dist, 1.0e-3);
		backlit = pow(max(dot(view, normalize(zs_sun_direction)), 0.0), 4.0);
	}
}

void fragment() {
	// y up, the hairs' crown a little over the middle.
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec2 c = q - vec2(0.0, 0.12);
	float d = length(c);
	float a = atan(c.x, c.y);
	float px = max(fwidth(q.x), 1.0e-4);
	// Fine hairs fanned over the top and out to the sides.
	float fan = 1.0 - smoothstep(1.75, 2.15, abs(a));
	float step_a = TAU / 22.0;
	float off = (fract(a / step_a + 0.5) - 0.5) * step_a;
	float perp = d * abs(sin(off));
	float hair = (1.0 - smoothstep(0.0, px * 1.2, perp)) * smoothstep(0.04, 0.12, d) * (1.0 - smoothstep(0.62, 0.85, d)) * fan;
	float fuzz = 0.16 * (1.0 - smoothstep(0.25, 0.8, d)) * fan;
	// The stalk down to the seed.
	float stalk = (1.0 - smoothstep(0.0, px * 1.1, abs(q.x))) * step(-0.72, q.y) * step(q.y, 0.12);
	vec2 s = (q - vec2(0.0, -0.8)) / vec2(0.07, 0.14);
	float seed = 1.0 - smoothstep(0.6, 1.0, length(s));
	vec3 light = zs_key_irradiance / PI * zs_celestial_clear * zs_daylight + zs_hemi_sky * zs_hemi_energy / PI;
	float bright = dot(light, vec3(0.2126, 0.7152, 0.0722));
	vec3 lit = tint * (light * 0.9 + vec3(0.18));
	vec3 glow = mix(tint, vec3(1.0, 0.96, 0.86), 0.4) * (1.0 + 0.8 * bright) * (1.0 + 1.6 * backlit * zs_daylight);
	vec3 hairs = mix(lit, glow, clamp(0.25 + backlit, 0.0, 1.0));
	vec3 brown = vec3(0.32, 0.22, 0.12) * (light * 0.9 + vec3(0.15));
	float h = clamp(hair * 0.85 + fuzz, 0.0, 1.0);
	ALBEDO = mix(hairs, brown, clamp(seed + stalk * 0.4, 0.0, 1.0) * (1.0 - h * 0.5));
	ALPHA = clamp(max(h, max(stalk * 0.55, seed * 0.9)), 0.0, 1.0) * opacity;
}
