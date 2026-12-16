shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/reference_globals.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
varying vec2 offset;
varying vec3 plume;

float hash_at(vec2 p) {
	vec3 h = fract(p.xyx * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float cloud(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash_at(i),hash_at(i+vec2(1,0)),f.x),
		mix(hash_at(i+vec2(0,1)),hash_at(i+vec2(1,1)),f.x),f.y);
}

void vertex() {
	vec4 data = INSTANCE_CUSTOM;
	float t = fract(data.x + zs_flow_time * (0.13 + 0.12 * data.y));
	float rise = t * (2.0-t);
	float k = data.z;
	vec3 p = MODEL_MATRIX[3].xyz;
	p.y += rise * (5.0 + 18.0*data.y) * k;
	p.xz += vec2(0.305486,0.952197) * t * (16.0 + 8.0*k)
		+ vec2(0.952197,-0.305486) * data.w * rise * (data.x*22.0 - 8.0);
	vec3 cam = (VIEW_MATRIX * vec4(p,1.0)).xyz;
	cam.xy += VERTEX.xy * vec2(23.0,19.0) * k * (0.55 + t);
	VERTEX = cam;
	offset = UV * 2.0 - 1.0;
	float fade = smoothstep(0.0,0.22,t)*(1.0-smoothstep(0.26,1.0,t));
	plume = vec3(data.y*73.0, t, fade * smoothstep(2.0,29.0,-cam.z));
}

void fragment() {
	vec2 p = offset * 2.3 + vec2(plume.x,plume.y * 2.0);
	float n = cloud(p)*0.56 + cloud(p*2.3)*0.29 + cloud(p*5.1)*0.15;
	float body = 1.0 - smoothstep(0.02,0.93,dot(offset,offset));
	float foam = smoothstep(0.22,0.85,n + body*0.1);
	float depth = textureLod(depth_tex,SCREEN_UV,0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.0-1.0,depth,1.0);
	float gap = VERTEX.z - behind.z/max(behind.w,1e-6);
	ALBEDO = zs_cloud_sky * 0.32 + zs_cloud_sun * (0.13+0.21*foam)
		+ vec3(0.24,0.36,0.48)*zs_daylight;
	ALPHA = body * foam * plume.z * 0.35 * smoothstep(0.0,5.0,gap);
}
