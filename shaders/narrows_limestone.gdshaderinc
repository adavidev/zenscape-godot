// The reach above the mouth of the Long Narrows. Follow the bend and
// fade through the adjacent valley walls. Called only for Stunt Park rock.
float narrows_limestone_area(vec2 p) {
	float x = p.x - 7360.0;
	float axis = 4685.0 - x * 0.24 - max(x, 0.0) * max(x, 0.0) * 0.00052;
	return (1.0 - smoothstep(500.0, 760.0, abs(x)))
		* (1.0 - smoothstep(215.0, 405.0, abs(p.y - axis)));
}

// Keep the fractured planes from split_cliff. Recover their relative
// shade without inheriting the sandstone hue or its dark downward bias.
void narrows_limestone(vec3 p, vec3 n, float fp, vec3 sun, float area,
		inout vec3 stone, inout vec3 face) {
	vec3 q = p - vec3(7360.0, 76.0, 4685.0);
	float strike = dot(q.xz, vec2(-0.038, 0.072));
	float bend = er_tnoise(q / 38.0) - 0.5;
	float spall = er_tnoise(q / 2.1) - 0.5;
	float y = q.y + strike + 3.7 * bend + 0.28 * spall;

	// Uneven beds dip together across buttresses. A darker recess and
	// pale broken lip follow only the exposed edges of the harder beds.
	float layer = y / 8.5 + 0.58 * er_tnoise(vec3(q.x, y * 4.0, q.z) / 63.0);
	float bed = floor(layer);
	float edge = fract(layer);
	float mineral = er_tnoise(vec3(q.x / 31.0, bed + 0.31, q.z / 31.0));
	float chips = er_tnoise(q / vec3(2.7, 0.57, 2.7)) - 0.5;
	float broken = smoothstep(0.30, 0.71, er_tnoise(q / 10.0) + 0.46 * spall + 0.22 * chips);
	float contact = broken * er_keep(2.8, fp);
	float seam = contact * (1.0 - smoothstep(0.011, 0.069, min(edge, 1.0 - edge)));
	// Joints shift at bedding contacts. Tilt the strike a
	// little and vary spacing to avoid a grid on long exposed faces.
	float cut = dot(q, vec3(0.91, 0.17, 0.69)) + 6.0 * bend + 0.47 * spall;
	float joint = cut / 10.5 + 0.51 * mineral + 0.24 * sin(cut * 0.22);
	float joint_edge = fract(joint);
	float split = (1.0 - smoothstep(0.005, 0.027, min(joint_edge, 1.0 - joint_edge)))
		* smoothstep(0.29, 0.73, mineral - spall * 0.64 + 0.32 * chips) * er_keep(1.0, fp);
	float bevel = contact * (1.0 - smoothstep(0.01, 0.052, abs(edge - 0.088)));
	vec3 bevel_n = normalize(face + vec3(0.0, 0.16 * (bevel - seam), 0.0));
	face = normalize(mix(face, bevel_n, area));

	// A silvery grey body with warm calcite on the sunward edges.
	float light = smoothstep(-0.13, 0.79, dot(face, sun));
	float relief = luma(stone) / (0.22 * (1.0 + 0.56 * face.y));
	float shade = clamp(0.46 + 0.54 * relief, 0.47, 1.36);
	vec3 calcite = mix(vec3(0.355, 0.397, 0.47), vec3(0.332, 0.43, 0.615), light);
	calcite *= mix(vec3(0.78, 0.81, 0.88), vec3(1.12, 1.11, 1.1), mineral);
	calcite *= 1.0 + 0.19 * spall * er_keep(3.0, fp) + 0.21 * chips * er_keep(0.85, fp);
	calcite *= mix(vec3(1.0), vec3(1.17, 1.055, 0.87), light * max(bevel, smoothstep(0.14, 0.51, n.y)));
	calcite *= (1.0 - 0.36 * seam + 0.23 * bevel) * (1.0 - 0.245 * split);
	stone = mix(stone, calcite * shade, area);
}
