shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords;
#include "res://shaders/reference_globals.gdshaderinc"
#include "res://shaders/nahanni_surge.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 downstream = vec2(0.0,-1.0);
varying float opacity;
varying vec2 cloud_uv;
varying flat float mist;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	mist = float(seed.w<0.0);
	float life = mix(1.26,1.75,mist);
	float age = fract(zs_flow_time/life+seed.x);
	float t = age*life;
	// Hold the impulse from the instant of launch throughout the arc.
	float hit = rapid_surge(abs(seed.w),zs_flow_time-t);
	vec3 v = vec3((seed.y-0.5)*(2.9+2.4*hit),2.3+seed.z*1.8+hit*2.6,-2.7-seed.y*2.1);
	vec3 offset = v*t-vec3(0.0,4.9*t*t,0.0);
	vec3 travel = mix(offset,vec3(v.x*0.38,0.29+hit*0.53,v.z*0.78)*t,mist);
	vec2 across = vec2(-downstream.y,downstream.x);
	travel.xz = across*travel.x-downstream*travel.z;
	v.xz = across*v.x-downstream*v.z;
	vec3 center = MODEL_MATRIX[3].xyz+travel;
	vec2 q = UV*2.0-1.0;
	cloud_uv = UV*0.38+seed.xy+vec2(0.0,age*0.24);
	float radius = mix(0.008+seed.x*0.022,0.39+age*1.62,mist);
	vec2 velocity = (VIEW_MATRIX*vec4(v-vec3(0.0,9.8*t,0.0),0.0)).xy;
	vec2 along = normalize(velocity+vec2(0.001));
	vec2 streak = vec2(along.y,-along.x)*q.x+along*q.y*(1.0+0.25*length(velocity));
	vec2 sprite = mix(streak,q,mist)*radius;
	VERTEX = center+INV_VIEW_MATRIX[0].xyz*sprite.x+INV_VIEW_MATRIX[1].xyz*sprite.y;
	float d = distance(center,CAMERA_POSITION_WORLD);
	float end = mix(min(1.0,2.0*v.y/(9.8*life)),1.0,mist);
	opacity = smoothstep(0.0,0.12,age)*(1.0-smoothstep(end*0.63,end,age))*(0.4+0.6*hit)
		*smoothstep(0.2,1.4,d)*(1.0-smoothstep(75.0,155.0,d));
}

void fragment() {
	vec2 q = UV*2.0-1.0;
	float alpha = mix(0.94,0.23*texture(grain,cloud_uv).r,mist);
	ALBEDO = vec3(0.83,0.94,1.0)*(zs_hemi_sky*zs_hemi_energy*1.4+zs_key_irradiance*0.78)/PI;
	ALPHA = (1.0-smoothstep(0.08,1.0,dot(q,q)))*opacity*alpha;
}
