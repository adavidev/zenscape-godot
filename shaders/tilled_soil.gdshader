shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Ploughed ground for the farm fields (scripts/city/villagers/field_view.gd).
// The mesh carries the furrows' broad relief; this adds the fine shape the
// light picks out: the furrow slopes sharpened, clods and the plough's
// streaks along the rows, as a normal perturbed in the cell's own space
// (rows run along local x, ROWS across a CELL). The crests are drier and
// paler, the troughs dark and damp. Nothing but the up-facing top is bumped.

uniform vec3 soil_dry : source_color = vec3(0.50, 0.37, 0.26);
uniform vec3 soil_wet : source_color = vec3(0.27, 0.19, 0.13);
uniform float cell = 3.0;
uniform float rows = 5.0;
// How deep the furrows read to the light (the mesh is shallower).
uniform float furrow_depth = 0.35;
uniform float clod_bump = 1.6;

varying vec3 lp;
varying vec3 ln;
varying vec2 seed;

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
	float c = noise(p * vec2(5.0, 5.0)) * 0.5 + noise(p * vec2(13.0, 13.0)) * 0.35 + noise(p * vec2(31.0, 31.0)) * 0.2;
	float streak = noise(vec2(p.x * 1.2, p.y * 22.0)) * 0.35;
	return c + streak;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	seed = MODEL_MATRIX[3].xz;
}

void fragment() {
	float pitch = cell / rows;
	float u = (lp.z + cell * 0.5) / pitch;
	float crest = 0.5 - 0.5 * cos(TAU * u);
	vec2 q = lp.xz + seed;
	float c0 = clods(q);
	float e = 0.02;
	float cx = (clods(q + vec2(e, 0.0)) - c0) / e;
	float cz = (clods(q + vec2(0.0, e)) - c0) / e;
	// The furrow profile's slope across the rows (height furrow_depth * crest).
	float dz = furrow_depth * 0.5 * TAU * sin(TAU * u) / pitch;
	vec3 nl = normalize(vec3(-cx * clod_bump * 0.05, 1.0, -(dz + cz * clod_bump * 0.05)));
	if (ln.y > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nl, 0.0)).xyz);
	}
	float dry = clamp(crest * 0.75 + (c0 - 0.5) * 0.5, 0.0, 1.0);
	vec3 col = mix(soil_wet, soil_dry, dry);
	// Dark crumbs and the odd pale stone turned up by the share.
	float crumb = noise(q * 40.0);
	col *= mix(0.78, 1.0, smoothstep(0.25, 0.45, crumb));
	col = mix(col, vec3(0.62, 0.58, 0.52), smoothstep(0.93, 0.97, noise(q * 17.0 + 7.0)) * 0.7);
	col *= 0.92 + 0.16 * hash(floor(seed));
	ALBEDO = col;
	ROUGHNESS = mix(0.75, 0.98, dry);
	SPECULAR = 0.25;
}
