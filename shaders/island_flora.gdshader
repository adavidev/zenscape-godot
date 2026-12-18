// The island's trees, scrub and crops (scripts/city/island_flora.gd): vertex
// colours (already linear), a sway in the wind that grows with the height
// over the plant's foot, each plant on its own phase by where it stands.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float sway = 0.5;
uniform float pace = 1.1;
uniform vec2 wind = vec2(0.8, 0.6);

varying float v_up;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float h = max(VERTEX.y, 0.0);
	float phase = TIME * pace + at.x * 0.045 + at.z * 0.031;
	// A slow lean with the wind and a quicker flutter over it.
	float lean = (0.6 + 0.4 * sin(phase)) * 0.5 + 0.25 * sin(phase * 2.3 + at.x * 0.2);
	float bend = sway * lean * h * h * 0.012;
	// The wind's way in the plant's own frame, so every plant bows the same way.
	vec3 w = inverse(mat3(MODEL_MATRIX)) * vec3(wind.x, 0.0, wind.y);
	VERTEX.xz += w.xz * bend;
	v_up = h;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
	// Light through the leaves on the side away from the eye.
	BACKLIGHT = COLOR.rgb * 0.35;
	// A little darker at the foot (ground shade).
	ALBEDO *= mix(0.72, 1.0, clamp(v_up * 0.6, 0.0, 1.0));
}
