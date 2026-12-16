#[compute]
#version 450
// The valley mist's march (scripts/endless/valley_mist.gd, valley_mist_effect.gd):
// each pixel of a half-size target marches its view ray through the mist that
// pools on the valley floors, from where the ray first comes under the
// highest lid to the scene's depth (so the mist stops at the land, the
// trees and the hills behind it), and writes the light the mist scatters
// toward the eye (rgb) and how much of what lies behind shows through (a),
// with the distance of the depth it marched to (for the composite's
// depth-aware upsample, shaders/valley_mist_composite.gdshader).
//
// Density = the pool map (where: how much mist the ground holds, the
// pool's floor) x a soft lid with a noisy top (height) x a drifting 3D
// noise (lumps and holes), thinned by the burn (the hour) first where the
// ground lies in sun. The plane's trail carves a tube that widens and
// closes. Light: the sun's forward scattering (Henyey-Greenstein) through
// the mist above toward the sun plus one tap, the sky's fill, darker low.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

#define TRAIL 32

layout(set = 0, binding = 0, std430) restrict readonly buffer Params {
	vec4 lens;      // tan_x, tan_y, near, far
	vec4 right;     // camera basis x; river ribbons on
	vec4 up;        // y
	vec4 back;      // z
	vec4 eye;       // xyz; clock (s)
	vec4 sun;       // direction xyz (toward the sun); its share (0 under the horizon)
	vec4 sun_col;   // rgb (linear, with energy); phase g
	vec4 fill;      // the sky's fill (rgb); its share low in the mist
	vec4 map_at;    // the pool map's corner x, z, side (m); the highest lid (world y)
	vec4 mist;      // depth (m), density (/m), burn (0..1), reach (m)
	vec4 drift;     // the noise's drift x, z (m); the lowest floor (world y); frame
	vec4 size;      // march w, h; render w, h
	vec4 trail_on;  // points, life (s), radius (m), widening (m/s)
	vec4 trail_box; // x0, z0, x1, z1 (m)
	vec4 steps;     // max steps, inside steps, the clearing's radius (m), how much it thins (0..1)
	vec4 trail[TRAIL]; // xyz; age (s)
} P;

layout(set = 0, binding = 1) uniform sampler2D scene_depth;
layout(set = 0, binding = 2) uniform sampler2D pool_map;
layout(set = 0, binding = 3) uniform sampler3D noise_vol;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D out_mist;
layout(r32f, set = 0, binding = 5) uniform restrict writeonly image2D out_dist;

const float SKY = 1e6;
// The lid's slope bound (m a metre) for the skip over the mist.
const float SLOPE = 0.55;

float interleaved(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float hg(float mu, float g) {
	float g2 = g * g;
	return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * g * mu, 1e-4), 1.5);
}

// The pool map at xz: floor (world y), amount (0..1), ground or river proximity, sunlit; the
// amount fading out toward the map's border.
vec4 pool_at(vec2 xz) {
	vec2 uv = (xz - P.map_at.xy) / P.map_at.z;
	vec4 m = textureLod(pool_map, uv, 0.0);
	vec2 off = abs(uv - 0.5);
	m.g *= 1.0 - smoothstep(0.40, 0.48, max(off.x, off.y));
	return m;
}

// The noise's value at p (m) for a tile of `tile` m across and `tall` m up.
float wisp(vec3 p, float tile, float tall) {
	float g = textureLod(noise_vol, p / vec3(tile, tall, tile), 0.0).g;
	return clamp((g - 0.5) * 2.3 + 0.5, 0.0, 1.0);
}

// How much of the mist the plane's trail leaves at p (0 a clean hole .. 1
// untouched, a little over 1 where the parted mist bunches at its rim).
float wake(vec3 p) {
	int n = int(P.trail_on.x);
	if (n < 2) return 1.0;
	if (p.x < P.trail_box.x || p.z < P.trail_box.y || p.x > P.trail_box.z || p.z > P.trail_box.w) return 1.0;
	// The nearest point of the trail, measured against the tube's radius
	// there (the tube widens with its age): one tube, no seams at the joints.
	float best = 1e9;
	float best_life = 0.0;
	// The clearing: the air the plane stirs thins the mist widely round it
	// and for a few seconds behind, well short of the tube's clean hole.
	float wide = 0.0;
	for (int i = 0; i < n - 1; i++) {
		vec4 a = P.trail[i];
		vec4 b = P.trail[i + 1];
		vec3 ab = b.xyz - a.xyz;
		float h = clamp(dot(p - a.xyz, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		float age = mix(a.w, b.w, h);
		float life = 1.0 - smoothstep(P.trail_on.y * 0.35, P.trail_on.y, age);
		if (life <= 0.0) continue;
		vec3 off = p - (a.xyz + ab * h);
		// The tube rolls out and sinks a little as it ages (the air the
		// plane pushed down spreading over the floor).
		off.y += age * 0.35;
		float r = P.trail_on.z + P.trail_on.w * sqrt(age * 4.0);
		float d = length(off * vec3(1.0, 0.85, 1.0)) / r;
		if (d < best) { best = d; best_life = life; }
		if (P.steps.z > 0.0) {
			float lw = 1.0 - smoothstep(P.trail_on.y * 0.08, P.trail_on.y * 0.5, age);
			wide = max(wide, (1.0 - smoothstep(0.15, 1.0, length(off) / P.steps.z)) * lw);
		}
	}
	float thin = 1.0 - P.steps.w * wide;
	if (best > 1.8) return thin;
	float hole = (1.0 - smoothstep(0.45, 1.0, best)) * best_life;
	float rim = smoothstep(0.7, 1.0, best) * (1.0 - smoothstep(1.0, 1.7, best)) * best_life;
	return (1.0 - hole + rim * 0.6) * thin;
}

// The local burn (0 dawn .. 1 gone): ground in sun burns first.
float burn_at(vec4 pl) {
	return clamp(P.mist.z * mix(0.62, 1.32, pl.a), 0.0, 1.0);
}

// The mist's density (/m) at p, and its height in the layer (0 floor .. 1 top).
float density(vec3 p, vec4 pl, out float hfrac, out float lid) {
	hfrac = 1.0;
	lid = -1e9;
	float a = pl.g;
	if (a < 0.004) return 0.0;
	float bl = burn_at(pl);
	float thick = P.mist.x * (0.3 + 0.7 * smoothstep(0.0, 0.8, a)) * (1.0 - 0.72 * bl);
	vec3 q = p - vec3(P.drift.x, 0.0, P.drift.y);
	float broad = wisp(q, 1300.0, 520.0);
	// The top heaves: the broad swell and the billows on it both lift it.
	float billow = wisp(q + vec3(0.0, P.eye.w * 0.15, 0.0), 360.0, 900.0);
	lid = pl.r + thick * (0.68 + 0.55 * (broad - 0.5) + 0.5 * (billow - 0.5));
	if (p.y > lid + thick * 0.25) return 0.0;
	float bank = 1.0 - smoothstep(lid - thick * 0.55, lid + thick * 0.25, p.y);
	float fine = wisp(q + vec3(0.0, -P.eye.w * 0.25, 0.0), 300.0, 110.0);
	float n = broad * 0.4 + fine * 0.35 + billow * 0.25;
	// The burn: the threshold rises, so the layer breaks into patches; the
	// top frays first.
	float thr = mix(0.1, 0.6, bl) + (1.0 - a) * 0.22 + 0.12 * smoothstep(0.5, 1.0, (p.y - pl.r) / max(thick, 1.0));
	float keep = smoothstep(thr, thr + 0.2, n);
	hfrac = clamp((p.y - pl.r) / max(thick, 1.0), 0.0, 1.0);
	float d = P.mist.y * smoothstep(0.0, 0.5, a) * bank * keep * (0.5 + 0.9 * fine) * mix(1.15, 0.6, hfrac);
	if (P.right.w > 0.5) {
		// The map bends the strands around the banks. Two drifting wisps
		// vary their width and height, leaving breaks across the channel.
		float river = smoothstep(0.46, 0.98, pl.b + 0.24 * (billow - 0.5));
		float ribbon = wisp(q + vec3(0.0, broad * 7.0, 0.0), 540.0, 46.0);
		float band = (p.y - pl.r) / max(thick, 1.0);
		float center = 0.31 + 0.25 * (broad - 0.5) + 0.14 * (billow - 0.5);
		float strand = 1.0 - smoothstep(0.04, 0.31, abs(band - center));
		float gaps = smoothstep(0.27, 0.67, 0.50 * broad + 0.30 * billow + 0.20 * ribbon);
		float veil = 0.14 * smoothstep(0.25, 0.68, n);
		// Fade the last shaded pockets before the morning pass switches off.
		d *= (veil + river * gaps * (0.10 + strand * (0.25 + 0.64 * ribbon))) * (1.0 - smoothstep(0.75, 1.0, P.mist.z));
	}
	return d * wake(p);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	ivec2 msize = ivec2(P.size.xy);
	if (any(greaterThanEqual(px, msize))) return;
	ivec2 full = ivec2(P.size.zw);
	// The full-size pixel this one stands for (its top left).
	ivec2 fp = min(px * 2, full - 1);
	vec2 uv = (vec2(fp) + 0.5) / vec2(full);
	vec3 vd = vec3((uv.x * 2.0 - 1.0) * P.lens.x, (1.0 - uv.y * 2.0) * P.lens.y, -1.0);
	float per_z = length(vd);
	vec3 rd = normalize(P.right.xyz * vd.x + P.up.xyz * vd.y + P.back.xyz * vd.z);
	float d = texelFetch(scene_depth, fp, 0).r;
	float t_solid = SKY;
	if (d > 0.0) {
		float z = P.lens.z * P.lens.w / (P.lens.z + d * (P.lens.w - P.lens.z));
		t_solid = z * per_z;
	}
	imageStore(out_dist, px, vec4(t_solid, 0.0, 0.0, 0.0));
	vec3 eye = P.eye.xyz;
	float t_end = min(t_solid, P.mist.w);
	if (rd.y < -1e-4) t_end = min(t_end, (P.drift.z - eye.y) / rd.y);
	float t = 0.0;
	float top = P.map_at.w;
	if (eye.y > top) {
		if (rd.y >= -1e-4) { imageStore(out_mist, px, vec4(0.0, 0.0, 0.0, 1.0)); return; }
		t = (top - eye.y) / rd.y;
	}
	if (t >= t_end) { imageStore(out_mist, px, vec4(0.0, 0.0, 0.0, 1.0)); return; }

	vec3 sun = P.sun.xyz;
	float mu = dot(rd, sun);
	float phase = (hg(mu, P.sun_col.w) * 0.75 + hg(mu, -0.15) * 0.25) * 0.9;
	vec3 sun_l = P.sun_col.rgb * P.sun.w;
	float flat_rd = length(rd.xz);
	float jit = interleaved(vec2(px) + P.drift.w * 5.588238);

	vec3 col = vec3(0.0);
	float T = 1.0;
	int max_steps = int(P.steps.x);
	int inside = 0;
	int inside_max = int(P.steps.y);
	bool first_in = true;
	for (int i = 0; i < max_steps; i++) {
		if (t >= t_end || T < 0.02 || inside >= inside_max) break;
		vec3 p = eye + rd * t;
		vec4 pl = pool_at(p.xz);
		// Above the highest the lid can stand here: skip toward it, as far as
		// the lid's slope allows.
		float hi = pl.r + P.mist.x * 1.45;
		float over = p.y - hi;
		if (over > 0.5 || pl.g < 0.004) {
			float s = over > 0.5 ? over / max(-rd.y + SLOPE * flat_rd, 0.02) : 0.0;
			if (pl.g < 0.004) s = max(s, 10.0 + t * 0.012);
			t += max(s, 1.5);
			continue;
		}
		// In the layer: steps sized to cross it in about a dozen, longer far off.
		float across = P.mist.x * 1.2 / max(abs(rd.y), 0.03);
		float dt = clamp(across / 12.0, 1.0, min(8.0 + t * 0.035, 1.0 + t * 0.2));
		if (first_in) {
			t += dt * jit;
			first_in = false;
			if (t >= t_end) break;
			p = eye + rd * t;
		}
		float seg = min(dt, t_end - t);
		vec3 ps = p + rd * seg * 0.5;
		float hfrac;
		float lid;
		float sigma = density(ps, pl, hfrac, lid);
		inside++;
		// Thins out toward the reach, so a far pocket comes in softly.
		sigma *= 1.0 - smoothstep(P.mist.w * 0.7, P.mist.w, t);
		if (sigma > 1e-5) {
			// The light: the sun through the mist toward it (the path to the
			// lid along the sun, at this density, and one tap), lit only where
			// the ground under it is; the sky's fill, darker low in the layer.
			float th;
			float tl;
			vec3 tap_a = ps + sun * 8.0;
			vec3 tap_b = ps + sun * 28.0;
			float tap = density(tap_a, pool_at(tap_a.xz), th, tl) * 8.0
				+ density(tap_b, pool_at(tap_b.xz), th, tl) * 20.0;
			float to_top = clamp((lid - ps.y) / max(sun.y, 0.07), 0.0, 260.0);
			float od = sigma * to_top * 0.35 + tap * 1.3;
			float sun_t = exp(-od) * mix(0.18, 1.0, pl.a);
			float powder = 1.0 - exp(-sigma * 22.0);
			vec3 lit = sun_l * (phase * 0.6) * sun_t * mix(0.5, 1.0, powder)
				+ P.fill.rgb * mix(P.fill.w, 1.0, hfrac);
			float ext = exp(-sigma * seg);
			col += T * lit * (1.0 - ext);
			T *= ext;
		}
		t += dt;
	}
	imageStore(out_mist, px, vec4(col, T));
}
