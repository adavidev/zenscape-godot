shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/reference_globals.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 local_eye;
varying vec3 surface;

void vertex() {
	local_eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	surface = VERTEX;
}

// March only the air between tide and rim, stopping at the first
// visible rock or aircraft. Sample in the plane of the broken roof.
void fragment() {
	vec3 sun = zs_sun_direction;
	vec3 ray = normalize(surface - local_eye);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float stop = length(view.xyz) / max(view.w, 0.00001);
	vec3 inv = sign(ray) / max(abs(ray), vec3(0.00001));
	vec3 a = (-vec3(129.0, 56.0, 129.0) - local_eye) * inv;
	vec3 b = (vec3(129.0, 56.0, 129.0) - local_eye) * inv;
	vec3 near_t = min(a,b), far_t = max(a,b);
	float start = max(max(near_t.x,near_t.y),max(near_t.z,0.0));
	float end = min(min(far_t.x,far_t.y),min(far_t.z,stop));
	float stride = max(0.0,end-start)/24.0;
	float offset = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(0.06711,0.005838))));
	vec3 p = local_eye + ray*(start+offset*stride);
	vec2 slope = skylight_slope(sun);
	float lit = 0.0;
	for (int i=0;i<24;i++) {
		vec2 uv = p.xz + (25.0-p.y)*slope;
		float d = length(uv*vec2(0.94,1.06));
		float mask = (1.0-smoothstep(16.0,44.0,d))*smoothstep(-56.0,-37.0,p.y);
		float beam = sin(dot(uv,vec2(0.16,0.39))+0.19*TIME) + 0.56*cos(dot(uv,vec2(0.51,-0.12)));
		float comb = sin(uv.y*1.2 + uv.x*0.2 + sin(uv.x*0.31));
		lit += mask*(0.11 + 0.55*smoothstep(0.22,1.56,beam+0.26*comb))*(0.64+p.y*0.004);
		p += ray*stride;
	}
	float scatter = 0.45+0.55*pow(max(dot(ray,sun),0.0),3.0);
	ALBEDO = vec3(1.0,0.72,0.37)*scatter;
	ALPHA = clamp(lit*stride*0.023,0.0,0.55)*smoothstep(0.06,0.52,sun.y)*zs_celestial_clear
		* (1.0-smoothstep(0.36,0.99,abs(ray.y))) * (depth<0.000001 ? 0.08 : 1.0);
}
