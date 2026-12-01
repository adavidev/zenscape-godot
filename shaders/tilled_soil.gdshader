shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Ploughed ground for the farm fields (scripts/city/villagers/field_view.gd).
// The mesh is flat on the ground; this bumps the furrows, the clods and the
// plough's streaks onto it as a perturbed normal. UV is the point in metres
// along and across the plough's axis, UV2 the axis (world x, z). The crests
// are drier and paler, the troughs dark and damp.

uniform vec3 soil_dry : source_color = vec3(0.50, 0.37, 0.26);
uniform vec3 soil_wet : source_color = vec3(0.27, 0.19, 0.13);
// Furrow spacing (m); the crop stands on the crests.
uniform float pitch = 0.6;
// How deep the furrows read to the light.
uniform float furrow_depth = 0.35;
uniform float clod_bump = 1.6;

varying vec2 fa;
varying vec3 axis;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Clods (round lumps) and streaks the share leaves along the rows (x).
float clods(vec2 p) {
	float c = noise(p * 5.0) * 0.5 + noise(p * 13.0) * 0.35 + noise(p * 31.0) * 0.2;
	float streak = noise(vec2(p.x * 1.2, p.y * 22.0)) * 0.35;
	return c + streak;
}

void vertex() {
	fa = UV;
	axis = vec3(UV2.x, 0.0, UV2.y);
}

void fragment() {
	vec3 across = vec3(-axis.z, 0.0, axis.x);
	float u = fa.y / pitch;
	float crest = 0.5 - 0.5 * cos(TAU * u);
	float c0 = clods(fa);
	float e = 0.02;
	float ca = (clods(fa + vec2(e, 0.0)) - c0) / e;
	float cc = (clods(fa + vec2(0.0, e)) - c0) / e;
	// The furrow profile's slope across the rows (height furrow_depth * crest).
	float dc = furrow_depth * 0.5 * TAU * sin(TAU * u) / pitch;
	vec3 slope = axis * (ca * clod_bump * 0.05) + across * (dc + cc * clod_bump * 0.05);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	n = normalize(n - slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float dry = clamp(crest * 0.75 + (c0 - 0.5) * 0.5, 0.0, 1.0);
	vec3 col = mix(soil_wet, soil_dry, dry);
	// Dark crumbs and the odd pale stone turned up by the share.
	float crumb = noise(fa * 40.0);
	col *= mix(0.78, 1.0, smoothstep(0.25, 0.45, crumb));
	col = mix(col, vec3(0.62, 0.58, 0.52), smoothstep(0.93, 0.97, noise(fa * 17.0 + 7.0)) * 0.7);
	col *= 0.92 + 0.16 * hash(floor(UV2 * 97.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.75, 0.98, dry);
	SPECULAR = 0.25;
}
