shader_type spatial;
// A ship's wake foam (scripts/ships/ship_wake.gd): the vertex colour's red
// marks the churned strip behind her, blue the Kelvin arms, green the age
// (0 new, 1 at the end of its life) and alpha the strength. UV runs along
// (x, metres scaled) and across (y, 0..1).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The vertices ride the sea as its sheet does (shaders/endless_sea.gdshader):
// their y holds the CPU's swell (EndlessSea.height_at, the swell trains) over
// `sea_rest` + `lift`; here the FFT wind sea's heave is added at each vertex,
// the harbour's lee hushes it, and the whole heave fades out past
// `body_reach` from the eye as the sea's does. A nudge toward the eye keeps
// the foam over the finest chop.
uniform int sea_body = 0;
uniform int sea_fft = 0;
uniform sampler2DArray fft_maps : filter_linear_mipmap, repeat_enable;
uniform vec3 fft_sizes = vec3(250.0, 37.0, 5.7);
uniform vec3 fft_strength = vec3(1.0, 0.85, 0.45);
uniform float fft_heave = 1.0;
uniform vec2 fft_patch = vec2(0.55, 1.25);
uniform vec2 body_reach = vec2(420.0, 800.0);
uniform sampler2D lee_map : filter_linear, repeat_disable;
uniform vec4 lee_at = vec4(0.0);
uniform float sea_rest = 0.0;
uniform float lift = 0.45;

const float FFT_N = 256.0;

float lee(vec2 p) {
	if (lee_at.z <= 0.0) return 0.0;
	vec2 uv = (p - lee_at.xy) / lee_at.zw;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return 0.0;
	return clamp(textureLod(lee_map, uv, 0.0).r, 0.0, 1.0);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float reach = length(world.xz - CAMERA_POSITION_WORLD.xz) + 32.0;
	float near = sea_body > 0 ? 1.0 - smoothstep(body_reach.x, body_reach.y, reach) : 1.0;
	float swell = world.y - sea_rest - lift;
	float fft = 0.0;
	if (sea_fft > 0) {
		float cell = max(1.0, reach / 32.0);
		for (int c = 0; c < 2; c++) {
			float lod = log2(max(cell * 2.0 * FFT_N / fft_sizes[c], 1.0));
			fft += textureLod(fft_maps, vec3(world.xz / fft_sizes[c] + 0.5 / FFT_N, float(c)), lod).y * fft_strength[c];
		}
		// The slicks' and rough stretches' scale at its high end: under a
		// crest is worse than over a trough.
		fft *= fft_patch.y * fft_heave * (1.0 - lee(world.xz) * 0.92);
	}
	world.y = sea_rest + lift + (swell + fft) * near;
	vec3 to_eye = CAMERA_POSITION_WORLD - world;
	world += normalize(to_eye) * (0.25 + length(to_eye) * 0.0015);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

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
