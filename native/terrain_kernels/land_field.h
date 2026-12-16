// The endless land's field in C++ (docs/design/endless-flight/native-land-handoff.md):
// scripts/endless/land_field.gd's GDScript field (its inner class `GDField`)
// line for line, so a seed grows the same land natively or in GDScript.
// LandField (GDScript) stays the public face and calls this through
// ZenScapeLandField (kernels.cpp) when the library is built.
//
// Matching GDScript's numbers: GDScript's own numbers are doubles; Vector2,
// Vector3, Color and PackedFloat32Array hold floats (real_t = float), and a
// double meeting a vector is narrowed first, as the engine's Variant
// operators do. The helpers below (V2, V3, C4) do just that, in the same
// order. FastNoiseLite is the engine's own copy, asked with float
// coordinates as get_noise_2d is.
//
// Repeatable on every machine: no clock, no thread state, no uninitialised
// memory, and (unless `libm` is set, to check against GDScript bit for bit
// on one machine) exp/pow/sin/cos are land_math.h's, not the C runtime's.
// Built with contraction off (SConstruct), so no fused multiply-add.
//
// A new feature: add its knob (a member, set by `configure`), its noise (a
// salt not used yet), and its maths where the GDScript field had it, then
// mirror it in GDField (or make it native-only: see the handoff).
#pragma once

#include "FastNoiseLite.h"
#include "land_math.h"
#include <cmath>
#include <cstdint>
#include <limits>
#include <memory>
#include <mutex>
#include <vector>

namespace zsland {

using FNL = fastnoiselite::FastNoiseLite;
constexpr double INF = std::numeric_limits<double>::infinity();
constexpr double TAU = 6.2831853071795864769252867666;

// --- GDScript's scalar utility functions (doubles) ---------------------------------
inline double minf(double a, double b) { return a < b ? a : b; }
inline double maxf(double a, double b) { return a > b ? a : b; }
inline double clampf(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double lerpf(double a, double b, double t) { return a + (b - a) * t; }
inline double absf(double v) { return std::fabs(v); }
inline double signf(double v) { return v > 0 ? 1.0 : (v < 0 ? -1.0 : 0.0); }
inline int64_t floori(double v) { return int64_t(std::floor(v)); }
inline bool is_equal_approx(double a, double b) {
	if (a == b) return true;
	double tolerance = 0.00001 * std::fabs(a);
	if (tolerance < 0.00001) tolerance = 0.00001;
	return std::fabs(a - b) < tolerance;
}
inline double smoothstep(double from, double to, double s) {
	if (is_equal_approx(from, to)) {
		if (from <= to) return s <= from ? 0.0 : 1.0;
		return s <= to ? 1.0 : 0.0;
	}
	double t = clampf((s - from) / (to - from), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

// --- Engine vectors (floats) --------------------------------------------------------
struct V2 {
	float x = 0, y = 0;
	V2() = default;
	V2(double px, double py) : x(float(px)), y(float(py)) {}
	static V2 of(float px, float py) { V2 v; v.x = px; v.y = py; return v; }
	V2 operator+(const V2 &o) const { return of(x + o.x, y + o.y); }
	V2 operator-(const V2 &o) const { return of(x - o.x, y - o.y); }
	V2 operator*(double s) const { const float f = float(s); return of(x * f, y * f); }
	V2 operator/(double s) const { const float f = float(s); return of(x / f, y / f); }
	float length() const { return std::sqrt(x * x + y * y); }
	V2 normalized() const {
		if (!std::isfinite(x) || !std::isfinite(y)) return of(0, 0);
		float l = x * x + y * y;
		if (l == 0) return of(0, 0);
		l = std::sqrt(l);
		return of(x / l, y / l);
	}
	V2 lerp(const V2 &to, double w) const {
		const float t = float(w);
		return of(x + (to.x - x) * t, y + (to.y - y) * t);
	}
};
struct V3 {
	float x = 0, y = 0, z = 0;
	V3() = default;
	V3(double px, double py, double pz) : x(float(px)), y(float(py)), z(float(pz)) {}
	V3 lerp(const V3 &to, double w) const {
		const float t = float(w);
		V3 r;
		r.x = x + (to.x - x) * t;
		r.y = y + (to.y - y) * t;
		r.z = z + (to.z - z) * t;
		return r;
	}
	V3 normalized() const {
		V3 r;
		if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z)) return r;
		const float x2 = x * x, y2 = y * y, z2 = z * z;
		float l = x2 + y2 + z2;
		if (l == 0) return r;
		l = std::sqrt(l);
		r.x = x / l;
		r.y = y / l;
		r.z = z / l;
		return r;
	}
};
struct C4 {
	float r = 0, g = 0, b = 0, a = 1;
	C4() = default;
	C4(double pr, double pg, double pb) : r(float(pr)), g(float(pg)), b(float(pb)), a(1.0f) {}
	C4 lerp(const C4 &to, double w) const {
		const float t = float(w);
		C4 c;
		c.r = r + (to.r - r) * t;
		c.g = g + (to.g - g) * t;
		c.b = b + (to.b - b) * t;
		c.a = a + (to.a - a) * t;
		return c;
	}
};

class LandField {
public:
	// --- Constants (land_field.gd; Vector2 constants as floats) ----------------------
	static constexpr double SEA_Y = -40.0;
	// The land recipe (land_field.gd recipe_defaults(); the world profile's `land`,
	// read in `configure`): members, not constants, at wilderness's values.
	double CONTINENT = 3600.0, CONTINENT_SWING = 70.0, CONTINENT_LIFT = 14.0, LOWLAND = 26.0;
	double HILLS = 320.0, HILL_TALL = 16.0;
	// The sea round a world with an edge (half 0: none).
	double COAST_X = 0.0, COAST_Z = 0.0, COAST_HALF = 0.0, COAST_CORNER = 0.0, COAST_RAMP = 1.0, COAST_DEPTH = 0.0, COAST_WOBBLE = 0.0;
	double RIM_TALL = 0.0, RIM_RAMP = 1.0;
	// land_field.gd `r_vale`: rows of 9 floats (x, z, floor, half-width, new line, wall left, wall right, way along, spurs).
	std::vector<float> vale, vale_widths;
	double FAR_SIDE = 0.0, HIDDEN = 0.0, NARROWS = 0.0, GARDEN = 0.0, VALE_SHORE = 0.0, vale_width = 0.0;
	double VALE_SLOPE = 0.3, VALE_EASE = 400.0, VALE_KEEP = 0.12, VALE_WARP = 0.0, VALE_RIVER = 0.0;
	// Set by vale_at: the signed distance from the nearest line, its way down.
	double vale_r = INF, vale_dx = 0.0, vale_dz = 0.0, vale_rock = 0.0, vale_wedge = 0.0, vale_busy = 0.0;
	// land_field.gd `r_vale_wall`, `r_vale_knoll`, `r_vale_wedge`.
	double VALE_WALL = 70.0, VALE_KNOLL = 0.0;
	std::vector<float> vale_wedges;
	// land_field.gd `r_vale_relief`, `r_vale_foot`, `r_vale_talus`, `r_vale_hummock`
	// (m, 0 off) and `r_vale_fins` (rows of 12: x, z, heading, length, base width,
	// top width, height, bend, face, notch at, notch half-width, notch floor).
	double VALE_RELIEF = 0.0, VALE_FOOT = 0.0, VALE_TALUS = 0.0, VALE_HUMMOCK = 0.0;
	// land_field.gd `r_vale_hills` and `r_vale_hills_keep` (hill country, version 12),
	// HILLS_LIFT, HILLS_SQUASH, HILLS_RIM; `vale_lift` its `_vale_lift`, `rim_add` its `_rim_add`.
	double VALE_HILLS = 0.0;
	std::vector<float> vale_hills_keep;
	static constexpr double HILLS_LIFT_X = 50.0, HILLS_LIFT_Y = 140.0, HILLS_SQUASH_X = 40.0, HILLS_SQUASH_Y = 0.35, HILLS_RIM_X = 0.02, HILLS_RIM_Y = 0.3, HILLS_FIN_CLEAR = 80.0;
	double vale_lift = 0.0, rim_add = 0.0;
	std::vector<float> vale_fins;
	// Each fin's world box (x0, z0, x1, z1) and heading (cos, sin) (fin_boxes).
	std::vector<double> fin_box, fin_cs;
	// Set by fins_at: how much of the last point is a fin's sheer rock.
	double fin_rock = 0.0;
	// Set by broad: how far the rim's foot was pushed out at the point.
	double foot_push = 0.0;
	// Set by fins_at: the plunge pools' dig at the point (m, 0 or less).
	double fin_dig = 0.0;
	// Set by vale_at: the nearest line's index and the way along it (land_field.gd
	// `_vale_line`, `_vale_way`); by knolls_at: a knoll's bare rock there.
	int64_t vale_line_i = 0;
	double vale_way = 0.0, knoll_rock = 0.0;
	// land_field.gd `r_vale_scarps` (rows of 7: x, z, heading, half span, height,
	// front, back), each one's box and heading (scarp_boxes), its rock (scarps_at).
	std::vector<float> vale_scarps;
	std::vector<double> scarp_box, scarp_cs;
	double scarp_rock = 0.0;
	// land_field.gd `r_vale_blocks` (rows of 24: x, z, radius, height (under 0 a
	// scar), heading's cos and sin, stretch, round, tilt across and along, power,
	// sink (under 0 a heap: the tallest one there lifts the blocks), 6 facets' normals over their distance), bucketed on BLOCK_CELL m
	// cells (block_cells: cell c's rows block_list[block_start[c] ..
	// block_start[c+1]]), the bare rock at the last point (blocks_at).
	std::vector<float> vale_blocks;
	// land_field.gd `r_vale_falls` (rows of 5: line, way along it, drop, back,
	// front), and the gorge share at the nearest segment (`_vale_gorge`).
	std::vector<float> vale_falls;
	double vale_gorge = 0.0;
	std::vector<int32_t> block_start, block_list;
	double block_x0 = 0.0, block_z0 = 0.0, block_rock = 0.0;
	int64_t block_nx = 0, block_nz = 0;
	// land_field.gd `r_rim_relief` (m, 0 off).
	double RIM_RELIEF = 0.0;
	// vale_at's shortlist: per cell of a grid over the lines, the segments that
	// can decide a point in it (vale_grid_build), so a sample walks a few of
	// them and not every one. `vale_all` for a point off the grid.
	// Built once for a set of lines and shared by every field of them (a field
	// is made per worker and per grass cell).
	struct ValeGrid {
		std::vector<float> rows, falls;
		double warp = 0.0, slope = 0.0, ease = 0.0, wall = 0.0;
		std::vector<int32_t> cell_at, cell_seg, all, line;
		double gx = 0.0, gz = 0.0;
		int64_t gn = 0;
	};
	std::shared_ptr<const ValeGrid> vale_grid;
	static constexpr double VALE_CELL = 160.0;
	// vale_at's last answer (broad asks twice at a point under the rim).
	double vale_memo_x = INF, vale_memo_z = INF;
	V2 vale_memo;
	static constexpr double MOUNTAINS = 2600.0, MOUNTAIN_TALL = 105.0;
	static constexpr float MOUNTAIN_BAND_X = 0.18f, MOUNTAIN_BAND_Y = 0.5f;
	double RANGES = 2300.0, RANGE_WIDTH = 0.36, RANGE_MASK = 3400.0;
	float RANGE_BAND_X = -0.50f, RANGE_BAND_Y = -0.12f;
	double WARP = 1500.0, WARP_MOVE = 520.0, RIDGES = 700.0;
	float PEAK_TALL_X = 95.0f, PEAK_TALL_Y = 215.0f;
	double PEAK_SCALE = 1700.0;
	double MEADOWS = 650.0;
	float MEADOW_BAND_X = -0.05f, MEADOW_BAND_Y = 0.22f;
	double MEADOW_KEEP = 0.07, MEADOW_ABOVE = 3.0;
	double VALLEYS = 2100.0, VALLEY_WARP = 1100.0, VALLEY_WARP_MOVE = 380.0;
	float VALLEY_SWING_X = 0.75f, VALLEY_SWING_Y = 1.7f;
	float VALLEY_SIDE_X = 300.0f, VALLEY_SIDE_Y = 150.0f;
	double VALLEY_KEEP = 0.08;
	double SNOW = 125.0;
	// The built land's forms (land_field.gd RIDGE_CRISP..MESA_BAND), off unless set.
	double RIDGE_CRISP = 0.0, NOTCH = 0.0, NOTCH_SCALE = 1300.0;
	float NOTCH_WIDTH_X = 0.025f, NOTCH_WIDTH_Y = 0.07f;
	double TERRACE = 0.0, TERRACE_STEP = 5.0, TERRACE_FLAT = 0.65, TERRACE_SCALE = 1500.0;
	float TERRACE_BAND_X = -0.15f, TERRACE_BAND_Y = 0.2f;
	double MESA = 0.0, MESA_TALL = 50.0, MESA_SCALE = 800.0, MESA_LEVEL = 0.3, MESA_EDGE = 0.035;
	double MESA_STEPS = 2.0, MESA_GAP = 0.12, MESA_KEEP = 0.12, MESA_MASK = 3800.0;
	float MESA_BAND_X = -0.1f, MESA_BAND_Y = 0.25f;
	// (The recipe's end; constants again from here.)
	static constexpr double BEACH = 2.2;
	static constexpr double CARVE_GRID = 8.0;
	static constexpr float CARVE_SLOPE_X = 0.38f, CARVE_SLOPE_Y = 0.9f;
	static constexpr float CARVE_MOUNTAIN_X = 0.004f, CARVE_MOUNTAIN_Y = 0.08f;
	static constexpr double FACET_CELL = 32.0, FACET_TILT = 0.35, FACET_STEP = 3.5, FACET_EDGE = 0.010, FACET_KEEP = 0.8;
	static constexpr double BENCH = 14.0, BENCH_WARP = 1.4, BENCH_WANDER = 70.0, BENCH_FLAT = 0.42, BENCH_BANDS = 220.0;
	static constexpr float GULLY_SIZE[3] = {36.0f, 15.0f, 6.0f};
	static constexpr float GULLY_DEPTH[3] = {10.0f, 4.5f, 1.0f};
	static constexpr double GULLY_JITTER = 0.45, GULLY_SHARP = 1.7;
	static constexpr double GULLY_SHADE[3] = {1.0, 0.75, 0.4};
	static constexpr float CARVE_FADE_X = 3.0f, CARVE_FADE_Y = 5.0f;
	static constexpr double CARVE_DETAIL_OFF = 16.0;
	static constexpr float RIVER_WIDTH_X = 10.0f, RIVER_WIDTH_Y = 24.0f;
	static constexpr double RIVER_WIDE = 820.0;
	static constexpr float RIVER_PINCH_X = 0.34f, RIVER_PINCH_Y = 0.16f, RIVER_PINCH_SIZE_X = 150.0f, RIVER_PINCH_SIZE_Y = 48.0f;
	static constexpr float RIVER_WIND_X = 30.0f, RIVER_WIND_Y = 7.0f, RIVER_WIND_SIZE_X = 260.0f, RIVER_WIND_SIZE_Y = 80.0f;
	static constexpr float RIVER_WIND_WIDE_X = 0.6f, RIVER_WIND_WIDE_Y = 1.3f;
	static constexpr float RIVER_DROP_X = 2.0f, RIVER_DROP_Y = 3.0f;
	static constexpr double RIVER_BANK = 8.0, RIVER_BED = 0.6, RIVER_HUG = 0.9, RIVER_SIDE = 1900.0;
	static constexpr float RIVER_BANK_SWING_X = 0.35f, RIVER_BANK_SWING_Y = 1.9f;
	static constexpr double RIVER_BANK_SIZE = 90.0;
	static constexpr double RIVER_MEANDER = 470.0, RIVER_SWAY = 0.12, RIVER_RAMP = 40.0, RIVER_REACH = 80.0;
	static constexpr float RIVER_PLAIN_X = 26.0f, RIVER_PLAIN_Y = 40.0f;
	static constexpr double RIVER_PLAIN_SPREAD = 6.0;
	static constexpr float RIVER_FLOW_X = 0.35f, RIVER_FLOW_Y = 9.0f;
	static constexpr double RIVER_STILL = 0.0012;
	static constexpr double RIVER_INLAND = 0.3, RIVER_CUT_SIDE = 0.5, RIVER_FILL_SIDE = 110.0;
	static constexpr double RIVER_MOUTH_RISE = 5.0, RIVER_FLARE = 1.4, RIVER_MOUTH_DEEP = 3.6, RIVER_MOUTH_EASE = 1.2, RIVER_MOUTH_SINK = 1.5;
	// A mouth's bed held to this depth under the sea's level at most (LandField RIVER_MOUTH_FLOOR).
	static constexpr double RIVER_MOUTH_FLOOR = 1.5;
	static constexpr int LAT_SLOTS = 128;

	// --- Knobs (LandField's flags; `configure` then `setup`) ------------------------
	int64_t seed = 0;
	double mountains = 1.0, peaks = 1.0, valleys = 1.0;
	bool old_land = false;
	double carve = 1.0, carve_blocks = 1.0, carve_ledges = 1.0, carve_gullies = 1.0, detail = 0.0;
	double rivers = 1.0, river_width = 1.0, river_drop = 1.0, river_cut = 1.0, river_fill = 1.0;
	double river_mouth = 1.0, river_flare = 1.0, river_floor = 1.0;
	double floor_half = 50.0;
	// The C runtime's exp/pow/sin/cos (as GDScript), not land_math.h's.
	bool libm = false;

	// --- What the last `sample` found (land_field.gd) -------------------------------
	double last_mountain = 0.0, last_inland = 0.0, last_valley = INF, last_half = 0.0, last_side = 0.0;
	V2 last_across = V2::of(1.0f, 0.0f);
	double last_floor = INF, last_cavity = 0.0, last_ridge = 0.0;
	double last_river = INF, last_river_r = INF, last_river_w = 0.0, last_river_y = -INF;
	V2 last_river_flow;

	void setup() {
		noise(n_continent, 1, CONTINENT, 3, FNL::FractalType_FBm);
		noise(n_hills, 2, HILLS, 4, FNL::FractalType_FBm);
		noise(n_mask, 3, old_land ? MOUNTAINS : RANGE_MASK, 2, FNL::FractalType_FBm);
		noise(n_ridges, 4, old_land ? 900.0 : RIDGES, 5, FNL::FractalType_Ridged);
		noise(n_meadows, 5, MEADOWS, 2, FNL::FractalType_FBm);
		noise(n_tint, 6, 180.0, 2, FNL::FractalType_FBm);
		noise(n_warp, 7, WARP, 2, FNL::FractalType_FBm);
		noise(n_range, 8, RANGES, 2, FNL::FractalType_FBm);
		noise(n_peak, 9, PEAK_SCALE, 2, FNL::FractalType_FBm);
		noise(n_valley, 10, VALLEYS, 2, FNL::FractalType_FBm);
		noise(n_valley_warp, 11, VALLEY_WARP, 1, FNL::FractalType_None);
		noise(n_valley_wide, 12, 900.0, 1, FNL::FractalType_None);
		noise(n_bench_warp, 13, BENCH_WANDER, 2, FNL::FractalType_FBm);
		noise(n_bench_band, 14, BENCH_BANDS, 1, FNL::FractalType_None);
		noise(n_gully_amp, 15, 1.0, 1, FNL::FractalType_None);
		noise(n_river_side, 16, RIVER_SIDE, 1, FNL::FractalType_None);
		noise(n_river_meander, 17, RIVER_MEANDER, 1, FNL::FractalType_None);
		noise(n_river_wide, 18, RIVER_WIDE, 1, FNL::FractalType_None);
		noise(n_notch, 19, NOTCH_SCALE, 1, FNL::FractalType_None);
		noise(n_terrace, 20, TERRACE_SCALE, 2, FNL::FractalType_FBm);
		noise(n_mesa, 21, MESA_SCALE, 2, FNL::FractalType_FBm);
		noise(n_mesa_mask, 22, MESA_MASK, 1, FNL::FractalType_None);
		noise(n_coast, 23, 1500.0, 3, FNL::FractalType_FBm);
		vale_grid_build();
		fin_boxes();
		scarp_boxes();
		block_cells();
	}

	// Vector2(world height, meadow) at a world XZ point (`sample`).
	V2 sample(double x, double z) {
		if (old_land) {
			last_river = INF;
			last_river_w = 0.0;
			return old_sample(x, z);
		}
		V2 s = broad(x, z);
		last_cavity = 0.0;
		last_ridge = 0.0;
		const double rr = last_river_r, ry = last_river_y;
		double rw = last_river_w, rb = river_bed;
		const V2 rf = last_river_flow;
		const double rtop = river_top, rk = river_k, rm = river_mouth_s, rbk = river_bank, rg = river_gorge;
		// A mesa's walls are carved as a range's are (`rock_`; 0 without mesas).
		const double rock = maxf(last_mountain, rock_);
		if (carve > 0.0 && rock > double(CARVE_MOUNTAIN_X) && detail < CARVE_DETAIL_OFF) {
			const double k_mountain = last_mountain, k_inland = last_inland, k_valley = last_valley;
			const double k_half = last_half, k_side = last_side;
			const V2 k_across = last_across;
			s.x = float(carve_at(x, z, s.x, s.y, rock, floor_y_));
			last_mountain = k_mountain;
			last_inland = k_inland;
			last_valley = k_valley;
			last_half = k_half;
			last_side = k_side;
			last_across = k_across;
		}
		// Long Narrows point bar. Mirror GDField.sample.
		double terrace = 0.0;
		if (NARROWS > 0.0 && x > 7190.0 && x < 7480.0 && z > 4520.0 && z < 4800.0 && rw > 0.0) {
			const double along = smoothstep(7190.0,7255.0,x)*(1.0-smoothstep(7410.0,7480.0,x));
			const double left = smoothstep(0.0,18.0,4694.0-0.25*(x-7300.0)-z);
			terrace = along*left;
			const double bar = 1.0-smoothstep(0.0,54.0,std::abs(x-7352.0));
			rw -= terrace*(8.3*bar+0.9*std::sin(x*0.13)+0.4*std::sin(x*0.32));
			rb += along*(1.0-left)*4.2;
		}
		last_river_r = rr;
		last_river_w = rw;
		last_river_y = ry;
		last_river_flow = rf;
		river_top = rtop;
		river_k = rk;
		river_mouth_s = rm;
		river_bed = rb;
		river_bank = rbk;
		river_gorge = rg;
		last_river = INF;
		if (rk > 0.0) {
			const double reach = rw + rbk + RIVER_RAMP + (last_inland < 0.95 ? double(RIVER_PLAIN_Y) * RIVER_PLAIN_SPREAD : 0.0);
			if (absf(rr) < reach) s.x = float(river_at(s.x));
			else last_river = absf(rr) - rw;
		}
		// The blocks and scars on it all (land_field.gd `sample`), bare rock.
		if (block_nx > 0) {
			const double b = blocks_at(x, z);
			if (b != 0.0) {
				s.x = float(double(s.x) + b);
				s.y = float(double(s.y) * (1.0 - block_rock));
			}
		}
		if (terrace > 0.0 && last_river > 4.0 && last_river < 70.0) {
			const double rise = 10.0+1.8*std::sin(x*0.095)+1.1*std::sin(x*0.17+z*0.18);
			s.x += float(terrace*rise*smoothstep(4.0,37.0,last_river)*(1.0-smoothstep(38.0,70.0,last_river)));
		}
		if (FAR_SIDE > 0.0 && z < 372.0 && z > -6190.0 && absf(x-8550.0) < 2900.0) return far_side(x,z,s);
		if (HIDDEN > 0.0 && std::abs(x-10025.0) < 750.0 && std::abs(z-4370.0) < 743.0) return hidden_lake(x,z,s);
		if (GARDEN > 0.0 && std::abs(x-9620.0) < 500.0 && std::abs(z-2410.0) < 550.0) return garden(x,z,s);
		return s;
	}

	// North of the pass. Distances run from the landing line (+u east, +v north).
	// Heights above sea. Keep in sync with _far_side() in land_field.gd.
	V2 far_side(double x, double z, V2 s) const {
		const double u = x-8550.0;
		const double v = -z;
		const double side = absf(u);
		const double north = smoothstep(275.0,780.0,v);
		const double span = 344.0+2556.0*north+32.0*std::sin(v*0.028)*(1.0-north);
		const double source = smoothstep(6.0,108.0,last_river);
		const double approach = smoothstep(-372.0,-6.0,v)*lerpf(source,1.0,smoothstep(-104.0,-20.0,v));
		const double blend = (1.0-smoothstep(span*0.40+655.0*north,span,side))*approach*(1.0-smoothstep(5490.0,6190.0,v));
		if (blend <= 0.0) return s;

		// A glacial trough cuts between the two ranges. As the inlet turns,
		// the foothills on each bank alternately hide and reveal the water.
		const double ridge = nz(n_ridges,x*0.93,z*0.93);
		const double broad = nz(n_valley_wide,x,z);
		const double cut = nz(n_hills,x*1.34,z*1.34);
		const double grain = nz(n_hills,x*5.4,z*5.4);
		// The inlet narrows as it winds east into the back range. Keep
		// the water's edge low even where a spur runs out into a bend.
		const double tail = smoothstep(2800.0,4750.0,v);
		const double bend = 113.0+434.0*tail+(198.0-95.0*tail)*std::sin(v*0.006+2.9)+51.0*broad;
		const double width = 159.0-87.0*tail+31.0*std::sin(v*0.0092)+32.0*cut+12.0*grain;
		const double bank = maxf(absf(u-bend)-width,v-4710.0+64.0*cut);
		const double shore = smoothstep(-7.0,375.0,bank);
		const double foothill = smoothstep(0.0,1120.0,bank);
		const double stone = ridge*106.0+cut*49.0+grain*14.0;
		double h = -52.0+89.0*smoothstep(-85.0,62.0,bank);
		h += foothill*(138.0+stone*0.45+65.0*broad);

		// Slant successive spurs across the valley, with lower noses
		// reaching toward the water and an open saddle behind each one.
		const double ledge = u+52.0*cut+24.0*grain;
		const double crest = v+89.0*broad+33.0*cut;
		const double near_west = 345.0-0.41*absf(ledge+488.0)-0.62*absf(crest-1710.0+0.48*(ledge+488.0));
		const double near_east = 410.0-0.45*absf(ledge-890.0)-0.66*absf(crest-2130.0-0.34*(ledge-890.0));
		const double west = 446.0-0.36*absf(ledge+701.0)-0.65*absf(crest-2600.0+0.34*(ledge+701.0));
		const double east = 546.0-0.32*absf(ledge-1270.0)-0.68*absf(crest-3340.0-0.46*(ledge-1270.0));
		const double spurs = maxf(maxf(near_west,near_east),maxf(west,east));
		h += shore*maxf(0.0,spurs+stone*0.62-h);

		// Two tiers of summits behind the foothills. Flatten the nearer
		// tier toward the mouth of the pass at the head of the inlet.
		const double range_west = 678.0-0.32*absf(ledge+1300.0)-0.65*absf(crest-3850.0+0.27*(ledge+1300.0));
		const double range_east = 682.0-0.37*absf(ledge-1640.0)-0.71*absf(crest-4280.0-0.26*(ledge-1640.0));
		const double crown = 1070.0-0.52*absf(ledge+616.0-0.29*(crest-5350.0))-0.83*absf(crest-5350.0);
		const double horn = 904.0-0.4*absf(ledge-1380.0)-0.84*absf(crest-5410.0);
		const double peaks = maxf(maxf(range_west,range_east),maxf(crown,horn))+stone*1.07;
		h += smoothstep(0.0,665.0,bank)*maxf(0.0,peaks-h);

		// Retain the old foot of each shoulder and the shoreline below it.
		const double wall = side+cut*39.0+grain*17.0;
		const double left = 908.0-1.31*absf(wall-294.0)-0.87*absf(v-661.0);
		const double right = 863.0-1.27*absf(wall-325.0)-0.89*absf(v-725.0);
		const double rock = (u < 0.0 ? left : right)+stone*0.85;
		const double gap = smoothstep(91.0,287.0,wall-0.16*maxf(v-625.0,0.0));
		double foot = lerpf(-100.0,rock,gap);
		const double relief = smoothstep(365.0,512.0,v)*(1.0-smoothstep(930.0,1160.0,v))*(1.0-smoothstep(348.0,475.0,side))*smoothstep(28.0,166.0,foot);
		if (relief > 0.0) {
			// Ribs lean into the opening. Warp the bedding along strike
			// and across it, then cut each tooth at a different angle.
			// Keep short waves out of the coordinate warp. The slope
			// of the ribs multiplies them into needles on distant grids.
			const double q = side-200.0+15.0*cut+1.55*grain;
			const double p = v+0.56*q+13.0*cut+2.1*grain;
			const double across = q+5.1*std::sin(p*0.105+q*0.043);
			const double along = p+7.4*std::sin(q*0.09+p*0.031);
			double teeth;
			if (u < 0.0) {
				teeth = 921.0-2.6*absf(across-91.0)-1.94*absf(along-704.0);
				teeth = maxf(teeth,843.0-3.1*absf(across-68.0+0.37*(p-746.0))-2.15*absf(along-746.0));
				teeth = maxf(teeth,765.0-4.5*absf(across-42.0-0.31*(p-782.0))-2.75*absf(along-782.0));
				teeth = maxf(teeth,701.0-3.2*absf(across-24.0)-2.46*absf(along-810.0));
				teeth = maxf(teeth,638.0-3.6*absf(across-9.0+0.32*(p-859.0))-2.13*absf(along-859.0));
				teeth = maxf(teeth,721.0-4.6*absf(across-34.0)-2.90*absf(along-619.0));
			} else {
				teeth = 906.0-4.9*absf(across-145.0)-2.32*absf(along-810.0);
				teeth = maxf(teeth,840.0-2.9*absf(across-123.0-0.27*(p-865.0))-1.79*absf(along-865.0));
				teeth = maxf(teeth,803.0-3.9*absf(across-87.0+0.18*(p-852.0))-2.9*absf(along-852.0));
				teeth = maxf(teeth,733.0-4.2*absf(across-56.0-0.48*(p-790.0))-2.7*absf(along-790.0));
				teeth = maxf(teeth,698.0-3.6*absf(across-43.0)-2.4*absf(along-878.0));
				teeth = maxf(teeth,599.0-4.0*absf(across-13.0)-2.0*absf(along-908.0));
				teeth = maxf(teeth,693.0-5.2*absf(across-35.0+0.26*(p-629.0))-2.4*absf(along-629.0));
			}
			// Two inclined benches on the faces. Taper the shelves into
			// the valley and leave some of the ribs standing proud.
			const double bed = along+9.0*cut+2.5*grain+(u < 0.0 ? 28.0 : -27.0);
			const double tilt = 0.85*(side-200.0)+8.0*cut+4.0*grain+4.3*std::sin(u*0.12+v*0.068)+1.9*std::cos(u*0.14-v*0.12);
			const double upper = 659.0+tilt+0.29*(v-650.0)+(u < 0.0 ? 7.0 : -18.0)-2.7*maxf(0.0,absf(bed-655.0-0.4*q)-21.0);
			const double lower = 630.0+tilt+0.14*(v-556.0)-2.4*maxf(0.0,absf(bed-565.0-0.29*q)-19.0);
			const double benches = maxf(minf(upper,642.0+3.7*(q+36.0)),minf(lower,594.0+3.4*(q+50.0)))-2.0*maxf(0.0,q-99.0);
			const double face = maxf(teeth+0.61*stone,benches);
			foot = lerpf(foot,maxf(face,foot-154.0),relief);
		}
		h = maxf(h,foot);

		// Grade only the landing centre. Wind scours the lip unevenly and
		// leaves a little roll on each side of the wheel line.
		const double rough = smoothstep(22.0,78.0,side);
		const double roll = rough*(2.1*std::sin(u*0.053+v*0.031)+3.2*cut+1.5*grain+0.00029*u*u);
		const double lip = v-298.0+rough*(0.19*u+14.0*cut+4.5*grain);
		const double top = 705.0+roll-11.5*smoothstep(0.0,40.0,lip);
		const double drop = smoothstep(20.0,300.0,lip);
		const double shelf = 1.0-smoothstep(92.0,234.0,wall)*smoothstep(296.0,461.0,v);
		const double plain = (1.0-drop)*shelf;
		h = lerpf(h,top,plain);
		const double turf = maxf(plain,0.72*(1.0-smoothstep(95.0,350.0,h))*foothill);
		return V2(lerpf(s.x,SEA_Y+h,blend),lerpf(s.y,turf,blend));
	}

	// Hidden Lake. Heights above sea, distances from the western spillway.
	// Match _hidden_lake() in land_field.gd, including the dry vertical face.
	V2 hidden_lake(double x, double z, V2 s) {
		const double u = x-9610.0;
		const double v = z-4370.0;
		const double blend = smoothstep(-330.0,-105.0,u)*(1.0-smoothstep(872.0,1160.0,u))*(1.0-smoothstep(478.0,743.0,std::abs(v)));
		if (blend <= 0.0) return s;
		// A tongue of turf wraps back toward the pilot beyond the near cliff.
		const double pos = clampf(v,-208.0,210.0);
		const double edge = smoothstep(11.0,45.0,std::abs(pos))*(0.41*pos+0.00145*pos*pos+5.0*std::sin(0.073*pos)+2.0*std::sin(0.19*pos))-282.0*smoothstep(210.0,423.0,v)+155.0*smoothstep(204.0,430.0,-v);
		const double face = edge-u;
		const double drop = smoothstep(0.0,16.0+165.0*smoothstep(174.0,348.0,std::abs(v)),face);
		// Keep the shoreline inset from the escarpment except at the notch.
		const double a = u-308.0-0.12*v;
		const double b = (v+18.0)*1.13;
		const double radius = std::sqrt(a*a+b*b);
		const double bay = 9.0*std::sin(v*0.043)+7.8*std::cos(u*0.038)+4.5*std::sin((u+v)*0.077)+1.5*std::cos(v*0.19);
		const double lake = maxf(radius-270.0+bay,face+19.5+4.5*std::sin(0.08*v));
		const double neck = smoothstep(0.0,80.0,u);
		const double stream = std::abs(v+neck*9.0)-(7.8+neck*(19.0+2.0*std::sin(u*0.13)))+maxf(0.0,u-90.0);
		const double basin = smoothstep(-9.0,9.0,stream-lake);
		const double margin = lerpf(stream,lake,basin)-4.5*basin*(1.0-basin);
		const double ix = u-320.0;
		const double iz = (v+20.0)*1.36;
		const double isle = 72.0-std::sqrt(ix*ix+iz*iz)+2.4*std::sin(u*0.19)+1.8*std::cos(v*0.22+u*0.07);
		const double bank = maxf(margin,isle);
		const double width = lerpf(7.8+19.0*neck,264.0,basin);
		// Grass runs down the shoulder to a short stony foreshore.
		const double roll = 4.6*std::sin(u*0.034+v*0.014)+2.4*std::cos(v*0.076-u*0.018)+1.1*std::sin(v*0.107+u*0.076);
		const double lawn = smoothstep(178.0,419.0,v);
		const double rise = maxf(0.0,bank)*0.075+6.0+roll*0.78;
		const double shoulder = 592.0+0.145*(u-115.0)+0.23*(v-438.0)+roll*0.74;
		const double turf = lerpf(500.0+rise,shoulder,lawn);
		const double strip = (1.0-smoothstep(168.0,254.0,std::abs(u-320.0)))*(1.0-smoothstep(24.0,79.0,std::abs(v-430.0)));
		const double ramp = lerpf(turf,601.15+0.016*(u-305.0),strip);
		// Broad rounded granite shoulders frame the north and east shore.
		const double rim = maxf(smoothstep(84.0,290.0,-v),smoothstep(408.0,598.0,u)*(1.0-smoothstep(94.0,308.0,v)));
		const double domes = (58.0+23.0*std::sin(0.021*u+0.006*v)+13.0*std::cos(0.021*v-0.013*u)+5.5*std::sin(0.062*u-0.015*v))*smoothstep(75.0,440.0,u);
		const double spur = smoothstep(0.0,95.0,margin)*rim*(domes+0.035*margin);
		const double top = 500.0+smoothstep(0.0,4.5,bank)*0.85+smoothstep(0.0,42.0,bank)*(ramp-500.0)+spur;
		const double mound = 500.0+0.95*smoothstep(0.0,3.2,isle)+smoothstep(0.0,65.0,isle)*(12.0+0.33*roll);
		const double upper = lerpf(top,mound,smoothstep(-33.0,-12.0,isle))-1.85*smoothstep(0.0,5.0,-bank);
		// A short pool connects to the old river branch. Leave its grade intact downstream.
		const double pool = std::sqrt((u+31.0)*(u+31.0)+v*v)-24.0;
		const double run = std::abs(v-0.15*minf(0.0,u+31.0))+maxf(0.0,u+42.0)-16.0;
		const double shore = minf(pool,run);
		const double weight = (1.0-smoothstep(62.0,142.0,std::abs(v)))*smoothstep(-174.0,-74.0,u);
		const double lower = 325.0+3.4*smoothstep(-6.0,6.0,shore)+0.26*maxf(0.0,shore);
		const double amount = blend*lerpf(1.0,weight,drop);
		if (amount <= 0.0) return s;
		const double height_here = lerpf(upper,lower,drop);
		s.x = lerpf(s.x,height_here-40.0,amount);
		const double stone = maxf(drop,rim*smoothstep(12.0,98.0,margin)*smoothstep(20.0,220.0,u));
		s.y = lerpf(s.y,0.98-0.79*stone,amount);
		if (amount > 0.5) {
			if (drop < 0.01) {
				last_river_w = width;
				last_river_r = maxf(0.0,bank+width);
				last_river_y = 460.0;
				last_river_flow = V2::of(-3.2*(1.0-basin),0.0);
			} else if (drop > 0.985) {
				last_river_w = 24.0;
				last_river_r = maxf(0.0,shore+24.0);
				last_river_y = 287.0;
				last_river_flow = V2::of(-2.0,-0.3);
			} else {
				last_river_r = 40.0;
				last_river_w = 0.0;
				last_river_y = height_here-40.0;
				last_river_flow = V2();
			}
			last_river = last_river_r-last_river_w;
		}
		return s;
	}

	// LandField._garden, after carving, before chunk and collision sampling.
	V2 garden(double x, double z, V2 s) {
		// Map frame: u points over the lip, v along the meadow toward the divide.
		const double u = -0.28*(x-9620.0)-0.96*(z-2410.0);
		const double v = -0.96*(x-9620.0)+0.28*(z-2410.0);
		const double blend = smoothstep(-438.0,-236.0,u)*(1.0-smoothstep(95.0,246.0,u))*(1.0-smoothstep(158.0,362.0,absf(v)));
		if (blend <= 0.0) return s;
		// Sheared steps break up the edge, leaving a straight sill across the water.
		const double rough = smoothstep(5.0,29.0,absf(v));
		const double edge = rough*(0.44*v-0.0016*v*v+4.2*std::sin(v*0.079)+1.4*std::sin(v*0.37)+0.51*std::sin(v*0.81));
		const double face = u-edge;
		const double rounded = face*(1.0+rough*(smoothstep(-2.0,10.0,face)-1.0));
		const double drop = smoothstep(0.0,12.0+rough*(7.0+3.0*std::sin(v*0.24)),rounded);
		// Shallow tarn, then a crooked runnel that goes quiet at the sill.
		const double a = (u+89.0)*1.05;
		const double b = (v-71.0)*0.91;
		const double lake = std::sqrt(a*a+b*b)+1.65*std::sin(v*0.17)+2.1*std::cos(u*0.21)+0.83*std::sin((u+v)*0.37)-41.0;
		const double run = clampf(-u/64.0,0.0,1.0);
		const double bend = smoothstep(0.0,1.0,run)*48.0+std::sin(run*12.56)*6.2*std::sin(run*3.14159);
		const double w = 3.6+1.2*std::sin(run*14.0)+1.8*run+2.6*smoothstep(0.0,0.26,run);
		const double dv = (v-bend)/(1.0+0.33*std::sin(run*3.14159));
		const double tail = maxf(-64.0-u,0.0);
		const double channel = std::sqrt(dv*dv+tail*tail)-w;
		const double tarn = smoothstep(-4.0,4.0,channel-lake);
		const double bank = lerpf(channel,lake,tarn)-2.0*tarn*(1.0-tarn);
		const double width = lerpf(w,47.0,tarn);
		const double level = 518.0+2.0*smoothstep(0.0,0.77,run);
		const double wave = 1.55*std::sin(u*0.048+v*0.021)+0.95*std::cos(v*0.094-u*0.027)+0.26*std::sin(v*0.23+u*0.13);
		const double strip = (1.0-smoothstep(16.0,39.0,absf(u+157.0)))*(1.0-smoothstep(86.0,125.0,absf(v+42.0)));
		const double roll = 3.25+wave+0.00039*u*u+0.00023*v*v;
		const double top = level+smoothstep(0.0,4.0,bank)*0.43+smoothstep(1.0,33.0,bank)*roll-1.68*smoothstep(0.0,3.4,-bank);
		const double flat = lerpf(top,532.0-0.027*v,strip);
		// Blend only the hollows below the lip into the natural branch. The
		// waterfall itself is a separate moving sheet spanning the dry face.
		const double pool_v = maxf(0.0,v);
		const double pool_u = 26.0+0.56*pool_v+0.0013*pool_v*pool_v;
		const double across = u-pool_u;
		const double behind = minf(v,0.0);
		const double dist = std::sqrt(across*across+behind*behind);
		const double radius = 18.7+2.1*std::sin(v*0.13);
		const double pool_level = 368.0-2.0*smoothstep(0.0,155.0,pool_v);
		const double soil = pool_level-1.55+2.88*smoothstep(-4.5,4.5,dist-radius)+0.19*maxf(dist-radius-3.0,0.0);
		const double lower = (1.0-smoothstep(62.0,170.0,absf(v)))*(1.0-smoothstep(42.0,113.0,dist));
		const double amount = blend*lerpf(1.0,lower,drop);
		if (amount <= 0.0) return s;
		const double local_y = lerpf(flat,soil,drop);
		s.x = float(lerpf(s.x,local_y-40.0,amount));
		const double grove = smoothstep(34.0,58.0,bank)*(1.0-strip);
		s.y = float(lerpf(s.y,lerpf(0.97-0.67*grove,0.19,drop),amount));
		if (amount > 0.5) {
			if (drop < 0.01) {
				last_river_r = maxf(0.0,bank+width);
				last_river_w = width;
				last_river_y = level-40.0;
				last_river_flow = V2::of(float(-0.84*(1.0-tarn)),float(-2.88*(1.0-tarn)));
			} else if (drop > 0.96) {
				last_river_r = dist;
				last_river_w = radius;
				last_river_y = pool_level-40.0;
				last_river_flow = V2::of(-2.5f,-0.55f);
			} else {
				last_river_r = 32.0;
				last_river_w = 0.0;
				last_river_y = local_y-40.0;
				last_river_flow = V2();
			}
			last_river = last_river_r-last_river_w;
		}
		return s;
	}

	// land_field.gd `_block_cells`: the blocks' rows bucketed by the cells their reach covers.
	static constexpr int64_t BLOCK_ROW = 24, BLOCK_FACETS = 6;
	static constexpr double BLOCK_SIDE = 0.8, BLOCK_CELL = 48.0;
	static constexpr double BLOCK_CRACK = 0.07, BLOCK_CRACK_WIDE = 0.07, BLOCK_CRACK_OFF_0 = 0.18, BLOCK_CRACK_OFF_1 = -0.24;
	double block_reach(int64_t i) const {
		const float *r = vale_blocks.data() + i * BLOCK_ROW;
		return double(r[2]) * maxf(double(r[6]), 1.0) * 1.5 + 1.0;
	}
	void block_cells() {
		block_start.clear();
		block_list.clear();
		block_nx = 0;
		block_nz = 0;
		const int64_t n = int64_t(vale_blocks.size()) / BLOCK_ROW;
		if (n == 0) return;
		double x0 = INF, z0 = INF, x1 = -INF, z1 = -INF;
		for (int64_t i = 0; i < n; ++i) {
			const float *r = vale_blocks.data() + i * BLOCK_ROW;
			const double reach = block_reach(i);
			x0 = minf(x0, double(r[0]) - reach);
			z0 = minf(z0, double(r[1]) - reach);
			x1 = maxf(x1, double(r[0]) + reach);
			z1 = maxf(z1, double(r[1]) + reach);
		}
		block_x0 = x0;
		block_z0 = z0;
		block_nx = int64_t(std::floor((x1 - x0) / BLOCK_CELL)) + 1;
		block_nz = int64_t(std::floor((z1 - z0) / BLOCK_CELL)) + 1;
		std::vector<std::vector<int32_t>> lists(size_t(block_nx * block_nz));
		for (int64_t i = 0; i < n; ++i) {
			const float *r = vale_blocks.data() + i * BLOCK_ROW;
			const double reach = block_reach(i);
			const int64_t ia = int64_t(std::floor((double(r[0]) - reach - x0) / BLOCK_CELL));
			const int64_t ib = int64_t(std::floor((double(r[0]) + reach - x0) / BLOCK_CELL));
			const int64_t ja = int64_t(std::floor((double(r[1]) - reach - z0) / BLOCK_CELL));
			const int64_t jb = int64_t(std::floor((double(r[1]) + reach - z0) / BLOCK_CELL));
			for (int64_t j = std::max<int64_t>(ja, 0); j <= std::min<int64_t>(jb, block_nz - 1); ++j)
				for (int64_t c = std::max<int64_t>(ia, 0); c <= std::min<int64_t>(ib, block_nx - 1); ++c)
					lists[size_t(j * block_nx + c)].push_back(int32_t(i));
		}
		block_start.resize(size_t(block_nx * block_nz + 1));
		for (size_t c = 0; c < lists.size(); ++c) {
			block_start[c] = int32_t(block_list.size());
			block_list.insert(block_list.end(), lists[c].begin(), lists[c].end());
		}
		block_start[lists.size()] = int32_t(block_list.size());
	}

	// land_field.gd `_blocks`: the tallest block at (x, z) plus the scars' digs, and block_rock.
	double blocks_at(double x, double z) {
		block_rock = 0.0;
		const int64_t c = int64_t(std::floor((x - block_x0) / BLOCK_CELL));
		const int64_t r = int64_t(std::floor((z - block_z0) / BLOCK_CELL));
		if (c < 0 || r < 0 || c >= block_nx || r >= block_nz) return 0.0;
		const int64_t cell = r * block_nx + c;
		double up = 0.0, heap = 0.0, dig = 0.0;
		for (int32_t k = block_start[size_t(cell)]; k < block_start[size_t(cell + 1)]; ++k) {
			const int32_t i = block_list[size_t(k)];
			const double b = block_at(i, x, z);
			if (vale_blocks[size_t(i * BLOCK_ROW + 3)] < 0.0f) dig += b;
			else if (vale_blocks[size_t(i * BLOCK_ROW + 11)] < 0.0f) heap = maxf(heap, b);
			else if (b > up) up = b;
		}
		block_rock = maxf(smoothstep(0.2, 1.5, up), smoothstep(0.5, 3.0, -dig));
		return up + heap + dig;
	}

	// land_field.gd `_block`: block i's rise over the land at (x, z) (a scar's dig under 0).
	double block_at(int64_t i, double x, double z) const {
		const float *r = vale_blocks.data() + i * BLOCK_ROW;
		const double dx = x - double(r[0]), dz = z - double(r[1]);
		const double ca = double(r[4]), sa = double(r[5]), rad = double(r[2]);
		const double qx = (dx * ca + dz * sa) / rad;
		const double qz = (dz * ca - dx * sa) / (rad * double(r[6]));
		const double dr = std::sqrt(qx * qx + qz * qz);
		if (dr >= 1.5) return 0.0;
		double da = -INF;
		for (int64_t f = 0; f < BLOCK_FACETS; ++f) da = maxf(da, qx * double(r[12 + f * 2]) + qz * double(r[13 + f * 2]));
		const double d = lerpf(da, dr, double(r[7]));
		if (d >= 1.0) return 0.0;
		const double tall = double(r[3]);
		const double lean = maxf(1.0 + double(r[8]) * qx + double(r[9]) * qz, 0.0);		double h = tall * POW(1.0 - POW(maxf(d, 0.0), double(r[10])), BLOCK_SIDE) * lean;
		if (tall < 0.0 || r[11] < 0.0f) return h;
		// Two cracks across it (land_field.gd BLOCK_CRACK*).
		for (int64_t c = 0; c < 2; ++c) {
			const double fx = double(r[12 + c * 4]), fz = double(r[13 + c * 4]);
			const double s = absf((qz * fx - qx * fz) / maxf(std::sqrt(fx * fx + fz * fz), 1e-6) - (c == 0 ? BLOCK_CRACK_OFF_0 : BLOCK_CRACK_OFF_1));
			if (s < BLOCK_CRACK_WIDE) h -= tall * BLOCK_CRACK * (1.0 - s / BLOCK_CRACK_WIDE);
		}
		return maxf(h - double(r[11]), 0.0);
	}

	double height(double x, double z) { return sample(x, z).x; }

	// `shape`'s resets before its sample (round one's land sets none of these).
	void shape_reset() {
		last_mountain = 0.0;
		last_valley = INF;
		last_inland = 0.0;
	}

	double river_drawn() const {
		if (river_mouth <= 0.0 || last_river_y == -INF) return last_river_y;
		const double over = last_river_y - SEA_Y;
		return last_river_y - (RIVER_BED + RIVER_MOUTH_DEEP) * minf(river_mouth, 1.0) * (1.0 - smoothstep(0.0, RIVER_MOUTH_SINK, over));
	}

	double river_y(double x, double z) {
		sample(x, z);
		if (last_river < 0.0 && river_drawn() > SEA_Y + 0.05) return river_drawn();
		return std::numeric_limits<double>::quiet_NaN();
	}

	double calm_here() const {
		if (river_mouth <= 0.0 || rivers <= 0.0 || last_river_w <= 0.0) return 0.0;
		return smoothstep(0.5, 3.0, last_river_w) * (1.0 - smoothstep(2.0, 12.0, last_river));
	}

	double sea_calm(double x, double z) {
		sample(x, z);
		return calm_here();
	}

	double snow_line() const { return old_land ? 95.0 : SNOW; }

	C4 colour(double x, double z, double y, double up, double meadow) const {
		static const C4 SAND(0.80, 0.74, 0.56), SEABED(0.42, 0.46, 0.40), GRASS(0.30, 0.48, 0.20), GRASS_DRY(0.46, 0.54, 0.24);
		static const C4 MEADOW(0.52, 0.64, 0.28), ROCK(0.47, 0.44, 0.40), SNOW_COLOUR(0.93, 0.94, 0.97);
		const double over = y - SEA_Y;
		if (over < -0.5) return SEABED.lerp(SAND, clampf(1.0 + over / 6.0, 0.0, 1.0));
		C4 grass = GRASS.lerp(GRASS_DRY, clampf(nz(n_tint, x, z) * 0.9 + 0.45, 0.0, 1.0));
		grass = grass.lerp(MEADOW, meadow);
		C4 c = SAND.lerp(grass, smoothstep(BEACH * 0.6, BEACH * 1.4, over));
		c = c.lerp(ROCK, smoothstep(0.86, 0.72, up));
		const double snow = snow_line();
		if (over > snow - 12.0) c = c.lerp(SNOW_COLOUR, smoothstep(snow - 12.0, snow + 6.0, over) * smoothstep(0.62, 0.8, up));
		return c;
	}

private:
	FNL n_continent, n_hills, n_mask, n_ridges, n_meadows, n_tint, n_warp, n_range, n_peak;
	FNL n_valley, n_valley_warp, n_valley_wide, n_bench_warp, n_bench_band, n_gully_amp;
	FNL n_river_side, n_river_meander, n_river_wide;
	FNL n_notch, n_terrace, n_mesa, n_mesa_mask, n_coast;
	double floor_y_ = -INF;
	double rock_ = 0.0;
	double river_top = -INF, river_k = 0.0, river_mouth_s = 0.0, river_bed = RIVER_BED, river_bank = RIVER_BANK, river_gorge = 0.0;
	// The carve's memos and lattice caches (land_field.gd), kept as GDScript
	// keeps them: they hold only what a recompute would give, but `last_floor`
	// after a carved sample is whatever the carve's last broad read left.
	int32_t bs_key_x = 1 << 30, bs_key_y = 0;
	V3 bs_00, bs_10, bs_01, bs_11;
	int32_t fc_key_x = 1 << 30, fc_key_y = 0;
	float fc[54] = {};
	int32_t gc_key_x[3] = {1 << 30, 1 << 30, 1 << 30}, gc_key_y[3] = {0, 0, 0};
	float gc[3][8] = {};
	std::vector<int64_t> node_key, h_key;
	std::vector<uint8_t> node_set, h_set;
	std::vector<double> node_v, h_v;

	double EXP(double v) const { return libm ? std::exp(v) : det_exp(v); }
	double POW(double a, double b) const { return libm ? std::pow(a, b) : det_pow(a, b); }
	double COS(double v) const { return libm ? std::cos(v) : det_cos(v); }
	double SIN(double v) const { return libm ? std::sin(v) : det_sin(v); }

	void noise(FNL &n, int64_t salt, double scale, int octaves, FNL::FractalType kind) {
		// `seed*7919+salt*104729` (int64), narrowed to the property's int.
		const uint64_t s = uint64_t(seed) * 7919u + uint64_t(salt) * 104729u;
		n.SetSeed(int(int32_t(uint32_t(s))));
		n.SetNoiseType(FNL::NoiseType_OpenSimplex2S);
		n.SetFrequency(float(1.0 / scale));
		n.SetFractalType(kind);
		n.SetFractalOctaves(octaves);
	}

	// get_noise_2d: float coordinates, the noise's float back as a double.
	static double nz(const FNL &n, double x, double z) {
		const float fx = float(x) + 0.0f;
		const float fz = float(z) + 0.0f;
		return double(n.GetNoise(fx, fz));
	}

	// land_field.gd `_coast_sink`, `edge_off`.
	double coast_sink(double x, double z) const {
		const double dx = absf(x - COAST_X) - (COAST_HALF - COAST_CORNER);
		const double dz = absf(z - COAST_Z) - (COAST_HALF - COAST_CORNER);
		const double ox = maxf(dx, 0.0), oz = maxf(dz, 0.0);
		const double off = std::sqrt(ox * ox + oz * oz) + minf(maxf(dx, dz), 0.0) - COAST_CORNER;
		if (off + COAST_WOBBLE * 2.0 + COAST_RAMP <= 0.0) return 0.0;
		const double t = clampf(1.0 + (off + nz(n_coast, x, z) * COAST_WOBBLE * 2.0) / COAST_RAMP, 0.0, 1.0);
		return COAST_DEPTH * t * t;
	}

	// land_field.gd `_vale`: (height over the sea, how far outside a floor).
	static double seg_dist(double px, double pz, double ax, double az, double bx, double bz) {
		const double ex = bx - ax, ez = bz - az;
		const double t = clampf(((px - ax) * ex + (pz - az) * ez) / maxf(ex * ex + ez * ez, 1e-6), 0.0, 1.0);
		const double dx = px - (ax + ex * t), dz = pz - (az + ez * t);
		return std::sqrt(dx * dx + dz * dz);
	}

	// The shortlist grid: a segment stays in a cell's list when the lowest it
	// could stand anywhere in the cell is under the highest the best one could
	// (its floor, the slope off it, a wall), or when the cell is near its floor.
	void vale_grid_build() {
		const int64_t ROW = 9;
		vale_grid.reset();
		vale_memo_x = INF;
		const int64_t n = int64_t(vale.size()) / ROW;
		if (n < 2) return;
		static std::mutex lock;
		static std::shared_ptr<const ValeGrid> shared;
		std::lock_guard<std::mutex> hold(lock);
		if (shared && shared->rows == vale && shared->falls == vale_falls && shared->warp == VALE_WARP && shared->slope == VALE_SLOPE && shared->ease == VALE_EASE && shared->wall == VALE_WALL) {
			vale_grid = shared;
			return;
		}
		std::shared_ptr<ValeGrid> made = std::make_shared<ValeGrid>();
		made->rows = vale;
		made->falls = vale_falls;
		made->warp = VALE_WARP;
		made->slope = VALE_SLOPE;
		made->ease = VALE_EASE;
		made->wall = VALE_WALL;
		std::vector<int32_t> &vale_cell_at = made->cell_at, &vale_cell_seg = made->cell_seg, &vale_all = made->all, &vale_line = made->line;
		double &vale_gx = made->gx, &vale_gz = made->gz;
		int64_t &vale_gn = made->gn;
		vale_line.assign(size_t(n), 0);
		double x0 = INF, z0 = INF, x1 = -INF, z1 = -INF;
		int32_t line = 0;
		for (int64_t i = 0; i < n; ++i) {
			if (i > 0 && vale[i * ROW + 4] > 0.5f) ++line;
			vale_line[size_t(i)] = line;
			if (i > 0 && vale[i * ROW + 4] <= 0.5f) vale_all.push_back(int32_t(i));
			x0 = minf(x0, double(vale[i * ROW]));
			x1 = maxf(x1, double(vale[i * ROW]));
			z0 = minf(z0, double(vale[i * ROW + 1]));
			z1 = maxf(z1, double(vale[i * ROW + 1]));
		}
		const double pad = 3200.0;
		vale_gx = x0 - pad;
		vale_gz = z0 - pad;
		vale_gn = int64_t(std::ceil(maxf(x1 - x0, z1 - z0) + pad * 2.0) / VALE_CELL) + 1;
		const double reach = VALE_CELL * 0.7072 + VALE_WARP * 1.05;
		vale_cell_at.assign(size_t(vale_gn * vale_gn + 1), 0);
		// A line's land is the blend of its segments passing within 5 BLEND
		// (vale_at's 50 m) of its nearest, so for each line the list keeps
		// every segment that could be in that window from somewhere in the
		// cell, and a line's highest is the highest of those.
		const double window = 2.0 * reach + 5.0 * 50.0;
		// (The falls lift a line's land behind them and let it down in front by
		// at most their drop.)
		double fall_most = 0.0;
		for (size_t o = 0; o + 4 < vale_falls.size(); o += 5) fall_most += absf(double(vale_falls[o + 2]));
		const size_t lines = vale_all.empty() ? 0 : size_t(vale_line[size_t(vale_all.back())]) + 1;
		std::vector<double> lo(vale_all.size()), nearby(vale_all.size()), dist(vale_all.size()), hi(vale_all.size());
		std::vector<double> line_d(lines), line_hi(lines);
		std::vector<uint8_t> line_on(lines);
		for (int64_t cz = 0; cz < vale_gn; ++cz) {
			for (int64_t cx = 0; cx < vale_gn; ++cx) {
				const double mx = vale_gx + (double(cx) + 0.5) * VALE_CELL, mz = vale_gz + (double(cz) + 0.5) * VALE_CELL;
				std::fill(line_d.begin(), line_d.end(), INF);
				std::fill(line_hi.begin(), line_hi.end(), -INF);
				std::fill(line_on.begin(), line_on.end(), uint8_t(0));
				for (size_t k = 0; k < vale_all.size(); ++k) {
					const int64_t q = int64_t(vale_all[k]) * ROW, p = q - ROW;
					const double d = seg_dist(mx, mz, double(vale[p]), double(vale[p + 1]), double(vale[q]), double(vale[q + 1]));
					const double half_hi = maxf(double(vale[p + 3]), double(vale[q + 3]));
					const double half_lo = minf(double(vale[p + 3]), double(vale[q + 3])) * 0.4;
					const double s_lo = maxf(d - reach - half_hi, 0.0), s_hi = maxf(d + reach - half_lo, 0.0);
					lo[k] = minf(double(vale[p + 2]), double(vale[q + 2])) + VALE_SLOPE * s_lo * s_lo / (s_lo + VALE_EASE) - fall_most;
					nearby[k] = s_lo;
					dist[k] = d;
					// (A gorge's walls stand taller: GORGE_TALL.)
					const double wall_most = maxf(maxf(double(vale[p + 5]), double(vale[p + 6])), maxf(double(vale[q + 5]), double(vale[q + 6])));
					const double tall_most = maxf(1.0, minf(wall_most, 1.0) + GORGE_TALL * (1.0 + GORGE_SWING) * clampf(wall_most - 1.0, 0.0, 1.0));
					hi[k] = maxf(double(vale[p + 2]), double(vale[q + 2])) + VALE_SLOPE * s_hi * s_hi / (s_hi + VALE_EASE) + VALE_WALL * tall_most + fall_most;
					const size_t L = size_t(vale_line[size_t(vale_all[k])]);
					if (d < line_d[L]) line_d[L] = d;
				}
				double best_hi = INF;
				for (size_t k = 0; k < vale_all.size(); ++k) {
					const size_t L = size_t(vale_line[size_t(vale_all[k])]);
					if (dist[k] <= line_d[L] + window && hi[k] > line_hi[L]) line_hi[L] = hi[k];
				}
				for (size_t L = 0; L < lines; ++L) {
					if (line_d[L] < INF && line_hi[L] < best_hi) best_hi = line_hi[L];
				}
				for (size_t k = 0; k < vale_all.size(); ++k) {
					if (lo[k] <= best_hi + 45.0 || nearby[k] <= 160.0) line_on[size_t(vale_line[size_t(vale_all[k])])] = 1;
				}
				for (size_t k = 0; k < vale_all.size(); ++k) {
					const size_t L = size_t(vale_line[size_t(vale_all[k])]);
					if (line_on[L] && dist[k] <= line_d[L] + window) vale_cell_seg.push_back(vale_all[k]);
				}
				vale_cell_at[size_t(cz * vale_gn + cx + 1)] = int32_t(vale_cell_seg.size());
			}
		}
		shared = made;
		vale_grid = made;
	}

	// land_field.gd GORGE_*, FALL_*: a gorge's walls (a row's wall over 1) and
	// the falls down a line.
	static constexpr double GORGE_TALL = 0.7, GORGE_RUN = 0.55, GORGE_CALM = 0.6, GORGE_CUT = 25.0, GORGE_END = 6.0, GORGE_BLEND = 0.8, GORGE_SWING = 0.6, GORGE_NEAR_X = 70.0, GORGE_NEAR_Y = 170.0;
	static constexpr double FALL_FACE = 3.0, FALL_SIDE_X = 90.0, FALL_SIDE_Y = 220.0;

	// land_field.gd `_vale_fall`: the falls' shift on line `line`'s land at a
	// point `way` m along it and `off` m off it.
	double vale_fall(int64_t line, double way, double off) const {
		double shift = 0.0;
		for (size_t o = 0; o + 4 < vale_falls.size(); o += 5) {
			if (int64_t(vale_falls[o]) != line) continue;
			const double d = way - double(vale_falls[o + 1]);
			const double back = double(vale_falls[o + 3]), front = double(vale_falls[o + 4]);
			if (d <= -back || d >= front) continue;
			const double u = (d + back) / (back + front);
			const double face = smoothstep(-FALL_FACE * 0.5, FALL_FACE * 0.5, d);
			shift += double(vale_falls[o + 2]) * (u - face) * (1.0 - smoothstep(FALL_SIDE_X, FALL_SIDE_Y, off));
		}
		return shift;
	}

	// land_field.gd `_hills_k`: how much of hill country a point takes.
	double hills_k(double x, double z, double rim_p) const {
		double k = minf(VALE_HILLS, 1.0) * (1.0 - smoothstep(HILLS_RIM_X, HILLS_RIM_Y, rim_p));
		for (size_t o = 0; k > 0.0 && o + 4 <= vale_hills_keep.size(); o += 4) {
			const double dx = x - double(vale_hills_keep[o]), dz = z - double(vale_hills_keep[o + 1]);
			const double r_out = double(vale_hills_keep[o + 3]);
			if (std::abs(dx) >= r_out || std::abs(dz) >= r_out) continue;
			k *= smoothstep(double(vale_hills_keep[o + 2]), r_out, std::sqrt(dx * dx + dz * dz));
		}
		return k;
	}

	// land_field.gd `_hills_roll`: swells and round hills, off the rivers, shores, gorges, wedge and fins.
	double hills_roll(double x, double z, double vx) const {
		const double ar = absf(vale_r);
		double w = smoothstep(vale_width + 20.0, vale_width + 100.0, ar) * smoothstep(2.0, 12.0, vx) * (1.0 - vale_gorge) * (1.0 - smoothstep(0.0, 10.0, vale_wedge));
		if (w <= 0.0) return 0.0;
		const int64_t nb = int64_t(fin_box.size()) / 4;
		for (int64_t fb = 0; fb < nb; ++fb) {
			const double *b = fin_box.data() + fb * 4;
			const double d = minf(minf(x - double(float(b[0])), double(float(b[2])) - x), minf(z - double(float(b[1])), double(float(b[3])) - z));
			if (d > -HILLS_FIN_CLEAR) w *= smoothstep(0.0, HILLS_FIN_CLEAR, -d);
		}
		if (w <= 0.0) return 0.0;
		const double side = 0.75 + 0.25 * smoothstep(100.0, 400.0, ar);
		const double n1 = nz(n_valley_wide, x * 1.8 + 3137.0, z * 1.8 - 911.0);
		const double n2 = nz(n_valley_wide, x * 3.3 - 1777.0, z * 3.3 + 2459.0);
		const double n3 = nz(n_valley_wide, x * 1.2 + 619.0, z * 1.2 + 4219.0);
		const double n4 = nz(n_valley_wide, x * 5.1 + 2203.0, z * 5.1 - 3301.0);
		double r = 34.0 * n1 + 22.0 * n2 + 8.0 * n4 + 12.0 + 60.0 * smoothstep(0.15, 0.7, n3);
		if (r < 0.0) r *= smoothstep(6.0, 40.0, vx);
		return w * side * r;
	}

	V2 vale_at(double x, double z) {
		if (x == vale_memo_x && z == vale_memo_z) return vale_memo;
		const double JOIN = 40.0, WALL_RUN = 55.0, SPUR_EVERY = 420.0, EDGE = 24.0, WEDGE_APRON = 90.0;
		const int64_t ROW = 9;
		double px = x, pz = z;
		if (VALE_WARP > 0.0) {
			px = x + nz(n_valley_warp, x, z) * VALE_WARP;
			pz = z + nz(n_valley_warp, x - 4111.0, z + 2027.0) * VALE_WARP;
		}
		double best = INF, best_s = INF, best_rock = 0.0, near = INF;
		// Compare bank distances at the Braids, matching GDField._vale.
		const bool braid = VALE_SHORE > 0.0 && !vale_widths.empty() && x>5130.0 && x<6700.0 && z>5960.0 && z<7360.0;
		vale_r = INF;
		vale_width = VALE_RIVER;
		vale_busy = 0.0;
		vale_gorge = 0.0;
		vale_lift = 0.0;
		vale_line_i = 0;
		vale_way = 0.0;
		// The point's shortlist (every segment off the grid).
		if (!vale_grid) return V2::of(0.0f, float(INF));
		// The walls' line broken (buttresses, gullies), read once.
		// (Only where a wall's foot is near enough for it to matter.)
		double relief = 0.0;
		bool relief_read = VALE_RELIEF <= 0.0;
		double swing = 0.0;
		bool swing_read = false;
		const std::vector<int32_t> &vale_cell_at = vale_grid->cell_at, &vale_cell_seg = vale_grid->cell_seg, &vale_all = vale_grid->all, &vale_line = vale_grid->line;
		const double vale_gx = vale_grid->gx, vale_gz = vale_grid->gz;
		const int64_t vale_gn = vale_grid->gn;
		const int32_t *list = vale_all.data();
		int64_t count = int64_t(vale_all.size());
		if (vale_gn > 0) {
			const int64_t cx = int64_t(std::floor((px - vale_gx) / VALE_CELL)), cz = int64_t(std::floor((pz - vale_gz) / VALE_CELL));
			if (cx >= 0 && cz >= 0 && cx < vale_gn && cz < vale_gn) {
				const int64_t c = cz * vale_gn + cx;
				list = vale_cell_seg.data() + vale_cell_at[size_t(c)];
				count = int64_t(vale_cell_at[size_t(c + 1)] - vale_cell_at[size_t(c)]);
			}
		}
		// Each line's land is read off its nearest stretch: its segments
		// weighted by how near they pass (BLEND), not the lowest of them (the
		// lowest stood the floor, and the river on it, in flat terraces, one a
		// segment). LandField `_vale`.
		const double BLEND = 50.0;
		int64_t la = 0;
		while (la < count) {
			const int32_t line = vale_line[size_t(list[la])];
			int64_t lb = la;
			while (lb < count && vale_line[size_t(list[lb])] == line) ++lb;
			double line_near = INF;
			// (And the gorge share where the line passes nearest.)
			double line_g = 0.0;
			for (int64_t k = la; k < lb; ++k) {
				const int64_t q = int64_t(list[k]) * ROW;
				const int64_t p = q - ROW;
				const double ax = double(vale[p]), az = double(vale[p + 1]);
				const double ex = double(vale[q]) - ax, ez = double(vale[q + 1]) - az;
				const double t = clampf(((px - ax) * ex + (pz - az) * ez) / maxf(ex * ex + ez * ez, 1e-6), 0.0, 1.0);
				const double dx = px - (ax + ex * t), dz = pz - (az + ez * t);
				const double dn = std::sqrt(dx * dx + dz * dz);
				if (dn < line_near) {
					line_near = dn;
					line_g = clampf(maxf(lerpf(double(vale[p + 5]), double(vale[q + 5]), t), lerpf(double(vale[p + 6]), double(vale[q + 6]), t)) - 1.0, 0.0, 1.0);
				}
			}
			double sum_w = 0.0, sum_v = 0.0, sum_rock = 0.0, sum_l = 0.0;
			// (The line's own nearest: its way there and the distance off it, for its falls.)
			double line_dc = INF, line_way = 0.0, line_r = 0.0;
			for (int64_t k = la; k < lb; ++k) {
				const int64_t q = int64_t(list[k]) * ROW;
				const int64_t p = q - ROW;
				const double ax = double(vale[p]), az = double(vale[p + 1]);
				const double ex = double(vale[q]) - ax, ez = double(vale[q + 1]) - az;
				const double t_raw = ((px - ax) * ex + (pz - az) * ez) / maxf(ex * ex + ez * ez, 1e-6);
				const double t = clampf(t_raw, 0.0, 1.0);
				const double dx = px - (ax + ex * t), dz = pz - (az + ez * t);
				const double dc = std::sqrt(dx * dx + dz * dz);
				const bool left = ex * dz - ez * dx >= 0.0;
				const double busy = lerpf(double(vale[p + 8]), double(vale[q + 8]), t);
				if (dc < line_dc) {
					line_dc = dc;
					line_way = lerpf(double(vale[p + 7]), double(vale[q + 7]), t);
					line_r = dc;
				}
				const double edge = braid ? dc - lerpf(vale_widths[p / ROW], vale_widths[q / ROW], t) : dc;
				if (edge < near) {
					near = edge;
					const double el = maxf(std::sqrt(ex * ex + ez * ez), 1e-6);
					vale_dx = ex / el;
					vale_dz = ez / el;
					vale_r = left ? dc : -dc;
					if (!vale_widths.empty()) vale_width = lerpf(vale_widths[p / ROW], vale_widths[q / ROW], t);
					vale_busy = busy;
					vale_line_i = line;
					vale_way = lerpf(double(vale[p + 7]), double(vale[q + 7]), t);
					vale_gorge = clampf(maxf(lerpf(double(vale[p + 5]), double(vale[q + 5]), t), lerpf(double(vale[p + 6]), double(vale[q + 6]), t)) - 1.0, 0.0, 1.0);
				}
				double half = lerpf(double(vale[p + 3]), double(vale[q + 3]), t);
				double wall = left ? lerpf(double(vale[p + 5]), double(vale[q + 5]), t) : lerpf(double(vale[p + 6]), double(vale[q + 6]), t);
				if (busy > 0.0) {
					const double c = 0.5 + 0.5 * std::cos(6.283185307179586 * (lerpf(double(vale[p + 7]), double(vale[q + 7]), t) / SPUR_EVERY + (left ? 0.5 : 0.0)));
					const double lobe = c * c * c * c * busy;
					half *= 1.0 - lobe;
					wall = maxf(wall, minf(lobe * 2.0, 1.0));
				}
				const double s = maxf(dc - half, 0.0);
				if (s < best_s) best_s = s;
				const double off = dc - line_near;
				if (off >= BLEND * 5.0) continue;
				if (wall > 0.0 && !relief_read && dc - half > -VALE_RELIEF && dc - half < WALL_RUN * 2.0 + VALE_RELIEF) {
					relief = -VALE_RELIEF * nz(n_ridges, x * 8.0 + 311.0, z * 8.0 - 907.0);
					relief_read = true;
				}
				// (A gorge's wall: taller, steeper, its relief calmer.)
				const double g = clampf(wall - 1.0, 0.0, 1.0);
				const double run = WALL_RUN * (1.0 - GORGE_RUN * g);
				if (g > 0.0 && !swing_read) {
					// (Its rim not one level: its height swings GORGE_SWING along it, read once.)
					swing = GORGE_SWING * nz(n_hills, x * 1.5 + 1733.0, z * 1.5 - 2911.0);
					swing_read = true;
				}
				const double tall = minf(wall, 1.0) + GORGE_TALL * g * (1.0 + swing);
				const double sw = wall > 0.0 ? dc - half + relief * (1.0 - GORGE_CALM * g) : s;
				double wt = std::exp(-off / BLEND) * (1.0 - smoothstep(BLEND * 3.0, BLEND * 5.0, off));
				const double gb = minf(maxf(g, line_g) * 3.0, 1.0) * (1.0 - smoothstep(GORGE_NEAR_X, GORGE_NEAR_Y, line_near));
				if (gb > 0.0) {
					// A gorge's slot is narrower than the blend: a segment weighs
					// little past its own ends (GORGE_END m), its blend narrower.
					const double past = maxf(maxf(-t_raw, t_raw - 1.0), 0.0) * std::sqrt(ex * ex + ez * ez);
					wt *= lerpf(1.0, std::exp(-past / GORGE_END), gb) * std::exp(-off * (1.0 / (BLEND * (1.0 - GORGE_BLEND * gb)) - 1.0 / BLEND));
				}
				sum_w += wt;
				const double lift = VALE_SLOPE * s * s / (s + VALE_EASE);
				sum_v += wt * (lerpf(double(vale[p + 2]), double(vale[q + 2]), t) + lift + tall * VALE_WALL * smoothstep(0.0, run, sw));
				sum_l += wt * lift;
				sum_rock += wt * minf(wall, 1.0) * smoothstep(0.0, run * 0.3, sw) * (1.0 - smoothstep(run, run * 2.0, sw));
			}
			la = lb;
			if (sum_w <= 0.0) continue;
			// A line ends: fold it into the rest (its falls first: the land by
			// it lifted behind and let down in front).
			double cur = sum_v / sum_w;
			const double cur_rock = sum_rock / sum_w;
			const double cur_l = sum_l / sum_w;
			if (!vale_falls.empty()) cur += vale_fall(line, line_way, line_r);
			if (best == INF) {
				best = cur;
				best_rock = cur_rock;
				vale_lift = cur_l;
			} else {
				const double m = clampf(0.5 + 0.5 * (best - cur) / JOIN, 0.0, 1.0);
				best = lerpf(best, cur, m) - JOIN * m * (1.0 - m);
				best_rock = lerpf(best_rock, cur_rock, m);
				vale_lift = lerpf(vale_lift, cur_l, m);
			}
		}
		double wedge = 0.0;
		const int64_t wn = int64_t(vale_wedges.size()) / 6;
		for (int64_t w = 0; w < wn; ++w) {
			const int64_t o = w * 6;
			const double tx = double(vale_wedges[o]), tz = double(vale_wedges[o + 1]);
			double wx = double(vale_wedges[o + 2]) - tx, wz = double(vale_wedges[o + 3]) - tz;
			const double length = maxf(std::sqrt(wx * wx + wz * wz), 1.0);
			wx /= length;
			wz /= length;
			const double along = (px - tx) * wx + (pz - tz) * wz;
			if (along <= 0.0 || along >= length + EDGE + (VALE_TALUS > 0.0 ? WEDGE_APRON : 0.0)) continue;
			const double a = minf(along / length, 1.0);
			const double wide = double(vale_wedges[o + 5]) * (0.2 + 0.8 * a);
			const double across = absf((px - tx) * wz - (pz - tz) * wx);
			const double rl = VALE_RELIEF > 0.0 ? -VALE_RELIEF * 0.8 * nz(n_ridges, x * 3.5 - 2210.0, z * 3.5 + 1450.0) : 0.0;
			const double side = 1.0 - smoothstep(wide + rl, wide + rl + EDGE, across);
			const double bow = 1.0 - smoothstep(0.0, EDGE, along - length + rl);
			const double top = a * a * (3.0 - 2.0 * a);
			const double on = side * bow;
			wedge += double(vale_wedges[o + 4]) * top * on;
			if (VALE_TALUS > 0.0) {
				const double out = maxf(across - wide - rl, along - length + rl) - EDGE * 0.5;
				const double fan = 0.35 + 0.65 * smoothstep(-0.3, 0.4, nz(n_tint, x * 0.6 + 77.0, z * 0.6 - 191.0));
				const double fall = 1.0 - smoothstep(-EDGE * 0.5, WEDGE_APRON * fan, out);
				wedge += minf(VALE_TALUS, double(vale_wedges[o + 4]) * 0.3) * top * fan * fall * fall * (1.0 - on);
			}
			best_rock = maxf(best_rock, 4.0 * on * (1.0 - on) * smoothstep(0.1, 0.4, top));
		}
		vale_rock = best_rock;
		vale_wedge = wedge;
		vale_memo_x = x;
		vale_memo_z = z;
		vale_memo = V2::of(float(best), float(best_s));
		return vale_memo;
	}

	// land_field.gd `_fin_boxes`: each fin's world box and heading.
	static constexpr int64_t FIN_ROW = 16;
	static constexpr double FIN_BITE_EDGE = 30.0, FIN_POOL_DEEP = 4.0;
	static constexpr double FIN_FACE = 0.06, FIN_CROWN = 0.0133, FIN_TALUS = 0.28, FIN_WOBBLE = 0.033, FIN_BACK = 2.6;
	static constexpr double FIN_APRON_X = 10.0, FIN_APRON_Y = 0.25, FIN_BOULDER = 0.05;
	// land_field.gd FIN_NOTCH_*: the notch made ground (wander, ledges, roll, lip, treads, rubble).
	static constexpr double FIN_NOTCH_SHIFT = 0.6, FIN_NOTCH_WIDE = 0.35, FIN_NOTCH_STEPS = 3.0, FIN_NOTCH_TREAD = 0.45, FIN_NOTCH_STAIR = 0.7;
	static constexpr double FIN_NOTCH_ROLL = 0.45, FIN_NOTCH_WANDER = 12.0, FIN_NOTCH_LIP = 0.3, FIN_NOTCH_TREADS = 2.0, FIN_NOTCH_RUBBLE = 3.0, FIN_NOTCH_JITTER = 0.08;
	// land_field.gd `_stair`: u (0..1) as `steps` stairs, each flat over `tread` of its run, then rising.
	static double fin_stair(double u, double steps, double tread) {
		const double k = u * steps;
		const double f = std::floor(k);
		return (f + smoothstep(tread, 1.0, k - f)) / steps;
	}
	void fin_boxes() {
		fin_box.clear();
		fin_cs.clear();
		const int64_t n = int64_t(vale_fins.size()) / FIN_ROW;
		for (int64_t i = 0; i < n; ++i) {
			const float *r = vale_fins.data() + i * FIN_ROW;
			const double hd = double(r[2]) * 0.017453292519943295;
			const double ca = COS(hd), sa = SIN(hd);
			fin_cs.push_back(ca);
			fin_cs.push_back(sa);
			const double tall = double(r[6]), wide = double(r[4]) * 0.5;
			const double ax = absf(double(r[7])) + wide * (double(r[8]) != 0.0 ? FIN_BACK : 1.0) + wide * FIN_WOBBLE * 2.0 + FIN_APRON_X + FIN_APRON_Y * tall + 4.0;
			const double az = double(r[3]) * 0.5;
			const double ex = absf(ax * ca) + absf(az * sa), ez = absf(ax * sa) + absf(az * ca);
			fin_box.push_back(double(r[0]) - ex);
			fin_box.push_back(double(r[1]) - ez);
			fin_box.push_back(double(r[0]) + ex);
			fin_box.push_back(double(r[1]) + ez);
		}
	}

	// land_field.gd `_fins`: the fins' rise at (x, z) (the tallest), and fin_rock.
	double fins_at(double x, double z) {
		double up = 0.0;
		fin_rock = 0.0;
		fin_dig = 0.0;
		const int64_t n = int64_t(fin_box.size()) / 4;
		for (int64_t i = 0; i < n; ++i) {
			const double *b = fin_box.data() + i * 4;
			if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue;
			const double ca = fin_cs[size_t(i * 2)], sa = fin_cs[size_t(i * 2 + 1)];
			const double dx = x - double(vale_fins[size_t(i * FIN_ROW)]), dz = z - double(vale_fins[size_t(i * FIN_ROW + 1)]);
			const double f = fin_at(i, x, z, dx * ca + dz * sa, dz * ca - dx * sa);
			if (f > up) up = f;
		}
		return up;
	}

	// land_field.gd `_fin`: fin i's rise at local (lx across, lz along).
	double fin_at(int64_t i, double x, double z, double lx, double lz) {
		const float *r = vale_fins.data() + i * FIN_ROW;
		const double PI_ = 3.141592653589793;
		const double half_l = double(r[3]) * 0.5;
		const double t = lz / half_l;
		if (absf(t) >= 1.0) return 0.0;
		const double tall = double(r[6]), width = double(r[4]);
		double top = tall * (0.5 + 0.5 * COS(PI_ * t)) * (1.0 + 0.1 * SIN(lz * 0.021 + double(i) * 1.7) + 0.05 * SIN(lz * 0.057 + double(i) * 2.3));
		const double na = double(r[9]);
		// How far in the notch the point is (1 on its floor, 0 clear of it).
		double inn = 0.0;
		if (na < 1.5) {
			const double nw = double(r[10]);
			const double ramp = maxf(top * 0.4, 8.0);
			const double mid = na * half_l;
			if (absf(lz - mid) < nw * (1.0 + FIN_NOTCH_WIDE + FIN_NOTCH_SHIFT) + ramp) {
				// Its middle and half-width wander at the world point, its ramps break into ledges, its floor rolls.
				const double shift = FIN_NOTCH_SHIFT * nw * nz(n_hills, x * 5.0 + 1301.0, z * 5.0 - 977.0);
				const double half = nw * (1.0 + FIN_NOTCH_WIDE * nz(n_hills, x * 5.0 - 2311.0, z * 5.0 + 1663.0));
				double u = clampf((absf(lz - mid - shift) - half) / ramp, 0.0, 1.0);
				const double uj = clampf(u + FIN_NOTCH_JITTER * 4.0 * u * (1.0 - u) * nz(n_hills, x * 9.0 - 1201.0, z * 9.0 + 541.0), 0.0, 1.0);
				u = lerpf(u, fin_stair(uj, FIN_NOTCH_STEPS, FIN_NOTCH_TREAD), FIN_NOTCH_STAIR);
				inn = 1.0 - u * u * (3.0 - 2.0 * u);
				if (inn > 0.0) {
					const double fl = clampf(double(r[11]) * (1.0 + FIN_NOTCH_ROLL * nz(n_hills, x * 7.0 + 733.0, z * 7.0 + 2903.0)), 0.0, 1.0);
					top *= 1.0 - (1.0 - fl) * inn;
				}
			}
		}
		if (top <= 0.05) return 0.0;
		const double full = clampf(top / tall, 0.0, 1.0);
		const double bend = double(r[7]);
		const double spine = bend * SIN(PI_ * t);
		const double slope = bend * PI_ * COS(PI_ * t) / half_l;
		const double off = lx - spine;
		const double side = off >= 0.0 ? 1.0 : -1.0;
		double d = absf(off) / std::sqrt(1.0 + slope * slope);
		d += FIN_WOBBLE * width * (SIN(lz * 0.047 + side * 1.3) + 0.6 * SIN(lz * 0.121 + side * 2.9) + 0.3 * SIN(lz * 0.29)) * std::sqrt(full);
		// In the notch the lip wanders in plan.
		if (inn > 0.0) d += inn * FIN_NOTCH_WANDER * nz(n_hills, x * 4.0 - 1777.0, z * 4.0 + 389.0);
		const double half_top = double(r[5]) * 0.5 * (0.55 + 0.45 * std::sqrt(full));
		const double half_base = maxf(width * 0.5 * (0.3 + 0.7 * std::sqrt(full)), half_top + 2.0);
		if (d <= half_top) return top + FIN_CROWN * tall * full * (1.0 - (d / half_top) * (d / half_top));
		const double s = d - half_top;
		const double face = double(r[8]);
		if (face != 0.0 && signf(face) != side) {
			const double ub = clampf(s / maxf((half_base - half_top) * FIN_BACK, 1.0), 0.0, 1.0);
			return top * (1.0 - ub * ub * (3.0 - 2.0 * ub));
		}
		const double lip = lerpf(maxf(FIN_FACE * top, 1.5), maxf(FIN_NOTCH_LIP * top, 1.5), inn);
		// A waterfall on this side: the face sheer to the floor by it, a pool dug at its foot.
		double talus = FIN_TALUS, bite = 0.0;
		const double fa = double(r[12]);
		if (fa < 1.5 && side == double(r[14])) {
			const double along = absf(lz - fa * half_l);
			bite = 1.0 - smoothstep(double(r[13]), double(r[13]) + FIN_BITE_EDGE, along);
			talus *= 1.0 - bite;
			const double pr = double(r[15]);
			const double pd = (s - lip - pr) / pr, pa = along / pr;
			const double q = pd * pd + pa * pa;
			if (q < 1.0) fin_dig = minf(fin_dig, -FIN_POOL_DEEP * (1.0 - q) * (1.0 - q));
		}
		if (s <= lip) {
			double k = s / lip;
			double rock = smoothstep(0.2, 0.6, k);
			if (inn > 0.0) {
				// In the notch the wall breaks into treads, grass on them.
				const double kk = k * FIN_NOTCH_TREADS;
				const double tread = 1.0 - smoothstep(FIN_NOTCH_TREAD * 0.6, FIN_NOTCH_TREAD, kk - std::floor(kk));
				const double kj = clampf(k + FIN_NOTCH_JITTER * 1.5 * 4.0 * k * (1.0 - k) * nz(n_hills, x * 9.0 + 877.0, z * 9.0 - 1433.0), 0.0, 1.0);
				k = lerpf(k, fin_stair(kj, FIN_NOTCH_TREADS, FIN_NOTCH_TREAD), inn);
				rock *= 1.0 - inn * tread * smoothstep(0.05, 0.2, s / lip);
			}
			fin_rock = maxf(fin_rock, rock);
			return top * lerpf(1.0, talus, k * k * (3.0 - 2.0 * k) * 0.25 + k * 0.75);
		}
		const double run = maxf(half_base - half_top - lip, 0.5);
		const double u = (s - lip) / run;
		double h = top * talus * POW(1.0 - minf(u, 1.0), 1.6);
		fin_rock = maxf(fin_rock, 1.0 - smoothstep(0.6, 1.0, u));
		if (inn > 0.0) {
			// Rubble at the wall's foot in the notch.
			const double rb = smoothstep(0.15, 0.6, nz(n_hills, x * 16.0 + 419.0, z * 16.0 - 1559.0));
			h += inn * FIN_NOTCH_RUBBLE * rb * (1.0 - smoothstep(0.1, 0.8, u));
		}
		const double apron = FIN_APRON_X + FIN_APRON_Y * top;
		const double w = (1.0 - smoothstep(0.3, 1.0 + apron / run, u)) * (1.0 - bite);
		if (w > 0.0) {
			const double bump = smoothstep(0.1, 0.55, nz(n_hills, x * 9.0 - 611.0, z * 9.0 + 2087.0));
			h += FIN_BOULDER * top * bump * w;
		}
		return h;
	}

	// land_field.gd SCARP_*: a scarp's face run, end, wander, gullies, scree, ease; the river's gorge.
	static constexpr int64_t SCARP_ROW = 7;
	static constexpr double SCARP_RUN = 34.0, SCARP_END = 240.0, SCARP_WANDER = 45.0, SCARP_GULLY = 105.0;
	static constexpr double SCARP_TALUS = 0.22, SCARP_APRON = 0.6, SCARP_EASE = 0.3;
	static constexpr float SCARP_GORGE_X = 22.0f, SCARP_GORGE_Y = 70.0f;

	// land_field.gd `_scarp_boxes`: each scarp's world box and heading.
	void scarp_boxes() {
		scarp_box.clear();
		scarp_cs.clear();
		const int64_t n = int64_t(vale_scarps.size()) / SCARP_ROW;
		for (int64_t i = 0; i < n; ++i) {
			const float *r = vale_scarps.data() + i * SCARP_ROW;
			const double hd = double(r[2]) * 0.017453292519943295;
			const double ca = COS(hd), sa = SIN(hd);
			scarp_cs.push_back(ca);
			scarp_cs.push_back(sa);
			const double ax = double(r[3]) + SCARP_END + 4.0;
			const double z0 = -double(r[6]), z1 = double(r[5]);
			double x0 = INF, x1 = -INF, w0 = INF, w1 = -INF;
			for (int c = 0; c < 4; ++c) {
				const double lx = c % 2 == 0 ? ax : -ax;
				const double lz = c < 2 ? z0 : z1;
				const double wx = double(r[0]) + lx * ca - lz * sa;
				const double wz = double(r[1]) + lx * sa + lz * ca;
				x0 = minf(x0, wx);
				x1 = maxf(x1, wx);
				w0 = minf(w0, wz);
				w1 = maxf(w1, wz);
			}
			// (GDScript keeps the box in a PackedFloat32Array.)
			scarp_box.push_back(double(float(x0)));
			scarp_box.push_back(double(float(w0)));
			scarp_box.push_back(double(float(x1)));
			scarp_box.push_back(double(float(w1)));
		}
	}

	// land_field.gd `_scarps`: the scarps' rise at (x, z), and scarp_rock.
	double scarps_at(double x, double z) {
		double up = 0.0;
		scarp_rock = 0.0;
		const int64_t n = int64_t(scarp_box.size()) / 4;
		for (int64_t i = 0; i < n; ++i) {
			const double *b = scarp_box.data() + i * 4;
			if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue;
			const double ca = double(float(scarp_cs[size_t(i * 2)])), sa = double(float(scarp_cs[size_t(i * 2 + 1)]));
			const double dx = x - double(vale_scarps[size_t(i * SCARP_ROW)]), dz = z - double(vale_scarps[size_t(i * SCARP_ROW + 1)]);
			up += scarp_at(i, dx * ca + dz * sa, dx * sa - dz * ca);
		}
		return up;
	}

	// land_field.gd `_scarp`: scarp i's rise at local (lx across, u uphill).
	double scarp_at(int64_t i, double lx, double u) {
		const float *r = vale_scarps.data() + i * SCARP_ROW;
		const double front = double(r[5]), back = double(r[6]);
		if (u <= -front || u >= back) return 0.0;
		const double e = absf(lx) - double(r[3]);
		if (e >= SCARP_END) return 0.0;
		const double salt = double(i) * 1373.0;
		const double fade = 1.0 - smoothstep(-SCARP_END * 0.55, SCARP_END, e + 70.0 * nz(n_valley_wide, signf(lx) * 600.0 + salt, u * 2.0 - 377.0));
		if (fade <= 0.0) return 0.0;
		const double g = smoothstep(0.35, 0.85, nz(n_ridges, lx * 1.4 + salt + 71.0, 1733.0));
		const double lip = SCARP_WANDER * nz(n_valley_wide, lx * 2.4 + salt + 311.0, 911.0) + SCARP_GULLY * g * g + maxf(e + SCARP_END * 0.55, 0.0) * 0.6;
		const double tall = double(r[4]) * (0.82 + 0.3 * nz(n_valley_wide, lx * 3.0 + salt - 517.0, -233.0)) * fade;
		const double run = SCARP_RUN * (1.0 + 3.0 * g) / (0.3 + 0.7 * fade);
		const double s = u - lip;
		double rise = 0.0;
		if (s > 0.0) {
			const double t = minf(s / run, 1.0);
			rise = tall * t * t * (3.0 - 2.0 * t);
			scarp_rock = smoothstep(0.03, 0.15, t) * (1.0 - smoothstep(0.8, 1.0, t)) * smoothstep(0.7, 1.5, tall / run);
		}
		const double fan = 0.55 + 0.45 * nz(n_tint, lx * 0.9 + salt - 401.0, 263.0);
		const double apron = tall * SCARP_APRON * fan * (1.0 + g);
		const double lean = run * 0.3;
		if (s < lean && s > -apron) {
			const double k = 1.0 - (lean - s) / (apron + lean);
			const double scree = tall * SCARP_TALUS * fan * k * k;
			if (scree > rise) {
				rise = scree;
				scarp_rock *= 0.3;
			}
		}
		const double lt = clampf((u + front) / (front + back), 0.0, 1.0);
		const double ez = SCARP_EASE * 0.5;
		const double pe = 1.0 / (1.0 - ez);
		double level = pe * (lt - ez * 0.5);
		if (lt < ez) level = pe * lt * lt / (2.0 * ez);
		else if (lt > 1.0 - ez) level = 1.0 - pe * (1.0 - lt) * (1.0 - lt) / (2.0 * ez);
		return (rise - tall * level) * smoothstep(-front, -front + 80.0, u) * smoothstep(back, back - 80.0, u);
	}

	// land_field.gd KNOLL_*: the knolls' cells (along, across), share, rock share, groups' band.
	static constexpr double KNOLL_CELL_X = 170.0, KNOLL_CELL_Y = 110.0, KNOLL_SHARE = 0.7, KNOLL_ROCK = 0.3, KNOLL_FIN_CLEAR = 150.0;
	static constexpr float KNOLL_GROUP_X = -0.35f, KNOLL_GROUP_Y = 0.15f;

	// land_field.gd `_cell_mix`, `_cell_hash`, `_cell_unit`: integer only.
	static int64_t cell_mix(int64_t h) {
		const int64_t M = 0xFFFFFFFFLL;
		h ^= h >> 15;
		h = (h * 0x2c1b3c6dLL) & M;
		h ^= h >> 12;
		h = (h * 0x297a2d39LL) & M;
		h ^= h >> 15;
		return h;
	}
	static int64_t cell_hash(int64_t a, int64_t b, int64_t c) {
		const int64_t M = 0xFFFFFFFFLL;
		return cell_mix((((a & M) * 0x27d4eb2dLL) & M) ^ (((b & M) * 0x165667b1LL) & M) ^ (((c & M) * 0x3c6ef35fLL) & M));
	}
	static double cell_unit(int64_t h, int64_t n) {
		return double(cell_mix(h ^ ((n * 0x45d9f3bLL) & 0xFFFFFFFFLL)) & 0xFFFF) / 65535.0;
	}

	// land_field.gd `_knolls`: the knolls at (x, z) (shares of VALE_KNOLL), and knoll_rock.
	double knolls_at(double x, double z) {
		knoll_rock = 0.0;
		const int64_t ci = floori(vale_way / KNOLL_CELL_X), cj = floori(vale_r / KNOLL_CELL_Y);
		const double lump = 1.0 + 0.35 * nz(n_hills, x * 3.1 - 977.0, z * 3.1 + 421.0);
		double most = 0.0, sum = 0.0, crag = 0.0;
		for (int64_t di = -1; di < 2; ++di) {
			for (int64_t dj = -1; dj < 2; ++dj) {
				const int64_t h = cell_hash(vale_line_i, ci + di, cj + dj);
				if (cell_unit(h, 0) > KNOLL_SHARE) continue;
				const double cu = (double(ci + di) + 0.15 + 0.7 * cell_unit(h, 1)) * KNOLL_CELL_X;
				const double cv = (double(cj + dj) + 0.2 + 0.6 * cell_unit(h, 2)) * KNOLL_CELL_Y;
				const double half_l = 45.0 + 75.0 * cell_unit(h, 3);
				const double half_w = 16.0 + 20.0 * cell_unit(h, 4);
				double a = (vale_way - cu) / half_l;
				const double steep = cell_unit(h, 6) < 0.5 ? 1.0 : -1.0;
				a *= a * steep > 0.0 ? 2.4 : 0.75;
				const double b = (vale_r - cv - (cell_unit(h, 7) - 0.5) * 1.2 * half_w * a * a) / half_w;
				const double q = (a * a + b * b) * lump;
				if (q >= 1.0) continue;
				const double f = 1.0 - q;
				const double tall = 0.45 + 0.55 * cell_unit(h, 5);
				const double up = tall * f * f;
				sum += up;
				most = maxf(most, up);
				if (q < 0.35 && cell_unit(h, 8) < KNOLL_ROCK) crag = maxf(crag, tall * (1.0 - q / 0.35));
			}
		}
		if (sum <= 0.0) return 0.0;
		double k = most + 0.45 * (sum - most);
		if (crag > 0.0) {
			const double c = smoothstep(-0.1, 0.6, nz(n_ridges, x * 25.0 + 1999.0, z * 25.0 - 2777.0)) * crag;
			k += 0.28 * c;
			knoll_rock = smoothstep(0.3, 0.55, c);
		}
		return k;
	}

	// land_field.gd RIM_RELIEF_FROM, RIM_RELIEF_SQUEEZE.
	static constexpr float RIM_RELIEF_FROM_X = 250.0f, RIM_RELIEF_FROM_Y = 600.0f;
	static constexpr double RIM_RELIEF_SQUEEZE = 0.75;

	// land_field.gd `_rim`: (rise, how far up the climb).
	V2 rim(double x, double z) const {
		const double dx = absf(x - COAST_X) - (COAST_HALF - COAST_CORNER);
		const double dz = absf(z - COAST_Z) - (COAST_HALF - COAST_CORNER);
		const double ox = maxf(dx, 0.0), oz = maxf(dz, 0.0);
		const double off = std::sqrt(ox * ox + oz * oz) + minf(maxf(dx, dz), 0.0) - COAST_CORNER;
		if (off + COAST_WOBBLE * 2.0 + RIM_RAMP <= 0.0) return V2();
		const double t = clampf(1.0 + (off + nz(n_coast, x, z) * COAST_WOBBLE * 2.0) / RIM_RAMP, 0.0, 1.0);
		if (t <= 0.0) return V2();
		const double p = t * t * (3.0 - 2.0 * t);
		const double crest = 1.0 - absf(nz(n_range, x, z));
		const double tall = clampf(nz(n_peak, x, z) * 0.9 + 0.5, 0.0, 1.0);
		const double ridge = nz(n_ridges, x, z) * 0.5 + 0.5;
		double rise = RIM_TALL * p * (0.15 + p * (0.45 + 0.3 * tall + 0.25 * crest * crest) * (0.7 + 0.3 * ridge));
		if (RIM_RELIEF > 0.0) {
			const double up = smoothstep(RIM_RELIEF_FROM_X, RIM_RELIEF_FROM_Y, rise);
			if (up > 0.0) {
				// The face's fall (the edge line's normal), the noise squeezed along it.
				const double ex = x - double(float(COAST_X)), ez = z - double(float(COAST_Z));
				const double inner = double(float(COAST_HALF)) - double(float(COAST_CORNER));
				const double ddx = absf(ex) - inner, ddz = absf(ez) - inner;
				double nx = 0.0, nzv = 0.0;
				if (ddx > 0.0 && ddz > 0.0) {
					const double l = std::sqrt(ddx * ddx + ddz * ddz);
					nx = signf(ex) * ddx / l;
					nzv = signf(ez) * ddz / l;
				} else if (ddx > ddz) {
					nx = signf(ex);
				} else {
					nzv = signf(ez);
				}
				const double fall = (ex * nx + ez * nzv) * RIM_RELIEF_SQUEEZE;
				const double qx = x - nx * fall, qz = z - nzv * fall;
				const double rib = nz(n_ridges, qx * 3.0 + 4127.0, qz * 3.0 - 2459.0);
				const double cut = maxf(nz(n_ridges, qx * 2.2 - 1543.0, qz * 2.2 + 3061.0), 0.0);
				const double sky = nz(n_valley_wide, qx * 2.2 - 3301.0, qz * 2.2 + 1877.0);
				rise += RIM_RELIEF * up * (rib - 0.8 * cut * cut + 0.9 * sky * smoothstep(0.55, 0.95, p));
			}
		}
		return V2::of(float(rise), float(p));
	}

	V2 broad(double x, double z) {
		double base = nz(n_continent, x, z) * CONTINENT_SWING * 2.0 + CONTINENT_LIFT;
		const double sink = COAST_HALF > 0.0 ? coast_sink(x, z) : 0.0;
		base -= sink;
		if (base > 0.0) base = LOWLAND * (1.0 - EXP(-base / LOWLAND));
		const double inland = smoothstep(-6.0, 18.0, base);
		const double hills = nz(n_hills, x, z) * HILL_TALL * 2.0 * (0.35 + 0.65 * inland);
		double h = base + hills;
		double mountain = 0.0;
		last_valley = INF;
		last_floor = INF;
		last_inland = inland;
		floor_y_ = -INF;
		if (inland > 0.0 && mountains > 0.0) {
			// RANGE_BAND+Vector2.ONE*(1.0-mountains)*0.35, in floats.
			const V2 shift = (V2::of(1.0f, 1.0f) * (1.0 - mountains)) * 0.35;
			const V2 band = V2::of(RANGE_BAND_X, RANGE_BAND_Y) + shift;
			const double where = smoothstep(band.x, band.y, nz(n_mask, x, z)) * inland;
			if (where > 0.0) {
				const double wx = x + nz(n_warp, x, z) * WARP_MOVE;
				const double wz = z + nz(n_warp, x + 7919.0, z - 3301.0) * WARP_MOVE;
				const double rn = nz(n_range, wx, wz);
				const double off = absf(rn) / RANGE_WIDTH;
				if (off < 1.0) {
					double crest = 1.0 - off;
					crest = crest * crest * (3.0 - 2.0 * crest);
					mountain = crest * where;
					const double tall = lerpf(PEAK_TALL_X, PEAK_TALL_Y, clampf(nz(n_peak, x, z) * 0.9 + 0.5, 0.0, 1.0)) * peaks;
					const double ridge = nz(n_ridges, x, z) * 0.5 + 0.5;
					double add = tall * (0.4 * POW(mountain, 1.4) + 0.75 * ridge * ridge * mountain * mountain);
					if (RIDGE_CRISP > 0.0) {
						const double a = 1.0 - off;
						const double gable = tall * where * a * smoothstep(0.0, 0.35, a) * (0.8 + 0.35 * ridge);
						add = lerpf(add, gable, minf(RIDGE_CRISP, 1.0));
					}
					if (NOTCH > 0.0) {
						const double ns = nz(n_notch, x, z);
						const double nn = absf(ns);
						if (nn < double(NOTCH_WIDTH_Y)) {
							const double e = 8.0;
							const double ngx = nz(n_notch, x + e, z) - ns;
							const double ngz = nz(n_notch, x, z + e) - ns;
							const double rgx = nz(n_range, wx + e, wz) - rn;
							const double rgz = nz(n_range, wx, wz + e) - rn;
							const double dn = std::sqrt((ngx * ngx + ngz * ngz) * (rgx * rgx + rgz * rgz));
							const double along = dn > 0.0 ? absf(ngx * rgx + ngz * rgz) / dn : 1.0;
							add *= 1.0 - minf(NOTCH, 1.0) * (1.0 - smoothstep(NOTCH_WIDTH_X, NOTCH_WIDTH_Y, nn)) * (1.0 - smoothstep(0.45, 0.8, along));
						}
					}
					h += add;
				}
			}
		}
		if (TERRACE > 0.0 && inland > 0.0) {
			const double tm = smoothstep(TERRACE_BAND_X, TERRACE_BAND_Y, nz(n_terrace, x, z)) * inland * (1.0 - smoothstep(0.3, 0.8, mountain)) * minf(TERRACE, 1.0);
			if (tm > 0.0) {
				const double ty = h / TERRACE_STEP;
				const double tf = ty - std::floor(ty);
				const double stepped = (std::floor(ty) + smoothstep(TERRACE_FLAT, 1.0, tf)) * TERRACE_STEP;
				h = lerpf(h, stepped, tm);
			}
		}
		double meadow = smoothstep(MEADOW_BAND_X, MEADOW_BAND_Y, nz(n_meadows, x, z)) * inland * (1.0 - smoothstep(0.0, 0.35, mountain));
		if (meadow > 0.0) {
			const double flat = maxf(base + hills * MEADOW_KEEP, MEADOW_ABOVE);
			h = lerpf(h, flat, meadow);
		}
		double mesa = 0.0;
		if (MESA > 0.0 && inland > 0.0) {
			const double region = smoothstep(MESA_BAND_X, MESA_BAND_Y, nz(n_mesa_mask, x, z)) * smoothstep(0.0, 0.25, inland) * (1.0 - smoothstep(0.05, 0.3, mountain)) * minf(MESA, 1.0);
			if (region > 0.0) {
				const double lv = MESA_LEVEL + (1.0 - region) * 1.2;
				const double mn = nz(n_mesa, x, z);
				if (mn > lv) {
					const double tiers = maxf(std::floor(MESA_STEPS), 1.0);
					double wall = 0.0;
					const int64_t nt = int64_t(tiers);
					for (int64_t t = 0; t < nt; ++t) {
						const double at = lv + double(t) * MESA_GAP;
						const double st = smoothstep(at, at + MESA_EDGE, mn);
						mesa += st / tiers;
						wall = maxf(wall, 1.0 - absf(2.0 * st - 1.0));
					}
					const double top = base + hills * MESA_KEEP + MESA_TALL * mesa;
					h = lerpf(h, maxf(top, MEADOW_ABOVE), minf(mesa * tiers, 1.0));
					meadow = maxf(meadow * (1.0 - smoothstep(0.0, 0.3, wall)), smoothstep(0.9, 1.0, mesa) * inland);
				}
			}
		}
		double rim_p = 0.0;
		foot_push = 0.0;
		rim_add = 0.0;
		if (RIM_TALL > 0.0) {
			const V2 r = rim(x, z);
			if (r.y > 0.0) {
				double open = 1.0;
				if (!vale.empty()) {
					const V2 va = vale_at(x, z);
					double foot = double(va.y);
					// The foot pushed out in lobes and spurs, cut back in bays (never into a lake).
					// (Further up than 700 m and the push, none of it matters.)
					const bool near = double(va.y) < 700.0 + VALE_FOOT && (VALE_FOOT > 0.0 || VALE_TALUS > 0.0);
					const double dry = near ? smoothstep(0.0, 8.0, double(va.x)) : 0.0;
					if (VALE_FOOT > 0.0 && near) {
						const double lobe = nz(n_valley_wide, x * 1.9 + 517.0, z * 1.9 - 211.0);
						const double rib = nz(n_ridges, x * 2.6 - 1733.0, z * 2.6 + 977.0);
						foot_push = VALE_FOOT * (0.45 * lobe + 0.55 * rib) * dry;
					}
					foot += foot_push;
					open = smoothstep(0.0, 500.0, foot);
					if (VALE_TALUS > 0.0 && near && foot < 500.0) {
						// Scree fans at the foot, running out onto the floor (gone into the rock up the wall).
						const double fan = 0.3 + 0.7 * smoothstep(-0.25, 0.45, nz(n_tint, x * 0.9 - 401.0, z * 0.9 + 263.0));
						const double run = smoothstep(-170.0 * fan, 500.0 * 0.15, foot) * (1.0 - smoothstep(500.0 * 0.3, 500.0, foot));
						h += VALE_TALUS * fan * run * run * dry * double(r.y);
					}
				}
				rim_p = r.y;
				rim_add = double(r.x) * open;
				h += double(r.x) * open;
				mountain = maxf(mountain, r.y);
				meadow *= 1.0 - smoothstep(0.0, 0.2, r.y);
			}
		}
		rock_ = mesa;
		last_river_r = INF;
		last_river_w = 0.0;
		last_river_y = -INF;
		last_river_flow = V2();
		river_top = -INF;
		river_k = 0.0;
		river_mouth_s = 0.0;
		river_bed = RIVER_BED;
		river_bank = RIVER_BANK;
		river_gorge = 0.0;
		// Keep the old relief beyond the watershed but do not seed stray rivers.
		if (inland > 0.0 && valleys > 0.0 && (VALE_SHORE == 0.0 || x < VALE_SHORE + 420.0)) {
			const double vx = x + nz(n_valley_warp, x, z) * VALLEY_WARP_MOVE;
			const double vz = z + nz(n_valley_warp, x - 4111.0, z + 2027.0) * VALLEY_WARP_MOVE;
			const double v = nz(n_valley, vx, vz);
			const double e = 6.0;
			const double gx = (nz(n_valley, vx + e, vz) - v) / e;
			const double gz = (nz(n_valley, vx, vz + e) - v) / e;
			const double d = absf(v) / maxf(std::sqrt(gx * gx + gz * gz), 0.25 / VALLEYS);
			const double half = floor_half * lerpf(VALLEY_SWING_X, VALLEY_SWING_Y, clampf(nz(n_valley_wide, x, z) * 0.8 + 0.5, 0.0, 1.0));
			const double side = lerpf(VALLEY_SIDE_X, VALLEY_SIDE_Y, smoothstep(0.0, 0.6, maxf(mountain, mesa))) * maxf(valleys, 1.0);
			last_valley = d;
			last_half = half;
			last_side = side;
			if (gx * gx + gz * gz > 0.0) last_across = V2(gx, gz).normalized();
			double floor_y = maxf(base + hills * VALLEY_KEEP, MEADOW_ABOVE);
			last_floor = SEA_Y + floor_y;
			if (d < half + side) {
				double fill = 0.0;
				if (rivers > 0.0 && VALE_SHORE == 0.0) {
					double k = smoothstep(0.0, 0.12, inland) * minf(valleys, 1.0) * minf(rivers, 1.0);
					if (rim_p > 0.0) k *= 1.0 - smoothstep(0.08, 0.3, rim_p);
					const double ds = v / maxf(std::sqrt(gx * gx + gz * gz), 0.25 / VALLEYS);
					fill = smoothstep(0.5, 3.0, base - double(RIVER_DROP_Y) * river_drop) * k;
					const double reach_r = RIVER_REACH + (inland < 0.95 ? double(RIVER_PLAIN_Y) * RIVER_PLAIN_SPREAD : 0.0);
					double off = signf(ds) * half * RIVER_HUG;
					bool far = k <= 0.0 || d > half * (RIVER_HUG + 2.0 * RIVER_SWAY) + (double(RIVER_WIND_X) + double(RIVER_WIND_Y)) * double(RIVER_WIND_WIDE_Y) + reach_r;
					double wide = 0.0;
					double wnd = 0.0;
					if (!far) {
						double pick = nz(n_river_side, x, z) * 4.0;
						pick = pick / std::sqrt(1.0 + pick * pick);
						wide = clampf(nz(n_river_wide, x, z) * 0.9 + 0.5, 0.0, 1.0);
						wnd = wind(x, z, wide);
						off = half * (pick * RIVER_HUG + nz(n_river_meander, x, z) * 2.0 * RIVER_SWAY * absf(pick)) + wnd;
						far = absf(ds - off) > reach_r;
					}
					if (far) {
						last_river_r = ds - off;
						const double mean_mouth = mouth(base - double(RIVER_DROP_Y) * river_drop);
						last_river_w = (double(RIVER_WIDTH_X) + double(RIVER_WIDTH_Y)) * 0.25 * river_width * k * (1.0 + RIVER_FLARE * river_flare * mean_mouth * mean_mouth * minf(river_mouth, 1.0));
						last_river_y = SEA_Y + mouth_level(base - double(RIVER_DROP_Y) * river_drop);
					} else {
						const double pinch = 1.0 + double(RIVER_PINCH_X) * nz(n_river_wide, x * RIVER_WIDE / double(RIVER_PINCH_SIZE_X) + 911.0, z * RIVER_WIDE / double(RIVER_PINCH_SIZE_X) - 377.0) + double(RIVER_PINCH_Y) * nz(n_river_wide, x * RIVER_WIDE / double(RIVER_PINCH_SIZE_Y) - 1531.0, z * RIVER_WIDE / double(RIVER_PINCH_SIZE_Y) + 263.0);
						double w = lerpf(RIVER_WIDTH_X, RIVER_WIDTH_Y, wide) * river_width * 0.5 * k * pinch;
						const double drop = lerpf(RIVER_DROP_X, RIVER_DROP_Y, wide) * river_drop;
						const double mo = mouth(base - drop);
						const double flare = 1.0 + RIVER_FLARE * river_flare * mo * mo * minf(river_mouth, 1.0);
						w *= flare;
						const double gw = maxf(std::sqrt(gx * gx + gz * gz), 0.25 / VALLEYS);
						double scale = 1.0;
						V2 along = V2(-gz, gx) / gw;
						// (Its winding tilts the line off the valley's.)
						const V2 wg = V2(valley_at(x + 4.0, z) - v, valley_at(x, z + 4.0) - v) * 0.25 - V2(wind(x + 4.0, z, wide) - wnd, wind(x, z + 4.0, wide) - wnd) * (0.25 * gw);
						const double wl = wg.length();
						if (wl > 1e-7) {
							scale = clampf(gw / wl, 0.25, 4.0);
							along = V2::of(-wg.y, wg.x) / wl;
						}
						const double r = (ds - off) * scale;
						const double s = absf(r);
						const double bank = RIVER_BANK * lerpf(RIVER_BANK_SWING_X, RIVER_BANK_SWING_Y, bank_swing(x, z, r));
						const double top = maxf(base, MEADOW_ABOVE);
						const double water = mouth_level(base - drop);
						const double near = (1.0 - smoothstep(w + bank, w + bank + RIVER_RAMP, s)) * k;
						floor_y = lerpf(floor_y, top, near);
						last_river_r = r;
						last_river_w = w;
						last_river_y = SEA_Y + water;
						river_top = SEA_Y + top;
						river_k = k;
						river_mouth_s = mo;
						river_bed = RIVER_BED + RIVER_MOUTH_DEEP * mo * minf(river_mouth, 1.0);
						river_bank = bank;
						if (s < w + RIVER_BANK + 16.0 && water > 0.0) {
							const double ax = along.x, az = along.y;
							const double fall = (lowland(x - ax * 30.0, z - az * 30.0) - lowland(x + ax * 30.0, z + az * 30.0)) / 60.0;
							const double speed = (double(RIVER_FLOW_X) + std::sqrt(absf(fall)) * double(RIVER_FLOW_Y)) / flare;
							last_river_flow = (along * clampf(fall / RIVER_STILL, -1.0, 1.0)) * speed;
						}
					}
				}
				floor_y_ = SEA_Y + floor_y;
				last_floor = floor_y_;
				const double t = clampf((d - half) / side, 0.0, 1.0);
				double keep = t * t * (3.0 - 2.0 * t);
				double cut_in = inland;
				if (rivers > 0.0 && VALE_SHORE == 0.0 && river_cut > 0.0) {
					const double tc = clampf((d - half) / (side * RIVER_CUT_SIDE), 0.0, 1.0);
					cut_in = lerpf(inland, lerpf(smoothstep(0.0, RIVER_INLAND, inland), inland, tc * tc * (3.0 - 2.0 * tc)), minf(river_cut, 1.0));
				}
				keep = lerpf(1.0, keep, minf(valleys, 1.0) * cut_in);
				if (rim_p > 0.0) keep = lerpf(keep, 1.0, smoothstep(0.1, 0.45, rim_p));
				if (h > floor_y) h = floor_y + (h - floor_y) * keep;
				else if (fill > 0.0 && river_fill > 0.0) {
					const double tf = clampf((d - half) / RIVER_FILL_SIDE, 0.0, 1.0);
					const double keep_f = lerpf(1.0, tf * tf * (3.0 - 2.0 * tf), minf(valleys, 1.0) * cut_in);
					h = lerpf(h, floor_y + (h - floor_y) * keep_f, fill * minf(river_fill, 1.0));
				}
				const double floor_meadow = (1.0 - smoothstep(half * 0.7, half + side * 0.2, d)) * inland * minf(valleys, 1.0);
				meadow = maxf(meadow, floor_meadow);
			}
		}
		// A coastal watershed is bounded on the west. At other shores fade the
		// off-floor uplift, leaving the channel free to cut through to sea.
		if (!vale.empty() && (VALE_SHORE == 0.0 || x > VALE_SHORE)) {
			const double natural = h;
			const V2 va = vale_at(x, z);
			double keep = VALE_KEEP + (1.0 - VALE_KEEP) * smoothstep(0.0, 700.0, double(va.y) + foot_push);
			if (vale_width > 0.0) {
				// Same floodplain on both sides of a braid, even when the
				// closest channel switches from a wide one to a narrow one.
				const double reach = maxf(VALE_RIVER, vale_width) + RIVER_BANK + RIVER_RAMP;
				keep *= smoothstep(reach * 0.5, reach * 1.5, absf(vale_r));
				last_river_r = vale_r;
				last_river_w = vale_width;
				river_top = SEA_Y + double(va.x);
				// Never under the lake's water (LandField: the vale river).
				last_river_y = SEA_Y + mouth_level(double(va.x) - 2.4);
				river_k = 1.0;
				river_mouth_s = 0.0;
				river_bed = RIVER_BED + 0.8;
				river_bank = RIVER_BANK;
				river_gorge = vale_gorge;
				if (VALE_SHORE > 0.0 && x > 5220.0 && x < 6680.0 && z > 5970.0 && z < 7290.0) {
					double fans = smoothstep(5220.0,5460.0,x)*(1.0-smoothstep(6430.0,6680.0,x));
					fans *= smoothstep(5970.0,6210.0,z)*(1.0-smoothstep(7050.0,7290.0,z));
					river_bank += fans*(7.0+11.0*bank_swing(x,z,vale_r));
				}
				// Let the current die away smoothly as a channel opens into a basin.
				const double speed = vale_widths.empty() ? 2.6 : 2.6 * (1.0 - smoothstep(70.0, 172.0, vale_width));
				last_river_flow = V2::of(float(vale_dx * speed), float(vale_dz * speed));
			}
			double vx = double(va.x);
			const double hills_w = VALE_HILLS > 0.0 ? hills_k(x, z, rim_p) : 0.0;
			if (hills_w > 0.0) {
				// Hill country: the climb off the floors eased off, the ranges let down.
				if (vale_lift > HILLS_LIFT_X) {
					const double over = vale_lift - HILLS_LIFT_X;
					vx -= hills_w * (over - HILLS_LIFT_Y * (1.0 - std::exp(-over / HILLS_LIFT_Y)));
				}
				const double hn = h - rim_add;
				if (hn > HILLS_SQUASH_X) h -= hills_w * (hn - HILLS_SQUASH_X) * (1.0 - HILLS_SQUASH_Y);
				mountain *= 1.0 - hills_w * (1.0 - HILLS_SQUASH_Y);
			}
			h = vx + h * keep + vale_wedge;
			if (hills_w > 0.0) h += hills_w * hills_roll(x, z, vx);
			if (VALE_KNOLL > 0.0 && vale_busy > 0.0 && double(va.y) < 60.0) {
				// Knolls on a busy floor, off the river, in groups (land_field.gd `_knolls`).
				double kw = minf(vale_busy * 2.5, 1.0) * smoothstep(40.0, 110.0, absf(vale_r)) * (1.0 - smoothstep(0.0, 60.0, double(va.y)));
				if (kw > 0.0) kw *= smoothstep(KNOLL_GROUP_X, KNOLL_GROUP_Y, nz(n_valley_wide, x * 0.8 + 733.0, z * 0.8 - 1499.0));
				// None among the fins (their slots stay open).
				if (kw > 0.0) {
					const int64_t nb = int64_t(fin_box.size()) / 4;
					for (int64_t fb = 0; fb < nb; ++fb) {
						const double *b = fin_box.data() + fb * 4;
						const double d = minf(minf(x - double(float(b[0])), double(float(b[2])) - x), minf(z - double(float(b[1])), double(float(b[3])) - z));
						if (d > -KNOLL_FIN_CLEAR) kw *= smoothstep(0.0, KNOLL_FIN_CLEAR, -d);
					}
				}
				if (kw > 0.0) {
					const double kn = knolls_at(x, z) * kw;
					h += kn * VALE_KNOLL;
					meadow *= (1.0 - smoothstep(0.15, 0.5, kn)) * (1.0 - knoll_rock * kw);
				}
			}
			if (VALE_HUMMOCK > 0.0 && double(va.y) < 80.0) {
				// A floor's roll: hummocks and swales, off the river and the lakes.
				double hk = (1.0 - smoothstep(20.0, 80.0, double(va.y))) * smoothstep(30.0, 90.0, absf(vale_r)) * smoothstep(2.0, 10.0, double(va.x));
				if (hk > 0.0) hk *= smoothstep(0.0, 0.3, nz(n_valley_wide, x * 1.4 + 2311.0, z * 1.4 - 1291.0));
				if (hk > 0.0) h += VALE_HUMMOCK * hk * nz(n_hills, x * 2.6 + 1201.0, z * 2.6 - 733.0);
			}
			if (!vale_fins.empty()) {
				const double fin = fins_at(x, z);
				if (fin > 0.0 || fin_dig < 0.0) {
					h += fin + fin_dig;
					meadow *= 1.0 - fin_rock;
				}
			}
			if (!vale_scarps.empty()) {
				// (The river through it in a gorge of its own cutting.)
				const double sc = scarps_at(x, z) * smoothstep(SCARP_GORGE_X, SCARP_GORGE_Y, absf(vale_r));
				if (sc != 0.0) {
					h += sc;
					meadow *= 1.0 - scarp_rock;
				}
			}
			rock_ = maxf(rock_, vale_rock);
			meadow *= 1.0 - smoothstep(0.2, 0.6, vale_rock);
			meadow = maxf(meadow * smoothstep(0.0, 300.0, double(va.y)), 1.0 - smoothstep(0.0, 60.0, double(va.y)));
			if (VALE_SHORE != 0.0) {
				const double coast = smoothstep(VALE_SHORE, VALE_SHORE + 420.0, x) *
						(1.0 - smoothstep(15.0, 240.0, sink) * smoothstep(0.0, 320.0, va.y));
				if (coast < 1.0) h = lerpf(natural, h, coast);
			}
		}
		if (absf(h) < BEACH * 2.0) h = h * lerpf(0.45, 1.0, smoothstep(0.0, BEACH * 2.0, absf(h)));
		last_mountain = mountain;
		return V2(SEA_Y + h, meadow);
	}

	// The river's line wound off the floor's (land_field.gd `_wind`).
	double wind(double x, double z, double wide) const {
		const double a = lerpf(RIVER_WIND_WIDE_X, RIVER_WIND_WIDE_Y, wide);
		const double b = RIVER_MEANDER / double(RIVER_WIND_SIZE_X);
		const double c = RIVER_MEANDER / double(RIVER_WIND_SIZE_Y);
		return a * (double(RIVER_WIND_X) * nz(n_river_meander, x * b - 2741.0, z * b + 1187.0) + double(RIVER_WIND_Y) * nz(n_river_meander, x * c + 653.0, z * c - 3119.0));
	}

	// Where a side's bank run is in its swing (land_field.gd `_bank_swing`).
	double bank_swing(double x, double z, double r) const {
		const double b = RIVER_SIDE / RIVER_BANK_SIZE;
		const double ox = r >= 0.0 ? 417.0 : -2203.0, oz = r >= 0.0 ? 91.0 : 1777.0;
		return clampf(nz(n_river_side, x * b + ox, z * b + oz) * 0.9 + 0.5, 0.0, 1.0);
	}

	double mouth(double lv) const {
		if (river_mouth <= 0.0) return 0.0;
		return 1.0 - smoothstep(0.0, RIVER_MOUTH_RISE, lv);
	}

	double mouth_level(double lv) const {
		if (river_mouth <= 0.0) return maxf(lv, 0.0);
		const double e = RIVER_MOUTH_EASE;
		if (lv >= e) return lv;
		if (lv <= -e) return 0.0;
		return (lv + e) * (lv + e) / (4.0 * e);
	}

	double lowland(double x, double z) const {
		double b = nz(n_continent, x, z) * CONTINENT_SWING * 2.0 + CONTINENT_LIFT;
		if (b > 0.0) b = LOWLAND * (1.0 - EXP(-b / LOWLAND));
		return b;
	}

	double valley_at(double x, double z) const {
		const double vx = x + nz(n_valley_warp, x, z) * VALLEY_WARP_MOVE;
		const double vz = z + nz(n_valley_warp, x - 4111.0, z + 2027.0) * VALLEY_WARP_MOVE;
		return nz(n_valley, vx, vz);
	}

	double river_at(double h) {
		double w = last_river_w;
		const double s = absf(last_river_r);
		const double water = last_river_y;
		const double top = river_top;
		const double drop = top - water;
		double core = w + river_bank;
		if (s > core + RIVER_RAMP + double(RIVER_PLAIN_Y) * RIVER_PLAIN_SPREAD) {
			last_river = s - w;
			return h;
		}
		const double raise = (1.0 - smoothstep(core, core + RIVER_RAMP, s)) * smoothstep(0.5, 3.0, water - SEA_Y) * river_k;
		if (h < top && raise > 0.0) h = lerpf(h, top, raise);
		const double over = h - top;
		if (over > 0.0) {
			const double plain = (1.0 - smoothstep(core, core + RIVER_RAMP + over * RIVER_PLAIN_SPREAD, s)) * river_k * (1.0 - smoothstep(RIVER_PLAIN_X, RIVER_PLAIN_Y, over)) * (1.0 - smoothstep(0.0, 0.15, last_mountain)) * (1.0 - smoothstep(0.55, 0.95, last_inland));
			h -= over * plain;
		}
		const double banked = smoothstep(water - 2.5, water - 0.4, h) * (1.0 - smoothstep(double(RIVER_PLAIN_X) * 0.6, RIVER_PLAIN_X, h - top));
		w *= banked;
		last_river_w = w;
		last_river = s - w;
		if (w <= 0.0) return h;
		core = w + river_bank;
		double cut;
		if (s < w) {
			const double u = s / w;
			// (Never under RIVER_MOUTH_FLOOR below the sea; the mouth's extra
			// depth eased out with the river's strength. LandField `_river`.)
			double bed = river_bed;
			if (river_floor > 0.0) {
				bed = minf(bed, water - SEA_Y + RIVER_MOUTH_FLOOR);
				bed = RIVER_BED + maxf(bed - RIVER_BED, 0.0) * clampf(river_k, 0.0, 1.0);
			}
			cut = water - bed * (1.0 - POW(u, 2.0 + 2.0 * river_mouth_s));
		} else if (s < core) {
			const double u = (s - w) / river_bank;
			cut = water + drop * u * u * (3.0 - 2.0 * u);
		} else {
			const double o = s - core;
			cut = water + drop + o * (1.0 + o * 0.04 + GORGE_CUT * river_gorge);
		}
		double keep = 1.0;
		if (detail > 1.0) keep = smoothstep(2.5, 4.5, (core * 2.0) / detail);
		// (At a mouth the cut holds to the river's end, not faded with `banked`;
		// LandField RIVER_MOUTH_FLOOR.)
		double hold = banked;
		if (river_floor > 0.0) hold = lerpf(banked, 1.0, river_mouth_s * minf(river_mouth, 1.0) * minf(river_floor, 1.0));
		if (cut < h) h -= (h - cut) * keep * hold;
		return h;
	}

	// --- The carve --------------------------------------------------------------------
	static int64_t lat_key(int64_t i, int64_t j) {
		return int64_t(uint64_t(i) << 32) ^ (j & 0xFFFFFFFFLL);
	}

	V3 node(int64_t i, int64_t j) {
		const int64_t slot = (i & (LAT_SLOTS - 1)) + (j & (LAT_SLOTS - 1)) * LAT_SLOTS;
		const int64_t key = lat_key(i, j);
		if (node_key[slot] == key && node_set[slot] == 1)
			return V3(node_v[slot * 3], node_v[slot * 3 + 1], node_v[slot * 3 + 2]);
		const double g = CARVE_GRID;
		const double hx0 = lat_h(i - 1, j);
		const double hx1 = lat_h(i + 1, j);
		const double hz0 = lat_h(i, j - 1);
		const double hz1 = lat_h(i, j + 1);
		const double hc = lat_h(i, j);
		const V3 v(hc, (hx1 - hx0) / (2.0 * g), (hz1 - hz0) / (2.0 * g));
		node_key[slot] = key;
		node_set[slot] = 1;
		node_v[slot * 3] = v.x;
		node_v[slot * 3 + 1] = v.y;
		node_v[slot * 3 + 2] = v.z;
		return v;
	}

	double lat_h(int64_t i, int64_t j) {
		const int64_t slot = (i & (LAT_SLOTS - 1)) + (j & (LAT_SLOTS - 1)) * LAT_SLOTS;
		const int64_t key = lat_key(i, j);
		if (h_key[slot] == key && h_set[slot] == 1) return h_v[slot];
		const double h = broad(double(i) * CARVE_GRID, double(j) * CARVE_GRID).x;
		h_key[slot] = key;
		h_set[slot] = 1;
		h_v[slot] = h;
		return h;
	}

	V3 broad_slope(double x, double z) {
		if (h_set.empty()) {
			const size_t slots = size_t(LAT_SLOTS) * LAT_SLOTS;
			node_key.assign(slots, 0);
			node_set.assign(slots, 0);
			node_v.assign(slots * 3, 0.0);
			h_key.assign(slots, 0);
			h_set.assign(slots, 0);
			h_v.assign(slots, 0.0);
		}
		const double fx = x / CARVE_GRID;
		const double fz = z / CARVE_GRID;
		const int64_t i = floori(fx);
		const int64_t j = floori(fz);
		const double u = fx - double(i);
		const double v = fz - double(j);
		if (i != int64_t(bs_key_x) || j != int64_t(bs_key_y)) {
			bs_key_x = int32_t(i);
			bs_key_y = int32_t(j);
			bs_00 = node(i, j);
			bs_10 = node(i + 1, j);
			bs_01 = node(i, j + 1);
			bs_11 = node(i + 1, j + 1);
		}
		return bs_00.lerp(bs_10, u).lerp(bs_01.lerp(bs_11, u), v);
	}

	static int64_t hash3(int64_t i, int64_t j, int64_t salt) {
		uint64_t h = (uint64_t(i) * 73856093u) ^ (uint64_t(j) * 19349663u) ^ (uint64_t(salt) * 83492791u);
		h = (h ^ uint64_t(int64_t(h) >> 13)) * 1274126177u;
		h = (h ^ uint64_t(int64_t(h) >> 16)) * 1103515245u;
		return int64_t(h ^ uint64_t(int64_t(h) >> 15)) & 0xFFFFFF;
	}

	static double rand01(int64_t h, int64_t k) {
		const uint64_t m = uint64_t(h) * (uint64_t(k) * 2654435761u + 1u);
		return double((int64_t(m) >> 7) & 0xFFFF) / 65535.0;
	}

	const float *facet_cells(int64_t ci, int64_t cj, int64_t salt) {
		if (ci == int64_t(fc_key_x) && cj == int64_t(fc_key_y)) return fc;
		fc_key_x = int32_t(ci);
		fc_key_y = int32_t(cj);
		int n = 0;
		for (int64_t dj = -1; dj < 2; ++dj) {
			for (int64_t di = -1; di < 2; ++di) {
				const int64_t hh = hash3(ci + di, cj + dj, salt);
				const double cx = (double(ci + di) + 0.1 + 0.8 * rand01(hh, 1)) * FACET_CELL;
				const double cz = (double(cj + dj) + 0.1 + 0.8 * rand01(hh, 2)) * FACET_CELL;
				const V3 c = broad_slope(cx, cz);
				V2 cg = V2::of(c.y, c.z);
				const double cl = cg.length();
				cg = cg + ((V2(rand01(hh, 3) - 0.5, rand01(hh, 4) - 0.5) * 2.0) * FACET_TILT) * cl;
				fc[n] = float(cx);
				fc[n + 1] = float(cz);
				fc[n + 2] = c.x;
				fc[n + 3] = cg.x;
				fc[n + 4] = cg.y;
				fc[n + 5] = float((rand01(hh, 5) - 0.5) * 2.0 * FACET_STEP * smoothstep(0.2, 0.8, cl));
				n += 6;
			}
		}
		return fc;
	}

	const float *gully_cells(int o, int64_t i, int64_t j, int64_t salt) {
		float *got = gc[o];
		if (int64_t(gc_key_x[o]) == i && int64_t(gc_key_y[o]) == j) return got;
		gc_key_x[o] = int32_t(i);
		gc_key_y[o] = int32_t(j);
		const double size = GULLY_SIZE[o];
		for (int c = 0; c < 4; ++c) {
			const int64_t hh = hash3(i + (c & 1), j + (c >> 1), salt + int64_t(o) * 1013);
			got[c * 2] = float(TAU / (size * (1.0 + (rand01(hh, 1) - 0.5) * 2.0 * GULLY_JITTER)));
			got[c * 2 + 1] = float(rand01(hh, 2) * TAU);
		}
		return got;
	}

	double keep_of(double size) const {
		if (detail <= 1.0) return 1.0;
		return smoothstep(CARVE_FADE_X, CARVE_FADE_Y, size / detail);
	}

	double carve_at(double x, double z, double h, double meadow, double mountain, double floor_y) {
		const V3 bs = broad_slope(x, z);
		const V2 slope = V2::of(bs.y, bs.z);
		const double steep = slope.length();
		const double mask = smoothstep(CARVE_SLOPE_X, CARVE_SLOPE_Y, steep) * smoothstep(CARVE_MOUNTAIN_X, CARVE_MOUNTAIN_Y, mountain) * (1.0 - smoothstep(0.2, 0.5, meadow)) * minf(carve, 2.0);
		if (mask <= 0.0) return h;
		const int64_t salt = int64_t(uint64_t(seed) * 31u + 7u);
		const double fk = keep_of(FACET_CELL) * FACET_KEEP * minf(mask, 1.0) * minf(carve_blocks, 1.0 / FACET_KEEP);
		V2 g = slope;
		if (fk > 0.0) {
			const float *cells = facet_cells(floori(x / FACET_CELL), floori(z / FACET_CELL), salt);
			double sum = 0.0, plane = 0.0, gsx = 0.0, gsz = 0.0;
			for (int n = 0; n < 54; n += 6) {
				const double dx = x - double(cells[n]);
				const double dz = z - double(cells[n + 1]);
				const double w = EXP(-FACET_EDGE * (dx * dx + dz * dz));
				if (w < 1e-3) continue;
				plane += w * (double(cells[n + 2]) + double(cells[n + 3]) * dx + double(cells[n + 4]) * dz + double(cells[n + 5]));
				gsx += w * double(cells[n + 3]);
				gsz += w * double(cells[n + 4]);
				sum += w;
			}
			const V2 gsum(gsx, gsz);
			if (sum > 0.0) {
				h = lerpf(h, plane / sum, fk);
				g = g.lerp(gsum / sum, fk);
			}
		}
		const double bk = minf(keep_of(BENCH) * mask * smoothstep(0.2, 0.55, nz(n_bench_band, x, z)) * carve_ledges, 1.0);
		if (bk > 0.0) {
			const double warp = nz(n_bench_warp, x, z) * BENCH * BENCH_WARP;
			const double y = (h - SEA_Y + warp) / BENCH;
			const double f = y - std::floor(y);
			const double stepped = (std::floor(y) + smoothstep(BENCH_FLAT, 1.0, f)) * BENCH - warp + SEA_Y;
			h = lerpf(h, stepped, bk);
			last_cavity = maxf(last_cavity, bk * (1.0 - smoothstep(0.0, 0.18, absf(f - BENCH_FLAT - 0.04))));
			last_ridge = maxf(last_ridge, bk * (1.0 - smoothstep(0.0, 0.1, minf(f, 1.0 - f))) * 0.8);
		}
		for (int o = 0; o < 3; ++o) {
			const double gsize = GULLY_SIZE[o];
			const double gdepth = GULLY_DEPTH[o];
			const double gk = keep_of(gsize) * mask * carve_gullies;
			if (gk <= 0.0) continue;
			const double glen = g.length();
			if (glen < 1e-4) break;
			const V2 down = g / glen;
			const V2 across = V2::of(-down.y, down.x);
			const double ax = across.x, ay = across.y;
			const double lx = x / gsize;
			const double lz = z / gsize;
			const int64_t i = floori(lx);
			const int64_t j = floori(lz);
			double u = lx - double(i);
			double v = lz - double(j);
			u = u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
			v = v * v * v * (v * (v * 6.0 - 15.0) + 10.0);
			const float *corner = gully_cells(o, i, j, salt);
			const double sz = gsize;
			const double base = x * ax + z * ay - sz * (double(i) * ax + double(j) * ay);
			const double a0 = base * double(corner[0]) + double(corner[1]);
			const double a1 = (base - sz * ax) * double(corner[2]) + double(corner[3]);
			const double a2 = (base - sz * ay) * double(corner[4]) + double(corner[5]);
			const double a3 = (base - sz * (ax + ay)) * double(corner[6]) + double(corner[7]);
			const double w0 = (1.0 - u) * (1.0 - v);
			const double w1 = u * (1.0 - v);
			const double w2 = (1.0 - u) * v;
			const double w3 = u * v;
			const double wave = w0 * COS(a0) + w1 * COS(a1) + w2 * COS(a2) + w3 * COS(a3);
			const double dwave = -(w0 * SIN(a0) * double(corner[0]) + w1 * SIN(a1) * double(corner[2]) + w2 * SIN(a2) * double(corner[4]) + w3 * SIN(a3) * double(corner[6]));
			const double amp = smoothstep(-0.25, 0.35, nz(n_gully_amp, x / sz * 0.35 + double(o) * 97.0, z / sz * 0.35 - double(o) * 61.0));
			if (amp <= 0.0) continue;
			const double groove = clampf((1.0 - wave) * 0.5, 0.0, 1.0);
			const double gp1 = POW(groove, GULLY_SHARP - 1.0);
			const double gp = gp1 * groove;
			const double depth = gdepth * gk * amp * clampf(steep, 0.6, 1.6);
			const double weight = GULLY_SHADE[o] * gk * amp;
			const double rim = 1.0 - groove;
			last_cavity = maxf(last_cavity, weight * gp);
			last_ridge = maxf(last_ridge, weight * rim * rim * rim);
			h -= depth * gp;
			g = g + across * (depth * GULLY_SHARP * gp1 * 0.5 * dwave);
		}
		if (floor_y > -INF) h = maxf(h, floor_y);
		return h;
	}

	V2 old_sample(double x, double z) {
		double base = nz(n_continent, x, z) * CONTINENT_SWING * 2.0 + CONTINENT_LIFT;
		if (base > 0.0) base = LOWLAND * (1.0 - EXP(-base / LOWLAND));
		const double inland = smoothstep(-6.0, 18.0, base);
		double h = base + nz(n_hills, x, z) * HILL_TALL * 2.0 * (0.35 + 0.65 * inland);
		const double mountain = smoothstep(MOUNTAIN_BAND_X, MOUNTAIN_BAND_Y, nz(n_mask, x, z)) * inland;
		if (mountain > 0.0) {
			const double ridge = nz(n_ridges, x, z) * 0.5 + 0.5;
			h += ridge * ridge * MOUNTAIN_TALL * mountain;
		}
		const double meadow = smoothstep(MEADOW_BAND_X, MEADOW_BAND_Y, nz(n_meadows, x, z)) * inland * (1.0 - mountain);
		if (meadow > 0.0) {
			const double flat = maxf(base + (h - base) * MEADOW_KEEP, MEADOW_ABOVE);
			h = lerpf(h, flat, meadow);
		}
		if (absf(h) < BEACH * 2.0) h = h * lerpf(0.45, 1.0, smoothstep(0.0, BEACH * 2.0, absf(h)));
		return V2(SEA_Y + h, meadow);
	}
};

} // namespace zsland
