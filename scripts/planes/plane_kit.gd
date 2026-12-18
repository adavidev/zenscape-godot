extends RefCounted
## Code-built art for the seaplanes, at true scale (metres), of the years
## just before the Great War, when aeroplanes first went to sea:
##
##   floatplane   after the Short "Folder" seaplanes of 1913-14 (the type
##                the cross-channel steamers turned seaplane carriers took
##                to sea): a fabric-covered box-girder fuselage, a tractor
##                engine in a nickel cowl, two-bay wings of doped linen on
##                spruce spars that fold back about hinges on the rear spar
##                (so two stow side by side on a ship's after deck), two
##                long varnished main floats and a tail float.
##   flying_boat  after Curtiss's flying boats of 1912-14: a varnished
##                mahogany hull with a planing step and side-by-side open
##                cockpit, unequal-span wings (the upper one's tips braced
##                by king posts), a pusher engine between the wings with its
##                radiator, a tail on the hull's upswept after body, and
##                wing-tip floats.
##
## Plane space: the nose to -z, +y up, the origin on the design waterline
## (the water's surface when she floats at rest), amidships of her floats or
## hull, as the buoyant body's frame (scripts/planes/float_body.gd).
## Timber, linen, iron and paint go through the balloons' gear shader as the
## airships do (the vertex colour is the tint); each piece is one ArrayMesh.
##
##   floatplane(l)   {body, wing_l, wing_r, prop, hinge_l, hinge_r, prop_at}
##                   the wings are separate so they can fold (hinge points
##                   in plane space; fold by turning +-90 degrees about y)
##   flying_boat(l)  {body, prop, prop_at}
##   slipway(...)    a timber shed and slip down to the water
##   buoy()          a mooring buoy

const AK = preload("res://scripts/city/airships/airship_kit.gd")

const LINEN := Color(0.90, 0.85, 0.70)
const LINEN_SHADE := Color(0.80, 0.74, 0.58)
const SPRUCE := Color(0.70, 0.52, 0.30)
const MAHOGANY := Color(0.42, 0.20, 0.10)
const VARNISH := Color(0.55, 0.34, 0.17)
const NICKEL := Color(0.62, 0.63, 0.62)
const IRON := Color(0.20, 0.20, 0.21)
const WIRE := Color(0.30, 0.30, 0.31)
const LEATHER := Color(0.30, 0.18, 0.10)
const BRASS := Color(0.74, 0.60, 0.30)
const COCKPIT := Color(0.08, 0.07, 0.06)
const TIMBER := Color(0.46, 0.33, 0.21)
const TIMBER_DARK := Color(0.30, 0.22, 0.14)
const TARRED := Color(0.16, 0.14, 0.12)
const SLATE := Color(0.34, 0.36, 0.38)

## Each livery a plane's dress: the floats' or hull's finish, a painted band
## on them, the struts, the rudder's stripes and the wing-tip colour (most
## were plain linen; some were doped buff or had coloured tips).
const LIVERIES: Array = [
	{"name": "Naval", "float": Color(0.55, 0.56, 0.55), "band": Color(0.16, 0.18, 0.22), "strut": SPRUCE,
		"rudder": [Color(0.18, 0.24, 0.45), Color(0.92, 0.9, 0.86), Color(0.62, 0.16, 0.12)], "tips": LINEN, "linen": LINEN},
	{"name": "Varnished", "float": VARNISH, "band": Color(0.85, 0.8, 0.66), "strut": SPRUCE,
		"rudder": [Color(0.85, 0.8, 0.66), MAHOGANY, Color(0.85, 0.8, 0.66)], "tips": LINEN, "linen": LINEN},
	{"name": "Island mail", "float": Color(0.9, 0.88, 0.82), "band": Color(0.18, 0.3, 0.48), "strut": VARNISH,
		"rudder": [Color(0.18, 0.3, 0.48), Color(0.9, 0.88, 0.82), Color(0.18, 0.3, 0.48)], "tips": Color(0.18, 0.3, 0.48), "linen": Color(0.92, 0.88, 0.76)},
	{"name": "Buff", "float": MAHOGANY, "band": Color(0.75, 0.6, 0.3), "strut": VARNISH,
		"rudder": [Color(0.62, 0.16, 0.12), Color(0.92, 0.9, 0.86), Color(0.62, 0.16, 0.12)], "tips": Color(0.62, 0.16, 0.12), "linen": Color(0.84, 0.74, 0.54)},
]

## Floatplane dimensions.
const FP_SPAN := 17.0
const FP_CHORD := 1.9
const FP_LOWER_Y := 1.75
const FP_UPPER_Y := 3.65
const FP_CENTRE := 1.2           ## half-width of the centre section (hinges)
const FP_LE := -1.4              ## leading edge z
const FP_FLOAT_X := 1.45
const FP_FLOAT_LEN := 5.8
const FP_FLOAT_Z := -0.5         ## middle of the main floats
const FP_PROP_AT := Vector3(0.0, 2.35, -4.15)
const FP_PROP_R := 1.35
## Flying boat dimensions.
const FB_UPPER := 6.9
const FB_LOWER := 4.8
const FB_CHORD := 1.6
const FB_LOWER_Y := 1.15
const FB_UPPER_Y := 2.95
const FB_LE := -0.9
const FB_PROP_AT := Vector3(0.0, 2.05, 1.55)
const FB_PROP_R := 1.2

static var _cache: Dictionary = {}

static func livery(k: int) -> Dictionary:
	return LIVERIES[posmod(k, LIVERIES.size())]

## --- The floatplane -------------------------------------------------------------

static func floatplane(lv := 0) -> Dictionary:
	return _floatplane_from(livery(lv), "fp%d" % lv)

## A service floatplane for a navy's air arm (scripts/walkers/air_wing.gd),
## after the Short Admiralty seaplanes of 1913-14: the same machine in
## service dress, grey floats banded in the nation's colour, the rudder
## striped in it, coloured wing tips and a cockade on each side of the
## fuselage; the observer's gun and the bombs are separate (arms()).
static func military(nation: Color) -> Dictionary:
	var key := "mil" + nation.to_html(false)
	if _cache.has(key): return _cache[key]
	var white := Color(0.92, 0.9, 0.86)
	var L := {"name": "Service", "float": Color(0.47, 0.49, 0.48), "band": nation, "strut": VARNISH,
		"rudder": [nation, white, nation], "tips": nation, "linen": Color(0.84, 0.8, 0.66), "cockade": nation}
	return _floatplane_from(L, key)

## The observer's gun (a water-jacketed Maxim on a pillar mount, pivot at
## its trunnion, barrel to -z) and a 20 lb bomb (nose to -z), each one mesh;
## `gun_at` where the trunnion sits over the rear cockpit, `bombs_at` the
## four places on the rack under the fuselage, between the floats.
static func arms() -> Dictionary:
	if _cache.has("arms"): return _cache.arms
	var st := AK._begin()
	AK._box(st, Vector3(-0.09, -0.1, -0.12), Vector3(0.09, 0.09, 0.32), IRON)
	AK._cyl(st, Vector3(0.0, 0.0, -0.12), 0.075, 0.75, Color(0.32, 0.33, 0.3), 8, Vector3.FORWARD)
	AK._cyl(st, Vector3(0.0, 0.0, -0.87), 0.025, 0.2, IRON, 6, Vector3.FORWARD)
	AK._beam(st, Vector3(0.0, -0.05, 0.3), Vector3(0.0, -0.18, 0.55), 0.06, IRON)
	AK._box(st, Vector3(0.09, -0.12, -0.05), Vector3(0.2, 0.02, 0.15), Color(0.42, 0.34, 0.2))
	var gun := AK._end(st)
	var sb := AK._begin()
	AK._cyl(sb, Vector3(0.0, 0.0, -0.32), 0.1, 0.62, Color(0.3, 0.31, 0.29), 8, Vector3.BACK)
	AK._cyl(sb, Vector3(0.0, 0.0, -0.32), 0.07, 0.1, Color(0.3, 0.31, 0.29), 8, Vector3.FORWARD)
	AK._cyl(sb, Vector3(0.0, 0.0, -0.1), 0.102, 0.05, Color(0.62, 0.16, 0.12), 8, Vector3.BACK)
	for k in 4:
		var a := k * PI * 0.5
		var d := Vector3(cos(a), sin(a), 0.0) * 0.16
		_quad_both(sb, Vector3(0, 0, 0.18), d + Vector3(0, 0, 0.22), d + Vector3(0, 0, 0.42), Vector3(0, 0, 0.42), Color(0.3, 0.31, 0.29))
	var bomb := AK._end(sb)
	var out := {"gun": gun, "gun_at": Vector3(0.0, 3.35, 0.15), "bomb": bomb,
		"bombs_at": [Vector3(-0.3, 1.42, -1.3), Vector3(0.3, 1.42, -1.3), Vector3(-0.3, 1.42, -0.2), Vector3(0.3, 1.42, -0.2)]}
	_cache["arms"] = out
	return out

static func _floatplane_from(L: Dictionary, key: String) -> Dictionary:
	if _cache.has(key): return _cache[key]
	var st := AK._begin()
	# Main floats: long, flat-bottomed, a stepped planing bottom and an
	# upturned bow; a painted band at the step.
	for side: float in [-1.0, 1.0]:
		_float(st, Vector3(side * FP_FLOAT_X, 0.0, FP_FLOAT_Z), FP_FLOAT_LEN, 0.82, 0.62, 0.34, L.float, L.band)
	# The tail float.
	_float(st, Vector3(0.0, 0.25, 6.6), 1.7, 0.5, 0.36, 0.16, L.float, L.band)
	# Float struts: two inverted Vs a side up to the fuselage and lower wing.
	var s_col: Color = L.strut
	for side: float in [-1.0, 1.0]:
		var x := side * FP_FLOAT_X
		for z: float in [-2.4, 0.5]:
			AK._beam(st, Vector3(x, 0.55, z), Vector3(side * 0.45, FP_LOWER_Y - 0.1, z + 0.2), 0.09, s_col)
			AK._beam(st, Vector3(x, 0.55, z), Vector3(x, FP_LOWER_Y, z + 0.2), 0.09, s_col)
		AK._beam(st, Vector3(x, 0.6, -2.4), Vector3(x, 0.6, 0.5), 0.06, s_col)
		AK._beam(st, Vector3(x, 0.6, -2.2), Vector3(-x, 0.6, 0.3), 0.04, WIRE)
	AK._beam(st, Vector3(0.0, 0.42, 6.6), Vector3(0.0, 1.55, 6.3), 0.07, s_col)
	# The fuselage: fabric over a box girder, deep at the engine, tapering to
	# the stern post.
	var lin: Color = L.linen
	_loft(st, [
		[-4.0, 0.34, 2.55, 2.15, 2.05],
		[-3.6, 0.5, 2.8, 1.95, 1.85],
		[-2.6, 0.52, 2.85, 1.75, 1.7],
		[0.5, 0.5, 2.78, 1.7, 1.66],
		[3.5, 0.34, 2.6, 1.85, 1.83],
		[7.3, 0.08, 2.35, 2.12, 2.1],
	], lin, [-4.0, -2.4, NICKEL])
	# Cockpits, a leather coaming each, and the windscreen.
	for z: float in [-1.6, 0.0]:
		AK._box(st, Vector3(-0.38, 2.78, z - 0.42), Vector3(0.38, 2.86, z + 0.42), COCKPIT)
		AK._beam(st, Vector3(-0.4, 2.87, z - 0.45), Vector3(0.4, 2.87, z - 0.45), 0.07, LEATHER)
		AK._beam(st, Vector3(-0.4, 2.87, z + 0.45), Vector3(0.4, 2.87, z + 0.45), 0.07, LEATHER)
	# The engine: a nickel cowl over the cylinders, exhaust stacks, radiator.
	AK._box(st, Vector3(-0.5, 2.2, -4.05), Vector3(0.5, 2.9, -3.0), NICKEL)
	for k in 3:
		AK._beam(st, Vector3(0.52, 2.5, -3.8 + k * 0.32), Vector3(0.55, 3.15, -3.75 + k * 0.32), 0.08, IRON)
	AK._box(st, Vector3(-0.45, 2.9, -3.55), Vector3(0.45, 3.45, -3.3), Color(0.5, 0.42, 0.28))
	AK._cyl(st, Vector3(0.0, FP_PROP_AT.y, -4.0), 0.14, 0.2, BRASS, 8, Vector3.FORWARD)
	# Centre section: the wings over the fuselage, cabane struts.
	_wing(st, Vector3(-FP_CENTRE, FP_UPPER_Y, FP_LE), Vector3(FP_CENTRE, FP_UPPER_Y, FP_LE), FP_CHORD, lin)
	_wing(st, Vector3(-FP_CENTRE, FP_LOWER_Y, FP_LE), Vector3(FP_CENTRE, FP_LOWER_Y, FP_LE), FP_CHORD, lin)
	for x: float in [-0.5, 0.5]:
		for z: float in [FP_LE + 0.3, FP_LE + FP_CHORD - 0.3]:
			AK._beam(st, Vector3(x, 2.75, z), Vector3(x * 1.6, FP_UPPER_Y, z), 0.07, s_col)
	# The tail: tailplane and elevators, fin, a striped rudder.
	_wing(st, Vector3(-1.1, 2.3, 5.9), Vector3(1.1, 2.3, 5.9), 1.5, lin)
	_quad_both(st, Vector3(0.0, 2.35, 6.3), Vector3(0.0, 3.35, 6.8), Vector3(0.0, 3.35, 7.1), Vector3(0.0, 2.35, 7.1), lin)
	var rc: Array = L.rudder
	for k in 3:
		var z0 := 7.1 + k * 0.28
		_quad_both(st, Vector3(0.0, 1.95, z0), Vector3(0.0, 3.4, z0), Vector3(0.0, 3.4, z0 + 0.28), Vector3(0.0, 1.95, z0 + 0.28), rc[k])
	if L.has("cockade"):
		# Service dress: a cockade on each side of the fuselage aft, the
		# observer's pillar mount in the rear cockpit and the bomb rack
		# slung under the fuselage between the floats.
		for side: float in [-1.0, 1.0]:
			AK._cyl(st, Vector3(side * 0.37, 2.2, 3.2), 0.34, 0.03, L.cockade, 12, Vector3(side, 0.0, 0.0))
			AK._cyl(st, Vector3(side * 0.39, 2.2, 3.2), 0.21, 0.03, Color(0.92, 0.9, 0.86), 12, Vector3(side, 0.0, 0.0))
			AK._cyl(st, Vector3(side * 0.41, 2.2, 3.2), 0.09, 0.03, L.cockade.darkened(0.2), 10, Vector3(side, 0.0, 0.0))
		AK._beam(st, Vector3(0.0, 2.7, 0.15), Vector3(0.0, 3.3, 0.15), 0.07, IRON)
		for x: float in [-0.3, 0.3]:
			AK._beam(st, Vector3(x, 1.55, -1.8), Vector3(x, 1.55, 0.3), 0.06, IRON)
			AK._beam(st, Vector3(x, 1.55, -1.6), Vector3(x * 0.6, 1.72, -1.6), 0.04, IRON)
			AK._beam(st, Vector3(x, 1.55, 0.1), Vector3(x * 0.6, 1.72, 0.1), 0.04, IRON)
	var body := AK._end(st)
	var wl := _fp_wing(-1.0, L)
	var wr := _fp_wing(1.0, L)
	var out := {"body": body, "wing_l": wl, "wing_r": wr, "prop": propeller(FP_PROP_R),
		"hinge_l": Vector3(-FP_CENTRE, 0.0, FP_LE + FP_CHORD - 0.12), "hinge_r": Vector3(FP_CENTRE, 0.0, FP_LE + FP_CHORD - 0.12),
		"prop_at": FP_PROP_AT, "span": FP_SPAN, "kind": "floatplane"}
	_cache[key] = out
	return out

## One outer wing (upper and lower panels, their interplane struts and wires),
## built in place (the hinge is the node's pivot: see floatplane()).
static func _fp_wing(side: float, L: Dictionary) -> ArrayMesh:
	var st := AK._begin()
	var lin: Color = L.linen
	var x0 := side * FP_CENTRE
	var x1 := side * FP_SPAN * 0.5
	for y: float in [FP_UPPER_Y, FP_LOWER_Y]:
		var tip_x := x1 if y == FP_UPPER_Y else x1 - side * 1.4
		_wing(st, Vector3(x0, y, FP_LE), Vector3(tip_x - side * 0.6, y, FP_LE), FP_CHORD, lin)
		_wing(st, Vector3(tip_x - side * 0.6, y, FP_LE), Vector3(tip_x, y, FP_LE + 0.15), FP_CHORD - 0.15, L.tips)
	# Two bays of struts and the flying and landing wires between them.
	var s_col: Color = L.strut
	var bays := [x0 + side * 3.2, x0 + side * 6.4]
	var prev := x0
	for bx: float in bays:
		for z: float in [FP_LE + 0.35, FP_LE + FP_CHORD - 0.35]:
			AK._beam(st, Vector3(bx, FP_LOWER_Y + 0.05, z), Vector3(bx, FP_UPPER_Y - 0.05, z), 0.07, s_col)
		var zm := FP_LE + FP_CHORD * 0.5
		AK._beam(st, Vector3(prev, FP_LOWER_Y, zm), Vector3(bx, FP_UPPER_Y, zm), 0.025, WIRE)
		AK._beam(st, Vector3(prev, FP_UPPER_Y, zm), Vector3(bx, FP_LOWER_Y, zm), 0.025, WIRE)
		prev = bx
	return AK._end(st)

## --- The flying boat -----------------------------------------------------------

static func flying_boat(lv := 0) -> Dictionary:
	var key := "fb%d" % lv
	if _cache.has(key): return _cache[key]
	var L := livery(lv)
	var st := AK._begin()
	var hull: Color = L.float
	if hull == Color(0.55, 0.56, 0.55): hull = Color(0.4, 0.42, 0.42)
	# The hull: a V bottom with hard chines, a step under the wings, the after
	# body sweeping up to the tail.  [z, half-width, deck, chine, keel]
	_loft(st, [
		[-4.1, 0.08, 0.75, 0.62, 0.55],
		[-3.7, 0.42, 0.9, 0.18, 0.02],
		[-2.6, 0.55, 0.98, -0.12, -0.28],
		[-0.6, 0.56, 1.0, -0.16, -0.32],
		[0.7, 0.55, 1.0, -0.14, -0.3],
		[0.75, 0.53, 1.0, 0.06, -0.06],
		[2.4, 0.4, 1.05, 0.32, 0.22],
		[4.0, 0.22, 1.2, 0.74, 0.68],
		[5.0, 0.1, 1.35, 1.12, 1.1],
	], hull, [-3.7, -3.2, L.band])
	# A white boot-top line at the chine, the deck's varnished mahogany.
	AK._box(st, Vector3(-0.4, 0.99, -3.4), Vector3(0.4, 1.03, 0.6), MAHOGANY)
	# Side-by-side cockpit, a coaming, the windscreen.
	AK._box(st, Vector3(-0.5, 1.0, -2.3), Vector3(0.5, 1.06, -1.2), COCKPIT)
	AK._beam(st, Vector3(-0.52, 1.1, -2.32), Vector3(0.52, 1.1, -2.32), 0.08, LEATHER)
	_quad_both(st, Vector3(-0.45, 1.05, -2.45), Vector3(0.45, 1.05, -2.45), Vector3(0.45, 1.45, -2.25), Vector3(-0.45, 1.45, -2.25), Color(0.6, 0.66, 0.66))
	# Wings: the lower on the hull's deck, the upper with its overhang.
	var lin: Color = L.linen
	_wing(st, Vector3(-FB_LOWER, FB_LOWER_Y, FB_LE), Vector3(FB_LOWER, FB_LOWER_Y, FB_LE), FB_CHORD, lin)
	_wing(st, Vector3(-FB_UPPER, FB_UPPER_Y, FB_LE), Vector3(FB_UPPER, FB_UPPER_Y, FB_LE), FB_CHORD, lin)
	for side: float in [-1.0, 1.0]:
		_wing(st, Vector3(side * (FB_UPPER - 0.5), FB_UPPER_Y + 0.01, FB_LE), Vector3(side * FB_UPPER, FB_UPPER_Y + 0.01, FB_LE), FB_CHORD, L.tips)
	var s_col: Color = L.strut
	for side: float in [-1.0, 1.0]:
		for bx: float in [0.7, 2.6, 4.6]:
			for z: float in [FB_LE + 0.3, FB_LE + FB_CHORD - 0.3]:
				AK._beam(st, Vector3(side * bx, FB_LOWER_Y, z), Vector3(side * bx, FB_UPPER_Y, z), 0.07, s_col)
		var zm := FB_LE + FB_CHORD * 0.5
		AK._beam(st, Vector3(side * 0.7, FB_LOWER_Y, zm), Vector3(side * 2.6, FB_UPPER_Y, zm), 0.025, WIRE)
		AK._beam(st, Vector3(side * 2.6, FB_LOWER_Y, zm), Vector3(side * 4.6, FB_UPPER_Y, zm), 0.025, WIRE)
		# King post over the outer strut, wires out to the overhang's tip.
		AK._beam(st, Vector3(side * 4.6, FB_UPPER_Y, zm), Vector3(side * 4.6, FB_UPPER_Y + 0.8, zm), 0.06, s_col)
		AK._beam(st, Vector3(side * 4.6, FB_UPPER_Y + 0.8, zm), Vector3(side * FB_UPPER, FB_UPPER_Y, zm), 0.025, WIRE)
		# The wing-tip float under the lower wing's tip.
		_float(st, Vector3(side * (FB_LOWER - 0.4), 0.28, FB_LE + FB_CHORD * 0.5), 1.2, 0.36, 0.3, 0.0, L.float, L.band)
		AK._beam(st, Vector3(side * (FB_LOWER - 0.4), 0.55, FB_LE + 0.5), Vector3(side * (FB_LOWER - 0.4), FB_LOWER_Y, FB_LE + 0.4), 0.05, s_col)
		AK._beam(st, Vector3(side * (FB_LOWER - 0.4), 0.55, FB_LE + 1.1), Vector3(side * (FB_LOWER - 0.4), FB_LOWER_Y, FB_LE + 1.2), 0.05, s_col)
	# The engine between the wings: a V8 on bearers, its radiator ahead, the
	# gravity tank under the upper wing.
	AK._box(st, Vector3(-0.32, 1.75, -0.2), Vector3(0.32, 2.35, 1.3), IRON)
	AK._box(st, Vector3(-0.38, 1.7, -0.55), Vector3(0.38, 2.45, -0.3), Color(0.5, 0.42, 0.28))
	AK._cyl(st, Vector3(0.0, 2.7, -0.6), 0.2, 1.2, NICKEL, 8, Vector3.BACK)
	for x: float in [-0.25, 0.25]:
		AK._beam(st, Vector3(x, FB_LOWER_Y, -0.3), Vector3(x, 1.75, -0.2), 0.06, s_col)
		AK._beam(st, Vector3(x, FB_LOWER_Y, 1.2), Vector3(x, 1.75, 1.25), 0.06, s_col)
	AK._cyl(st, Vector3(0.0, FB_PROP_AT.y, 1.3), 0.12, 0.2, BRASS, 8, Vector3.BACK)
	# The tail on the after body: tailplane, fin, striped rudder; booms of
	# wire from the wing to it.
	_wing(st, Vector3(-1.8, 1.45, 4.1), Vector3(1.8, 1.45, 4.1), 1.2, lin)
	_quad_both(st, Vector3(0.0, 1.35, 4.2), Vector3(0.0, 2.4, 4.6), Vector3(0.0, 2.4, 5.0), Vector3(0.0, 1.35, 5.0), lin)
	var rc: Array = L.rudder
	for k in 3:
		var z0 := 5.0 + k * 0.26
		_quad_both(st, Vector3(0.0, 1.2, z0), Vector3(0.0, 2.5, z0), Vector3(0.0, 2.5, z0 + 0.26), Vector3(0.0, 1.2, z0 + 0.26), rc[k])
	var out := {"body": AK._end(st), "prop": propeller(FB_PROP_R), "prop_at": FB_PROP_AT, "span": FB_UPPER * 2.0, "kind": "flying_boat"}
	_cache[key] = out
	return out

## A two-bladed laminated propeller (ash and walnut, brass-sheathed tips),
## turning about z.
static func propeller(r := 1.3) -> ArrayMesh:
	var key := "prop%.2f" % r
	if _cache.has(key): return _cache[key]
	var st := AK._begin()
	for side: float in [-1.0, 1.0]:
		var w0 := 0.09
		var w1 := 0.17
		var a := Vector3(0.0, 0.0, 0.0)
		var m := Vector3(0.0, side * r * 0.55, 0.0)
		var t := Vector3(0.0, side * r, 0.0)
		AK._quad(st, a + Vector3(-w0, 0, 0.03), m + Vector3(-w1, 0, 0.03), m + Vector3(w1, 0, -0.03), a + Vector3(w0, 0, -0.03), Color(0.45, 0.28, 0.14))
		AK._quad(st, a + Vector3(w0, 0, -0.03), m + Vector3(w1, 0, -0.03), m + Vector3(-w1, 0, 0.03), a + Vector3(-w0, 0, 0.03), Color(0.4, 0.25, 0.12))
		AK._quad(st, m + Vector3(-w1, 0, 0.03), t + Vector3(-0.08, 0, 0.02), t + Vector3(0.08, 0, -0.02), m + Vector3(w1, 0, -0.03), BRASS)
		AK._quad(st, m + Vector3(w1, 0, -0.03), t + Vector3(0.08, 0, -0.02), t + Vector3(-0.08, 0, 0.02), m + Vector3(-w1, 0, 0.03), BRASS)
	var m := AK._end(st)
	_cache[key] = m
	return m

## The prop's blur when it turns fast: a faint disc.
static func prop_disc(r := 1.3) -> ArrayMesh:
	var key := "disc%.2f" % r
	if _cache.has(key): return _cache[key]
	var dm := CylinderMesh.new()
	dm.top_radius = r
	dm.bottom_radius = r
	dm.height = 0.02
	dm.radial_segments = 20
	dm.rings = 1
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.35, 0.25, 0.15, 0.16)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm.material = mat
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dm.get_mesh_arrays())
	am.surface_set_material(0, mat)
	_cache[key] = am
	return am

## --- The slipway ---------------------------------------------------------------

## A seaplane shed and its slip: a timber shed of `size` (x across, y deep,
## its doors facing -z, toward the water) with a tarred felt roof, and a
## timber slip `run` metres long falling `drop` metres to its foot. Built
## with its origin at the shed's floor, middle of the door side.
static func slipway(size: Vector2, run: float, drop: float) -> ArrayMesh:
	var st := AK._begin()
	var w := size.x * 0.5
	var d := size.y
	var h := 4.4
	# Walls of weatherboard, the doors open on the sea side.
	AK._box(st, Vector3(-w, -0.4, 0.0), Vector3(-w + 0.2, h, d), TIMBER)
	AK._box(st, Vector3(w - 0.2, -0.4, 0.0), Vector3(w, h, d), TIMBER)
	AK._box(st, Vector3(-w, -0.4, d - 0.2), Vector3(w, h, d), TIMBER_DARK)
	AK._box(st, Vector3(-w, h - 0.8, 0.0), Vector3(w, h, 0.2), TIMBER_DARK)
	for side: float in [-1.0, 1.0]:
		# The great doors folded back against the walls.
		AK._box(st, Vector3(side * w - 0.1, 0.0, -w * 0.5), Vector3(side * w + 0.1 * side, h - 0.9, 0.0), TIMBER.darkened(0.15))
	# Weatherboard lines.
	for k in 6:
		var y := 0.6 + k * 0.6
		AK._beam(st, Vector3(-w - 0.01, y, 0.1), Vector3(-w - 0.01, y, d), 0.04, TIMBER_DARK)
		AK._beam(st, Vector3(w + 0.01, y, 0.1), Vector3(w + 0.01, y, d), 0.04, TIMBER_DARK)
	# A pitched roof of tarred felt.
	var ridge := h + w * 0.45
	AK._quad(st, Vector3(-w - 0.4, h, -0.3), Vector3(0.0, ridge, -0.3), Vector3(0.0, ridge, d + 0.3), Vector3(-w - 0.4, h, d + 0.3), TARRED)
	AK._quad(st, Vector3(0.0, ridge, -0.3), Vector3(w + 0.4, h, -0.3), Vector3(w + 0.4, h, d + 0.3), Vector3(0.0, ridge, d + 0.3), TARRED)
	AK._tri(st, Vector3(-w, h, 0.0), Vector3(w, h, 0.0), Vector3(0.0, ridge, 0.0), TIMBER)
	AK._tri(st, Vector3(w, h, d), Vector3(-w, h, d), Vector3(0.0, ridge, d), TIMBER)
	# The floor and the slip: timber ways on piles down to the water.
	AK._box(st, Vector3(-w, -0.3, 0.0), Vector3(w, 0.0, d), TIMBER_DARK)
	var foot := Vector3(0.0, -drop - 0.6, -run)
	for side: float in [-1.0, 1.0]:
		AK._beam(st, Vector3(side * 1.4, -0.1, 0.5), foot + Vector3(side * 1.4, 0.0, 0.0), 0.35, TIMBER)
		AK._beam(st, Vector3(side * 1.4, 0.06, 0.5), foot + Vector3(side * 1.4, 0.16, 0.0), 0.1, IRON)
	var n := maxi(int(run / 2.0), 1)
	for k in n + 1:
		var t := float(k) / n
		var p := Vector3(0.0, -0.1, 0.5).lerp(foot, t)
		AK._box(st, p + Vector3(-1.9, -0.18, -0.15), p + Vector3(1.9, 0.0, 0.15), TIMBER_DARK)
		if k % 2 == 0:
			for side: float in [-1.0, 1.0]:
				AK._beam(st, p + Vector3(side * 1.7, 0.0, 0.0), p + Vector3(side * 1.7, -4.0, 0.0), 0.22, TIMBER_DARK)
	# A windsock mast and a few drums of petrol.
	AK._beam(st, Vector3(w + 1.0, 0.0, 1.0), Vector3(w + 1.0, 7.5, 1.0), 0.12, TIMBER)
	AK._cyl(st, Vector3(w + 1.0, 7.0, 1.0), 0.3, 1.6, Color(0.92, 0.55, 0.18), 8, Vector3.RIGHT)
	for k in 3:
		AK._cyl(st, Vector3(-w - 0.8, 0.0, 0.8 + k * 0.7), 0.3, 0.9, Color(0.38, 0.3, 0.22), 8)
	return AK._end(st)

## A mooring buoy: a red-leaded can with a ring on top.
static func buoy() -> ArrayMesh:
	if _cache.has("buoy"): return _cache.buoy
	var st := AK._begin()
	AK._cyl(st, Vector3(0.0, -0.5, 0.0), 0.55, 1.0, Color(0.6, 0.18, 0.12), 10)
	AK._cyl(st, Vector3(0.0, 0.5, 0.0), 0.12, 0.35, IRON, 6)
	var m := AK._end(st)
	_cache.buoy = m
	return m

## --- Shapes ------------------------------------------------------------------

## A float: a long box, flat-bottomed with a step (`step` m deep at the step,
## 0 none), its bow swept up and in. `at` is its middle on the waterline.
static func _float(st: SurfaceTool, at: Vector3, length: float, width: float, depth: float, draught: float, col: Color, band: Color) -> void:
	var hw := width * 0.5
	var z0 := at.z - length * 0.5
	var z1 := at.z + length * 0.5
	var bot := at.y - draught
	var top := bot + depth
	var secs := [
		[z0, hw * 0.35, top - depth * 0.15, top - depth * 0.35, top - depth * 0.45],
		[z0 + length * 0.12, hw * 0.9, top, bot + depth * 0.4, bot + depth * 0.25],
		[z0 + length * 0.3, hw, top, bot + depth * 0.15, bot],
		[at.z + length * 0.08, hw, top, bot + depth * 0.15, bot],
		[at.z + length * 0.08 + 0.01, hw * 0.98, top, bot + depth * 0.3, bot + depth * 0.22],
		[z1, hw * 0.5, top, top - depth * 0.3, top - depth * 0.4],
	]
	var off := []
	for s: Array in secs: off.append([s[0], s[1], s[2], s[3], s[4]])
	_loft(st, off, col, [at.z - 0.15, at.z + 0.25, band], at.x)

## A lofted body along z, sections [z, half-width, top, chine, keel]: a deck
## at `top` the full width, sides down to the chines, a V to the keel. `band`
## [z0, z1, colour] paints a band round it.
static func _loft(st: SurfaceTool, secs: Array, col: Color, band := [], cx := 0.0) -> void:
	var ring := func(s: Array) -> Array:
		var z: float = s[0]
		var w: float = s[1]
		return [Vector3(cx - w, s[2], z), Vector3(cx + w, s[2], z), Vector3(cx + w, s[3], z), Vector3(cx, s[4], z), Vector3(cx - w, s[3], z)]
	for k in secs.size() - 1:
		var a: Array = ring.call(secs[k])
		var b: Array = ring.call(secs[k + 1])
		var zm := (float(secs[k][0]) + float(secs[k + 1][0])) * 0.5
		var c := col
		if band.size() == 3 and zm >= float(band[0]) and zm <= float(band[1]): c = band[2]
		for j in 5:
			var j1 := (j + 1) % 5
			var shade := c.darkened(0.12) if j >= 2 else c
			AK._quad(st, a[j], a[j1], b[j1], b[j], shade)
	var f: Array = ring.call(secs[0])
	var l: Array = ring.call(secs[secs.size() - 1])
	AK._tri(st, f[0], f[2], f[1], col)
	AK._tri(st, f[0], f[3], f[2], col)
	AK._tri(st, f[0], f[4], f[3], col)
	AK._tri(st, l[0], l[1], l[2], col)
	AK._tri(st, l[0], l[2], l[3], col)
	AK._tri(st, l[0], l[3], l[4], col)

## A wing panel from root leading edge `a` to tip leading edge `b`, `chord`
## deep aft: a thin cambered plank with a rounded leading edge, doped linen
## showing its ribs.
static func _wing(st: SurfaceTool, a0: Vector3, b0: Vector3, chord: float, col: Color) -> void:
	# Faces wound for a root-to-tip run toward +x; a left wing is swapped.
	var a := a0 if b0.x >= a0.x else b0
	var b := b0 if b0.x >= a0.x else a0
	var t := 0.07
	var camber := 0.06
	var back := Vector3(0.0, 0.0, chord)
	var mid := Vector3(0.0, camber, chord * 0.3)
	# Upper surface: leading edge, high point, trailing edge.
	AK._quad(st, a, b, b + mid + Vector3(0, t, 0), a + mid + Vector3(0, t, 0), col)
	AK._quad(st, a + mid + Vector3(0, t, 0), b + mid + Vector3(0, t, 0), b + back, a + back, col)
	# Under surface.
	AK._quad(st, a + back, b + back, b + Vector3(0, -t * 0.5, chord * 0.3), a + Vector3(0, -t * 0.5, chord * 0.3), col.darkened(0.15))
	AK._quad(st, a + Vector3(0, -t * 0.5, chord * 0.3), b + Vector3(0, -t * 0.5, chord * 0.3), b, a, col.darkened(0.15))
	# Rib tapes across the upper surface.
	var span := b - a
	var n := maxi(int(span.length() / 0.6), 1)
	for k in range(1, n):
		var p := a + span * (float(k) / n)
		AK._beam(st, p + mid + Vector3(0, t + 0.012, 0), p + back + Vector3(0, 0.012, 0), 0.03, col.darkened(0.08))
	# Ends.
	AK._tri(st, a, a + mid + Vector3(0, t, 0), a + back, col)
	AK._tri(st, b, b + back, b + mid + Vector3(0, t, 0), col)

## A flat panel seen from both sides (fins, rudders).
static func _quad_both(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	AK._quad(st, a, b, c, d, col)
	AK._quad(st, a + Vector3(0.02, 0, 0), d + Vector3(0.02, 0, 0), c + Vector3(0.02, 0, 0), b + Vector3(0.02, 0, 0), col)
