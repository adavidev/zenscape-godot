shader_type spatial;
// The soft ring round a ghost waiting on the ground (scripts/endless/ghost_ring.gd).
// One mesh: a band lying on the land (COLOR.r 0, UV.x across it 0..1) and a low
// wall standing at its middle (COLOR.r 1, UV.x up it 0..1). Both fade soft at
// every edge and where they meet the land or the grass (the depth), and breathe.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.827, 0.42, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.95, 0.80, 1.0);
// How strong (0..1); the player stopped inside lifts it.
uniform float strength = 0.75;
uniform float lit = 0.0;
// The breath: its period (s) and how deep.
uniform float period = 3.4;
uniform float depth_amount = 0.3;
// Where it meets the land or a blade, it fades over this (m).
uniform float soft = 0.9;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void fragment() {
	float wall = COLOR.r;
	float x = UV.x;
	float breath = 1.0 - depth_amount * (0.5 + 0.5 * cos(TIME * 6.2831853 / period));
	// The band: a soft line along its middle with a wide faint skirt.
	float d = (x - 0.5) / 0.5;
	float band = exp(-d * d * 9.0) * 0.85 + exp(-d * d * 2.2) * 0.25;
	float core_k = exp(-d * d * 40.0);
	// The wall: brightest a little over the grass, gone by its top.
	float w = smoothstep(0.0, 0.3, x) * pow(1.0 - x, 1.6) * 1.1;
	float a = mix(band, w, wall) * strength * breath * (1.0 + 0.45 * lit);
	// Soft where it meets the land and the grass.
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	behind.xyz /= behind.w;
	a *= clamp(1.0 - smoothstep(behind.z + soft, behind.z, VERTEX.z), 0.0, 1.0);
	ALBEDO = mix(tint.rgb, core.rgb, core_k * (1.0 - wall) * 0.7) * (1.15 + 0.35 * lit);
	ALPHA = clamp(a, 0.0, 1.0);
}
