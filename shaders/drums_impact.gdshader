shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/cumulus_light.gdshaderinc"

uniform float age = 0.0;
uniform float strength = 1.0;
uniform sampler2D froth : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying float cover;
varying float height;
varying float flight;
varying float seed_value;
varying flat float kind;

// CUSTOM0 is launch velocity (m/s) and delay (s). UV2 holds kind and seed.
// 0 is a folded sheet, 1 a cloud of spray, 2 an individual fleck.
void vertex() {
	kind = UV2.x;
	seed_value = UV2.y;
	float t = max(age - CUSTOM0.w, 0.0);
	flight = t;
	vec3 velocity = CUSTOM0.xyz * mix(0.67, 1.0, strength);
	vec3 p = VERTEX + velocity * t;
	p.y -= 4.905 * t * t;
	float fade = smoothstep(0.0, 0.17, t);
	vec2 corner = UV * 2.0 - 1.0;
	vec2 offset = vec2(0.0);
	if (kind < 0.5) {
		// The faster leading lip shreds first. The low body of the
		// splash is still being fed as the rim starts coming down.
		float split = mix(1.15, 2.85, UV.y) * mix(0.8, 1.0, strength);
		fade *= 1.0 - smoothstep(split - 0.9, split + 0.55, t);
	} else if (kind < 1.5) {
		// Suspended spray loses its initial momentum to air drag,
		// then advects with the breeze and settles at terminal speed.
		float travel = 1.18 * (1.0 - exp(-t / 1.18));
		p = VERTEX + velocity * travel;
		p.y -= 2.6 * (t - travel);
		p.xz += (transpose(mat3(MODEL_MATRIX))*vec3(zs_wind_direction.x,0.0,zs_wind_direction.y)).xz * (t - travel) * (3.0 + 5.0 * zs_wind_strength);
		float radius = (2.8 + 3.8 * seed_value) * (0.56 + 0.43 * t);
		offset = corner * radius;
		fade *= smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(1.05, 5.9, t));
	} else {
		// A short exposure streak follows the actual projected velocity.
		vec2 motion = (mat3(MODELVIEW_MATRIX) * (velocity - vec3(0.0, 9.81 * t, 0.0))).xy;
		vec2 along = motion / max(length(motion), 0.01);
		float radius = 0.045 + 0.15 * seed_value * seed_value;
		offset = vec2(along.y, -along.x) * corner.x * radius;
		offset += along * corner.y * (radius + length(motion) * 0.006);
		fade *= 1.0 - smoothstep(3.2, 5.7, t);
	}
	p.y -= 5.7 * (1.0-smoothstep(0.0,10.0,p.y));
	height = p.y;
	cover = fade * smoothstep(-5.3, 0.2, p.y);
	VERTEX = p + transpose(mat3(MODELVIEW_MATRIX)) * vec3(offset, 0.0);
}

void fragment() {
	if (cover < 0.001) discard;
	float dist = length(VERTEX);
	// Soften the intersection with the walls and clear the pilot's eye.
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	float opacity = cover * smoothstep(2.0, 16.0, dist) * (1.0 - smoothstep(780.0, 1600.0, dist));
	opacity *= smoothstep(0.0, 1.8, length(hit.xyz) / max(1e-6, hit.w) - dist);
	vec2 q = UV * 2.0 - 1.0;
	float shine = 1.0;
	if (kind < 1.5) {
		opacity *= 0.44+0.56*smoothstep(10.0,42.0,dist);
		bool sheet = kind < 0.5;
		vec2 st = UV * (sheet ? vec2(0.43, 0.57) : vec2(0.49));
		st += vec2(seed_value * 7.1, seed_value * 3.7 - flight * 0.04);
		float body = texture(froth, st).r;
		float tear = texture(froth, st * vec2(3.21, 2.23) + 0.12 * body).r;
		float lace = texture(froth, st * 11.1 + 0.06 * tear).r;
		float n = body * 0.49 + tear * 0.31 + lace * 0.2;
		if (sheet) {
			// Thin holes widen as each fold climbs. Noise is carried by
			// the water even when the direction of travel reverses.
			float edge = max(abs(q.x), q.y);
			opacity *= 1.0 - smoothstep(0.56, 1.0, edge);
			float cut = 0.22 + 0.24 * UV.y + 0.17 * (1.0 - cover) + 0.12 * edge;
			opacity *= smoothstep(cut - 0.09, cut + 0.14, n) * 0.9;
			shine = smoothstep(0.32, 0.66, n + 0.08 * UV.y);
		} else {
			opacity *= (1.0 - smoothstep(0.03, 1.0, dot(q, q))) * smoothstep(0.15, 0.79, n) * 0.32;
			shine = smoothstep(0.24, 0.68, n + q.y * 0.06);
		}
	} else {
		opacity *= 1.0 - smoothstep(0.18, 1.0, dot(q, q));
		shine = 1.2 + seed_value;
	}
	if (opacity < 0.003) discard;
	vec3 rd = mat3(INV_VIEW_MATRIX) * (VERTEX / dist);
	vec3 sun = normalize(zs_sun_direction + vec3(0.0, 1e-4, 0.0));
	vec3 hue, direct, sky;
	float lining;
	zs_cumulus_palette(rd, sun, hue, direct, sky, lining);
	// The thick foot is sky-blue. Warm shafts shine through thinner
	// water up in the gap, and the smallest drops pick up the sun.
	float open = smoothstep(1.0, 18.0, height);
	vec3 relative = (INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz-MODEL_MATRIX[3].xyz;
	float core = 1.0 - smoothstep(3.0,31.0,abs(dot(relative,MODEL_MATRIX[0].xyz)));
	float light = (0.17 + 1.6 * shine + lining) * mix(0.22, 1.16, open) * (0.58+1.45*core);
	vec3 warm = mix(vec3(dot(direct, vec3(0.3, 0.6, 0.1))), direct, 0.36) * vec3(1.50, 1.10, 0.76);
	ALBEDO = (sky * vec3(0.76, 1.06, 1.46) + light * warm) * ZS_CUMULUS_LIT_SHARE * 1.26;
	ALPHA = opacity;
}
