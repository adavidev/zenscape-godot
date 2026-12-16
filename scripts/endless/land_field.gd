extends RefCounted
## The endless land's field: its height, its meadows and its colour at any
## world XZ point, from a seed alone, so the same seed always grows the same
## land (docs/design/endless-flight/round-1-handoff.md,
## terrain-shape-handoff.md). Plain maths over FastNoiseLite; each worker
## builds its own field (`new(seed)`), so chunks are made off the main
## thread without sharing one. The maths runs natively (C++,
## native/terrain_kernels/land_field.h) when the library is built, else in
## GDScript (`GDField` below), the same land either way
## (native-land-handoff.md); --land-native=0 the GDScript field.
##
## The land, in metres over the sea (`SEA_Y` world):
##   continents  CONTINENT, very broad: where land stands and where it
##               sinks under the sea, the coast between.
##   hills       HILLS, rolling, softer near the coast.
##   ranges      long winding mountain ranges along the crest lines of a
##               warped noise (RANGES), standing where RANGE_MASK rises:
##               a massif under ridged crests (RIDGES), each stretch its own
##               height (PEAK_TALL), snow on top.
##   meadows     where MEADOWS' mask rises (none on the ranges): the hills
##               eased out into broad, near-flat turf.
##   valleys     carved along the zero lines of another warped noise
##               (VALLEYS): long and winding, a flat floor (a meadow) as
##               wide as WorldScale.opening(TOY_VALLEY), steep sides through
##               the ranges, gentle through the hills. With the meadows they
##               keep a flat to land on always in reach (AGENTS.md).
## Every number is a knob here; `--seed=` picks the land. Flags (read per
## field): --mountains=X how much land the ranges cover (1; 0 none),
## --peaks=X their height (1), --valleys=X how deep the valleys cut (1;
## over 1 their sides widen; 0 or --no-valleys none), --old-land round one's land exactly.
##   carve       erosion cut into the steep rock only (`_carve`, CARVE_*):
##               broken block planes, ledges, gullies down the fall line at
##               three sizes; never on meadows or valley floors.
##               --no-carve the land uncarved, --carve=X its strength,
##               --carve-blocks= / --carve-ledges= / --carve-gullies= each
##               form's share (rock-carve-handoff.md).
##   rivers      one down each valley (`_river`, RIVER_*): a channel along a
##               line near one edge of the floor, its water drawn by the
##               ground shader at `last_river_y`, the level falling with
##               the lowland to the sea. --no-rivers the land as before
##               (rivers-handoff.md).
##   ponds       still water in hollows on the meadows (land_ponds.gd), a
##               layer over the field cut in by LandField; they read as
##               still rivers. --ponds=X their density, 0 none
##               (ponds-handoff.md).
##   splits      split mountains: a slot canyon cut through a range, foot to
##               foot (split_sites.gd), a layer cut in last; the world's
##               `splits` layer (wilderness), --splits=X their density, 0 or
##               --no-splits none (split-mountain-handoff.md).

const WorldScale = preload("res://scripts/world_scale.gd")
const WorldProfile = preload("res://scripts/endless/world/world_profile.gd")

## The sea's height in the world.
const SEA_Y := -40.0
## The endless flight's air (m over the sea): it flies as ever up to
## THIN_OVER, over the Peak's tallest tip (1480) with room to loop above it,
## so no climb on the mountain costs more than a climb off the sea. Then the
## air thins (SkyPlane `use_thin`) and the climb fades out at CEILING_OVER,
## the top of the lightest preset (the heavier ones top out lower:
## FlightWeight `ceiling`). Over it the nose is held level (SkyGlide
## `ceiling_y`). The isles' fixed CEILING (95 world) is 135 over this sea.
## `--climb=old` flies the slow thin air from 215 m instead (the _OLD pair).
const THIN_OVER := 1700.0
const CEILING_OVER := 2100.0
const THIN_OVER_OLD := 215.0
const CEILING_OVER_OLD := 1520.0
## Continents: their scale (m), the height they swing (m) and the lift that
## sets how much is land (more is more land).
const CONTINENT := 3600.0
const CONTINENT_SWING := 70.0
const CONTINENT_LIFT := 14.0
const LOWLAND := 26.0
## Rolling hills: their scale and height (m).
const HILLS := 320.0
const HILL_TALL := 16.0
## The sea round a world with an edge (the recipe's coast_ keys): the wobble's
## noise scale (m), and how far past the edge line (m) the plane is eased
## home, from a first nudge to a full turn (`fence`).
const COAST_WOBBLE_SCALE := 1500.0
const FENCE_FROM := 2000.0
const FENCE_FULL := 3200.0
## Round one's mountains (--old-land): the mask's scale (m) and its band,
## the ridges' scale and their height (m).
const MOUNTAINS := 2600.0
const MOUNTAIN_BAND := Vector2(0.18,0.5)
const MOUNTAIN_TALL := 105.0
## The ranges: the crest lines' scale (m) and how far either side of a crest
## (in noise) the range reaches; the mask that says where ranges stand, its
## scale and band (lower is more ranges); the warp that winds them (scale,
## m moved).
const RANGES := 2300.0
const RANGE_WIDTH := 0.36
const RANGE_MASK := 3400.0
const RANGE_BAND := Vector2(-0.50,-0.12)
const WARP := 1500.0
const WARP_MOVE := 520.0
## The ridges on the ranges (ridged noise): scale (m).
const RIDGES := 700.0
## How tall the ranges stand over the lowland (m): the low and high stretch,
## varying along a range over PEAK_SCALE m.
const PEAK_TALL := Vector2(95.0,215.0)
const PEAK_SCALE := 1700.0
## Meadows: the mask's scale (m), its band, how flat the flats are (the
## share of the hills they keep) and the least they stand over the sea.
const MEADOWS := 650.0
const MEADOW_BAND := Vector2(-0.05,0.22)
const MEADOW_KEEP := 0.07
const MEADOW_ABOVE := 3.0
## Valleys: the zero lines' scale (m) and warp; the floor's toy-era width
## (WorldScale.opening, ~100 m at the knobs) and how it swings (x); the
## sides' width (m) through hills and through ranges; the share of the
## hills the floor keeps.
const VALLEYS := 2100.0
const VALLEY_WARP := 1100.0
const VALLEY_WARP_MOVE := 380.0
const TOY_VALLEY := 50.0
const VALLEY_SWING := Vector2(0.75,1.7)
const VALLEY_SIDE := Vector2(300.0,150.0)
const VALLEY_KEEP := 0.08
## The built land's forms (overgrown-land-handoff.md), each off (0) unless a
## world's recipe turns it on, so a world without them grows bit for bit as
## before.
## Cut ridges: RIDGE_CRISP blends the ranges' rounded massif toward a gable
## (sharp crest, straight flanks, the ridged noise only a ripple on it); NOTCH
## the depth (share of the range's height) of clean flat-floored notches where
## the zero lines of a noise (NOTCH_SCALE m) cross a crest, NOTCH_WIDTH their
## floor and lip (|noise|).
const RIDGE_CRISP := 0.0
const NOTCH := 0.0
const NOTCH_SCALE := 1300.0
const NOTCH_WIDTH := Vector2(0.025,0.07)
## Terraces on the hills (and a range's lower flanks): TERRACE their strength,
## a tread every TERRACE_STEP m of height, TERRACE_FLAT of each step the tread
## (the rest the riser), where a mask noise (TERRACE_SCALE m) rises through
## TERRACE_BAND.
const TERRACE := 0.0
const TERRACE_STEP := 5.0
const TERRACE_FLAT := 0.65
const TERRACE_SCALE := 1500.0
const TERRACE_BAND := Vector2(-0.15,0.2)
## Mesas: tablelands MESA_TALL m over the lowland (MESA strength 0..1), where
## a noise (MESA_SCALE m) stands over MESA_LEVEL, their walls MESA_EDGE of the
## noise wide (sheer), in MESA_STEPS tiers MESA_GAP of the noise apart (a
## ledge between), their tops keeping MESA_KEEP of the hills; only where a
## broad mask (MESA_MASK m) rises through MESA_BAND, away from the ranges.
const MESA := 0.0
const MESA_TALL := 50.0
const MESA_SCALE := 800.0
const MESA_LEVEL := 0.3
const MESA_EDGE := 0.035
const MESA_STEPS := 2.0
const MESA_GAP := 0.12
const MESA_KEEP := 0.12
const MESA_MASK := 3800.0
const MESA_BAND := Vector2(-0.1,0.25)
## The coast: the beach's height band over the sea (m).
const BEACH := 2.2
## Snow from SNOW m over the sea, on what is no steeper than the shader's.
const SNOW := 125.0
## The carve (rock-carve-handoff.md): erosion cut into the steep rock only,
## all local maths, so a chunk, a collider and the plane's ground agree.
## The broad land's slope is read off a lattice of CARVE_GRID m (cached per
## field) and eased between its nodes. Carving rises in over the slope
## band CARVE_SLOPE (rise over run; the ground shader's rock starts near
## 0.75), only where a range stands (CARVE_MOUNTAIN) and never on a meadow
## or a valley floor (both flat, and the meadow mask fades it too).
const CARVE_GRID := 8.0
const CARVE_SLOPE := Vector2(0.38,0.9)
const CARVE_MOUNTAIN := Vector2(0.004,0.08)
## Blocks: Voronoi cells of FACET_CELL m, each a plane (the slope at its
## centre, tilted up to FACET_TILT of it, lifted up to FACET_STEP m), blended
## sharply (FACET_EDGE, 1/m^2) so a wall breaks into planes with notched
## edges; FACET_KEEP the share of the wall they take.
const FACET_CELL := 32.0
const FACET_TILT := 0.35
const FACET_STEP := 3.5
const FACET_EDGE := 0.010
const FACET_KEEP := 0.8
## Ledges: benches every BENCH m of height whose contours wander (BENCH_WARP
## of a step over BENCH_WANDER m), BENCH_FLAT of each step the bench, and
## only where a band noise (BENCH_BANDS m) allows.
const BENCH := 14.0
const BENCH_WARP := 1.4
const BENCH_WANDER := 70.0
const BENCH_FLAT := 0.42
const BENCH_BANDS := 220.0
## Gullies down the fall line, three sizes: (spacing m, depth m). Each is
## waves across the slope from a cell lattice of its spacing, every cell its
## own phase and spacing (GULLY_JITTER), so they fork and stop rather than
## run as stripes; GULLY_SHARP narrows the grooves between broad buttresses.
const GULLIES := [Vector2(36.0,10.0),Vector2(15.0,4.5),Vector2(6.0,1.0)]
const GULLY_JITTER := 0.45
const GULLY_SHARP := 1.7
const GULLY_SHADE := [1.0,0.75,0.4]
## The carve fades by the chunk's grid step (`detail`): a size under
## CARVE_FADE steps goes; at CARVE_DETAIL_OFF m steps there is no carve.
const CARVE_FADE := Vector2(3.0,5.0)
const CARVE_DETAIL_OFF := 16.0
## Rivers (rivers-handoff.md): one down each valley, along its line, not a
## drainage net. The water's full width (m) swings over RIVER_WIDE m; the
## banks stand RIVER_DROP m over it (wider rivers the deeper) and run
## RIVER_BANK m from the water's edge up to the floor; under the drawn
## water the bed dips RIVER_BED m more at the middle (the wheels' and the
## walker's ground; the ground shader draws the water flat). The river
## runs near one edge of the floor, at the foot of that side (RIVER_HUG of
## the floor's half-width off the valley's line; the side picked by a
## noise of RIVER_SIDE m, so it crosses the floor now and then) and
## meanders RIVER_SWAY of the half-width over RIVER_MEANDER m, leaving the
## floor's flat whole to land on. Its level follows the lowland under the
## valley (the continents, not the hills), RIVER_DROP under it and never
## under the sea, so it runs down to the coast and into the sea; where
## the hills dip under that level the valley's floor is filled up to it
## (the floor and its sides, as the valley's cut) and, by the river, a
## bank is raised (RIVER_RAMP m wide). --no-rivers the land as before,
## --river-width=X its width (1), --river-drop=X its banks' height (1).
const RIVER_WIDTH := Vector2(10.0,24.0)
const RIVER_WIDE := 820.0
## A closer swell and pinch of the width: its share (+-) and scale (m),
## then a closer one again (.y), so no stretch runs even.
const RIVER_PINCH := Vector2(0.34,0.16)
const RIVER_PINCH_SIZE := Vector2(150.0,48.0)
## Its line winds at closer scales than the floor's sway, so it never runs
## as one long even sweep: RIVER_WIND m each way over RIVER_WIND_SIZE m
## (x the bends, y the kinks on them), the wider rivers winding the wider
## (by RIVER_WIND_WIDE of the width's swing).
const RIVER_WIND := Vector2(30.0,7.0)
const RIVER_WIND_SIZE := Vector2(260.0,80.0)
const RIVER_WIND_WIDE := Vector2(0.6,1.3)
const RIVER_DROP := Vector2(2.0,3.0)
const RIVER_BANK := 8.0
## The banks' run swings along the river and differs side to side, from
## RIVER_BANK_SWING.x to .y times RIVER_BANK over RIVER_BANK_SIZE m: a short
## cut bank here, a long slope down to the water there.
const RIVER_BANK_SWING := Vector2(0.35,1.9)
const RIVER_BANK_SIZE := 90.0
const RIVER_BED := 0.6
const RIVER_HUG := 0.9
const RIVER_SIDE := 1900.0
const RIVER_MEANDER := 470.0
const RIVER_SWAY := 0.12
const RIVER_RAMP := 40.0
## How far either side of its line the river's sums are worked out (m, in
## the valley noise's units; more near a coast, for the plain); past it a
## mean stands in.
const RIVER_REACH := 80.0
## The most the land by the river is eased down to the banks (m over
## them: all of it to .x, none past .y); the river ends where it is more.
const RIVER_PLAIN := Vector2(26.0,40.0)
## The plain widens RIVER_PLAIN_SPREAD m for each m it cuts down.
const RIVER_PLAIN_SPREAD := 6.0
## The flow: its speed (m/s) from the level's fall along the valley
## (sqrt of rise over run times RIVER_FLOW.y, plus .x), stilled where the
## fall is under RIVER_STILL (a level stretch reads as a pool).
const RIVER_FLOW := Vector2(0.35,9.0)
const RIVER_STILL := 0.0012
## Grass, flowers and ruins keep this far outside a river's water (m): its
## sand and pebble bank (the ground shader's `river_bank`).
const RIVER_CLEAR := 5.0
## With rivers, the valleys cut in fully by this `inland` (0..1, the
## continents' rise off the coast; without rivers the cut scales by it).
const RIVER_INLAND := 0.3
## That full cut runs this share of the sides' width up them (0..1).
const RIVER_CUT_SIDE := 0.5
## A hollow under the floor is filled out to this far past it (m).
const RIVER_FILL_SIDE := 110.0
## The mouth (river-mouths-handoff.md): over the last RIVER_MOUTH_RISE m of
## its fall to the sea the river opens out to 1+RIVER_FLARE times its width
## (wider the nearer the sea, a funnel), its bed deepens by RIVER_MOUTH_DEEP
## m (so the sea fills the channel past the drawn water, troughs and all),
## its current slows as it widens, and its level eases into the sea's over
## RIVER_MOUTH_EASE m (it meets it flat, not on a slope). In its channel the
## sea's swell is stilled (`sea_calm`, the sea's depth map's green).
## --river-mouth=0 the mouths as before.
const RIVER_MOUTH_RISE := 5.0
const RIVER_FLARE := 1.4
const RIVER_MOUTH_DEEP := 3.6
const RIVER_MOUTH_EASE := 1.2
## The ground shader draws the water sinking under the sea's over the last
## RIVER_MOUTH_SINK m of its level (by its bed's depth at the sea), so it
## meets the sea with no step; `river_drawn` mirrors it for the flight.
const RIVER_MOUTH_SINK := 1.5
## A mouth's bed never lies deeper than this under the sea's level (m). Dug
## deeper (to RIVER_BED+RIVER_MOUTH_DEEP, 4.2 m), where the channel ran out
## onto a shallow bar or the coast's flats it left a closed pocket the sea
## filled, a dark blue hole among them. Held under the depth at which the
## river ends in the sea (2.5 m, `_river`'s `banked`), cut in full out to
## there, and its extra depth eased out with the river's strength where it
## runs out onto the flats, the bed only falls toward the sea; at 1.5 m the
## channel's water reads as the river's, not as a pool. Up the mouth, where
## the river's water stands over the sea, the channel keeps its depth.
## --river-floor=0 the dig as before.
const RIVER_MOUTH_FLOOR := 1.5

const SAND := Color(0.80,0.74,0.56)
const SEABED := Color(0.42,0.46,0.40)
const GRASS := Color(0.30,0.48,0.20)
const GRASS_DRY := Color(0.46,0.54,0.24)
const MEADOW := Color(0.52,0.64,0.28)
const ROCK := Color(0.47,0.44,0.40)
const SNOW_COLOUR := Color(0.93,0.94,0.97)

## The land recipe's numbers as a world profile's `land` table keys them
## (scripts/endless/world/world_profile.gd): these constants, wilderness's.
## LandField hands a profile's own to the field (and the native field's
## `configure`); keys left out are these.
static func recipe_defaults() -> Dictionary:
	return {
		"continent_scale":CONTINENT,
		"continent_swing":CONTINENT_SWING,
		"continent_lift":CONTINENT_LIFT,
		"lowland":LOWLAND,
		"hill_scale":HILLS,
		"hill_tall":HILL_TALL,
		"range_scale":RANGES,
		"range_width":RANGE_WIDTH,
		"range_mask_scale":RANGE_MASK,
		"range_band":RANGE_BAND,
		"warp_scale":WARP,
		"warp_move":WARP_MOVE,
		"ridge_scale":RIDGES,
		"peak_tall":PEAK_TALL,
		"peak_scale":PEAK_SCALE,
		"meadow_scale":MEADOWS,
		"meadow_band":MEADOW_BAND,
		"meadow_keep":MEADOW_KEEP,
		"meadow_above":MEADOW_ABOVE,
		"valley_scale":VALLEYS,
		"valley_warp_scale":VALLEY_WARP,
		"valley_warp_move":VALLEY_WARP_MOVE,
		"valley_swing":VALLEY_SWING,
		"valley_side":VALLEY_SIDE,
		"valley_keep":VALLEY_KEEP,
		"snow":SNOW,
		"ridge_crisp":RIDGE_CRISP,
		"notch":NOTCH,
		"notch_scale":NOTCH_SCALE,
		"notch_width":NOTCH_WIDTH,
		"terrace":TERRACE,
		"terrace_step":TERRACE_STEP,
		"terrace_flat":TERRACE_FLAT,
		"terrace_scale":TERRACE_SCALE,
		"terrace_band":TERRACE_BAND,
		"mesa":MESA,
		"mesa_tall":MESA_TALL,
		"mesa_scale":MESA_SCALE,
		"mesa_level":MESA_LEVEL,
		"mesa_edge":MESA_EDGE,
		"mesa_steps":MESA_STEPS,
		"mesa_gap":MESA_GAP,
		"mesa_keep":MESA_KEEP,
		"mesa_mask_scale":MESA_MASK,
		"mesa_band":MESA_BAND}

## --- The field --------------------------------------------------------------
## LandField is the public face: the same members and methods as ever, each
## handed to the field that does the work, the native one
## (native/terrain_kernels/land_field.h, ZenScapeLandField) when the library
## is built, else the GDScript one below (`GDField`), which is the reference
## the native one matches (docs/design/endless-flight/native-land-handoff.md).
## --land-native=0 (or --gdscript-kernels) runs the GDScript field;
## --land-libm the native one on the C library's exp/pow/sin/cos (as
## GDScript), to check the two match bit for bit on one machine.

## The native field's version this script calls (ZenScapeLandField `version`):
## 2 takes the world's land recipe in `configure`; 1 (a library not yet
## rebuilt) is still used for the stock recipe (`native_available`).
## 3 also takes the built land's forms (V3_KEYS); a version-2 library still
## grows a recipe that leaves them off. 7: the placed valleys' fins and relief.
## 8: fins with a waterfall, knolls in cells, scarps, the rim's relief.
## 9: blocks and scars (vale_blocks). 10: gorges (a vale row's wall over 1)
## and falls down a line (vale_falls).
const NATIVE_VERSION := 20
const V3_KEYS := ["ridge_crisp","notch","notch_scale","notch_width","terrace","terrace_step","terrace_flat","terrace_scale","terrace_band",
	"mesa","mesa_tall","mesa_scale","mesa_level","mesa_edge","mesa_steps","mesa_gap","mesa_keep","mesa_mask_scale","mesa_band"]
## The recipe's sharp forms (gable crests, notches, terraces, mesas): their
## walls stand near-vertical at any height, so blended in at a low weight they
## would make thin steps (a 22 m mesa wall at weight 0.1 is a 2 m sheer
## step). In the regions world a recipe with any of them on also grows a soft
## twin with them off, and its band eases the sharp forms in by a steeper
## weight than the rest (land_blend.gd `sharp_share`).
const SHARP_KEYS := ["ridge_crisp","notch","terrace","mesa"]
const NATIVE_CLASS := &"ZenScapeLandField"
static var _native_state := -1
static var _native_lock := Mutex.new()

var seed := 0
## The world profile whose `land` this field grows (world_profile.gd).
var world: RefCounted
## The field doing the work (ZenScapeLandField or GDField).
var _impl: Object
var _native := false
## Whether `_impl` is the regions world's blend (land_blend.gd).
var _blend := false
const Blend = preload("res://scripts/endless/land_blend.gd")

## The flags (see the top), read and set through to the field.
var mountains: float:
	get: return _impl.mountains
	set(v): _impl.mountains = v
var peaks: float:
	get: return _impl.peaks
	set(v): _impl.peaks = v
var valleys: float:
	get: return _impl.valleys
	set(v): _impl.valleys = v
var old_land: bool:
	get: return _impl.old_land
	set(v): _impl.old_land = v
var carve: float:
	get: return _impl.carve
	set(v): _impl.carve = v
var carve_blocks: float:
	get: return _impl.carve_blocks
	set(v): _impl.carve_blocks = v
var carve_ledges: float:
	get: return _impl.carve_ledges
	set(v): _impl.carve_ledges = v
var carve_gullies: float:
	get: return _impl.carve_gullies
	set(v): _impl.carve_gullies = v
## The grid step (m) the caller samples at (land_stream sets its chunk's; 0
## is full detail).
var detail: float:
	get: return _impl.detail
	set(v): _impl.detail = v
var rivers: float:
	get: return _impl.rivers
	set(v): _impl.rivers = v
var river_width: float:
	get: return _impl.river_width
	set(v): _impl.river_width = v
var river_drop: float:
	get: return _impl.river_drop
	set(v): _impl.river_drop = v
var river_cut: float:
	get: return _impl.river_cut
	set(v): _impl.river_cut = v
var river_fill: float:
	get: return _impl.river_fill
	set(v): _impl.river_fill = v
var river_mouth: float:
	get: return _impl.river_mouth
	set(v): _impl.river_mouth = v
var river_flare: float:
	get: return _impl.river_flare
	set(v): _impl.river_flare = v
## What the last `sample` found (see GDField's for each).
var last_mountain: float:
	get: return _impl.last_mountain
var last_inland: float:
	get: return _impl.last_inland
var last_valley: float:
	get: return _impl.last_valley
var last_half: float:
	get: return _impl.last_half
var last_side: float:
	get: return _impl.last_side
var last_across: Vector2:
	get: return _impl.last_across
var last_floor: float:
	get: return _impl.last_floor
var last_cavity: float:
	get: return _impl.last_cavity
var last_ridge: float:
	get: return _impl.last_ridge
## (By a pond, the pond's: it reads as a still river; land_ponds.gd.)
var last_river: float:
	get: return 1000.0 if _t_on or (_m_on and not _p_on) else (_p_out if _p_on else _impl.last_river)
var last_river_r: float:
	get: return 1000.0 if _t_on or (_m_on and not _p_on) else (_p_r if _p_on else _impl.last_river_r)
var last_river_w: float:
	get: return _p_w if _p_on else _impl.last_river_w
var last_river_y: float:
	get: return _p_y if _p_on else _impl.last_river_y
var last_river_flow: Vector2:
	get: return Vector2.ZERO if _p_on else _impl.last_river_flow

## Ponds (scripts/endless/land_ponds.gd): a layer over either field, cut
## in here after it. `ponds` their density (--ponds=X; 0 none).
const Ponds = preload("res://scripts/endless/land_ponds.gd")
var ponds := 1.0
var _pond_local := {}
## The square the last sample asked about, and its pond.
var _pond_cell := Vector2i(1 << 30,0)
var _pond_here := PackedFloat32Array()
## The last sample's pond, when it was within the pond's reach and nearer
## than any river: distance outside its edge, from its centre, its radius
## that way, its level.
var _p_on := false
var _p_out := INF
var _p_r := 0.0
var _p_w := 0.0
var _p_y := 0.0

## Slot halls (scripts/endless/hall_sites.gd): a cut through the ridges, a
## layer over either field as the ponds are, cut in after them. `halls`
## their density (the world's `halls` layer, --halls=X; 0 none).
const Sites = preload("res://scripts/endless/hall_sites.gd")
var halls := 0.0
var _hall_local := {}
var _hall_cell := Vector2i(1 << 30,0)
var _hall_here := PackedFloat32Array()

## Mountain tunnels (scripts/endless/tunnel_sites.gd): a massif raised over
## a winding bore and its mouths' trenches cut, a layer over either field
## after the ponds and before the slot halls' cut (a hall keeps out of a
## tunnel's box). `tunnels` their density (the world's `tunnels` layer,
## --tunnels=X; 0 none): at most one per Tunnels.CELL square, from the seed
## and the square alone, its box inside the square so a point asks only its
## own square. `--tunnel-test`: the one tunnel ahead of the start instead
## (`_tunnel_sites`, `_tunnel_test`). `_t_on`: the last sample's land was
## lifted (no river there).
const Tunnels = preload("res://scripts/endless/tunnel_sites.gd")
const ChunkNative = preload("res://scripts/endless/chunk_native.gd")
var tunnels := 0.0
var _tunnel_sites: Array = []
var _tunnel_test := false
var _tunnel_local := {}
var _tunnel_cell := Vector2i(1 << 30,0)
var _tunnel_here: Array = []
var _t_on := false

## Split mountains (scripts/endless/split_sites.gd): a slot canyon cut
## through a range, a layer over either field as the slot halls are, cut in
## last. `splits` their density (the world's `splits` layer, --splits=X; 0
## none). A split keeps out of the halls' and the tunnels' ground.
const Splits = preload("res://scripts/endless/split_sites.gd")
var splits := 0.0
## The mix of their kinds (the world's `split_kinds` layer; empty: the
## script's MIX).
var split_mix := {}
var _split_local := {}
var _split_key := Vector2i(1 << 30,0)
var _split_here := PackedFloat32Array()

## The Peak's massif (scripts/endless/peak_massif.gd): a stamp over either
## field, applied last; null when off (--peak=0, --old-land). The ponds,
## tunnels, halls and splits keep out of its bounding circle. `_m_on`: the
## last sample's land was lifted or cut by it (no river there).
const PeakMassif = preload("res://scripts/endless/peak_massif.gd")
var _massif: RefCounted = null
## The ice tunnel in the massif's shoulder (scripts/endless/peak_tunnel.gd;
## null with --ice-tunnel=0 or without a massif): the chunks' holes read it.
const PeakTunnel = preload("res://scripts/endless/peak_tunnel.gd")
var ice_tunnel: RefCounted = null
var _m_on := false
## The coast's islands (coast_isles.gd), or null: a stamp like the massif.
const CoastIsles = preload("res://scripts/endless/coast_isles.gd")
## The regions' placed sites' clear footprints (scripts/endless/
## placed_list.gd): no slot hall's cut, split mountain's slot or tunnel's
## box in one.
const PlacedList = preload("res://scripts/endless/placed_list.gd")
## The placed curtains' land (scripts/endless/kinds/curtain_land.gd): the
## alcove, lip, stream and pool cut under each, after the splits. Their
## shapes are kept per world and layout file (`_curtain_list`).
const Curtains = preload("res://scripts/endless/kinds/curtain_land.gd")
var _curtains: Array = []
var _curtains_of: Array = [null,null]
## Set by `surface` (main thread): the curtains' caves left out.
var _cave_off := false
var _isles: RefCounted = null
## The world profile's greybox pieces (land_pieces.gd), or null where it lists
## none: a stamp like the isles, over everything else.
const LandPieces = preload("res://scripts/endless/land_pieces.gd")
var _pieces: RefCounted = null
## The world's edge line (centre x, z, half side, corner radius), or half 0.
var _edge := Vector4.ZERO
## The region it rings, in a world of regions.
var _edge_region := 0

func _init(land_seed := 0, profile: RefCounted = null) -> void:
	seed = land_seed
	# The world's recipe and knobs first (the profile `--world=` names unless
	# one is given), then the flags over them.
	world = profile if profile != null else WorldProfile.current()
	var k := _knobs(world.land)
	var want_native := _want_native()
	ponds = 0.0 if k.get("old_land",false) else Ponds.wanted(float(k.get("ponds",1.0)))
	halls = 0.0 if k.get("old_land",false) else Sites.wanted(float(world.layer("halls",0.0)))
	if not world.uniform and world.get("regions") != null:
		_impl = _blend_of(land_seed,want_native)
		_blend = true
	elif want_native and native_available(_need(k)):
		_impl = ClassDB.instantiate(NATIVE_CLASS)
		_impl.configure(land_seed,float(k.floor_half),k)
		_native = true
	else:
		_impl = GDField.new(land_seed,k)
	if ponds > 0.0 and world.id == "nahanni" and "--side-meadow" in preload("res://scripts/launch_args.gd").user_args():
		Ponds.side_meadow(_impl,_pond_local)
	tunnels = 0.0 if k.get("old_land",false) else Tunnels.wanted(float(world.layer("tunnels",0.0)))
	if tunnels > 0.0 and Tunnels.test_wanted():
		_tunnel_sites = [Tunnels.test_site(_impl,land_seed,world)]
		_tunnel_test = true
	splits = 0.0 if k.get("old_land",false) else Splits.wanted(float(world.layer("splits",0.0)))
	split_mix = world.layer("split_kinds",{})
	_massif = null if k.get("old_land",false) or not bool(world.layer("peak",true)) else PeakMassif.make(land_seed,Callable(_impl,"height"))
	ice_tunnel = PeakTunnel.make(_massif)
	_isles = null if k.get("old_land",false) else CoastIsles.make(land_seed,String(world.id))
	_pieces = null if k.get("old_land",false) else LandPieces.make(world)
	_set_edge(k)
	# The mainland can end inside the playable archipelago.
	if world.land.has("outer_edge") and _edge.z > 0.0:
		_edge = world.land.outer_edge
	if _blend:
		for r: int in world.regions.size():
			if _edge.z > 0.0: break
			_edge_region = r
			_set_edge(_knobs(world.regions[r].land))

## A land recipe with the field's floor and the flags over it.
static func _knobs(land: Dictionary) -> Dictionary:
	var k: Dictionary = land.duplicate()
	k.floor_half = WorldScale.opening(TOY_VALLEY)*0.5
	for arg: String in preload("res://scripts/launch_args.gd").user_args():
		if arg.begins_with("--mountains="): k.mountains = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--peaks="): k.peaks = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--valleys="): k.valleys = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg == "--no-valleys": k.valleys = 0.0
		elif arg == "--old-land": k.old_land = true
		elif arg == "--no-carve": k.carve = 0.0
		elif arg.begins_with("--carve="): k.carve = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--carve-blocks="): k.carve_blocks = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--carve-ledges="): k.carve_ledges = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--carve-gullies="): k.carve_gullies = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg == "--no-rivers": k.rivers = 0.0
		elif arg.begins_with("--river-width="): k.river_width = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--river-drop="): k.river_drop = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--river-cut="): k.river_cut = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--river-fill="): k.river_fill = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--river-mouth="): k.river_mouth = clampf(float(arg.get_slice("=",1)),0.0,1.0)
		elif arg.begins_with("--river-flare="): k.river_flare = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--river-floor="): k.river_floor = clampf(float(arg.get_slice("=",1)),0.0,1.0)
		elif arg == "--land-libm": k.libm = true
		elif arg == "--no-coast": k.coast_half = 0.0
		elif arg.begins_with("--coast-half="): k.coast_half = maxf(0.0,float(arg.get_slice("=",1)))
		elif arg.begins_with("--rim-relief="): k.rim_relief = maxf(0.0,float(arg.get_slice("=",1)))
	return k

## Whether the flags allow the native field (--land-native=0 or
## --gdscript-kernels: the GDScript one).
static func _want_native() -> bool:
	for arg: String in preload("res://scripts/launch_args.gd").user_args():
		if arg == "--land-native=0" or arg == "--gdscript-kernels": return false
	return true

## The regions world's land (land_blend.gd): one field per region's recipe
## (native where built), blended by the region map's weights; a recipe with
## sharp forms (SHARP_KEYS) also grows its soft twin for the band.
func _blend_of(land_seed: int, want_native: bool) -> Object:
	var fields: Array = []
	var natives: Array = []
	var softs: Array = []
	var soft_natives: Array = []
	for p: RefCounted in world.regions:
		var k := _knobs(p.land)
		if not world.is_doors(): k.erase("coast_half")
		var f := _field_of(land_seed,k,want_native)
		fields.append(f[0])
		natives.append(f[1])
		var sk := soft_knobs(k)
		if sk.is_empty():
			softs.append(null)
			soft_natives.append(false)
		else:
			f = _field_of(land_seed,sk,want_native)
			softs.append(f[0])
			soft_natives.append(f[1])
	var b: Object = Blend.new(fields,natives,world.map,int(world.start_region),softs,soft_natives)
	# The regions' own layers: a hall or tunnel stands only wholly inside a
	# region whose profile grows it (LandBlend `site_ok`); `--halls=X` /
	# `--tunnels=X` (X > 0) grow them in every region.
	var flagged := {&"halls":Sites.wanted(-1.0) > 0.0,&"tunnels":Tunnels.wanted(-1.0) > 0.0,&"splits":Splits.wanted(-1.0) > 0.0}
	for layer: StringName in flagged:
		var on := PackedByteArray()
		for p: RefCounted in world.regions:
			on.append(1 if bool(flagged[layer]) or float(p.layers.get(String(layer),0.0)) > 0.0 else 0)
		b.layer_on[layer] = on
	return b

## [field, native] for the knobs `k`: the native field where built, else GDField.
static func _field_of(land_seed: int, k: Dictionary, want_native: bool) -> Array:
	if want_native and native_available(_need(k)):
		var f: Object = ClassDB.instantiate(NATIVE_CLASS)
		f.configure(land_seed,float(k.floor_half),k)
		return [f,true]
	return [GDField.new(land_seed,k),false]

## The knobs `k` with the sharp forms (SHARP_KEYS) off, or {} when none is on.
static func soft_knobs(k: Dictionary) -> Dictionary:
	var on := false
	for key: String in SHARP_KEYS:
		if float(k.get(key,0.0)) > 0.0: on = true
	if not on: return {}
	var soft := k.duplicate()
	for key: String in SHARP_KEYS: soft[key] = 0.0
	return soft

## Whether the knobs `k` grow the stock recipe (every recipe key at its
## constant), which a version-1 native library still grows right.
static func _stock(k: Dictionary) -> bool:
	var d := recipe_defaults()
	for key: String in d:
		if k.has(key) and k[key] != d[key]: return false
	return true

## The native library version the knobs `k` need: 1 the stock recipe, 2 a
## recipe of its own, 3 one with the built land's forms (V3_KEYS), 4 one with
## a sea round it (coast_ keys), 5 a rim, 6 placed valleys, 7 their fins and
## relief (vale_fins, vale_relief, vale_foot, vale_talus, vale_hummock), 8
## fins of 16 (a waterfall's bite and pool), knolls in cells, scarps
## (vale_scarps) and the rim's relief (rim_relief), 9 blocks and scars
## (vale_blocks), 10 gorges (a vale row's wall over 1) and falls (vale_falls).
static func _need(k: Dictionary) -> int:
	if float(k.get("far_side",0.0)) > 0.0: return 20
	if float(k.get("vale_shore",0.0)) > 0.0: return 17
	if float(k.get("hidden_lake",0.0)) > 0.0: return 16
	if float(k.get("long_narrows",0.0)) > 0.0: return 15
	if float(k.get("hanging_garden",0.0)) > 0.0: return 14
	# The shore mask protects islands from the off-valley uplift. A kernel
	# without this support would fill in the sound.
	if float(k.get("vale_shore",0.0)) != 0.0 or k.has("vale_widths"): return 13
	# Hill country (version 12).
	if float(k.get("vale_hills",0.0)) > 0.0: return 12
	# A fin's notch made ground (version 11).
	var fins: PackedFloat32Array = k.get("vale_fins",PackedFloat32Array())
	for i in fins.size()/GDField.VALE_FIN_ROW:
		if fins[i*GDField.VALE_FIN_ROW+9] < 1.5: return 11
	if not (k.get("vale_falls",PackedFloat32Array()) as PackedFloat32Array).is_empty(): return 10
	var vale: PackedFloat32Array = k.get("vale",PackedFloat32Array())
	for i in vale.size()/9:
		if vale[i*9+5] > 1.0 or vale[i*9+6] > 1.0: return 10
	if not (k.get("vale_blocks",PackedFloat32Array()) as PackedFloat32Array).is_empty(): return 9
	if not (k.get("vale_scarps",PackedFloat32Array()) as PackedFloat32Array).is_empty(): return 8
	if float(k.get("rim_relief",0.0)) > 0.0 or float(k.get("vale_knoll",0.0)) > 0.0: return 8
	if not (k.get("vale_fins",PackedFloat32Array()) as PackedFloat32Array).is_empty(): return 8
	for key: String in ["vale_relief","vale_foot","vale_talus","vale_hummock"]:
		if float(k.get(key,0.0)) > 0.0: return 7
	if not (k.get("vale",PackedFloat32Array()) as PackedFloat32Array).is_empty(): return 6
	if float(k.get("rim_tall",0.0)) > 0.0: return 5
	if float(k.get("coast_half",0.0)) > 0.0: return 4
	if _stock(k): return 1
	var d := recipe_defaults()
	for key: String in V3_KEYS:
		if k.has(key) and k[key] != d[key]: return 3
	return 2

## Whether the native field is built and at least version `need` (checked
## once): version 2 takes the world's recipe in `configure`; a version-1
## library (a dylib not yet rebuilt) still grows the stock recipe.
static func native_available(need := 1) -> bool:
	if _native_state >= 0: return _native_state >= need
	_native_lock.lock()
	if _native_state < 0:
		var path := "res://native/terrain_kernels/zenscape_kernels.gdextension"
		if not ClassDB.class_exists(NATIVE_CLASS) and FileAccess.file_exists(path):
			GDExtensionManager.load_extension(path)
		var ok := false
		if ClassDB.class_exists(NATIVE_CLASS):
			var probe: Object = ClassDB.instantiate(NATIVE_CLASS)
			var v := int(probe.version()) if probe.has_method("version") else 0
			ok = v >= 1 and v <= NATIVE_VERSION
			if v < NATIVE_VERSION: push_warning("ZenScapeLandField is version %d, not %d: rebuild it (tools/build_native_kernels.py); %s" % [v,NATIVE_VERSION,"a world with its own land recipe is grown in GDScript" if ok else "the land is grown in GDScript"])
			if ok: _native_state = v
		if _native_state < 0: _native_state = 0
	_native_lock.unlock()
	return _native_state >= need

## Whether this field is the native one.
func native_on() -> bool:
	return _native

## The native field doing the work (ZenScapeLandField), or null: for other
## native kernels that read it directly (ZenScapeTrees, land_trees.gd).
func native_impl() -> Object:
	return _impl if _native else null

## The native field that grows the box (x0, z0)..(x1, z1), or null: in the
## regions world, the region's own where the box lies wholly in one.
func native_impl_in(x0: float, z0: float, x1: float, z1: float) -> Object:
	# The native kernels read the field without the Peak's massif.
	if _massif != null and _massif.meets(x0,z0,x1,z1): return null
	if _isles != null and _isles.meets(x0,z0,x1,z1): return null
	if _pieces != null and _pieces.meets(x0,z0,x1,z1): return null
	if not _blend: return native_impl()
	var one: int = _impl.one_in(x0,z0,x1,z1)
	return _impl.kids[one] if one >= 0 and _impl.kid_native[one] else null

## The regions' weights at (x, z) as the land blends them (by region index),
## or empty in a one-region world.
func region_weights(x: float, z: float) -> PackedFloat32Array:
	return _impl.weights(x,z) if _blend else PackedFloat32Array()

## The one region the box (x0, z0)..(x1, z1) lies wholly in (by index), or
## -1 where it reaches the band; 0 in a one-region world.
func region_in(x0: float, z0: float, x1: float, z1: float) -> int:
	return _impl.one_in(x0,z0,x1,z1) if _blend else 0

## The native band over the box (x0, z0)..(x1, z1) (ZenScapeLandBand, which
## ZenScapeTrees reads as it would a field), or null: a one-region world, or
## the band blended in GDScript.
func native_band_in(x0: float, z0: float, x1: float, z1: float) -> Object:
	if _massif != null and _massif.meets(x0,z0,x1,z1): return null
	if _isles != null and _isles.meets(x0,z0,x1,z1): return null
	if _pieces != null and _pieces.meets(x0,z0,x1,z1): return null
	return _impl.band_in(x0,z0,x1,z1) if _blend else null

## Region `r`'s own native field (ZenScapeLandField), or null (GDScript).
func region_impl(r: int) -> Object:
	if not _blend: return native_impl()
	return _impl.kids[r] if _impl.kid_native[r] else null

## The region a dither `u` (0..1) picks at (x, z): the region whose share of
## the land's weights there holds u (so over the band each region's share of
## the picks is its weight); 0 in a one-region world.
func region_pick(x: float, z: float, u: float) -> int:
	if not _blend: return 0
	var w: PackedFloat32Array = _impl.weights(x,z)
	var acc := 0.0
	var last := 0
	for r in w.size():
		if w[r] <= 0.0: continue
		last = r
		acc += w[r]
		if u < acc: return r
	return last

## Vector2(world height, meadow 0..1) at a world XZ point.
func sample(x: float, z: float) -> Vector2:
	if GroundTally.on: GroundTally.tick(&"field.sample")
	_p_on = false
	_t_on = false
	_m_on = false
	if ponds <= 0.0 and halls <= 0.0 and tunnels <= 0.0 and splits <= 0.0 and not _curtain_near(x,z):
		return _piece(_isle(_impl.sample(x,z) if _massif == null else _peak(_impl.sample(x,z),x,z),x,z),x,z)
	# (The square's pond, tunnel, hall and split first: finding them samples
	# the field.)
	var p := _pond_for(x,z) if ponds > 0.0 else PackedFloat32Array()
	var ts := _tunnels_for(x,z) if tunnels > 0.0 else _NONE
	var s := _hall_for(x,z) if halls > 0.0 else PackedFloat32Array()
	var sp := _split_for(x,z) if splits > 0.0 else PackedFloat32Array()
	var got: Vector2 = _impl.sample(x,z)
	if not p.is_empty(): got.x = _pond(p,x,z,got.x,float(_impl.last_river))
	if not ts.is_empty(): got = _tunnel(ts,got,x,z)
	if not s.is_empty(): got.x = Sites.carve(s,got.x,x,z)
	if not sp.is_empty(): got.x = Splits.carve(sp,got.x,x,z)
	got.x = _curtain(x,z,got.x)
	if _massif != null: got = _peak(got,x,z)
	return _piece(_isle(got,x,z),x,z)

## Vector2(height, meadow) `got` with the world's pieces on it at (x, z); where
## they lift it they count as the massif's land for the rivers (`_m_on`).
func _piece(got: Vector2, x: float, z: float) -> Vector2:
	if _pieces == null or not _pieces.reaches(x,z): return got
	got = _pieces.apply(got,x,z)
	if absf(float(_pieces.last_lift)) > LandPieces.LIFTED:
		_m_on = true
		_p_on = false
	for p: PackedFloat32Array in _pieces.ponds:
		got.x = _pond(p,x,z,got.x,INF)
	return got

## The world's pieces (land_pieces.gd), or null.
func pieces() -> RefCounted:
	return _pieces

## Vector2(height, meadow) `got` with the islands on it at (x, z); they count
## as the massif's land for the rivers (`_m_on`).
func _isle(got: Vector2, x: float, z: float) -> Vector2:
	if _isles == null or not _isles.reaches(x,z): return got
	got = _isles.apply(got,x,z)
	if float(_isles.last_lift) > 0.0:
		_m_on = true
		_p_on = false
	return got

## The world's edge line from the knobs `k`, where they have one.
func _set_edge(k: Dictionary) -> void:
	if float(k.get("coast_half",0.0)) > 0.0: _edge = Vector4(float(k.coast_x),float(k.coast_z),float(k.coast_half),float(k.coast_corner))

## Vector2(turn 0..1, heading home) for a plane at `p` heading `heading`, past
## the world's edge and flying out; ZERO in a world with no edge, and inside.
func fence(p: Vector3, heading: float) -> Vector2:
	if _edge.z <= 0.0: return Vector2.ZERO
	if _blend and int(world.map.dominant(p.x,p.z)) != _edge_region: return Vector2.ZERO
	var off := GDField.edge_off(_edge,p.x,p.z)
	if off <= FENCE_FROM: return Vector2.ZERO
	var home := atan2(p.x-_edge.x,p.z-_edge.y)
	if absf(angle_difference(heading,home)) < PI*0.5: return Vector2.ZERO
	return Vector2(smoothstep(FENCE_FROM,FENCE_FULL,off),home)

## How far (m) (x, z) lies past the world's edge line, negative inside; INF in
## a world with no edge.
func edge_off(x: float, z: float) -> float:
	return GDField.edge_off(_edge,x,z) if _edge.z > 0.0 else INF

## The world's edge line (centre x, z, half side, corner radius; half 0: none).
func edge() -> Vector4:
	return _edge

## The coast's islands (coast_isles.gd), or null.
func isles() -> RefCounted:
	return _isles

## Vector2(height, meadow) `got` with the Peak's massif on it at (x, z);
## `_m_on` where it moved the land.
func _peak(got: Vector2, x: float, z: float) -> Vector2:
	if not _massif.reaches(x,z): return got
	got = _massif.apply(got,x,z)
	if absf(float(_massif.last_lift)) > 1.0:
		_m_on = true
		_p_on = false
	# The tarn: a pond over the massif (its reads, its lip).
	var tp: PackedFloat32Array = _massif.pond
	var e := Ponds.at(tp,x,z)
	if e.x < Ponds.REACH:
		_p_on = true
		_p_out = e.x
		_p_r = e.y
		_p_w = e.z
		_p_y = tp[3]
		if e.x < Ponds.LIP.y: got.x = Ponds.carve(tp,got.x,e)
	return got

## The Peak's massif (peak_massif.gd: its tarn, couloir, tower bases,
## stretches), or null.
func peak() -> RefCounted:
	return _massif

## Whether a site of reach `r` at (x, z) keeps clear of the Peak's massif.
func _peak_clear(x: float, z: float, r: float) -> bool:
	return (_massif == null or _massif.clear(x,z,r)) and (_isles == null or _isles.clear(x,z,r))

## The same for placers outside the field (PeakMassif `off`), and off the
## world's pieces.
func off_peak(x: float, z: float, r := 0.0) -> bool:
	return (_massif == null or _massif.clear(x,z,r)) and (_isles == null or _isles.clear(x,z,r)) and (_pieces == null or _pieces.clear(x,z,r))

## Whether a site of reach `r` at (x, z) keeps out of every placed site's
## clear footprint (placed_list.gd; the arches, the rocks and the trees ask
## too).
func off_placed(x: float, z: float, r := 0.0) -> bool:
	return PlacedList.clear_of(world,x,z,r)

## Whether slot hall `s` keeps its cut and rims (hall_sites.gd `on_cut`) out
## of every placed site's clear.
func _hall_off_placed(s: PackedFloat32Array) -> bool:
	for c: Vector3 in PlacedList.clears(world):
		if Sites.on_cut(s,c.x,c.y,c.z): return false
	return true

## Whether split mountain `s` keeps its slot (split_sites.gd `on_cut`) out of
## every placed site's clear.
func _split_off_placed(s: PackedFloat32Array) -> bool:
	for c: Vector3 in PlacedList.clears(world):
		if Splits.on_cut(s,c.x,c.y,c.z): return false
	return true

## Whether tunnel `t` keeps its box (all its massif and trenches touch) out of
## every placed site's clear.
func _tunnel_off_placed(t: RefCounted) -> bool:
	var b: Rect2 = t.box
	for c: Vector3 in PlacedList.clears(world):
		var q := Vector2(clampf(c.x,b.position.x,b.end.x),clampf(c.y,b.position.y,b.end.y))
		if q.distance_squared_to(Vector2(c.x,c.y)) < c.z*c.z: return false
	return true

## Vector2(height, meadow) `got` with the tunnels' massifs and trenches at
## (x, z): the meadow fades with the lift; `_t_on` where it was lifted.
func _tunnel(ts: Array, got: Vector2, x: float, z: float) -> Vector2:
	for t: RefCounted in ts:
		var ym: Vector2 = Tunnels.carve_m(t,got.x,x,z)
		var y := ym.x
		var d := y-got.x
		if d == 0.0: continue
		got.y = maxf(got.y*Tunnels._meadow_keep(d),Tunnels.SHELF_MEADOW*ym.y)
		if d > 1.0: _t_on = true
		got.x = y
	return got

## The tunnels whose massif or trenches meet the box (x0, z0)..(x1, z1)
## (tunnel_sites.gd's Site).
func tunnels_in(x0: float, z0: float, x1: float, z1: float) -> Array:
	if tunnels <= 0.0: return []
	if _tunnel_test: return Tunnels.sites_in(_tunnel_sites+_placed_tunnels(),x0,z0,x1,z1)
	var all: Array = _placed_tunnels().duplicate()
	for cj in range(floori(z0/Tunnels.CELL),floori(z1/Tunnels.CELL)+1):
		for ci in range(floori(x0/Tunnels.CELL),floori(x1/Tunnels.CELL)+1):
			all.append_array(_peak_tunnels(Tunnels.cell_sites(_impl,seed,tunnels,Vector2i(ci,cj),_tunnel_local)))
	return Tunnels.sites_in(all,x0,z0,x1,z1)

## Tunnel sites `ts` without those whose box meets the Peak's massif or a
## placed site's clear.
func _peak_tunnels(ts: Array) -> Array:
	if ts.is_empty() or (_massif == null and PlacedList.clears(world).is_empty()): return ts
	return ts.filter(func(t: RefCounted) -> bool:
		var b: Rect2 = t.box
		return _peak_clear(b.get_center().x,b.get_center().y,b.size.length()*0.5) and _tunnel_off_placed(t))

## The tunnels that may touch (x, z): its square's (the last square's
## kept), or the test tunnel.
func _tunnels_for(x: float, z: float) -> Array:
	var key := Tunnels.cell_of(x,z)
	var placed := _placed_tunnels()
	if not is_same(placed,_tunnel_placed_was):
		_tunnel_placed_was = placed
		_tunnel_cell = Vector2i(1 << 30,0)
	if key != _tunnel_cell:
		_tunnel_here = _tunnel_sites if _tunnel_test else _peak_tunnels(Tunnels.cell_sites(_impl,seed,tunnels,key,_tunnel_local))
		# The placed sites' own tunnels whose box meets the square.
		if not placed.is_empty():
			var sq := Rect2(key.x*Tunnels.CELL,key.y*Tunnels.CELL,Tunnels.CELL,Tunnels.CELL)
			var here := _tunnel_here.duplicate()
			for t: RefCounted in placed:
				if (t.box as Rect2).intersects(sq): here.append(t)
			_tunnel_here = here
		_tunnel_cell = key
	return _tunnel_here

## The tunnels the placed sites ask for (a placed curtain's `tunnel`:
## curtain_land.gd `tunnels`, tunnel_sites.gd `placed_site`), every field
## sharing one Site each; kept per world and layout file, as `_curtain_list`.
func _placed_tunnels() -> Array:
	if tunnels <= 0.0: return _NONE
	if not is_same(_placed_tunnels_of[0],world) or not is_same(_placed_tunnels_of[1],Curtains.LayoutOverrides.data):
		_placed_tunnel_list = Tunnels.placed_sites(_impl,Curtains.tunnels(world))
		_placed_tunnels_of = [world,Curtains.LayoutOverrides.data]
	return _placed_tunnel_list

var _placed_tunnel_list: Array = []
var _placed_tunnels_of: Array = [null,null]
var _tunnel_placed_was: Array = []

const _NONE: Array = []

## The fixed tunnels this field knows: the --tunnel-test one (streamed ones
## come from `tunnels_in`).
func tunnel_sites() -> Array:
	return _tunnel_sites+_placed_tunnels() if _tunnel_test else _tunnel_sites

## Whether the tunnels are the --tunnel-test one alone.
func tunnel_test() -> bool:
	return _tunnel_test

## The hall site of the square holding (x, z) (the last square's kept).
func _hall_for(x: float, z: float) -> PackedFloat32Array:
	var cx := floori(x/Sites.CELL)
	var cz := floori(z/Sites.CELL)
	if cx != _hall_cell.x or cz != _hall_cell.y:
		_hall_here = Sites.cell_site(_impl,seed,halls,ponds,x,z,_hall_local)
		if tunnels > 0.0 and Tunnels.blocks_hall(_tunnels_for(x,z),_hall_here): _hall_here = PackedFloat32Array()
		if not _hall_here.is_empty() and not (_peak_clear(_hall_here[0],_hall_here[1],_hall_here[7]+_hall_here[8]) and _hall_off_placed(_hall_here)): _hall_here = PackedFloat32Array()
		_hall_cell = Vector2i(cx,cz)
	return _hall_here

## The hall sites whose cut meets the box (x0, z0)..(x1, z1) (hall_sites.gd's
## arrays).
func halls_in(x0: float, z0: float, x1: float, z1: float) -> Array:
	if halls <= 0.0: return []
	var got := Sites.sites_in(_impl,seed,halls,ponds,x0,z0,x1,z1,_hall_local)
	if _massif != null: got = got.filter(func(s: PackedFloat32Array) -> bool: return _peak_clear(s[0],s[1],s[7]+s[8]))
	if not PlacedList.clears(world).is_empty(): got = got.filter(_hall_off_placed)
	if tunnels <= 0.0: return got
	return got.filter(func(s: PackedFloat32Array) -> bool: return not Tunnels.blocks_hall(_tunnels_for(s[0],s[1]),s))

## A square's hall for the builder (hall_sites.gd `site_info`), or empty.
func hall_info(key: Vector2i) -> Dictionary:
	if halls <= 0.0: return {}
	var got := Sites.site_info(_impl,seed,halls,ponds,key)
	if not got.is_empty() and not (_peak_clear(got.site[0],got.site[1],got.site[7]+got.site[8]) and _hall_off_placed(got.site)): return {}
	if not got.is_empty() and tunnels > 0.0 and Tunnels.blocks_hall(_tunnels_for(got.site[0],got.site[1]),got.site): return {}
	return got

## The hall site whose cut holds (x, z) (or comes within `margin` m), or
## an empty array.
func hall_at(x: float, z: float, margin := 0.0) -> PackedFloat32Array:
	if halls <= 0.0: return PackedFloat32Array()
	var s := _hall_for(x,z)
	if s.is_empty() or not Sites.on_cut(s,x,z,margin): return PackedFloat32Array()
	return s

## The split of the square `key` (split_sites.gd), or an empty array: none
## where a slot hall's cut or a tunnel's box meets its cut.
func _split_cell(key: Vector2i) -> PackedFloat32Array:
	var s := Splits.cell_site(_impl,seed,splits,ponds,key,_split_local,split_mix)
	if s.is_empty(): return s
	var r := s[7]+s[8]
	if not _peak_clear(s[0],s[1],r) or not _split_off_placed(s): return PackedFloat32Array()
	if tunnels > 0.0 and Tunnels.blocks_hall(tunnels_in(s[0]-r,s[1]-r,s[0]+r,s[1]+r),s): return PackedFloat32Array()
	if halls > 0.0:
		for h: PackedFloat32Array in Sites.sites_in(_impl,seed,halls,ponds,s[0]-r,s[1]-r,s[0]+r,s[1]+r,_hall_local):
			if Vector2(h[0],h[1]).distance_to(Vector2(s[0],s[1])) < r+h[7]+h[8]: return PackedFloat32Array()
	return s

## The split of the square holding (x, z) (the last square's kept).
func _split_for(x: float, z: float) -> PackedFloat32Array:
	var key := Splits.cell_of(x,z)
	if key != _split_key:
		_split_here = _split_cell(key)
		_split_key = key
	return _split_here

## The split mountains whose cut meets the box (x0, z0)..(x1, z1)
## (split_sites.gd's arrays).
func splits_in(x0: float, z0: float, x1: float, z1: float) -> Array:
	if splits <= 0.0: return []
	var out: Array = []
	for cj in range(floori(z0/Splits.CELL),floori(z1/Splits.CELL)+1):
		for ci in range(floori(x0/Splits.CELL),floori(x1/Splits.CELL)+1):
			var s := _split_cell(Vector2i(ci,cj))
			if s.is_empty(): continue
			var r := s[7]+s[8]
			if s[0]+r < x0 or s[0]-r > x1 or s[1]+r < z0 or s[1]-r > z1: continue
			out.append(s)
	return out

## The split whose cut holds (x, z) (or comes within `margin` m, and
## `along` m more past its ends), or an empty array.
func split_at(x: float, z: float, margin := 0.0, along := 0.0) -> PackedFloat32Array:
	if splits <= 0.0: return PackedFloat32Array()
	var r := margin+along
	for s: PackedFloat32Array in splits_in(x-r,z-r,x+r,z+r):
		if Splits.on_cut(s,x,z,margin,along): return s
	return PackedFloat32Array()

## The split nearest `at` (by its middle) within `rings` squares round it,
## or an empty array (--split-near-start).
func split_near(at: Vector2, rings := Splits.START_RINGS) -> PackedFloat32Array:
	if splits <= 0.0: return PackedFloat32Array()
	var home := Splits.cell_of(at.x,at.y)
	var best := PackedFloat32Array()
	var best_d := INF
	for ring in rings+1:
		for cj in range(home.y-ring,home.y+ring+1):
			for ci in range(home.x-ring,home.x+ring+1):
				if maxi(absi(ci-home.x),absi(cj-home.y)) != ring: continue
				var s := _split_cell(Vector2i(ci,cj))
				if s.is_empty(): continue
				var d := Vector2(s[0],s[1]).distance_to(at)
				if d < best_d:
					best_d = d
					best = s
		# A nearer one can lie only a ring further out.
		if not best.is_empty() and best_d < ring*Splits.CELL: break
	return best

## The pond of the square holding (x, z) (the last square's kept).
func _pond_for(x: float, z: float) -> PackedFloat32Array:
	var cx := floori(x/Ponds.CELL)
	var cz := floori(z/Ponds.CELL)
	if cx != _pond_cell.x or cz != _pond_cell.y:
		_pond_here = Ponds.cell_pond(_impl,seed,ponds,x,z,_pond_local)
		if not _pond_here.is_empty() and not _peak_clear(_pond_here[0],_pond_here[1],_pond_here[11]+Ponds.REACH): _pond_here = PackedFloat32Array()
		_pond_cell = Vector2i(cx,cz)
	return _pond_here

## Pond `p` cut into `base` at (x, z); its reads set (`_p_*`) where it is
## nearer than the river (`river`, the field's `last_river`).
func _pond(p: PackedFloat32Array, x: float, z: float, base: float, river: float) -> float:
	var e := Ponds.at(p,x,z)
	if e.x >= Ponds.REACH: return base
	if e.x < river:
		_p_on = true
		_p_out = e.x
		_p_r = e.y
		_p_w = e.z
		_p_y = p[3]
	return Ponds.carve(p,base,e) if e.x < Ponds.bank_width(p) else base

## The placed curtains' shapes in this world (curtain_land.gd `shapes`), kept
## until the world or the layout file changes.
func _curtain_list() -> Array:
	if not is_same(_curtains_of[0],world) or not is_same(_curtains_of[1],Curtains.LayoutOverrides.data):
		_curtains = Curtains.shapes(world)
		_curtains_of = [world,Curtains.LayoutOverrides.data]
	return _curtains

## Whether a placed curtain's land reaches (x, z).
func _curtain_near(x: float, z: float) -> bool:
	for c: PackedFloat32Array in _curtain_list():
		if Curtains.reaches(c,x,z): return true
	return false

## The placed curtains whose land meets the box (x0, z0)..(x1, z1).
func _curtains_in(x0: float, z0: float, x1: float, z1: float) -> Array:
	return _curtain_list().filter(func(c: PackedFloat32Array) -> bool: return Curtains.meets(c,x0,z0,x1,z1))

## Height `h` at (x, z) with the placed curtains' land cut in; their water's
## reads set (`_p_*`) where it is nearer than the river.
func _curtain(x: float, z: float, h: float) -> float:
	for c: PackedFloat32Array in _curtain_list():
		if not Curtains.reaches(c,x,z): continue
		var e := Curtains.at(c,h,x,z,not _cave_off)
		h = e[0]
		if e[1] < Curtains.REACH and e[1] < last_river:
			_p_on = true
			_p_out = e[1]
			_p_r = e[2]
			_p_w = e[3]
			_p_y = e[4]
	return h

## The land's height as its chunks draw it: `height`, but whole over a
## placed curtain's cave (curtain_land.gd), which the flight's `height` has
## as a trench. Main thread (the field's own state).
func surface(x: float, z: float) -> float:
	_cave_off = true
	var h := height(x,z)
	_cave_off = false
	return h

## A chunk's triangles on a placed curtain's cave faces dropped
## (curtain_land.gd `cut_faces`), for land_stream.gd after the tunnels'
## holes: `idx` its triangles now.
func curtain_cut(made: Dictionary, x0: float, z0: float, step: float, cells: int, idx: PackedInt32Array, level0: bool) -> void:
	var cs := _curtains_in(x0,z0,x0+cells*step,z0+cells*step)
	if not cs.is_empty(): Curtains.cut_faces(cs,made,x0,z0,cells,idx,level0)

## The ponds whose reach meets the box (x0, z0)..(x1, z1) (land_ponds.gd's
## arrays), for the fish (EndlessFish).
func ponds_in(x0: float, z0: float, x1: float, z1: float) -> Array:
	if ponds <= 0.0: return []
	var got: Array = Ponds.ponds_in(_impl,seed,ponds,x0,z0,x1,z1,_pond_local)
	if _massif == null: return got
	return got.filter(func(p: PackedFloat32Array) -> bool: return _peak_clear(p[0],p[1],p[11]+Ponds.REACH))

## The land's shape at a world XZ point: {height, meadow, mountain, inland,
## valley, half, side, across, river, river_r, river_w, river_y}.
func shape(x: float, z: float) -> Dictionary:
	_p_on = false
	_t_on = false
	_m_on = false
	if ponds <= 0.0 and halls <= 0.0 and tunnels <= 0.0 and splits <= 0.0 and not _curtain_near(x,z):
		return _piece_shape(_isle_shape(_impl.shape(x,z) if _massif == null else _peak_shape(_impl.shape(x,z),x,z),x,z),x,z)
	var p := _pond_for(x,z) if ponds > 0.0 else PackedFloat32Array()
	var ts := _tunnels_for(x,z) if tunnels > 0.0 else _NONE
	var h := _hall_for(x,z) if halls > 0.0 else PackedFloat32Array()
	var sp := _split_for(x,z) if splits > 0.0 else PackedFloat32Array()
	var s: Dictionary = _impl.shape(x,z)
	if not p.is_empty():
		s.height = _pond(p,x,z,float(s.height),float(s.river))
		if _p_on:
			s.river = _p_out
			s.river_r = _p_r
			s.river_w = _p_w
			s.river_y = _p_y
	if not ts.is_empty():
		var got := _tunnel(ts,Vector2(float(s.height),float(s.meadow)),x,z)
		s.height = got.x
		s.meadow = got.y
		if _t_on:
			s.river = 1000.0
			s.river_r = 1000.0
	if not h.is_empty(): s.height = Sites.carve(h,float(s.height),x,z)
	if not sp.is_empty(): s.height = Splits.carve(sp,float(s.height),x,z)
	if _curtain_near(x,z):
		s.height = _curtain(x,z,float(s.height))
		if _p_on:
			s.river = _p_out
			s.river_r = _p_r
			s.river_w = _p_w
			s.river_y = _p_y
	if _massif != null: s = _peak_shape(s,x,z)
	return _piece_shape(_isle_shape(s,x,z),x,z)

## `shape`'s dictionary `s` with the world's pieces on it at (x, z): no river
## where one lifts the land.
func _piece_shape(s: Dictionary, x: float, z: float) -> Dictionary:
	if _pieces == null or not _pieces.reaches(x,z): return s
	var got := _piece(Vector2(float(s.height),float(s.meadow)),x,z)
	s.height = got.x
	s.meadow = got.y
	if _p_on:
		s.river = _p_out
		s.river_r = _p_r
		s.river_w = _p_w
		s.river_y = _p_y
	elif absf(float(_pieces.last_lift)) > LandPieces.LIFTED:
		s.river = 1000.0
		s.river_r = 1000.0
	return s

## `shape`'s dictionary `s` with the islands on it at (x, z): no river there.
func _isle_shape(s: Dictionary, x: float, z: float) -> Dictionary:
	if _isles == null or not _isles.reaches(x,z): return s
	var got := _isle(Vector2(float(s.height),float(s.meadow)),x,z)
	if float(_isles.last_lift) <= 0.0: return s
	s.height = got.x
	s.meadow = got.y
	s.river = 1000.0
	s.river_r = 1000.0
	s.inland = maxf(float(s.get("inland",0.0)),1.0)
	# The strips stay open: read as a valley's floor, no tree stands there.
	if _isles.open_at(x,z):
		s.valley = 0.0
		s.half = 1.0
	return s

## `shape`'s dictionary `s` with the Peak's massif on it at (x, z): no river
## where it moved the land, which reads as mountain as far as it was lifted.
func _peak_shape(s: Dictionary, x: float, z: float) -> Dictionary:
	var got := _peak(Vector2(float(s.height),float(s.meadow)),x,z)
	s.height = got.x
	s.meadow = got.y
	if _m_on:
		if _p_on:
			# By the tarn, the tarn's.
			s.river = _p_out
			s.river_r = _p_r
			s.river_w = _p_w
			s.river_y = _p_y
		else:
			s.river = 1000.0
			s.river_r = 1000.0
		s.peak = true
		s.mountain = maxf(float(s.mountain),smoothstep(0.0,80.0,float(_massif.last_lift)))
	return s

## The river's water level (world y) where a point is on a river's water,
## else NAN.
func river_y(x: float, z: float) -> float:
	if _pieces != null and _pieces.reaches(x,z):
		sample(x,z)
		if _p_on: return _p_y if _p_out < 0.0 else NAN
		if absf(float(_pieces.last_lift)) > LandPieces.LIFTED: return NAN
	if _isles != null and _isles.reaches(x,z):
		sample(x,z)
		if _m_on and not _p_on: return NAN
	if _massif != null and _massif.reaches(x,z):
		sample(x,z)
		if _m_on: return (_p_y if _p_out < 0.0 else NAN) if _p_on else NAN
	if tunnels > 0.0:
		sample(x,z)
		if _t_on: return NAN
	if ponds > 0.0 or _curtain_near(x,z):
		sample(x,z)
		if _p_on: return _p_y if _p_out < 0.0 else NAN
	return _impl.river_y(x,z)

## The river's water as the ground shader draws it, from the last `sample`.
func river_drawn() -> float:
	if _m_on and not _p_on: return -INF
	return _p_y if _p_on else _impl.river_drawn()

## How still the sea's swell lies at the point the last `sample` read.
func calm_here() -> float:
	return _impl.calm_here()

## `calm_here` at a world XZ point.
func sea_calm(x: float, z: float) -> float:
	return _impl.sea_calm(x,z)

## The world height at a world XZ point.
func height(x: float, z: float) -> float:
	if GroundTally.on: GroundTally.tick(&"field.height")
	if ponds > 0.0 or halls > 0.0 or tunnels > 0.0 or splits > 0.0 or _curtain_near(x,z): return sample(x,z).x
	if _massif != null and _massif.reaches(x,z): return sample(x,z).x
	if _isles != null and _isles.reaches(x,z): return sample(x,z).x
	if _pieces != null and _pieces.reaches(x,z): return sample(x,z).x
	return _impl.height(x,z)

## The snow line over the sea for this land (round one's under --old-land).
func snow_line() -> float:
	return _impl.snow_line()

## The ground's colour at a world point: its height over the sea, its
## slope (the normal's up) and its meadow.
func colour(x: float, z: float, y: float, up: float, meadow: float) -> Color:
	return _impl.colour(x,z,y,up,meadow)

## `colour` at many points in one call (alike long arrays): in the regions
## world's band, natively where the library has it (LandBlend `colours`).
func colours(xs: PackedFloat64Array, zs: PackedFloat64Array, ys: PackedFloat32Array, ups: PackedFloat32Array, meadows: PackedFloat32Array) -> PackedColorArray:
	if _blend: return _impl.colours(xs,zs,ys,ups,meadows)
	var out := PackedColorArray()
	out.resize(xs.size())
	for p in xs.size(): out[p] = _impl.colour(xs[p],zs[p],ys[p],ups[p],meadows[p])
	return out

## land_stream `_build`'s arrays in one call (native, or the same loops in
## GDScript): {verts, normals, colours, carved, river, heights} for
## the chunk at (x0, z0), `cells` quads of `step` m a side, its skirt dropped
## `skirt_drop` m, the river's flow packed at +-flow_max m/s. Sets `detail`
## to `step`.
func build_chunk(x0: float, z0: float, step: float, cells: int, skirt_drop: float, flow_max: float) -> Dictionary:
	var ps: Array = ponds_in(x0,z0,x0+cells*step,z0+cells*step)
	var hs: Array = halls_in(x0,z0,x0+cells*step,z0+cells*step)
	var ts: Array = tunnels_in(x0,z0,x0+cells*step,z0+cells*step)
	var sps: Array = splits_in(x0,z0,x0+cells*step,z0+cells*step)
	var made := _build_chunk(x0,z0,step,cells,skirt_drop,flow_max)
	if not ps.is_empty(): Ponds.apply_chunk(self,_impl,made,ps,x0,z0,step,cells,skirt_drop)
	if not ts.is_empty(): _tunnel_chunk(made,ts,x0,z0,step,cells,skirt_drop)
	if not hs.is_empty(): Sites.apply_chunk(self,_impl,made,hs,x0,z0,step,cells,skirt_drop)
	if not sps.is_empty(): Splits.apply_chunk(self,_impl,made,sps,x0,z0,step,cells,skirt_drop)
	var cs := _curtains_in(x0,z0,x0+cells*step,z0+cells*step)
	if not cs.is_empty(): Curtains.apply_chunk(self,_impl,made,cs,x0,z0,step,cells,skirt_drop)
	if _massif != null and _massif.meets(x0,z0,x0+cells*step,z0+cells*step):
		# Its colours off the region's own native field where the chunk (and its
		# rim) lies in one: the same colours as the blend's, read in C++.
		_massif.apply_chunk(self,_colour_impl(x0-step,z0-step,x0+(cells+1)*step,z0+(cells+1)*step),made,x0,z0,step,cells,skirt_drop)
		# The tarn after it, as a pond.
		if _massif.tarn_meets(x0,z0,x0+cells*step,z0+cells*step): Ponds.apply_chunk(self,_impl,made,[_massif.pond],x0,z0,step,cells,skirt_drop)
	if _isles != null and _isles.meets(x0-step,z0-step,x0+(cells+1)*step,z0+(cells+1)*step):
		_isles.apply_chunk(self,_impl,made,x0,z0,step,cells,skirt_drop)
	if _pieces != null and _pieces.meets(x0-step,z0-step,x0+(cells+1)*step,z0+(cells+1)*step):
		_pieces.apply_chunk(self,_impl,made,x0,z0,step,cells,skirt_drop)
		var lakes: Array = _pieces.ponds_in(x0,z0,x0+cells*step,z0+cells*step)
		if not lakes.is_empty(): Ponds.apply_chunk(self,_impl,made,lakes,x0,z0,step,cells,skirt_drop)
	return made

## The field whose `colour` a chunk pass over the box (x0, z0)..(x1, z1) may
## read: in the regions world the region's own native field where the box
## lies wholly in one (the blend's `colour` there is that field's), with the
## native chunk passes on; else the field doing the work.
const COLOUR_REACH := 2200.0
func _colour_impl(x0: float, z0: float, x1: float, z1: float) -> Object:
	if not _blend or not ChunkNative.wanted(): return _impl
	# The finest lattice's cells, read one by one: not for the far chunks.
	if x1-x0 > COLOUR_REACH or z1-z0 > COLOUR_REACH: return _impl
	var one: int = _impl.one_in(x0,z0,x1,z1)
	return _impl.kids[one] if one >= 0 and _impl.kid_native[one] else _impl

## The tunnels' pass over a chunk's arrays: in C++ where every site has its
## native carve (chunk_native.gd), else Tunnels.apply_chunk (the reference).
func _tunnel_chunk(made: Dictionary, ts: Array, x0: float, z0: float, step: float, cells: int, skirt_drop: float) -> void:
	var pk: Object = ChunkNative.pass_kernel()
	var cs: Array = ChunkNative.carves_of(ts) if pk != null else []
	if cs.size() == ts.size() and not cs.is_empty():
		pk.tunnel_chunk(made,cs,x0,z0,step,cells,skirt_drop,Callable(self,"height"),_colour_impl(x0-step,z0-step,x0+(cells+1)*step,z0+(cells+1)*step))
	else:
		Tunnels.apply_chunk(self,_impl,made,ts,x0,z0,step,cells,skirt_drop)

func _build_chunk(x0: float, z0: float, step: float, cells: int, skirt_drop: float, flow_max: float) -> Dictionary:
	if _native: return _impl.build_chunk(x0,z0,step,cells,skirt_drop,flow_max)
	# The field the loop reads: the GDScript field, or in the regions world the
	# blend, or the region's own where the chunk (and its normals' rim) lies
	# wholly in one (natively when it can).
	var g: Object = _impl
	if _blend:
		var one: int = _impl.one_in(x0-step,z0-step,x0+(cells+1)*step,z0+(cells+1)*step,Blend.lattice_k(step))
		if one >= 0:
			g = _impl.kids[one]
			if _impl.kid_native[one]: return g.build_chunk(x0,z0,step,cells,skirt_drop,flow_max)
		elif _impl.all_native(): return _impl.build_chunk(x0,z0,step,cells,skirt_drop,flow_max)
	g.detail = step
	var n := cells+1
	var w := n+2
	var hs := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var cv := PackedByteArray()
	# The river (last_river_*): signed distance from its line,
	# water half-width, level and flow, per grid point.
	var rv := PackedFloat32Array()
	hs.resize(w*w)
	ms.resize(w*w)
	cv.resize(w*w*2)
	rv.resize(w*w*5)
	for j in w:
		for i in w:
			var got: Vector2 = g.sample(x0+(i-1)*step,z0+(j-1)*step)
			hs[j*w+i] = got.x
			ms[j*w+i] = got.y
			cv[(j*w+i)*2] = int(clampf(g.last_cavity,0.0,1.0)*255.0)
			cv[(j*w+i)*2+1] = int(clampf(g.last_ridge,0.0,1.0)*255.0)
			var q := (j*w+i)*5
			rv[q] = clampf(g.last_river_r,-1000.0,1000.0)
			rv[q+1] = g.last_river_w
			rv[q+2] = g.last_river_y if g.last_river_y > -INF else SEA_Y-100.0
			rv[q+3] = g.last_river_flow.x
			rv[q+4] = g.last_river_flow.y
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var carved := PackedByteArray()
	var river := PackedFloat32Array()
	var heights := PackedFloat32Array()
	verts.resize(n*n+4*n)
	normals.resize(n*n+4*n)
	colours.resize(n*n+4*n)
	carved.resize((n*n+4*n)*4)
	river.resize((n*n+4*n)*3)
	heights.resize(n*n)
	for j in n:
		for i in n:
			var k := (j+1)*w+i+1
			var y := hs[k]
			var nx := hs[k-1]-hs[k+1]
			var nz := hs[k-w]-hs[k+w]
			var normal := Vector3(nx,2.0*step,nz).normalized()
			var v := j*n+i
			verts[v] = Vector3(i*step,y,j*step)
			normals[v] = normal
			# Its alpha the meadow, for the look's ground shader.
			var c: Color = g.colour(x0+i*step,z0+j*step,y,normal.y,ms[k])
			c.a = ms[k]
			colours[v] = c
			# The carve's groove and crest, for the rock (CUSTOM0.xy).
			carved[v*4] = cv[k*2]
			carved[v*4+1] = cv[k*2+1]
			# The flow for the water's ripples (CUSTOM0.zw, flow_max m/s
			# at the ends), and the river (CUSTOM1, floats): its signed
			# distance, half-width (the skirt's negative, so the shader never
			# lifts it to the water) and level.
			carved[v*4+2] = int(clampf(rv[k*5+3]/flow_max*0.5+0.5,0.0,1.0)*255.0)
			carved[v*4+3] = int(clampf(rv[k*5+4]/flow_max*0.5+0.5,0.0,1.0)*255.0)
			river[v*3] = rv[k*5]
			river[v*3+1] = rv[k*5+1]
			river[v*3+2] = rv[k*5+2]
			heights[v] = y
	# The skirt: each edge's vertices again, dropped.
	var drop := skirt_drop
	var edges := [[],[],[],[]]
	for t in n:
		edges[0].append(t)
		edges[1].append(t*n+cells)
		edges[2].append(cells*n+t)
		edges[3].append(t*n)
	for e in 4:
		for t in n:
			var from: int = edges[e][t]
			var v := n*n+e*n+t
			verts[v] = verts[from]-Vector3(0.0,drop,0.0)
			normals[v] = normals[from]
			colours[v] = colours[from]
			carved[v*4] = carved[from*4]
			carved[v*4+1] = carved[from*4+1]
			carved[v*4+2] = carved[from*4+2]
			carved[v*4+3] = carved[from*4+3]
			river[v*3] = river[from*3]
			river[v*3+1] = -river[from*3+1]
			river[v*3+2] = river[from*3+2]
	return {"verts":verts,"normals":normals,"colours":colours,"carved":carved,"river":river,"heights":heights}

## The field over an nx by nz grid of `step` m from (x0, z0), `pad` samples
## before it each way (x = x0+(i-pad)*step): {heights, meadows, river}
## (PackedFloat32Arrays row by row; river is `last_river` at each sample).
func grid(x0: float, z0: float, step: float, nx: int, nz: int, pad := 0) -> Dictionary:
	var ps: Array = ponds_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
	var hs: Array = halls_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
	var ts: Array = tunnels_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
	var sps: Array = splits_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
	var got := _grid(x0,z0,step,nx,nz,pad)
	if not ps.is_empty(): Ponds.apply_grid(got,ps,x0,z0,step,nx,nz,pad)
	if not ts.is_empty(): Tunnels.apply_grid(got,ts,x0,z0,step,nx,nz,pad)
	if not hs.is_empty(): Sites.apply_grid(got,hs,x0,z0,step,nx,nz,pad)
	if not sps.is_empty(): Splits.apply_grid(got,sps,x0,z0,step,nx,nz,pad)
	var cs := _curtains_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
	if not cs.is_empty(): Curtains.apply_grid(got,cs,x0,z0,step,nx,nz,pad)
	peak_grid(got,x0,z0,step,nx,nz,pad)
	return got

## The Peak's massif over `grid`'s (or `_grid`'s: the horizon's) arrays.
func peak_grid(got: Dictionary, x0: float, z0: float, step: float, nx: int, nz: int, pad := 0) -> void:
	if _massif != null and _massif.meets(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step):
		_massif.apply_grid(got,x0,z0,step,nx,nz,pad)
		if _massif.tarn_meets(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step) and not (got.get("river",PackedFloat32Array()) as PackedFloat32Array).is_empty():
			Ponds.apply_grid(got,[_massif.pond],x0,z0,step,nx,nz,pad)
	if _isles != null and _isles.meets(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step):
		_isles.apply_grid(got,x0,z0,step,nx,nz,pad)
	if _pieces != null and _pieces.meets(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step):
		_pieces.apply_grid(got,x0,z0,step,nx,nz,pad)
		var lakes: Array = _pieces.ponds_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
		if not lakes.is_empty(): Ponds.apply_grid(got,lakes,x0,z0,step,nx,nz,pad)

func _grid(x0: float, z0: float, step: float, nx: int, nz: int, pad := 0) -> Dictionary:
	if _native: return _impl.grid(x0,z0,step,nx,nz,pad)
	var g: Object = _impl
	if _blend:
		var one: int = _impl.one_in(x0-pad*step,z0-pad*step,x0+(nx-pad)*step,z0+(nz-pad)*step)
		if one >= 0:
			g = _impl.kids[one]
			if _impl.kid_native[one]: return g.grid(x0,z0,step,nx,nz,pad)
		elif _impl.all_native(): return _impl.grid(x0,z0,step,nx,nz,pad)
	var hs := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var rs := PackedFloat32Array()
	hs.resize(nx*nz)
	ms.resize(nx*nz)
	rs.resize(nx*nz)
	for j in nz:
		for i in nx:
			var got: Vector2 = g.sample(x0+(i-pad)*step,z0+(j-pad)*step)
			hs[j*nx+i] = got.x
			ms[j*nx+i] = got.y
			rs[j*nx+i] = g.last_river
	return {"heights":hs,"meadows":ms,"river":rs}

## The GDScript field: the land's maths as it always was, the reference the
## native field (native/terrain_kernels/land_field.h) mirrors line for line.
## A change here is a change there (and the other way round).
class GDField extends RefCounted:
	var seed := 0
	## The flags (see the top).
	var mountains := 1.0
	var peaks := 1.0
	var valleys := 1.0
	var old_land := false
	## The land recipe (LandField.recipe_defaults(); the world profile's `land`).
	var r_continent: float = CONTINENT
	var r_continent_swing: float = CONTINENT_SWING
	var r_continent_lift: float = CONTINENT_LIFT
	var r_lowland: float = LOWLAND
	var r_hills: float = HILLS
	var r_hill_tall: float = HILL_TALL
	var r_ranges: float = RANGES
	var r_range_width: float = RANGE_WIDTH
	var r_range_mask: float = RANGE_MASK
	var r_range_band: Vector2 = RANGE_BAND
	var r_warp: float = WARP
	var r_warp_move: float = WARP_MOVE
	var r_ridges: float = RIDGES
	var r_peak_tall: Vector2 = PEAK_TALL
	var r_peak_scale: float = PEAK_SCALE
	var r_meadows: float = MEADOWS
	var r_meadow_band: Vector2 = MEADOW_BAND
	var r_meadow_keep: float = MEADOW_KEEP
	var r_meadow_above: float = MEADOW_ABOVE
	var r_valleys: float = VALLEYS
	var r_valley_warp: float = VALLEY_WARP
	var r_valley_warp_move: float = VALLEY_WARP_MOVE
	var r_valley_swing: Vector2 = VALLEY_SWING
	var r_valley_side: Vector2 = VALLEY_SIDE
	var r_valley_keep: float = VALLEY_KEEP
	var r_snow: float = SNOW
	var r_ridge_crisp: float = RIDGE_CRISP
	var r_notch: float = NOTCH
	var r_notch_scale: float = NOTCH_SCALE
	var r_notch_width: Vector2 = NOTCH_WIDTH
	var r_terrace: float = TERRACE
	var r_terrace_step: float = TERRACE_STEP
	var r_terrace_flat: float = TERRACE_FLAT
	var r_terrace_scale: float = TERRACE_SCALE
	var r_terrace_band: Vector2 = TERRACE_BAND
	var r_mesa: float = MESA
	var r_mesa_tall: float = MESA_TALL
	var r_mesa_scale: float = MESA_SCALE
	var r_mesa_level: float = MESA_LEVEL
	var r_mesa_edge: float = MESA_EDGE
	var r_mesa_steps: float = MESA_STEPS
	var r_mesa_gap: float = MESA_GAP
	var r_mesa_keep: float = MESA_KEEP
	var r_mesa_mask: float = MESA_MASK
	var r_mesa_band: Vector2 = MESA_BAND
	var _notch := FastNoiseLite.new()
	var _terrace := FastNoiseLite.new()
	var _mesa := FastNoiseLite.new()
	var _mesa_mask := FastNoiseLite.new()
	## How much of a mesa stands at the last `_broad` point (0..1), which
	## the carve reads as rock as it reads a range (`_rock`, the larger).
	var _rock := 0.0
	var _continent := FastNoiseLite.new()
	var _coast := FastNoiseLite.new()
	var _coast_edge := Vector4.ZERO
	var r_coast_ramp := 0.0
	var r_coast_depth := 0.0
	var r_rim_tall := 0.0
	var r_rim_ramp := 1.0
	## The placed valleys (recipe `vale`): rows of VALE_ROW floats, [x, z, the
	## floor's height (m over the sea), its half-width (m), 1 where a new line
	## starts, the wall on its left and right (0..1), the way along the line (m),
	## the spurs' share (0..0.6)], each line's points close enough to read as a curve.
	var r_vale := PackedFloat32Array()
	var r_vale_slope := 0.3
	var r_vale_ease := 400.0
	var r_vale_keep := 0.12
	var r_vale_warp := 0.0
	## A river down each placed valley's line, this half-width (m; 0 none): the
	## noise valleys' own river (`_river`, the ground's water) fed from the line.
	var r_vale_river := 0.0
	## Optional channel half-width in metres per vale row, separate from floor width.
	var r_vale_widths := PackedFloat32Array()
	var _vale_width := 0.0
	## Western extent of a coastal watershed (0 leaves the vale unbounded).
	var r_vale_shore := 0.0
	var r_narrows := false
	var r_garden := false
	var r_far_side := false
	var r_hidden := false
	const VALE_RIVER_DROP := 2.4
	const VALE_RIVER_FLOW := 2.6
	## Set by `_vale`: the point's signed distance (m) from the nearest line and
	## that line's way down (unit).
	var _vale_r := INF
	## And: how rocky its wall is there (0..1), a wedge's rise (m), how busy
	## the line is there (its row's spur share).
	var _vale_rock := 0.0
	var _vale_wedge := 0.0
	var _vale_busy := 0.0
	## A rock wall off the floor's edge where a row asks one (m tall, over
	## VALE_WALL_RUN m), rock knolls on a busy floor (m tall), the wedges (rows of
	## 6: tail x, z, tip x, z, height, half-width at the tip).
	var r_vale_wall := 70.0
	var r_vale_knoll := 0.0
	var r_vale_wedge := PackedFloat32Array()
	const VALE_WALL_RUN := 55.0
	## A gorge: a row's wall share over 1 (to 2), by the share over 1 (`g`):
	## its walls GORGE_TALL more of r_vale_wall taller, their run GORGE_RUN
	## shorter (steep), the walls' relief GORGE_CALM less (it would choke the
	## slot); the river's channel by it cut no wider than the slot (GORGE_CUT,
	## m a m, added to the cut's rise off the banks).
	const GORGE_TALL := 0.7
	const GORGE_RUN := 0.55
	const GORGE_CALM := 0.6
	const GORGE_CUT := 25.0
	const GORGE_END := 6.0
	const GORGE_BLEND := 0.8
	const GORGE_SWING := 0.6
	## (Only so near the line (m): farther out the blend is the valleys' own,
	## or its segments' seams run out over the slopes.)
	const GORGE_NEAR := Vector2(70.0,170.0)
	## Set by `_vale`: the nearest segment's gorge share (0..1).
	var _vale_gorge := 0.0
	## Falls down a line (recipe `vale_falls`): rows of VALE_FALL_ROW floats
	## [line (its index in the vale rows), the way along it (m), the drop (m),
	## how far behind and in front (m) the line's own fall is gathered into
	## it]: the floor and its walls lifted behind and let down in front so the
	## fall over that run drops at once, a face FALL_FACE m long; nothing of it
	## FALL_SIDE.y m off the line, all of it within FALL_SIDE.x.
	var r_vale_falls := PackedFloat32Array()
	const VALE_FALL_ROW := 5
	const FALL_FACE := 3.0
	const FALL_SIDE := Vector2(90.0,220.0)
	const VALE_SPUR_EVERY := 420.0
	const VALE_WEDGE_EDGE := 24.0
	## How far (m) the scree runs out from a wedge's cliff foot, at most.
	const VALE_WEDGE_APRON := 90.0
	## How far (m) the rim's scree fans run out onto a floor.
	const VALE_TALUS_RUN := 170.0
	## A floor's hummocks fade in from this far off a valley's line (m; its river).
	const VALE_HUMMOCK_RIVER := Vector2(30.0,90.0)
	## A fin's lip run (share of its height), crown (share), talus (share of its
	## height its sheer face stops at), wobble (m per m of base width), and the
	## grass ramp's run on a one-faced fin's back (per half-width).
	const FIN_FACE := 0.06
	const FIN_CROWN := 0.0133
	const FIN_TALUS := 0.28
	const FIN_WOBBLE := 0.033
	const FIN_BACK := 2.6
	## Boulders below a sheer face: how far out (m, plus a share of its height) and tall (share).
	const FIN_APRON := Vector2(10.0,0.25)
	const FIN_BOULDER := 0.05
	## A fin's notch made ground, not cut (all on the hills noise at the world
	## point, so its ends curve in plan): its middle's wander (share of its
	## half-width) and its half-width's (share); its ramps in NOTCH_STEPS ledges
	## (each flat over NOTCH_TREAD of its run, mixed in at NOTCH_STAIR); its
	## floor share's roll (share of itself); in it, the lip's wander in plan (m),
	## the lip's run (share of the height left) in NOTCH_TREADS grassy treads
	## (flat over NOTCH_TREAD of each), and rubble at the wall's foot (m).
	const FIN_NOTCH_SHIFT := 0.6
	const FIN_NOTCH_WIDE := 0.35
	const FIN_NOTCH_STEPS := 3.0
	const FIN_NOTCH_TREAD := 0.45
	const FIN_NOTCH_STAIR := 0.7
	const FIN_NOTCH_ROLL := 0.45
	const FIN_NOTCH_WANDER := 12.0
	const FIN_NOTCH_LIP := 0.3
	const FIN_NOTCH_TREADS := 2.0
	const FIN_NOTCH_RUBBLE := 3.0
	## How far the ledges' and treads' edges wander (share of their run, on the ramp; 1.5x on the wall).
	const FIN_NOTCH_JITTER := 0.08
	var _vale_dir := Vector2.ZERO
	## The valleys' rock less ruled (all m, 0 off): `vale_relief` buttresses and
	## gullies in a wall's line and a wedge's sides; `vale_foot` the rim's foot
	## pushed out onto a floor in spurs and lobes (and back in bays); `vale_talus`
	## fans of scree at the rim's foot; `vale_hummock` a floor's roll.
	var r_vale_relief := 0.0
	var r_vale_foot := 0.0
	var r_vale_talus := 0.0
	var r_vale_hummock := 0.0
	## Hill country (recipe `vale_hills`, 0 off .. 1; Nahanni's --hills): the
	## land off the floors let down (the valleys' climb eased off past
	## HILLS_LIFT.x m to at most HILLS_LIFT.y m more, the ranges' height over
	## HILLS_SQUASH.x m kept at HILLS_SQUASH.y), and a roll laid over it all
	## (`_hills_roll`), none of it on the rim (HILLS_RIM, its climb's share) nor
	## near `vale_hills_keep`, rows of [x, z, r_in, r_out] (m: none inside r_in, all past r_out).
	var r_vale_hills := 0.0
	var r_vale_hills_keep := PackedFloat32Array()
	const HILLS_LIFT := Vector2(50.0,140.0)
	const HILLS_SQUASH := Vector2(40.0,0.35)
	const HILLS_RIM := Vector2(0.02,0.3)
	## The roll keeps this far (m) off the fins' boxes (less than the knolls do).
	const HILLS_FIN_CLEAR := 80.0
	## The valleys' lift (m over the floor) at the last `_vale`, blended as its height is.
	var _vale_lift := 0.0
	## The rim's height in the land at the last `_broad` (m).
	var _rim_add := 0.0
	## Rock fins standing on the land (recipe `vale_fins`): rows of VALE_FIN_ROW
	## floats [x, z, heading (degrees clockwise from -z), length, base width,
	## top width, height (m), bend (m: its spine's swing each way), face (-1 sheer
	## on its left only, 1 on its right, 0 both; the other side a grass ramp),
	## notch at (-1..1 along it, south +; 2 none), the notch's half-width (m at
	## its floor), the notch's floor (0..1 of the height left standing)].
	## The fin ridge's cross-section (scripts/pieces/fin_ridge.gd), sized by the row.
	var r_vale_fins := PackedFloat32Array()
	const VALE_FIN_ROW := 16
	## Each fin's world box (x0, z0, x1, z1) and its heading's (cos, sin).
	var _fin_box := PackedFloat32Array()
	var _fin_cs := PackedFloat32Array()
	## Set by `_fins`: how much of the last point is a fin's sheer rock (0..1).
	var _fin_rock := 0.0
	## Set by `_broad`: how far (m) the rim's foot was pushed out at the point.
	var _foot_push := 0.0
	## A fin's waterfall (its row's fall at, half-width, side): the face sheer to
	## the floor over the fall's half-width, eased over FIN_BITE_EDGE m along, a
	## plunge pool FIN_POOL_DEEP m deep at its foot (the row's pool radius).
	const FIN_BITE_EDGE := 30.0
	const FIN_POOL_DEEP := 4.0
	## Set by `_fins`: the plunge pools' dig at the last point (m, 0 or less).
	var _fin_dig := 0.0
	## Knolls on a busy floor (`r_vale_knoll` m at most): the nearest line's way
	## and the distance off it cut in cells (KNOLL_CELL m along, across), each
	## with one knoll or none (KNOLL_SHARE of them): long down the valley, a
	## steep end and a long tail, bent a little, their outline lumpy, merging
	## where they meet, in groups (KNOLL_GROUP: the noise's band) with open floor
	## between; KNOLL_ROCK of them with rock broken through the crest.
	const KNOLL_CELL := Vector2(170.0,110.0)
	const KNOLL_SHARE := 0.7
	const KNOLL_ROCK := 0.3
	const KNOLL_GROUP := Vector2(-0.35,0.15)
	const KNOLL_FIN_CLEAR := 150.0
	## Set by `_vale`: the nearest line's index and the way along it there (m).
	var _vale_line := 0
	var _vale_way := 0.0
	## Set by `_knolls`: how much of the point is a knoll's bare rock (0..1).
	var _knoll_rock := 0.0
	## Scarps across the land (recipe `vale_scarps`): rows of VALE_SCARP_ROW
	## floats [x, z (its middle foot), heading (degrees clockwise from -z: it
	## faces +z, downhill, at heading 0), half its span (m), its height (m), and
	## how far in front and behind (m) the level change is gathered into it].
	## The ground is let down in front and lifted behind so the land's own climb
	## over that run becomes the cliff (as scripts/pieces/scarp.gd `rise` did).
	## Its lip wanders (SCARP_WANDER m), cut back in gullies (SCARP_GULLY m, each
	## a ravine ramping up to the top) between buttresses; its height swings along
	## it; scree leans on its foot and fans out (SCARP_TALUS of the height, out
	## SCARP_APRON per m of height); its ends bend back and die into the slope
	## over SCARP_END m. SCARP_RUN: the face's run (m).
	var r_vale_scarps := PackedFloat32Array()
	const VALE_SCARP_ROW := 7
	const SCARP_RUN := 34.0
	const SCARP_END := 240.0
	const SCARP_WANDER := 45.0
	const SCARP_GULLY := 105.0
	const SCARP_TALUS := 0.22
	const SCARP_APRON := 0.6
	const SCARP_EASE := 0.3
	## A placed valley's river crosses a scarp in a gorge: none of the scarp
	## within SCARP_GORGE.x m of its line, all of it from SCARP_GORGE.y.
	const SCARP_GORGE := Vector2(22.0,70.0)
	## Each scarp's world box (x0, z0, x1, z1) and heading's (cos, sin).
	var _scarp_box := PackedFloat32Array()
	var _scarp_cs := PackedFloat32Array()
	## Set by `_scarps`: how much of the last point is a scarp's bare rock.
	var _scarp_rock := 0.0
	## Rock blocks and boulders standing on the land, and scars dug into it
	## (recipe `vale_blocks`): rows of VALE_BLOCK_ROW floats [x, z, radius
	## (m, across), height (m; under 0 a scar dug that deep), heading's cos and
	## sin (its length runs along it), stretch (its length per its width),
	## round (0 its outline the facets' polygon .. 1 an ellipse), tilt across
	## and along (its top leaning: share of its height per radius), the
	## profile's power (the crown's breadth), sink (m: its foot under the
	## land; under 0 a heap: added to the land under the blocks, no cracks),
	## then VALE_BLOCK_FACETS facets' outward normals, each over its distance
	## (in radii)]. Laid on the land after the river's cut, so a block stands
	## in the water where one is placed; the tallest block standing at a point
	## is the one there, on the tallest heap there and every scar's dig.
	var r_vale_blocks := PackedFloat32Array()
	const VALE_BLOCK_ROW := 24
	const VALE_BLOCK_FACETS := 6
	## A block's profile under its crown: (1-d^power)^BLOCK_SIDE, so its sides
	## steepen to its foot.
	const BLOCK_SIDE := 0.8
	## Its cracks: how deep (share of its height), how wide (in radii) and how
	## far off its middle (in radii) each runs.
	const BLOCK_CRACK := 0.07
	const BLOCK_CRACK_WIDE := 0.07
	const BLOCK_CRACK_OFF := [0.18,-0.24]
	## The blocks bucketed on a grid of BLOCK_CELL m cells: each cell's rows
	## from _block_start[c] to _block_start[c+1] in _block_list.
	const BLOCK_CELL := 48.0
	var _block_x0 := 0.0
	var _block_z0 := 0.0
	var _block_nx := 0
	var _block_nz := 0
	var _block_start := PackedInt32Array()
	var _block_list := PackedInt32Array()
	## Set by `_blocks`: how much of the last point is a block's or a scar's bare
	## rock (0..1).
	var _block_rock := 0.0
	## The rim's upper faces broken (`r_rim_relief` m): ribs and couloirs down
	## them and a ragged skyline, from RIM_RELIEF_FROM m of the rim's rise up
	## (its foot, where the valleys and their sites are, left as it was); the
	## noise squeezed RIM_RELIEF_SQUEEZE along the face's fall so it runs down it.
	var r_rim_relief := 0.0
	const RIM_RELIEF_FROM := Vector2(250.0,600.0)
	const RIM_RELIEF_SQUEEZE := 0.75
	const VALE_ROW := 9
	const VALE_JOIN := 40.0
	## A line's segments passing this much (m) farther than its nearest weigh
	## e times less in its land (`_vale`); none past five times it.
	const VALE_BLEND := 50.0
	const VALE_FULL := 700.0
	const VALE_RIM := 500.0
	var r_coast_wobble := 0.0
	var _hills := FastNoiseLite.new()
	var _mask := FastNoiseLite.new()
	var _ridges := FastNoiseLite.new()
	var _meadows := FastNoiseLite.new()
	var _tint := FastNoiseLite.new()
	var _warp := FastNoiseLite.new()
	var _range := FastNoiseLite.new()
	var _peak := FastNoiseLite.new()
	var _valley := FastNoiseLite.new()
	var _valley_warp := FastNoiseLite.new()
	var _valley_wide := FastNoiseLite.new()
	var _floor_half := WorldScale.opening(TOY_VALLEY)*0.5
	## What the last `sample` found (read by `shape`, for placing things such as
	## the arches, scripts/endless/arch_plan.gd): how much of a range stands
	## there (0..1), how inland it is, the distance to the nearest valley's line
	## (INF where none reaches), that valley's floor half-width and side width,
	## and the way across the valley (XZ, unit).
	var last_mountain := 0.0
	var last_inland := 0.0
	var last_valley := INF
	var last_half := 0.0
	var last_side := 0.0
	var last_across := Vector2.RIGHT
	## The nearest valley's floor (world y; INF where none reaches), read by the
	## valley fog's map (scripts/endless/endless_clouds.gd `fog_image`).
	var last_floor := INF
	## The carve's strength (--carve=X, 1; --no-carve 0) and the grid step (m)
	## the caller samples at (land_stream sets its chunk's; 0 is full detail).
	var carve := 1.0
	## Each form's share (--carve-blocks=, --carve-ledges=, --carve-gullies=; 1).
	var carve_blocks := 1.0
	var carve_ledges := 1.0
	var carve_gullies := 1.0
	var detail := 0.0
	## What the last `sample` carved, for the ground shader (land_stream's
	## CUSTOM0): how deep in a groove or a ledge's inner corner (0..1) and how
	## much on a buttress's crest or a ledge's lip (0..1).
	var last_cavity := 0.0
	var last_ridge := 0.0
	var _floor := -INF
	# The carve's memos (samples come in rows, so neighbours share cells).
	var _bs_key := Vector2i(1<<30,0)
	var _bs_00 := Vector3.ZERO
	var _bs_10 := Vector3.ZERO
	var _bs_01 := Vector3.ZERO
	var _bs_11 := Vector3.ZERO
	var _fc_key := Vector2i(1<<30,0)
	var _fc := PackedFloat32Array()
	var _gc_key: Array[Vector2i] = [Vector2i(1<<30,0),Vector2i(1<<30,0),Vector2i(1<<30,0)]
	var _gc: Array[PackedFloat32Array] = [PackedFloat32Array([0,0,0,0,0,0,0,0]),PackedFloat32Array([0,0,0,0,0,0,0,0]),PackedFloat32Array([0,0,0,0,0,0,0,0])]
	const LAT_SLOTS := 128
	var _node_key := PackedInt64Array()
	var _node_set := PackedByteArray()
	var _node_v := PackedFloat64Array()
	var _h_key := PackedInt64Array()
	var _h_set := PackedByteArray()
	var _h_v := PackedFloat64Array()
	var _bench_warp := FastNoiseLite.new()
	var _bench_band := FastNoiseLite.new()
	var _gully_amp := FastNoiseLite.new()
	## Rivers (see RIVER_*): on (1) or off (--no-rivers 0), and the width and
	## bank knobs.
	var rivers := 1.0
	var river_width := 1.0
	var river_drop := 1.0
	## The floor's full cut and the hollows' fill (1 on, 0 off: the valleys as
	## they were), for the flats check (scratch) and --river-cut= / --river-fill=.
	var river_cut := 1.0
	var river_fill := 1.0
	## The mouths' opening out, deepening and easing (RIVER_MOUTH_*; 1 on, 0 the
	## mouths as before, between a share of it: --river-mouth=X), and the
	## funnel's width (RIVER_FLARE times --river-flare=X, 1).
	var river_mouth := 1.0
	var river_flare := 1.0
	## The mouth's bed held to RIVER_MOUTH_FLOOR (1; 0 the 3.6 m dig before,
	## --river-floor=0).
	var river_floor := 1.0
	## What the last `sample` found of the river (read by land_stream for the
	## ground shader, the grass, the arches and the flight): the signed
	## distance from the river's middle line (m, INF where no river reaches),
	## the water's half-width (0: no river), the water's level (world y), the
	## distance outside the water's edge (negative in the water, INF none) and
	## the flow (XZ, m/s, downhill along the valley).
	var last_river := INF
	var last_river_r := INF
	var last_river_w := 0.0
	var last_river_y := -INF
	var last_river_flow := Vector2.ZERO
	# The river's bank top (world y) and its strength, for the cut in `sample`.
	var _river_top := -INF
	var _river_k := 0.0
	# The mouth's share (0 upstream, 1 at the sea) and the bed's depth under
	# the water at the middle (RIVER_BED, more at a mouth), for `_river`.
	var _river_mouth := 0.0
	var _river_bed := RIVER_BED
	# This side's bank run (m, RIVER_BANK_SWING), for `_river`.
	var _river_bank := RIVER_BANK
	# How much of a gorge the river runs in (0..1), for `_river`.
	var _river_gorge := 0.0
	var _river_side := FastNoiseLite.new()
	var _river_meander := FastNoiseLite.new()
	var _river_wide := FastNoiseLite.new()

	func _init(land_seed: int, k: Dictionary) -> void:
		seed = land_seed
		_floor_half = float(k.get("floor_half",_floor_half))
		mountains = float(k.get("mountains",1.0))
		peaks = float(k.get("peaks",1.0))
		valleys = float(k.get("valleys",1.0))
		old_land = bool(k.get("old_land",false))
		carve = float(k.get("carve",1.0))
		carve_blocks = float(k.get("carve_blocks",1.0))
		carve_ledges = float(k.get("carve_ledges",1.0))
		carve_gullies = float(k.get("carve_gullies",1.0))
		rivers = float(k.get("rivers",1.0))
		river_width = float(k.get("river_width",1.0))
		river_drop = float(k.get("river_drop",1.0))
		river_cut = float(k.get("river_cut",1.0))
		river_fill = float(k.get("river_fill",1.0))
		river_mouth = float(k.get("river_mouth",1.0))
		river_flare = float(k.get("river_flare",1.0))
		river_floor = float(k.get("river_floor",1.0))
		r_continent = float(k.get("continent_scale",r_continent))
		r_continent_swing = float(k.get("continent_swing",r_continent_swing))
		r_continent_lift = float(k.get("continent_lift",r_continent_lift))
		r_lowland = float(k.get("lowland",r_lowland))
		r_hills = float(k.get("hill_scale",r_hills))
		r_hill_tall = float(k.get("hill_tall",r_hill_tall))
		r_ranges = float(k.get("range_scale",r_ranges))
		r_range_width = float(k.get("range_width",r_range_width))
		r_range_mask = float(k.get("range_mask_scale",r_range_mask))
		r_range_band = Vector2(k.get("range_band",r_range_band))
		r_warp = float(k.get("warp_scale",r_warp))
		r_warp_move = float(k.get("warp_move",r_warp_move))
		r_ridges = float(k.get("ridge_scale",r_ridges))
		r_peak_tall = Vector2(k.get("peak_tall",r_peak_tall))
		r_peak_scale = float(k.get("peak_scale",r_peak_scale))
		r_meadows = float(k.get("meadow_scale",r_meadows))
		r_meadow_band = Vector2(k.get("meadow_band",r_meadow_band))
		r_meadow_keep = float(k.get("meadow_keep",r_meadow_keep))
		r_meadow_above = float(k.get("meadow_above",r_meadow_above))
		r_valleys = float(k.get("valley_scale",r_valleys))
		r_valley_warp = float(k.get("valley_warp_scale",r_valley_warp))
		r_valley_warp_move = float(k.get("valley_warp_move",r_valley_warp_move))
		r_valley_swing = Vector2(k.get("valley_swing",r_valley_swing))
		r_valley_side = Vector2(k.get("valley_side",r_valley_side))
		r_valley_keep = float(k.get("valley_keep",r_valley_keep))
		r_snow = float(k.get("snow",r_snow))
		r_ridge_crisp = float(k.get("ridge_crisp",r_ridge_crisp))
		r_notch = float(k.get("notch",r_notch))
		r_notch_scale = float(k.get("notch_scale",r_notch_scale))
		r_notch_width = Vector2(k.get("notch_width",r_notch_width))
		r_terrace = float(k.get("terrace",r_terrace))
		r_terrace_step = float(k.get("terrace_step",r_terrace_step))
		r_terrace_flat = float(k.get("terrace_flat",r_terrace_flat))
		r_terrace_scale = float(k.get("terrace_scale",r_terrace_scale))
		r_terrace_band = Vector2(k.get("terrace_band",r_terrace_band))
		r_mesa = float(k.get("mesa",r_mesa))
		r_mesa_tall = float(k.get("mesa_tall",r_mesa_tall))
		r_mesa_scale = float(k.get("mesa_scale",r_mesa_scale))
		r_mesa_level = float(k.get("mesa_level",r_mesa_level))
		r_mesa_edge = float(k.get("mesa_edge",r_mesa_edge))
		r_mesa_steps = float(k.get("mesa_steps",r_mesa_steps))
		r_mesa_gap = float(k.get("mesa_gap",r_mesa_gap))
		r_mesa_keep = float(k.get("mesa_keep",r_mesa_keep))
		r_mesa_mask = float(k.get("mesa_mask_scale",r_mesa_mask))
		r_mesa_band = Vector2(k.get("mesa_band",r_mesa_band))
		r_vale = k.get("vale",PackedFloat32Array())
		r_vale_shore = float(k.get("vale_shore",0.0))
		r_narrows = float(k.get("long_narrows",0.0)) > 0.0
		r_far_side = float(k.get("far_side",0.0)) > 0.0
		r_hidden = float(k.get("hidden_lake",0.0)) > 0.0
		r_garden = float(k.get("hanging_garden",0.0)) > 0.0
		r_vale_widths = k.get("vale_widths",PackedFloat32Array())
		if r_vale_widths.size()*VALE_ROW != r_vale.size(): r_vale_widths = PackedFloat32Array()
		r_vale_slope = float(k.get("vale_slope",r_vale_slope))
		r_vale_ease = maxf(float(k.get("vale_ease",r_vale_ease)),1.0)
		r_vale_keep = float(k.get("vale_keep",r_vale_keep))
		r_vale_warp = float(k.get("vale_warp",r_vale_warp))
		r_vale_river = float(k.get("vale_river",r_vale_river))
		r_vale_wall = float(k.get("vale_wall",r_vale_wall))
		r_vale_knoll = float(k.get("vale_knoll",r_vale_knoll))
		r_vale_wedge = k.get("vale_wedge",PackedFloat32Array())
		r_vale_relief = float(k.get("vale_relief",r_vale_relief))
		r_vale_foot = float(k.get("vale_foot",r_vale_foot))
		r_vale_talus = float(k.get("vale_talus",r_vale_talus))
		r_vale_hummock = float(k.get("vale_hummock",r_vale_hummock))
		r_vale_hills = float(k.get("vale_hills",r_vale_hills))
		r_vale_hills_keep = k.get("vale_hills_keep",r_vale_hills_keep)
		r_vale_fins = k.get("vale_fins",PackedFloat32Array())
		_fin_boxes()
		r_vale_scarps = k.get("vale_scarps",PackedFloat32Array())
		_scarp_boxes()
		r_vale_blocks = k.get("vale_blocks",PackedFloat32Array())
		_block_cells()
		r_vale_falls = k.get("vale_falls",PackedFloat32Array())
		r_rim_relief = float(k.get("rim_relief",r_rim_relief))
		_noise(_notch,19,r_notch_scale,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_terrace,20,r_terrace_scale,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_mesa,21,r_mesa_scale,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_mesa_mask,22,r_mesa_mask,1,FastNoiseLite.FRACTAL_NONE)
		if float(k.get("coast_half",0.0)) > 0.0:
			_coast_edge = Vector4(float(k.coast_x),float(k.coast_z),float(k.coast_half),float(k.coast_corner))
			r_coast_ramp = float(k.coast_ramp)
			r_coast_depth = float(k.coast_depth)
			r_rim_tall = float(k.get("rim_tall",0.0))
			r_rim_ramp = maxf(float(k.get("rim_ramp",1.0)),1.0)
			r_coast_wobble = float(k.coast_wobble)
			_noise(_coast,23,COAST_WOBBLE_SCALE,3,FastNoiseLite.FRACTAL_FBM)
		_noise(_continent,1,r_continent,3,FastNoiseLite.FRACTAL_FBM)
		_noise(_hills,2,r_hills,4,FastNoiseLite.FRACTAL_FBM)
		_noise(_mask,3,MOUNTAINS if old_land else r_range_mask,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_ridges,4,900.0 if old_land else r_ridges,5,FastNoiseLite.FRACTAL_RIDGED)
		_noise(_meadows,5,r_meadows,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_tint,6,180.0,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_warp,7,r_warp,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_range,8,r_ranges,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_peak,9,r_peak_scale,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_valley,10,r_valleys,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_valley_warp,11,r_valley_warp,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_valley_wide,12,900.0,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_bench_warp,13,BENCH_WANDER,2,FastNoiseLite.FRACTAL_FBM)
		_noise(_bench_band,14,BENCH_BANDS,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_gully_amp,15,1.0,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_river_side,16,RIVER_SIDE,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_river_meander,17,RIVER_MEANDER,1,FastNoiseLite.FRACTAL_NONE)
		_noise(_river_wide,18,RIVER_WIDE,1,FastNoiseLite.FRACTAL_NONE)

	func _noise(n: FastNoiseLite, salt: int, scale: float, octaves: int, kind: int) -> void:
		n.seed = seed*7919+salt*104729
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 1.0/scale
		n.fractal_type = kind
		n.fractal_octaves = octaves

	## Vector2(world height, meadow 0..1) at a world XZ point: the land's
	## broad shape (`_broad`), then the erosion carved into its steep rock
	## (`_carve`).
	func sample(x: float, z: float) -> Vector2:
		if old_land:
			last_river = INF
			last_river_w = 0.0
			return _old_sample(x,z)
		var s := _broad(x,z)
		last_cavity = 0.0
		last_ridge = 0.0
		# The river's, kept through the carve (it samples the broad land round).
		var rr := last_river_r
		var rw := last_river_w
		var ry := last_river_y
		var rf := last_river_flow
		var rtop := _river_top
		var rk := _river_k
		var rm := _river_mouth
		var rb := _river_bed
		var rbk := _river_bank
		var rg := _river_gorge
		# A mesa's walls are carved as a range's are (`_rock`; 0 without mesas).
		var rock := maxf(last_mountain,_rock)
		if carve > 0.0 and rock > CARVE_MOUNTAIN.x and detail < CARVE_DETAIL_OFF:
			# The carve samples the broad land around; `shape` keeps this point's.
			var k_mountain := last_mountain
			var k_inland := last_inland
			var k_valley := last_valley
			var k_half := last_half
			var k_side := last_side
			var k_across := last_across
			s.x = _carve(x,z,s.x,s.y,rock,_floor)
			last_mountain = k_mountain
			last_inland = k_inland
			last_valley = k_valley
			last_half = k_half
			last_side = k_side
			last_across = k_across
		# Gravel point on the inside bank. The reach and the opposite toe
		# stay fixed. Cut the bed deeper below the projecting rock.
		var terrace := 0.0
		if r_narrows and x > 7190.0 and x < 7480.0 and z > 4520.0 and z < 4800.0 and rw > 0.0:
			var along := smoothstep(7190.0,7255.0,x)*(1.0-smoothstep(7410.0,7480.0,x))
			var left := smoothstep(0.0,18.0,4694.0-0.25*(x-7300.0)-z)
			terrace = along*left
			var bar := 1.0-smoothstep(0.0,54.0,absf(x-7352.0))
			rw -= terrace*(8.3*bar+0.9*sin(x*0.13)+0.4*sin(x*0.32))
			rb += along*(1.0-left)*4.2
		last_river_r = rr
		last_river_w = rw
		last_river_y = ry
		last_river_flow = rf
		_river_top = rtop
		_river_k = rk
		_river_mouth = rm
		_river_bed = rb
		_river_bank = rbk
		_river_gorge = rg
		last_river = INF
		if rk > 0.0:
			var reach := rw+rbk+RIVER_RAMP+(RIVER_PLAIN.y*RIVER_PLAIN_SPREAD if last_inland < 0.95 else 0.0)
			if absf(rr) < reach: s.x = _river(s.x)
			else: last_river = absf(rr)-rw
		# The blocks and scars on it all (after the river's cut: one placed in the
		# water stands there), bare rock.
		if _block_nx > 0:
			var b := _blocks(x,z)
			if b != 0.0:
				s.x += b
				s.y *= 1.0-_block_rock
		if terrace > 0.0 and last_river > 4.0 and last_river < 70.0:
			var rise := 10.0+1.8*sin(x*0.095)+1.1*sin(x*0.17+z*0.18)
			s.x += terrace*rise*smoothstep(4.0,37.0,last_river)*(1.0-smoothstep(38.0,70.0,last_river))
		if r_far_side and z < 372.0 and z > -6190.0 and absf(x-8550.0) < 2900.0: return _far_side(x,z,s)
		if r_hidden and absf(x-10025.0) < 750.0 and absf(z-4370.0) < 743.0: return _hidden_lake(x,z,s)
		if r_garden and absf(x-9620.0) < 500.0 and absf(z-2410.0) < 550.0: return _garden(x,z,s)
		return s

	## North of the pass. Distances run from the landing line (+u east, +v north).
	## Heights above sea. Keep in sync with far_side() in land_field.h.
	func _far_side(x: float, z: float, s: Vector2) -> Vector2:
		var u := x-8550.0
		var v := -z
		var side := absf(u)
		var north := smoothstep(275.0,780.0,v)
		var span := 344.0+2556.0*north+32.0*sin(v*0.028)*(1.0-north)
		var source := smoothstep(6.0,108.0,last_river)
		var approach := smoothstep(-372.0,-6.0,v)*lerpf(source,1.0,smoothstep(-104.0,-20.0,v))
		var blend := (1.0-smoothstep(span*0.40+655.0*north,span,side))*approach*(1.0-smoothstep(5490.0,6190.0,v))
		if blend <= 0.0: return s

		# A glacial trough cuts between the two ranges. As the inlet turns,
		# the foothills on each bank alternately hide and reveal the water.
		var ridge := _ridges.get_noise_2d(x*0.93,z*0.93)
		var broad := _valley_wide.get_noise_2d(x,z)
		var cut := _hills.get_noise_2d(x*1.34,z*1.34)
		var grain := _hills.get_noise_2d(x*5.4,z*5.4)
		# The inlet narrows as it winds east into the back range. Keep
		# the water's edge low even where a spur runs out into a bend.
		var tail := smoothstep(2800.0,4750.0,v)
		var bend := 113.0+434.0*tail+(198.0-95.0*tail)*sin(v*0.006+2.9)+51.0*broad
		var width := 159.0-87.0*tail+31.0*sin(v*0.0092)+32.0*cut+12.0*grain
		var bank := maxf(absf(u-bend)-width,v-4710.0+64.0*cut)
		var shore := smoothstep(-7.0,375.0,bank)
		var foothill := smoothstep(0.0,1120.0,bank)
		var stone := ridge*106.0+cut*49.0+grain*14.0
		var h := -52.0+89.0*smoothstep(-85.0,62.0,bank)
		h += foothill*(138.0+stone*0.45+65.0*broad)

		# Slant successive spurs across the valley, with lower noses
		# reaching toward the water and an open saddle behind each one.
		var ledge := u+52.0*cut+24.0*grain
		var crest := v+89.0*broad+33.0*cut
		var near_west := 345.0-0.41*absf(ledge+488.0)-0.62*absf(crest-1710.0+0.48*(ledge+488.0))
		var near_east := 410.0-0.45*absf(ledge-890.0)-0.66*absf(crest-2130.0-0.34*(ledge-890.0))
		var west := 446.0-0.36*absf(ledge+701.0)-0.65*absf(crest-2600.0+0.34*(ledge+701.0))
		var east := 546.0-0.32*absf(ledge-1270.0)-0.68*absf(crest-3340.0-0.46*(ledge-1270.0))
		var spurs := maxf(maxf(near_west,near_east),maxf(west,east))
		h += shore*maxf(0.0,spurs+stone*0.62-h)

		# Two tiers of summits behind the foothills. Flatten the nearer
		# tier toward the mouth of the pass at the head of the inlet.
		var range_west := 678.0-0.32*absf(ledge+1300.0)-0.65*absf(crest-3850.0+0.27*(ledge+1300.0))
		var range_east := 682.0-0.37*absf(ledge-1640.0)-0.71*absf(crest-4280.0-0.26*(ledge-1640.0))
		var crown := 1070.0-0.52*absf(ledge+616.0-0.29*(crest-5350.0))-0.83*absf(crest-5350.0)
		var horn := 904.0-0.4*absf(ledge-1380.0)-0.84*absf(crest-5410.0)
		var peaks := maxf(maxf(range_west,range_east),maxf(crown,horn))+stone*1.07
		h += smoothstep(0.0,665.0,bank)*maxf(0.0,peaks-h)

		# Retain the old foot of each shoulder and the shoreline below it.
		var wall := side+cut*39.0+grain*17.0
		var left := 908.0-1.31*absf(wall-294.0)-0.87*absf(v-661.0)
		var right := 863.0-1.27*absf(wall-325.0)-0.89*absf(v-725.0)
		var rock := (left if u < 0.0 else right)+stone*0.85
		var gap := smoothstep(91.0,287.0,wall-0.16*maxf(v-625.0,0.0))
		var foot := lerpf(-100.0,rock,gap)
		var relief := smoothstep(365.0,512.0,v)*(1.0-smoothstep(930.0,1160.0,v))*(1.0-smoothstep(348.0,475.0,side))*smoothstep(28.0,166.0,foot)
		if relief > 0.0:
			# Ribs lean into the opening. Warp the bedding along strike
			# and across it, then cut each tooth at a different angle.
			# Keep short waves out of the coordinate warp. The slope
			# of the ribs multiplies them into needles on distant grids.
			var q := side-200.0+15.0*cut+1.55*grain
			var p := v+0.56*q+13.0*cut+2.1*grain
			var across := q+5.1*sin(p*0.105+q*0.043)
			var along := p+7.4*sin(q*0.09+p*0.031)
			var teeth: float
			if u < 0.0:
				teeth = 921.0-2.6*absf(across-91.0)-1.94*absf(along-704.0)
				teeth = maxf(teeth,843.0-3.1*absf(across-68.0+0.37*(p-746.0))-2.15*absf(along-746.0))
				teeth = maxf(teeth,765.0-4.5*absf(across-42.0-0.31*(p-782.0))-2.75*absf(along-782.0))
				teeth = maxf(teeth,701.0-3.2*absf(across-24.0)-2.46*absf(along-810.0))
				teeth = maxf(teeth,638.0-3.6*absf(across-9.0+0.32*(p-859.0))-2.13*absf(along-859.0))
				teeth = maxf(teeth,721.0-4.6*absf(across-34.0)-2.90*absf(along-619.0))
			else:
				teeth = 906.0-4.9*absf(across-145.0)-2.32*absf(along-810.0)
				teeth = maxf(teeth,840.0-2.9*absf(across-123.0-0.27*(p-865.0))-1.79*absf(along-865.0))
				teeth = maxf(teeth,803.0-3.9*absf(across-87.0+0.18*(p-852.0))-2.9*absf(along-852.0))
				teeth = maxf(teeth,733.0-4.2*absf(across-56.0-0.48*(p-790.0))-2.7*absf(along-790.0))
				teeth = maxf(teeth,698.0-3.6*absf(across-43.0)-2.4*absf(along-878.0))
				teeth = maxf(teeth,599.0-4.0*absf(across-13.0)-2.0*absf(along-908.0))
				teeth = maxf(teeth,693.0-5.2*absf(across-35.0+0.26*(p-629.0))-2.4*absf(along-629.0))
			# Two inclined benches on the faces. Taper the shelves into
			# the valley and leave some of the ribs standing proud.
			var bed := along+9.0*cut+2.5*grain+(28.0 if u < 0.0 else -27.0)
			var tilt := 0.85*(side-200.0)+8.0*cut+4.0*grain+4.3*sin(u*0.12+v*0.068)+1.9*cos(u*0.14-v*0.12)
			var upper := 659.0+tilt+0.29*(v-650.0)+(7.0 if u < 0.0 else -18.0)-2.7*maxf(0.0,absf(bed-655.0-0.4*q)-21.0)
			var lower := 630.0+tilt+0.14*(v-556.0)-2.4*maxf(0.0,absf(bed-565.0-0.29*q)-19.0)
			var benches := maxf(minf(upper,642.0+3.7*(q+36.0)),minf(lower,594.0+3.4*(q+50.0)))-2.0*maxf(0.0,q-99.0)
			var face := maxf(teeth+0.61*stone,benches)
			foot = lerpf(foot,maxf(face,foot-154.0),relief)
		h = maxf(h,foot)

		# Grade only the landing centre. Wind scours the lip unevenly and
		# leaves a little roll on each side of the wheel line.
		var rough := smoothstep(22.0,78.0,side)
		var roll := rough*(2.1*sin(u*0.053+v*0.031)+3.2*cut+1.5*grain+0.00029*u*u)
		var lip := v-298.0+rough*(0.19*u+14.0*cut+4.5*grain)
		var top := 705.0+roll-11.5*smoothstep(0.0,40.0,lip)
		var drop := smoothstep(20.0,300.0,lip)
		var shelf := 1.0-smoothstep(92.0,234.0,wall)*smoothstep(296.0,461.0,v)
		var plain := (1.0-drop)*shelf
		h = lerpf(h,top,plain)
		var turf := maxf(plain,0.72*(1.0-smoothstep(95.0,350.0,h))*foothill)
		return Vector2(lerpf(s.x,SEA_Y+h,blend),lerpf(s.y,turf,blend))

	## Hidden Lake. Heights above sea, distances from the western spillway.
	## Match hidden_lake() in land_field.h, including the dry vertical face.
	func _hidden_lake(x: float, z: float, s: Vector2) -> Vector2:
		var u := x-9610.0
		var v := z-4370.0
		var blend := smoothstep(-330.0,-105.0,u)*(1.0-smoothstep(872.0,1160.0,u))*(1.0-smoothstep(478.0,743.0,absf(v)))
		if blend <= 0.0: return s
		# A tongue of turf wraps back toward the pilot beyond the near cliff.
		var pos := clampf(v,-208.0,210.0)
		var edge := smoothstep(11.0,45.0,absf(pos))*(0.41*pos+0.00145*pos*pos+5.0*sin(0.073*pos)+2.0*sin(0.19*pos))-282.0*smoothstep(210.0,423.0,v)+155.0*smoothstep(204.0,430.0,-v)
		var face := edge-u
		var drop := smoothstep(0.0,16.0+165.0*smoothstep(174.0,348.0,absf(v)),face)
		# Keep the shoreline inset from the escarpment except at the notch.
		var a := u-308.0-0.12*v
		var b := (v+18.0)*1.13
		var radius := sqrt(a*a+b*b)
		var bay := 9.0*sin(v*0.043)+7.8*cos(u*0.038)+4.5*sin((u+v)*0.077)+1.5*cos(v*0.19)
		var lake := maxf(radius-270.0+bay,face+19.5+4.5*sin(0.08*v))
		var neck := smoothstep(0.0,80.0,u)
		var stream := absf(v+neck*9.0)-(7.8+neck*(19.0+2.0*sin(u*0.13)))+maxf(0.0,u-90.0)
		var basin := smoothstep(-9.0,9.0,stream-lake)
		var margin := lerpf(stream,lake,basin)-4.5*basin*(1.0-basin)
		var ix := u-320.0
		var iz := (v+20.0)*1.36
		var isle := 72.0-sqrt(ix*ix+iz*iz)+2.4*sin(u*0.19)+1.8*cos(v*0.22+u*0.07)
		var bank := maxf(margin,isle)
		var width := lerpf(7.8+19.0*neck,264.0,basin)
		# Grass runs down the shoulder to a short stony foreshore.
		var roll := 4.6*sin(u*0.034+v*0.014)+2.4*cos(v*0.076-u*0.018)+1.1*sin(v*0.107+u*0.076)
		var lawn := smoothstep(178.0,419.0,v)
		var rise := maxf(0.0,bank)*0.075+6.0+roll*0.78
		var shoulder := 592.0+0.145*(u-115.0)+0.23*(v-438.0)+roll*0.74
		var turf := lerpf(500.0+rise,shoulder,lawn)
		var strip := (1.0-smoothstep(168.0,254.0,absf(u-320.0)))*(1.0-smoothstep(24.0,79.0,absf(v-430.0)))
		var ramp := lerpf(turf,601.15+0.016*(u-305.0),strip)
		# Broad rounded granite shoulders frame the north and east shore.
		var rim := maxf(smoothstep(84.0,290.0,-v),smoothstep(408.0,598.0,u)*(1.0-smoothstep(94.0,308.0,v)))
		var domes := (58.0+23.0*sin(0.021*u+0.006*v)+13.0*cos(0.021*v-0.013*u)+5.5*sin(0.062*u-0.015*v))*smoothstep(75.0,440.0,u)
		var spur := smoothstep(0.0,95.0,margin)*rim*(domes+0.035*margin)
		var top := 500.0+smoothstep(0.0,4.5,bank)*0.85+smoothstep(0.0,42.0,bank)*(ramp-500.0)+spur
		var mound := 500.0+0.95*smoothstep(0.0,3.2,isle)+smoothstep(0.0,65.0,isle)*(12.0+0.33*roll)
		var upper := lerpf(top,mound,smoothstep(-33.0,-12.0,isle))-1.85*smoothstep(0.0,5.0,-bank)
		# A short pool connects to the old river branch. Leave its grade intact downstream.
		var pool := sqrt((u+31.0)*(u+31.0)+v*v)-24.0
		var run := absf(v-0.15*minf(0.0,u+31.0))+maxf(0.0,u+42.0)-16.0
		var shore := minf(pool,run)
		var weight := (1.0-smoothstep(62.0,142.0,absf(v)))*smoothstep(-174.0,-74.0,u)
		var lower := 325.0+3.4*smoothstep(-6.0,6.0,shore)+0.26*maxf(0.0,shore)
		var amount := blend*lerpf(1.0,weight,drop)
		if amount <= 0.0: return s
		var height_here := lerpf(upper,lower,drop)
		s.x = lerpf(s.x,height_here-40.0,amount)
		var stone := maxf(drop,rim*smoothstep(12.0,98.0,margin)*smoothstep(20.0,220.0,u))
		s.y = lerpf(s.y,0.98-0.79*stone,amount)
		if amount > 0.5:
			if drop < 0.01:
				last_river_w = width
				last_river_r = maxf(0.0,bank+width)
				last_river_y = 460.0
				last_river_flow = Vector2(-3.2*(1.0-basin),0.0)
			elif drop > 0.985:
				last_river_w = 24.0
				last_river_r = maxf(0.0,shore+24.0)
				last_river_y = 287.0
				last_river_flow = Vector2(-2.0,-0.3)
			else:
				last_river_r = 40.0
				last_river_w = 0.0
				last_river_y = height_here-40.0
				last_river_flow = Vector2.ZERO
			last_river = last_river_r-last_river_w
		return s

	## Hanging Garden shelf. Keep the native sampler in land_field.h in sync.
	func _garden(x: float, z: float, s: Vector2) -> Vector2:
		# Map frame: u points over the lip, v along the meadow toward the divide.
		var u := -0.28*(x-9620.0)-0.96*(z-2410.0)
		var v := -0.96*(x-9620.0)+0.28*(z-2410.0)
		var blend := smoothstep(-438.0,-236.0,u)*(1.0-smoothstep(95.0,246.0,u))*(1.0-smoothstep(158.0,362.0,absf(v)))
		if (blend <= 0.0): return s
		# Sheared steps break up the edge, leaving a straight sill across the water.
		var rough := smoothstep(5.0,29.0,absf(v))
		var edge := rough*(0.44*v-0.0016*v*v+4.2*sin(v*0.079)+1.4*sin(v*0.37)+0.51*sin(v*0.81))
		var face := u-edge
		var rounded := face*lerpf(1.0,smoothstep(-2.0,10.0,face),rough)
		var drop := smoothstep(0.0,12.0+rough*(7.0+3.0*sin(v*0.24)),rounded)
		# Shallow tarn, then a crooked runnel that goes quiet at the sill.
		var a := (u+89.0)*1.05
		var b := (v-71.0)*0.91
		var lake := sqrt(a*a+b*b)+1.65*sin(v*0.17)+2.1*cos(u*0.21)+0.83*sin((u+v)*0.37)-41.0
		var run := clampf(-u/64.0,0.0,1.0)
		var bend := smoothstep(0.0,1.0,run)*48.0+sin(run*12.56)*6.2*sin(run*3.14159)
		var w := 3.6+1.2*sin(run*14.0)+1.8*run+2.6*smoothstep(0.0,0.26,run)
		var dv := (v-bend)/(1.0+0.33*sin(run*3.14159))
		var tail := maxf(-64.0-u,0.0)
		var channel := sqrt(dv*dv+tail*tail)-w
		var tarn := smoothstep(-4.0,4.0,channel-lake)
		var bank := lerpf(channel,lake,tarn)-2.0*tarn*(1.0-tarn)
		var width := lerpf(w,47.0,tarn)
		var level := 518.0+2.0*smoothstep(0.0,0.77,run)
		var wave := 1.55*sin(u*0.048+v*0.021)+0.95*cos(v*0.094-u*0.027)+0.26*sin(v*0.23+u*0.13)
		var strip := (1.0-smoothstep(16.0,39.0,absf(u+157.0)))*(1.0-smoothstep(86.0,125.0,absf(v+42.0)))
		var roll := 3.25+wave+0.00039*u*u+0.00023*v*v
		var top := level+smoothstep(0.0,4.0,bank)*0.43+smoothstep(1.0,33.0,bank)*roll-1.68*smoothstep(0.0,3.4,-bank)
		var flat := lerpf(top,532.0-0.027*v,strip)
		# Blend only the hollows below the lip into the natural branch. The
		# waterfall itself is a separate moving sheet spanning the dry face.
		var pool_v := maxf(0.0,v)
		var pool_u := 26.0+0.56*pool_v+0.0013*pool_v*pool_v
		var across := u-pool_u
		var behind := minf(v,0.0)
		var dist := sqrt(across*across+behind*behind)
		var radius := 18.7+2.1*sin(v*0.13)
		var pool_level := 368.0-2.0*smoothstep(0.0,155.0,pool_v)
		var soil := pool_level-1.55+2.88*smoothstep(-4.5,4.5,dist-radius)+0.19*maxf(dist-radius-3.0,0.0)
		var lower := (1.0-smoothstep(62.0,170.0,absf(v)))*(1.0-smoothstep(42.0,113.0,dist))
		var amount := blend*lerpf(1.0,lower,drop)
		if (amount <= 0.0): return s
		var local_y := lerpf(flat,soil,drop)
		s.x = lerpf(s.x,local_y-40.0,amount)
		var grove := smoothstep(34.0,58.0,bank)*(1.0-strip)
		s.y = lerpf(s.y,lerpf(0.97-0.67*grove,0.19,drop),amount)
		if amount > 0.5:
			if drop < 0.01:
				last_river_r = maxf(0.0,bank+width)
				last_river_w = width
				last_river_y = level-40.0
				last_river_flow = Vector2(-0.84*(1.0-tarn),-2.88*(1.0-tarn))
			elif drop > 0.96:
				last_river_r = dist
				last_river_w = radius
				last_river_y = pool_level-40.0
				last_river_flow = Vector2(-2.5,-0.55)
			else:
				last_river_r = 32.0
				last_river_w = 0.0
				last_river_y = local_y-40.0
				last_river_flow = Vector2.ZERO
			last_river = last_river_r-last_river_w
		return s

	## The river's channel at a point whose land (after the carve) is `h`
	## (world), from what `_broad` left in last_river_*: by the river the land
	## is raised to the banks' top where a hollow dips under it, then the
	## channel cut: soft banks down to the water, the bed under it. Where the
	## land still falls away under the water (a lake, the coast) the river
	## goes (its half-width to 0), so it ends plainly. Sets `last_river`.
	func _river(h: float) -> float:
		var w := last_river_w
		var s := absf(last_river_r)
		var water := last_river_y
		var top := _river_top
		var drop := top-water
		var core := w+_river_bank
		if s > core+RIVER_RAMP+RIVER_PLAIN.y*RIVER_PLAIN_SPREAD:
			last_river = s-w
			return h
		# The bank raised through a hollow (not at the coast, where the sea takes it).
		var raise := (1.0-smoothstep(core,core+RIVER_RAMP,s))*smoothstep(0.5,3.0,water-SEA_Y)*_river_k
		if h < top and raise > 0.0: h = lerpf(h,top,raise)
		# Land standing over the banks' top by the river (where the valley cuts
		# little, near the coast) is eased down to it, a flood plain; where it
		# stands higher than RIVER_PLAIN the river ends.
		var over := h-top
		if over > 0.0:
			var plain := (1.0-smoothstep(core,core+RIVER_RAMP+over*RIVER_PLAIN_SPREAD,s))*_river_k*(1.0-smoothstep(RIVER_PLAIN.x,RIVER_PLAIN.y,over))*(1.0-smoothstep(0.0,0.15,last_mountain))*(1.0-smoothstep(0.55,0.95,last_inland))
			h -= over*plain
		# Where the land is still under the water, or over the plain, no river.
		var banked := smoothstep(water-2.5,water-0.4,h)*(1.0-smoothstep(RIVER_PLAIN.x*0.6,RIVER_PLAIN.x,h-top))
		w *= banked
		last_river_w = w
		last_river = s-w
		if w <= 0.0: return h
		core = w+_river_bank
		# The cut: the bed under the water, soft banks up to the floor and on
		# up (steeper) where higher land stands by the river.
		var cut: float
		if s < w:
			# At a mouth the bed is deeper and flatter across (the sea fills it).
			var u := s/w
			# (Never under RIVER_MOUTH_FLOOR below the sea; and the mouth's extra
			# depth eased out with the river's strength, which takes its width
			# to nothing where it runs out onto the coast's flats, so it shoals
			# with it: held full, it ended in a sill.)
			var bed := _river_bed
			if river_floor > 0.0:
				bed = minf(bed,water-SEA_Y+RIVER_MOUTH_FLOOR)
				bed = RIVER_BED+maxf(bed-RIVER_BED,0.0)*clampf(_river_k,0.0,1.0)
			cut = water-bed*(1.0-pow(u,2.0+2.0*_river_mouth))
		elif s < core:
			var u := (s-w)/_river_bank
			cut = water+drop*u*u*(3.0-2.0*u)
		else:
			var o := s-core
			cut = water+drop+o*(1.0+o*0.04+GORGE_CUT*_river_gorge)
		# A coarse chunk's grid can't hold the channel: it fades out there (the
		# ground shader still draws the water, per pixel).
		var keep := 1.0
		if detail > 1.0: keep = smoothstep(2.5,4.5,(core*2.0)/detail)
		# (At a mouth the cut holds to the river's end, not faded with `banked`:
		# faded, the bed rose from the floor before the channel ran out, and
		# the rise closed a pocket. RIVER_MOUTH_FLOOR.)
		var hold := banked
		if river_floor > 0.0: hold = lerpf(banked,1.0,_river_mouth*minf(river_mouth,1.0)*minf(river_floor,1.0))
		if cut < h: h -= (h-cut)*keep*hold
		return h

	## How far (m) (x, z) lies past the edge line `e` (centre x, z, half side,
	## corner radius): a rounded square's signed distance, negative inside.
	static func edge_off(e: Vector4, x: float, z: float) -> float:
		var dx := absf(x-e.x)-(e.z-e.w)
		var dz := absf(z-e.y)-(e.z-e.w)
		var ox := maxf(dx,0.0)
		var oz := maxf(dz,0.0)
		return sqrt(ox*ox+oz*oz)+minf(maxf(dx,dz),0.0)-e.w

	## How far (m) the world's edge sinks the continent at (x, z): nothing until
	## r_coast_ramp short of the (wobbled) edge line, the full depth from there on.
	func _coast_sink(x: float, z: float) -> float:
		var off := edge_off(_coast_edge,x,z)
		if off+r_coast_wobble*2.0+r_coast_ramp <= 0.0: return 0.0
		var t := clampf(1.0+(off+_coast.get_noise_2d(x,z)*r_coast_wobble*2.0)/r_coast_ramp,0.0,1.0)
		return r_coast_depth*t*t

	## The placed valleys' land at (x, z): (its height, m over the sea; how far
	## outside the nearest floor, m, 0 on one). Off a floor the land climbs
	## r_vale_slope a metre, eased in over r_vale_ease m, so a floor runs into
	## its sides with no step; the floor's own height runs along its line, so
	## the valley slopes. Lines meet smoothly (VALE_JOIN m). The point is first
	## moved by the valleys' warp noise (r_vale_warp m), so no line is ruled.
	func _vale(x: float, z: float) -> Vector2:
		var px := x
		var pz := z
		if r_vale_warp > 0.0:
			px = x+_valley_warp.get_noise_2d(x,z)*r_vale_warp
			pz = z+_valley_warp.get_noise_2d(x-4111.0,z+2027.0)*r_vale_warp
		var best := INF
		var best_s := INF
		var best_rock := 0.0
		var near := INF
		# At a confluence the nearer centreline may belong to a narrower
		# arm. Use the outer envelope of the banks so the cuts meet.
		var braid := r_vale_shore > 0.0 and not r_vale_widths.is_empty() and x>5130.0 and x<6700.0 and z>5960.0 and z<7360.0
		_vale_r = INF
		_vale_width = r_vale_river
		_vale_busy = 0.0
		_vale_gorge = 0.0
		_vale_lift = 0.0
		# The walls' line broken (`r_vale_relief`): pushed out in buttresses, cut
		# back in sharp gullies (a ridged noise turned over), read once, and only
		# where a wall's foot is near enough for it to matter.
		var relief := 0.0
		var relief_read := r_vale_relief <= 0.0
		var swing := 0.0
		var swing_read := false
		var n := r_vale.size()/VALE_ROW
		_vale_line = 0
		_vale_way = 0.0
		var line := -1
		# Each line's land is read off its nearest stretch: the segments
		# weighted by how near they pass (VALE_BLEND), not the lowest of them.
		# (The lowest stood every point on the floor of the farthest segment
		# end within its half-width downstream: the floor, and the river on
		# it, in flat terraces with a drop between, one a segment.)
		var la := 1
		while la < n:
			line += 1
			var lb := la
			while lb < n and not r_vale[lb*VALE_ROW+4] > 0.5: lb += 1
			# The line's segments are rows la..lb-1 (each from the row before it).
			var line_near := INF
			# (And the gorge share where the line passes nearest: in a gorge
			# every segment of it weighs as a gorge's does, below.)
			var line_g := 0.0
			for i in range(la,lb):
				var q := i*VALE_ROW
				var p := q-VALE_ROW
				var ax := float(r_vale[p])
				var az := float(r_vale[p+1])
				var ex := float(r_vale[q])-ax
				var ez := float(r_vale[q+1])-az
				var t := clampf(((px-ax)*ex+(pz-az)*ez)/maxf(ex*ex+ez*ez,1e-6),0.0,1.0)
				var dx := px-(ax+ex*t)
				var dz := pz-(az+ez*t)
				var dn := sqrt(dx*dx+dz*dz)
				if dn < line_near:
					line_near = dn
					line_g = clampf(maxf(lerpf(float(r_vale[p+5]),float(r_vale[q+5]),t),lerpf(float(r_vale[p+6]),float(r_vale[q+6]),t))-1.0,0.0,1.0)
			var sum_w := 0.0
			var sum_v := 0.0
			var sum_l := 0.0
			var sum_rock := 0.0
			# (The line's own nearest: its way there and the distance off it, for its falls.)
			var line_dc := INF
			var line_way := 0.0
			var line_r := 0.0
			for i in range(la,lb):
				var q := i*VALE_ROW
				var p := q-VALE_ROW
				var ax := float(r_vale[p])
				var az := float(r_vale[p+1])
				var ex := float(r_vale[q])-ax
				var ez := float(r_vale[q+1])-az
				var t_raw := ((px-ax)*ex+(pz-az)*ez)/maxf(ex*ex+ez*ez,1e-6)
				var t := clampf(t_raw,0.0,1.0)
				var dx := px-(ax+ex*t)
				var dz := pz-(az+ez*t)
				var dc := sqrt(dx*dx+dz*dz)
				var left := ex*dz-ez*dx >= 0.0
				var busy := lerpf(float(r_vale[p+8]),float(r_vale[q+8]),t)
				if dc < line_dc:
					line_dc = dc
					line_way = lerpf(float(r_vale[p+7]),float(r_vale[q+7]),t)
					line_r = dc
				var edge := dc
				if braid: edge -= lerpf(r_vale_widths[i-1],r_vale_widths[i],t)
				if edge < near:
					near = edge
					var el := maxf(sqrt(ex*ex+ez*ez),1e-6)
					_vale_dir = Vector2(ex/el,ez/el)
					_vale_r = dc if left else -dc
					if not r_vale_widths.is_empty(): _vale_width = lerpf(r_vale_widths[i-1],r_vale_widths[i],t)
					_vale_busy = busy
					_vale_line = line
					_vale_way = lerpf(float(r_vale[p+7]),float(r_vale[q+7]),t)
					_vale_gorge = clampf(maxf(lerpf(float(r_vale[p+5]),float(r_vale[q+5]),t),lerpf(float(r_vale[p+6]),float(r_vale[q+6]),t))-1.0,0.0,1.0)
				var half := lerpf(float(r_vale[p+3]),float(r_vale[q+3]),t)
				var wall := lerpf(float(r_vale[p+5]),float(r_vale[q+5]),t) if left else lerpf(float(r_vale[p+6]),float(r_vale[q+6]),t)
				if busy > 0.0:
					# A spur: this side's wall reaching into the floor, every
					# VALE_SPUR_EVERY m of the line, the two sides turn about.
					var c := 0.5+0.5*cos(TAU*(lerpf(float(r_vale[p+7]),float(r_vale[q+7]),t)/VALE_SPUR_EVERY+(0.5 if left else 0.0)))
					var lobe := c*c*c*c*busy
					half *= 1.0-lobe
					wall = maxf(wall,minf(lobe*2.0,1.0))
				var s := maxf(dc-half,0.0)
				if s < best_s: best_s = s
				var off := dc-line_near
				if off >= VALE_BLEND*5.0: continue
				if wall > 0.0 and not relief_read and dc-half > -r_vale_relief and dc-half < VALE_WALL_RUN*2.0+r_vale_relief:
					relief = -r_vale_relief*_ridges.get_noise_2d(x*8.0+311.0,z*8.0-907.0)
					relief_read = true
				# (A gorge's wall: taller, steeper, its relief calmer.)
				var g := clampf(wall-1.0,0.0,1.0)
				var run := VALE_WALL_RUN*(1.0-GORGE_RUN*g)
				if g > 0.0 and swing_read == false:
					# (Its rim not one level: its height swings GORGE_SWING along it, read once.)
					swing = GORGE_SWING*_hills.get_noise_2d(x*1.5+1733.0,z*1.5-2911.0)
					swing_read = true
				var tall := minf(wall,1.0)+GORGE_TALL*g*(1.0+swing)
				var sw := dc-half+relief*(1.0-GORGE_CALM*g) if wall > 0.0 else s
				var wt := exp(-off/VALE_BLEND)*(1.0-smoothstep(VALE_BLEND*3.0,VALE_BLEND*5.0,off))
				var gb := minf(maxf(g,line_g)*3.0,1.0)*(1.0-smoothstep(GORGE_NEAR.x,GORGE_NEAR.y,line_near))
				if gb > 0.0:
					# A gorge's slot is narrower than the blend: a segment weighs
					# little past its own ends (GORGE_END m), or the walls of its
					# stretches up and down the line stand in the slot.
					# (And its blend narrower: GORGE_BLEND.)
					var past := maxf(maxf(-t_raw,t_raw-1.0),0.0)*sqrt(ex*ex+ez*ez)
					wt *= lerpf(1.0,exp(-past/GORGE_END),gb)*exp(-off*(1.0/(VALE_BLEND*(1.0-GORGE_BLEND*gb))-1.0/VALE_BLEND))
				sum_w += wt
				var lift := r_vale_slope*s*s/(s+r_vale_ease)
				sum_v += wt*(lerpf(float(r_vale[p+2]),float(r_vale[q+2]),t)+lift+tall*r_vale_wall*smoothstep(0.0,run,sw))
				sum_l += wt*lift
				sum_rock += wt*minf(wall,1.0)*smoothstep(0.0,run*0.3,sw)*(1.0-smoothstep(run,run*2.0,sw))
			la = lb+1
			if sum_w <= 0.0: continue
			# A line ends: fold it into the rest.
			var cur := sum_v/sum_w
			var cur_rock := sum_rock/sum_w
			var cur_l := sum_l/sum_w
			# Its falls: the land by it lifted behind and let down in front, so
			# the line's fall over that run drops at once.
			if not r_vale_falls.is_empty(): cur += _vale_fall(line,line_way,line_r)
			if best == INF:
				best = cur
				best_rock = cur_rock
				_vale_lift = cur_l
			else:
				var m := clampf(0.5+0.5*(best-cur)/VALE_JOIN,0.0,1.0)
				best = lerpf(best,cur,m)-VALE_JOIN*m*(1.0-m)
				best_rock = lerpf(best_rock,cur_rock,m)
				_vale_lift = lerpf(_vale_lift,cur_l,m)
		# The wedges: each a tongue of land rising from its tail along its line
		# to its tip, cliffs down its sides and off the tip.
		var wedge := 0.0
		for w in r_vale_wedge.size()/6:
			var o := w*6
			var tx := float(r_vale_wedge[o])
			var tz := float(r_vale_wedge[o+1])
			var wx := float(r_vale_wedge[o+2])-tx
			var wz := float(r_vale_wedge[o+3])-tz
			var length := maxf(sqrt(wx*wx+wz*wz),1.0)
			wx /= length
			wz /= length
			var along := (px-tx)*wx+(pz-tz)*wz
			if along <= 0.0 or along >= length+VALE_WEDGE_EDGE+(VALE_WEDGE_APRON if r_vale_talus > 0.0 else 0.0): continue
			var a := minf(along/length,1.0)
			var wide := float(r_vale_wedge[o+5])*(0.2+0.8*a)
			var across := absf((px-tx)*wz-(pz-tz)*wx)
			# Its cliffs' line broken as a wall's is (buttresses, gullies).
			var rl := 0.0
			if r_vale_relief > 0.0: rl = -r_vale_relief*0.8*_ridges.get_noise_2d(x*3.5-2210.0,z*3.5+1450.0)
			var side := 1.0-smoothstep(wide+rl,wide+rl+VALE_WEDGE_EDGE,across)
			var bow := 1.0-smoothstep(0.0,VALE_WEDGE_EDGE,along-length+rl)
			var top := a*a*(3.0-2.0*a)
			var on := side*bow
			wedge += float(r_vale_wedge[o+4])*top*on
			if r_vale_talus > 0.0:
				# Scree heaped at the cliffs' foot, in fans.
				var out := maxf(across-wide-rl,along-length+rl)-VALE_WEDGE_EDGE*0.5
				var fan := 0.35+0.65*smoothstep(-0.3,0.4,_tint.get_noise_2d(x*0.6+77.0,z*0.6-191.0))
				var fall := 1.0-smoothstep(-VALE_WEDGE_EDGE*0.5,VALE_WEDGE_APRON*fan,out)
				wedge += minf(r_vale_talus,float(r_vale_wedge[o+4])*0.3)*top*fan*fall*fall*(1.0-on)
			best_rock = maxf(best_rock,4.0*on*(1.0-on)*smoothstep(0.1,0.4,top))
		_vale_rock = best_rock
		_vale_wedge = wedge
		return Vector2(best,best_s)

	## How much of hill country (`r_vale_hills`) a point takes, 0..1: none up
	## the rim (its climb's share `rim_p`, HILLS_RIM) nor by `r_vale_hills_keep`.
	func _hills_k(x: float, z: float, rim_p: float) -> float:
		var k := minf(r_vale_hills,1.0)*(1.0-smoothstep(HILLS_RIM.x,HILLS_RIM.y,rim_p))
		for o in range(0,r_vale_hills_keep.size()-3,4):
			if k <= 0.0: break
			var dx := x-float(r_vale_hills_keep[o])
			var dz := z-float(r_vale_hills_keep[o+1])
			var r_out := float(r_vale_hills_keep[o+3])
			if absf(dx) >= r_out or absf(dz) >= r_out: continue
			k *= smoothstep(float(r_vale_hills_keep[o+2]),r_out,sqrt(dx*dx+dz*dz))
		return k

	## Hill country's roll (m) at a point whose land stands `vx` m over the sea
	## (after the last `_vale`): long swells and, every so often, a round hill;
	## none on a river and its banks, a lake's shore, a gorge, the wedge or
	## among the fins, more toward a valley's sides.
	func _hills_roll(x: float, z: float, vx: float) -> float:
		var ar := absf(_vale_r)
		var w := smoothstep(_vale_width+20.0,_vale_width+100.0,ar)*smoothstep(2.0,12.0,vx)*(1.0-_vale_gorge)*(1.0-smoothstep(0.0,10.0,_vale_wedge))
		if w <= 0.0: return 0.0
		for fb in _fin_box.size()/4:
			var o := fb*4
			var d := minf(minf(x-_fin_box[o],_fin_box[o+2]-x),minf(z-_fin_box[o+1],_fin_box[o+3]-z))
			if d > -HILLS_FIN_CLEAR: w *= smoothstep(0.0,HILLS_FIN_CLEAR,-d)
		if w <= 0.0: return 0.0
		var side := 0.75+0.25*smoothstep(100.0,400.0,ar)
		var n1 := _valley_wide.get_noise_2d(x*1.8+3137.0,z*1.8-911.0)
		var n2 := _valley_wide.get_noise_2d(x*3.3-1777.0,z*3.3+2459.0)
		var n3 := _valley_wide.get_noise_2d(x*1.2+619.0,z*1.2+4219.0)
		var n4 := _valley_wide.get_noise_2d(x*5.1+2203.0,z*5.1-3301.0)
		var r := 34.0*n1+22.0*n2+8.0*n4+12.0+60.0*smoothstep(0.15,0.7,n3)
		# (Its hollows only where the land has room over the water: no new ponds.)
		if r < 0.0: r *= smoothstep(6.0,40.0,vx)
		return w*side*r

	## The falls' shift (m) on line `line`'s land at a point `way` m along it
	## and `off` m off it (`r_vale_falls`).
	func _vale_fall(line: int, way: float, off: float) -> float:
		var shift := 0.0
		for i in r_vale_falls.size()/VALE_FALL_ROW:
			var o := i*VALE_FALL_ROW
			if int(r_vale_falls[o]) != line: continue
			var d := way-float(r_vale_falls[o+1])
			var back := float(r_vale_falls[o+3])
			var front := float(r_vale_falls[o+4])
			if d <= -back or d >= front: continue
			var u := (d+back)/(back+front)
			var face := smoothstep(-FALL_FACE*0.5,FALL_FACE*0.5,d)
			shift += float(r_vale_falls[o+2])*(u-face)*(1.0-smoothstep(FALL_SIDE.x,FALL_SIDE.y,off))
		return shift

	## Each fin's world box and heading, from its row.
	func _fin_boxes() -> void:
		_fin_box = PackedFloat32Array()
		_fin_cs = PackedFloat32Array()
		for i in r_vale_fins.size()/VALE_FIN_ROW:
			var o := i*VALE_FIN_ROW
			var hd := deg_to_rad(float(r_vale_fins[o+2]))
			var ca := cos(hd)
			var sa := sin(hd)
			_fin_cs.append_array([ca,sa])
			var tall := float(r_vale_fins[o+6])
			var wide := float(r_vale_fins[o+4])*0.5
			var ax := absf(float(r_vale_fins[o+7]))+wide*(FIN_BACK if float(r_vale_fins[o+8]) != 0.0 else 1.0)+wide*FIN_WOBBLE*2.0+FIN_APRON.x+FIN_APRON.y*tall+4.0
			var az := float(r_vale_fins[o+3])*0.5
			var ex := absf(ax*ca)+absf(az*sa)
			var ez := absf(ax*sa)+absf(az*ca)
			var cx := float(r_vale_fins[o])
			var cz := float(r_vale_fins[o+1])
			_fin_box.append_array([cx-ex,cz-ez,cx+ex,cz+ez])

	## The fins' rise at world (x, z) (m, the tallest there), and `_fin_rock`.
	func _fins(x: float, z: float) -> float:
		var up := 0.0
		_fin_rock = 0.0
		_fin_dig = 0.0
		for i in _fin_box.size()/4:
			var b := i*4
			if x < _fin_box[b] or x > _fin_box[b+2] or z < _fin_box[b+1] or z > _fin_box[b+3]: continue
			var ca := float(_fin_cs[i*2])
			var sa := float(_fin_cs[i*2+1])
			var dx := x-float(r_vale_fins[i*VALE_FIN_ROW])
			var dz := z-float(r_vale_fins[i*VALE_FIN_ROW+1])
			var f := _fin(i,x,z,dx*ca+dz*sa,dz*ca-dx*sa)
			if f > up: up = f
		return up

	## Fin `i`'s rise at local (lx across, lz along; south +) for world (x, z): the
	## fin ridge's section (scripts/pieces/fin_ridge.gd `ridge_height`) at the
	## row's sizes, a notch cut in its crest, boulders under its sheer faces.
	func _fin(i: int, x: float, z: float, lx: float, lz: float) -> float:
		var o := i*VALE_FIN_ROW
		var half_l := float(r_vale_fins[o+3])*0.5
		var t := lz/half_l
		if absf(t) >= 1.0: return 0.0
		var tall := float(r_vale_fins[o+6])
		var width := float(r_vale_fins[o+4])
		# The crest: a long hump, a little uneven along its length.
		var top := tall*(0.5+0.5*cos(PI*t))*(1.0+0.1*sin(lz*0.021+float(i)*1.7)+0.05*sin(lz*0.057+float(i)*2.3))
		var na := float(r_vale_fins[o+9])
		# How far in the notch the point is (1 on its floor, 0 clear of it).
		var inn := 0.0
		if na < 1.5:
			var nw := float(r_vale_fins[o+10])
			var ramp := maxf(top*0.4,8.0)
			var mid := na*half_l
			if absf(lz-mid) < nw*(1.0+FIN_NOTCH_WIDE+FIN_NOTCH_SHIFT)+ramp:
				# Its middle and half-width wander at the world point (its ends
				# curve in plan), its ramps break into ledges, its floor rolls.
				var shift := FIN_NOTCH_SHIFT*nw*_hills.get_noise_2d(x*5.0+1301.0,z*5.0-977.0)
				var half := nw*(1.0+FIN_NOTCH_WIDE*_hills.get_noise_2d(x*5.0-2311.0,z*5.0+1663.0))
				var u := clampf((absf(lz-mid-shift)-half)/ramp,0.0,1.0)
				var uj := clampf(u+FIN_NOTCH_JITTER*4.0*u*(1.0-u)*_hills.get_noise_2d(x*9.0-1201.0,z*9.0+541.0),0.0,1.0)
				u = lerpf(u,_stair(uj,FIN_NOTCH_STEPS,FIN_NOTCH_TREAD),FIN_NOTCH_STAIR)
				inn = 1.0-u*u*(3.0-2.0*u)
				if inn > 0.0:
					var fl := clampf(float(r_vale_fins[o+11])*(1.0+FIN_NOTCH_ROLL*_hills.get_noise_2d(x*7.0+733.0,z*7.0+2903.0)),0.0,1.0)
					top *= 1.0-(1.0-fl)*inn
		if top <= 0.05: return 0.0
		var full := clampf(top/tall,0.0,1.0)
		var bend := float(r_vale_fins[o+7])
		var spine := bend*sin(PI*t)
		var slope := bend*PI*cos(PI*t)/half_l
		var off := lx-spine
		var side := 1.0 if off >= 0.0 else -1.0
		var d := absf(off)/sqrt(1.0+slope*slope)
		d += FIN_WOBBLE*width*(sin(lz*0.047+side*1.3)+0.6*sin(lz*0.121+side*2.9)+0.3*sin(lz*0.29))*sqrt(full)
		# In the notch the lip wanders in plan.
		if inn > 0.0: d += inn*FIN_NOTCH_WANDER*_hills.get_noise_2d(x*4.0-1777.0,z*4.0+389.0)
		var half_top := float(r_vale_fins[o+5])*0.5*(0.55+0.45*sqrt(full))
		var half_base := maxf(width*0.5*(0.3+0.7*sqrt(full)),half_top+2.0)
		if d <= half_top: return top+FIN_CROWN*tall*full*(1.0-pow(d/half_top,2.0))
		var s := d-half_top
		var face := float(r_vale_fins[o+8])
		if face != 0.0 and signf(face) != side:
			# The back: a grass ramp, its shoulder rounded.
			var ub := clampf(s/maxf((half_base-half_top)*FIN_BACK,1.0),0.0,1.0)
			return top*(1.0-ub*ub*(3.0-2.0*ub))
		var lip := lerpf(maxf(FIN_FACE*top,1.5),maxf(FIN_NOTCH_LIP*top,1.5),inn)
		# A waterfall on this side: the face sheer to the floor (no scree) by it,
		# a plunge pool dug at its foot.
		var talus := FIN_TALUS
		var bite := 0.0
		var fa := float(r_vale_fins[o+12])
		if fa < 1.5 and side == float(r_vale_fins[o+14]):
			var along := absf(lz-fa*half_l)
			bite = 1.0-smoothstep(float(r_vale_fins[o+13]),float(r_vale_fins[o+13])+FIN_BITE_EDGE,along)
			talus *= 1.0-bite
			var pr := float(r_vale_fins[o+15])
			var pd := (s-lip-pr)/pr
			var pa := along/pr
			var q := pd*pd+pa*pa
			if q < 1.0: _fin_dig = minf(_fin_dig,-FIN_POOL_DEEP*(1.0-q)*(1.0-q))
		if s <= lip:
			# The lip a little rounded, then sheer.
			var k := s/lip
			var rock := smoothstep(0.2,0.6,k)
			if inn > 0.0:
				# In the notch the wall breaks into treads, grass on them.
				var kk := k*FIN_NOTCH_TREADS
				var tread := 1.0-smoothstep(FIN_NOTCH_TREAD*0.6,FIN_NOTCH_TREAD,kk-floorf(kk))
				var kj := clampf(k+FIN_NOTCH_JITTER*1.5*4.0*k*(1.0-k)*_hills.get_noise_2d(x*9.0+877.0,z*9.0-1433.0),0.0,1.0)
				k = lerpf(k,_stair(kj,FIN_NOTCH_TREADS,FIN_NOTCH_TREAD),inn)
				rock *= 1.0-inn*tread*smoothstep(0.05,0.2,s/lip)
			_fin_rock = maxf(_fin_rock,rock)
			return top*lerpf(1.0,talus,k*k*(3.0-2.0*k)*0.25+k*0.75)
		var run := maxf(half_base-half_top-lip,0.5)
		var u := (s-lip)/run
		var h := top*talus*pow(1.0-minf(u,1.0),1.6)
		_fin_rock = maxf(_fin_rock,1.0-smoothstep(0.6,1.0,u))
		if inn > 0.0:
			# Rubble at the wall's foot in the notch.
			var rb := smoothstep(0.15,0.6,_hills.get_noise_2d(x*16.0+419.0,z*16.0-1559.0))
			h += inn*FIN_NOTCH_RUBBLE*rb*(1.0-smoothstep(0.1,0.8,u))
		# Boulders fallen off the face, out past the scree.
		var apron := FIN_APRON.x+FIN_APRON.y*top
		var w := (1.0-smoothstep(0.3,1.0+apron/run,u))*(1.0-bite)
		if w > 0.0:
			var bump := smoothstep(0.1,0.55,_hills.get_noise_2d(x*9.0-611.0,z*9.0+2087.0))
			h += FIN_BOULDER*top*bump*w
		return h

	## `u` (0..1) as `steps` stairs, each flat over `tread` of its run, then rising.
	static func _stair(u: float, steps: float, tread: float) -> float:
		var k := u*steps
		var f := floorf(k)
		return (f+smoothstep(tread,1.0,k-f))/steps

	## The blocks' rows bucketed by the BLOCK_CELL cells their reach covers.
	func _block_cells() -> void:
		_block_start = PackedInt32Array()
		_block_list = PackedInt32Array()
		_block_nx = 0
		_block_nz = 0
		var n := r_vale_blocks.size()/VALE_BLOCK_ROW
		if n == 0: return
		var x0 := INF
		var z0 := INF
		var x1 := -INF
		var z1 := -INF
		for i in n:
			var o := i*VALE_BLOCK_ROW
			var reach := _block_reach(i)
			x0 = minf(x0,float(r_vale_blocks[o])-reach)
			z0 = minf(z0,float(r_vale_blocks[o+1])-reach)
			x1 = maxf(x1,float(r_vale_blocks[o])+reach)
			z1 = maxf(z1,float(r_vale_blocks[o+1])+reach)
		_block_x0 = x0
		_block_z0 = z0
		_block_nx = int(floor((x1-x0)/BLOCK_CELL))+1
		_block_nz = int(floor((z1-z0)/BLOCK_CELL))+1
		var lists: Array[PackedInt32Array] = []
		lists.resize(_block_nx*_block_nz)
		for i in n:
			var o := i*VALE_BLOCK_ROW
			var reach := _block_reach(i)
			var ia := int(floor((float(r_vale_blocks[o])-reach-x0)/BLOCK_CELL))
			var ib := int(floor((float(r_vale_blocks[o])+reach-x0)/BLOCK_CELL))
			var ja := int(floor((float(r_vale_blocks[o+1])-reach-z0)/BLOCK_CELL))
			var jb := int(floor((float(r_vale_blocks[o+1])+reach-z0)/BLOCK_CELL))
			for j in range(maxi(ja,0),mini(jb,_block_nz-1)+1):
				for c in range(maxi(ia,0),mini(ib,_block_nx-1)+1):
					lists[j*_block_nx+c].append(i)
		_block_start.resize(_block_nx*_block_nz+1)
		for c in lists.size():
			_block_start[c] = _block_list.size()
			_block_list.append_array(lists[c])
		_block_start[lists.size()] = _block_list.size()

	## How far (m) block `i` can reach from its middle.
	func _block_reach(i: int) -> float:
		var o := i*VALE_BLOCK_ROW
		return float(r_vale_blocks[o+2])*maxf(float(r_vale_blocks[o+6]),1.0)*1.5+1.0

	## The blocks' rise at world (x, z) (m: the tallest block there, plus the
	## scars' digs, under 0), and `_block_rock`.
	func _blocks(x: float, z: float) -> float:
		_block_rock = 0.0
		var c := int(floor((x-_block_x0)/BLOCK_CELL))
		var r := int(floor((z-_block_z0)/BLOCK_CELL))
		if c < 0 or r < 0 or c >= _block_nx or r >= _block_nz: return 0.0
		var cell := r*_block_nx+c
		var up := 0.0
		var heap := 0.0
		var dig := 0.0
		for k in range(_block_start[cell],_block_start[cell+1]):
			var i := _block_list[k]
			var b := _block(i,x,z)
			if float(r_vale_blocks[i*VALE_BLOCK_ROW+3]) < 0.0: dig += b
			elif float(r_vale_blocks[i*VALE_BLOCK_ROW+11]) < 0.0: heap = maxf(heap,b)
			elif b > up: up = b
		_block_rock = maxf(smoothstep(0.2,1.5,up),smoothstep(0.5,3.0,-dig))
		return up+heap+dig

	## Block `i`'s rise over the land at world (x, z) (m; a scar's dig is under
	## 0; nothing past its outline): its outline the facets' polygon eased to
	## an ellipse by its round, its crown (1-d^power)^BLOCK_SIDE leaning by
	## its tilt, its foot sunk.
	func _block(i: int, x: float, z: float) -> float:
		var o := i*VALE_BLOCK_ROW
		var dx := x-float(r_vale_blocks[o])
		var dz := z-float(r_vale_blocks[o+1])
		var ca := float(r_vale_blocks[o+4])
		var sa := float(r_vale_blocks[o+5])
		var r := float(r_vale_blocks[o+2])
		var qx := (dx*ca+dz*sa)/r
		var qz := (dz*ca-dx*sa)/(r*float(r_vale_blocks[o+6]))
		var dr := sqrt(qx*qx+qz*qz)
		if dr >= 1.5: return 0.0
		var da := -INF
		for f in VALE_BLOCK_FACETS:
			var p := o+12+f*2
			da = maxf(da,qx*float(r_vale_blocks[p])+qz*float(r_vale_blocks[p+1]))
		var d := lerpf(da,dr,float(r_vale_blocks[o+7]))
		if d >= 1.0: return 0.0
		var tall := float(r_vale_blocks[o+3])
		var lean := maxf(1.0+float(r_vale_blocks[o+8])*qx+float(r_vale_blocks[o+9])*qz,0.0)
		var h := tall*pow(1.0-pow(maxf(d,0.0),float(r_vale_blocks[o+10])),BLOCK_SIDE)*lean
		if tall < 0.0 or float(r_vale_blocks[o+11]) < 0.0: return h
		# Two cracks across it (along its first and third facets, a little off
		# its middle), V-cut BLOCK_CRACK of its height deep.
		for c in 2:
			var p := o+12+c*4
			var fx := float(r_vale_blocks[p])
			var fz := float(r_vale_blocks[p+1])
			var s := absf((qz*fx-qx*fz)/maxf(sqrt(fx*fx+fz*fz),1e-6)-BLOCK_CRACK_OFF[c])
			if s < BLOCK_CRACK_WIDE: h -= tall*BLOCK_CRACK*(1.0-s/BLOCK_CRACK_WIDE)
		return maxf(h-float(r_vale_blocks[o+11]),0.0)

	## Each scarp's world box and heading, from its row.
	func _scarp_boxes() -> void:
		_scarp_box = PackedFloat32Array()
		_scarp_cs = PackedFloat32Array()
		for i in r_vale_scarps.size()/VALE_SCARP_ROW:
			var o := i*VALE_SCARP_ROW
			var hd := deg_to_rad(float(r_vale_scarps[o+2]))
			var ca := cos(hd)
			var sa := sin(hd)
			_scarp_cs.append_array([ca,sa])
			# Local x across (its span and ends), z along (-back .. front).
			var ax := float(r_vale_scarps[o+3])+SCARP_END+4.0
			var z0 := -float(r_vale_scarps[o+6])
			var z1 := float(r_vale_scarps[o+5])
			var x0 := INF
			var x1 := -INF
			var w0 := INF
			var w1 := -INF
			for c in 4:
				var lx := ax if c%2 == 0 else -ax
				var lz := z0 if c < 2 else z1
				var wx := float(r_vale_scarps[o])+lx*ca-lz*sa
				var wz := float(r_vale_scarps[o+1])+lx*sa+lz*ca
				x0 = minf(x0,wx)
				x1 = maxf(x1,wx)
				w0 = minf(w0,wz)
				w1 = maxf(w1,wz)
			_scarp_box.append_array([x0,w0,x1,w1])

	## The scarps' rise over the land at world (x, z) (m; less than 0 in front of
	## a face, where the ground is let down), and `_scarp_rock`.
	func _scarps(x: float, z: float) -> float:
		var up := 0.0
		_scarp_rock = 0.0
		for i in _scarp_box.size()/4:
			var b := i*4
			if x < _scarp_box[b] or x > _scarp_box[b+2] or z < _scarp_box[b+1] or z > _scarp_box[b+3]: continue
			var ca := float(_scarp_cs[i*2])
			var sa := float(_scarp_cs[i*2+1])
			var dx := x-float(r_vale_scarps[i*VALE_SCARP_ROW])
			var dz := z-float(r_vale_scarps[i*VALE_SCARP_ROW+1])
			up += _scarp(i,dx*ca+dz*sa,dx*sa-dz*ca)
		return up

	## Scarp `i`'s rise at local (lx across, u uphill: back into it from its
	## middle foot).
	func _scarp(i: int, lx: float, u: float) -> float:
		var o := i*VALE_SCARP_ROW
		var front := float(r_vale_scarps[o+5])
		var back := float(r_vale_scarps[o+6])
		if u <= -front or u >= back: return 0.0
		var e := absf(lx)-float(r_vale_scarps[o+3])
		if e >= SCARP_END: return 0.0
		var salt := float(i)*1373.0
		# Its ends ragged: each dies out over its own length, the lip bending back.
		var fade := 1.0-smoothstep(-SCARP_END*0.55,SCARP_END,e+70.0*_valley_wide.get_noise_2d(signf(lx)*600.0+salt,u*2.0-377.0))
		if fade <= 0.0: return 0.0
		# Gullies cut back between buttresses (a ridged noise's crests, narrow).
		var g := smoothstep(0.35,0.85,_ridges.get_noise_2d(lx*1.4+salt+71.0,1733.0))
		var lip := SCARP_WANDER*_valley_wide.get_noise_2d(lx*2.4+salt+311.0,911.0)+SCARP_GULLY*g*g+maxf(e+SCARP_END*0.55,0.0)*0.6
		var tall := float(r_vale_scarps[o+4])*(0.82+0.3*_valley_wide.get_noise_2d(lx*3.0+salt-517.0,-233.0))*fade
		# A gully's floor a ramp up to the top; the face gentler as it dies out.
		var run := SCARP_RUN*(1.0+3.0*g)/(0.3+0.7*fade)
		var s := u-lip
		var rise := 0.0
		if s > 0.0:
			var t := minf(s/run,1.0)
			rise = tall*t*t*(3.0-2.0*t)
			_scarp_rock = smoothstep(0.03,0.15,t)*(1.0-smoothstep(0.8,1.0,t))*smoothstep(0.7,1.5,tall/run)
		# Scree leaning on the foot and fanned out in front (out of the gullies most).
		var fan := 0.55+0.45*_tint.get_noise_2d(lx*0.9+salt-401.0,263.0)
		var apron := tall*SCARP_APRON*fan*(1.0+g)
		var lean := run*0.3
		if s < lean and s > -apron:
			var k := 1.0-(lean-s)/(apron+lean)
			var scree := tall*SCARP_TALUS*fan*k*k
			if scree > rise:
				rise = scree
				_scarp_rock *= 0.3
		# Less the level change it gathers (the land's own climb over its run).
		var lt := clampf((u+front)/(front+back),0.0,1.0)
		var ez := SCARP_EASE*0.5
		var pe := 1.0/(1.0-ez)
		var level := pe*(lt-ez*0.5)
		if lt < ez: level = pe*lt*lt/(2.0*ez)
		elif lt > 1.0-ez: level = 1.0-pe*(1.0-lt)*(1.0-lt)/(2.0*ez)
		return (rise-tall*level)*smoothstep(-front,-front+80.0,u)*smoothstep(back,back-80.0,u)

	## Knolls at (x, z) (shares of `r_vale_knoll`) from the nearest line's cells
	## (`_vale_line`, `_vale_way`, `_vale_r`), and `_knoll_rock`.
	func _knolls(x: float, z: float) -> float:
		_knoll_rock = 0.0
		var ci := floori(_vale_way/KNOLL_CELL.x)
		var cj := floori(_vale_r/KNOLL_CELL.y)
		# Their outlines lumpy (one noise for all of them at the point).
		var lump := 1.0+0.35*_hills.get_noise_2d(x*3.1-977.0,z*3.1+421.0)
		var most := 0.0
		var sum := 0.0
		var crag := 0.0
		for di in range(-1,2):
			for dj in range(-1,2):
				var h := _cell_hash(_vale_line,ci+di,cj+dj)
				if _cell_unit(h,0) > KNOLL_SHARE: continue
				var cu := (float(ci+di)+0.15+0.7*_cell_unit(h,1))*KNOLL_CELL.x
				var cv := (float(cj+dj)+0.2+0.6*_cell_unit(h,2))*KNOLL_CELL.y
				var half_l := 45.0+75.0*_cell_unit(h,3)
				var half_w := 16.0+20.0*_cell_unit(h,4)
				var a := (_vale_way-cu)/half_l
				# The steep end one way or the other, the tail the other.
				var steep := 1.0 if _cell_unit(h,6) < 0.5 else -1.0
				a *= 2.4 if a*steep > 0.0 else 0.75
				var b := (_vale_r-cv-(_cell_unit(h,7)-0.5)*1.2*half_w*a*a)/half_w
				var q := (a*a+b*b)*lump
				if q >= 1.0: continue
				var f := 1.0-q
				var tall := 0.45+0.55*_cell_unit(h,5)
				var up := tall*f*f
				sum += up
				most = maxf(most,up)
				if q < 0.35 and _cell_unit(h,8) < KNOLL_ROCK: crag = maxf(crag,tall*(1.0-q/0.35))
		if sum <= 0.0: return 0.0
		# Where they meet they merge (a soft union).
		var k := most+0.45*(sum-most)
		if crag > 0.0:
			# Rock broken through the crest: craggy, bare.
			var c := smoothstep(-0.1,0.6,_ridges.get_noise_2d(x*25.0+1999.0,z*25.0-2777.0))*crag
			k += 0.28*c
			_knoll_rock = smoothstep(0.3,0.55,c)
		return k

	## A knoll cell's hash (32 bits) from its line and indices; `_cell_unit` a
	## 0..1 draw of it (n: which). Integer only, so the native field's agrees.
	static func _cell_mix(h: int) -> int:
		h ^= h >> 15
		h = (h*0x2c1b3c6d) & 0xFFFFFFFF
		h ^= h >> 12
		h = (h*0x297a2d39) & 0xFFFFFFFF
		h ^= h >> 15
		return h

	static func _cell_hash(a: int, b: int, c: int) -> int:
		return _cell_mix((((a & 0xFFFFFFFF)*0x27d4eb2d) & 0xFFFFFFFF) ^ (((b & 0xFFFFFFFF)*0x165667b1) & 0xFFFFFFFF) ^ (((c & 0xFFFFFFFF)*0x3c6ef35f) & 0xFFFFFFFF))

	static func _cell_unit(h: int, n: int) -> float:
		return float(_cell_mix(h ^ ((n*0x45d9f3b) & 0xFFFFFFFF)) & 0xFFFF)/65535.0

	## The world's rim (rim_tall > 0): a ring of mountains the land climbs into
	## toward the (wobbled) edge line, from r_rim_ramp m short of it, standing
	## full height from the line on. (rise in m, how far up the climb 0..1.)
	## Crests and cols round the ring from the ranges' noise, spurs from the
	## ridges'; a floor under them so no col drops to the lowland.
	func _rim(x: float, z: float) -> Vector2:
		var off := edge_off(_coast_edge,x,z)
		if off+r_coast_wobble*2.0+r_rim_ramp <= 0.0: return Vector2.ZERO
		var t := clampf(1.0+(off+_coast.get_noise_2d(x,z)*r_coast_wobble*2.0)/r_rim_ramp,0.0,1.0)
		if t <= 0.0: return Vector2.ZERO
		var p := t*t*(3.0-2.0*t)
		var crest := 1.0-absf(_range.get_noise_2d(x,z))
		var tall := clampf(_peak.get_noise_2d(x,z)*0.9+0.5,0.0,1.0)
		var ridge := _ridges.get_noise_2d(x,z)*0.5+0.5
		var rise := r_rim_tall*p*(0.15+p*(0.45+0.3*tall+0.25*crest*crest)*(0.7+0.3*ridge))
		if r_rim_relief > 0.0:
			var up := smoothstep(RIM_RELIEF_FROM.x,RIM_RELIEF_FROM.y,rise)
			if up > 0.0:
				# The face's fall: the edge line's normal at the point.
				var ex := x-float(_coast_edge.x)
				var ez := z-float(_coast_edge.y)
				var ddx := absf(ex)-(float(_coast_edge.z)-float(_coast_edge.w))
				var ddz := absf(ez)-(float(_coast_edge.z)-float(_coast_edge.w))
				var nx := 0.0
				var nz := 0.0
				if ddx > 0.0 and ddz > 0.0:
					var l := sqrt(ddx*ddx+ddz*ddz)
					nx = signf(ex)*ddx/l
					nz = signf(ez)*ddz/l
				elif ddx > ddz:
					nx = signf(ex)
				else:
					nz = signf(ez)
				# The point squeezed along it, so the noise runs down the face:
				# ribs (a ridged noise's crests) and couloirs between, and the
				# skyline broken up where it climbs to the crest.
				var fall := (ex*nx+ez*nz)*RIM_RELIEF_SQUEEZE
				var qx := x-nx*fall
				var qz := z-nz*fall
				var rib := _ridges.get_noise_2d(qx*3.0+4127.0,qz*3.0-2459.0)
				var cut := maxf(_ridges.get_noise_2d(qx*2.2-1543.0,qz*2.2+3061.0),0.0)
				var sky := _valley_wide.get_noise_2d(qx*2.2-3301.0,qz*2.2+1877.0)
				rise += r_rim_relief*up*(rib-0.8*cut*cut+0.9*sky*smoothstep(0.55,0.95,p))
		return Vector2(rise,p)

	## The land before the carve: continents, hills, ranges, meadows, valleys.
	func _broad(x: float, z: float) -> Vector2:
		var base := _continent.get_noise_2d(x,z)*r_continent_swing*2.0+r_continent_lift
		var sink := _coast_sink(x,z) if _coast_edge.z > 0.0 else 0.0
		base -= sink
		# Inland the continents level off at r_lowland m: the peaks come from
		# the ranges, not from the continents.
		if base > 0.0: base = r_lowland*(1.0-exp(-base/r_lowland))
		var inland := smoothstep(-6.0,18.0,base)
		var hills := _hills.get_noise_2d(x,z)*r_hill_tall*2.0*(0.35+0.65*inland)
		var h := base+hills
		# The ranges: the crest lines of a warped noise, where the mask allows.
		var mountain := 0.0
		last_valley = INF
		last_floor = INF
		last_inland = inland
		_floor = -INF
		if inland > 0.0 and mountains > 0.0:
			var band := r_range_band+Vector2.ONE*(1.0-mountains)*0.35
			var where := smoothstep(band.x,band.y,_mask.get_noise_2d(x,z))*inland
			if where > 0.0:
				var wx := x+_warp.get_noise_2d(x,z)*r_warp_move
				var wz := z+_warp.get_noise_2d(x+7919.0,z-3301.0)*r_warp_move
				var rn := _range.get_noise_2d(wx,wz)
				var off := absf(rn)/r_range_width
				if off < 1.0:
					var crest := 1.0-off
					crest = crest*crest*(3.0-2.0*crest)
					mountain = crest*where
					var tall := lerpf(r_peak_tall.x,r_peak_tall.y,clampf(_peak.get_noise_2d(x,z)*0.9+0.5,0.0,1.0))*peaks
					var ridge := _ridges.get_noise_2d(x,z)*0.5+0.5
					# A massif under the ridged crests; the ridges rise with it.
					var add := tall*(0.4*pow(mountain,1.4)+0.75*ridge*ridge*mountain*mountain)
					if r_ridge_crisp > 0.0:
						# A gable: straight flanks up to a sharp crest (the
						# crest line's own V), the foot eased, the ridges a ripple.
						var a := 1.0-off
						var gable := tall*where*a*smoothstep(0.0,0.35,a)*(0.8+0.35*ridge)
						add = lerpf(add,gable,minf(r_ridge_crisp,1.0))
					if r_notch > 0.0:
						# A notch where a zero line crosses the crest: a flat floor
						# and steep sides; none where the line runs along the crest
						# (the two noises' slopes near parallel).
						var ns := _notch.get_noise_2d(x,z)
						var nn := absf(ns)
						if nn < r_notch_width.y:
							var e := 8.0
							var ngx := _notch.get_noise_2d(x+e,z)-ns
							var ngz := _notch.get_noise_2d(x,z+e)-ns
							var rgx := _range.get_noise_2d(wx+e,wz)-rn
							var rgz := _range.get_noise_2d(wx,wz+e)-rn
							var dn := sqrt((ngx*ngx+ngz*ngz)*(rgx*rgx+rgz*rgz))
							var along := absf(ngx*rgx+ngz*rgz)/dn if dn > 0.0 else 1.0
							add *= 1.0-minf(r_notch,1.0)*(1.0-smoothstep(r_notch_width.x,r_notch_width.y,nn))*(1.0-smoothstep(0.45,0.8,along))
					h += add
		if r_terrace > 0.0 and inland > 0.0:
			# Terraces: treads every r_terrace_step m of height, short risers.
			var tm := smoothstep(r_terrace_band.x,r_terrace_band.y,_terrace.get_noise_2d(x,z))*inland*(1.0-smoothstep(0.3,0.8,mountain))*minf(r_terrace,1.0)
			if tm > 0.0:
				var ty := h/r_terrace_step
				var tf := ty-floorf(ty)
				var stepped := (floorf(ty)+smoothstep(r_terrace_flat,1.0,tf))*r_terrace_step
				h = lerpf(h,stepped,tm)
		var meadow := smoothstep(r_meadow_band.x,r_meadow_band.y,_meadows.get_noise_2d(x,z))*inland*(1.0-smoothstep(0.0,0.35,mountain))
		if meadow > 0.0:
			var flat := maxf(base+hills*r_meadow_keep,r_meadow_above)
			h = lerpf(h,flat,meadow)
		# Mesas: flat tops r_mesa_tall m over the lowland, sheer walls in tiers.
		var mesa := 0.0
		if r_mesa > 0.0 and inland > 0.0:
			var region := smoothstep(r_mesa_band.x,r_mesa_band.y,_mesa_mask.get_noise_2d(x,z))*smoothstep(0.0,0.25,inland)*(1.0-smoothstep(0.05,0.3,mountain))*minf(r_mesa,1.0)
			if region > 0.0:
				# Out of the region they shrink to nothing rather than sink.
				var lv := r_mesa_level+(1.0-region)*1.2
				var mn := _mesa.get_noise_2d(x,z)
				if mn > lv:
					var tiers := maxf(floorf(r_mesa_steps),1.0)
					var wall := 0.0
					for t in int(tiers):
						var at := lv+t*r_mesa_gap
						var st := smoothstep(at,at+r_mesa_edge,mn)
						mesa += st/tiers
						wall = maxf(wall,1.0-absf(2.0*st-1.0))
					var top := base+hills*r_mesa_keep+r_mesa_tall*mesa
					h = lerpf(h,maxf(top,r_meadow_above),minf(mesa*tiers,1.0))
					# The walls bare (no turf), the tops a meadow to land on.
					meadow = maxf(meadow*(1.0-smoothstep(0.0,0.3,wall)),smoothstep(0.9,1.0,mesa)*inland)
		# The rim, before the valleys: they cut into its foot and close as it
		# climbs (`rim_p`), their rivers ending there.
		var rim_p := 0.0
		_foot_push = 0.0
		_rim_add = 0.0
		if r_rim_tall > 0.0:
			var rim := _rim(x,z)
			if rim.y > 0.0:
				# A placed valley notches the rim: a pass between its peaks.
				var open := 1.0
				if not r_vale.is_empty():
					var va := _vale(x,z)
					var foot := va.y
					# The foot not a ruled line: lobes and spurs pushed out onto the
					# floor, bays and gullies cut back (`r_vale_foot` m), never into
					# a lake (land under the water stays as it was).
					# (Further up than VALE_FULL and the push, none of it matters.)
					var near := va.y < VALE_FULL+r_vale_foot and (r_vale_foot > 0.0 or r_vale_talus > 0.0)
					var dry := smoothstep(0.0,8.0,va.x) if near else 0.0
					if r_vale_foot > 0.0 and near:
						var lobe := _valley_wide.get_noise_2d(x*1.9+517.0,z*1.9-211.0)
						var rib := _ridges.get_noise_2d(x*2.6-1733.0,z*2.6+977.0)
						_foot_push = r_vale_foot*(0.45*lobe+0.55*rib)*dry
					foot += _foot_push
					open = smoothstep(0.0,VALE_RIM,foot)
					if r_vale_talus > 0.0 and near and foot < VALE_RIM:
						# Scree fans at the foot, running out onto the floor (gone
						# into the rock up the wall).
						var fan := 0.3+0.7*smoothstep(-0.25,0.45,_tint.get_noise_2d(x*0.9-401.0,z*0.9+263.0))
						var run := smoothstep(-VALE_TALUS_RUN*fan,VALE_RIM*0.15,foot)*(1.0-smoothstep(VALE_RIM*0.3,VALE_RIM,foot))
						h += r_vale_talus*fan*run*run*dry*rim.y
				rim_p = rim.y
				_rim_add = rim.x*open
				h += rim.x*open
				mountain = maxf(mountain,rim.y)
				meadow *= 1.0-smoothstep(0.0,0.2,rim.y)
		_rock = mesa
		# The valleys: carved along the zero lines of a warped noise, their
		# distance read from the noise over its slope.
		last_river_r = INF
		last_river_w = 0.0
		last_river_y = -INF
		last_river_flow = Vector2.ZERO
		_river_top = -INF
		_river_k = 0.0
		_river_mouth = 0.0
		_river_bed = RIVER_BED
		_river_bank = RIVER_BANK
		_river_gorge = 0.0
		if inland > 0.0 and valleys > 0.0 and (r_vale_shore == 0.0 or x < r_vale_shore+420.0):
			var vx := x+_valley_warp.get_noise_2d(x,z)*r_valley_warp_move
			var vz := z+_valley_warp.get_noise_2d(x-4111.0,z+2027.0)*r_valley_warp_move
			var v := _valley.get_noise_2d(vx,vz)
			var e := 6.0
			var gx := (_valley.get_noise_2d(vx+e,vz)-v)/e
			var gz := (_valley.get_noise_2d(vx,vz+e)-v)/e
			var d := absf(v)/maxf(sqrt(gx*gx+gz*gz),0.25/r_valleys)
			var half := _floor_half*lerpf(r_valley_swing.x,r_valley_swing.y,clampf(_valley_wide.get_noise_2d(x,z)*0.8+0.5,0.0,1.0))
			# (Through a mesa as steep as through a range: a canyon.)
			var side := lerpf(r_valley_side.x,r_valley_side.y,smoothstep(0.0,0.6,maxf(mountain,mesa)))*maxf(valleys,1.0)
			last_valley = d
			last_half = half
			last_side = side
			if gx*gx+gz*gz > 0.0: last_across = Vector2(gx,gz).normalized()
			var floor_y := maxf(base+hills*r_valley_keep,r_meadow_above)
			last_floor = SEA_Y+floor_y
			if d < half+side:
				var fill := 0.0
				if rivers > 0.0 and r_vale_shore == 0.0:
					# The river down the floor: its line, width, banks and level,
					# worked out only within its reach of the floor (RIVER_REACH
					# past the floor's edge, more near a coast for the plain).
					var k := smoothstep(0.0,0.12,inland)*minf(valleys,1.0)*minf(rivers,1.0)
					if rim_p > 0.0: k *= 1.0-smoothstep(0.08,0.3,rim_p)
					var ds := v/maxf(sqrt(gx*gx+gz*gz),0.25/r_valleys)
					fill = smoothstep(0.5,3.0,base-RIVER_DROP.y*river_drop)*k
					# To one side: its middle near the floor's edge, at the foot of
					# that side (RIVER_HUG of the half-width), so the floor's flat
					# stays whole to land on; it meanders RIVER_SWAY of it and
					# crosses the floor where the side noise turns.
					var reach_r := RIVER_REACH+(RIVER_PLAIN.y*RIVER_PLAIN_SPREAD if inland < 0.95 else 0.0)
					var off := signf(ds)*half*RIVER_HUG
					var far := k <= 0.0 or d > half*(RIVER_HUG+2.0*RIVER_SWAY)+(RIVER_WIND.x+RIVER_WIND.y)*RIVER_WIND_WIDE.y+reach_r
					var wide := 0.0
					var wind := 0.0
					if not far:
						var pick := _river_side.get_noise_2d(x,z)*4.0
						pick = pick/sqrt(1.0+pick*pick)
						wide = clampf(_river_wide.get_noise_2d(x,z)*0.9+0.5,0.0,1.0)
						wind = _wind(x,z,wide)
						off = half*(pick*RIVER_HUG+_river_meander.get_noise_2d(x,z)*2.0*RIVER_SWAY*absf(pick))+wind
						far = absf(ds-off) > reach_r
					if far:
						# Past its reach: the way to it in the noise's units, a mean
						# width and the level, so a coarse chunk's triangles
						# spanning out to here still draw the river where it is.
						last_river_r = ds-off
						var mean_mouth := _mouth(base-RIVER_DROP.y*river_drop)
						last_river_w = (RIVER_WIDTH.x+RIVER_WIDTH.y)*0.25*river_width*k*(1.0+RIVER_FLARE*river_flare*mean_mouth*mean_mouth*minf(river_mouth,1.0))
						last_river_y = SEA_Y+_mouth_level(base-RIVER_DROP.y*river_drop)
					else:
						# Plus a closer swell and pinch, so no stretch runs even.
						var pinch := 1.0+RIVER_PINCH.x*_river_wide.get_noise_2d(x*RIVER_WIDE/RIVER_PINCH_SIZE.x+911.0,z*RIVER_WIDE/RIVER_PINCH_SIZE.x-377.0)+RIVER_PINCH.y*_river_wide.get_noise_2d(x*RIVER_WIDE/RIVER_PINCH_SIZE.y-1531.0,z*RIVER_WIDE/RIVER_PINCH_SIZE.y+263.0)
						var w := lerpf(RIVER_WIDTH.x,RIVER_WIDTH.y,wide)*river_width*0.5*k*pinch
						var drop := lerpf(RIVER_DROP.x,RIVER_DROP.y,wide)*river_drop
						# Near the sea it opens out (a funnel, widest at the sea).
						var mouth := _mouth(base-drop)
						var flare := 1.0+RIVER_FLARE*river_flare*mouth*mouth*minf(river_mouth,1.0)
						w *= flare
						# The floor is laid out in the warped noise's units (`d`); the
						# river's width is held in the world's: the world's slope of
						# the noise gives the scale between them (the warp's
						# stretch, the floor's clamped slope), so it keeps its width
						# round bends and stays on the floor.
						var gw := maxf(sqrt(gx*gx+gz*gz),0.25/r_valleys)
						var scale := 1.0
						var along := Vector2(-gz,gx)/gw
						var wg := Vector2(_valley_at(x+4.0,z)-v,_valley_at(x,z+4.0)-v)*0.25
						# (Its winding tilts the line off the valley's: the line's
						# own slope is the valley's less the winding's.)
						wg -= Vector2(_wind(x+4.0,z,wide)-wind,_wind(x,z+4.0,wide)-wind)*(0.25*gw)
						var wl := wg.length()
						if wl > 1e-7:
							scale = clampf(gw/wl,0.25,4.0)
							along = Vector2(-wg.y,wg.x)/wl
						# The signed distance from its line, in world metres.
						var r := (ds-off)*scale
						var s := absf(r)
						# This side's bank run.
						var bank := RIVER_BANK*lerpf(RIVER_BANK_SWING.x,RIVER_BANK_SWING.y,_bank_swing(x,z,r))
						# The level: the lowland's under the valley, never under the sea.
						var top := maxf(base,r_meadow_above)
						var water := _mouth_level(base-drop)
						# By the river the floor is the banks' top (the hills' bumps out).
						var near := (1.0-smoothstep(w+bank,w+bank+RIVER_RAMP,s))*k
						floor_y = lerpf(floor_y,top,near)
						last_river_r = r
						last_river_w = w
						last_river_y = SEA_Y+water
						_river_top = SEA_Y+top
						_river_k = k
						_river_mouth = mouth
						_river_bed = RIVER_BED+RIVER_MOUTH_DEEP*mouth*minf(river_mouth,1.0)
						_river_bank = bank
						if s < w+RIVER_BANK+16.0 and water > 0.0:
							# The flow: downhill along the valley, as fast as the
							# level falls.
							var fall := (_lowland(x-along.x*30.0,z-along.y*30.0)-_lowland(x+along.x*30.0,z+along.y*30.0))/60.0
							var speed := (RIVER_FLOW.x+sqrt(absf(fall))*RIVER_FLOW.y)/flare
							last_river_flow = along*clampf(fall/RIVER_STILL,-1.0,1.0)*speed
				_floor = SEA_Y+floor_y
				last_floor = _floor
				var t := clampf((d-half)/side,0.0,1.0)
				# U-shaped: flat floor, the sides steepening up off it.
				var keep := t*t*(3.0-2.0*t)
				# With rivers the floor's cut comes in fully by a lower `inland`
				# (RIVER_INLAND), so the floor a river runs on is the floor's
				# level everywhere, not the ranges' foot left standing near a
				# coast (it would hold the river under walls and run it uphill);
				# up the sides it goes back to the cut as it was by
				# RIVER_CUT_SIDE of their width.
				var cut_in := inland
				if rivers > 0.0 and r_vale_shore == 0.0 and river_cut > 0.0:
					var tc := clampf((d-half)/(side*RIVER_CUT_SIDE),0.0,1.0)
					cut_in = lerpf(inland,lerpf(smoothstep(0.0,RIVER_INLAND,inland),inland,tc*tc*(3.0-2.0*tc)),minf(river_cut,1.0))
				keep = lerpf(1.0,keep,minf(valleys,1.0)*cut_in)
				if rim_p > 0.0: keep = lerpf(keep,1.0,smoothstep(0.1,0.45,rim_p))
				if h > floor_y: h = floor_y+(h-floor_y)*keep
				elif fill > 0.0 and river_fill > 0.0:
					# A hollow under the floor filled up to it, out to
					# RIVER_FILL_SIDE m past the floor.
					var tf := clampf((d-half)/RIVER_FILL_SIDE,0.0,1.0)
					var keep_f := lerpf(1.0,tf*tf*(3.0-2.0*tf),minf(valleys,1.0)*cut_in)
					h = lerpf(h,floor_y+(h-floor_y)*keep_f,fill*minf(river_fill,1.0))
				var floor_meadow := (1.0-smoothstep(half*0.7,half+side*0.2,d))*inland*minf(valleys,1.0)
				meadow = maxf(meadow,floor_meadow)
		# The placed valleys: their land, the rest riding on it (little of it on
		# a floor, all of it VALE_FULL m off one); a floor is a meadow.
		if not r_vale.is_empty() and (r_vale_shore == 0.0 or x > r_vale_shore):
			var natural := h
			var vale := _vale(x,z)
			# (Under the rim its foot's push moves where the land comes back too.)
			var keep := r_vale_keep+(1.0-r_vale_keep)*smoothstep(0.0,VALE_FULL,vale.y+_foot_push)
			if _vale_width > 0.0:
				# The river down the line: the floor dead level by it (its banks'
				# top), the water VALE_RIVER_DROP under that, running the line's way.
				# Keep a common plain between neighbouring channels of unequal width.
				var reach := maxf(r_vale_river,_vale_width)+RIVER_BANK+RIVER_RAMP
				keep *= smoothstep(reach*0.5,reach*1.5,absf(_vale_r))
				last_river_r = _vale_r
				last_river_w = _vale_width
				_river_top = SEA_Y+vale.x
				# Never under the lake's water (the sea's level): there it eases
				# into it flat, and where the floor sinks under it `_river` ends
				# the river (else it ran on along the lake's bed, a strip seen
				# through the water).
				last_river_y = SEA_Y+_mouth_level(vale.x-VALE_RIVER_DROP)
				_river_k = 1.0
				_river_mouth = 0.0
				_river_bed = RIVER_BED+0.8
				_river_bank = RIVER_BANK
				_river_gorge = _vale_gorge
				# Long shallow aprons on the inside of the gravel fans.
				if r_vale_shore > 0.0 and x > 5220.0 and x < 6680.0 and z > 5970.0 and z < 7290.0:
					var fans := smoothstep(5220.0,5460.0,x)*(1.0-smoothstep(6430.0,6680.0,x))
					fans *= smoothstep(5970.0,6210.0,z)*(1.0-smoothstep(7050.0,7290.0,z))
					_river_bank += fans*(7.0+11.0*_bank_swing(x,z,_vale_r))
				var speed := VALE_RIVER_FLOW
				if not r_vale_widths.is_empty(): speed *= 1.0-smoothstep(70.0,172.0,_vale_width)
				last_river_flow = _vale_dir*speed
			var vx: float = vale.x
			var hills_w := _hills_k(x,z,rim_p) if r_vale_hills > 0.0 else 0.0
			if hills_w > 0.0:
				# Hill country: the climb off the floors eased off, the ranges let down.
				if _vale_lift > HILLS_LIFT.x:
					var over := _vale_lift-HILLS_LIFT.x
					vx -= hills_w*(over-HILLS_LIFT.y*(1.0-exp(-over/HILLS_LIFT.y)))
				var hn := h-_rim_add
				if hn > HILLS_SQUASH.x: h -= hills_w*(hn-HILLS_SQUASH.x)*(1.0-HILLS_SQUASH.y)
				mountain *= 1.0-hills_w*(1.0-HILLS_SQUASH.y)
			h = vx+h*keep+_vale_wedge
			if hills_w > 0.0: h += hills_w*_hills_roll(x,z,vx)
			if r_vale_knoll > 0.0 and _vale_busy > 0.0 and vale.y < 60.0:
				# Knolls on a busy floor, off the river, in groups; trees take them.
				var kw := minf(_vale_busy*2.5,1.0)*smoothstep(40.0,110.0,absf(_vale_r))*(1.0-smoothstep(0.0,60.0,vale.y))
				if kw > 0.0: kw *= smoothstep(KNOLL_GROUP.x,KNOLL_GROUP.y,_valley_wide.get_noise_2d(x*0.8+733.0,z*0.8-1499.0))
				# None among the fins (their slots stay open), eased in KNOLL_FIN_CLEAR m out of their boxes.
				if kw > 0.0:
					for fb in _fin_box.size()/4:
						var o := fb*4
						var d := minf(minf(x-_fin_box[o],_fin_box[o+2]-x),minf(z-_fin_box[o+1],_fin_box[o+3]-z))
						if d > -KNOLL_FIN_CLEAR: kw *= smoothstep(0.0,KNOLL_FIN_CLEAR,-d)
				if kw > 0.0:
					var kn := _knolls(x,z)*kw
					h += kn*r_vale_knoll
					meadow *= (1.0-smoothstep(0.15,0.5,kn))*(1.0-_knoll_rock*kw)
			if r_vale_hummock > 0.0 and vale.y < 80.0:
				# A floor's roll: hummocks and swales in patches, off the river and
				# the lakes; between the patches the floor stays flat to land on.
				var hk := (1.0-smoothstep(20.0,80.0,vale.y))*smoothstep(VALE_HUMMOCK_RIVER.x,VALE_HUMMOCK_RIVER.y,absf(_vale_r))*smoothstep(2.0,10.0,vale.x)
				if hk > 0.0: hk *= smoothstep(0.0,0.3,_valley_wide.get_noise_2d(x*1.4+2311.0,z*1.4-1291.0))
				if hk > 0.0:
					h += r_vale_hummock*hk*_hills.get_noise_2d(x*2.6+1201.0,z*2.6-733.0)
			if not r_vale_fins.is_empty():
				var fin := _fins(x,z)
				if fin > 0.0 or _fin_dig < 0.0:
					h += fin+_fin_dig
					meadow *= 1.0-_fin_rock
			if not r_vale_scarps.is_empty():
				# (The river through it in a gorge of its own cutting.)
				var sc := _scarps(x,z)*smoothstep(SCARP_GORGE.x,SCARP_GORGE.y,absf(_vale_r))
				if sc != 0.0:
					h += sc
					meadow *= 1.0-_scarp_rock
			# The walls, spurs and a wedge's cliffs are rock: carved as a mesa's are.
			_rock = maxf(_rock,_vale_rock)
			meadow *= 1.0-smoothstep(0.2,0.6,_vale_rock)
			meadow = maxf(meadow*smoothstep(0.0,300.0,vale.y),1.0-smoothstep(0.0,60.0,vale.y))
			# Taper uplift at other shores too, leaving the mouth free to reach sea.
			if r_vale_shore != 0.0:
				var coast := smoothstep(r_vale_shore,r_vale_shore+420.0,x)*(1.0-smoothstep(15.0,240.0,sink)*smoothstep(0.0,320.0,vale.y))
				if coast < 1.0: h = lerpf(natural,h,coast)
		# The coast: the land eases flat into the sea (a beach), not a step.
		if absf(h) < BEACH*2.0: h = h*lerpf(0.45,1.0,smoothstep(0.0,BEACH*2.0,absf(h)))
		last_mountain = mountain
		return Vector2(SEA_Y+h,meadow)

	## The river's line wound off the floor's (m, either way) at a point, for
	## its width's swing `wide` (0..1): bends, and kinks on them (RIVER_WIND).
	func _wind(x: float, z: float, wide: float) -> float:
		var a := lerpf(RIVER_WIND_WIDE.x,RIVER_WIND_WIDE.y,wide)
		var b := RIVER_MEANDER/RIVER_WIND_SIZE.x
		var c := RIVER_MEANDER/RIVER_WIND_SIZE.y
		return a*(RIVER_WIND.x*_river_meander.get_noise_2d(x*b-2741.0,z*b+1187.0)+RIVER_WIND.y*_river_meander.get_noise_2d(x*c+653.0,z*c-3119.0))

	## Where a river's bank run is in its swing (0..1, RIVER_BANK_SWING) at a
	## point on the side `r` (its signed distance) is: each side its own.
	func _bank_swing(x: float, z: float, r: float) -> float:
		var b := RIVER_SIDE/RIVER_BANK_SIZE
		var o := Vector2(417.0,91.0) if r >= 0.0 else Vector2(-2203.0,1777.0)
		return clampf(_river_side.get_noise_2d(x*b+o.x,z*b+o.y)*0.9+0.5,0.0,1.0)

	## How far into its mouth a river is whose level, unclamped, stands `lv` m
	## over the sea: 0 upstream, 1 at the sea and past it (RIVER_MOUTH_RISE).
	func _mouth(lv: float) -> float:
		if river_mouth <= 0.0: return 0.0
		return 1.0-smoothstep(0.0,RIVER_MOUTH_RISE,lv)

	## A river's level (m over the sea) from its unclamped `lv`: never under
	## the sea, and at a mouth easing into it flat (RIVER_MOUTH_EASE; a soft
	## floor, the same as `maxf(lv,0)` past the ease either side).
	func _mouth_level(lv: float) -> float:
		if river_mouth <= 0.0: return maxf(lv,0.0)
		var e := RIVER_MOUTH_EASE
		if lv >= e: return lv
		if lv <= -e: return 0.0
		return (lv+e)*(lv+e)/(4.0*e)

	## The continents' level (m over the sea) at a point, as `_broad` starts.
	func _lowland(x: float, z: float) -> float:
		var b := _continent.get_noise_2d(x,z)*r_continent_swing*2.0+r_continent_lift
		if b > 0.0: b = r_lowland*(1.0-exp(-b/r_lowland))
		return b

	## The valley noise at a world point, through its warp (as `_broad` reads it).
	func _valley_at(x: float, z: float) -> float:
		var vx := x+_valley_warp.get_noise_2d(x,z)*r_valley_warp_move
		var vz := z+_valley_warp.get_noise_2d(x-4111.0,z+2027.0)*r_valley_warp_move
		return _valley.get_noise_2d(vx,vz)

	## --- The carve -------------------------------------------------------------

	## The broad land's height and slope at lattice node (i, j), cached:
	## Vector3(world height, d/dx, d/dz). The caches are direct-mapped on
	## LAT_SLOTS^2 slots (a chunk spans fewer nodes, so it never evicts its own).
	func _node(i: int, j: int) -> Vector3:
		var slot := (i&(LAT_SLOTS-1))+(j&(LAT_SLOTS-1))*LAT_SLOTS
		var key := (i<<32)^(j&0xFFFFFFFF)
		if _node_key[slot] == key and _node_set[slot] == 1:
			return Vector3(_node_v[slot*3],_node_v[slot*3+1],_node_v[slot*3+2])
		var g := CARVE_GRID
		var hx0 := _lat_h(i-1,j)
		var hx1 := _lat_h(i+1,j)
		var hz0 := _lat_h(i,j-1)
		var hz1 := _lat_h(i,j+1)
		var v := Vector3(_lat_h(i,j),(hx1-hx0)/(2.0*g),(hz1-hz0)/(2.0*g))
		_node_key[slot] = key
		_node_set[slot] = 1
		_node_v[slot*3] = v.x
		_node_v[slot*3+1] = v.y
		_node_v[slot*3+2] = v.z
		return v

	func _lat_h(i: int, j: int) -> float:
		var slot := (i&(LAT_SLOTS-1))+(j&(LAT_SLOTS-1))*LAT_SLOTS
		var key := (i<<32)^(j&0xFFFFFFFF)
		if _h_key[slot] == key and _h_set[slot] == 1: return _h_v[slot]
		var h := _broad(i*CARVE_GRID,j*CARVE_GRID).x
		_h_key[slot] = key
		_h_set[slot] = 1
		_h_v[slot] = h
		return h

	## The broad land's height and slope at any point, eased between the
	## lattice's nodes: Vector3(height, d/dx, d/dz).
	func _broad_slope(x: float, z: float) -> Vector3:
		if _h_set.is_empty():
			var slots := LAT_SLOTS*LAT_SLOTS
			_node_key.resize(slots)
			_node_set.resize(slots)
			_node_v.resize(slots*3)
			_h_key.resize(slots)
			_h_set.resize(slots)
			_h_v.resize(slots)
		var fx := x/CARVE_GRID
		var fz := z/CARVE_GRID
		var i := floori(fx)
		var j := floori(fz)
		var u := fx-i
		var v := fz-j
		if i != _bs_key.x or j != _bs_key.y:
			_bs_key = Vector2i(i,j)
			_bs_00 = _node(i,j)
			_bs_10 = _node(i+1,j)
			_bs_01 = _node(i,j+1)
			_bs_11 = _node(i+1,j+1)
		return _bs_00.lerp(_bs_10,u).lerp(_bs_01.lerp(_bs_11,u),v)

	## The 3x3 block cells round cell (ci, cj), each (x, z, height, slope x,
	## slope z, lift), kept while the samples stay in that cell.
	func _facet_cells(ci: int, cj: int, salt: int) -> PackedFloat32Array:
		if ci == _fc_key.x and cj == _fc_key.y: return _fc
		_fc_key = Vector2i(ci,cj)
		_fc.resize(54)
		var n := 0
		for dj in range(-1,2):
			for di in range(-1,2):
				var hh := _hash(ci+di,cj+dj,salt)
				var cx := (ci+di+0.1+0.8*_rand(hh,1))*FACET_CELL
				var cz := (cj+dj+0.1+0.8*_rand(hh,2))*FACET_CELL
				var c := _broad_slope(cx,cz)
				var cg := Vector2(c.y,c.z)
				var cl := cg.length()
				cg += Vector2(_rand(hh,3)-0.5,_rand(hh,4)-0.5)*2.0*FACET_TILT*cl
				_fc[n] = cx
				_fc[n+1] = cz
				_fc[n+2] = c.x
				_fc[n+3] = cg.x
				_fc[n+4] = cg.y
				_fc[n+5] = (_rand(hh,5)-0.5)*2.0*FACET_STEP*smoothstep(0.2,0.8,cl)
				n += 6
		return _fc

	## Gully size `o`'s four lattice corners round (i, j), each (wave number,
	## phase), kept while the samples stay in that cell.
	func _gully_cells(o: int, i: int, j: int, salt: int) -> PackedFloat32Array:
		var got: PackedFloat32Array = _gc[o]
		if _gc_key[o] == Vector2i(i,j): return got
		_gc_key[o] = Vector2i(i,j)
		var size: float = GULLIES[o].x
		for c in 4:
			var hh := _hash(i+(c&1),j+(c>>1),salt+o*1013)
			got[c*2] = TAU/(size*(1.0+(_rand(hh,1)-0.5)*2.0*GULLY_JITTER))
			got[c*2+1] = _rand(hh,2)*TAU
		return got

	static func _hash(i: int, j: int, salt: int) -> int:
		var h := (i*73856093)^(j*19349663)^(salt*83492791)
		h = (h^(h>>13))*1274126177
		h = (h^(h>>16))*1103515245
		return (h^(h>>15))&0xFFFFFF

	static func _rand(h: int, k: int) -> float:
		return float(((h*(k*2654435761+1))>>7)&0xFFFF)/65535.0

	## How much of a size (m) the chunk's grid can show.
	func _keep(size: float) -> float:
		if detail <= 1.0: return 1.0
		return smoothstep(CARVE_FADE.x,CARVE_FADE.y,size/detail)

	## The carved height at a point whose broad height is `h` (world).
	func _carve(x: float, z: float, h: float, meadow: float, mountain: float, floor_y: float) -> float:
		var bs := _broad_slope(x,z)
		var slope := Vector2(bs.y,bs.z)
		var steep := slope.length()
		var mask := smoothstep(CARVE_SLOPE.x,CARVE_SLOPE.y,steep)*smoothstep(CARVE_MOUNTAIN.x,CARVE_MOUNTAIN.y,mountain)*(1.0-smoothstep(0.2,0.5,meadow))*minf(carve,2.0)
		if mask <= 0.0: return h
		var salt := seed*31+7
		# Blocks: each Voronoi cell's own plane.
		var fk := _keep(FACET_CELL)*FACET_KEEP*minf(mask,1.0)*minf(carve_blocks,1.0/FACET_KEEP)
		var g := slope
		if fk > 0.0:
			var cells := _facet_cells(floori(x/FACET_CELL),floori(z/FACET_CELL),salt)
			var sum := 0.0
			var plane := 0.0
			var gsx := 0.0
			var gsz := 0.0
			for n in range(0,54,6):
				var dx := x-cells[n]
				var dz := z-cells[n+1]
				var w := exp(-FACET_EDGE*(dx*dx+dz*dz))
				if w < 1e-3: continue
				plane += w*(cells[n+2]+cells[n+3]*dx+cells[n+4]*dz+cells[n+5])
				gsx += w*cells[n+3]
				gsz += w*cells[n+4]
				sum += w
			var gsum := Vector2(gsx,gsz)
			if sum > 0.0:
				h = lerpf(h,plane/sum,fk)
				g = g.lerp(gsum/sum,fk)
		# Ledges: benches cut back into the face where the band allows.
		var bk := minf(_keep(BENCH)*mask*smoothstep(0.2,0.55,_bench_band.get_noise_2d(x,z))*carve_ledges,1.0)
		if bk > 0.0:
			var warp := _bench_warp.get_noise_2d(x,z)*BENCH*BENCH_WARP
			var y := (h-SEA_Y+warp)/BENCH
			var f := y-floorf(y)
			var stepped := (floorf(y)+smoothstep(BENCH_FLAT,1.0,f))*BENCH-warp+SEA_Y
			h = lerpf(h,stepped,bk)
			# The inner corner under the riser, the lip over the one below.
			last_cavity = maxf(last_cavity,bk*(1.0-smoothstep(0.0,0.18,absf(f-BENCH_FLAT-0.04))))
			last_ridge = maxf(last_ridge,bk*(1.0-smoothstep(0.0,0.1,minf(f,1.0-f)))*0.8)
		# Gullies down the fall line, biggest first; each size follows the
		# slope the last one left.
		for o in GULLIES.size():
			var gl: Vector2 = GULLIES[o]
			var gk := _keep(gl.x)*mask*carve_gullies
			if gk <= 0.0: continue
			var glen := g.length()
			if glen < 1e-4: break
			var down := g/glen
			var across := Vector2(-down.y,down.x)
			var lx := x/gl.x
			var lz := z/gl.x
			var i := floori(lx)
			var j := floori(lz)
			var u := lx-i
			var v := lz-j
			u = u*u*u*(u*(u*6.0-15.0)+10.0)
			v = v*v*v*(v*(v*6.0-15.0)+10.0)
			# The four corners' waves, unrolled (the hot loop of a chunk build).
			var corner := _gully_cells(o,i,j,salt)
			var sz := gl.x
			var base := x*across.x+z*across.y-sz*(i*across.x+j*across.y)
			var a0 := base*corner[0]+corner[1]
			var a1 := (base-sz*across.x)*corner[2]+corner[3]
			var a2 := (base-sz*across.y)*corner[4]+corner[5]
			var a3 := (base-sz*(across.x+across.y))*corner[6]+corner[7]
			var w0 := (1.0-u)*(1.0-v)
			var w1 := u*(1.0-v)
			var w2 := (1.0-u)*v
			var w3 := u*v
			var wave := w0*cos(a0)+w1*cos(a1)+w2*cos(a2)+w3*cos(a3)
			var dwave := -(w0*sin(a0)*corner[0]+w1*sin(a1)*corner[2]+w2*sin(a2)*corner[4]+w3*sin(a3)*corner[6])
			# Gullies start and stop along their run.
			var amp := smoothstep(-0.25,0.35,_gully_amp.get_noise_2d(x/sz*0.35+o*97.0,z/sz*0.35-o*61.0))
			if amp <= 0.0: continue
			var groove := clampf((1.0-wave)*0.5,0.0,1.0)
			var gp1 := pow(groove,GULLY_SHARP-1.0)
			var gp := gp1*groove
			var depth := gl.y*gk*amp*clampf(steep,0.6,1.6)
			var weight: float = GULLY_SHADE[o]*gk*amp
			var rim := 1.0-groove
			last_cavity = maxf(last_cavity,weight*gp)
			last_ridge = maxf(last_ridge,weight*rim*rim*rim)
			h -= depth*gp
			g += across*(depth*GULLY_SHARP*gp1*0.5*dwave)
		if floor_y > -INF: h = maxf(h,floor_y)
		return h

	## Round one's land (--old-land), exactly.
	func _old_sample(x: float, z: float) -> Vector2:
		var base := _continent.get_noise_2d(x,z)*r_continent_swing*2.0+r_continent_lift
		if base > 0.0: base = r_lowland*(1.0-exp(-base/r_lowland))
		var inland := smoothstep(-6.0,18.0,base)
		var h := base+_hills.get_noise_2d(x,z)*r_hill_tall*2.0*(0.35+0.65*inland)
		var mountain := smoothstep(MOUNTAIN_BAND.x,MOUNTAIN_BAND.y,_mask.get_noise_2d(x,z))*inland
		if mountain > 0.0:
			var ridge := _ridges.get_noise_2d(x,z)*0.5+0.5
			h += ridge*ridge*MOUNTAIN_TALL*mountain
		var meadow := smoothstep(r_meadow_band.x,r_meadow_band.y,_meadows.get_noise_2d(x,z))*inland*(1.0-mountain)
		if meadow > 0.0:
			var flat := maxf(base+(h-base)*r_meadow_keep,r_meadow_above)
			h = lerpf(h,flat,meadow)
		if absf(h) < BEACH*2.0: h = h*lerpf(0.45,1.0,smoothstep(0.0,BEACH*2.0,absf(h)))
		return Vector2(SEA_Y+h,meadow)

	## The land's shape at a world XZ point: {height, meadow, mountain, inland,
	## valley (distance to a valley's line, INF where none reaches), half, side,
	## across} (see `last_mountain`). Round one's land has no ranges or valleys.
	func shape(x: float, z: float) -> Dictionary:
		last_mountain = 0.0
		last_valley = INF
		last_inland = 0.0
		var s := sample(x,z)
		return {"height":s.x,"meadow":s.y,"mountain":last_mountain,"inland":last_inland,"valley":last_valley,"half":last_half,"side":last_side,"across":last_across,
			"river":last_river,"river_r":last_river_r,"river_w":last_river_w,"river_y":last_river_y}

	## The river's water level (world y) where a point is on a river's water,
	## else NAN (the sea is not a river: the estuary's level is the sea's).
	func river_y(x: float, z: float) -> float:
		sample(x,z)
		if last_river < 0.0 and river_drawn() > SEA_Y+0.05: return river_drawn()
		return NAN

	## The river's water as the ground shader draws it, from the last `sample`
	## (world y): its level, sunk under the sea's at a mouth (RIVER_MOUTH_SINK).
	func river_drawn() -> float:
		if river_mouth <= 0.0 or last_river_y == -INF: return last_river_y
		var over := last_river_y-SEA_Y
		return last_river_y-(RIVER_BED+RIVER_MOUTH_DEEP)*minf(river_mouth,1.0)*(1.0-smoothstep(0.0,RIVER_MOUTH_SINK,over))

	## How still the sea's swell lies at the point the last `sample` read: 1 in
	## a river's channel and just past its edge (the sea reaching up a mouth
	## lies calm there), 0 off it or with --river-mouth=0. The sea's depth map
	## carries it (EndlessSea), and the flight's skim reads it (`sea_calm`).
	func calm_here() -> float:
		if river_mouth <= 0.0 or rivers <= 0.0 or last_river_w <= 0.0: return 0.0
		return smoothstep(0.5,3.0,last_river_w)*(1.0-smoothstep(2.0,12.0,last_river))

	## `calm_here` at a world XZ point.
	func sea_calm(x: float, z: float) -> float:
		sample(x,z)
		return calm_here()

	## The world height at a world XZ point.
	func height(x: float, z: float) -> float:
		return sample(x,z).x

	## The snow line over the sea for this land (round one's under --old-land).
	func snow_line() -> float:
		return 95.0 if old_land else r_snow

	## The ground's colour at a world point: its height over the sea, its
	## slope (the normal's up) and its meadow.
	func colour(x: float, z: float, y: float, up: float, meadow: float) -> Color:
		var over := y-SEA_Y
		if over < -0.5: return SEABED.lerp(SAND,clampf(1.0+over/6.0,0.0,1.0))
		var grass := GRASS.lerp(GRASS_DRY,clampf(_tint.get_noise_2d(x,z)*0.9+0.45,0.0,1.0))
		grass = grass.lerp(MEADOW,meadow)
		var c := SAND.lerp(grass,smoothstep(BEACH*0.6,BEACH*1.4,over))
		c = c.lerp(ROCK,smoothstep(0.86,0.72,up))
		var snow := snow_line()
		if over > snow-12.0: c = c.lerp(SNOW_COLOUR,smoothstep(snow-12.0,snow+6.0,over)*smoothstep(0.62,0.8,up))
		return c
