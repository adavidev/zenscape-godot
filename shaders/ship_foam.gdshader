shader_type spatial;
// A ship's wake foam (scripts/ships/ship_wake.gd): the vertex colour's red
// marks the churned strip behind her, blue the Kelvin arms, green the age
// (0 new, 1 at the end of its life) and alpha the strength. UV runs along
// (x, metres scaled) and across (y, 0..1).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float age = COLOR.g;
	float n = noise(vec2(UV.x * 6.0, UV.y * 5.0)) * 0.6 + noise(vec2(UV.x * 19.0, UV.y * 13.0)) * 0.4;
	float edge = 1.0 - smoothstep(0.55, 1.0, across);
	// The churn: a full white middle that breaks into lace as it ages.
	float churn = edge * smoothstep(0.25 + 0.5 * age, 0.6 + 0.35 * age, n + 0.35 * (1.0 - across));
	// The arms: a thin bright crest with broken foam behind.
	float arm = (1.0 - smoothstep(0.2, 1.0, across)) * smoothstep(0.3 + 0.4 * age, 0.75, n + 0.2);
	float a = mix(churn, arm, COLOR.b) * COLOR.a;
	ALBEDO = vec3(0.92, 0.95, 0.96);
	ALPHA = clamp(a, 0.0, 1.0) * 0.85;
}
