shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://shaders/falls_torrent.gdshaderinc"

varying vec3 world;
varying vec2 parcel;
varying float boil;

void vertex() {
	float t = zs_flow_time;
	float d = UV2.x;
	float x = UV.x;
	// The impact swells and breaks towards the viewer. Dissipate over
	// the first thirty metres of tailwater and taper into the river.
	float toe = smoothstep(-9.0,1.0,d)*(1.0-smoothstep(3.0,25.0,d));
	float sides = smoothstep(0.0,5.0,UV2.y);
	float crossflow = 0.9*sin(x*0.5+0.28*d-t*1.6);
	parcel = vec2(x+crossflow,UV.y-t*5.9);
	float eddy = fall_noise(parcel*vec2(0.21,0.28));
	float bubbles = fall_noise(parcel*vec2(0.48,0.7)+eddy*0.61);
	boil = 0.57*eddy+0.43*bubbles;
	float roller = 0.55 + 0.45*sin(1.06*d-t*4.3+eddy*4.7+x*0.33);
	VERTEX.y += sides*toe*(broad ? 1.0 : 0.7)*(0.55+2.5*boil*boil+1.24*roller);
	VERTEX.z += sides*toe*0.46*roller;
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	float t = zs_flow_time;
	float d = UV2.x;
	float roil = fall_noise(parcel*0.58+boil);
	float cell = texture(grain,parcel*0.16+0.13*roil).r;
	float fizz = texture(grain,parcel*0.45+vec2(0.0,t*0.43)+0.17*cell).r;
	float pin = texture(grain,parcel*1.3).r;
	float body = clamp(0.35*boil+0.26*roil+0.24*cell+0.15*fizz,0.0,1.0);
	float halo = smoothstep(-9.5,-2.0,d)*(1.0-smoothstep(6.0,33.0,d));
	float edge = smoothstep(0.0,4.0,UV2.y);
	float foam = smoothstep(0.4,0.59,body+0.32*halo-0.19);
	vec3 n = normalize(cross(dFdx(world),dFdy(world)));
	if (n.y<0.0) n = -n;
	vec3 white = vec3(0.86,1.0,1.05)*(0.50+0.63*body+0.27*pin);
	vec3 churn = vec3(0.073,0.44,0.39)*(0.61+0.71*fizz);
	ALBEDO = mix(churn,white,foam)*fall_light(normalize(n+vec3(0.0,0.7,0.0)));
	ALPHA = edge*halo*(0.66+0.34*foam);
}
