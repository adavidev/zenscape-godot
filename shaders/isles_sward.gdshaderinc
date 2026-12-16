// Wind-combed fans, baked by tools/bake_isles_sward.py. Each mip averages
// towards neutral grey. Reuse the ground's gradients at grazing angles.
uniform bool isles_sward = false;
uniform sampler2D isles_strokes : filter_linear_mipmap_anisotropic, repeat_enable;

float isles_grain(vec2 p, vec2 dx, vec2 dy, mat2 frame, float size) {
	return textureGrad(isles_strokes, frame * p / size, frame * dx / size, frame * dy / size).r - 0.502;
}

vec3 isles_grass(vec3 g, vec2 p, vec2 dx, vec2 dy, float dist, float gust, float wide, float mid) {
	// Fixed roots. The changing lean only catches more light on the tips.
	// Bend the grain around the existing patches to break up repeated fans.
	vec2 q = p + vec2(wide * 8.0 + mid * 2.0, mid * 3.0 - wide * 5.0);
	float blade = isles_grain(q, dx, dy, zs_lawn_turn(2.68), 46.0);
	float clump = isles_grain(q, dx, dy, zs_lawn_turn(3.03), 142.0);
	float sweep = isles_grain(q, dx, dy, zs_lawn_turn(2.52), 341.0);
	float grain = mix(blade, clump, smoothstep(45.0, 195.0, dist));
	grain = mix(grain, sweep, smoothstep(155.0, 530.0, dist));
	// Once sweep becomes the main grain, ease out its extra accent.
	// Keep the wind cue visible across the valley.
	float far_field = smoothstep(220.0, 720.0, dist);
	float value = grain * (1.37 - 0.23 * far_field + 0.30 * gust)
			+ 0.27 * (1.0 - far_field) * sweep;
	return g * max(vec3(0.24), vec3(0.82, 0.91, 0.69) + value * vec3(1.16, 0.88, 0.48));
}
