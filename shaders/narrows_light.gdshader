shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/reference_globals.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

#include "res://shaders/mist_column.gdshaderinc"

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * view.xyz);
	float reach = min(2200.0, length(view.xyz) / max(view.w, 1e-6));
	// The box centre is 100 m above the river. Follow the bend and
	// let the distant cliff recede behind several hundred metres of air.
	vec3 eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	float away = length(eye);
	if (away >= 1260.0 || reach < away - 390.0) discard;
	float fade = 1.0 - smoothstep(810.0, 1260.0, away);
	vec3 o = eye + vec3(0.0, 92.0, 0.0);
	o.z += 0.4 * o.x;
	vec3 v = ray + vec3(0.0, 0.0, 0.4 * ray.x);
	float air = column(o, v, vec3(267.0, 187.0, 190.0), reach);
	float pool = column(o, v, vec3(142.0, 18.0, 67.0), reach);
	float haze = 1.0 - exp(-air * 0.00185 - pool * 0.0014);

	// A broad fan and its broken edge where the air clears the lip.
	// The opening tilts across the river. Move it with the sun.
	vec3 sun = zs_sun_direction;
	float direct = smoothstep(0.08, 0.38, sun.y) * zs_celestial_clear;
	vec2 tilt = vec2(0.18, 0.69) + sun.xz * 0.34;
	vec3 p = eye + vec3(52.0, 54.0, -30.0);
	p.xz -= p.y * tilt;
	vec3 d = ray;
	d.xz -= ray.y * tilt;
	float shaft = column(p, d, vec3(28.0, 92.0, 9.5), reach);
	float edge = column(p + vec3(4.0, 0.0, 16.0), d, vec3(17.0, 77.0, 3.2), reach);
	float halo = column(p, d, vec3(56.0, 100.0, 29.0), reach);
	float beam = direct * (0.0065 * shaft + 0.0037 * edge + 0.00098 * halo);
	// Looking down into the opening, keep the stream visible.
	beam *= 1.0 - 0.65 * smoothstep(0.28, 0.82, -ray.y);
	float alpha = haze + beam;
	vec3 sky = vec3(0.235, 0.406, 0.73) * zs_daylight + zs_cloud_sky * 0.22;
	vec3 gold = vec3(1.0, 0.85, 0.60) * 1.9;
	ALBEDO = (sky * haze + gold * beam) / max(alpha, 0.0001);
	ALPHA = min(0.90, alpha) * fade;
}
