// A short impact followed by a longer lull. Each obstruction has its own
// timing, shared between the water lip and the launch of the spray.
float rapid_surge(float s, float t) {
	float phase = t*(3.6+0.67*sin(s*1.48))+s*1.73;
	return smoothstep(0.16,1.0,sin(phase)+0.28*sin(phase*1.63));
}
