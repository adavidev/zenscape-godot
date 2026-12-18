shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
// The fields' crop (scripts/city/villagers/field_view.gd): stretches of row,
// one instance each. INSTANCE_CUSTOM.r is the day the cell was sown and .g
// whether it shows; the stalks grow over grow_days by `day`, green to gold.

uniform float day = 0.0;
uniform float grow_days = 3.0;
uniform vec3 sprout : source_color = vec3(0.373, 0.541, 0.204);
uniform vec3 ripe : source_color = vec3(0.788, 0.663, 0.353);

varying float grown;

void vertex() {
	float g = clamp((day - INSTANCE_CUSTOM.r) / grow_days, 0.0, 1.0);
	if (INSTANCE_CUSTOM.g < 0.5 || g < 0.08) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX.y *= g;
	}
	grown = g;
}

void fragment() {
	vec3 col = mix(sprout, ripe, smoothstep(0.6, 1.0, grown));
	ALBEDO = col * COLOR.rgb * mix(0.7, 1.0, UV.y);
	ROUGHNESS = 0.9;
}
