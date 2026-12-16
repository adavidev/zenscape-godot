// Fractures live in the stone's volume so a seam can cross a corner or
// continue from a cliff into an outcrop without changing projection.
uniform bool cliff_material = false;
uniform bool cliff_slate = false;

vec3 split_cliff(vec3 p, vec3 n, float fp, vec3 sun, out vec3 bumped) {
	// Two families of fractures. Tall pillars break along short slanted
	// shelves. Keep the bedding close to planar even at the small scales.
	float fine = er_keep(1.2, fp);
	float chip = fine * (er_tnoise(p / 1.2) - 0.5);
	float breakage = er_tnoise(p / 6.0) - 0.5;
	vec3 q = p;
	q.xz += vec2(0.16, -0.11) * p.y + breakage * 1.7 + chip * 0.32;
	q.y += dot(p.xz, vec2(0.19, -0.09)) + 3.5 * er_tnoise(p / 26.0)
		+ 0.75 * breakage + 0.18 * chip;
	vec3 pillar, shelf, flake;
	float joint = er_cells(q / vec3(14.0, 39.0, 14.0), pillar).y;
	float seam = er_cells(q / vec3(16.0, 4.6, 16.0) + 8.0, shelf).y;
	flake = vec3(0.5);
	if (fine > 0.0) {
		er_cells(q / vec3(3.6, 1.3, 3.6), flake);
	}

	// Only some seams open up. A sharp light-catching bevel runs along
	// one side of each recess, broken by smaller chips.
	float open_joint = smoothstep(0.42, 0.84, pillar.x + breakage + chip);
	float open_seam = smoothstep(0.38, 0.85, shelf.y + breakage + chip);
	float groove = (1.0 - smoothstep(0.006, 0.045, joint)) * open_joint;
	float crack = (1.0 - smoothstep(0.008, 0.057, seam)) * open_seam;
	float rim = (1.0 - smoothstep(0.0, 0.029, abs(seam - 0.064))) * open_seam;
	float medium = er_keep(4.0, fp);
	vec3 face = er_tilt(n, pillar, 0.38);
	face = er_tilt(face, shelf, 0.21 * medium);
	face = er_tilt(face, flake, 0.105 * fine);
	bumped = normalize(face + vec3(0.0, (rim - crack) * 0.21 * medium, 0.0));

	// Let broad planes read even in cast shadow. Keep small strokes in
	// the same hue family as their bed.
	float light = smoothstep(-0.25, 0.74, dot(face, sun));
	vec3 stone = mix(zs_cool(vec3(0.225, 0.243, 0.278), rock_follow),
		zs_warm(vec3(0.46, 0.305, 0.188), rock_follow), light);
	stone *= mix(vec3(0.76, 0.83, 0.92), vec3(1.22, 1.12, 1.01), shelf.x);
	stone *= 1.0 + 0.56 * face.y + (pillar.z - 0.5) * 0.43;
	if (cliff_slate) {
		// Keep the cool bounce on the lee face. In direct sun, reserve
		// the warmer sandstone colour for projecting lips and upturned planes.
		float catch_light = light * max(smoothstep(0.08, 0.56, face.y), rim * medium);
		vec3 slate = mix(vec3(0.84, 0.92, 0.98), vec3(0.51, 0.61, 0.77), light);
		stone *= mix(slate, vec3(1.04, 0.95, 0.83), catch_light);
		// A broad penumbra falls into the open joints. Fade the sharp
		// centres first so the distant breaks still read at flight height.
		float recess = (1.0 - smoothstep(0.02, 0.17, joint)) * open_joint;
		float under = (1.0 - smoothstep(0.01, 0.13, seam)) * open_seam * medium;
		float occlusion = max(recess, under) * er_keep(10.0, fp);
		stone *= mix(vec3(1.0), vec3(0.56, 0.65, 0.77), occlusion);
		stone *= 1.0 - 0.52 * max(groove, crack) * medium + 0.18 * catch_light * rim * medium;
	} else {
		stone *= 1.0 - 0.45 * groove + medium * (0.18 * rim - 0.32 * crack);
	}
	// Alternating mineral layers, broken by chips and finer dry marks.
	float layer = er_tnoise(q / vec3(11.0, 1.9, 11.0));
	// Subdue the thin bands on slate so they don't cut across the big planes.
	float strata = smoothstep(0.27, 0.68, layer + chip * 0.35);
	if (cliff_slate) strata = mix(0.5, strata, 0.60 * medium);
	stone *= mix(vec3(0.82, 0.86, 0.91), vec3(1.16, 1.09, 1.02), strata);
	float brush = er_tnoise(q / vec3(1.35, 0.30, 1.35));
	float fleck = er_tnoise(p / 0.19);
	stone *= 1.0 + fine * ((flake.z - 0.5) * 0.30 + chip * 0.26)
		+ er_keep(0.45, fp) * (smoothstep(0.41, 0.61, brush + 0.45 * (fleck - 0.5)) - 0.5) * 0.22;
	return stone;
}
