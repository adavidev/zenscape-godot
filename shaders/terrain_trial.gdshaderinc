// Endless flight defaults on unless --no-terrain-materials is set. The turf and both blade distances share the same
// damp hollows and straw patches, sampled at the plant root in metres.
uniform bool terrain_trial = false;

// Optional soft patches, in world metres, shared by blades and painted turf.
uniform bool isles_green = false;
uniform vec4 dune_wash = vec4(0.0);
uniform vec4 glen_wash = vec4(0.0);
uniform vec4 meadow_wash = vec4(0.0);
uniform vec4 lake_wash = vec4(0.0);
uniform vec4 garden_wash = vec4(0.0);

float turf_wash(vec2 p, vec4 area) {
	vec2 d = (p - area.xy) * area.zw;
	return 1.0 - smoothstep(0.13, 1.0, dot(d,d));
}

float trial_field(vec2 q) {
	vec2 cell = floor(q);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(q));
	vec4 h = mod(cell.x + cell.y * 59.0 + vec4(0.0, 1.0, 59.0, 60.0), 4093.0);
	h = fract(h * 0.1031);
	h *= h + 33.33;
	h = fract(h * (h + h));
	return mix(mix(h.x, h.y, t.x), mix(h.z, h.w, t.x), t.y);
}

vec3 trial_turf(vec2 p) {
	vec2 q = vec2(p.x + 0.48*p.y, p.y - 0.48*p.x);
	float patchiness = trial_field(q / vec2(34.0, 18.0)) * 0.58
		+ trial_field(q / vec2(10.0, 6.0)) * 0.28 + trial_field(q / 2.6) * 0.14;
	vec3 green = mix(vec3(0.48, 0.77, 0.91), vec3(1.0), smoothstep(0.24, 0.53, patchiness));
	vec3 turf = mix(green, vec3(1.62, 1.16, 0.64), smoothstep(0.51, 0.78, patchiness));
	if (dune_wash.z > 0.0) {
		// Pale marram by the sand. Keep the green seams between ridges.
		float sun = smoothstep(0.32, 0.68, patchiness);
		float dune = turf_wash(p, dune_wash);
		if (isles_green && p.x < 4800.0) {
			// Match the western sward's mainland fade. Broad olive runs tie
			// the small patches together from the blade roots to distant turf.
			float field = trial_field(q / vec2(185.0, 86.0));
			float dry = patchiness + 0.29 * (field - 0.5);
			vec3 leaf = mix(vec3(0.27, 0.45, 0.35), vec3(0.52, 0.65, 0.30),
				smoothstep(0.23, 0.55, dry));
			leaf = mix(leaf, vec3(1.27, 1.00, 0.38), smoothstep(0.55, 0.82, dry));
			float west = 1.0 - smoothstep(4300.0, 4800.0, p.x);
			turf = mix(turf, leaf, west * (1.0 - 0.32 * dune));
		}
		turf *= mix(vec3(1.0), vec3(1.15, 1.06, 0.93), dune);
		vec3 fold = mix(vec3(0.78, 0.90, 0.88), vec3(1.13, 1.04, 0.80), sun);
		turf *= mix(vec3(1.0), fold, turf_wash(p, glen_wash));
		turf *= mix(vec3(1.0), vec3(1.01, 1.08, 0.89), turf_wash(p, meadow_wash));
	}
	if (garden_wash.z > 0.0 && p.x > 7200.0) {
		float garden = turf_wash(p, garden_wash);
		// Amber tips in direct sun and cooler seams at the roots.
		vec3 upland = mix(vec3(0.40, 0.62, 0.32), vec3(1.56, 1.14, 0.27), smoothstep(0.33,0.66,patchiness));
		turf = mix(turf, upland, garden);
		float lake = turf_wash(p, lake_wash);
		vec3 slope = mix(vec3(0.39,0.65,0.26),vec3(1.23,1.04,0.26),smoothstep(0.27,0.71,patchiness));
		turf = mix(turf, slope, lake * 0.86);
	}
	return turf;
}
