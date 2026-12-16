// Aerial perspective over the northern inlet. Called for the land and the
// canopy so the tree line recedes with the slope under it.
float pass_basin(vec2 p) {
	return smoothstep(255.0,516.0,-p.y) * (1.0-smoothstep(1760.0,2860.0,abs(p.x-8550.0)))
		* (1.0-smoothstep(5060.0,6110.0,-p.y));
}

vec4 pass_air(vec3 p, float reach) {
	float depth = smoothstep(380.0,5600.0,reach);
	float hollow = 1.0 - smoothstep(-30.0,705.0,p.y);
	float veil = smoothstep(80.0,1760.0,reach) * (0.44 + hollow * 0.09) + 0.26 * depth;
	// Pale air pools between the lower, offset ridges.
	float folds = smoothstep(0.12,0.96,sin(p.z*0.007 + abs(p.x-8550.0)*0.004));
	float pool = hollow * folds * smoothstep(420.0,1950.0,reach);
	vec3 air = mix(vec3(0.33,0.43,0.66),vec3(0.53,0.61,0.78),depth);
	air += vec3(0.055,0.064,0.065)*hollow + vec3(0.087,0.064,0.052)*pool;
	return vec4(scene_linear_for_display(air),veil + 0.10*pool);
}
