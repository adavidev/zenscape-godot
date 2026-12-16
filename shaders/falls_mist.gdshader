shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/reference_sky_common.gdshaderinc"
#include "res://shaders/mist_column.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * view.xyz);
	float reach = min(2200.0, length(view.xyz) / max(view.w, 1e-6));
	mat3 local = transpose(mat3(MODEL_MATRIX));
	vec3 eye = local * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 dir = local * ray;
	float away = length(eye);
	if (away > 1250.0 || reach < away - 200.0) discard;

	// Rolling banks of mist at the two impacts and a lower veil over the pool.
	float t = zs_flow_time;
	vec3 base = eye + vec3(0.0, 46.0, 0.0);
	float a = column(base + vec3(39.0, -5.0, -6.0), dir, vec3(56.0, 34.0 + 3.0*sin(t), 32.0), reach);
	float b = column(base - vec3(47.0, 3.0, 1.0), dir, vec3(43.0, 29.0 + 2.0*cos(t), 31.0), reach);
	float veil = column(base - vec3(0.0, 0.0, 23.0), dir, vec3(112.0, 17.0, 64.0), reach);
	float air = column(eye, dir, vec3(165.0, 93.0, 151.0), reach);
	float density = (a+b)*0.010 + veil*0.0045 + air*0.00135;
	float light = smoothstep(0.03, 0.38, zs_sun_direction.y) * sqrt(zs_celestial_clear);
	vec3 sky = zs_cloud_sky * 0.26 + vec3(0.16, 0.29, 0.52) * zs_daylight;
	vec3 lit = sky + light * vec3(0.49, 0.47, 0.43);
	vec3 shade = mix(sky, lit, smoothstep(0.0, 28.0, a + b + 0.5 * veil));
	// Only light scattered by nearby spray contributes to the primary bow.
	float angle = degrees(acos(clamp(dot(-ray, zs_sun_direction), -1.0, 1.0)));
	vec3 arc = zsSpectrum((angle - 40.0) / 3.1, 0.04);
	float drops = smoothstep(1.0, 21.0, a + b) * smoothstep(34.0, 122.0, away);
	ALBEDO = shade + arc * light * drops * 1.6;
	ALPHA = (1.0 - exp(-density)) * (1.0 - smoothstep(800.0, 1250.0, away));
}
