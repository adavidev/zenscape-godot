// Smoke and flash puffs for the battles (scripts/walkers/puffs.gd): one
// MultiMesh of camera-facing quads that the GPU moves. Each instance's
// transform is not a placement but the puff's launch, packed by
// puffs.gd: origin = where it starts, and the basis holds its size, launch
// velocity, drag, lifetime and start time. A puff drifts out, slows, rises,
// grows and fades; past its life it shrinks to nothing until its slot is
// reused.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled;

uniform float now = 0.0;

varying float fade;

void vertex() {
	mat4 m = MODEL_MATRIX;
	float size = m[0].x;
	vec3 v = vec3(m[1].x, m[0].y, m[2].y);
	float t0 = m[0].z;
	float drag = max(m[1].y, 0.05);
	float life = max(m[2].x, 0.01);
	float age = now - t0;
	float t = age / life;
	float alive = step(0.0, t) * step(t, 1.0);
	vec3 p = m[3].xyz + v * (1.0 - exp(-drag * age)) / drag + vec3(0.0, 0.4, 0.0) * age * age;
	vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	float s = size * (1.0 + 0.6 * t) * alive;
	VERTEX = c + vec3(VERTEX.xy * s, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	fade = 1.0 - clamp(t, 0.0, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = clamp(1.0 - r, 0.0, 1.0);
	ALBEDO = COLOR.rgb;
	float al = COLOR.a * a * a * fade;
	if (al < 0.015) discard;
	ALPHA = al;
}
