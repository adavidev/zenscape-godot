// The broad cone of scattered sunlight through the roof. Use the
// same projected centre for the shaft and the pool in the sea shader.
vec2 skylight_slope(vec3 sun) {
	return sun.xz * 0.58 / max(0.87,sun.y);
}
