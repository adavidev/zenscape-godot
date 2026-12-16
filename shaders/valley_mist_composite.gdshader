shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// The valley mist's composite (scripts/endless/valley_mist.gd): a quad over
// the whole screen in the see-through pass that lays the half-size march
// (shaders/valley_mist_march.glsl) over the scene. Each pixel gathers the
// 3x3 march pixels round it, weighted by distance on screen and by how near
// each one's marched depth stands to this pixel's own (so the mist keeps the
// edges of the land in front of it and does not bleed over them), a soft
// spatial blur that also hides the march's dither.

uniform sampler2D mist_light : filter_nearest, repeat_disable;
uniform sampler2D mist_dist : filter_nearest, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float march_scale = 2.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	float t_solid = 1e6;
	if (depth > 0.0) {
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		t_solid = length(behind.xyz / behind.w);
	}
	ivec2 msize = textureSize(mist_light, 0);
	vec2 hp = FRAGCOORD.xy / march_scale - 0.5 + 0.5 / march_scale;
	ivec2 base = ivec2(floor(hp + 0.5));
	vec4 sum = vec4(0.0);
	float wsum = 0.0;
	vec4 near_v = vec4(0.0, 0.0, 0.0, 1.0);
	float near_d = 1e9;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 q = clamp(base + ivec2(i, j), ivec2(0), msize - 1);
			vec4 v = texelFetch(mist_light, q, 0);
			float d = texelFetch(mist_dist, q, 0).r;
			vec2 off = vec2(q) - hp;
			float ws = exp(-dot(off, off) * 0.45);
			float rel = abs(d - t_solid) / (0.04 * min(t_solid, 1e5) + 1.0);
			float w = ws * exp(-rel * rel * 2.0);
			sum += v * w;
			wsum += w;
			if (abs(d - t_solid) < near_d) { near_d = abs(d - t_solid); near_v = v; }
		}
	}
	vec4 m = wsum > 1e-3 ? sum / wsum : near_v;
	float a = clamp(1.0 - m.a, 0.0, 1.0);
	if (a < 0.002) discard;
	ALBEDO = m.rgb / max(a, 1e-3);
	ALPHA = a;
}
