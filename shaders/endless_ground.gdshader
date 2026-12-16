shader_type spatial;
// The endless land's ground (scripts/endless/endless_look.gd): a soft grass
// carpet with the wind's sheen rolling over it, rock on the slopes, sand on
// the beaches and the seabed, snow on the peaks, painted per pixel from
// the land's own height (world y over `sea_y`), slope (the normal) and
// meadow (the vertex colour's alpha, scripts/endless/land_field.gd), with
// the vertex colour's hue drifting through it.
//
// It reads at every distance with no pop: every pattern is world-space
// noise, and each scale fades to its own mean where it is finer than the
// pixel (`zs_fade`), so far ground is the near ground's average, never a
// different paint, and no chunk's level shows.
//
// The grass is the isles' calm field (shaders/ground_look.gdshaderinc, its
// greens and dry patches) and grass look (shaders/grass_look.gdshaderinc,
// the wind's crest), drawn over kilometres: patches from metres to hundreds
// of metres, a velvet sheen at grazing angles, the crests of the wind's
// waves rolling over it bright. Lit as the isles' surfaces are: the sun by
// Godot, the hemisphere fill (zs_hemi_*) as emission.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/reference_wind.gdshaderinc"
#include "res://shaders/grass_look.gdshaderinc"
#include "res://shaders/grass_shade.gdshaderinc"
#include "res://shaders/cloud_volume_shadow.gdshaderinc"
#include "res://shaders/land_horizon.gdshaderinc"
#include "res://shaders/distance_read.gdshaderinc"
// The placed flower fields in ep_bloom (their uniforms, flower_field_*).
#define EP_FLOWER_FIELDS
#include "res://shaders/endless_patch.gdshaderinc"
#include "res://shaders/endless_rock.gdshaderinc"
#include "res://shaders/split_cliff.gdshaderinc"
#include "res://shaders/crag.gdshaderinc"

// zs_noise's paint twin from a baked lattice (tools/bake_land_noise.py,
// assets/textures/land_noise_2d.png, 256 cells a side, tiling): one filtered
// sample at the smoothstepped point for the four sine hashes. Only the
// ground's own paint reads it (zs_fade, zs_patch, its specks, washes and
// stones; and in place of ep_noise, the river water's grain, slicks,
// riffles, bars and fringe); the wind's fields, the edges and patches the CPU or the tufts
// mirror (rock, sand, snow, the banks, endless_patch.gd) keep their own.
// ZS_LAND_OLD (--land-paint=old): zs_noise (ep_noise where it stood in).
// Linear slope and mineral data from tools/bake_river_shingle.py.
uniform sampler2D river_shingle : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zs_noise_tex : filter_linear, repeat_enable;
#ifdef ZS_LAND_OLD
#define ZS_EP_T ep_noise
#else
#define ZS_EP_T zs_tnoise
#endif
float zs_tnoise(vec2 p) {
#ifdef ZS_LAND_OLD
	return zs_noise(p);
#else
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(zs_noise_tex, (mod(i, 256.0) + f + 0.5) / 256.0, 0.0).r;
#endif
}

// The grass's ring distance (scripts/endless/endless_grass.gd), for where
// its tufts and flowers give way to paint.
#include "res://shaders/endless_ring.gdshaderinc"
// The underside the wind flips into view, as the tufts show it.
#include "res://shaders/grass_silver.gdshaderinc"
#include "res://shaders/terrain_trial.gdshaderinc"
#include "res://shaders/grass_sheen.gdshaderinc"
#include "res://shaders/far_lawn.gdshaderinc"
#include "res://shaders/isles_sward.gdshaderinc"
#include "res://shaders/smooth_wave_field.gdshaderinc"

// zs_silver_drive for the painted ground from high up: the same three trains,
// share, gust band and front, but with the sheen's lattice-free crest and band
// (zs_sheen_crest, zs_sheen_band). The tufts' zs_wave_crest_at bends its crests by
// lattice noise up to 3.6 rad and zs_gust_band_at thresholds lattice noise, and
// painted over the meadow from above their cell edges showed as small blocks
// (the sheen's seams, docs/design/endless-flight/sheen-seam-handoff.md).
// (zs_wave_crest_at's shape, two trains 24 degrees apart under one smoothstep,
// with its lattice-noise wander swapped for three plane waves as the sheen's.)
float zs_wave_crest_smooth(vec2 root, float crest_length, float crest_speed, vec2 offset, float travel) {
	vec2 dir = zs_wind_direction;
	float along = dot(root, dir);
	float side = dot(root, vec2(-dir.y, dir.x));
	vec2 q = vec2(side, along) * (TAU / crest_length);
	float wander = 1.2 * sin(dot(q, vec2(0.80, 0.60)) * 0.31 + offset.x * 5.1)
		+ 0.9 * sin(dot(q, vec2(-0.55, 0.84)) * 0.45 + offset.y * 3.7 + 1.3)
		+ 0.6 * sin(dot(q, vec2(0.30, -0.95)) * 0.22 + (offset.x + offset.y) * 2.3 + 4.0);
	wander += 1.8;
	float a = 0.5 + 0.5 * sin((along - travel * crest_speed) * TAU / crest_length + wander);
	vec2 skew = vec2(dir.x * 0.9135 - dir.y * 0.4067, dir.x * 0.4067 + dir.y * 0.9135);
	float b = 0.5 + 0.5 * sin((dot(root, skew) - travel * crest_speed * 0.92) * TAU / (crest_length * 1.7) + wander * 0.6 + 1.3);
	return smoothstep(0.25, 0.95, a * 0.68 + b * 0.32);
}

float zs_silver_drive_smooth(vec2 p, float fp) {
	float travel = zs_gust_distance;
	vec3 crest = vec3(
		zs_wave_crest_smooth(p, grass_silver_waves.x, ZS_BREEZE_WAVE_SPEED, zs_grass_offset, travel),
		zs_wave_crest_smooth(p, grass_silver_waves.y, ZS_BREEZE_WAVE_SPEED, zs_grass_offset, travel),
		zs_wave_crest_smooth(p * 0.97 + 50.0, grass_silver_waves.z, ZS_BREEZE_WAVE_SPEED * 1.3, zs_grass_offset + 7.0, travel));
	vec3 keep = vec3(1.0) - smoothstep(grass_silver_waves * 0.08, grass_silver_waves * 0.3, vec3(fp));
	crest = mix(vec3(0.4), crest, keep);
	float w = dot(crest, grass_silver_share) * zs_sheen_band(p, travel) * zs_breeze_air() / 0.53;
	w += zs_front_at(p, 0.0) * 1.5;
	return smoothstep(grass_silver.y, grass_silver.z, w);
}
#include "res://shaders/grass_react.gdshaderinc"
// A world of regions: its paint per spot.
#include "res://shaders/region_paint.gdshaderinc"
// The rivers' water (scripts/endless/land_field.gd `_river`): drawn as the
// sea is (its sky, display and glint helpers).
#include "res://shaders/reference_sky_common.gdshaderinc"
#include "res://shaders/reference_display.gdshaderinc"
#include "res://shaders/reference_tonemap.gdshaderinc"
#include "res://shaders/reference_lake_glint.gdshaderinc"
#include "res://shaders/water_shimmer.gdshaderinc"
// The light's leans: the paint's warm and cool tones turn with the light.
#include "res://shaders/light_leans.gdshaderinc"
// Weather lane rain: rings on the rivers and lakes (zs_rain_pocks), and the
// land wet by Weather.wet() (zs_weather.w): its colour times ZS_SOAK_DARK
// (turf, rock) with ZS_SOAK_RICH of its saturation kept, a touch glossier
// (ZS_SOAK_ROUGH, ZS_SOAK_SPEC: turf, rock). One global read when dry.
#include "res://shaders/weather_rain_water.gdshaderinc"
const vec2 ZS_SOAK_DARK = vec2(0.84, 0.78);
const float ZS_SOAK_RICH = 1.12;
const vec2 ZS_SOAK_ROUGH = vec2(0.74, 0.42);
const vec2 ZS_SOAK_SPEC = vec2(0.3, 0.45);
global uniform vec3 zs_palette_water;

// Rock round: the painted rock (shaders/endless_rock.gdshaderinc); true is
// the earlier smooth banded rock.
uniform bool old_rock = false;
// The grass's paint skipped where none of it shows (all sand, bank or snow):
// 1 on, 0 painted everywhere as before (--land-skip=0), 2 the skipped pixels
// magenta (--land-skip=show).
uniform int grass_skip = 1;
// How far the grass's painted warm and cool tones (the drift, the slopes to
// and from the sun, the sheen, the paper light) follow the light's leans
// (shaders/light_leans.gdshaderinc; 0 fixed as before).
uniform float paint_follow : hint_range(0.0, 2.0) = 0.5;
uniform float sea_y = -40.0;
#include "res://shaders/endless_height_haze.gdshaderinc"
#include "res://shaders/far_side_air.gdshaderinc"
// The Peak's tarn: its water, ice and shore (scripts/endless/peak_tarn.gd).
#include "res://shaders/peak_tarn.gdshaderinc"
uniform float beach = 2.2;
uniform vec3 strand_bay = vec3(0.0);
uniform vec3 shell_bay = vec3(0.0);
uniform vec3 tidal_rocks = vec3(0.0); // xz centre and radius
uniform vec2 keep_track = vec2(0.0);
uniform vec2 fort_track = vec2(0.0);
uniform float snow_line = 95.0;
// High ground and summits (docs/design/endless-flight/summits-handoff.md).
// summit_mode 0 is the look before it (--summits=old). Above the grass the
// ground turns to a stylised alpine mix (scree, lichened stone, short turf)
// from where the tufts thin (alpine_from..alpine_to, on `alpine`), with more
// stone the higher it goes (alpine_stone, m over the sea). Crowns that stand
// proud of the land round them (the 40 m radius of land_shape.b, over
// summit_proud) whiten in broken patches from summit_snow (m over the sea).
uniform float summit_mode : hint_range(0.0, 1.0) = 1.0;
uniform vec2 alpine_from = vec2(0.25, 0.95);
// A world whose land stands higher: the turf turns to tundra this many m
// higher (EndlessPatch.alpine_lift, the tufts' and the patches' too).
uniform float alpine_lift = 0.0;
// Stunt Park's elevated tree and snow lines start across the sound.
uniform float upland_from_x = 0.0;
uniform vec2 alpine_stone = vec2(70.0, 130.0);
uniform vec2 summit_snow = vec2(70.0, 100.0);
uniform vec2 summit_proud = vec2(0.50, 0.58);
uniform float summit_amount : hint_range(0.0, 2.0) = 1.0;
// The caps' fine fray (0 a clean edge), the lee's weight (it holds more snow,
// the windward less), the stones poking through (0 none), the soft crown far
// off (0 only the patches), the value drift inside a patch (0 flat white).
uniform float summit_fray : hint_range(0.0, 1.0) = 0.5;
uniform float summit_lee : hint_range(0.0, 1.0) = 0.30;
uniform float summit_stones : hint_range(0.0, 1.0) = 0.5;
uniform float summit_far : hint_range(0.0, 1.0) = 0.85;
uniform float summit_tone : hint_range(0.0, 1.0) = 0.5;
// The normal's up below which the grass gives way to rock (with a ragged
// edge), and where the turf starts to thin to dry olive.
uniform float rock_up = 0.80;
// Authored cliff meshes can mark turf explicitly in the meadow channel.
uniform bool sod_mask = false;
uniform float thin_up = 0.93;
// How much the patches swing, the velvet sheen at grazing angles and the
// wind's crests.
uniform float patch_strength : hint_range(0.0, 2.0) = 1.0;
uniform float velvet : hint_range(0.0, 1.0) = 0.45;
uniform float wind_sheen : hint_range(0.0, 2.0) = 1.0;
// The wind's two wave trains (m between crests).
uniform vec2 wave_lengths = vec2(22.0, 60.0);
// How much of the sun a cloud's shadow takes off the ground (scripts/
// endless/endless_clouds.gd; the sky's fill stays).
uniform float cloud_shade : hint_range(0.0, 1.0) = 0.85;
// How far the vertex colour's own hue shows through the field (0 none).
uniform float vertex_hue : hint_range(0.0, 1.0) = 0.2;
// The grass carpet's tufts (scripts/endless/endless_grass.gd) over the
// near turf: they thin out between `carpet_reach.x` and `.y` m from the eye
// (y 0: no carpet). Past it, and wherever no tuft grows, the grass takes
// the carpet's own tone as it reads from afar (`carpet_tone_top` seen from
// above, `_low` at a glance), so the tufts give way to paint with no ring.
// Where tufts grow: the turf over `turf_beach` m over the sea (none to
// full), its normal's up past `turf_slope`, thinning out over `turf_high`
// (or `turf_alpine`).
uniform vec2 carpet_reach = vec2(0.0);
// Under the near carpet (where its full tufts stand, thinning out from
// `carpet_near.x` to `.y` m from the eye; y 0: off) the turf is the tufts'
// own ground: the patches from 8 m up only (scripts/endless/endless_patch.gd
// `grass`, which the tufts' roots carry), with none of the paint's finer
// grain, dry flecks, sheen or velvet, so tuft and turf read as one surface.
uniform vec2 carpet_near = vec2(0.0);
// How much of the turf's own fine grain (the tuft-sized light and dark the
// paint draws near the eye) stays under the near carpet, between its tufts.
uniform float carpet_near_grain : hint_range(0.0, 1.0) = 0.6;
// A world's tone over the land's rock (its walls, ledges and crags; 1: none).
uniform vec3 rock_tint = vec3(1.0);
// A world's hue over the rock, taken at the rock's own light: its direction
// the hue, its luma how much of the rock's own hue gives way (0: none).
uniform vec3 rock_hue = vec3(0.0);
// The Peak's massif (scripts/endless/peak_massif.gd `paint()`; w 0: none):
// its frame (plateau centre xz, facing xz), its zone (the bounding circle's
// middle xz, radius, on), its snow line over the sea, and its approach
// valley along the axis: a where the icefall, the boulders, the glacier
// and the toe start (x..w), the floor's half-width (FLOOR_HALF) and the
// valley's bend (GL_BEND, GL_TURNS, from a, to a). Inside the zone the
// snow line rises to `peak_snow`, the rock turns granite grey above the
// land's own tops, the valley's floor is ice on the icefall and the
// glacier and scree on the boulder field.
uniform vec4 peak_frame = vec4(0.0);
uniform vec4 peak_zone = vec4(0.0);
uniform float peak_snow = 500.0;
// The rock gorge's floor (scripts/endless/peak_ice.gd `rock_uniforms`): x, z,
// half-width of each point, bare of snow and ice, and the line's box.
uniform int peak_rock_count = 0;
uniform vec3 peak_rock_line[24];
uniform vec4 peak_rock_box = vec4(0.0);
// The Peak's granite's darkest (the towers' copy of the paint takes its own).
uniform float peak_granite = 0.07;
// The upper mountain is the towers' own rock (scripts/endless/rocks/peak_towers.gd
// PAINT): from `PEAK_BASALT.x` m over the sea, ragged, whole by `.y`, the massif
// takes the towers' tint, granite and height haze. 0: off (--spire-rock=0; the
// towers' own copy, which has those numbers already).
uniform float peak_basalt = 0.0;
const vec2 PEAK_BASALT = vec2(60.0, 680.0);
const vec3 PEAK_BASALT_TINT = vec3(0.2, 0.2, 0.24);
const float PEAK_BASALT_GRANITE = 0.012;
// The towers' height haze, cut this far (.z) over a long climb (.x to .y m over
// the sea): over the land's short span it stood as a band round the massif.
const vec3 PEAK_BASALT_HAZE = vec3(120.0, 760.0, 0.86);
const float PEAK_BEDS = 3.0;
// The rock's snapped paint (er_rock_shaped's `ease`) eased fully to
// smooth nearer the eye than x m, not at all past y m: see the call. (Walls'
// normals no longer swing column to column (land_stream `_wall_normals`), so
// this only keeps a wall at arm's length from breaking into triangle shards;
// it was 50-120 m before that pass.)
const vec2 ROCK_EASE = vec2(25.0, 70.0);
const float PEAK_SHEAR = 200.0;
const float PEAK_FLOOR_STONES = 0.7;
const float PEAK_FLOOR_PALE = 1.5;
const float PEAK_BOW_DARK = 0.3;
const vec3 PEAK_GULLY = vec3(0.34, 0.35, 0.43);
const float PEAK_RIB = 0.4;
const float PEAK_CAST_FILL = 2.2;
uniform vec4 peak_stretch = vec4(850.0, 1250.0, 2050.0, 4050.0);
uniform vec4 peak_half = vec4(200.0, 240.0, 260.0, 330.0);
uniform vec4 peak_bend = vec4(170.0, 2.2, 1250.0, 4500.0);
// The cirque on the plateau (PeakMassif CIRQUE_R, its lobes' phases; the
// lobes' shares and the rim's half-width in `s`; the strip's a, the rim's
// gap round it (from, to) and w 0: no cirque): `peak_rim`.
uniform vec4 peak_cirque = vec4(165.0, 0.0, 0.0, 0.0);
uniform vec4 peak_cirque_lobes = vec4(0.07, 0.09, 0.04, 0.16);
uniform vec4 peak_cirque_strip = vec4(80.0, 32.0, 62.0, 0.0);
uniform vec3 carpet_tone_top = vec3(1.0);
uniform vec3 carpet_tone_low = vec3(1.0);
// A world's tone over the turf's own colour wherever tufts stand (the carpet's tone takes over past them; 1: none).
uniform vec3 carpet_under_tone = vec3(1.0);
// A world's hue over the grass's paint (after its tones), at the paint's own
// light: its direction the hue, its luma how much of the paint's own hue
// gives way (0: none). Unlike a tone it can mute the paint, not only tint it.
uniform vec3 carpet_hue = vec3(0.0);
// Each region's carpet tones (region_paint.gdshaderinc), read where region_paint_on.
uniform vec3 carpet_tone_top_r[4];
uniform vec3 carpet_tone_low_r[4];
uniform vec3 carpet_under_tone_r[4];
uniform vec3 carpet_hue_r[4];
uniform vec2 turf_beach = vec2(1.3, 2.2);
uniform vec2 turf_slope = vec2(0.905, 0.95);
uniform vec2 turf_high = vec2(36.0, 58.0);
// (Set: thinning out as the paint turns to tundra, its `alpine` from x to y,
// in place of turf_high.)
uniform vec2 turf_alpine = vec2(0.0);
// The alpine tufts (endless_grass ALP_*, the native placement): short tufts
// where the carpet thins out up high (its alpine mask turned round), on ground
// whose normal's up is past x (full past y), z 1 while they grow (0: none, the
// paint as before). turf_alp_top: they thin out from x to y m over the sea,
// on the Peak (its zone) from z to w.
uniform vec4 turf_alp = vec4(0.0);
uniform vec4 turf_alp_top = vec4(79.0, 95.0, 140.0, 170.0);
// The carpet's grain painted past its tufts (their speckle and gaps, at
// their size, kept until a pixel is about that size), its strength.
uniform float carpet_grain : hint_range(0.0, 2.0) = 0.6;
uniform vec2 carpet_grain_sizes = vec2(0.75, 1.5);
// From high up (the eye's height over the ground, m, from x to y) the turf is
// painted, not speckled: the carpet's grain gone, broad colour patches,
// soft streaks along the wind and darker hollows in the creases, by this much.
uniform float high_paint : hint_range(0.0, 2.0) = 1.0;
uniform vec2 high_paint_alt = vec2(20.0, 75.0);
// 1 (--high-paint=old, scripts/endless/grass_sheen.gd): the streaks and washes
// of lattice noise as they were, for A/B against the smooth plane-wave ones.
uniform float high_paint_old = 0.0;
// The land seen from well above it, painted simpler (x..y m of the eye over
// the ground point; z: 0 off, --far-paint=full): from there the turf and rock
// edge widens with the pixel until nearly every pixel pays for both paints,
// and at 2560x1440 the two were 13 of a 28 ms frame. Past y the rock keeps
// its tones, beds and shape and drops its facets, relief and joints
// (er_rock_shaped's `far`), and the grass drops its wind crests, tuft specks
// and far sheen; between x and y the two meet. (By height over the point, so a wall looked up at keeps its paint.)
uniform vec3 far_simple = vec3(170.0, 340.0, 1.0);
// Watercolour meadow (docs/design/endless-flight/watercolour-meadow-handoff.md):
// from the same height up, the turf is a few big washes of colour that bleed
// into one another (domain-warped), darker pigment pooled on their edges and
// in hollows, pale paper-light on the crowns, the small patches, sheen and
// flower dots melted into them. `wc_paint` its strength (0: off), `wc_scale`
// the washes' size (m), `wc_edge` the wet edges', `wc_paper` the paper light.
uniform float wc_paint : hint_range(0.0, 2.0) = 1.0;
uniform float wc_scale = 170.0;
uniform float wc_edge : hint_range(0.0, 1.0) = 0.5;
uniform float wc_paper : hint_range(0.0, 1.0) = 0.5;
// The share of the velvet sheen the carpet's turf gives up.
uniform float carpet_velvet_cut : hint_range(0.0, 1.0) = 0.6;
// The night's grade (scripts/shared/celestial.gd `night_grade`, which the isles'
// look pass lays on the screen): x how far the colour gives way to a cool
// rod-lit grey, yzw that grey's hue.
uniform vec4 night_grade = vec4(0.0);
// Look round 5 (shaders/endless_patch.gdshaderinc, scripts/endless/
// endless_patch.gd): the grass's colour regions, how strongly (0: off), and
// the flower drifts, how many (0: none), their wash under the drawn
// flowers (x, out to `bloom_fade.x` m) and their painted heads' share past
// them (y, from `bloom_fade.y`), the land seed's offset both read at.
uniform float region_amount = 0.0;
// Look round 6: the kilometre grass areas (ep_area), how strongly (0: off),
// and the world x they fade out over (x..y; y <= x: nowhere).
uniform float area_amount = 0.0;
uniform vec2 area_edge = vec2(0.0);
uniform float bloom_amount = 0.0;
uniform vec2 bloom_wash = vec2(0.10, 0.9);
// The painted heads' sizes (m), on two lattices.
uniform vec2 bloom_dots = vec2(0.38, 0.62);
uniform vec2 bloom_fade = vec2(22.0, 55.0);
// How evenly a placed flower field holds its colour from up high (0 blotched as a drift .. 1 even).
const float FIELD_SOLID = 0.8;
// A field's heads' share from up high (a drift's 0.34), and the least wash it holds past its flowers.
const float FIELD_HIGH = 0.6;
const float FIELD_WASH = 0.6;
// The share of that wash under a field's drawn flowers (a thin kind's ground reads its colour too).
const float FIELD_UNDER = 0.4;
uniform vec2 region_offset = vec2(0.0);
// Rivers (docs/design/endless-flight/rivers-handoff.md): the land's river
// channel comes in CUSTOM1 (signed distance from its line, the water's
// half-width, negative on the skirt, and its level) and its flow in
// CUSTOM0.zw; the
// water is drawn here, flat at its level (the grid under it lifted), per
// pixel from the distance so it stays crisp on coarse chunks. `river_on` 0
// draws none (--no-rivers). The sea's chop maps and colours (EndlessLook).
uniform float river_on = 0.0;
uniform sampler2D river_detail_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D river_detail_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 river_tint_shallow : source_color = vec3(0.42, 0.90, 0.82);
uniform vec3 river_tint_mid : source_color = vec3(0.07, 0.52, 0.66);
uniform vec3 river_tint_deep : source_color = vec3(0.04, 0.27, 0.55);
// The depth faked from the way in from the bank: m of depth per m, the most.
uniform vec2 river_depth = vec2(0.8, 5.0);
// The colour's depths (m): shallow to mid, mid to deep; the light it holds
// (the sea's water_light), what it absorbs a metre and the bed's fade (m).
uniform vec2 river_tint_depths = vec2(2.5, 7.0);
uniform float river_light = 2.6;
// The body at a low sun (the sea's low_sun and tint_low_sun; x 0 off).
uniform vec3 river_low_sun = vec3(0.0, 0.2, 0.45);
uniform vec3 river_tint_low_sun : source_color = vec3(0.42, 0.90, 0.82);
uniform vec3 river_absorb = vec3(0.30, 0.075, 0.06);
uniform float river_bed_fade = 2.2;
// The ripples: tile sizes (m), strengths, how much the flow stretches them
// along itself, how long a copy lives (s) before it fades for a fresh one.
uniform vec3 river_ripple_size = vec3(9.0, 3.2, 1.1);
uniform vec3 river_ripple_strength = vec3(0.16, 0.14, 0.09);
uniform float river_streak = 2.2;
uniform float river_cycle = 2.4;
// The mirror: fresnel floor and power, how much of the ripple it sees.
uniform vec2 river_fresnel = vec2(0.08, 3.5);
uniform float river_calm = 0.85;
// The bank: sand and pebbles out to `river_bank` m past the water, wet
// darker over `.y` m. `river_edge` is retired: the bank foam
// (`river_bank_foam`) draws the water's edge now.
uniform vec2 river_bank = vec2(3.5, 1.4);
// The bank as dirt: crumbled earth with grain and the odd stone, dull mud
// with a ragged edge at the water (0 the smooth strand before, 1 full).
uniform float river_bank_grit = 0.0;
// A rim of that bank at every shore, however narrow the bank there (m, x
// by a river, y by a pond or lake, whose ground meets the water further out; 0
// none): a pond's turf ran straight into its water.
uniform vec2 river_bank_rim = vec2(0.0);
// The beach's sand with grain: damp and dry patches, coarse grains, shell
// bits and dark grit, a little relief, and a duller wet edge (0 the smooth
// sand before, 1 full).
uniform float sand_grit = 0.0;
uniform float river_edge = 0.55;
// A wall in a river's plan footprint: the faces steep enough to keep dry above
// the water (their normal's y, all steep to none), and how far over the
// river's level (m) the paint may climb them: the waterline.
uniform vec3 river_wall = vec3(0.7, 0.92, 0.25);
// The wet rock over that waterline: its height (m, ragged about it) and how
// much darker.
uniform vec2 river_wall_damp = vec2(0.7, 0.35);
// The water's level over the sea under which the sea takes it (the mouth,
// with --river-mouth=0; else the drawn water sinks under the sea instead).
uniform float river_mouth = 0.35;
// A water drawn this wide (m) or more is a lake (curtain_land.gd LAKE_W): the
// grid under it is lifted to its level however deep, where a river's or a
// pond's bed lifts a few m at most.
uniform float river_lake_w = 300.0;
// The mouth (river-mouths-handoff.md; EndlessLook sets these from LandField
// RIVER_MOUTH_*, and `river_mouth_blend` 0 with --river-mouth=0): over the
// last `river_mouth_rise` m of its fall the water takes the sea's colour for
// the channel's real depth (`river_mouth_deep`: the bed's depth at the
// middle, and how much more at the sea), so it runs into the sea, which
// lies still up the channel, with no seam; the banks' stones give way to
// sand. The sea's tint depths, bed fade and calm body light (EndlessLook).
// The drawn water doesn't stop on a step: over the last `river_mouth_sink.y`
// m of its level it sinks `.x` m, under the sea's still water, which fades
// in over it (endless_sea.gdshader `river_calm`), and the paint gives way to
// the bed as it goes under.
uniform float river_mouth_blend = 1.0;
uniform vec2 river_mouth_sink = vec2(4.2, 1.5);
// How much of the sea's look the water takes at the sea (the rest stays the
// river's own, carried out into the sea's still water).
uniform float river_mouth_tint = 0.8;
uniform float river_mouth_rise = 5.0;
uniform vec2 river_mouth_deep = vec2(0.6, 3.6);
// The bed held this far under the sea's level at most (LandField
// RIVER_MOUTH_FLOOR; 0 none, --river-floor=0).
uniform float river_mouth_floor = 1.5;
// Round 3 (water-artifacts-handoff.md): over the mouth's last reach the tint
// reads no deeper than this (m), as the sea over it and its plume do
// (endless_sea plume_depth); 0 none, round 2's tint.
uniform float river_plume_depth = 1.5;
uniform vec4 river_sea_tint_depths = vec4(1.5, 7.0, 22.0, 55.0);
uniform float river_sea_bed_fade = 5.0;
uniform float river_sea_body = 0.9;
// The banks in the mirror: from reflected rays this high (.x) to this
// low (.y), this much of them.
uniform vec3 river_shore_mirror = vec3(0.28, 0.04, 0.7);
// The bank standing in the mirror: its height with what grows on it (.x,
// m) and how much of it shows (.y; 0 none, the look before).
uniform vec2 river_bank_mirror = vec2(2.5, 0.0);
// The current's pale streaks down the flow (0 none).
uniform float river_streaks = 1.0;
// Still water (a pond, land_ponds.gd; a river's still pool): lily pads in
// clusters through its shallow ring. x: how many (0 none), y: cell (m),
// z: pad radius share of the cell.
uniform vec3 river_pads = vec3(1.0, 1.15, 0.22);
uniform vec3 river_pad_colour : source_color = vec3(0.42, 0.56, 0.24);
// No pads on a river mouth's still pool by the sea (the water look): in the
// pale shallows they read as rows of dots laid on the water. 0 the old.
uniform float river_pad_mouth = 0.0;
// The sun's path broken into facets (the sea's path_break; 0 the old).
uniform float river_path_break = 0.0;
// The ripples shown by the eye's side of them (the sea's view_shade; 0 the old).
uniform float river_view_shade = 0.0;
// How much of the cloud field the water mirrors (the sea's cloud_mirror).
uniform float river_cloud_mirror = 0.8;
// The wind on the water (wind_field, only where a field blows): cat's paws,
// dark ruffled patches carried downwind on the air's travel, where it's
// windy, and still water lying glassy in calm. x: the paws' ripple strength
// (0 none of it), y: a patch's size (m), z: how much a paw dulls the mirror,
// w: how glassy still water lies in calm (its ripples' share taken off).
uniform vec4 river_paws = vec4(0.35, 16.0, 0.6, 0.9);
// The wind (zs_wind_strength's scale) the paws come in between (none at .x,
// all at .y); the calm under which still water goes glassy (all at .z, none
// by .w).
uniform vec4 river_paw_wind = vec4(0.3, 1.0, 0.15, 0.5);
// The paws' ripple tiles (m, two layers), their share of the air's travel
// they ride at, and the noise level a paw starts at in full wind.
uniform vec4 river_paw_ripple = vec4(2.6, 1.1, 1.2, 0.47);
// How much darker a paw's body is.
uniform float river_paw_dark = 0.3;
// The flow's look (rivers-flow-handoff.md). White water: from the current's
// speed .x (m/s) it breaks, by .y it is all white water, .z how much.
uniform vec3 river_rapids = vec3(1.0, 2.2, 1.0);
// Riffles: patches of broken water this big (m) down any running stretch,
// and how white they get on a slower one (0..1).
uniform vec2 river_riffle = vec2(48.0, 0.45);
// The drawn motion runs this many times the current (so it reads from the
// air), and never slower than .y m/s.
uniform vec2 river_flow_look = vec2(1.8, 0.45);
// The foam's grain: its streaks' width (m; drawn out ~4x down the flow), its
// fine break-up (m), how long a copy rides (s) before a fresh one.
uniform vec3 river_foam_size = vec3(1.0, 0.4, 2.0);
// Foam along both banks: its reach in (m) on calm water and on white water,
// and how much.
uniform vec3 river_bank_foam = vec3(0.6, 2.8, 1.0);
// A foam front where the river meets the sea (0 none).
uniform float river_mouth_foam = 1.0;
uniform int river_mouth_debug = 0;
// The mouth tint's depth waver through an integer hash (endless_sea's
// waver_exact); 0 the sine hash, which broke into squares.
uniform int river_waver_exact = 1;
// White water churns: its ripples this much rougher at full white.
uniform float river_churn = 1.6;
// Slicks down running water: their width (m), how much they shade the body
// and the mirror.
uniform vec3 river_slick = vec3(4.5, 0.22, 0.7);
// The ripples' faces lit toward the sun (the sea's body_shade).
uniform float river_body_shade = 1.0;
// The ripples drawn out down the current (the water look, EndlessLook
// --water-look): stretched `x` + 1 times along the flow where it runs `y` m/s
// or more, so running water streaks instead of standing in round lumps. 0 none.
uniform vec2 river_stretch = vec2(0.0, 1.2);
// --- Rivers as moving water (`river_live` 1, unless --river-live=0; docs/design/
// endless-flight/river-live-handoff.md). The chunks then carry the channel's
// frame in CUSTOM2 (scripts/endless/land_stream.gd `_river_frame`): its
// direction down the flow, its curvature (positive: the side of positive
// distance is the bend's outside) and its width change per metre. At 0 none
// of this is read and the water is drawn as above.
uniform float river_live = 0.0;
// A noise height map (0..1, about 16 features a tile) and its normals
// (EndlessLook `_river_live`): riffles, foam, eddies' swirl and the bed.
uniform sampler2D river_live_height : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D river_live_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// The sea's FFT cascades (scripts/endless/sea_fft.gd; 1 unless --sea-fft=0, with
// a rendering device): cascades 1 and 2's slopes for the ripples, their
// tiles shrunk to `river_fft_use.x` and `.y` of the sea's, at strengths `.z`
// and `.w`. Without them the sea's noise maps (river_detail_a/b).
uniform int river_fft = 0;
uniform sampler2DArray river_fft_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 river_fft_sizes = vec3(250.0, 37.0, 5.7);
uniform vec4 river_fft_use = vec4(0.25, 0.7, 0.30, 0.22);
// The shear: the current's share of the river's speed at the bank (x) and in
// the middle (y), the profile's power (z: 1 parabolic, less a flatter core),
// and how much faster the bend's outside runs (w, per curvature x distance).
uniform vec4 river_shear = vec4(0.12, 1.3, 0.6, 3.0);
// The flow map: how long a copy lives (s, scaled by the root of its size
// over 3 m) and the size of the noise that staggers the copies (m), so no
// stretch pulses over the whole river at once.
uniform vec2 river_live_cycle = vec2(0.65, 22.0);
// Riffles, standing waves held in place with the current running through
// them: the river's speed where they start and are full (m/s), their slope
// strength (z) and the white water on their crests (w).
uniform vec4 river_live_riffle = vec4(1.1, 2.6, 0.45, 1.0);
// Where else they stand: at a narrowing (x), round a bend (y), on gravel
// bars of this size (z, m; between bars they are a share of it), and a
// little everywhere the river runs (w).
uniform vec4 river_riffle_where = vec4(0.7, 0.5, 40.0, 0.3);
// Eddies by the banks (inside a bend, where the river widens, in patches):
// strength, how far the current turns back there (1 still, 2 back at full),
// the swirl's size (m) and strength.
uniform vec4 river_eddy = vec4(1.0, 1.4, 5.0, 0.3);
// Foam: flecks (x), their size (y, m), how much gathers at the banks, the
// bend's outside and in eddies (z), and the lines drawn out down the flow (w).
uniform vec4 river_foam = vec4(0.7, 0.35, 1.0, 1.0);
// The bed seen through the water: its pattern (x), how far the ripples bend
// it (y, m of shift per unit slope per m of depth), the sun's caustics on it
// (z) and their size (w, m).
uniform vec4 river_bed = vec4(1.0, 0.5, 1.0, 1.8);
// (Tuning: 1 the bend's outside (red) and inside (green), 2 the eddies, 3
// the riffles, 4 the current's speed, 5 the foam; 0 off.)
uniform int river_live_debug = 0;
// --- The rush (--river-look=rush; on with the profile's paint `river_rush`):
// the river drawn as the falls are (waterfall_volume.gdshader `streak_x`,
// `detail` and its streak tone), laid flat: white streaks of varied width,
// short and broken, carried down the flow, wandering, over an aerated pale
// body; matte where white (no mirror, no glints). Strongest where the river's
// level falls fast, easing to clear water where it runs level (a lake's
// approach) and none on still water. 0 none.
uniform float river_rush = 0.0;
uniform bool bank_study = false;
uniform bool river_study = false;
// The streaks' sizes (m): across and along the flow, the broad ones (x, y)
// and the fine ones (z, w); the tone's are four times the broad.
uniform vec4 river_rush_size = vec4(0.95, 10.0, 0.34, 4.0);
// The level's fall (m a m) where the rush starts and where it is full, the
// share every running stretch keeps (z), and how much white at full (w).
uniform vec4 river_rush_grade = vec4(0.02, 0.09, 0.15, 1.0);
// The drawn motion (times the current, as river_flow_look), the copies' life
// (s), how far the streaks wander across (m) and over what (m along).
uniform vec4 river_rush_flow = vec4(2.2, 2.6, 1.4, 16.0);

// The field's greens (linear): the calm field's (ground_look), a meadow's
// lusher, brighter turf, the tundra over the high ground.
const vec3 GREEN = vec3(0.1296, 0.3563, 0.1597);
const vec3 SUNLIT = vec3(0.2012, 0.4365, 0.1964);
const vec3 DEEP = vec3(0.1004, 0.2565, 0.1318);
const vec3 DRY = vec3(0.2350, 0.3800, 0.1250);
const vec3 MEADOW = vec3(0.2050, 0.4500, 0.1300);
const vec3 TUNDRA = vec3(0.2050, 0.2300, 0.1300);
const vec3 OLIVE = vec3(0.2300, 0.2600, 0.1200);
const vec3 ROCK = vec3(0.180, 0.165, 0.150);
const vec3 ROCK_PALE = vec3(0.330, 0.310, 0.285);
const vec3 SAND = vec3(0.600, 0.500, 0.330);
const vec3 SAND_WET = vec3(0.310, 0.265, 0.190);
const vec3 SEABED = vec3(0.180, 0.200, 0.150);
const vec3 SNOW = vec3(0.860, 0.890, 0.950);

// The river computes its own highlights in fragment(). The custom
// terrain light bypasses SPECULAR, so mask its land normals explicitly.
varying float land_specular_share;
varying vec3 world_position;
varying vec3 world_normal;
uniform bool crag_vertex_ao = false;
varying vec4 land_colour;
// The land's carve (land_field.gd, via land_stream's CUSTOM0): x how deep
// in a groove or a ledge's inner corner, y a buttress crest or ledge lip.
varying vec2 land_carve;
// Dry land under the sea's level (a sunk cave's sinkhole: tunnel_sites.gd
// apply_chunk marks it with a river level of its own, DRY_LOW_RIVER, far under
// the sea - 100 of every riverless vertex): painted as land, not sea bed.
varying float dry_low;
const float DRY_LOW_OVER = 26.0;
// The river (land_stream's CUSTOM1) and its flow (CUSTOM0.zw, m/s).
// Keep the signed offset for flow, and interpolate the magnitude separately.
// Two adjacent channels have opposite signs on the dry bar between them.
varying vec4 river;
varying vec2 river_flow;
// The channel's frame (CUSTOM2, river_live only).
varying vec4 river_frame;
// The land's shape (land_stream _shape, CUSTOM3): how proud (over 0.5) or
// sunk each vertex stands at 4, 14 and 40 m; a 1 where it was made.
varying vec4 land_shape;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// The vertex colour is sRGB; its alpha the meadow.
	land_colour = crag_vertex_ao ? COLOR : vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a);
	land_carve = CUSTOM0.xy;
	dry_low = 1.0 - smoothstep(sea_y - 300.0, sea_y - 200.0, CUSTOM1.z);
	river = vec4(CUSTOM1.xyz, abs(CUSTOM1.x));
	river_flow = (CUSTOM0.zw * 2.0 - 1.0) * 4.0;
	river_frame = river_live > 0.5 ? CUSTOM2 : vec4(0.0);
	land_shape = CUSTOM3;
	// The river's water drawn flat at its level: the grid's bed under it
	// lifted (the land's own heights, its colliders, keep the bed).
	float r_over = CUSTOM1.z - sea_y;
	if (river_on > 0.5 && CUSTOM1.y > 0.05 && abs(CUSTOM1.x) < CUSTOM1.y + 1.0 && (r_over > river_mouth || river_mouth_blend > 0.0)) {
		// At a mouth the drawn water sinks under the sea's.
		float drawn = CUSTOM1.z - river_mouth_sink.x * river_mouth_blend * (1.0 - smoothstep(0.0, river_mouth_sink.y, r_over));
		float lift = drawn - world_position.y;
		// A lake (a still water `river_lake_w` m or more wide) lifts its whole
		// bed, however deep.
		float lift_most = CUSTOM1.y >= river_lake_w ? 1e4 : 3.0 + river_mouth_deep.y * river_mouth_blend;
		if (lift > 0.0 && lift < lift_most) {
			VERTEX.y += lift;
			world_position.y += lift;
		}
	}
}

// One ripple layer drifting along the flow: two copies, each living
// `river_cycle` s (scaled by sqrt size) and drifting `speed` m/s along
// `dir`, then jumping to a fresh spot, cross-faded half a cycle apart, so it
// never stretches (endless_sea's zs_flow_layer). Its tiles are drawn out
// along the flow by `river_streak`.
vec2 zs_river_layer(sampler2D tex, vec2 p, vec2 dir, float speed, float size, float offset, float t) {
	float cycle = max(river_cycle * sqrt(size / 3.0), 0.2);
	float c0 = t / cycle + offset;
	float c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 j0 = fract(vec2(0.3183, 0.6180) * floor(c0) + offset);
	vec2 j1 = fract(vec2(0.7071, 0.2360) * floor(c1) + offset * 1.7);
	vec2 across = vec2(-dir.y, dir.x);
	vec2 q0 = p - dir * speed * cycle * f0;
	vec2 q1 = p - dir * speed * cycle * f1;
	vec2 l0 = vec2(dot(q0, dir) / river_streak, dot(q0, across));
	vec2 l1 = vec2(dot(q1, dir) / river_streak, dot(q1, across));
	vec2 s0 = texture(tex, l0 / size + j0).xy * 2.0 - 1.0;
	vec2 s1 = texture(tex, l1 / size + j1).xy * 2.0 - 1.0;
	float w0 = 1.0 - abs(2.0 * f0 - 1.0);
	float w1 = 1.0 - w0;
	vec2 s = (s0 * w0 + s1 * w1) * inversesqrt(w0 * w0 + w1 * w1);
	// Back from the flow's frame to the world's (the streak's squeeze too).
	return dir * s.x / river_streak + across * s.y;
}

// The wind's cat's paws at `p` (0..1) for a windiness `windy` (0..1):
// patches of ruffle carried downwind on the air's travel (zs_wind_offset, a
// rigid slide as the heading wanders), forming and dying slowly as they go,
// more of the water covered the windier it is.
float zs_paw_mask(vec2 p, float windy) {
	vec2 l = (p - zs_wind_offset) / river_paws.y;
	float n = ep_noise(l) * 0.62 + ep_noise(l * 2.7 + vec2(5.3, 1.7)) * 0.38;
	float s = 0.5 + 0.5 * sin(zs_motion_time * 0.07);
	n += (mix(ep_noise(l * 0.5 + vec2(3.1, 7.7)), ep_noise(l * 0.5 + vec2(11.4, 2.9)), s) - 0.5) * 0.3;
	float lo = mix(river_paw_ripple.w + 0.2, river_paw_ripple.w, windy);
	return smoothstep(lo, lo + 0.12, n) * smoothstep(0.0, 0.25, windy);
}

// A paw's ripples: two tiles of the chop map riding the air's travel.
vec2 zs_paw_ripple(sampler2D tex, vec2 p, float fp) {
	vec2 q = p - zs_wind_offset * river_paw_ripple.z;
	float k0 = 1.0 - smoothstep(river_paw_ripple.x * 0.04, river_paw_ripple.x * 0.22, fp);
	float k1 = 1.0 - smoothstep(river_paw_ripple.y * 0.04, river_paw_ripple.y * 0.22, fp);
	vec2 s = vec2(0.0);
	if (k0 > 0.0) s += (texture(tex, q / river_paw_ripple.x).xy * 2.0 - 1.0) * k0;
	if (k1 > 0.0) s += (texture(tex, (q + vec2(7.3, 2.1)) / river_paw_ripple.y).xy * 2.0 - 1.0) * k1 * 0.7;
	return s;
}

// --- The live river (river_live 1) ----------------------------------------
// A flow map: the map `tex` (tiles `size` m) carried by the local current
// `vel` (m/s, varying from pixel to pixel, so the pattern shears and curls),
// two copies each living a cycle and cross-faded half a cycle apart; `phase`
// staggers the copies over the river. Its slopes (a normal map's xy).
// Shape slopes along the current. Keep the sample coordinates in world
// space so a small bend cannot rotate the whole map around the world origin.
mat2 zs_flow_stretch(vec2 vel) {
	float v = length(vel);
	if (river_stretch.x <= 0.0 || v < 1e-3) return mat2(1.0);
	vec2 a = vel / v;
	float k = 1.0 - 1.0 / (1.0 + river_stretch.x * smoothstep(0.05, river_stretch.y, v));
	return mat2(1.0) - k * outerProduct(a, a);
}

vec2 zs_live_flow(sampler2D tex, vec2 p, vec2 vel, float size, float phase, float t, vec2 dx, vec2 dy) {
	float cycle = max(river_live_cycle.x * pow(size / 3.0, 0.3), 0.25);
	float c0 = t / cycle + phase;
	float c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 j0 = fract(vec2(0.3183, 0.6180) * floor(c0));
	vec2 j1 = fract(vec2(0.7071, 0.2360) * floor(c1));
	vec2 q0 = p - vel * cycle * (f0 - 0.5);
	vec2 q1 = p - vel * cycle * (f1 - 0.5);
	mat2 m = zs_flow_stretch(vel);
	vec2 s0 = textureGrad(tex, q0 / size + j0, dx / size, dy / size).xy * 2.0 - 1.0;
	vec2 s1 = textureGrad(tex, q1 / size + j1, dx / size, dy / size).xy * 2.0 - 1.0;
	float w0 = 0.5 - 0.5 * cos(6.283185 * f0);
	float w1 = 1.0 - w0;
	return m * (s0 * w0 + s1 * w1) * inversesqrt(w0 * w0 + w1 * w1);
}

// The same through an FFT cascade's slopes (layer 3 + c), its tile shrunk
// to `share` of the sea's (the slopes steepen as it shrinks).
vec2 zs_live_fft(int c, vec2 p, vec2 vel, float share, float phase, float t, vec2 dx, vec2 dy) {
	float size = river_fft_sizes[c] * share;
	float cycle = max(river_live_cycle.x * pow(size / 3.0, 0.3), 0.25);
	float c0 = t / cycle + phase;
	float c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 j0 = fract(vec2(0.3183, 0.6180) * floor(c0));
	vec2 j1 = fract(vec2(0.7071, 0.2360) * floor(c1));
	vec2 q0 = p - vel * cycle * (f0 - 0.5);
	vec2 q1 = p - vel * cycle * (f1 - 0.5);
	float layer = float(c + 3);
	mat2 m = zs_flow_stretch(vel);
	vec2 s0 = textureGrad(river_fft_maps, vec3(q0 / size + j0, layer), dx / size, dy / size).xy;
	vec2 s1 = textureGrad(river_fft_maps, vec3(q1 / size + j1, layer), dx / size, dy / size).xy;
	float w0 = 0.5 - 0.5 * cos(6.283185 * f0);
	float w1 = 1.0 - w0;
	return m * (s0 * w0 + s1 * w1) * inversesqrt(w0 * w0 + w1 * w1) / share;
}

// The height map (features `size` m) carried by the current as above, each
// copy cut to flecks above `cut`: foam drifting with the water, fading in
// and out with its copies.
float zs_live_flecks(vec2 p, vec2 vel, float size, float cut, float phase, float t, vec2 dx, vec2 dy) {
	float cycle = max(river_live_cycle.x * 1.6, 0.25);
	float c0 = t / cycle + phase;
	float c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 j0 = fract(vec2(0.4142, 0.7320) * floor(c0));
	vec2 j1 = fract(vec2(0.1618, 0.5772) * floor(c1));
	float sc = 1.0 / (size * 16.0);
	vec2 q0 = p - vel * cycle * (f0 - 0.5);
	vec2 q1 = p - vel * cycle * (f1 - 0.5);
	float aa = clamp(length(dx) * sc * 8.0, 0.0, 0.3);
	// Fine flecks gathered into rafts five times their size, with holes.
	float h0 = textureGrad(river_live_height, q0 * sc + j0, dx * sc, dy * sc).r;
	float h1 = textureGrad(river_live_height, q1 * sc + j1, dx * sc, dy * sc).r;
	float b0 = textureGrad(river_live_height, q0 * sc * 0.2 + j0.yx, dx * sc * 0.2, dy * sc * 0.2).r;
	float b1 = textureGrad(river_live_height, q1 * sc * 0.2 + j1.yx, dx * sc * 0.2, dy * sc * 0.2).r;
	float w0 = 1.0 - abs(2.0 * f0 - 1.0);
	// A lace: the height's mid line (a net of thin curling lines), thicker
	// where the rafts gather, and solid in the rafts' hearts.
	float l0 = 1.0 - abs(2.0 * h0 - 1.0) + (b0 - 0.5) * 0.6;
	float l1 = 1.0 - abs(2.0 * h1 - 1.0) + (b1 - 0.5) * 0.6;
	float m0 = smoothstep(cut, cut + 0.1 + aa, l0);
	float m1 = smoothstep(cut, cut + 0.1 + aa, l1);
	return m0 * w0 + m1 * (1.0 - w0);
}

// The rush's streaks (river_rush), one copy: the falls' `streak_x` and
// `detail` laid flat. Across the flow is the channel's own signed distance
// (`across`, m: the streaks follow every bend exactly); along it the noise
// steps through its lattice by the world point over a size several times the
// width (no frame turned about the world's origin), so each streak is drawn
// out and broken down the flow. `q` is the copy's point carried by the
// current. x the streak field (mean 0.5), y the fine streaks for the tone.
vec2 zs_rush_copy(vec2 q, float across, vec2 j, vec3 keep) {
	const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 qt = TURN * q;
	// The wander across (streak_x): a slow noise carried with the water.
	float xw = across + river_rush_flow.z * (ZS_EP_T(qt / river_rush_flow.w + j * 37.0) - 0.5) * 2.0;
	vec4 s = river_rush_size;
	float b = ZS_EP_T(vec2(xw / s.x, 0.0) + qt / s.y + j * 53.0);
	float f = 0.5;
	// The aerated grain (the falls' `c`): hair-fine threads, near only.
	float c = 0.5;
	if (keep.y > 0.0) {
		f = ZS_EP_T(vec2(xw / s.z + 5.0, 0.0) + qt / s.w + j * 71.0);
		c = ZS_EP_T(vec2(xw / (s.z * 0.35) + 2.0, 0.0) + qt / (s.w * 0.35) + j * 13.0);
	}
	float tn = ZS_EP_T(vec2(xw / (s.x * 4.0) + 9.0, 0.0) + qt / (s.y * 3.0) + j * 19.0);
	// Far off the finer parts fade to their mean (no shimmer, no hatching).
	b = mix(0.5, b, keep.x);
	f = mix(0.5, f, keep.y);
	c = mix(0.5, c, keep.y);
	tn = mix(0.5, tn, keep.z);
	return vec2(0.5 + (tn - 0.5) * 0.6 + (b - 0.5) * 0.6 + (f - 0.5) * 0.5, f * 0.5 + c * 0.5);
}

// Two copies carried down the current at `vel` (m/s), each for
// river_rush_flow.y s and then a fresh one, cross-faded half a life apart
// (as zs_live_flow) with the contrast held through the fade.
vec2 zs_river_rush(vec2 p, float across, vec2 vel, float t, float phase, vec3 keep) {
	float cyc = river_rush_flow.y;
	float c0 = t / cyc + phase;
	float c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 j0 = fract(vec2(0.3183, 0.6180) * floor(c0));
	vec2 j1 = fract(vec2(0.7071, 0.2360) * floor(c1));
	vec2 g0 = zs_rush_copy(p - vel * cyc * (f0 - 0.5), across, j0, keep);
	vec2 g1 = zs_rush_copy(p - vel * cyc * (f1 - 0.5), across, j1, keep);
	float w0 = 1.0 - abs(2.0 * f0 - 1.0);
	float w1 = 1.0 - w0;
	float norm = inversesqrt(w0 * w0 + w1 * w1);
	return vec2(0.5 + ((g0.x - 0.5) * w0 + (g1.x - 0.5) * w1) * norm, 0.5 + ((g0.y - 0.5) * w0 + (g1.y - 0.5) * w1) * norm);
}

// Standing waves held in place: trains of crests across the flow `t`,
// `lam` m apart, in patches drawn out across it, their crests wavering.
// Each of the four nearest cells turns its frame to the flow about its own
// middle and the four are blended, so the frame follows the river's bends
// (turning the world about a far origin would swing it); their trains share
// the wavelength, so the blend only swells and dims them. Returns the
// slope (a crest's steepest about 1); `crest` its height (0..1, 0.5 mean).
vec2 zs_live_riffle(vec2 p, vec2 t, float lam, vec2 dx, vec2 dy, float time, out float crest) {
	const float C = 18.0;
	const float WIDE = 3.0;
	vec2 a = vec2(-t.y, t.x);
	vec2 g = p / C - 0.5;
	vec2 base = floor(g);
	vec2 f = fract(g);
	f = f * f * (3.0 - 2.0 * f);
	vec2 s = vec2(0.0);
	float h = 0.0;
	float ww = 0.0;
	// The patches: about two crests along, WIDE times that across.
	vec2 sc = vec2(1.0 / (lam * 2.0), 1.0 / (lam * 2.0 * WIDE)) / 16.0;
	vec2 gx = vec2(dot(dx, t), dot(dx, a)) * sc;
	vec2 gy = vec2(dot(dy, t), dot(dy, a)) * sc;
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k & 1), float(k >> 1));
		vec2 cell = base + o;
		float w = mix(1.0 - f.x, f.x, o.x) * mix(1.0 - f.y, f.y, o.y);
		vec2 d = p - (cell + 0.5) * C;
		vec2 jit = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
		vec2 l = vec2(dot(d, t), dot(d, a));
		vec2 uv = l * sc + jit;
		float env = smoothstep(0.35, 0.8, textureGrad(river_live_height, uv, gx, gy).r);
		float warp = textureGrad(river_live_height, uv * 2.3 + 0.37, gx * 2.3, gy * 2.3).r;
		float ph = 6.2832 * (l.x / lam + warp * 0.8);
		// Keep a standing wave over the bed. Shorter crests pass through
		// it, oblique to the current, with a tighter lip and a wide trough.
		float skew = (jit.x - 0.5) * 0.62;
		float travel = ph * 1.63 + l.y * skew * (6.2832 / lam) - time * (3.8 + 1.9 * jit.y);
		float peak = cos(travel);
		float moving = sin(travel) * (1.0 + 0.57 * peak);
		s -= (t * (0.49 * sin(ph)) + (t + a * skew) * (0.59 * moving)) * env * w;
		h += (0.56 * cos(ph) + 0.44 * peak) * env * w * 0.5;
		ww += w * w;
	}
	float norm = inversesqrt(max(ww, 1e-4));
	crest = 0.5 + h * norm;
	return s * norm;
}

// The current's grain at a point, drawn out down the flow by averaging the
// noise along it (no frame turned about the world's origin, so it holds
// round bends and far out): x the streaky field (0..1, mean 0.5), y it
// broken up finer, for foam.
vec2 zs_river_grain(vec2 q, vec2 dir) {
	// (The noise's lattice turned off the world's axes, so its cells don't
	// line up into blocks.)
	const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float s = river_foam_size.x;
	vec2 qa = TURN * q / s;
	vec2 da = TURN * dir;
	float a = 0.0;
	for (int k = 0; k < 6; k++) a += ZS_EP_T(qa + da * (float(k) - 2.5));
	a = clamp(0.5 + (a / 6.0 - 0.5) * 2.1, 0.0, 1.0);
	vec2 qf = TURN * (q / river_foam_size.y);
	float f = ZS_EP_T(qf + vec2(17.3, 4.1)) * 0.6 + ZS_EP_T(qf * 2.7 + vec2(3.9, 8.2)) * 0.4;
	return vec2(a, a * 0.7 + f * 0.3);
}

// White water and streak lines riding down the flow: two copies of the
// grain, each drifting `vspd` m/s for `river_foam_size.z` s then jumping to
// a fresh spot, cross-faded half a cycle apart (as the ripples), so foam
// forms, rides down and breaks up. `th` is the grain over which it is foam
// (lower: more). Returns (foam 0..1, streak lines 0..1, slicks 0..1).
vec3 zs_river_foam(vec2 p, vec2 dir, float vspd, float t, float th, float fp) {
	float cyc = river_foam_size.z;
	float c0 = t / cyc, c1 = c0 + 0.5;
	float f0 = fract(c0), f1 = fract(c1);
	vec2 q0 = p - dir * vspd * cyc * f0 + vec2(13.7, 5.3) * floor(c0);
	vec2 q1 = p - dir * vspd * cyc * f1 + vec2(7.1, 11.9) * floor(c1) + 40.0;
	vec2 g0 = zs_river_grain(q0, dir);
	vec2 g1 = zs_river_grain(q1, dir);
	float w0 = 1.0 - abs(2.0 * f0 - 1.0);
	float soft = 0.08 + fp / river_foam_size.x * 0.3;
	// Thin at its edges, thick in its cores.
	float a0 = smoothstep(th - soft, th + soft, g0.y) * mix(0.45, 1.0, smoothstep(th, th + 0.18, g0.y));
	float a1 = smoothstep(th - soft, th + soft, g1.y) * mix(0.45, 1.0, smoothstep(th, th + 0.18, g1.y));
	float foam = mix(a1, a0, w0);
	float lw = 0.04;
	float lines = mix(1.0 - smoothstep(0.0, lw, abs(g1.x - 0.66)), 1.0 - smoothstep(0.0, lw, abs(g0.x - 0.66)), w0);
	lines *= 1.0 - smoothstep(0.12, 0.5, fp);
	// Far off, its share of the water as a soft whitening, no grain.
	float far = smoothstep(river_foam_size.x * 0.5, river_foam_size.x * 2.5, fp);
	foam = mix(foam, smoothstep(0.78, 0.3, th) * 0.75, far);
	// Slicks: broad bands down the current (river_slick m across, ~6x that
	// long), drifting on a slower cycle, which read from the air where the
	// grain is gone.
	const mat2 TURN = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6));
	float scyc = cyc * 3.0;
	float e0 = t / scyc, e1 = e0 + 0.5;
	float h0 = fract(e0), h1 = fract(e1);
	vec2 da = TURN * dir;
	vec2 r0 = TURN * (p - dir * vspd * scyc * h0 + vec2(29.3, 3.1) * floor(e0)) / river_slick.x;
	vec2 r1 = TURN * (p - dir * vspd * scyc * h1 + vec2(5.9, 23.7) * floor(e1) + 90.0) / river_slick.x;
	float s0 = 0.0, s1 = 0.0;
	for (int k = 0; k < 4; k++) {
		s0 += ZS_EP_T(r0 + da * (float(k) - 1.5) * 1.6);
		s1 += ZS_EP_T(r1 + da * (float(k) - 1.5) * 1.6);
	}
	float v0 = 1.0 - abs(2.0 * h0 - 1.0);
	float slick = clamp(0.5 + (mix(s1, s0, v0) * 0.25 - 0.5) * 2.4, 0.0, 1.0);
	slick = mix(slick, 0.5, smoothstep(river_slick.x * 0.25, river_slick.x * 0.8, fp));
	return vec3(foam, lines * (1.0 - far), slick);
}

// Noise at `scale` m round its mean (-0.5..0.5), faded to the mean where a
// pixel's footprint `fp` (m) grows past a share of the scale.
float zs_fade(vec2 p, float scale, float fp) {
	float keep = 1.0 - smoothstep(scale * 0.18, scale * 0.6, fp);
	if (keep <= 0.0) return 0.0;
	return (zs_tnoise(p / scale) - 0.5) * keep;
}

// Two channels share a surface at the end of a gravel bar. The mesh
// stores only the stronger current, so mark the mixing reach by its head
// and tail. Let it widen downstream, then dissolve back into the pool.
float zs_braid_join(vec2 p, vec2 head, vec2 tail) {
	vec2 run = tail - head;
	float u = dot(p - head, run) / dot(run, run);
	vec2 offset = p - head - run * clamp(u, 0.0, 1.0);
	float width = mix(8.0, 23.0, smoothstep(0.0, 0.85, u));
	return (1.0 - smoothstep(0.0, width*width, dot(offset,offset)))
		* (1.0 - smoothstep(0.48, 1.0, u));
}

// Follow the local tangent in overlapping patches, keeping the centre
// of rotation close as the current turns. Long folds of silt carry finer
// ribbons at a slightly different speed. Both move along the channel.
vec2 zs_braid_drift(vec2 p, vec2 dir, float time, float fp) {
	vec2 g = p / 22.0;
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(g));
	vec2 side = vec2(-dir.y,dir.x);
	vec2 drift = vec2(0.0);
	float ww = 0.0;
	float fine = 1.0 - smoothstep(0.22, 0.98, fp);
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k & 1), float(k >> 1));
		vec2 cell = floor(g) + o;
		vec2 w = mix(1.0 - f, f, o);
		float weight = w.x * w.y;
		vec2 d = p - cell * 22.0;
		vec2 uv = vec2(dot(d,dir), dot(d,side));
		vec2 shift = cell * vec2(19.7,27.3);
		// Small transverse deflections stop threads drawing parallel rails.
		vec2 crossflow = mat2(vec2(0.8,0.6), vec2(-0.6,0.8)) * (uv - vec2(time*2.47,0.0));
		uv.y += 2.4 * zs_fade(crossflow + shift, 4.3, fp)
			+ 0.86 * zs_fade(crossflow - shift, 1.32, fp);
		float fold = zs_tnoise(shift + (uv - vec2(2.65*time,0.0)) / vec2(15.5,2.35)) - 0.5;
		float thread = zs_tnoise(shift.yx + (uv - vec2(3.14*time,0.0)) / vec2(4.8,0.56)) - 0.5;
		drift += weight * vec2(fold, thread * fine);
		ww += weight * weight;
	}
	return drift * inversesqrt(ww);
}

// zs_fade's grain from gradient noise (quintic, a hash free of sin's
// precision on big coordinates): no flat spot at the lattice's points, so no
// cells show; scaled to about zs_fade's spread.
vec2 gn_dir(vec2 i) {
	vec3 p3 = fract(vec3(i.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	float a = fract((p3.x + p3.y) * p3.z) * 6.2831853;
	return vec2(cos(a), sin(a));
}
float gn_fade(vec2 p, float scale, float fp) {
	float keep = 1.0 - smoothstep(scale * 0.18, scale * 0.6, fp);
	if (keep <= 0.0) return 0.0;
	vec2 q = p / scale;
	vec2 i = floor(q), f = fract(q);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(gn_dir(i), f);
	float b = dot(gn_dir(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(gn_dir(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(gn_dir(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.75 * keep;
}

// The same as a patch with a defined edge (-0.5 or 0.5 either side), the
// edge widening to a blur as the pixel grows, faded to its mean far off.
float zs_patch(vec2 p, float scale, float fp) {
	float keep = 1.0 - smoothstep(scale * 0.18, scale * 0.6, fp);
	if (keep <= 0.0) return 0.0;
	float w = 0.07 + fp / scale * 1.2;
	return (smoothstep(0.5 - w, 0.5 + w, zs_tnoise(p / scale)) - 0.5) * keep;
}

// A point turned and shifted for the carpet grain's two lattices, so no
// grid lines up with the world's axes.
// The bank's shingle as a height (0..~1.6): pebbles and, sparser, cobbles.
// The bank's dirt as a height (0..1): crumbled clods, creased between.
// (By the world point, not the sheared plan: the bank's side is steep, and
// the plan's noise ran down it in zigzag stripes.)
float zs_bank_clods(vec3 q) {
	return abs(er_tnoise(q / 0.34) * 2.0 - 1.0) * 0.6 + abs(er_tnoise(q / 0.11 + 3.7) * 2.0 - 1.0) * 0.4;
}

vec2 turned_speck(vec2 p, int k) {
	return k == 0 ? mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p + vec2(13.1, 7.7)
		: mat2(vec2(0.28, -0.96), vec2(0.96, 0.28)) * p + vec2(3.3, 51.9);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// `c` toward `hue`'s direction at its own light, by `hue`'s luma
// (carpet_hue, rock_hue; 0: `c` as it is).
vec3 hued(vec3 c, vec3 hue) {
	float amount = clamp(luma(hue), 0.0, 1.0);
	if (amount <= 0.0001) return c;
	return mix(c, hue / amount * luma(c), amount);
}

// The Peak's paint at `p`: x the zone (1 inside the bounding circle, easing
// to 0 over its last 600 m), y the valley floor's ice, z its scree, w how
// far across the floor (0 the middle, 1 its edge). All 0 with no Peak.
vec4 peak_paint(vec3 p) {
	if (peak_zone.w < 0.5) return vec4(0.0);
	float zone = 1.0 - smoothstep(peak_zone.z - 600.0, peak_zone.z, distance(p.xz, peak_zone.xy));
	if (zone <= 0.0) return vec4(0.0);
	vec2 rel = p.xz - peak_frame.xy;
	vec2 f = peak_frame.zw;
	float a = dot(rel, f);
	float v = dot(rel, vec2(-f.y, f.x));
	// The valley's middle and the floor's half-width (PeakMassif._valley).
	float t = clamp((a - peak_bend.z) / (peak_bend.w - peak_bend.z), 0.0, 1.0);
	float mid = peak_bend.x * sin(PI * peak_bend.y * t) * smoothstep(0.0, 0.25, t);
	float half_w = peak_half.x;
	if (a > peak_stretch.y && a < peak_stretch.z) {
		half_w = mix(peak_half.x, peak_half.y, smoothstep(0.0, 0.3, (a - peak_stretch.y) / (peak_stretch.z - peak_stretch.y)));
	} else if (a >= peak_stretch.z) {
		half_w = mix(peak_half.z, peak_half.w, clamp((a - peak_stretch.z) / (peak_stretch.w - peak_stretch.z), 0.0, 1.0));
	}
	float across = abs(v - mid) / half_w;
	// The floor, with a ragged edge up the valley's sides.
#ifdef ZS_LAND_OLD
	float rag = (zs_noise(p.xz / 37.0) - 0.5) * 0.16 + (zs_noise(p.xz / 9.0) - 0.5) * 0.06;
	float floor_on = 1.0 - smoothstep(0.92, 1.06, across + rag);
#endif
	// The icefall and the glacier hold ice, down to the toe; the boulder
	// field between them is scree.
	float icefall = smoothstep(peak_stretch.x - 60.0, peak_stretch.x + 20.0, a) * (1.0 - smoothstep(peak_stretch.y - 20.0, peak_stretch.y + 60.0, a));
	float glacier = smoothstep(peak_stretch.z - 80.0, peak_stretch.z + 160.0, a) * (1.0 - smoothstep(peak_stretch.w - 200.0, peak_stretch.w + 60.0, a));
	bool in_gorge = peak_rock_count > 1 && p.x > peak_rock_box.x && p.z > peak_rock_box.y && p.x < peak_rock_box.z && p.z < peak_rock_box.w;
#ifndef ZS_LAND_OLD
	// (The rag only where the ice or the gorge's scree reads it.)
	float rag = 0.0;
	float floor_on = 0.0;
	if (icefall + glacier > 0.0 || in_gorge) {
		rag = (zs_noise(p.xz / 37.0) - 0.5) * 0.16 + (zs_noise(p.xz / 9.0) - 0.5) * 0.06;
		floor_on = 1.0 - smoothstep(0.92, 1.06, across + rag);
	}
#endif
	// The rock gorge's floor is bare: scree by its line, with the same rag.
	float scree = 0.0;
	if (in_gorge) {
		float best = 1e9;
		for (int i = 0; i < peak_rock_count - 1; i++) {
			vec2 s0 = peak_rock_line[i].xy;
			vec2 e = peak_rock_line[i + 1].xy - s0;
			float h = clamp(dot(p.xz - s0, e) / max(dot(e, e), 0.001), 0.0, 1.0);
			float d = distance(p.xz, s0 + e * h) / mix(peak_rock_line[i].z, peak_rock_line[i + 1].z, h);
			best = min(best, d);
		}
		scree = 1.0 - smoothstep(0.95, 1.2, best + rag * 2.0);
	}
	return vec4(zone, (icefall + glacier) * floor_on * zone, scree * zone, across);
}

// How much of the cirque's rim (PeakMassif._cirq) stands at `p`: 1 on the
// rim's line, 0 past its half-width inside and past its crest outside, none on the head's side or in the gap
// the strip runs out through.
float peak_rim(vec3 p) {
	if (peak_zone.w < 0.5 || peak_cirque_strip.w < 0.5) return 0.0;
	vec2 rel = p.xz - peak_frame.xy;
	vec2 f = peak_frame.zw;
	float a = dot(rel, f);
	float v = dot(rel, vec2(-f.y, f.x));
	float rho = length(vec2(a, v));
	if (rho > peak_cirque.x * 1.6) return 0.0;
	float phi = atan(v, a);
	float rr = peak_cirque.x * (1.0 + peak_cirque_lobes.x * sin(2.0 * phi + peak_cirque.y)
		+ peak_cirque_lobes.y * sin(3.0 * phi + peak_cirque.z) + peak_cirque_lobes.z * sin(5.0 * phi + peak_cirque.w));
	float s = rho / rr;
	float hd = smoothstep(0.25, 0.75, a / max(rho, 1.0));
	float lane = 1.0 - smoothstep(peak_cirque_strip.y, peak_cirque_strip.z, abs(a - peak_cirque_strip.x));
	// Inside, out to the rim's foot; outside, only its crest (the cirque
	// blends out to the falls from 1.08, which keep the massif's paint).
	float bump = s < 1.0 ? max(1.0 - (1.0 - s) / (peak_cirque_lobes.w * 1.3), 0.0) : 1.0 - smoothstep(1.02, 1.09, s);
	return smoothstep(0.0, 0.5, bump) * (1.0 - hd) * (1.0 - lane);
}

#include "res://shaders/narrows_limestone.gdshaderinc"
#include "res://shaders/peak_ice.gdshaderinc"
#include "res://shaders/peak_snow.gdshaderinc"

// zs_fade on a noise whose cells agree at their borders (peak_noise).
float peak_fade(vec2 p, float scale, float fp) {
	float keep = 1.0 - smoothstep(scale * 0.18, scale * 0.6, fp);
	if (keep <= 0.0) return 0.0;
	return (peak_noise(p / scale) - 0.5) * keep;
}

#ifdef ZS_SEABED_CHEAP
// The bed deeper than this under the sea's level (m) is painted plain, its
// full paint skipped: under the sea's own colour it is the sand's SEABED
// tone anyway, and the whole sea floor to the horizon was shaded in full
// under the clear water (the island city on the M5 Air: half its frame).
uniform float seabed_cut = 12.0;
#endif
// Reflected silhouette of the islet. Each entry is a measured root,
// height above the lake and tree height. No second scene render.
uniform vec4 hidden_spruce[26];
uniform int hidden_count = 0;
float hidden_mirror(vec3 ray, vec2 at) {
	vec2 offset = vec2(9930.0,4350.0) - at;
	vec2 dir = ray.xz / max(0.001,length(ray.xz));
	vec2 side = vec2(-dir.y,dir.x);
	float travel = dot(offset,dir);
	float across = dot(offset,side);
	float gradient = ray.y / max(0.001,length(ray.xz));
	if (travel < 0.0 || abs(across) > 75.0 || (travel-74.0)*gradient > 56.0) return 0.0;
	// Project the low grass dome and test crowns only inside the island's angle.
	vec2 axes = vec2(72.0,53.0);
	vec2 path = dir/axes;
	float foot = clamp(dot(offset/axes,path)/dot(path,path),0.0,travel+22.0);
	float dist = length((offset-foot*dir)/axes);
	float mound = (1.0-smoothstep(0.02,1.0,dist))*13.0;
	float cover = (1.0-smoothstep(mound-1.5,mound+1.5,foot*gradient))*(1.0-smoothstep(0.94,1.02,dist));
	for (int i=0; i<hidden_count; i++) {
		vec4 tree = hidden_spruce[i];
		vec2 d = tree.xy-at;
		float h = (dot(d,dir)*gradient-tree.z)/tree.w;
		float width = tree.w*0.166*(1.0-smoothstep(0.17,1.03,h))*(0.90+0.10*cos(44.0*h));
		float feather = 0.24 + 0.003*travel;
		float needle = abs(dot(d,side));
		float crown = 1.0-smoothstep(width-feather,width+feather,needle);
		cover = max(cover,crown*smoothstep(-0.08,0.20,h)*(1.0-smoothstep(0.96,1.02,h)));
	}
	return cover;
}

void fragment() {
	vec3 p = world_position;
#ifdef ZS_SEABED_CHEAP
	if (p.y < sea_y - seabed_cut) {
		ALBEDO = SEABED;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
#endif
	// The paint's tones: this spot's regions' in a world of regions, else the material's.
	vec3 rp_tone_top = carpet_tone_top;
	vec3 rp_tone_low = carpet_tone_low;
	vec3 rp_under_tone = carpet_under_tone;
	vec3 rp_hue = carpet_hue;
	vec3 rp_silver = grass_silver_colour;
	vec3 rp_swell = grass_swell;
	if (zs_region_paints()) {
		vec4 rw = zs_region_at(p.xz);
		rp_tone_top = zs_region_mix3(rw, carpet_tone_top_r);
		rp_tone_low = zs_region_mix3(rw, carpet_tone_low_r);
		rp_under_tone = zs_region_mix3(rw, carpet_under_tone_r);
		rp_hue = zs_region_mix3(rw, carpet_hue_r);
		rp_silver = zs_region_mix3(rw, grass_silver_colour_r);
		rp_swell = zs_region_mix3(rw, grass_swell_r);
	}
	// The wind by place (wind_field): windy grass rolls, calm grass stands.
	// (Read once here for the whole pixel: zs_wind_here.)
	vec2 wind_h = zs_wind_here(p.xz);
	if (rp_swell.x > 0.0) rp_swell.x *= zs_wind_swell_here(wind_h);
	vec3 n = normalize(world_normal);
	if (!FRONT_FACING) n = -n;
	// A pixel's footprint on the ground (m): between its short and long
	// sides, so ground seen low keeps some detail along the view rather
	// than smearing (the long side alone), without shimmering (the short).
	float fp_x = length(dFdx(p.xz));
	float fp_y = length(dFdy(p.xz));
	float fp = mix(min(fp_x, fp_y), max(fp_x, fp_y), 0.4);
	// Steep ground: the paint's xz noise would stretch down a wall, so it
	// samples a point sheared by height (gxz), and a pixel's size is its 3D one.
	float fp3 = er_footprint(p);
	vec3 face_cross = cross(dFdx(p), dFdy(p));
	float shear = old_rock ? 0.0 : smoothstep(0.93, 0.55, n.y);
	// (The Peak's paint share, here for the shear below.)
	vec4 pk = peak_paint(p);
	// Sheared by the height over the sea, not the world's y: where the slope
	// turns (a bank's lip) the shear changes across a triangle, and the point
	// moves by that change times the height, so at y -37 the noise raced past
	// in zigzag stripes along the triangles. The sea is the low land's level.
	float sheared_y = p.y - sea_y;
	// On the Peak that level is hundreds of metres down: ground lying back, its
	// normal turning by a hair, moved the paint's noise metres at a time, in
	// swirling contours. There the shear folds to a height in PEAK_SHEAR's reach.
	if (peak_zone.w > 0.5) {
		float pk_near = 1.0 - smoothstep(peak_zone.z - 600.0, peak_zone.z, distance(p.xz, peak_zone.xy));
		sheared_y = mix(sheared_y, abs(fract(sheared_y / PEAK_SHEAR) - 0.5) * PEAK_SHEAR, pk_near);
	}
	// On the Peak, even folded, the point still moves up to tens of metres as
	// the shear turns with the normal, and the turf's thin patches (steep, but
	// under the rock line) wore the paint in wavy contour rings. There the
	// shear starts at the rock line: the turf keeps its plan, the rock and its
	// edge keep the shear as it was.
	shear *= 1.0 - pk.x * smoothstep(rock_up - 0.03, rock_up + 0.01, n.y);
	vec2 gxz = p.xz + shear * vec2(sheared_y * 0.8, sheared_y * 0.55);
	fp = max(fp, fp3 * shear);
	float over = max(p.y - sea_y, DRY_LOW_OVER * dry_low);
	float meadow = clamp(land_colour.a, 0.0, 1.0);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - p);
	// (The live river's map gradients, taken here in uniform control flow.)
	vec2 dpx = dFdx(p.xz);
	vec2 dpy = dFdy(p.xz);

	// --- The river: its water and banks, per pixel from the distance to its
	// line (crisp on any chunk), with a slightly ragged edge near the eye.
	float dbg_a = -1.0, dbg_b = -1.0;
	bool coastal_bands = upland_from_x > 0.0 && p.x < upland_from_x;
	float r_s = upland_from_x > 0.0 ? river.w : abs(river.x);
	float r_w = abs(river.y);
	float r_here = river_on * step(0.05, r_w);
	float r_aa = clamp(fwidth(upland_from_x > 0.0 ? river.w : river.x), 0.02, 40.0) * 0.6;
	// The water's own footprint: it lies flat, so not the bed's steep-ground
	// one (which jumps between chunks with the bed's normals).
	float r_fp = mix(min(fp_x, fp_y), max(fp_x, fp_y), 0.4);
	float r_ragged = (zs_noise(p.xz / 3.3) - 0.5) * 0.9 * (1.0 - smoothstep(0.5, 2.0, fp));
	// How far outside the water's edge (m; negative in the water).
	float r_out = r_s - r_w + r_ragged;
	// Gravel bars pinch into the stream. Never extend water up the bank or
	// shift the actual ground, and leave still lakes alone.
	float stream = river_study ? r_here * (1.0 - step(river_lake_w, r_w)) * smoothstep(0.04, 0.38, length(river_flow)) : 0.0;
	float shoal = 0.0;
	if (stream > 0.0) {
		float bar_noise = zs_tnoise(p.xz / 18.0 + 4.3) * 0.68 + zs_tnoise(p.xz / 5.4) * 0.32;
		shoal = smoothstep(0.42, 0.78, bar_noise) * stream;
		r_out += min(0.28 * r_w, 4.2) * shoal + stream * zs_fade(p.xz, 1.6, r_fp) * 0.65;
	}
	// Low gravel tongues on flowing water. Keep a continuous centre even in
	// the smallest channel and leave the physical bed and water level alone.
	float bar = 0.0;
	if (bank_study && r_here > 0.0 && abs(r_out) < 20.0) {
		float drift = trial_field(p.xz / 12.0 + 5.7) * 0.63 + trial_field(p.xz / 3.7) * 0.37;
		bar = smoothstep(0.39, 0.74, drift);
		if (!river_study) r_out += bar * min(0.21 * r_w, 2.0) * smoothstep(0.02, 0.32, length(river_flow));
	}
	// The way out of the water over the ground (toward the nearer bank), for
	// the banks in the mirror; taken here in uniform control flow.
	float r_bd = r_s - r_w;
	vec2 r_bdd = vec2(dFdx(r_bd), dFdy(r_bd));
	float r_bdet = dpx.x * dpy.y - dpx.y * dpy.x;
	vec2 r_bank_way = abs(r_bdet) > 1e-9 ? vec2(r_bdd.x * dpy.y - dpx.y * r_bdd.y, dpx.x * r_bdd.y - r_bdd.x * dpy.x) / r_bdet : vec2(0.0);
	// The level's fall (m a m) for the rush (river_rush): the level's gradient
	// over the ground, from its screen derivatives as the bank's way above.
	float r_grade = 0.0;
	if (river_rush > 0.0) {
		vec2 r_zd = vec2(dFdx(river.z), dFdy(river.z));
		vec2 r_zg = abs(r_bdet) > 1e-9 ? vec2(r_zd.x * dpy.y - dpx.y * r_zd.y, dpx.x * r_zd.y - r_zd.x * dpy.x) / r_bdet : vec2(0.0);
		r_grade = length(r_zg);
		// The Falls step is packed into a few metres of relief. A
		// triangle's slope there produces bars across the full river.
		if (upland_from_x > 0.0) {
			vec2 delta = p.xz - vec2(8385.928,3156.951);
			float reach = 1.0 - smoothstep(134.0, 228.0, length(delta));
			if (reach > 0.0) {
				float riffle = ZS_EP_T(delta / 27.0);
				r_grade = mix(r_grade, 0.018 + 0.046 * riffle, reach);
			}
		}
	}
	// (At a mouth the paint goes on under the sea's still water, giving way
	// to the bed as it sinks.)
	float r_level = mix(smoothstep(river_mouth, river_mouth + 0.3, river.z - sea_y), smoothstep(-1.6, -0.3, over), river_mouth_blend);
	float wet = r_here * r_level * (1.0 - smoothstep(-r_aa, r_aa, r_out));
	// No water up a wall: the footprint above is a plan one, so where a wall
	// stands in it (a river at a cliff's foot) its triangles, from a vertex
	// lifted to the water up to one high on the rock, were painted wet metres
	// up the face in saw-teeth. On steep ground the paint stops at the river's
	// level, in a level line where the face meets the water. (The drawn water
	// lies at its level, the vertex lift, so it is never over it. Not on gentle
	// ground: a coarse chunk's or an upland river's water lies metres over its
	// level, on its bed. Steep by the drawn normal: smooth across triangles, so
	// the line has no teeth.)
	float r_rise = p.y - river.z;
	float r_steep = 1.0 - smoothstep(river_wall.x, river_wall.y, n.y);
	wet *= 1.0 - r_steep * smoothstep(river_wall.z - 0.08, river_wall.z + 0.08, r_rise);
	// Blend the painted water out before it climbs a boulder's lower facets.
	wet *= 1.0 - stream * (1.0 - smoothstep(0.65, 0.96, n.y)) * smoothstep(0.03, 0.7, r_rise);
	land_specular_share = 1.0 - wet;
	// How far into its mouth (0 upstream, 1 at the sea's level).
	float r_mouth = r_here * river_mouth_blend * (1.0 - smoothstep(0.0, river_mouth_rise, river.z - sea_y));
	// It takes on the sea's look over twice that, so the colour turns slowly.
	float r_tint = r_here * river_mouth_blend * (1.0 - smoothstep(0.0, river_mouth_rise * 2.0, river.z - sea_y));
	// The bank's width swings along the river: a wide bar of sand and stones
	// here, the turf down to the water there; mostly at closer scales than the
	// river is wide, so its two sides seldom match (no kerb down both).
	// (endless_patch's noise, which the grass mirrors (EndlessPatch.river_bank),
	// so the tufts stop where the stones start.)
	float bank_noise = ep_noise(p.xz / 55.0 + 11.0) * 0.45 + ep_noise(p.xz / 19.0 + 5.0) * 0.55;
	float bank_w = river_bank.x * mix(0.0, 1.8, smoothstep(0.42, 0.62, bank_noise));
	bank_w = max(bank_w, mix(river_bank_rim.x, river_bank_rim.y, smoothstep(18.0, 30.0, r_w)) * mix(0.5, 1.6, zs_noise(p.xz / 4.7 + 9.0)));
	if (bank_study) bank_w *= mix(0.14, 0.89, bar);
	// Long Narrows left shore. Keep the turf boundary in sync with EndlessPatch.
	float narrows_bar = 0.0;
	if (upland_from_x > 0.0 && p.z > 4540.0 && p.z < 4694.0 - 0.25 * (p.x - 7300.0)) {
		narrows_bar = smoothstep(7200.0, 7225.0, p.x) * (1.0 - smoothstep(7435.0, 7460.0, p.x));
		bank_w = mix(bank_w, 8.0 + 3.0 * bank_noise, narrows_bar);
	}
	// The Braids. A belt of pale gravel follows each water margin.
	// The raised bar between the channels carries the landing strip.
	// Match EndlessPatch.on_river_bank and grass_cell.h.
	float shingle_reach = 0.0;
	float shingle_spine = 0.0;
	if (upland_from_x > 0.0 && p.x > 5220.0 && p.x < 6680.0 && p.z > 5970.0 && p.z < 7290.0) {
		shingle_reach = smoothstep(5220.0, 5460.0, p.x) * (1.0 - smoothstep(6430.0, 6680.0, p.x));
		shingle_reach *= smoothstep(5970.0, 6210.0, p.z) * (1.0 - smoothstep(7050.0, 7290.0, p.z));
		float fan = ep_noise(vec2(p.x / 163.0, (p.z + 0.44 * p.x) / 78.0));
		bank_w = mix(bank_w, 18.0 + 48.0 * smoothstep(0.29, 0.73, fan * 0.69 + bank_noise * 0.31) + 16.0 * (bank_noise - 0.5), shingle_reach);
		float tip = max(abs(p.x - 5920.0) - 130.0, 0.0);
		float across = abs(p.z - 6630.0 + 0.68 * (p.x - 5900.0)) + 0.68 * tip;
		float margin = 28.0 + 12.0 * ep_noise(p.xz / vec2(42.0, 31.0));
		shingle_spine = 1.0 - smoothstep(margin - 7.0, margin + 4.0, across);
	}
	// Valley cobbles share the baked shingle, retaining the original
	// grass boundary along the channel and fading before both landmarks.
	float valley_run = 0.0;
	if (upland_from_x > 0.0) {
		valley_run = smoothstep(6980.0,7370.0,p.x)*(1.0-smoothstep(8080.0,8350.0,p.x));
		valley_run *= smoothstep(5140.0,5480.0,p.z)*(1.0-smoothstep(6450.0,6620.0,p.z));
		shingle_reach = max(shingle_reach,valley_run);
	}
	float banked = r_here * (1.0 - smoothstep(bank_w * 0.55, bank_w + r_aa, r_out + (zs_noise(p.xz / 6.1 + 3.0) - 0.5) * 2.0 * min(bank_w, 2.5) * (1.0 - smoothstep(1.0, 4.0, fp))));
	banked = max(banked, shingle_spine);

	// --- The grass carpet ---------------------------------------------------
	// Patches over every scale: the broad drift (hue) across hundreds of
	// metres, then light and deep patches down to tufts a metre across.
	// The scales from 8 m up on the patch noise the tufts read too
	// (scripts/endless/endless_patch.gd mirrors this).
	float broad = ep_fade(gxz + vec2(71.0, 13.0), 260.0, fp);
	float wide = ep_fade(gxz + vec2(5.0, 211.0), 70.0, fp);
	float mid = ep_fade(gxz + vec2(133.0, 41.0), 19.0, fp);
	float fine = zs_fade(gxz + vec2(17.0, 3.0), 5.5, fp);
	// High ground goes to a tundra's browner turf.
	// Sheltered turf on the saddle. Match EndlessPatch and grass_cell.h.
	vec2 pass_uv = (p.xz - vec2(8550.0,-148.0)) / vec2(320.0,395.0);
	float pass_lift = upland_from_x > 0.0 ? 148.0 * (1.0 - smoothstep(0.32,1.0,dot(pass_uv,pass_uv))) : 0.0;
	float alpine = smoothstep(42.0, 78.0, over - (coastal_bands ? 180.0 : alpine_lift) - pass_lift + broad * 30.0);
	vec2 snow_band = coastal_bands ? vec2(255.0, 290.0) : summit_snow;
	vec2 turf_band = coastal_bands ? vec2(215.0, 245.0) : turf_high;
	vec2 stone_band = coastal_bands ? vec2(240.0, 285.0) : alpine_stone;
	// Where the rock, the beach, a bank and snow lie (their paint below).
	float rock_edge = (zs_noise(gxz / 9.0) - 0.5) * 0.10 + mid * 0.08;
	float rocky = smoothstep(rock_up + 0.04, rock_up - 0.05, n.y + rock_edge);
	if (!old_rock) {
		// A crisp, ragged edge: tongues of turf and rock, not a long fade.
		float ragged = (er_vnoise(p / 7.0) - 0.5) * 0.10 + (er_vnoise(p / 31.0 + 4.0) - 0.5) * 0.16;
		float w = 0.012 + fp3 * 0.004;
		rocky = smoothstep(rock_up + w, rock_up - w, n.y + ragged + rock_edge * 0.4);
	}
	// (The rock's own faces, before the high ground's broken rock: the summit
	// caps keep off them.)
	if (sod_mask) rocky = max(rocky,1.0-meadow);
	float rock_face = rocky;
	// More rock breaking through the high ground.
	rocky = max(rocky, smoothstep(0.88, 0.80, n.y + rock_edge) * alpine * (old_rock ? 1.0 : 0.6));
	// The beach: a strip at the water, wider in bays (the meadows' flats
	// stand MEADOW_ABOVE over the sea, and stay turf).
	// (The exact hash: the sine hash breaks on its lattice's lines out here,
	// and stepped the sand's edge in metre-wide stairs.)
	float sand_fine = (zs_noise_exact((gxz + vec2(17.0, 3.0)) / 5.5) - 0.5) * (1.0 - smoothstep(1.0, 3.3, fp));
	float sand_edge = (zs_noise_exact(gxz / 7.0) - 0.5) * 0.7 + wide * 0.8 + sand_fine * 0.3;
	float sand_soft = 0.08 + min(fp * 0.2, 0.4);
	if (terrain_trial && over < beach + 3.0) {
		sand_soft += 0.38;
		sand_edge += 0.85 * zs_fade(p.xz, 1.35, fp) + 0.42 * zs_fade(p.xz, 0.48, fp);
	}
	float shells = 0.0;
	if (strand_bay.z > 0.0) shells = 1.0-smoothstep(0.72,1.0,length((p.xz-strand_bay.xy)*vec2(1.14,0.87))/strand_bay.z);
	if (shell_bay.z > 0.0) shells = max(shells,1.0-smoothstep(0.72,1.0,length((p.xz-shell_bay.xy)*vec2(1.14,0.87))/shell_bay.z));
	float sand_limit = mix(beach * 0.7,3.83,shells);
	float sandy = 1.0 - smoothstep(sand_limit - sand_soft, sand_limit + sand_soft, over + sand_edge);
	// Bare rock meshes share the beach material. Leave sand on the
	// flatter shelves and let the stone darken in the splash zone.
	float tidal_wet = 0.0;
	if (peak_ice_solid < -0.5 && tidal_rocks.z > 0.0) {
		float coast = 1.0 - smoothstep(0.8, 1.0, length(p.xz - tidal_rocks.xy) / tidal_rocks.z);
		sandy *= mix(1.0, 0.24 * smoothstep(0.64, 0.96, n.y), coast);
		tidal_wet = coast * (1.0 - smoothstep(0.3, 2.8, over + sand_edge * 1.6));
	}
	float snow_edge = (zs_noise(gxz / 23.0) - 0.5) * 16.0 + mid * 10.0;
	float snowy = smoothstep(snow_line - 14.0, snow_line + 2.0, over + snow_edge)
		* smoothstep(0.55, 0.72, n.y + rock_edge);
	// The Peak: its own snow line, ragged over tens of metres (tongues down
	// the gullies, bare spurs up), the snow holding to steeper ground as it
	// climbs; its granite above the land's own tops; ice and scree on the
	// approach valley's floor (peak_paint).
	// (Glacier ice, shaders/peak_ice.gdshaderinc: its mask on the ice's own line.)
	vec4 ice_frame = vec4(0.0);
	vec2 ice_flow = vec2(1.0, 0.0);
	vec2 ice_more = vec2(0.0);
	float ice_gate = 0.0;
	float ice_rubble = 0.0;
	// (The massif's ice carve in the carve marks, peak_ice_mask; none on a serac.)
	vec2 ice_carve = peak_ice_solid == 0.0 ? clamp(land_carve, 0.0, 1.0) : vec2(0.0);
	if (peak_ice_on > 0.5) {
		pk.y = peak_ice_mask(p, pk.x, n.y, ice_carve, ice_frame, ice_flow, ice_more);
		ice_rubble = peak_ice_margin(p, n.y, ice_frame, ice_more) * pk.x;
		pk.z = max(pk.z, ice_rubble);
		rocky *= (1.0 - pk.y) * (1.0 - ice_rubble);
		// (The ice's bump takes the screen slope of a height only its paint
		// writes, so all four pixels of a quad must paint or none: on the mask's
		// edge a pixel read its neighbour's unwritten height, and the NaN it got
		// lit black dashes along the edge. Fine derivatives twice, so a quad with
		// one pixel on the ice opens to its diagonal.)
		ice_gate = pk.y + fwidthFine(pk.y);
		ice_gate += fwidthFine(ice_gate);
	}
	float pk_rock = pk.x * smoothstep(170.0, 320.0, over);
	float pk_dark = 0.0;
	if (peak_basalt > 0.0 && pk.x > 0.0) pk_dark = peak_basalt * pk.x * smoothstep(PEAK_BASALT.x, PEAK_BASALT.y, over + (peak_noise(p.xz / 340.0) - 0.5) * 170.0 + (peak_noise(p.xz / 90.0) - 0.5) * 70.0);
	if (pk.x > 0.0) {
#ifdef ZS_LAND_OLD
		float pk_edge = (zs_noise(gxz / 160.0) - 0.5) * 120.0 + (zs_noise(gxz / 41.0) - 0.5) * 50.0 + snow_edge;
		float pk_line = mix(snow_line, peak_snow, pk.x);
		float high = smoothstep(peak_snow, peak_snow + 500.0, over);
		float pk_snowy = smoothstep(pk_line - 20.0, pk_line + 4.0, over + pk_edge)
			* smoothstep(0.56, 0.70, n.y + rock_edge);
		if (psnow_on > 0.5) {
			float pk_bare;
			pk_snowy = psnow_mask(psnow_point(p, over), p.xz, over, n.y, pk_line, pk_bare);
			rocky = max(rocky, pk_bare * pk.x);
		}
#else
		float pk_line = mix(snow_line, peak_snow, pk.x);
		float pk_snowy = 0.0;
		if (psnow_on > 0.5) {
			// (psnow_mask's edge reaches at most 98 m under its line, and its
			// band starts 20 m under that: below, no snow and no bare rock.)
			if (over > pk_line - 120.0) {
				float pk_bare;
				pk_snowy = psnow_mask(psnow_point(p, over), p.xz, over, n.y, pk_line, pk_bare);
				rocky = max(rocky, pk_bare * pk.x);
			}
		} else {
			float pk_edge = (zs_noise(gxz / 160.0) - 0.5) * 120.0 + (zs_noise(gxz / 41.0) - 0.5) * 50.0 + snow_edge;
			pk_snowy = smoothstep(pk_line - 20.0, pk_line + 4.0, over + pk_edge)
				* smoothstep(0.56, 0.70, n.y + rock_edge);
		}
#endif
		snowy = mix(snowy, pk_snowy, pk.x) * (1.0 - max(pk.y, pk.z));
		// The cirque's rim: granite on its slopes, snow on its flatter
		// tops and in its hollows, ragged.
		float rim = peak_rim(p);
		if (rim > 0.0) {
			float bare = rim * (1.0 - smoothstep(0.86, 0.95, n.y + rock_edge + (zs_noise(gxz / 13.0) - 0.5) * 0.14));
			rocky = max(rocky, bare);
			snowy *= 1.0 - bare;
			pk_rock = max(pk_rock, rim);
		}
	}
	// A crown standing proud of the land round it (land_shape.b: the 40 m
	// radius's height over its ring, 0.5 level) wears broken snow below the
	// snow line; low hills stay green. `cov` is how much snow belongs at a
	// spot (proud, high, flat or hollow, in the lee, off the rock's faces); the
	// cap is that cover against noise over every scale (38 m fields down to
	// 0.45 m grit), so a thin cover breaks into patches and specks with a
	// fairly crisp edge, and a few stones poke through where it is not deep.
	// Far off the noise melts (zs_fade) and the cap eases to the cover itself,
	// a soft light crown. From the unsheared world xz (gxz swirls on a slope).
	// The surface and light are the Peak's snow (psnow_surface, below), not
	// its edge.
	float snowy_base = snowy;
	float sm_snow = 0.0;
	float sm_cap = 0.0;
	float sm_tone = 0.0;
	float sm_far = 0.0;
	if (summit_mode > 0.5 && land_shape.a > 0.5 && summit_amount > 0.0) {
		vec2 sq = p.xz;
		float s_dist = distance(p, CAMERA_POSITION_WORLD);
		float far_up = smoothstep(150.0, 1200.0, s_dist);
		float proud = smoothstep(summit_proud.x, summit_proud.y, land_shape.b);
#ifndef ZS_LAND_OLD
		sm_far = smoothstep(250.0, 900.0, s_dist);
		sm_snow = (1.0 - pk.x) * (1.0 - max(pk.y, pk.z));
		// (No cap where nothing is proud, or where even the noise's whole
		// swing, 24 m, can't lift it to the snow: its noise is left out.)
		if (proud > 0.0 && over + 24.0 > snow_band.x - far_up * 35.0) {
#endif
		// (zs_fade: centred on 0, each scale gone as a pixel outgrows it.)
		float n38 = zs_fade(sq + 40.0, 38.0, fp);
		float n12 = zs_fade(sq + 6.0, 12.0, fp);
		float n4 = zs_fade(sq + 2.0, 3.5, fp);
		float n1 = zs_fade(sq + 17.0, 1.1, fp);
		float n05 = zs_fade(sq.yx + 5.0, 0.45, fp);
		float lift = smoothstep(snow_band.x - far_up * 35.0, snow_band.y - far_up * 20.0, over + (n38 + n12) * 24.0);
		// Flats and hollows (the small radius under its ring) hold it, and the
		// lee of the Peak's wind; steep ground, the windward and the rock's faces
		// shed it, so a rocky crown stays mostly bare stone.
		float s_hollow = 0.5 - land_shape.r;
		float s_lee = dot(n.xz, vec2(0.82, 0.57));
		float lies = smoothstep(0.80 - far_up * 0.30, 0.93 - far_up * 0.15, n.y + s_lee * summit_lee * 0.25 + s_hollow * 0.12 + n12 * 0.06);
		// (Not far off: there a crown's rock faces are a few pixels, and the snow
		// they hold reads as the crown's light.)
		lies *= 1.0 - smoothstep(0.15, 0.6, rock_face) * (1.0 - smoothstep(200.0, 700.0, s_dist));
		float cov = min(proud * lift * lies * summit_amount * (1.0 + far_up * 1.0), 1.0);
		// (The noise only where some cover is: none of it on ground that sheds snow.)
		float v = cov * 0.72 + (n38 * 0.55 + n12 * 0.45 + n4 * 0.30 + (n1 * 0.30 + n05 * 0.24) * summit_fray * 2.0) * smoothstep(0.0, 0.35, cov);
		// Stones through it: the sparse tops of a 2.4 m noise and the grit.
		float st = zs_fade(sq.yx + 71.0, 2.4, fp) * 0.6 + n1 * 0.7 + n05 * 0.4;
		float stones = smoothstep(0.29, 0.31, st) * summit_stones;
		float w = 0.09 + clamp(fp * 0.02, 0.0, 0.15);
		float cap = smoothstep(0.55 - w, 0.55 + w, v);
		// Short of the edge a thin dust: specks of the grit, broken, not a fade.
		float speck = smoothstep(-0.02, 0.14, n05 + n1 * 0.8);
		cap = max(cap, smoothstep(0.28, 0.50, v) * speck * 0.85 * summit_fray * 2.0);
		cap *= 1.0 - stones;
		// Far off: the cover's own mean, a soft light crown.
		float crown = max(smoothstep(0.03, 0.45, cov), proud * lift * smoothstep(0.50, 0.75, n.y) * 0.75) * 0.9;
#ifdef ZS_LAND_OLD
		sm_far = smoothstep(250.0, 900.0, s_dist);
#endif
		cap = mix(cap, max(cap, crown), sm_far * summit_far);
#ifdef ZS_LAND_OLD
		sm_snow = (1.0 - pk.x) * (1.0 - max(pk.y, pk.z));
#endif
		sm_cap = cap * sm_snow;
		sm_tone = clamp(n12 * 0.9 + n4 * 0.9 + n1 * 0.5 + n38 * 0.5, -1.0, 1.0);
		snowy = max(snowy, sm_cap);
#ifndef ZS_LAND_OLD
		}
#endif
	}
	// Bare rock lying flat on the Peak is scree: the walls' beds over a floor lie
	// as rings round every bump, like wood grain.
	float pk_scree = pk.x * rocky * smoothstep(0.64, 0.82, n.y + rock_edge);
	// None of the grass shows where sand, a bank or snow covers the ground
	// whole and no rock (whose ledges and moss take its colour), so its paint
	// is skipped there: the same pixels (grass_skip; --land-skip=0 paints it).
	float simple = far_simple.z * smoothstep(far_simple.x, far_simple.y, CAMERA_POSITION_WORLD.y - p.y);
	bool skip_grass = grass_skip > 0 && (snowy >= 1.0 || pk.y >= 1.0 || (rocky <= 0.0 && (sandy >= 1.0 || banked >= 1.0)));
	vec3 grass = vec3(0.0);
	// The grass as the rock's ledges and moss take it (before the near grain).
	vec3 moss_grass = vec3(0.0);
	if (!skip_grass) {
		float vast = ep_fade(gxz + vec2(311.0, 97.0), 900.0, fp);
		float tuft = zs_fade(gxz + vec2(9.0, 29.0), 1.4, fp);
		// Patches with an edge: clover and lush hollows among the lighter grass.
		float clump = ep_patch(gxz + vec2(57.0, 19.0), 34.0, fp) * 0.7 + ep_patch(gxz + vec2(3.0, 77.0), 8.0, fp) * 0.5;
		float sunny = clamp((broad * 1.3 + wide * 1.5 + mid * 0.9 + fine * 0.6 + tuft * 0.8 + clump * 0.9) * patch_strength, -1.0, 1.0);
		grass = mix(GREEN, sunny > 0.0 ? SUNLIT : DEEP * 0.82, abs(sunny));
		// The meadows lusher and brighter.
		grass = mix(grass, MEADOW * (1.0 + mid * 0.5), meadow * 0.75);
		// Warm and cool drift, mostly with the broad light.
		float warm = clamp(broad * 2.4 + vast * 1.8, -1.0, 1.0) * patch_strength;
		grass *= mix(vec3(1.0), warm > 0.0 ? zs_warm(vec3(1.32, 1.05, 0.62), paint_follow) : zs_cool(vec3(0.80, 0.97, 1.16), paint_follow), abs(warm) * 0.5);
		// The broad regions' hue (endless_patch ep_region): lush, lime, sage,
		// straw, heather on high ground.
		// The areas (ep_area): a kilometre of one grass, at the grass's own light.
		vec4 area;
		vec3 region = ep_region(gxz, over, region_amount, area_amount, area_edge, region_offset, area);
		grass *= region;
		grass = grass * (1.0 - area.a) + luma(grass) * area.rgb;
		// The land's own tint (the vertex colour's hue at the grass's light).
		vec3 vc = land_colour.rgb;
		grass = mix(grass, vc / max(luma(vc), 0.01) * luma(grass), vertex_hue * 0.6);
		// The isles' dry patches (grass_look) and broader dry ground, fading to
		// their means far off (the noise mean is about 0.5, dry from 0.5).
		float dry_near = zs_grass_dry(gxz, ZS_GRASS_DRY_SCALE, zs_grass_offset);
		dry_near = mix(0.18, dry_near, 1.0 - smoothstep(1.0, 3.5, fp));
		float dry_far = smoothstep(0.05, 0.32, broad + wide * 0.6 + 0.1);
		float dry = clamp(dry_near * 0.6 + dry_far * 0.55, 0.0, 1.0) * (1.0 - meadow * 0.6);
		grass = mix(grass, DRY * (1.0 + fine * 0.4), dry * 0.4);
		grass = mix(grass, TUNDRA * (1.0 + mid * 0.6), alpine * 0.8);
		// Steep turf thins to a dry olive.
		float thin = smoothstep(thin_up, rock_up, n.y);
		grass = mix(grass, OLIVE * (1.0 + fine), thin * 0.7);
		// Slopes turned to the sun warmer and lighter, turned away deeper.
		vec2 to_sun = zs_sun_direction.xz / max(length(zs_sun_direction.xz), 0.001);
		float facing = clamp(dot(n.xz, to_sun) * 2.5, -1.0, 1.0) * smoothstep(-0.05, 0.2, zs_sun_direction.y);
		grass *= mix(vec3(1.0), facing > 0.0 ? zs_warm(vec3(1.10, 1.05, 0.86), paint_follow) : zs_cool(vec3(0.90, 0.95, 1.02), paint_follow), abs(facing) * 0.5);

		// The wind: two trains of crests rolling downwind on the air's travel
		// (grass_look's crest), the grass bowed there showing its paler side;
		// far off the crests fade to their mean, a faint sheen.
		// (From well above, `simple`, their mean.)
		float crest_near = 0.35;
		float crest_far = 0.35;
		if (simple < 1.0) {
			crest_near = zs_grass_crest(gxz, wave_lengths.x, ZS_GRASS_WAVE_SPEED, zs_grass_offset);
			crest_far = zs_grass_crest(gxz * 0.97 + 50.0, wave_lengths.y, ZS_GRASS_WAVE_SPEED * 1.3, zs_grass_offset + 7.0);
			crest_near = mix(0.35, crest_near, (1.0 - smoothstep(wave_lengths.x * 0.08, wave_lengths.x * 0.3, fp)) * (1.0 - simple));
			crest_far = mix(0.35, crest_far, (1.0 - smoothstep(wave_lengths.y * 0.08, wave_lengths.y * 0.3, fp)) * (1.0 - simple));
		}
		float air = clamp(zs_wind_plant_local_here(wind_h), 0.0, 2.0);
		// (Grass that blows as one keeps their mean: the swell carries the motion.)
		float crest = mix(crest_near * 0.35 + crest_far * 0.65, 0.35, rp_swell.x) * air * wind_sheen;
		// Velvet: turf seen low catches the light along its blades.
		float grazing = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 2.0);
		// (The carpet's tufts catch no velvet: past them its paint keeps less.)
		float carpet_high = turf_alpine.y > 0.0 ? smoothstep(turf_alpine.x, turf_alpine.y, alpine) : smoothstep(turf_band.x, turf_band.y, over);
		float carpet_turf = smoothstep(turf_slope.x, turf_slope.y, n.y) * (1.0 - carpet_high)
			* smoothstep(turf_beach.x, turf_beach.y, over);
		// No carpet on a river's bank or in its water.
		carpet_turf *= 1.0 - max(banked, wet);
		// The alpine tufts where the carpet's thin out (endless_grass ALP_*,
		// grass_cell.h probe_alpine): off the rock, the snow, the Peak's ice and
		// scree. Their ground keys the carpet's paint as the carpet's does
		// (tuft_turf); the meadow's own (its flowers' drifts, the high paint's
		// washes) keys carpet_turf alone.
		float carpet_alp = 0.0;
		if (turf_alp.z > 0.0) {
			float alp_top_x = mix(turf_alp_top.x, turf_alp_top.z, pk.x);
			float alp_top_y = mix(turf_alp_top.y, turf_alp_top.w, pk.x);
			carpet_alp = carpet_high * smoothstep(turf_alp.x, turf_alp.y, n.y) * (1.0 - smoothstep(alp_top_x, alp_top_y, over))
				* (1.0 - max(banked, wet)) * (1.0 - snowy) * (1.0 - rocky) * (1.0 - max(pk.y, pk.z));
			// (Off the Peak its high stone and scree, the `bare` below, take them.)
			if (summit_mode > 0.5) carpet_alp *= 1.0 - smoothstep(alpine_from.x, alpine_from.y, alpine) * (1.0 - pk.x);
		}
		float tuft_turf = clamp(carpet_turf + carpet_alp, 0.0, 1.0);
		float sheen = crest * (0.35 + 0.65 * grazing) + velvet * grazing * 0.6 * (1.0 - carpet_velvet_cut * tuft_turf);
		vec3 sheen_colour = mix(grass, vec3(luma(grass)) * zs_warm(vec3(1.25, 1.22, 0.85), paint_follow), 0.55) * 1.55;
		grass = mix(grass, sheen_colour, clamp(sheen * 0.42, 0.0, 0.8) * (1.0 - thin * 0.6));
		// The carpet's tone past its tufts, and wherever none grow.
		float turf = tuft_turf;
		float beyond = carpet_reach.y > 0.0 ? clamp((endless_ring_d(CAMERA_POSITION_WORLD, p) - carpet_reach.x) / max(carpet_reach.y - carpet_reach.x, 1.0), 0.0, 1.0) : 1.0;
		float toned = mix(1.0, beyond, turf);
		grass *= mix(vec3(1.0), mix(rp_tone_low, rp_tone_top, smoothstep(0.12, 0.6, eye.y)), toned);
		grass *= mix(vec3(1.0), rp_under_tone, turf * (1.0 - toned));
		float speck = 0.0;
		if (simple < 1.0) {
			float speck_a = smoothstep(0.3, 0.7, zs_tnoise(turned_speck(gxz, 0) / carpet_grain_sizes.x)) - 0.5;
			float speck_b = smoothstep(0.3, 0.7, zs_tnoise(turned_speck(gxz, 1) / carpet_grain_sizes.y)) - 0.5;
			speck = (speck_a * (1.0 - smoothstep(carpet_grain_sizes.x * 0.5, carpet_grain_sizes.x * 1.2, fp))
				+ speck_b * 0.7 * (1.0 - smoothstep(carpet_grain_sizes.y * 0.5, carpet_grain_sizes.y * 1.2, fp))) * (1.0 - simple);
		}
		// Only off where tufts would be pixels: near, the paint's own grain.
		float high_up = smoothstep(high_paint_alt.x, high_paint_alt.y, CAMERA_POSITION_WORLD.y - p.y) * high_paint;
		grass *= 1.0 + speck * carpet_grain * turf * beyond * smoothstep(40.0, 110.0, length(CAMERA_POSITION_WORLD - p)) * (1.0 - clamp(high_up, 0.0, 1.0));
		float wc_up = clamp(high_up, 0.0, 1.0) * wc_paint;
		if (high_up > 0.0) {
			// Broad patches of lighter and deeper, warmer and cooler meadow.
			float hp = carpet_turf * high_up * (1.0 - smoothstep(200.0, 900.0, fp));
			grass *= 1.0 + (broad * 0.30 + wide * 0.34 + mid * 0.16) * hp;
			grass *= mix(vec3(1.0), wide > 0.0 ? zs_warm(vec3(1.07, 1.03, 0.86), paint_follow) : zs_cool(vec3(0.88, 0.98, 1.06), paint_follow), clamp(abs(wide) * 0.6, 0.0, 1.0) * hp);
			// Soft streaks, long along the wind, as if combed.
			vec2 sdir = normalize(zs_sun_direction.xz + vec2(0.6, 0.3));
			vec2 sperp = vec2(-sdir.y, sdir.x);
			float streak;
			if (high_paint_old > 0.5) {
				streak = zs_tnoise(vec2(dot(gxz, sdir) / 190.0, dot(gxz, sperp) / 16.0) + 7.0) - 0.5;
				streak += (zs_tnoise(vec2(dot(gxz, sdir) / 90.0, dot(gxz, sperp) / 7.0) + 19.0) - 0.5) * 0.5;
			} else {
				// (smooth_wave_field.gdshaderinc: plane waves, long and a little
				// tilted along the wind, their lines bent by slow swings, so no
				// lattice cell shows as a block or a stripe.)
				float along = dot(gxz, sdir);
				float across = dot(gxz, sperp) + 7.0 * sin(along / 75.0 + 1.3) + 4.0 * sin(along / 41.0 + 4.1);
				streak = 0.12 * (sin(across * TAU / 16.0 + along * TAU / 260.0 + 0.7)
					+ sin(across * TAU / 12.5 - along * TAU / 310.0 + 2.9)
					+ sin(across * TAU / 21.0 + along * TAU / 180.0 + 5.1))
					+ 0.08 * (sin(across * TAU / 7.7 - along * TAU / 140.0 + 1.9)
					+ sin(across * TAU / 6.1 + along * TAU / 230.0 + 4.4));
			}
			grass *= 1.0 + streak * 0.30 * hp * (1.0 - smoothstep(3.0, 14.0, fp));
			// Hollows and creases darker, as shade settles in them.
			float hollow = max(-wide, 0.0) * 0.16 + max(-mid, 0.0) * 0.08 + smoothstep(0.97, 0.86, n.y) * 0.22;
			grass *= 1.0 - hollow * hp;
		}
		if (wc_up > 0.0) {
			float wk = carpet_turf * (1.0 - thin) * (1.0 - alpine) * wc_up * (1.0 - smoothstep(300.0, 1200.0, fp));
			// The small patches (tuft, fine, mid, clump) melted out: the same
			// colour from the broad scales alone.
			float sunny_w = clamp((broad * 1.3 + wide * 1.5) * patch_strength, -1.0, 1.0);
			vec3 gw = mix(GREEN, sunny_w > 0.0 ? SUNLIT : DEEP * 0.82, abs(sunny_w));
			gw = mix(gw, MEADOW, meadow * 0.75);
			gw *= mix(vec3(1.0), warm > 0.0 ? zs_warm(vec3(1.32, 1.05, 0.62), paint_follow) : zs_cool(vec3(0.80, 0.97, 1.16), paint_follow), abs(warm) * 0.5);
			gw *= region;
			gw = mix(gw, vc / max(luma(vc), 0.01) * luma(gw), vertex_hue * 0.6);
			gw *= mix(vec3(1.0), mix(rp_tone_low, rp_tone_top, smoothstep(0.12, 0.6, eye.y)), toned);
			gw *= mix(vec3(1.0), rp_under_tone, turf * (1.0 - toned));
			grass = mix(grass, gw, wk * 0.8);
			// Washes: warped fields, so their edges wander and bleed.
			vec2 wq = gxz / wc_scale;
			float f1;
			float f2;
			float wet_w = 0.05;
			if (high_paint_old > 0.5) {
				vec2 warp = vec2(zs_noise(wq * 0.8 + vec2(3.1, 8.7)), zs_noise(wq * 0.8 + vec2(9.4, 1.3))) - 0.5;
				wq += warp * 2.6 + (vec2(zs_noise(wq * 2.3 + vec2(14.0, 4.0)), zs_noise(wq * 2.3 + vec2(2.0, 27.0))) - 0.5) * 0.9;
				f1 = zs_noise(wq + vec2(21.0, 5.0)) * 0.72 + zs_noise(wq * 2.7 + vec2(4.0, 33.0)) * 0.28;
				f2 = zs_noise(wq * 1.7 + vec2(60.0, 17.0)) * 0.7 + zs_noise(wq * 4.1 + vec2(8.0, 2.0)) * 0.3;
			} else {
				// Smooth fields (plane waves, no lattice) under a gentle warp
				// that bends and never folds them, so the washes bleed into one
				// another with soft edges and no blocks.
				vec2 warp = vec2(zs_wave_field(wq * 0.7, 1.0, 0.3), zs_wave_field(wq * 0.7, 2.0, 1.7));
				wq += warp * 1.2;
				f1 = zs_wave_fbm(wq, 3.0, 0.2);
				f2 = zs_wave_fbm(wq * 1.7, 7.0, 1.1);
				wet_w = 0.09;
			}
			// Three pigments laid in washes: yellow-green, cool blue-green, olive.
			float wa = smoothstep(0.32, 0.68, f1);
			float wb = smoothstep(0.42, 0.78, f2);
			vec3 pig = mix(vec3(0.72, 0.96, 1.02), vec3(1.30, 1.14, 0.58), wa);
			pig = mix(pig, vec3(1.12, 0.92, 0.62), wb * 0.6);
			grass *= mix(vec3(1.0), pig, wk * 0.9);
			// Wet edges: pigment pools darker and a touch richer where two washes meet.
			float edge = exp(-pow((f1 - 0.51) / wet_w, 2.0)) * 0.7 + exp(-pow((f2 - 0.61) / (wet_w * 0.9), 2.0)) * 0.5;
			grass *= mix(vec3(1.0), vec3(0.66, 0.76, 0.70), clamp(edge, 0.0, 1.0) * wc_edge * wk);
			// Paper light: the pale crowns of the washes, where the water dried thin.
			float crown = smoothstep(0.52, 0.80, f2 * 0.6 + f1 * 0.4 + broad * 0.4 + max(facing, 0.0) * 0.1);
			vec3 paper = vec3(luma(grass)) * zs_warm(vec3(1.18, 1.16, 0.98), paint_follow) * 1.18;
			grass = mix(grass, paper, crown * 0.4 * wc_paper * wk);
			// Pooled pigment in the low washes: deeper and cooler.
			float pool = smoothstep(0.42, 0.22, f2 * 0.6 + f1 * 0.4 + wide * 0.3);
			grass *= mix(vec3(1.0), vec3(0.62, 0.80, 0.78), pool * 0.7 * wk);
			// A river's bank and the water's edge: pigment collected along it.
			grass *= 1.0 - 0.22 * r_here * (1.0 - smoothstep(2.0, 22.0, max(r_out, 0.0))) * wk;
		}
		grass = hued(grass, rp_hue);
		moss_grass = grass;

		// The turf's grain near the eye: tufts and blades too fine to draw,
		// as a speckle of light and dark that fades to nothing with the pixel.
		// Two lattices turned against each other, so no grid shows.
		vec2 turned = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * gxz;
		vec2 turned2 = mat2(vec2(0.342, -0.94), vec2(0.94, 0.342)) * gxz;
		// Where no tufts grow (above the turf's height, the high tundra) nothing
		// stands over it, and its metre-sized blots at full strength read as a
		// small noise magnified: there it keeps its finest specks, the blots
		// mostly gone.
		float tufted = 0.25 + 0.75 * tuft_turf;
		float grain_near = zs_fade(turned + vec2(3.3, 1.1), 0.3, fp) * 0.8 + zs_fade(turned2 + vec2(41.0, 7.0), 0.55, fp) * 0.7 * (0.5 + 0.5 * tufted)
			+ zs_fade(gxz + vec2(9.0, 2.0), 1.3, fp) * 0.5 * tufted;
		// Up high off the carpet (under the sparser alpine tufts, and the bare
		// high ground) the ground shows between the tufts, and the value noise's cells
		// (flat at each lattice point) read as a checker: there the same grain
		// from gradient noise, which has no cells. (With the alpine tufts on.)
		float grain_soft = turf_alp.z > 0.0 ? carpet_high * (1.0 - carpet_turf) : 0.0;
		// The same on any turf with no tufts over it (the shore's fringe).
		grain_soft = max(grain_soft, 1.0 - tuft_turf);
		if (grain_soft > 0.0 && fp < 0.8) {
			float g_soft = gn_fade(turned + vec2(3.3, 1.1), 0.3, fp) * 0.8 + gn_fade(turned2 + vec2(41.0, 7.0), 0.55, fp) * 0.7 * (0.5 + 0.5 * tufted)
				+ gn_fade(gxz + vec2(9.0, 2.0), 1.3, fp) * 0.5 * tufted;
			grain_near = mix(grain_near, g_soft, grain_soft);
		}
		grass *= 1.0 + grain_near * (1.0 - thin * 0.4) * (0.6 + 0.4 * tufted);
		// Under the near carpet: the tufts' own ground (endless_patch.gd `grass`).
		if (carpet_near.y > 0.0) {
			float under = tuft_turf * (1.0 - smoothstep(carpet_near.x, carpet_near.y, endless_ring_d(CAMERA_POSITION_WORLD, p))) * (1.0 - wc_up);
			if (under > 0.0) {
				float sunny_c = clamp((broad * 1.3 + wide * 1.5 + mid * 0.9 + clump * 0.9) * patch_strength, -1.0, 1.0);
				vec3 coarse = mix(GREEN, sunny_c > 0.0 ? SUNLIT : DEEP * 0.82, abs(sunny_c));
				coarse = mix(coarse, MEADOW * (1.0 + mid * 0.5), meadow * 0.75);
				coarse *= mix(vec3(1.0), warm > 0.0 ? zs_warm(vec3(1.32, 1.05, 0.62), paint_follow) : zs_cool(vec3(0.80, 0.97, 1.16), paint_follow), abs(warm) * 0.5);
				coarse *= region;
				coarse = mix(coarse, vc / max(luma(vc), 0.01) * luma(coarse), vertex_hue * 0.6);
				float dry_c = clamp(0.18 * 0.6 + dry_far * 0.55, 0.0, 1.0) * (1.0 - meadow * 0.6);
				coarse = mix(coarse, DRY, dry_c * 0.4);
				coarse = mix(coarse, TUNDRA * (1.0 + mid * 0.6), alpine * 0.8);
				coarse = mix(coarse, OLIVE, thin * 0.7);
				coarse *= 1.0 + (grain_near + fine * 0.6 + tuft * 0.8) * carpet_near_grain;
				coarse *= rp_under_tone;
				coarse = hued(coarse, rp_hue);
				grass = mix(grass, coarse, under);
			}
		}
		// The grass's silvery underside where the breeze bows it (grass_silver,
		// off by default): the tufts' own bands, carried on over the paint.
		if (grass_silver.x > 0.0) {
			// (From high up the lattice-free drive; near, the tufts' own, so the two meet.)
			float silver_flip = zs_silver_drive(gxz, fp);
			if (high_paint_old < 0.5 && wc_up > 0.0) silver_flip = mix(silver_flip, zs_silver_drive_smooth(gxz, fp), wc_up);
			if (rp_swell.x > 0.0) silver_flip = mix(silver_flip, zs_swell_silver(zs_sheen_field_here(gxz, fp, rp_swell.x, wind_h)), rp_swell.x * zs_wind_silver_here(wind_h));
			grass = zs_silver_paint_hue(grass, silver_flip, 1.0 - thin * 0.6, 0.8, rp_silver);
		}
		// The wind's sheen: light and dark swells rolling over the far meadow (grass_sheen).
		float isles = isles_sward ? 1.0 - smoothstep(4300.0, 4800.0, p.x) : 0.0;
		float sward_gust = 0.0;
		if (grass_sheen.x > 0.0 && simple < 1.0) {
			float sheen_d = endless_ring_d(CAMERA_POSITION_WORLD, p);
			// From high up the paint's washes take over, but where the field's wind
			// rolls the grass its swells keep reading (zs_wind_up_sheen).
			float sheen_on = (1.0 - simple) * tuft_turf * smoothstep(grass_sheen.y, grass_sheen.z, sheen_d) * (1.0 - thin * 0.6) * (1.0 - 0.85 * wc_up * (1.0 - zs_wind_up_sheen_here(wind_h, rp_swell.x)));
			float sheen_s = 0.0;
			if (sheen_on > 0.0 || grass_lawn.x > 0.0) sheen_s = zs_sheen_field_here(gxz, fp, rp_swell.x, wind_h);
			sward_gust = sheen_s;
			if (sheen_on > 0.0) grass *= mix(vec3(1.0), zs_sheen_tone(sheen_s * rp_swell.z, gxz, CAMERA_POSITION_WORLD, sheen_d, zs_key_irradiance), sheen_on);
			if (grass_wind_study && sheen_on > 0.0) {
				grass *= mix(vec3(1.0), zs_wind_study_tone(sheen_s * rp_swell.x, p - CAMERA_POSITION_WORLD), sheen_on);
			}
			// The far grass as a fine lawn (far_lawn.gdshaderinc), from past the tufts.
			if (grass_lawn.x > 0.0) {
				float lawn_on = (1.0 - isles) * (1.0 - simple) * tuft_turf * smoothstep(grass_lawn.y, grass_lawn.z, sheen_d) * (1.0 - thin * 0.6);
				if (lawn_on > 0.0) grass = zs_far_lawn(grass, gxz, normalize(p - CAMERA_POSITION_WORLD), fp, sheen_s, zs_key_irradiance, zs_cool(vec3(0.93, 0.90, 1.02), paint_follow), lawn_on);
			}
		}
		// The meadow's tone (distance_read): off lime, one pull for ground and tufts.
		grass = zs_meadow_tone(grass);
		if (isles > 0.0 && rocky < 1.0) {
			float dist = distance(p, CAMERA_POSITION_WORLD);
			float amount = isles * smoothstep(21.0, 62.0, dist) * (1.0 - smoothstep(1050.0, 1650.0, dist));
			if (amount > 0.0) grass = mix(grass, isles_grass(grass, p.xz, dpx, dpy, dist, sward_gust, wide, mid), amount);
		}
		if (sod_mask) grass *= vec3(1.42,1.28,0.74);
		// The flower drifts past the drawn flowers: heads of their colour dotted
		// over the turf (two lattices, more of them at a drift's heart), which
		// average to a wash of it as a pixel grows past a head; a light wash
		// under the drawn flowers. On open turf only.
		// Gone where a pixel is wider than a small patch's share (the horizon),
		// so it doesn't shimmer.
		float bloom_on = carpet_turf * (1.0 - smoothstep(4.0, 12.0, fp));
		if (bloom_amount > 0.0 && bloom_on > 0.0) {
			vec2 field_w;
			vec2 bloom = ep_bloom_field(gxz, bloom_amount, region_offset, field_w);
			float bloom_w = bloom.x * bloom_on;
			if (bloom_w > 0.0) {
				float d = endless_ring_d(CAMERA_POSITION_WORLD, p);
				float past = mix(smoothstep(bloom_fade.x, bloom_fade.y, d), 1.0, wc_up);
				float cut = 0.78 - 0.3 * bloom_w;
				float dot_a = smoothstep(cut, cut + 0.06, zs_tnoise(turned_speck(gxz, 0) / bloom_dots.x));
				float dot_b = smoothstep(cut, cut + 0.06, zs_tnoise(turned_speck(gxz + 7.3, 1) / bloom_dots.y));
				float dots = max(dot_a, dot_b);
				// Their mean as the pixel outgrows a head.
				dots = mix(dots, bloom_w * 0.42, smoothstep(bloom_dots.x * 0.4, bloom_dots.y * 1.2, fp));
				// From high up the dots melt into soft blooms of colour.
				// (A placed field holds its colour more evenly.)
				float blot_n = smoothstep(0.30, 0.85, zs_tnoise(gxz / 38.0 + 3.0));
				float field_on = clamp(field_w.x, 0.0, 1.0);
				float blot = mix(blot_n, 1.0, field_on * FIELD_SOLID);
				dots = mix(dots, bloom_w * blot * mix(0.34, FIELD_HIGH * field_w.y, field_on), wc_up);
				float wash = mix(bloom_wash.x * bloom_w, bloom_wash.y * dots, past);
				// A field's colour held under and past its drawn flowers, so it reads as a patch.
				wash = max(wash, field_on * FIELD_WASH * field_w.y * mix(FIELD_UNDER, 1.0, past) * mix(0.55, 1.0, blot_n) * mix(0.8, 1.0, dots));
				if (pass_lift > 0.0) wash *= mix(1.0,smoothstep(0.22,0.8,zs_tnoise(gxz/7.0)),past*pass_lift/148.0);
				grass = mix(grass, ep_wash(int(bloom.y + 0.5)), clamp(wash, 0.0, 1.0));
			}
		}
		// Stirred by the wash, the walker or a gust (grass_react).
		grass = zs_react_paint(grass, p.xz, CAMERA_POSITION_WORLD.xz - p.xz, tuft_turf * (grass_silver.x > 0.0 ? ZS_SILVER_REACT_PALE : 1.0));
	}

	// --- Rock, sand, snow -----------------------------------------------------
	// Its beds: bands by height, waved, hard pale ones among dark.
	float bed_y = p.y + sin(p.x * 0.013 + p.z * 0.008) * 6.0 + (zs_tnoise(gxz / 40.0) - 0.5) * 8.0;
	float bed = zs_tnoise(vec2(bed_y / 3.5, 0.5));
	float grain = zs_fade(gxz + p.y, 2.2, fp) + zs_fade(p.zx + p.y * 0.7, 11.0, fp);
	vec3 rock = mix(ROCK, ROCK_PALE, smoothstep(0.35, 0.75, bed) * 0.8) * (1.0 + grain * 0.5);
	rock *= mix(vec3(1.0), zs_warm(vec3(1.10, 1.0, 0.86), paint_follow), clamp(broad * 2.0 + 0.5, 0.0, 1.0) * 0.6);
	// Ledges lying back hold a little turf.
	rock = mix(rock, moss_grass * 0.8, smoothstep(0.62, 0.74, n.y) * 0.35);
	vec3 lit_n = n;
	vec3 rock_glow = vec3(0.0);
	float cliff = cliff_material && !old_rock ? 1.0 - smoothstep(0.45, 0.72, n.y) : 0.0;
	if (drums_bake) cliff = 1.0;
	if (!old_rock && rocky > 0.002) {
		// (The Peak's beds: the same paint on a coordinate stretched up and folded,
		// so a smooth face wears big tilted bands, not a stack of even plates.)
		// Near the eye the paint's snapped terms ease to smooth (ROCK_EASE): a
		// steep wall on the land's 1-2 m height grid is long thin triangles,
		// and snapping their interpolated normal (the painted light's steps,
		// the planes, the joints' run) cut a wall seen close into triangle-
		// shaped shards. Further off the snaps read as the facets they are.
		vec3 bed_p = p;
		if (pk.x > 0.0) {
			float fold = 46.0 * sin(dot(p.xz, vec2(0.0041, 0.0029))) + 20.0 * sin(dot(p.xz, vec2(-0.011, 0.007)) + 1.3) + dot(p.xz, vec2(0.11, 0.14));
			bed_p.y = mix(p.y, (p.y + fold) / PEAK_BEDS, pk.x);
		}
		// (A chunk baked only for the summits' snow has alpha under 0.9: no shape for the rock.)
		vec4 rock_shape_in = land_shape;
		if (land_shape.a < 0.9) rock_shape_in.a = 0.0;
		if (cliff < 1.0) {
			float ease = 1.0 - smoothstep(ROCK_EASE.x,ROCK_EASE.y,distance(p,CAMERA_POSITION_WORLD));
			// From the saddle the long, steep triangles of the two spurs
			// still fill the frame. Ease the snapped lighting on their faces.
			if (upland_from_x > 0.0 && p.z < -300.0 && p.z > -1150.0) {
				float spur = smoothstep(300.0,515.0,-p.z) * (1.0-smoothstep(835.0,1150.0,-p.z));
				ease = max(ease,0.86*spur*(1.0-smoothstep(365.0,500.0,abs(p.x-8550.0))));
			}
			rock = er_rock_shaped(bed_p, n, fp3, zs_sun_direction, moss_grass * 0.85, land_carve, rock_shape_in, ease, simple, lit_n, rock_glow);
		}
		// Its bounce glow at the sky fill's strength (ER_REF_FILL its luma at
		// the reference light), so it eases with the fill.
		float fill_level = clamp(luma(zs_hemi_sky) * zs_hemi_energy / ER_REF_FILL, 0.25, 2.0);
		rock_glow *= mix(1.0, fill_level, clamp(rock_follow * zs_light_follow, 0.0, 1.0));
		if (cliff > 0.0) {
			vec3 cliff_n;
			vec3 stone;
			if (drums_bake) {
				stone = drums_stone(p, n, fp3, rock_shape_in, zs_sun_direction, cliff_n);
			} else {
				stone = split_cliff(p, n, fp3, zs_sun_direction, cliff_n);
			}
			if (crag_weathering && p.x < 4800.0) {
				float coast = 1.0 - smoothstep(4300.0, 4800.0, p.x);
				if (!drums_bake) crag_weather(p, n, fp3, rock_shape_in, over, coast, stone, cliff_n);
				// Extend the Meadow wet rock response to steep coastal faces.
				// The Drums already have their own spray and brine wash.
				if (!sod_mask && over < 7.0) {
					float splash = 1.0 - smoothstep(0.7, 4.5, over + mid * 2.4);
					tidal_wet = max(tidal_wet, splash * smoothstep(-0.5, 0.2, over) * cliff * coast * rocky);
				}
			}
			float limestone = 0.0;
			if (upland_from_x > 0.0 && !drums_bake && abs(p.x - 7680.0) < 1080.0) {
				// Pick up the same bedding where the valley wall turns north.
				vec2 wall = p.xz - vec2(8290.0, 5740.0);
				float valley = (1.0 - smoothstep(165.0, 350.0, abs(wall.x - 0.25 * wall.y)))
					* (1.0 - smoothstep(425.0, 615.0, abs(wall.y)));
				limestone = max(valley, narrows_limestone_area(p.xz));
				if (limestone > 0.0) {
					// Bring back some of the bed faces lost to smooth vertex normals.
					vec3 plane = face_cross * inversesqrt(max(dot(face_cross, face_cross), 1e-14));
					if (dot(plane, n) < 0.0) plane = -plane;
					cliff_n = normalize(cliff_n + 0.4 * limestone * (plane - n));
					narrows_limestone(p, n, fp3, zs_sun_direction, limestone, stone, cliff_n);
				}
			}
			rock = mix(rock, stone, cliff);
			lit_n = normalize(mix(lit_n, cliff_n, cliff));
			// Cool bounce in the lee of the sound. Use the live sky so
			// the fill dies away at dusk and stays dark in the joints.
			float lee = 1.0 - smoothstep(-0.25, 0.48, dot(cliff_n, zs_sun_direction));
			vec3 bounce = stone * zs_hemi_sky * zs_hemi_energy / PI;
			vec3 reflected_sky = vec3(0.56, 0.80, 1.06) * lee;
			if (limestone > 0.0) {
				// Blue fill up under the roof. Both the sky and the water's
				// reflected light dim with the live hemisphere at dusk.
				float water_fill = (1.0 - smoothstep(102.0, 145.0, p.y)) * (1.0 - smoothstep(-0.8, 0.1, n.y));
				float distance_fill = smoothstep(95.0, 520.0, distance(p, CAMERA_POSITION_WORLD));
				reflected_sky += limestone * (vec3(0.43, 0.54, 0.63)
					+ vec3(0.55, 0.76, 0.78) * water_fill + vec3(0.45, 0.62, 0.88) * distance_fill);
			}
			rock_glow = mix(rock_glow, bounce * reflected_sky, cliff);
		}
		lit_n = normalize(mix(n, lit_n, rocky * (1.0 - pk_scree)));
	}
	rock = hued(rock, rock_hue) * rock_tint * pow(PEAK_BASALT_TINT, vec3(pk_dark));

	vec3 sand = SAND * (1.0 + fine * 0.25 + mid * 0.2);
	sand = mix(sand,vec3(0.96,0.83,0.65)*(1.0+fine*0.12+mid*0.14),0.78*shells);
	vec2 sand_tilt = vec2(0.0);
	if (sand_grit > 0.0 && sandy > 0.0 && over > -1.5) {
		// (By the world point, as the bank's dirt: no stripes down a slope.)
		float s_mid = (1.0 - smoothstep(1.0, 3.5, fp)) * sand_grit;
		float s_grit = (1.0 - smoothstep(0.08, 0.4, fp)) * sand_grit;
		float s_grain = (1.0 - smoothstep(0.03, 0.12, fp)) * sand_grit;
		sand *= mix(1.0, mix(0.78, 1.1, er_tnoise(p / 2.9 + 3.1) * 0.6 + er_tnoise(p / 0.9 + 8.2) * 0.4), s_mid);
		if (s_grit > 0.0) {
			float g1 = er_tnoise(p / 0.035);
			float g2 = er_tnoise(p / 0.12 + 5.3);
			sand *= 1.0 + (g1 - 0.5) * 0.5 * s_grain + (g2 - 0.5) * 0.4 * s_grit;
			float sn = er_tnoise(p / 0.07 + 2.6);
			sand = mix(sand, vec3(0.74, 0.71, 0.65), smoothstep(0.86, 0.9, sn) * 0.7 * s_grit);
			sand *= 1.0 - 0.45 * smoothstep(0.2, 0.16, sn) * s_grit;
			float e = max(0.02, fp * 0.7);
			float cl = zs_bank_clods(p * 1.6);
			sand_tilt = vec2(zs_bank_clods((p + vec3(e, 0.0, 0.0)) * 1.6) - cl, zs_bank_clods((p + vec3(0.0, 0.0, e)) * 1.6) - cl) / e * 0.022 * s_grit;
		}
	}
	sand = mix(sand, SAND_WET, smoothstep(0.7, -0.1, over));
	// On the two shell beaches the ebb leaves a shallow film. The
	// high-water mark breaks into ponds along narrow bands of sand.
	float film = 0.0;
	if (shells > 0.0 && sandy > 0.0 && over < 3.2 && over > -1.0) {
		float streak = zs_fade(p.xz * vec2(2.7,0.64), 13.0, fp) + mid * 0.5;
		float line = over + 1.02 * streak + 0.15 * sin(over * 14.0 + mid * 3.0);
		film = shells * sandy * smoothstep(-1.0,-0.04,over)
			* (1.0 - smoothstep(0.86,2.44,line)) * smoothstep(0.88,0.995,n.y);
		sand = mix(sand,vec3(0.67,0.52,0.39) * (1.0+0.16*streak),film * 0.77);
	}
	// The seabed: the sand darkening and greying with depth.
	sand = mix(sand, SEABED * (1.0 + wide), smoothstep(-0.5, -12.0, over));

	// A river's bank: sand with pebbles in it, wet and darker at the water.
	vec3 bank_c = vec3(0.0);
	float damp = 0.0;
	vec2 bank_tilt = vec2(0.0);
	float damp_c = 1.0;
	if (banked > 0.0) {
		float stones = smoothstep(0.6, 0.82, zs_tnoise(turned_speck(gxz, 0) / 0.3)) * (1.0 - smoothstep(0.06, 0.25, fp));
		float cobbles = smoothstep(0.62, 0.86, zs_tnoise(turned_speck(gxz + 5.1, 1) / 0.8)) * (1.0 - smoothstep(0.15, 0.6, fp));
		bank_c = mix(SAND * vec3(0.88, 0.92, 1.0), ROCK_PALE * 1.1, 0.45 + 0.35 * zs_tnoise(gxz / 9.0)) * (1.0 + fine * 0.3 + mid * 0.2);
		bank_c = mix(bank_c, ROCK_PALE * 1.2, stones * 0.6);
		bank_c = mix(bank_c, ROCK * 1.1, cobbles * 0.45);
		// Far off, the pebbles' mean.
		bank_c = mix(bank_c, mix(bank_c, ROCK_PALE, 0.15), smoothstep(0.1, 0.6, fp));
		// At a mouth the stones give way to the beach's sand.
		bank_c = mix(bank_c, SAND * (1.0 + fine * 0.25 + mid * 0.2), r_mouth * 0.85);
		damp = 1.0 - smoothstep(0.0, river_bank.y, r_out);
		if (river_bank_grit > 0.0) {
			// Dirt, not a smooth strand (river_bank_grit): dark crumbled
			// earth in lighter and darker patches, coarse grain in it, the odd
			// pale stone and dark fleck, mud at the water with a ragged edge.
			float mid_k = 1.0 - smoothstep(1.0, 3.5, fp);
			float k_grain = 1.0 - smoothstep(0.03, 0.12, fp);
			float k_grit = 1.0 - smoothstep(0.08, 0.4, fp);
			float patchy = mix(0.5, er_tnoise(p / 2.7 + 7.7) * 0.6 + er_tnoise(p / 0.8 + 1.3) * 0.4, mid_k);
			vec3 dirt = mix(vec3(0.150, 0.110, 0.072), vec3(0.330, 0.255, 0.165), smoothstep(0.25, 0.75, patchy));
			if (k_grit > 0.0) {
				float g1 = er_tnoise(p / 0.04);
				float g2 = er_tnoise(p / 0.13 + 2.1);
				dirt *= 1.0 + (g1 - 0.5) * 0.7 * k_grain + (g2 - 0.5) * 0.6 * k_grit;
				float sn = er_tnoise(p / 0.085 + 9.4);
				dirt = mix(dirt, ROCK_PALE * mix(0.7, 1.15, g2), smoothstep(0.83, 0.87, sn) * 0.8 * k_grit);
				dirt *= 1.0 - 0.5 * smoothstep(0.22, 0.17, sn) * k_grit;
				float e = max(0.02, fp * 0.7);
				float cl = zs_bank_clods(p);
				bank_tilt = vec2(zs_bank_clods(p + vec3(e, 0.0, 0.0)) - cl, zs_bank_clods(p + vec3(0.0, 0.0, e)) - cl) / e * 0.045 * k_grit * river_bank_grit;
				dirt *= 0.82 + 0.3 * mix(0.6, cl, k_grit);
			}
			dirt = mix(dirt, SAND * (1.0 + fine * 0.25 + mid * 0.2), r_mouth * 0.85);
			bank_c = mix(bank_c, dirt, river_bank_grit);
			damp = 1.0 - smoothstep(0.0, river_bank.y * mix(1.0, mix(0.35, 1.7, er_tnoise(p / 1.3 + 4.2)), mid_k * river_bank_grit), r_out);
			bank_c = mix(bank_c, bank_c * 0.5, damp * 0.85 * river_bank_grit);
			damp_c = mix(1.0, 0.0, river_bank_grit);
		}
		bank_c = mix(bank_c, SAND_WET * 0.85, damp * 0.85 * damp_c);
		if (stream > 0.0) {
			vec3 gravel = mix(vec3(0.13, 0.115, 0.10), vec3(0.44, 0.42, 0.36), 0.45 + 0.5 * fine);
			gravel *= (1.0 + 0.75 * cobbles - 0.45 * stones) * (1.0 - 0.55 * damp);
			bank_c = mix(bank_c, gravel, 0.28 * stream + 0.7 * shoal);
		}
		if (narrows_bar > 0.0) {
			vec3 shingle = vec3(0.41, 0.34, 0.26) * (1.0 + fine * 0.33 + 0.84 * cobbles - 0.52 * stones);
			bank_c = mix(bank_c, shingle * (1.0 - 0.56 * damp), narrows_bar * 0.86);
		}
		if (shingle_reach > 0.0) {
			// Gravel sorted into broad fans and finer seams by successive floods.
			// Bend the old deposits along the valley and the newest with the bank.
			vec2 bar_axis = mat2(vec2(0.84,0.543),vec2(-0.543,0.84)) * p.xz;
			bar_axis.y += 38.0*wide + 9.0*mid + 1.5*fine;
			float fan = zs_fade(bar_axis * vec2(0.24,1.0), 12.4, fp);
			float seam = zs_fade(vec2(bar_axis.x*0.25, bar_axis.y + 3.0*fan), 3.7, fp);
			float run = zs_fade(vec2(bar_axis.x*0.29, r_out + 5.5*mid + 1.3*fine), 5.3, fp);
			float grit = zs_fade(p.xz+2.5, 1.15, fp);
			float sort_key = fan + 0.48*seam + 0.43*mid + 0.37*run;
			float coarse = smoothstep(-0.24,0.21,sort_key+0.27*grit);
			float wet_rim = 1.0 - smoothstep(0.0, 2.8 + 5.5*bank_noise, r_out + 1.3*fine + 0.9*grit);
			vec3 gravel = mix(vec3(0.50,0.50,0.515),vec3(0.228,0.251,0.295),coarse);
			float ochre = smoothstep(0.10,0.42,wide + 0.45*seam - 0.24*run);
			gravel *= mix(vec3(0.94,0.99,1.09),vec3(1.18,1.02,0.83),ochre);
			gravel *= 1.0 + 0.39*fine + 0.54*grit + 0.25*run + 0.26*seam;
			// Two grades of worn stone. Rotate the second tile and its slopes
			// together. Explicit gradients keep glancing views stable.
			if (r_out > -1.5 && fp < 0.8) {
				mat2 turn = mat2(vec2(0.6,0.8),vec2(-0.8,0.6));
				vec4 chip = textureGrad(river_shingle, p.xz/3.15, dpx/3.15, dpy/3.15);
				vec4 block = textureGrad(river_shingle, turn*p.xz/7.8, turn*dpx/7.8, turn*dpy/7.8);
				float size_mix = smoothstep(-0.17,0.21,sort_key + 0.63*grit + 0.74*fine);
				vec2 tilt = mix(chip.rg-0.5,transpose(turn)*(block.rg-0.5),size_mix);
				vec2 mineral = mix(chip.ba,block.ba,size_mix) - vec2(0.441,0.522);
				float detail = (1.0-smoothstep(0.18,0.8,fp))*smoothstep(-1.5,-0.25,r_out);
				bank_tilt = mix(bank_tilt,tilt*1.44,shingle_reach*detail);
				gravel *= 1.0 + detail*(1.96*mineral.x + vec3(0.38,0.03,-0.43)*mineral.y);
			}
			bank_c = mix(bank_c, gravel * (1.0 - 0.53 * wet_rim), shingle_reach);
			damp = mix(damp, wet_rim, shingle_reach);
		}
	}
	lit_n = normalize(lit_n + vec3(-bank_tilt.x, 0.0, -bank_tilt.y) * banked + vec3(-sand_tilt.x, 0.0, -sand_tilt.y) * sandy * (1.0 - banked));

	vec3 snow = SNOW * (1.0 + fine * 0.06);
	// The Peak's granite: the rock's own light, grey and a little cool, its
	// pale beds softened; a colder snow, blue where it lies back from the sun.
	if (pk_rock > 0.0) {
		float l = luma(rock);
		vec3 granite = vec3(mix(peak_granite, PEAK_BASALT_GRANITE, pk_dark) + l * 0.42) * vec3(0.88, 0.95, 1.08) * (1.0 + peak_fade(gxz * 1.7 + p.y, 1.3, fp) * 0.35);
		rock = mix(rock, granite, pk_rock * 0.85);
		// The prow's bow, and the mouth's walls with it, darkest (peak_split.gd
		// BOW_A), off the gorges' floors.
		rock *= 1.0 - PEAK_BOW_DARK * pk_rock * smoothstep(1500.0, 1780.0, dot(p.xz - peak_frame.xy, peak_frame.zw)) * smoothstep(350.0, 430.0, over);
		snow = mix(snow, snow * mix(vec3(0.92, 0.96, 1.04), vec3(0.84, 0.90, 1.0), clamp((0.25 - dot(n, zs_sun_direction)) * 2.0, 0.0, 1.0)), pk.x);
	}
	// The Peak's relief in its paint (PeakRock, through the carve's marks): a wall
	// square to the sun has all its normals in one tone, so its ribs show here.
	if (pk.x > 0.0) {
		float pk_sun = 0.5 + 0.5 * smoothstep(0.0, 0.5, dot(n, zs_sun_direction));
		rock *= mix(vec3(1.0), PEAK_GULLY, clamp(land_carve.x, 0.0, 1.0) * pk.x * pk_sun);
		rock *= 1.0 + PEAK_RIB * clamp(land_carve.y, 0.0, 1.0) * pk.x * pk_sun;
	}
	// The Peak's snow has its own surface and light (peak_snow.gdshaderinc).
	float ps_on = psnow_on * max(pk.x, sm_snow) * step(0.001, snowy);
	vec3 ps_n = n;
	vec3 ps_glit = vec3(0.0);
	// The Peak's snow takes the surface's bitten edge (snowy in and out); a
	// summit cap keeps its own (sm_cap) and only borrows the surface and light.
	float sm_use = (1.0 - pk.x) * step(0.001, sm_cap);
	float ps_in = snowy;
	if (ps_on > 0.0) {
		snow = mix(snow, psnow_surface(p, psnow_point(p, over), n, eye, distance(p, CAMERA_POSITION_WORLD), 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y), ps_in, ps_n, ps_glit), ps_on);
		snowy = mix(ps_in, snowy, sm_use);
	}
	if (sm_use > 0.0) {
		// A cap a shade cooler than the Peak's, its value drifting a little
		// over the patch (old snow, not a sheet).
		snow *= mix(vec3(1.0), vec3(0.94, 0.955, 0.985) * (1.0 + sm_tone * 0.30 * summit_tone), sm_use);
	}

	if (terrain_trial) {
		grass *= trial_turf(p.xz);
		// Parallel worn strips through the gate, with grass in the middle.
		// Same bend as western_isles.gd. Weather the edges in world space.
		vec2 path = p.xz - fort_track;
		if (fort_track.x > 0.0 && abs(path.y)<80.0 && abs(path.x)<290.0) {
			float t = (path.x + 96.0) / 196.0;
			float bend = 7.0*sin(t*6.2831853) + 34.0*smoothstep(0.94,1.99,t);
			float side = abs(path.y-bend+0.32*mid);
			float rut = abs(side-1.18);
			float worn = 1.0-smoothstep(0.08,1.13+0.52*wide+0.28*mid,rut);
			worn += 0.18*(1.0-smoothstep(1.5,3.8,side));
			worn *= smoothstep(-0.24,-0.06,t)*(1.0-smoothstep(1.5,1.96,t));
			grass = mix(grass,vec3(0.44,0.29,0.125)*(0.95+0.24*mid+0.2*wide),clamp(worn*(0.77+0.35*wide),0.0,0.86));
		}
		// Wind up from the strand and straighten under the tower.
		vec2 lane = p.xz - keep_track;
		if (keep_track.x > 0.0 && abs(lane.y)<16.0 && abs(lane.x)<210.0) {
			float offset = abs(lane.y + 6.0*sin(min(lane.x+90.0,0.0)*0.066)+0.35*mid);
			float track = 1.0-smoothstep(1.1,3.2+0.85*wide+0.47*mid,offset);
			track *= smoothstep(-203.0,-163.0,lane.x)*(1.0-smoothstep(36.0,82.0,lane.x));
			grass = mix(grass,vec3(0.52,0.36,0.19)*(0.84+0.22*mid+0.17*wide),track*0.83);
		}
		// Cross-cut the vertical erosion with tilted beds. Break the seams
		// into runs and let their shadow and pale lip fade below a pixel.
		if (rocky > 0.01 && fp3 < 4.0 && cliff < 1.0) {
			vec3 base_rock = rock;
			vec3 base_n = lit_n;
			float warp = er_tnoise(p / 17.0) + 0.32 * er_tnoise(p / 4.3);
			float beds = dot(p, vec3(0.32, 1.0, -0.16)) + warp * 4.2;
			float chip = er_tnoise(p / 1.55);
			float joint = fract(beds / 8.5 + 0.48 * er_tnoise(p / 9.0) + 0.12 * chip);
			float strength = (1.0 - smoothstep(0.45, 3.8, fp3)) * smoothstep(0.36, 0.72, er_tnoise(p / 8.0 + 11.0));
			float crack = 1.0 - smoothstep(0.025, 0.14, abs(joint - 0.4));
			float lip = 1.0 - smoothstep(0.02, 0.12, abs(joint - 0.56));
			float layer = er_tnoise(vec3(p.x * 0.027, beds * 0.23, p.z * 0.027));
			rock *= mix(vec3(0.49, 0.58, 0.71), vec3(1.17, 1.10, 0.99), smoothstep(0.19, 0.79, layer));
			rock *= 1.0 + strength * (0.25 * lip - 0.46 * crack);
			float flake = smoothstep(0.27, 0.63, chip * 0.68 + 0.32 * er_tnoise(p / 0.53));
			rock *= 1.0 + (flake - 0.58) * 0.42 * (1.0 - smoothstep(0.35, 1.45, fp3));
			lit_n = normalize(lit_n + vec3(0.0, (lip - crack) * strength * rocky * 0.24, 0.0));
			rock = mix(rock, base_rock, cliff);
			lit_n = mix(lit_n, base_n, cliff);
		}
		// Broken swash line and patches of gravel on exposed shore.
		if (over < 6.0 && over > -3.0 && sandy + banked > 0.0) {
			float drift = zs_fade(p.xz, 5.2, fp) + 0.4 * zs_fade(p.xz, 1.1, fp);
			float tide = over + drift * 0.65;
			float wet = smoothstep(-2.5, -0.4, tide) * (1.0 - smoothstep(0.35, 1.1, tide));
			float gravel = smoothstep(-0.12, 0.32, drift) * smoothstep(-1.2, 0.0, over);
			float chips = zs_fade(p.xz, 0.54, fp) + zs_fade(p.xz, 0.21, fp);
			float stones = smoothstep(0.10, 0.25, chips) * gravel;
			vec3 strand = mix(vec3(1.16, 1.08, 0.94), vec3(0.48, 0.62, 0.67), wet * (1.0 - film));
			strand *= 1.0 + drift * 0.28 + gravel * (chips * 0.54 - 0.14);
			strand = mix(strand, vec3(0.33, 0.43, 0.52) + 0.65 * smoothstep(0.26, 0.43, chips), stones);
			sand *= mix(vec3(1.0), strand, smoothstep(-3.0, -0.5, over) * (1.0 - smoothstep(4.0, 6.0, over)));
			bank_c *= 1.0 + gravel * chips * 0.55;
		}
	}
	if (bank_study && (sandy > 0.0 || banked > 0.0) && fp < 1.1) {
		// Cool cobbles collect in pockets, with a dark, wet seam by the water.
		float dune = trial_field(p.xz / 4.3 + 2.7);
		float flecks = trial_field(p.xz / 0.19);
		float scatter = smoothstep(0.29, 0.71, dune * 0.78 + trial_field(p.xz / 1.3) * 0.22);
		float wet_edge = 1.0 - smoothstep(0.1, 0.9 + 0.6 * dune, mix(over, r_out, banked));
		float pebbles = zs_bank_clods(p * 0.64);
		vec3 gravel = mix(vec3(0.085,0.074,0.062), vec3(0.43,0.405,0.36), smoothstep(0.16,0.86,pebbles));
		gravel *= (0.73 + 0.54 * flecks) * (1.0 - wet_edge * 0.54);
		float amount = (0.28 + 0.58 * scatter) * (1.0 - smoothstep(0.12,1.1,fp));
		bank_c = mix(bank_c, gravel, amount);
		sand = mix(sand, gravel, amount * 0.8 * (1.0 - smoothstep(1.1,2.8,over)));
	}
	if (crag_basalt && !drums_bake && rocky > 0.002 && p.x < 4800.0) {
		float west = 1.0 - smoothstep(4300.0, 4800.0, p.x);
		rock = mix(rock, crag_basalt_color(rock, n, lit_n, zs_sun_direction, over, mid), west);
		// Small recesses baked on the original template, before the bank is assembled.
		if (crag_vertex_ao) rock *= mix(0.72, 1.0, land_colour.r);
	}
	vec3 albedo = mix(grass, rock, rocky);
	// High ground above the grass: scree, lichened stone and short turf in
	// patches, more stone the higher; in on the tufts' own thinning (alpine).
	if (summit_mode > 0.5) {
		float far_alp = smoothstep(150.0, 1200.0, distance(p, CAMERA_POSITION_WORLD));
		float bare = smoothstep(alpine_from.x - far_alp * 0.12, alpine_from.y - far_alp * 0.25, alpine);
		float stone_up = smoothstep(stone_band.x, stone_band.y, over + broad * 20.0);
		// (Not under a cap's own cover: the snow mixes over this ground below, and
		// fading it here too let the grass show through thin snow as a dark stain.)
		bare *= (1.0 - pk.x) * (1.0 - rocky * 0.8) * (1.0 - snowy_base);
		if (sm_cap >= 1.0) bare = 0.0;
		if (bare > 0.003) {
			// Stone patches with ragged edges, broad then small; turf in the gaps.
			float cut = 0.62 - stone_up * 0.30 - (1.0 - n.y) * 0.8;
			float f1 = zs_tnoise(p.xz / 30.0 + 3.0) * 0.30 + zs_tnoise(p.xz / 10.0 + 11.0) * 0.35 + zs_tnoise(p.xz / 3.4) * 0.35;
			float stone = smoothstep(cut - 0.06, cut + 0.06 + fp * 0.01, 1.0 - f1);
			// (far off the patches melt to their mean share)
			stone = mix(stone, 0.70 + stone_up * 0.25, smoothstep(150.0, 1000.0, distance(p, CAMERA_POSITION_WORLD)));
			vec3 stone_dark = mix(ER_MID, ER_LIT, 0.55) * vec3(0.98, 0.97, 0.95);
			vec3 stone_pale = mix(ER_LIT, vec3(luma(ER_LIT)), 0.25) * 0.95;
						vec3 st = mix(stone_dark, stone_pale, clamp(0.45 + zs_fade(p.xz, 14.0, fp) * 1.2 + zs_fade(p.xz + 5.0, 3.0, fp) * 0.8, 0.0, 1.0));
			// Scree: pale and dark grit, fine near the eye, its mean far off.
			float grit = zs_fade(p.xz + 3.7, 0.55, fp) * 1.4 + zs_fade(p.zx + 8.1, 1.7, fp) * 1.0 + zs_fade(p.xz + 1.3, 5.0, fp) * 0.8;
			st *= 1.0 + grit * 0.4;
			// Lichen: yellow-green and rust crusts on the stone.
			float lich = smoothstep(0.58, 0.72, zs_tnoise(p.xz / 2.3 + 5.0) * 0.6 + zs_tnoise(p.xz / 7.0 + 2.0) * 0.4) * (1.0 - smoothstep(6.0, 40.0, fp));
			float rust = smoothstep(0.6, 0.75, zs_tnoise(p.xz / 4.4 + 17.0));
			st = mix(st, mix(vec3(0.30, 0.33, 0.14), vec3(0.40, 0.23, 0.11), rust), lich * 0.35);
			// Short turf: a lighter olive-green than the tundra, in patches.
			vec3 tf = mix(vec3(0.155, 0.225, 0.095), vec3(0.235, 0.285, 0.120), clamp(0.5 + mid + fine, 0.0, 1.0));
			tf *= 1.0 + zs_fade(p.xz + 9.0, 0.9, fp) * 0.6 + zs_fade(p.xz, 3.0, fp) * 0.5;
			vec3 hi = mix(tf, st, stone);
			// The gentlest ground keeps the most turf; cold shade and damp darker.
			hi *= mix(vec3(1.0), vec3(0.94, 0.97, 1.04), smoothstep(0.0, -0.4, zs_sun_direction.y));
			albedo = mix(albedo, hi, clamp(bare, 0.0, 1.0));
		}
	}
	albedo = mix(albedo, sand, sandy * (1.0 - rocky * 0.5));
	// (With the bank's dirt, the bank's steep side is dirt too: the cliffs'
	// pale rock showed through it in a soft patch.)
	albedo = mix(albedo, bank_c, banked * (1.0 - rocky * 0.7 * (1.0 - river_bank_grit)));
	// Broken fringe of short turf and gravel above the waterline, even
	// where a steep cut would otherwise read as a continuous rock face.
	if (bank_study && r_here > 0.0 && r_out > 0.0 && r_out < 18.0) {
		float edge_m = r_out / clamp(length(r_bank_way), 1.0, 3.0);
		float rise = smoothstep(0.01, 0.42, edge_m);
		float lip = (1.0 - smoothstep(2.6, 4.8, edge_m)) * smoothstep(0.42, 0.80, n.y);
		float moss = trial_field(p.xz / 3.1 + 11.7) * 0.64 + trial_field(p.xz / 0.64) * 0.36;
		float tuft = smoothstep(0.22, 0.63, moss + edge_m * 0.21 - 0.43 * bar);
		vec3 turf = mix(vec3(0.055,0.086,0.027),vec3(0.19,0.225,0.082),moss);
		turf *= 1.0 + zs_fade(p.xz, 0.24, fp) * 0.66;
		albedo = mix(albedo,turf,tuft * rise * lip * 0.82);
	}
	// The Peak's valley floor: scree of granite on the boulder field; ice
	// down the icefall and the glacier, streaked along its flow and dirtied
	// toward its edges, its steep faces (crevasse walls, the icefall's
	// risers) a deep blue.
	if (max(pk.z, pk_scree) > 0.0) {
		// (On the ground's plan, not the sheared gxz: on a floor's ripples the shear
		// comes and goes, and it dragged this noise into rings.)
		vec2 sc = p.xz;
		float stones = peak_fade(sc + 3.1, 1.6, fp) + peak_fade(sc * 0.7 + 9.0, 6.0, fp);
		vec3 scree = mix(ROCK_PALE, ROCK, smoothstep(0.2, 0.8, peak_noise(sc / 13.0))) * vec3(0.95, 0.98, 1.02) * (1.05 + stones * 0.5);
		float sc_on = max(pk.z, pk_scree);
		albedo = mix(albedo, scree, max(pk.z * 0.9, pk_scree));
		if (ice_rubble > 0.0) albedo = mix(albedo, peak_ice_stones(sc, fp), ice_rubble);
		else albedo = mix(albedo, peak_ice_stones(sc, fp) * PEAK_FLOOR_PALE, sc_on * PEAK_FLOOR_STONES);
	}
	vec3 ice_glow = vec3(0.0);
	float ice_rough = 0.4;
	float ice_spec = 0.5;
	if (ice_gate > 0.0) {
		vec3 ice_col;
		vec3 ice_n = lit_n;
		bool ice_solid = peak_ice_solid > 0.5;
		// (max: under MSAA a pixel a triangle only clips reads its varyings past the
		// triangle, so a vertex colour of 0 runs negative, and pow of that is a NaN,
		// which the glow spread into a flare.)
		peak_ice_paint(p, n, eye, ice_frame, ice_flow, ice_more, fp, distance(p, CAMERA_POSITION_WORLD) * 0.0016, ice_solid ? pow(max(land_colour.r, 0.0), 0.45) : 0.5, ice_solid ? pow(max(land_colour.g, 0.0), 0.45) : 1.0, ice_solid ? land_colour.b : 0.0, ice_carve, ice_col, ice_n, ice_glow, ice_rough, ice_spec);
		albedo = mix(albedo, ice_col, pk.y);
		lit_n = normalize(mix(lit_n, ice_n, pk.y));
		ice_glow *= pk.y;
	} else if (pk.y > 0.0) {
		vec2 f = peak_frame.zw;
		vec2 flow = vec2(dot(p.xz, f), dot(p.xz, vec2(-f.y, f.x)));
		// (Each scale eases to its mean as the pixel outgrows it across the flow.)
		float streak = mix(zs_tnoise(vec2(flow.x / 140.0, flow.y / 11.0)), 0.5, smoothstep(3.0, 9.0, fp)) * 0.6
			+ mix(zs_tnoise(vec2(flow.x / 45.0, flow.y / 4.0)), 0.5, smoothstep(1.0, 3.5, fp)) * 0.4;
		vec3 ice = mix(vec3(0.36, 0.52, 0.62), vec3(0.58, 0.70, 0.78), smoothstep(0.3, 0.7, streak));
		ice = mix(ice, vec3(0.36, 0.35, 0.34), smoothstep(0.78, 1.0, pk.w) * 0.6 * (0.6 + 0.4 * zs_tnoise(gxz / 17.0)));
		ice = mix(ice, vec3(0.20, 0.38, 0.50), rocky);
		albedo = mix(albedo, ice, pk.y);
	}
	// The northern cirques hold snow below the summits, on broken
	// shelves and in the lee of the ridges. Leave the grassy saddle clear.
	float cirque = 0.0;
	if (upland_from_x > 0.0 && p.z < -255.0) {
		cirque = pass_basin(p.xz);
		// Lower snowline on the distant divide. On the walls, windblown
		// snow catches on ledges and in long, sloping gullies.
		float divide = smoothstep(2250.0,4420.0,-p.z);
		float shoulder = smoothstep(335.0,555.0,-p.z) * (1.0-smoothstep(715.0,1050.0,-p.z));
		float cold = smoothstep(560.0,1040.0,over + broad*150.0 + mid*55.0 + 126.0*divide + 179.0*shoulder);
		float lee = n.y + 0.10*n.x + 0.18*mid + 0.10*fine;
		float chute = er_vnoise(vec3((abs(p.x-8550.0)-p.y*0.32)/32.0, p.y/145.0, p.z/82.0));
		float drift = smoothstep(0.59,0.74,lee + 0.14*cold + 0.09*shoulder + 0.51*(chute-0.5));
		// A steep face sheds its snow even in the coldest pocket.
		drift *= mix(1.0,smoothstep(0.55,0.76,n.y),shoulder);
		// Wind packs snow into the sheltered benches above the cloud.
		float shelf = shoulder * smoothstep(464.0,603.0,over + mid * 47.0);
		float apron = smoothstep(0.67,0.86,n.y + (chute-0.5)*0.34 + fine*0.15);
		apron *= smoothstep(0.16,0.48,chute + 0.25*mid);
		snowy = max(snowy, cirque * max(smoothstep(0.25,0.82,cold) * drift,shelf*apron));
		// Let the snow soften bedding detail but retain the bench tilt.
		lit_n = normalize(mix(lit_n,n,snowy * shoulder * cirque * 0.92));
		albedo *= mix(vec3(1.0),vec3(0.54,0.68,0.95),cirque * rocky);
	}
	albedo = mix(albedo, snow, snowy);
	if (ps_on > 0.0) lit_n = normalize(mix(lit_n, ps_n, snowy * ps_on));
	vec2 pt_rw = vec2(0.0);
	if (peak_tarn.w > 0.5) albedo = peak_tarn_shore(albedo, p, fp, pt_rw);
	if (grass_skip == 2 && skip_grass) albedo = vec3(1.0, 0.0, 1.0);
	albedo = mix(albedo, vec3(luma(albedo)) * night_grade.yzw, night_grade.x);
	// The land wet (weather lane rain; nothing when dry).
	// (Not the bed under the sea: glossed there, it shone through shallow
	// water as a pale cyan-white sheet.)
	float soak = zs_weather.w * (1.0 - snowy) * smoothstep(-0.5, 0.1, over);
	if (sod_mask) {
		float brine = (1.0-smoothstep(5.0,11.0,over+mid*3.0))*rocky;
		soak = max(soak,brine);
		albedo *= mix(vec3(1.0),vec3(0.52,0.62,0.77),brine);
	}
	if (soak > 0.0) albedo = mix(albedo, mix(vec3(luma(albedo)), albedo, ZS_SOAK_RICH) * mix(ZS_SOAK_DARK.x, ZS_SOAK_DARK.y, rocky), soak);
	// Under a cloud's shadow the sun's share goes (the albedo the sun
	// lights), the sky's fill (the emission below) stays.
	float shade = zs_cloud_volume_shade(p);
	float shaded = shade * cloud_shade;
	// The land's own shade past the sun's map (land_horizon.gdshaderinc, off
	// unless --terrain-shadows): the sun's share, and the sky's fill below.
	vec2 horizon = zs_horizon_light(p, distance(p, CAMERA_POSITION_WORLD));
	// A wall the river runs against (r_steep above): the rock wet and darker a
	// ragged hand's breadth over the waterline (r_ragged, the water's own
	// ragged edge, so the band's top wanders).
	float r_damp = r_steep * r_here * r_level * (1.0 - smoothstep(-r_aa, r_aa, r_out)) * (1.0 - smoothstep(0.0, river_wall_damp.x * (1.0 + r_ragged), r_rise - river_wall.z));
	albedo *= 1.0 - river_wall_damp.y * r_damp;
	albedo *= 1.0 - 0.31 * tidal_wet;
	ALBEDO = (albedo + ps_glit * snowy * ps_on) * (1.0 - shaded) * horizon.x;
	// (The bank's damp band with grit: dull, not a wet sheen.)
	float wet_sand = max(sandy * smoothstep(0.7, 0.0, over) * step(-0.5, over) * mix(1.0, 0.45, sand_grit), damp * banked * mix(1.0, 0.25, river_bank_grit));
	ROUGHNESS = mix(mix(mix(mix(0.92, 0.82, rocky), 0.6, snowy), 0.35, wet_sand), 0.4, pk.y);
	ROUGHNESS = mix(ROUGHNESS, 0.39, tidal_wet);
	wet_sand = max(wet_sand,film);
	ROUGHNESS = mix(ROUGHNESS, 0.21, film);
	ROUGHNESS = mix(ROUGHNESS, pt_rw.x, pt_rw.y);
	SPECULAR = mix(mix(0.25, 0.35, rocky), 0.5, max(max(snowy, wet_sand), pk.y)) * (1.0 - shaded) * horizon.x;
	if (soak > 0.0) {
		ROUGHNESS = mix(ROUGHNESS, mix(ZS_SOAK_ROUGH.x, ZS_SOAK_ROUGH.y, rocky), soak);
		SPECULAR = mix(SPECULAR, mix(ZS_SOAK_SPEC.x, ZS_SOAK_SPEC.y, rocky) * (1.0 - shaded) * horizon.x, soak);
	}
	NORMAL =normalize((VIEW_MATRIX * vec4(lit_n, 0.0)).xyz);
	// The hemisphere fill, as the isles' surfaces take it (environment
	// ambient is off under LandscapeLighting).
	// (On the ground's ice by its own normal: its triangles' tilts aren't its shape,
	// and showed from the air as plates of grey and blue.)
	float fill_y = mix(n.y, lit_n.y, pk.y * peak_ice_on * (1.0 - step(0.5, abs(peak_ice_solid))));
	vec3 hemi = mix(zs_hemi_ground, zs_hemi_sky, fill_y * 0.5 + 0.5) * zs_hemi_energy / PI;
	float hollow = 0.85 + 0.15 * fill_y;
	// A cloud overhead takes a little of the sky's fill too.
	EMISSION = albedo * hemi * hollow * horizon.y * (1.0 - 0.2 * shade) + rock_glow * rocky * (1.0 - snowy) * (1.0 - pk.y) * (1.0 - pk_rock * 0.6);
	// Sky bounce from the inversion below the cliffs.
	if (cirque > 0.0) {
		float wall = cirque * (1.0-smoothstep(800.0,1290.0,-p.z)) * rocky;
		// The pale sky on the opposite wall reaches the inward folds.
		float facing = clamp(sign(8550.0-p.x)*lit_n.x,0.0,1.0);
		float rim = smoothstep(0.18,0.82,facing) * smoothstep(525.0,820.0,over);
		vec3 bounce = mix(vec3(0.053,0.066,0.115),vec3(0.28,0.21,0.22),rim);
		EMISSION += wall * (albedo + bounce) * hemi * (2.85 + 1.2*rim);
	}
	if (film > 0.0) {
		// Project the reflected view into the same cloud field as the sea.
		vec3 ray = reflect(normalize(p-CAMERA_POSITION_WORLD), normalize(mix(vec3(0.0,1.0,0.0),lit_n,0.26)));
		float glance = 1.0 - clamp(ray.y,0.0,1.0);
		float reflected = 0.76 * film * glance * glance * horizon.y;
		float cloud = zs_cloud_volume_shade(p + ray * ((20.0 - p.y) / max(0.04,ray.y)));
		ray.y = max(0.04,ray.y);
		vec3 blue = scene_linear_for_display(clamp(zsSkyGradient(ray),vec3(0.0),vec3(0.94))) * vec3(0.81,1.0,0.95);
		vec3 bright = hemi * 1.68 + zs_key_irradiance * max(zs_key_direction.y,0.0) * 1.56 / PI;
		ALBEDO *= 1.0 - reflected;
		EMISSION = mix(EMISSION, mix(blue,bright,smoothstep(0.04,0.83,cloud)),reflected);
	}
	// The rock's glow goes by its own face's turn from the sun, and knows nothing of
	// another wall's shadow: a Peak wall facing the sun in one fell to black.
	EMISSION += albedo * hemi * PEAK_CAST_FILL * rocky * pk_rock * (1.0 - snowy) * (1.0 - pk.y) * smoothstep(-0.05, 0.45, dot(lit_n, zs_sun_direction));
	if (ice_glow != vec3(0.0)) {
		ROUGHNESS = mix(ROUGHNESS, ice_rough, pk.y);
		SPECULAR = mix(SPECULAR, ice_spec * (1.0 - shaded) * horizon.x, pk.y);
		EMISSION += ice_glow * horizon.y * (1.0 - 0.2 * shade);
	}
	if (ps_on > 0.0) {
		// (A cap's thin cover is part snow, part ground: only the snow's share takes
		// the snow's extra fill, and near less of it than the Peak's, so a cap in
		// shade isn't a white sheet on a dark slope. The Peak's edge is crisp, so
		// it scales the whole.)
		vec3 sm_fill = mix(snow, vec3(luma(snow)) * night_grade.yzw, night_grade.x) * hemi * hollow * horizon.y * (1.0 - 0.2 * shade) * (PSNOW_FILL * mix(0.62, 1.0, sm_far) - 1.0) * snowy * ps_on;
		EMISSION = mix(psnow_emission(EMISSION, snowy * ps_on), EMISSION + sm_fill, sm_use);
	}
#ifndef ZS_DRY_LAND
	// (Land chunks no river reaches draw with ZS_DRY_LAND defined, without this
	// block: LandStream's dry material, EndlessLook.land_shader(). Its mere
	// presence cost every land pixel, river or not, about 1 ms a frame at
	// 2560x1438 on Nahanni: a static cost, it stayed with the block never run.)
	if (wet > 0.0) {
		// The river's water, as the sea draws it (endless_sea.gdshader): its
		// colour by the depth (faked from the way in from the bank), the bed
		// through the shallows, the sky mirrored by fresnel, the sun's path
		// and glitter, a pale line at the edge; ripples drifting down the
		// valley with the flow. Unlit, as the sea is: all in EMISSION.
		vec2 fl = river_flow;
		float spd = length(fl);
		vec2 dir = spd > 0.02 ? fl / spd : vec2(0.8, 0.6);
		float t = TIME;
		float speed = max(spd, 0.12) * river_flow_look.x;
		// How broken the water is (0 calm, 1 white water): by the current's
		// speed (the level's fall), more in riffle patches down any running
		// stretch, none in a still pool, and settling into the mouth.
		float rif = smoothstep(0.42, 0.66, ZS_EP_T(p.xz / river_riffle.x) * 0.7 + ZS_EP_T(p.xz / (river_riffle.x * 0.3) + 9.1) * 0.3);
		float running = smoothstep(0.45, 1.1, spd);
		float tb = smoothstep(river_rapids.x, river_rapids.y, spd) * (0.45 + 0.75 * rif) + rif * running * river_riffle.y;
		// (The mouth read from the drawn water's own height, not the level's
		// interpolation, which runs off to nothing toward a vertex out of
		// the river's reach.)
		float r_sea = river_mouth_blend * (1.0 - smoothstep(0.0, river_mouth_rise, over));
		tb = clamp(tb, 0.0, 1.0) * river_rapids.z * (1.0 - r_sea);
		vec2 slope = vec2(0.0);
		float rough = 0.0;
		float k0 = 1.0 - smoothstep(river_ripple_size.x * 0.04, river_ripple_size.x * 0.22, r_fp);
		float k1 = 1.0 - smoothstep(river_ripple_size.y * 0.04, river_ripple_size.y * 0.22, r_fp);
		float k2 = 1.0 - smoothstep(river_ripple_size.z * 0.04, river_ripple_size.z * 0.22, r_fp);
		// The live river's state, for the paint below (river_live 1).
		float live_foam = 0.0;
		float live_white = 0.0;
		float live_eddy = 0.0;
		vec2 live_vel = vec2(0.0);
		float live_phase = 0.0;
		vec3 live_dbg = vec3(-1.0);
		if (river_live > 0.5) {
			// The channel's own direction (it follows the meanders), turned
			// down the flow; across it, the bend's outside and the widening.
			vec2 tf = river_frame.xy;
			vec2 lt = dot(tf, tf) > 0.04 ? normalize(tf) : dir;
			float u = clamp(r_s / max(r_w, 0.01), 0.0, 1.0);
			float bend = river_frame.z;
			float widen = river_frame.w;
			float outside = bend * river.x;
			// Shear: fast in the middle, slow at the banks, faster round the
			// bend's outside (the river's speed already rises with its fall).
			float prof = mix(river_shear.x, river_shear.y, pow(max(1.0 - u * u, 0.0), river_shear.z));
			float v = spd * prof * (1.0 + clamp(outside * river_shear.w, -0.35, 0.35));
			// Eddies by the banks: inside a bend, where it widens, in patches;
			// the current there turns back and swirls (a stream function's curl).
			vec2 euv = p.xz / (river_eddy.z * 16.0) + vec2(0.31, 0.77);
			float eh = texture(river_live_height, euv).r;
			float eddy = smoothstep(0.55, 0.95, u) * clamp(smoothstep(0.0, 0.08, -outside) * 1.2 + smoothstep(0.55, 0.72, eh) * 0.7 + smoothstep(0.005, 0.04, widen) * 0.6, 0.0, 1.0);
			eddy *= smoothstep(0.12, 0.45, spd) * river_eddy.x;
			vec2 swirl = texture(river_live_normal, euv).xy * 2.0 - 1.0;
			live_vel = lt * v * (1.0 - eddy * river_eddy.y) + vec2(-swirl.y, swirl.x) * spd * eddy * river_eddy.w;
			live_eddy = eddy;
			float lv = length(live_vel);
			live_phase = texture(river_live_height, p.xz / (river_live_cycle.y * 16.0)).r;
			// The ripples ride the current: rougher where it runs fast, glassy
			// in the eddies and pools.
			float amp = mix(0.55, 1.35, smoothstep(0.15, 2.4, lv)) * (1.0 - 0.55 * eddy);
			if (river_fft > 0) {
				float s1 = river_fft_sizes.y * river_fft_use.x;
				float s2 = river_fft_sizes.z * river_fft_use.y;
				float kf1 = 1.0 - smoothstep(s1 * 0.03, s1 * 0.2, r_fp);
				float kf2 = 1.0 - smoothstep(s2 * 0.03, s2 * 0.2, r_fp);
				if (k0 > 0.0) slope += zs_live_flow(river_detail_a, p.xz, live_vel * 0.85, river_ripple_size.x, live_phase, t, dpx, dpy) * river_ripple_strength.x * 0.45 * k0 * amp;
				if (kf1 > 0.0) slope += zs_live_fft(1, p.xz, live_vel, river_fft_use.x, live_phase + 0.37, t, dpx, dpy) * river_fft_use.z * kf1 * amp;
				if (kf2 > 0.0) slope += zs_live_fft(2, p.xz + 7.0, live_vel * 1.1, river_fft_use.y, live_phase + 0.71, t, dpx, dpy) * river_fft_use.w * kf2 * amp;
				float a0 = river_ripple_strength.x * 0.45, a1 = river_fft_use.z * 0.35, a2 = river_fft_use.w * 0.35;
				rough = (a0 * a0 * (1.0 - k0) + a1 * a1 * (1.0 - kf1) + a2 * a2 * (1.0 - kf2)) * amp * amp;
			} else {
				if (k0 > 0.0) slope += zs_live_flow(river_detail_a, p.xz, live_vel * 0.85, river_ripple_size.x, live_phase, t, dpx, dpy) * river_ripple_strength.x * k0 * amp;
				if (k1 > 0.0) slope += zs_live_flow(river_detail_b, p.xz, live_vel, river_ripple_size.y, live_phase + 0.37, t, dpx, dpy) * river_ripple_strength.y * k1 * amp;
				if (k2 > 0.0) slope += zs_live_flow(river_detail_a, p.xz + 17.0, live_vel * 1.15, river_ripple_size.z, live_phase + 0.71, t, dpx, dpy) * river_ripple_strength.z * k2 * amp;
				rough = (river_ripple_strength.x * river_ripple_strength.x * (1.0 - k0) + river_ripple_strength.y * river_ripple_strength.y * (1.0 - k1)
					+ river_ripple_strength.z * river_ripple_strength.z * (1.0 - k2)) * amp * amp;
			}
			// Riffles: standing waves over a steep bed, at a narrowing, round a
			// bend, thicker on the gravel bars, with the ripples running through.
			float steep = smoothstep(river_live_riffle.x, river_live_riffle.y, spd);
			float bar = smoothstep(0.35, 0.75, texture(river_live_height, p.xz / (river_riffle_where.z * 16.0) + vec2(0.53, 0.11)).r);
			float riff = clamp(steep + smoothstep(0.01, 0.06, -widen) * river_riffle_where.x + smoothstep(0.004, 0.02, abs(bend)) * river_riffle_where.y
				+ river_riffle_where.w * smoothstep(0.4, 1.0, spd), 0.0, 1.4) * mix(0.2, 1.0, bar) * (1.0 - eddy) * (1.0 - 0.6 * pow(u, 4.0));
			// Their crests stand where the current's waves stand still (2 pi v^2 / g).
			float lam = clamp(6.2832 * spd * spd / 9.81, 0.7, 3.5);
			float kr = 1.0 - smoothstep(lam * 0.08, lam * 0.4, r_fp);
			float white_far = 0.12 * riff * steep;
			if (riff > 0.01 && kr > 0.0) {
				float crest;
				vec2 rs = zs_live_riffle(p.xz, lt, lam, dpx, dpy, t, crest);
				slope += rs * riff * river_live_riffle.z * kr;
				live_white = mix(white_far, smoothstep(0.78, 0.95, crest + riff * 0.08) * smoothstep(0.5, 1.1, riff) * steep, kr);
			} else {
				live_white = white_far;
			}
			live_white *= river_live_riffle.w;
			rough += riff * riff * river_live_riffle.z * river_live_riffle.z * 0.3 * (1.0 - kr);
			// Foam: flecks carried by the current, gathering at the banks, round
			// the bend's outside, in the eddies, below white water, and in
			// lines drawn out down the flow (held at a distance from the bank).
			float wob = texture(river_live_height, p.xz / 380.0).r;
			float lines = smoothstep(0.62, 0.74, texture(river_live_height, vec2(river.x / (max(r_w, 2.0) * 0.8 * 16.0) + wob * 0.2, 0.37)).r) * river_foam.w;
			float cover = clamp(smoothstep(0.65, 0.98, u) * river_foam.z * 0.8 + smoothstep(0.0, 0.1, outside) * 0.35 + eddy * river_foam.z * 0.7 + live_white * 1.6 + riff * 0.12 + lines * 0.6, 0.0, 1.0)
				* smoothstep(0.08, 0.35, spd);
			float fk = 1.0 - smoothstep(river_foam.y * 0.2, river_foam.y * 1.0, r_fp);
			float flecks = cover * 0.18;
			if (fk > 0.0 && cover > 0.02) {
				float cut = mix(1.02, 0.72, cover);
				flecks = mix(flecks, zs_live_flecks(p.xz, live_vel, river_foam.y, cut, live_phase * 0.7 + 0.2, t, dpx, dpy) * (0.5 + 0.5 * cover), fk);
			}
			// The white water: the crests' flecks thick, over a thin wash.
			live_foam = clamp(flecks * mix(river_foam.x, 1.0, live_white) + live_white * 0.3, 0.0, 1.0);
			if (river_live_debug == 1) live_dbg = vec3(max(outside * 10.0, 0.0), max(-outside * 10.0, 0.0), 0.0);
			else if (river_live_debug == 2) live_dbg = vec3(eddy);
			else if (river_live_debug == 3) live_dbg = vec3(riff, steep, bar);
			else if (river_live_debug == 4) live_dbg = vec3(length(live_vel) / 4.0, spd / 4.0, 0.0);
			else if (river_live_debug == 5) live_dbg = vec3(live_foam, cover, live_white);
		} else {
			if (k0 > 0.0) slope += zs_river_layer(river_detail_a, p.xz, dir, speed * 0.85, river_ripple_size.x, 0.0, t) * river_ripple_strength.x * k0;
			if (k1 > 0.0) slope += zs_river_layer(river_detail_b, p.xz, dir, speed, river_ripple_size.y, 0.37, t) * river_ripple_strength.y * k1;
			if (k2 > 0.0) slope += zs_river_layer(river_detail_a, p.xz + 17.0, dir, speed * 1.15, river_ripple_size.z, 0.71, t) * river_ripple_strength.z * k2;
			rough = river_ripple_strength.x * river_ripple_strength.x * (1.0 - k0) + river_ripple_strength.y * river_ripple_strength.y * (1.0 - k1)
				+ river_ripple_strength.z * river_ripple_strength.z * (1.0 - k2);
			// White water churns; and the surface leans down the fall (the level's
			// slope, from the speed as land_field's RIVER_FLOW makes it).
			float churn = 1.0 + tb * river_churn;
			slope *= churn;
			rough *= churn * churn;
			float fall = pow(max(spd - 0.35, 0.0) / 9.0, 2.0);
			slope -= dir * fall;
		}
		// The Braids. Fine glacial silt travels a little farther upstream
		// than the gravel. Stay clear of the handover to open sea.
		float braid_reach = 0.0;
		float braid_depth = 0.0;
		float braid_break = 0.0;
		float braid_foam = 0.0;
		vec2 braid_drift = vec2(0.0);
		if (upland_from_x > 0.0 && stream > 0.0) {
			braid_reach = stream * (1.0 - r_sea) * smoothstep(5220.0, 5510.0, p.x)
				* (1.0 - smoothstep(6430.0, 6850.0, p.x)) * smoothstep(5920.0, 6190.0, p.z)
				* (1.0 - smoothstep(7120.0, 7390.0, p.z));
		}
		if (braid_reach > 0.0) {
			// Follow the displaced gravel tails in pass_river.gd. These are
			// world positions after the river warp, not spline controls.
			vec2 q = p.xz + vec2(zs_fade(p.xz, 14.0, r_fp),zs_fade(p.zx, 10.0, r_fp))*7.0;
			float join = zs_braid_join(q, vec2(6312,6370), vec2(6215,6410));
			join = max(join, zs_braid_join(q, vec2(6150,6391), vec2(6010,6425)));
			join = max(join, zs_braid_join(q, vec2(5942,6694), vec2(5880,6740)));
			join = max(join, zs_braid_join(q, vec2(5910,6840), vec2(5838,6905)));
			join = max(join, zs_braid_join(q, vec2(5710,6855), vec2(5622,6908)));
			join = max(join, zs_braid_join(q, vec2(5612,6775), vec2(5502,6830)));
			join = max(join, zs_braid_join(q, vec2(5495,6810), vec2(5420,6870)));
			join = max(join, zs_braid_join(q, vec2(5385,6640), vec2(5340,6720)));
			// At a junction the winning channel can change within a single
			// triangle. Use bank distance for the shoal, independent of the
			// competing channel's signed bend and width.
			float fan = 5.0 + 16.0 * smoothstep(0.24, 0.88, ZS_EP_T(p.xz / 72.0 + vec2(2.7,7.3)) + 0.19 * shoal);
			braid_depth = max(-r_out, 0.0) / fan;
			float lip = 1.0 - smoothstep(0.07, 0.55, abs(braid_depth - 0.84));
			float run = smoothstep(0.12, 0.89, rif + 0.26 * zs_fade(p.xz, 15.0, r_fp));
			float wet_run = braid_reach * smoothstep(0.4, 4.2, -r_out);
			braid_break = wet_run * max(lip * run, join);
			braid_drift = zs_braid_drift(p.xz, dir, t, r_fp);
			float energy = wet_run * max(0.43 * run, max(lip * run, join));
			float kr = 1.0 - smoothstep(0.16, 0.94, r_fp);
			float crest = 0.5;
			if (energy > 0.01 && kr > 0.0 && river_live > 0.5) {
				vec2 ripple = zs_live_riffle(p.xz, dir, 2.25, dpx, dpy, t, crest);
				slope += ripple * energy * kr * 0.50;
			}
			// Fine spray breaks up the sheets near the pilot. Broader folds
			// carry their brightness after the bubbles are subpixel.
			vec2 sweep = p.xz + vec2(1.98,-1.45) * t;
			vec2 spray = mat2(vec2(0.6,0.8),vec2(-0.8,0.6)) * sweep;
			float curl = zs_fade(sweep, 0.64, r_fp) + 0.84 * zs_fade(spray, 0.23, r_fp);
			float far_run = smoothstep(0.06,0.66,r_fp);
			float lace = braid_drift.x + 0.81 * braid_drift.y + 0.72 * curl;
			float froth = smoothstep(0.30 - far_run*0.19, 0.64 - far_run*0.30, lace);
			float caps = smoothstep(0.68,0.90,crest + 0.30*curl + braid_drift.y*0.18) * kr;
			// Break up the thin tops across the current. Retain broad folds
			// between them instead of a grid of crossing white lines.
			caps *= smoothstep(-0.24, 0.16, braid_drift.x - 0.4 * curl);
			braid_foam = max(energy * froth, braid_break * caps) * (0.86 + 0.16 * curl);
		}
		// The rush (river_rush): how much (by the level's fall, a share on any
		// running stretch, none on still water, a lake, the mouth or an eddy)
		// and its streaks. The ripples calm under it: it is matte white water.
		float rush = 0.0;
		float rush_white = 0.0;
		float rush_fine = 0.5;
		if (river_rush > 0.0) {
			float running_r = smoothstep(0.25, 0.9, spd);
			rush = running_r * mix(river_rush_grade.z, 1.0, smoothstep(river_rush_grade.x, river_rush_grade.y, r_grade));
			// Patches down a reach a little rougher or calmer.
			rush *= mix(0.75, 1.15, ZS_EP_T(p.xz / 90.0 + 4.7));
			rush *= (1.0 - step(river_lake_w, r_w)) * (1.0 - r_sea) * (1.0 - live_eddy * 0.8) * river_rush;
			rush = clamp(max(rush, 0.78 * braid_break * river_rush), 0.0, 1.0);
			if (rush > 0.0) {
				vec2 vel = (river_live > 0.5 ? live_vel : dir * spd * mix(0.4, 1.0, smoothstep(r_w, r_w * 0.4, r_s)));
				float vv = length(vel);
				vec2 vdraw = vv > 1e-3 ? vel / vv * max(vv * river_rush_flow.x, 0.6) : vec2(0.0);
				vec3 keep = vec3(1.0 - smoothstep(river_rush_size.x * 0.15, river_rush_size.x * 0.6, r_fp),
					1.0 - smoothstep(river_rush_size.z * 0.15, river_rush_size.z * 0.6, r_fp),
					1.0 - smoothstep(river_rush_size.x * 0.6, river_rush_size.x * 2.4, r_fp));
				vec2 g = zs_river_rush(p.xz, river.x, vdraw, t, live_phase, keep);
				rush_fine = g.y;
				// The variance lost to the fade widens the edge, so far off the
				// white keeps its share as a soft wash (threads from the air).
				float lost = 1.0 - (keep.x * 0.5 + keep.y * 0.2 + keep.z * 0.3);
				float soft = 0.1 + lost * 0.3;
				// Thicker down the middle's fast water, thinner at the banks'
				// slow water, where the fringe takes over.
				float mid = smoothstep(r_w, r_w * 0.3, r_s);
				float th = mix(0.86, 0.5, rush * mix(0.6, 1.0, mid));
				rush_white = smoothstep(th - soft, th + soft, g.x) * river_rush_grade.w;
				// The white's own body: denser in its heart, thin at its edges,
				// and combed through by the fine threads (the water shows
				// between them), not a flat sheet.
				rush_white *= mix(0.5, 1.0, smoothstep(th, th + 0.18, g.x));
				rush_white *= mix(0.35, 1.0, smoothstep(0.32, 0.62, rush_fine));
				// Far off, where the streaks are below a pixel, the white's
				// share of the water as a wash, its tone streaks still in it:
				// from the air a running river is a pale thread.
				float cov = clamp(rush * mix(0.55, 0.9, mid) + (g.x - 0.5) * 1.2, 0.0, 1.0) * river_rush_grade.w;
				rush_white = mix(rush_white, cov, 1.0 - keep.x);
				slope *= 1.0 - 0.6 * rush;
				rough *= 1.0 - 0.6 * rush;
			}
		}
		// The wind on the water (wind_field): still water glassy in calm,
		// cat's paws on windy stretches (dark: their ripples dull the mirror).
		float paw = 0.0;
		if (zs_wind_on() && river_paws.x > 0.0) {
			float paw_reach = wind_h.y;
			float paw_ww = zs_wind_local_here(wind_h);
			float paw_pool = 1.0 - smoothstep(0.05, 0.3, spd);
			float paw_glass = (1.0 - smoothstep(river_paw_wind.z, river_paw_wind.w, paw_ww)) * paw_pool * river_paws.w * paw_reach;
			slope *= 1.0 - paw_glass;
			rough *= (1.0 - paw_glass) * (1.0 - paw_glass);
			paw = zs_paw_mask(p.xz, smoothstep(river_paw_wind.x, river_paw_wind.y, paw_ww)) * paw_reach;
			if (paw > 0.0) {
				slope += zs_paw_ripple(river_detail_b, p.xz, r_fp) * river_paws.x * paw;
				rough += river_paws.x * river_paws.x * paw * smoothstep(river_paw_ripple.y * 0.04, river_paw_ripple.x * 0.22, r_fp);
			}
		}
		// Above the pass, wind still breaks the sky reflection where the
		// river opens out and the current has died away.
		float basin = upland_from_x > 0.0 ? smoothstep(90.0, 180.0, r_w) : 0.0;
		if (basin > 0.0) {
			float gust = smoothstep(0.22, 0.76, ZS_EP_T(p.xz / 103.0 + t * 0.003));
			slope += zs_river_layer(river_detail_b, p.xz, vec2(0.8, 0.6), 0.68, 87.0, 0.35, t)
					* (0.035 + 0.075 * gust) * basin;
		}
		float rain_on = zs_rain_on_water(p.xz); // weather lane rain
		slope += zs_rain_pocks(p.xz, rain_on, r_fp, t);
		vec2 cap = zs_capillary(river_detail_b, p.xz, vec2(0.105,-0.061), t, dpx, dpy);
		slope += water_shimmer * cap * (0.54 + 0.46 * running) * (1.0 - smoothstep(0.016,0.09,r_fp));
		float hidden = hidden_count > 0 && abs(p.y - 460.0) < 2.0 && distance(p.xz,vec2(9918.0,4352.0))<340.0 ? basin : 0.0;
		slope *= 1.0-0.52*hidden*(1.0-rain_on);
		vec3 wn = normalize(vec3(-slope.x, 1.0, -slope.y));
		// Ease the broad distortion while keeping the short ripples in the mirror.
		vec2 mirrored_slope = mix(slope, slope * 0.74 + cap * 0.26 * (1.0 - smoothstep(0.016,0.09,r_fp)), water_shimmer);
		vec3 calm = normalize(vec3(-mirrored_slope.x * river_calm, 1.0, -mirrored_slope.y * river_calm));
		float d_in = max(-r_out, 0.0);
		// (On a wall, the way in is the way under the waterline, so the water
		// meets the rock with the banks' shallows and foam.)
		d_in = mix(d_in, min(d_in, max(river_wall.z - r_rise, 0.0) * 4.0), r_steep);
		// The depth swings down the river (bars and pools), shallower over a
		// riffle, so the shallows' band never runs even.
		float bars = mix(0.6, 1.45, ZS_EP_T(p.xz / 37.0 + 3.7));
		float depth = min(d_in * river_depth.x * bars, river_depth.y) * (1.0 - 0.4 * rif * running);
		// Shift the deep channel away from the bars. Keep the moving
		// streaks in pools as mineral colour, reserving white for rapids.
		if (basin > 0.0) {
			float shelf = smoothstep(12.0, 146.0, d_in * (0.45 + 1.1 * ZS_EP_T(p.xz / 136.0)));
			depth *= mix(1.0, 0.24 + 0.76 * shelf, basin);
		}
		float broken = smoothstep(0.025, 0.105, r_grade) * mix(0.23, 1.0, rif);
		if (stream > 0.0) {
			depth *= 1.0 - 0.63 * shoal;
			// Shoals retain more of the bed and run out into a blue pool.
			depth = mix(depth, min(river_depth.y, 2.8 * braid_depth) * (1.0 - 0.18 * rif), braid_reach);
			// Break long ribbons into drifting patches. A second, smaller
			// pattern erodes their edges and fades when seen from altitude.
			vec2 drift = p.xz - dir * t * 1.35;
			float churn = zs_fade(drift, 1.7, r_fp) + 0.68 * zs_fade(drift + dir * t * 0.44, 0.46, r_fp);
			float flecks = smoothstep(0.08, 0.35, churn);
			float aerated = max(broken, live_white * 0.65) * smoothstep(0.2, 1.6, d_in);
			float contact = smoothstep(0.08, 0.5, r_rise) * (1.0 - smoothstep(0.5, 1.25, r_rise));
			// Keep the coarser streaks when individual flecks fall below a pixel.
			aerated = max(aerated, braid_break);
			flecks = mix(flecks, 0.82, braid_break * smoothstep(0.08, 0.68, r_fp));
			rush_white *= mix(1.0, 0.08 + 0.82 * flecks, stream);
			live_foam = max(live_foam, stream * contact * flecks);
			live_foam *= mix(1.0, aerated * 0.36, stream);
			rush_white *= mix(1.0, aerated, stream);
			rush *= mix(1.0, aerated, stream);
			rush_white = max(rush_white, braid_foam);
			rush = max(rush, braid_foam);
			tb *= mix(1.0, aerated, stream);
		}
		float low = river_low_sun.x > 0.0 ? 1.0 - smoothstep(river_low_sun.y, river_low_sun.z, zs_key_direction.y) : 0.0;
		vec3 r_tint_sh = mix(river_tint_shallow, river_tint_low_sun, low);
		vec3 column = mix(r_tint_sh, river_tint_mid, smoothstep(0.0, river_tint_depths.x, depth));
		column = mix(column, river_tint_deep, smoothstep(river_tint_depths.x * 0.5, river_tint_depths.y, depth));
		column *= zs_palette_water;
		vec3 ambient = zs_hemi_sky * zs_hemi_energy / PI * zs_wx_water_fill(); // weather lane rain
		vec3 key = zs_key_irradiance * max(zs_key_direction.y, 0.0) / PI;
		vec3 light = (ambient + key * 0.8) * mix(river_light, river_low_sun.x, low);
		float through = depth / max(abs(eye.y), 0.15);
		vec3 seen = exp(-river_absorb * through) * exp(-depth / river_bed_fade);
		vec3 bed_c = mix(SAND * 0.75, ROCK_PALE, 0.35) * (ambient * 0.9 + key);
		if (river_live > 0.5) {
			// The live bed: sand and stones with dark weed, bent by the
			// ripples over it (more the deeper), the sun's caustics drifting
			// over it with the current; far off, its mean.
			vec2 bp = p.xz + slope * depth * river_bed.y;
			float keep_b = 1.0 - smoothstep(0.3, 2.5, fp);
			float stones = textureGrad(river_live_height, bp / (0.9 * 16.0) + vec2(0.17, 0.43), dpx / 14.4, dpy / 14.4).r;
			float weed = textureGrad(river_live_height, bp / (5.0 * 16.0) + vec2(0.71, 0.29), dpx / 80.0, dpy / 80.0).r;
			vec3 bed_t = mix(SAND * 0.75, ROCK_PALE, 0.35) * mix(1.0, 0.7 + 0.6 * stones, keep_b * river_bed.x);
			bed_t = mix(bed_t, vec3(0.09, 0.13, 0.07), smoothstep(0.58, 0.78, weed) * 0.55 * river_bed.x);
			float caus = 0.0;
			float kc = 1.0 - smoothstep(river_bed.w * 0.08, river_bed.w * 0.4, fp);
			if (kc > 0.0) {
				float sc = 1.0 / (river_bed.w * 16.0);
				vec2 drift = live_vel * 0.6;
				float c0 = t / 2.2 + live_phase;
				float f0 = fract(c0);
				float w0 = 1.0 - abs(2.0 * f0 - 1.0);
				float ca = textureGrad(river_live_height, (bp - drift * 2.2 * (f0 - 0.5) + vec2(t * 0.11, 0.0)) * sc + fract(floor(c0) * vec2(0.31, 0.67)), dpx * sc, dpy * sc).r;
				float cb = textureGrad(river_live_height, (bp - drift * 2.2 * (fract(c0 + 0.5) - 0.5) - vec2(0.0, t * 0.09)) * sc * 1.37 + fract(floor(c0 + 0.5) * vec2(0.53, 0.19)), dpx * sc * 1.37, dpy * sc * 1.37).r;
				float ra = pow(1.0 - abs(2.0 * ca - 1.0), 5.0);
				float rb = pow(1.0 - abs(2.0 * cb - 1.0), 5.0);
				caus = (ra * w0 + rb * (1.0 - w0)) * kc;
			}
			bed_c = bed_t * (ambient * 0.9 + key * (1.0 + caus * river_bed.z * 2.0));
		}
		if (stream > 0.0) {
			// Linear mineral colours. Suspended silt masks the riverbed
			// quickly at a grazing angle, leaving gravel in the shallows.
			vec3 silt = mix(vec3(0.126, 0.225, 0.19), vec3(0.023, 0.128, 0.123), smoothstep(0.0, 1.45, depth));
			silt = mix(silt, vec3(0.013, 0.076, 0.088), smoothstep(1.2, 4.5, depth));
			if (braid_reach > 0.0) {
				vec3 glacier = mix(vec3(0.108, 0.397, 0.397), vec3(0.036, 0.241, 0.294), smoothstep(0.0, 2.45, depth));
				glacier = mix(glacier, vec3(0.020, 0.107, 0.166), smoothstep(1.6, 4.7, depth));
				glacier *= 1.0 + 0.64 * braid_drift.x + 0.27 * braid_drift.y;
				glacier += vec3(0.035,0.112,0.115) * braid_break;
				silt = mix(silt, glacier, braid_reach);
			}
			silt *= 1.0 + 0.18 * (rush_fine - 0.5) + 0.14 * rif + 0.29 * (1.0 - braid_reach) * zs_fade(p.xz - dir * t, 2.7, r_fp);
			column = mix(column, silt * zs_palette_water, stream);
			light = mix(light, (ambient + key * 0.86) * 1.65, stream);
			seen *= exp(-stream * (1.35 * through + 0.64 * depth));
			bed_c = mix(bed_c, bank_c * (ambient + key), stream * banked);
		}
		vec3 water = column * light * (vec3(1.0) - seen) + bed_c * seen;
		dbg_b = depth;
		if (r_tint > 0.0) {
			// Toward the sea: the sea's colour (endless_sea.gdshader) for the
			// channel's real depth (land_field `_river`'s bed, deeper and
			// flatter at a mouth), seen as the sea sees the bed up the channel.
			float u = clamp(r_s / max(r_w, 0.01), 0.0, 1.0);
			// (Up the river, before the bed deepens, the faked depth.)
			// (Never under the land's floor below the sea, LandField RIVER_MOUTH_FLOOR.)
			float mid_bed = river_mouth_deep.x + river_mouth_deep.y * r_mouth;
			if (river_mouth_floor > 0.0) mid_bed = min(mid_bed, max(river.z - sea_y, 0.0) + river_mouth_floor);
			float real = mid_bed * (1.0 - pow(u, 2.0 + 2.0 * r_mouth));
			real = mix(depth, real, smoothstep(0.0, 0.6, r_mouth));
			dbg_a = real;
			float through_m = real / max(abs(eye.y), 0.15);
			// (The sea's waver, through the same exact hash.)
			float waver = river_waver_exact > 0
				? mix(0.8, 1.25, zs_noise_exact(p.xz * 0.03) * 0.7 + zs_noise_exact(p.xz * 0.11 + vec2(4.1, 7.3)) * 0.3)
				: mix(0.8, 1.25, zs_noise(p.xz * 0.03) * 0.7 + zs_noise(p.xz * 0.11 + vec2(4.1, 7.3)) * 0.3);
			float wd = max(real, through_m * 0.55) * waver;
			// (The sea over the mouth and its plume colours its water no deeper
			// than endless_sea's plume_depth; so does the river's last reach, so
			// the two agree where the sea fades in over it.)
			if (river_plume_depth > 0.0) wd = mix(wd, min(wd, river_plume_depth * waver), r_mouth);
			vec4 td = river_sea_tint_depths;
			vec3 sc = mix(r_tint_sh, river_tint_mid, smoothstep(0.0, td.y, wd));
			sc = mix(sc, river_tint_deep, smoothstep(td.y * 0.6, td.z, wd));
			sc = mix(r_tint_sh, sc, smoothstep(0.0, td.x, wd) * 0.6 + 0.4);
			sc *= zs_palette_water * river_sea_body;
			vec3 seen_m = exp(-river_absorb * through_m) * exp(-max(real, through_m * 0.4) / river_sea_bed_fade);
			vec3 bed_m = SAND_WET * 0.85 * (ambient + key);
			water = mix(water, sc * light * (vec3(1.0) - seen_m) + bed_m * seen_m, r_tint * river_mouth_tint);
		}
		// (Still water, a pond: no current to streak.)
		float still = 1.0 - smoothstep(0.05, 0.3, spd);
		vec3 white = vec3(0.9, 0.96, 1.0) * (ambient * 1.1 + key * 0.8);
		float line = 0.0;
		float sl = 0.0;
		if (river_live < 0.5) {
			// White water: the body aerated, paler and milkier.
			water = mix(water, white * 0.62 + column * light * 0.35, tb * 0.4);
			// Foam riding down the flow (zs_river_foam): over white water, in a
			// broken fringe along both banks (wider the rougher), and in a front
			// where the river meets the sea; on calm water only streak lines.
			float vspd = max(spd * river_flow_look.x, river_flow_look.y);
			float fringe = mix(river_bank_foam.x, river_bank_foam.y, tb) * (0.45 + 1.1 * ZS_EP_T(p.xz / 9.0 + 2.3)) + r_fp * 0.5;
			float at_bank = (1.0 - smoothstep(0.0, fringe, d_in)) * river_bank_foam.z;
			float front = river_mouth_foam * smoothstep(0.45, 0.72, r_sea) * (1.0 - smoothstep(0.82, 0.97, r_sea));
			float th = mix(1.05, 0.55, tb);
			th = min(th, mix(1.05, mix(0.6, 0.4, tb), at_bank));
			th = min(th, mix(1.05, 0.5, front));
			vec3 fm = zs_river_foam(p.xz, dir, vspd, t, th, r_fp);
			line = fm.x * mix(1.0, broken, stream);
			// Streak lines on the running water (paler threads drifting down).
			float streak = fm.y * river_streaks * smoothstep(0.15, 0.7, spd) * (1.0 - tb) * smoothstep(0.0, 2.0, d_in);
			water = mix(water, column * light * 1.5 + vec3(0.02), streak * 0.3);
			// The slicks: broad bands down the current, the body a shade lighter
			// or darker and the mirror glassier or duller.
			sl = (fm.z - 0.5) * 2.0 * (0.4 + 0.6 * running) * (1.0 - 0.7 * tb);
			water *= 1.0 + sl * river_slick.y;
		}
		// The ripples' faces: lighter toward the sun, darker away (the
		// sea's body_shade), so the chop reads where the mirror is dim.
		water *= 1.0 + clamp(dot(slope, -normalize(zs_sun_direction.xz + vec2(1e-4))) * 2.5, -0.45, 0.45) * river_body_shade;
		// The water look: the ripples by the eye's side of them, as a mirror's
		// (endless_sea's view_shade), not lit by the sun as a solid's.
		if (river_view_shade > 0.0) water *= 1.0 + clamp(dot(slope, normalize(eye.xz + vec2(1e-4))) * 2.5, -0.4, 0.4) * river_view_shade * (1.0 - 0.46 * water_shimmer);
		water *= 1.0 - 0.4 * shaded;
		water *= 1.0 - river_paw_dark * paw;
		// The live river's foam and white water.
		if (river_live > 0.5 && live_foam > 0.0) {
			vec3 froth = vec3(0.92, 0.96, 1.0) * (ambient * 1.15 + key * 0.85);
			water = mix(water, froth, live_foam * 0.8);
		}
		// The rush: the body aerated, paler and milkier as the falls' thin
		// water between surges; then the white streaks, a little darker in their
		// fine grain (the falls' thin dark streaks) and in shade.
		if (rush > 0.0) {
			// (As bright and as cool a white as the falls' in the same light.)
			// The falls' white is the light's brightness more than its hue: the
			// low sun's gold on the river's foam read as cream.
			vec3 lit_r = ambient * 1.5 + key;
			vec3 froth_r = vec3(0.93, 0.97, 1.0) * mix(lit_r, vec3(luma(lit_r)), 0.7);
			water = mix(water, froth_r * 0.5 + column * light * 0.45, rush * 0.22);
			vec3 streak_c = froth_r * (0.78 + 0.3 * rush_fine) * (1.0 - 0.35 * shaded);
			water = mix(water, streak_c, rush_white);
		}
		// Lily pads on still water: a pad in most cells of a cluster, through
		// the shallow ring; far off, the clusters' mean green.
		float pad = 0.0;
		if (still > 0.0 && river_pads.x > 0.0 && d_in > 0.5) {
			float cluster = smoothstep(0.52, 0.72, zs_tnoise(p.xz / 7.0 + 2.3)) * smoothstep(0.6, 1.8, d_in) * (1.0 - smoothstep(4.5, 7.5, d_in)) * still * river_pads.x * (1.0 - river_pad_mouth * r_tint);
			if (cluster > 0.0) {
				vec2 g = p.xz / river_pads.y;
				vec2 cell = floor(g);
				vec2 h = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
				vec2 q = g - cell - (vec2(0.5) + (fract(h * 7.31 + 0.17) - 0.5) * 0.62);
				float rad = river_pads.z * mix(0.8, 1.35, h.y);
				float aa = max(fp / river_pads.y, 0.01);
				// The notch: a wedge cut to the middle.
				float ang = atan(q.y, q.x) - h.x * 6.2832;
				float notch = smoothstep(0.1, 0.22, abs(mod(ang + 3.14159, 6.2832) - 3.14159));
				float one = (1.0 - smoothstep(rad - aa, rad + aa, length(q))) * mix(notch, 1.0, smoothstep(0.02, 0.06, aa)) * step(h.x, 0.8);
				// Far off, the mean cover.
				pad = mix(one, 0.3, smoothstep(0.1, 0.4, aa)) * smoothstep(0.0, 0.2, cluster);
				vec3 pc = river_pad_colour * (0.75 + 0.45 * h.y) * (ambient + key * 0.9);
				// The odd flower in its middle.
				float bloom = (1.0 - smoothstep(rad * 0.28 - aa, rad * 0.28 + aa, length(q + vec2(0.0, rad * 0.15)))) * step(0.86, h.y) * (1.0 - smoothstep(0.03, 0.08, aa));
				pc = mix(pc, vec3(0.95, 0.78, 0.82) * (ambient + key), bloom);
				water = mix(water, pc, pad);
			}
		}
		float skin = line;
		if (river_live > 0.5) {
			// The pale line at the edge, lapping, broken; far off a soft rim.
			float lap = river_edge * (0.6 + 0.4 * zs_tnoise(p.xz / 23.0)) * (0.85 + 0.15 * sin(t * 0.8 + zs_tnoise(p.xz * 0.15) * 6.2832)) + r_fp * 0.5;
			line = (1.0 - smoothstep(0.0, lap, d_in)) * mix(0.25 + 0.3 * zs_tnoise(p.xz * 0.35 - dir * t * 0.3), 0.3, smoothstep(0.3, 1.5, r_fp));
			line *= mix(1.0, 0.35 * broken, stream);
			water = mix(water, white, line * 0.7);
			skin = max(line, live_foam);
		} else {
			water = mix(water, white * (1.0 - 0.4 * shaded), line * 0.9);
		}
		// (The rush is matte: its white and much of its aerated body take no
		// mirror, path or glint.)
		skin = max(skin, max(rush_white, rush * 0.3));
		vec3 refl = reflect(-eye, calm);
		refl.y = abs(refl.y);
		vec3 sky = clamp(zsSkyGradient(refl), vec3(0.0), vec3(0.98));
		// Low in the mirror stand the banks and the valley's sides, not the
		// open sky (there is no screen march on the ground): a dim green-grey
		// band toward the horizon of the reflection.
		vec3 shore_tone = zs_scene_to_display((ambient * 0.9 + key * 0.35) * vec3(0.16, 0.22, 0.12));
		sky = mix(sky, shore_tone, smoothstep(river_shore_mirror.x, river_shore_mirror.y, refl.y) * river_shore_mirror.z);
		// The bank itself in the mirror (river_bank_mirror): where the
		// reflected ray, followed over the water, meets the bank's side
		// before it clears the bank's height, the water shows the bank, dark;
		// so a band lies under the far bank, wider the lower the eye.
		if (river_bank_mirror.y > 0.0) {
			float flat_len = max(length(refl.xz), 1e-3);
			float toward = clamp(dot(refl.xz / flat_len, r_bank_way), -1.0, 1.0);
			float reach = min(d_in / max(toward, 0.05), max(2.0 * r_w - d_in, 0.0) / max(-toward, 0.05));
			float tall = river_bank_mirror.x * mix(0.5, 1.5, zs_tnoise(p.xz / 11.0 + 5.1));
			float in_bank = 1.0 - smoothstep(0.6, 1.4, refl.y / flat_len * reach / tall);
			sky = mix(sky, shore_tone, in_bank * river_bank_mirror.y);
		}
		// The cloud field mirrored, as the sea has it (endless_sea.gdshader):
		// where the reflected ray meets the clouds' height, the shade map's
		// spot under that cloud along the sun's line.
		if (zs_cloud_shadow_at.w > 0.0 && refl.y > 0.02) {
			const float CLOUD_Y = 20.0;
			vec3 c = p + refl * ((CLOUD_Y - p.y) / refl.y);
			vec3 l = zs_cloud_shadow_light.xyz;
			vec2 q = c.xz - l.xz / max(l.y, 0.12) * (CLOUD_Y - zs_cloud_shadow_light.w);
			vec2 cuv = (q - zs_cloud_shadow_at.xy) / max(zs_cloud_shadow_at.z, 1.0);
			if (all(greaterThan(cuv, vec2(0.0))) && all(lessThan(cuv, vec2(1.0)))) {
				vec2 texel = 2.5 / vec2(textureSize(zs_cloud_shadow, 0));
				float thick = 0.0;
				for (int k = 0; k < 4; k++) {
					vec2 o = vec2(k % 2 == 0 ? -1.0 : 1.0, k < 2 ? -1.0 : 1.0) * texel;
					vec3 cs = texture(zs_cloud_shadow, cuv + o).rgb;
					thick += 0.25 * (1.0 - cs.g * cs.r);
				}
				vec2 rim = min(cuv, 1.0 - cuv);
				float far_c = 1.0 - smoothstep(600.0, 2200.0, length(c.xz - p.xz));
				float cloud = smoothstep(0.0, 1.0, thick) * 0.8 * smoothstep(0.0, 0.08, min(rim.x, rim.y)) * far_c;
				vec3 lit_cloud = zs_scene_to_display((ambient * 1.6 + key * 0.9) * vec3(1.0, 0.99, 0.97));
				sky = mix(sky, lit_cloud, cloud * river_cloud_mirror * (1.0 - 0.72 * hidden));
			}
		}
		sky *= zs_wx_mirror(); // weather lane rain
		float fres = river_fresnel.x + (1.0 - river_fresnel.x) * pow(1.0 - max(dot(eye, calm), 0.0), river_fresnel.y);
		fres = clamp(fres * (1.0 + sl * river_slick.z), 0.0, 1.0);
		fres *= 1.0 - river_paws.z * paw;
		fres *= 1.0 - stream * (0.55 + 0.21 * broken);
		// Sunlight in suspended glacial flour, strongest in the deep runs.
		if (valley_run > 0.0) {
			float silt = valley_run * smoothstep(0.0,9.0,d_in) * (1.0-skin);
			water += (ambient + 0.58*key)*vec3(0.054,0.158,0.193)*silt;
		}
		vec3 disp = mix(zs_scene_to_display(water), sky, fres * (1.0 - skin) * (1.0 - pad));
		if (hidden > 0.0) {
			vec2 local = p.xz-vec2(9918.0,4352.0);
			float rim = max(0.0, dot(normalize(refl.xz+vec2(0.0001)),vec2(0.58,-0.82)));
			float ridge = 0.036 + rim*0.12 + 0.022*sin(refl.x*18.0+local.x*0.014);
			float sunlit = smoothstep(-0.15,0.38,zs_sun_direction.y);
			vec3 blue = vec3(0.24,0.46,0.72)*sunlit;
			sky = mix(sky,blue,0.43*sunlit);
			float haze = 1.0-smoothstep(ridge-0.06,ridge+0.06,refl.y);
			vec3 rock = zs_scene_to_display((ambient+key*0.36)*vec3(0.20,0.21,0.22));
			sky = mix(sky,rock,0.38*haze);
			vec2 wave = vec2(sin(p.x*0.32+p.z*1.3+t),cos(p.x*0.73-p.z*2.9+t*1.1));
			float grove = hidden_mirror(normalize(refl+vec3(wave.x,wave.y,wave.x)*0.0035),p.xz);
			float body = smoothstep(0.0,11.0,d_in);
			vec3 ink = mix(zs_scene_to_display(water),zs_scene_to_display((ambient+0.20*key)*vec3(0.028,0.102,0.195)),body*0.85);
			vec3 lake = mix(ink,sky,clamp(0.20+0.45*fres,0.0,0.85));
			lake += vec3(0.0,0.029,0.062)*sunlit;
			lake = mix(lake,shore_tone*vec3(0.50,0.79,0.85)+vec3(0.016,0.045,0.07)*sunlit,grove*0.77);
			disp = mix(disp,lake,hidden*smoothstep(0.0,3.0,d_in)*(1.0-0.7*skin));
		}
		// (The water look: the path off the calmer normal, broken into the
		// facets of the full one that catch the sun, not soft white blobs.)
		vec3 path_n = normalize(mix(vec3(0.0, 1.0, 0.0), calm, 1.0 - river_path_break * 0.7));
		vec3 source;
		float sparkle_gain;
		bool lunar;
		vec4 path = zs_water_path(eye, path_n, wn, river_path_break, 1.0, source, sparkle_gain, lunar);
		disp = mix(disp, path.rgb, (1.0 - 0.3 * water_shimmer) * path.a * (1.0 - shaded) * (1.0 - skin) * (1.0 - pad) * (1.0 - 0.6 * paw));
		float spark = smoothstep(0.9993, 0.99955, dot(reflect(-eye, wn), source)) * (0.0025 / (0.0025 + rough));
		float flicker = zs_water_shimmer(p.xz,eye,wn,source,t,r_fp);
		spark = mix(spark, 0.63 * spark + flicker * (1.0 - rain_on), water_shimmer);
		spark *= zs_celestial_clear * sparkle_gain * (1.0 - shaded) * (1.0 - skin) * (1.0 - pad);
		vec3 glint_c = lunar ? vec3(0.81, 0.91, 1.0) : zs_glint(mix(vec3(1.0, 0.62, 0.35), vec3(1.0, 0.98, 0.9), smoothstep(0.02, 0.5, zs_sun_direction.y)));
		disp = mix(disp, glint_c, clamp(spark, 0.0, 1.0));
		disp = zs_rain_beaten(disp, sky * 0.5 + vec3(0.45), p.xz, rain_on, r_fp, t); // weather lane rain
#ifdef ZS_LAND_OLD
		if (peak_tarn.w > 0.5) disp = mix(disp, peak_tarn_water(p, eye, r_fp, t, ambient, key, shaded), peak_tarn_in(p.xz));
#else
		// (The tarn's water worked out only on the tarn: elsewhere its share is 0.)
		if (peak_tarn.w > 0.5) {
			float pt_in = peak_tarn_in(p.xz);
			if (pt_in > 0.0) disp = mix(disp, peak_tarn_water(p, eye, r_fp, t, ambient, key, shaded), pt_in);
		}
#endif
		vec3 water_em = scene_linear_for_display(clamp(disp, vec3(0.0), vec3(1.0)));
		ALBEDO = mix(ALBEDO, vec3(0.0), wet);
		SPECULAR = mix(SPECULAR, 0.0, wet);
		EMISSION = mix(EMISSION, water_em, wet);
		if (live_dbg.x >= 0.0) EMISSION = mix(EMISSION, live_dbg, wet);
	}
#endif
	// The haze, with its height term (shaders/endless_height_haze.gdshaderinc).
	vec4 land_haze = zs_land_haze(VERTEX, world_position.y, INV_VIEW_MATRIX);
	// The basalt stands in the towers' own haze (their PAINT's haze_height).
	if (pk_dark > 0.0) {
		float land_up = smoothstep(haze_height.x, haze_height.x + haze_height.y, over + haze_height.w);
		float dark_up = smoothstep(PEAK_BASALT_HAZE.x, PEAK_BASALT_HAZE.y, over + haze_height.w);
		land_haze.a *= mix(1.0, (1.0 - dark_up * PEAK_BASALT_HAZE.z) / max(1.0 - land_up * haze_height.z, 0.01), pk_dark);
	}
	if (cirque > 0.0) {
		float reach = length(VERTEX);
		float light = cirque * smoothstep(-0.065,0.11,zs_sun_direction.y) * zs_celestial_clear;
		vec4 air = pass_air(p,reach);
		// Moist air rises out of the notch below the benches. Keep the
		// rock clear at wing distance, even inside this band.
		float notch = (1.0-smoothstep(450.0,745.0,over)) * (1.0-smoothstep(820.0,1210.0,-p.z));
		float mist = notch * smoothstep(45.0,430.0,reach);
		air.a += 0.40 * mist;
		air.rgb = mix(air.rgb,scene_linear_for_display(vec3(0.65,0.66,0.83)),mist);
		land_haze.rgb = mix(land_haze.rgb,air.rgb,light * smoothstep(0.0,540.0,reach));
		land_haze.a = mix(land_haze.a,max(land_haze.a,air.a*(1.0-0.33*snowy)),light);
	}
	// From the floodplain, separate the far ridges from the limestone
	// at the bend. Leave nearby rock and the view above the valley clear.
	if (upland_from_x > 0.0) {
		vec3 cam = CAMERA_POSITION_WORLD;
		float bowl = 1.0-smoothstep(0.51,1.0,length((cam.xz-vec2(7730.0,5940.0))/vec2(960.0,870.0)));
		bowl *= (1.0-smoothstep(135.0,405.0,cam.y))*smoothstep(-0.06,0.32,zs_sun_direction.y);
		float air = bowl*smoothstep(300.0,1290.0,length(VERTEX));
		land_haze.rgb = mix(land_haze.rgb,scene_linear_for_display(vec3(0.32,0.53,0.69)),0.76*air);
		land_haze.a += (1.0-land_haze.a)*0.40*air;
	}
	FOG = land_haze;
	// (Debug: the river's per-vertex inputs in bands; 1 distance, 2 width,
	// 3 level over the sea, 4 flow, 5 mouth/tint/wet.)
	if (river_mouth_debug > 0) {
		vec3 dc = vec3(0.0);
		if (river_mouth_debug == 1) dc = vec3(fract(river.x / 2.0), step(0.0, river.x) * 0.5, clamp(abs(river.x) / 60.0, 0.0, 1.0));
		else if (river_mouth_debug == 2) dc = vec3(fract(river.y / 2.0), clamp(abs(river.y) / 40.0, 0.0, 1.0), step(0.0, river.y) * 0.5);
		else if (river_mouth_debug == 3) dc = vec3(fract((river.z - sea_y) / 0.5), clamp((river.z - sea_y) / 10.0, 0.0, 1.0), step(river.z - sea_y, -5.0));
		else if (river_mouth_debug == 4) dc = vec3(river_flow * 0.25 + 0.5, fract(length(river_flow) * 4.0));
		else if (river_mouth_debug == 5) dc = vec3(r_mouth, r_tint, wet);
		else if (river_mouth_debug == 6) dc = vec3(fract((p.y - sea_y) / 0.25), clamp(-(p.y - sea_y) / 5.0, 0.0, 1.0), clamp((p.y - sea_y) / 5.0, 0.0, 1.0));
		else if (river_mouth_debug == 7) dc = vec3(fract(dbg_a / 0.5), clamp(dbg_a / 5.0, 0.0, 1.0), fract(dbg_b / 0.5));
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = dc;
		FOG = vec4(0.0);
	}
#ifdef ZS_SEABED_CHEAP
	}
#endif
}

// Godot's own lighting as the default does it (a light() replaces it), with
// the sun's shade lifted (grass_shade.gdshaderinc).
void light() {
	vec3 d;
	vec3 s;
	zs_grass_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ROUGHNESS, 0.25, d, s);
	DIFFUSE_LIGHT += d;
	SPECULAR_LIGHT += s * land_specular_share;
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += zs_grass_shade_lift(LIGHT_COLOR, zs_hemi_sky, 1.0 - ATTENUATION * smoothstep(0.0, 0.2, dot(NORMAL, LIGHT)), (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y);
}
