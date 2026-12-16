shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/reference_globals.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool valley = false;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec2 p = world.xz+world.y*vec2(0.62,1.23);
	float rough = texture(grain,p/3.3).r;
	float fleck = texture(grain,p/0.47).r;
	float strata = world.y+0.22*world.x-0.17*world.z+rough*0.12+fleck*0.024;
	float seam = abs(fract(strata*2.7)-0.5);
	float cut = 1.0-smoothstep(0.0,0.045+fwidth(strata)*2.7,seam);
	float wet = 1.0-smoothstep(0.69,1.32,UV.x+0.4*(rough-0.5));
	// On the valley blocks, broaden the bedding and lose it on wet faces.
	if (valley) {
		float joint = abs(fract(strata*0.84 + rough*0.23)-0.5);
		cut = (1.0-smoothstep(0.01,0.066+fwidth(strata),joint))*0.64*(1.0-wet);
	}
	vec3 stone = COLOR.rgb*(0.36+rough*0.74+0.50*fleck-0.37*cut);
	stone *= mix(vec3(1.15,1.09,0.98),vec3(0.41,0.48,0.55),wet);
	if (valley) stone *= vec3(0.55,0.62,0.76);
	vec3 light = zs_hemi_sky*zs_hemi_energy*1.24 + zs_key_irradiance*(0.11+0.89*max(dot(face,zs_key_direction),0.0));
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world);
	float gloss = pow(max(0.0,dot(reflect(-eye,face),zs_key_direction)),38.0);
	ALBEDO = (stone*light+wet*gloss*zs_key_irradiance*0.18)/PI;
}
