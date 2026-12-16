#include "res://shaders/reference_globals.gdshaderinc"

uniform bool broad = true;
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;

// Smooth noise over metre-scale curls. Smaller foam details use river grain.
float fall_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float fall_noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(fall_hash(a),fall_hash(a+vec2(1.0,0.0)),f.x),
		mix(fall_hash(a+vec2(0.0,1.0)),fall_hash(a+vec2(1.0)),f.x),f.y);
}

vec3 fall_light(vec3 n) {
	vec3 sky = zs_hemi_sky*zs_hemi_energy/PI;
	float wrap = clamp(0.48+0.52*dot(n,zs_key_direction),0.0,1.0);
	return 0.86*sky + zs_key_irradiance/PI*(0.05+0.75*wrap*wrap);
}
