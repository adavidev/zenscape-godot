// Integral of (1 - radius²)² through an ellipsoid, clipped to the
// visible segment. Works inside the mist as well as across the gorge.
float column(vec3 origin, vec3 dir, vec3 radii, float reach) {
	vec3 o = origin / radii;
	vec3 v = dir / radii;
	float metres = inversesqrt(dot(v, v));
	vec3 axis = v * metres;
	float mid = -dot(o, axis);
	vec3 offset = o + mid * axis;
	float h = max(0.0, 1.0 - dot(offset, offset));
	float span = sqrt(h);
	vec2 t = clamp(vec2(0.0, reach) / metres - mid, -span, span);
	vec2 t2 = t * t;
	vec2 f = t * (h * h + t2 * (0.2 * t2 - 0.6666667 * h));
	return (f.y - f.x) * metres;
}
