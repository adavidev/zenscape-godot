extends "res://scripts/ships/buoyant_body.gd"
## A seaplane on the water: the ships' buoyant body (Archimedes on columns,
## drag, the sea's samples) on a seaplane's floats or hull, so she floats,
## heels, pitches in the swell and ploughs or planes as the ships do.
##
##   floatplane   two main floats (HullForm, one shape for both), spread
##                FP_FLOAT_X either side, and a small tail float.
##   flying_boat  one narrow hull with a step, too tender to stand upright on
##                its own: she lies over on one of her wing-tip floats, as
##                the real ones did, the tip float's columns catching her.
##
## The centre of gravity is high (engine and wings over the floats); the
## inertia is a plane's (long wings), not a boat's.

const HullForm = preload("res://scripts/ships/hull_form.gd")
const Kit = preload("res://scripts/planes/plane_kit.gd")

var kind := "floatplane"

func _init(plane_kind := "floatplane") -> void:
	kind = plane_kind
	if kind == "flying_boat": _boat()
	else: _floats()

func _floats() -> void:
	var f := HullForm.make({"length": Kit.FP_FLOAT_LEN, "beam": 0.82, "draught": 0.29, "freeboard": 0.28, "sheer_fwd": 0.12, "sheer_aft": 0.0,
		"ram": 0.0, "counter": 0.0, "bow_fine": 1.5, "stern_fine": 1.9, "bilge": 4.0, "tumblehome": 0.0, "bow_rake": 0.5, "keel_rise": 0.25})
	from_hull(f, 0.0)
	# Two of them, either side, a little aft of the middle; the tail float.
	var base := col_base.duplicate()
	var ln := col_len.duplicate()
	var ar := col_area.duplicate()
	var sd := col_side.duplicate()
	col_base.clear(); col_len.clear(); col_area.clear(); col_side.clear(); flood.clear()
	for side: float in [-1.0, 1.0]:
		for c in base.size():
			col_base.append(base[c] + Vector3(side * Kit.FP_FLOAT_X, 0.0, Kit.FP_FLOAT_Z))
			col_len.append(ln[c]); col_area.append(ar[c]); col_side.append(sd[c]); flood.append(0.0)
	for z: float in [6.2, 7.0]:
		col_base.append(Vector3(0.0, 0.1, z)); col_len.append(0.36); col_area.append(0.18); col_side.append(0.4); flood.append(0.0)
	_finish(Vector3(0.0, 1.55, 0.0), Kit.FP_SPAN, 9.0)

func _boat() -> void:
	var f := HullForm.make({"length": 8.4, "beam": 1.12, "draught": 0.3, "freeboard": 0.95, "sheer_fwd": 0.0, "sheer_aft": 0.3,
		"ram": 0.0, "counter": 0.0, "bow_fine": 1.4, "stern_fine": 1.25, "bilge": 1.6, "tumblehome": 0.0, "bow_rake": 0.3, "keel_rise": 0.6})
	from_hull(f, 0.0)
	for side: float in [-1.0, 1.0]:
		for dz: float in [0.2, 0.9]:
			col_base.append(Vector3(side * (Kit.FB_LOWER - 0.4), 0.26, Kit.FB_LE + dz))
			col_len.append(0.34); col_area.append(0.22); col_side.append(0.3); flood.append(0.0)
	_finish(Vector3(0.0, 1.25, 0.0), Kit.FB_UPPER * 2.0, 8.4)

## The plane's weight (what her floats carry at the design waterline), her
## centre of gravity `cg` (body frame) and a plane's inertia.
func _finish(cg: Vector3, span: float, length: float) -> void:
	design_volume = 0.0
	for c in col_base.size():
		design_volume += col_area[c] * clampf(-col_base[c].y, 0.0, col_len[c])
	mass = RHO * design_volume
	com = cg
	inertia = Vector3(mass * pow(length * 0.3, 2.0), mass * pow(span * 0.28, 2.0), mass * pow(span * 0.22, 2.0))
	surge_quad = mass * 0.014
	surge_lin = mass * 0.02
	sway_quad = 1.2
	heave_added = 0.3
	_probe_depth = 4.0
	_reach = length * 0.5
	_water_points(length, 0.0, span * 0.5)
	auto_sample = false

## Air on her as she runs: lift on the wings (up through the centre of
## gravity) and drag on the whole machine, from her speed through the air.
func aero(lift_cl: float, area: float, drag_area: float, wind := Vector3.ZERO) -> void:
	var va := vel - wind
	var fwd := -basis().z
	var v := maxf(va.dot(fwd), 0.0)
	var q := 0.5 * 1.2 * v * v
	add_force_at(Vector3.UP * q * area * lift_cl, pos)
	if va.length() > 0.1: add_force_at(-va.normalized() * q * drag_area, pos)

## Planing: the water's lift under her floats' (or hull's) bottoms as she
## runs, more as she goes faster (on the step), so she rises and sheds the
## water's drag before her wings take her weight.
func planing() -> void:
	var v := maxf(speed_ahead(), 0.0)
	var share := clampf(wet_volume / maxf(design_volume, 1e-3), 0.0, 1.0)
	if v < 2.0 or share <= 0.0: return
	add_force_at(Vector3.UP * mass * 0.034 * v * v * minf(share * 1.6, 1.0), to_world(com + Vector3(0.0, -1.0, 0.4)))
