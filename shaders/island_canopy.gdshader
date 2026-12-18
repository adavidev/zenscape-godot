// The island's tree crowns as painted cards (scripts/city/island_flora.gd):
// each crown is a handful of leaf clumps, each clump a quad that turns to face
// the eye (or the sun, in the shadow pass) and shows one of four painted
// clumps from a small atlas of leaf dabs. The atlas carries each dab's own
// little normal, so the sun picks out the dabs like brush strokes, and the
// clump's place in the crown bends the light round the whole crown, so
// neighbouring trees melt into one lumpy canopy.
//
// Mesh contract: VERTEX is the clump's centre (all four corners share it),
// UV the corner (0..1), UV2.x the clump's half size (m), UV2.y a seed (0..1:
// the card's roll and atlas cell), NORMAL the way out of the crown from the
// clump, COLOR the clump's shade (times the instance colour: the tree's tint).
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, specular_disabled;

uniform sampler2D leaves : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.3;
uniform float pace = 1.1;
uniform vec2 wind = vec2(0.8, 0.6);
// How much the crown's roundness, over each dab's own, sets the light.
uniform float crown_round = 0.9;

varying vec3 v_out;
varying vec2 v_axis;

void vertex() {
	vec3 c = VERTEX;
	vec3 at = MODEL_MATRIX[3].xyz;
	// The same lean and flutter as the rest of the island's plants
	// (shaders/island_flora.gdshader), on the clump's centre.
	float h = max(c.y, 0.0);
	float phase = TIME * pace + at.x * 0.045 + at.z * 0.031;
	float lean = (0.6 + 0.4 * sin(phase)) * 0.5 + 0.25 * sin(phase * 2.3 + at.x * 0.2 + UV2.y * 3.0);
	vec3 w = inverse(mat3(MODEL_MATRIX)) * vec3(wind.x, 0.0, wind.y);
	c.xz += w.xz * sway * lean * h * h * 0.012;

	float scale = length(MODEL_MATRIX[0].xyz);
	vec4 vc = MODELVIEW_MATRIX * vec4(c, 1.0);
	float roll = UV2.y * 6.2831853;
	vec2 ax = vec2(cos(roll), sin(roll));
	vec2 k = UV * 2.0 - 1.0;
	k.y = -k.y;
	vc.xy += vec2(k.x * ax.x - k.y * ax.y, k.x * ax.y + k.y * ax.x) * UV2.x * scale;
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		// The sun's shadow pass (orthographic): the card faces the sun here
		// but the eye in the main pass, so set it back from the sun by its
		// size, or each crown would shade its own sunlit clumps black.
		vc.z -= UV2.x * scale * 1.4;
	} else {
		// A nudge towards the eye, so a crown's clumps don't cut each other
		// in hard straight lines.
		vc.xyz += normalize(-vc.xyz) * UV2.x * scale * 0.35 * (1.0 - dot(k, k) * 0.5);
	}
	VERTEX = vc.xyz;
	v_out = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	NORMAL = normalize(v_out + vec3(0.0, 0.0, 0.6));
	v_axis = ax;
	// One of the atlas's four clumps.
	float cell = floor(fract(UV2.y * 7.31) * 4.0);
	UV = (UV + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
}

void fragment() {
	vec4 t = texture(leaves, UV);
	// Far off the mips soften the clump's edge: keep it from thinning away.
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.5, 0.18, clamp(-VERTEX.z / 450.0, 0.0, 1.0));
	vec2 nn = t.gb * 2.0 - 1.0;
	vec3 tn = vec3(nn, sqrt(max(0.0, 1.0 - dot(nn, nn))));
	vec3 r = vec3(v_axis.x, v_axis.y, 0.0);
	vec3 u = vec3(-v_axis.y, v_axis.x, 0.0);
	NORMAL = normalize(r * tn.x + u * tn.y + vec3(0.0, 0.0, tn.z) + v_out * crown_round);
	ALBEDO = COLOR.rgb * mix(0.62, 1.18, t.r);
	ROUGHNESS = 0.95;
}

// The sun in a few soft steps rather than a smooth roll, as a painter lays
// it: lit, half lit, in shade; and a little through the leaves from behind.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = smoothstep(-0.2, 0.15, nl) * 0.55 + smoothstep(0.35, 0.7, nl) * 0.45;
	// A crown's own clumps and its neighbours' shade it only so far: the
	// cards stand in for a ragged mass that lets light in between.
	float sh = mix(0.42, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += d * sh * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += max(0.0, -nl) * 0.25 * sh * LIGHT_COLOR / PI;
}
