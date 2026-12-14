// Painted metal and cloth for the walkers and troops (scripts/walkers/), to
// sit in the island's painted look rather than stand out of it like a model:
// the colour laid on in broad strokes along each face, warm and cool by
// turns, grime running down the sides and dust on what faces the ground;
// the darks lifted so black paint reads as a dark, not ink; the sun in a few
// soft steps as the tree crowns take it (shaders/island_canopy.gdshader), a
// cool bounce in the shade, and the haze in at the edges.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 paint : source_color = vec3(0.2, 0.19, 0.18);
// 1: the colour is the vertex colour (the troops' merged meshes).
uniform float use_vcol = 0.0;
uniform float stroke = 0.14;
uniform float grime = 0.35;
uniform vec3 dust : source_color = vec3(0.64, 0.55, 0.42);
uniform vec3 haze : source_color = vec3(0.74, 0.77, 0.8);
uniform float lift = 0.1;
// Battle damage, 0 (fresh) to 1 (burnt out), set per walker
// (walker_model.set_damage): soot and scorch blotches spread, plates are
// scraped to bare steel with rust round the scrapes, and it all blackens.
instance uniform float damage = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 opos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	opos = VERTEX;
}

void fragment() {
	vec3 c = mix(paint, COLOR.rgb, use_vcol);
	vec3 an = abs(wnrm);
	// The face's own plane, for strokes laid along it.
	vec2 uv = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	float s = noise(uv * vec2(0.9, 3.2)) * 0.6 + noise(uv * vec2(2.3, 6.5) + 3.1) * 0.4;
	c *= 1.0 + (s - 0.5) * 2.0 * stroke;
	float warm = noise(uv * 0.3 + 7.0);
	c *= mix(vec3(0.94, 0.97, 1.04), vec3(1.07, 1.0, 0.9), warm);
	// Grime down the sides, dust underneath.
	float g = noise(vec2(uv.x * 2.2, wpos.y * 0.35));
	c = mix(c, c * 0.72 + vec3(0.05, 0.04, 0.03), grime * g * (1.0 - an.y));
	c = mix(c, dust, smoothstep(0.1, -0.7, wnrm.y) * 0.4);
	if (damage > 0.01) {
		// In the walker's own frame, so the scars ride with it.
		vec2 ouv = opos.xz * 0.7 + opos.y * vec2(0.8, -0.5);
		float blot = noise(ouv) * 0.65 + noise(ouv * 2.7 + 5.0) * 0.35;
		float soot = smoothstep(1.0 - damage * 0.9, 1.05 - damage * 0.9 + 0.12, blot);
		// Soot runs up from the blotches (the fire's smoke).
		soot = max(soot, smoothstep(0.55, 0.95, damage) * noise(vec2(ouv.x * 3.0, opos.y * 0.6)) * 0.8);
		float scrape = noise(opos.xy * 3.1 + opos.z * 1.7 + 11.0);
		float bare = smoothstep(0.86 - damage * 0.18, 0.9 - damage * 0.18, scrape);
		float rust = smoothstep(0.78 - damage * 0.2, 0.86 - damage * 0.2, scrape) - bare;
		c = mix(c, vec3(0.42, 0.21, 0.1), clamp(rust, 0.0, 1.0) * 0.8);
		c = mix(c, vec3(0.6, 0.6, 0.58), bare * 0.85);
		c = mix(c, vec3(0.07, 0.06, 0.055), soot * 0.9);
		c *= 1.0 - smoothstep(0.7, 1.0, damage) * 0.35;
	}
	c = lift * vec3(1.0, 0.96, 0.9) + c * (1.0 - lift);
	// The haze at the edges, more far off.
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float far = smoothstep(40.0, 400.0, -VERTEX.z);
	c = mix(c, haze, clamp(edge * 0.3 + far * 0.25, 0.0, 0.6));
	ALBEDO = c;
	ROUGHNESS = 0.92;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = smoothstep(-0.15, 0.2, nl) * 0.58 + smoothstep(0.4, 0.75, nl) * 0.42;
	float sh = mix(0.45, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += d * sh * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += (1.0 - d) * vec3(0.05, 0.065, 0.1) * LIGHT_COLOR / PI;
}
