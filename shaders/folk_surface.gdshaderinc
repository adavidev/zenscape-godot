#ifndef ZS_FOLK_SURFACE
#define ZS_FOLK_SURFACE
// The sky folk's cloth, skin, leather and brass (scripts/person_kit.gd), and
// their plane's paint, cloth and fittings (scripts/plane_figure.gd). The
// world takes no ambient light (scripts/landscape_lighting.gd): its own
// surfaces add the sky's hemisphere as emission (reference_surface), so a
// plain material goes black out of the sun. The folk take that same
// hemisphere, a softer terminator (wrapped diffuse), and a faint sky rim so a
// figure in shade still reads against the ground. Solids are drawn by
// shaders/folk_surface.gdshader; the scarf's two-sided ribbon, coloured by
// its vertices, by shaders/folk_ribbon.gdshader.
global uniform vec3 zs_hemi_sky;
global uniform vec3 zs_hemi_ground;
global uniform float zs_hemi_energy;
#ifdef ZS_STONE_WEATHER
// The underground look's own fill for the stone (see olmec_stone.gdshader).
global uniform float zs_under;
global uniform vec3 zs_under_sky;
global uniform vec3 zs_under_ground;
#endif

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 1.0;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float coat : hint_range(0.0, 1.0) = 0.0;
uniform float coat_roughness : hint_range(0.0, 1.0) = 0.12;
// How much of the hemisphere fills the shade; above 1 lifts the folk a
// little over the land so they read as the focus up close.
uniform float fill = 1.6;
uniform float rim = 0.5;
// Weathered paint (the plane's, scripts/plane_figure.gd `set_wear`; 0 is
// new paint): the colour drained a little by the sun, a soft mottle over
// the part's own shape (`wear_scale` patches a metre) lighter where it
// faded and duller where hands and weather wore the coat, fine scuffs
// through it, and dust settled on the faces that look up.
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float wear_scale = 14.0;
uniform vec3 wear_dust : source_color = vec3(0.71, 0.65, 0.55);
// A gleam sweeping over the solid (the plane mended, `gleam`): a soft band
// of warm light across the world along `gleam_dir`, its middle at
// `gleam_at` (m along it), `gleam_width` m wide; 0 none.
uniform float gleam = 0.0;
uniform vec3 gleam_dir = vec3(0.0, 0.0, 1.0);
uniform float gleam_at = 0.0;
uniform float gleam_width = 0.12;

varying vec3 local;
#ifdef ZS_STONE_WEATHER
#include "res://shaders/kit_weather.gdshaderinc"
// The ruins' stone takes the look pass's cloud bounce and sky fill, as the
// isles' rock does (shaders/look_fill.gdshaderinc).
global uniform vec3 zs_cloud_sun;
global uniform vec3 zs_key_direction;
#include "res://shaders/look_fill.gdshaderinc"
// The stone's brightness eased off past `stone_knee` (linear luminance)
// toward `stone_cap`: a lifted stone (the amberlands' sRGB 3.0, about 13x
// linear) times the pale wear went past white, and the bare stone between
// the moss read as blown-out blotches. 0 off.
uniform float stone_knee = 0.3;
uniform float stone_cap = 0.48;
#endif
#ifdef ZS_STONE_TILE
#include "res://shaders/stone_tile.gdshaderinc"
#endif
#ifdef ZS_STONE_MOSS
// The gothic set pieces' moss (shaders/stone_moss.gdshaderinc).
#include "res://shaders/stone_moss.gdshaderinc"
#endif
#ifdef ZS_CRAFT_GRIME
// The flying craft's grime (shaders/craft_grime.gdshaderinc).
#include "res://shaders/craft_grime.gdshaderinc"
#endif
varying vec3 gleam_world;
#ifdef ZS_STUCCO
uniform float stucco_scale = 1.1;
uniform float stucco_mottle = 0.06;
uniform float stucco_bump = 0.03;
uniform float stucco_near = 40.0;
uniform float stucco_far = 220.0;
#endif
#ifdef ZS_NIGHT_STONE
// The ruins at night (night light round 2, docs/design/night-light/
// round2.md; set by scripts/kit_isle/kit_night_lights.gd, 0 elsewhere):
// the stone catches and holds the moon (`night_catch`: a cool lift on the
// faces turned to the moon and on the tops, so the masonry reads against
// the dark turf), and takes a soft warm bounce from the lanterns near it
// (`night_lamps` xyz, w its strength; within `night_bounce_reach` m).
global uniform vec3 zs_moon_direction;
global uniform vec4 zs_moon_light;
uniform float night_catch = 0.0;
uniform float night_bounce = 0.0;
uniform float night_bounce_reach = 7.0;
uniform vec3 night_bounce_colour : source_color = vec3(1.0, 0.66, 0.38);
uniform vec4 night_lamps[16];
varying vec3 world_at;
#endif

#ifdef ZS_PLANE_FLEX
uniform float flex = 0.0;
#endif
#ifdef ZS_PALETTE
// The island town's shared pieces (scripts/island_town/med_kit.gd
// `shared`): a vertex's red and green bytes index a row of this palette,
// one column a style; the instance's custom alpha names the style
// ((style + 1) / 8).
uniform sampler2D zs_palette : filter_nearest, repeat_disable;
#endif
#ifdef ZS_WINDOW_GLOW
// The island town's lit rooms (scripts/city/building_lights.gd): a window's
// pane (UV.x 1, scripts/island_town/med_kit.gd) glows by the instance's
// light level, carried in its custom alpha beside the style: alpha * 8 =
// (style + 1) + 0.2 * level, level 0 (dark) to 3 (bright), so it fits in
// 0..1 at a byte's precision. window_glow is
// the night's share of the glow (the game sets it from the sky's light).
uniform float window_glow = 0.0;
uniform vec3 window_colour : source_color = vec3(1.0, 0.66, 0.32);
// Worked out a vertex (a pane is flat), so a fragment only adds it.
varying vec3 v_glow_rgb;
varying float v_glow_dim;
#endif
#ifdef ZS_BAKED_MAPS
// The isle kit's baked stone (art/blender/isle_kit/isle_kit_bake.py): the
// code stone's vertex colour (rgb its tones and occlusion, a its shelter)
// and its faceted faces (a normal in the piece's own frame) on a few
// triangles' UVs, read where the code stone reads COLOR and its NORMAL.
uniform sampler2D baked_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D baked_normal : filter_linear_mipmap_anisotropic, repeat_disable;
#endif
void vertex() {
	local = VERTEX;
#ifdef ZS_WINDOW_GLOW
	float zs_x = INSTANCE_CUSTOM.a * 8.0;
	// Oil lamps and candles: warm, a slow waver a window.
	float zs_k = round((zs_x - floor(zs_x + 0.05)) * 5.0) / 3.0 * step(0.5, UV.x) * window_glow;
	float zs_seed = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float zs_waver = 0.9 + 0.1 * sin(TIME * (1.3 + zs_seed * 2.1) + zs_seed * 40.0);
	v_glow_rgb = window_colour * vec3(1.0, 0.85 + 0.15 * zs_k, 0.7 + 0.3 * zs_k) * zs_k * zs_waver * 2.6;
	v_glow_dim = 0.6 * min(zs_k * 3.0, 1.0);
#endif
#ifdef ZS_PALETTE
	int zs_row = int(round(COLOR.r * 255.0)) + int(round(COLOR.g * 255.0)) * 256;
	int zs_style = clamp(int(floor(INSTANCE_CUSTOM.a * 8.0 + 0.05)) - 1, 0, 7);
	COLOR.rgb = texelFetch(zs_palette, ivec2(zs_style, zs_row), 0).rgb;
#endif
#ifdef ZS_INSTANCE_TINT
	// The island town's walls (shaders/island_town.gdshader): where the
	// vertex alpha says so, the instance's custom colour tints the piece.
	// An instance with no custom colour (all zero) keeps the vertex's own.
	if (INSTANCE_CUSTOM.a > 0.0) {
		COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * INSTANCE_CUSTOM.rgb, COLOR.a);
	}
#endif
#ifdef ZS_STONE_TILE
	stone_tile_n = NORMAL;
#endif
	gleam_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ZS_PLANE_FLEX
	// The wings flexing under strain (scripts/carry/plane_strain.gd): the
	// span bent up past the body, more toward the tips.
	float span_out = max(abs(VERTEX.x) - 0.16, 0.0);
	VERTEX.y += flex * span_out * span_out * 0.35;
#endif
#ifdef ZS_NIGHT_STONE
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
}

float wear_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float wear_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(wear_hash(i), wear_hash(i + vec3(1, 0, 0)), f.x),
			mix(wear_hash(i + vec3(0, 1, 0)), wear_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(wear_hash(i + vec3(0, 0, 1)), wear_hash(i + vec3(1, 0, 1)), f.x),
			mix(wear_hash(i + vec3(0, 1, 1)), wear_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
#ifdef ZS_BAKED_MAPS
	vec4 vcol = texture(baked_colour, UV);
	vec3 baked_n = normalize(texture(baked_normal, UV).xyz * 2.0 - 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * baked_n, 0.0)).xyz);
#else
	vec4 vcol = COLOR;
#endif
	vec3 base = albedo.rgb;
	float dull = 0.0;
	if (wear > 0.0) {
		vec3 p = local * wear_scale;
		float m = wear_noise(p) * 0.65 + wear_noise(p * 2.7 + 4.1) * 0.35;
		// Sun-faded: the colour drains toward its own grey, and patches
		// lift toward a chalky pale; worn ones lose their coat.
		base = mix(base, vec3(dot(base, vec3(0.3, 0.55, 0.15))), 0.28 * wear);
		base = mix(base, mix(base, vec3(0.93, 0.88, 0.78), 0.35), smoothstep(0.55, 0.85, m) * wear);
		base *= 1.0 - (0.5 - m) * 0.2 * wear;
		// Scuffs: fine streaks through the coat, paler, along the part.
		float s = wear_noise(local * vec3(wear_scale * 7.0, wear_scale * 7.0, wear_scale * 0.7) + 2.3);
		float scuff = smoothstep(0.7, 0.86, s) * smoothstep(0.45, 0.75, m) * wear;
		base = mix(base, vec3(0.78, 0.72, 0.62), scuff * 0.22);
		// Dust settled on what faces up.
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float dust = smoothstep(0.15, 0.85, up.y) * (0.5 + 0.5 * wear_noise(p * 0.5 + 9.0)) * wear;
		base = mix(base, wear_dust, dust * 0.42);
		dull = max(smoothstep(0.35, 0.75, m) * wear, dust);
	}
#ifdef ZS_FOLK_VERTEX_COLOR
	base *= vcol.rgb;
#endif
#ifdef ZS_STUCCO
	// Hand-troweled plaster (the island town, shaders/island_town.gdshader):
	// on what takes the building's colour (vertex alpha), a soft mottle in
	// the colour and a low bump of trowel strokes, in world space so no two
	// walls repeat. Fades out with distance, so a far town stays clean.
	{
		vec3 sp = gleam_world * stucco_scale;
		float m = wear_noise(sp) * 0.6 + wear_noise(sp * 2.9 + 3.7) * 0.4;
		float fade = (1.0 - smoothstep(stucco_near, stucco_far, length(VERTEX))) * clamp(COLOR.a, 0.0, 1.0);
		base *= 1.0 + (m - 0.5) * stucco_mottle * 2.0 * fade;
		vec3 q = gleam_world * stucco_scale * 4.0;
		float e = 0.12;
		float h0 = wear_noise(q);
		vec3 grad = vec3(wear_noise(q + vec3(e, 0.0, 0.0)) - h0, wear_noise(q + vec3(0.0, e, 0.0)) - h0, wear_noise(q + vec3(0.0, 0.0, e)) - h0) / e;
		vec3 g_view = (VIEW_MATRIX * vec4(grad, 0.0)).xyz;
		g_view -= NORMAL * dot(g_view, NORMAL);
		NORMAL = normalize(NORMAL - g_view * stucco_bump * fade);
	}
#endif
	vec3 face_normal = NORMAL;
#ifdef ZS_STONE_TILE
	// The cut stone's tile (shaders/stone_tile.gdshaderinc): its normal laid
	// on the face's, before the weathering bumps it further.
	if (stone_tile > 0.0) {
		vec3 tile_off = stone_tile_apply(base, local, stone_tile_n);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * tile_off, 0.0)).xyz);
	}
#endif
	float rough_add = 0.0;
#ifdef ZS_STONE_WEATHER
	// The kit's weathered basalt (shaders/kit_weather.gdshaderinc).
	if (stone_weather > 0.0) {
		// The face's own way (not the cut stone's), so a chip's slope isn't read
		// as a worn top.
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(face_normal, 0.0)).xyz);
		vec3 bumped = NORMAL;
		rough_add = kit_weather(base, bumped, wn, local, VERTEX, 1.0 - clamp(vcol.a, 0.0, 1.0), stone_weather);
		NORMAL = bumped;
	}
#endif
#ifdef ZS_STONE_MOSS
	{
		vec3 mn = NORMAL;
		rough_add += stone_moss(base, mn, normalize((INV_VIEW_MATRIX * vec4(face_normal, 0.0)).xyz), local, VERTEX, 1.0 - clamp(vcol.a, 0.0, 1.0), vcol.rgb, zs_key_direction);
		NORMAL = mn;
	}
#endif
#ifdef ZS_CRAFT_GRIME
	rough_add += craft_grime(base, local, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
#ifdef ZS_CRAFT_DETAIL
	vec3 detailed = NORMAL;
	rough_add += craft_detail(base, detailed, local, VERTEX);
	NORMAL = detailed;
#endif
#endif
#ifdef ZS_STONE_WEATHER
	if (stone_knee > 0.0) {
		float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
		if (lum > stone_knee) {
			float over = lum - stone_knee;
			float room = stone_cap - stone_knee;
			base *= (stone_knee + over / (1.0 + over / room)) / lum;
		}
	}
#endif
	ALBEDO = base;
	ROUGHNESS = clamp(mix(roughness_value, 1.0, dull * 0.6) + rough_add, 0.0, 1.0);
	METALLIC = metallic_value;
	CLEARCOAT = coat * (1.0 - dull * 0.8);
	CLEARCOAT_ROUGHNESS = coat_roughness;
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 hemi = mix(zs_hemi_ground, zs_hemi_sky, normal.y * 0.5 + 0.5) * zs_hemi_energy / PI;
	vec3 rim_sky = zs_hemi_sky * zs_hemi_energy;
#ifdef ZS_STONE_WEATHER
	hemi = mix(hemi, mix(zs_under_ground, zs_under_sky, normal.y * 0.5 + 0.5) / PI, zs_under);
	rim_sky = mix(rim_sky, zs_under_sky, zs_under);
#endif
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 diffuse = base * (1.0 - metallic_value);
	EMISSION = diffuse * hemi * fill + mix(diffuse, vec3(0.5), 0.4) * rim_sky * edge * rim;
#ifdef ZS_STONE_WEATHER
	// No light() here to see the sun's shadow: faces turned from the sun take
	// the sky fill, the rest a little of it. Both out underground.
	float sunward = clamp(dot(normal, zs_key_direction), 0.0, 1.0);
	EMISSION += diffuse * (zs_look_bounce_light(normal) + zs_look_fill_light(1.0 - 0.75 * sunward)) * (1.0 - zs_under);
#ifdef ZS_STONE_MOSS
	EMISSION += diffuse * hemi * shade_lift * (1.0 - 0.5 * sunward) * (1.0 - zs_under);
#endif
#endif
	if (gleam > 0.0) {
		float band = 1.0 - smoothstep(0.0, gleam_width, abs(dot(gleam_world, gleam_dir) - gleam_at));
		EMISSION += (base * 0.9 + vec3(1.0, 0.8, 0.5) * 0.4) * band * band * gleam * (0.6 + 0.4 * edge);
	}
#ifdef ZS_SHELTER_BOUNCE
	// Under a roof (the ruins' halls): the vertex colour's alpha carries how
	// sheltered a face is (1 open air, 0 deep under the roof). The sky
	// that falls in through the gaps and the sunlit floor bounce round the
	// stone: a soft warm fill, strongest on faces that look down or across
	// (the undersides of beams, the columns' sides), so the carving reads.
	float shelter = 1.0 - vcol.a;
	float facing = 0.75 + 0.45 * clamp(-normal.y, 0.0, 1.0) - 0.3 * clamp(normal.y, 0.0, 1.0);
	EMISSION += diffuse * mix(zs_hemi_sky, shelter_tint, 0.65) * zs_hemi_energy / PI * shelter_fill * facing * shelter;
#endif
#ifdef ZS_NIGHT_STONE
	if (night_catch > 0.0) {
		// The moon held in the stone: strongest on faces turned to it, a
		// little on every top, eased so a face's own plane still reads.
		float moonward = clamp(dot(normal, zs_moon_direction), 0.0, 1.0);
		float hold = moonward * moonward * 0.75 + clamp(normal.y, 0.0, 1.0) * 0.25 + 0.06;
		EMISSION += mix(diffuse, vec3(dot(diffuse, vec3(0.333))), 0.5) * zs_moon_light.rgb * night_catch * hold;
	}
	if (night_bounce > 0.0) {
		vec3 warm = vec3(0.0);
		for (int i = 0; i < 16; i++) {
			vec4 lamp = night_lamps[i];
			if (lamp.w <= 0.0) continue;
			vec3 to = lamp.xyz - world_at;
			float r = length(to);
			if (r >= night_bounce_reach) continue;
			float fall = 1.0 - r / night_bounce_reach;
			float turned = 0.35 + 0.65 * clamp(dot(normal, to / max(r, 0.001)), 0.0, 1.0);
			warm += vec3(lamp.w * fall * fall * turned);
		}
		EMISSION += diffuse * night_bounce_colour * night_bounce * warm;
	}
#endif
#ifdef ZS_DIM_FILL
	// Under rock (shaders/tunnel_stone.gdshader): the sky's fill and the
	// bounce dimmed, so the lights (the torches) carry the stone.
	EMISSION *= dim_fill;
#endif
#ifdef ZS_WINDOW_GLOW
	ALBEDO *= 1.0 - v_glow_dim;
	EMISSION += v_glow_rgb;
#endif
}
#endif
