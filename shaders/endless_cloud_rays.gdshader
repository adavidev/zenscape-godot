shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/reference_globals.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D cloud_shape : filter_nearest, repeat_disable;
uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec4 square;
uniform float sea_y;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 sun = normalize(zs_sun_direction);
	float light = smoothstep(0.055, 0.16, sun.y) * (1.0 - smoothstep(0.36, 0.78, sun.y)) * zs_celestial_clear;
	if (light < 0.001 || square.z < 1.0) discard;
	vec3 eye = CAMERA_POSITION_WORLD;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * view.xyz);
	float phase = smoothstep(0.24, 0.98, dot(ray, sun));
	phase *= 1.0 - smoothstep(-0.03, sun.y + 0.08, ray.y);
	if (phase < 0.001 || eye.y <= sea_y) discard;

	// The transparent sea and clouds aren't in opaque depth.
	float reach = min(2600.0, length(view.xyz) / max(view.w, 1e-6));
	if (ray.y < -0.001) reach = min(reach, (sea_y - eye.y) / ray.y);
	vec2 shape = textureLod(cloud_shape, SCREEN_UV, 0.0).xy;
	reach = mix(reach, min(reach, shape.y / max(shape.x, 0.001)), smoothstep(0.02, 0.85, shape.x));
	if (reach < 12.0) discard;

	// Project the view segment onto the same sea-level plane as shadow_pass.
	vec2 slope = sun.xz / sun.y;
	vec2 uv = (eye.xz - slope * (eye.y - sea_y) - square.xy) / square.z;
	vec2 delta = (ray.xz - slope * ray.y) * reach / square.z;
	vec2 lateral = vec2(-sun.z, sun.x) * (105.0 / square.z);
	float beam = 0.0;
	float shade = 0.0;
	// Stratify the samples so the shadow boundary doesn't repeat as bands.
	float offset = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	const int STEPS = 24;
	for (int i = 0; i < STEPS; i++) {
		float t = (float(i) + offset) / float(STEPS);
		vec2 at = uv + t * delta;
		float y = eye.y + ray.y * reach * t;
		vec2 edge = min(at, 1.0 - at);
		float air = smoothstep(0.0, 0.085, min(edge.x, edge.y)) * (1.0 - smoothstep(125.0, 500.0, y - sea_y));
		vec3 s = textureLod(shadow_map, at, 0.0).rgb;
		float blocked = (1.0 - s.r) * smoothstep(-20.0, 35.0, s.b - y);
		// Brighten gaps beside cloud shadows. Leave a clear sky alone.
		vec3 beside = textureLod(shadow_map, at + (i % 2 == 0 ? lateral : -lateral), 0.0).rgb;
		beam += air * (1.0 - blocked) * (1.0 - beside.r) * smoothstep(-20.0, 35.0, beside.b - y);
		shade += 0.55 * air * blocked;
	}
	float amount = light * phase * reach / (float(STEPS) * 1400.0);
	vec3 gold = mix(vec3(1.0, 0.56, 0.24), vec3(1.0, 0.88, 0.64), smoothstep(0.08, 0.45, sun.y));
	ALBEDO = gold * 2.6 * beam / max(beam + shade, 0.0001);
	ALPHA = min(0.38, amount * 0.76 * (beam + shade));
}
