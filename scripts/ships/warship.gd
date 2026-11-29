extends "res://scripts/ships/buoyant_body.gd"
## A vessel on a buoyant body, under steam, sail or both: an engine on its
## screws, sails that take the wind, a rudder and the wind on her topsides,
## all as forces on the hull. (The name is from the first of them, the
## battleships; every ship in ship_types.gd is one of these.)
##
##   telegraph  the engine room order, -2 (full astern) to 4 (flank), as the
##              bridge rings it (TELEGRAPH); the shafts follow it slowly
##              (ENGINE_RATE a second), so a change of speed takes time.
##   screws     thrust along the keel at the screws' place under the stern,
##              scaled by how deep they are (racing screws give nothing).
##   sails      each sail a foil at its centre of effort aloft: lift across
##              the apparent wind and drag along it, by the angle the wind
##              comes from (inside the no-go angle she luffs and gets little
##              but drag; square sails drive best off the wind, fore-and-aft
##              and lug sails closer to it). Set from furled (0) to full (1).
##              The force aloft heels her.
##   windage    the wind on her hull and upperworks, so a ship at anchor lies
##              head to wind and a light one is set to leeward.
##   rudder     a foil at the stern: lift from its angle against the water's
##              flow there (the ship's speed, the screws' wash and the stern's
##              own sideways swing), stalling past RUDDER_STALL.
##
## A steamer's thrust is sized to her resistance at `top_speed`; the
## battleships' resistance and thrust are both doubled, so they get under way
## in about a minute instead of three.

const HullForm = preload("res://scripts/ships/hull_form.gd")

const TELEGRAPH := ["Full astern", "Half astern", "Stop", "Slow ahead", "Half ahead", "Full ahead", "Flank"]
const THROTTLE := [-0.6, -0.3, 0.0, 0.25, 0.5, 0.78, 1.0]
const ENGINE_RATE := 0.12
const RUDDER_MAX := deg_to_rad(35.0)
const RUDDER_STALL := deg_to_rad(32.0)
const KNOT := 0.5144
const AIR := 1.2

var hull: RefCounted
var name := "HMS Ship"
## The ship_types.gd entry she was made from.
var kind := "battleship"
## Top speed (m/s) with the shafts at 1; 0: no engine.
var top_speed := 9.0
var rudder_area := 24.0
var rudder_rate := deg_to_rad(5.0)
var telegraph := 2
var throttle := 0.0
## Rudder: the order and where it is now (rad, + to starboard).
var rudder_order := 0.0
var rudder := 0.0
## The screws' and the rudder's places (body frame).
var screw_at := Vector3.ZERO
var rudder_at := Vector3.ZERO
var _thrust_max := 0.0
## How deep the screws were last step (0..1), and the thrust then (N).
var screw_wet := 1.0
var thrust := 0.0
## Sails: [{area m^2, ce (body frame), square: bool}], how far they are set
## (0 furled .. 1 full) and the order for it.
var sails: Array[Dictionary] = []
var sail_set := 0.0
var sail_order := 0.0
## The wind (world velocity, m/s), the navy sets it each step.
var wind := Vector3.ZERO
## Her side and end areas over the water (m^2), for windage.
var windage := Vector2.ZERO
## The drive the sails gave last step (N, along her heading).
var sail_drive := 0.0

## spec: a ship_types.gd entry (or {} for the battleship as first built).
func _init(form: RefCounted = null, spec := {}) -> void:
	hull = form if form != null else HullForm.new()
	kind = String(spec.get("kind", "battleship"))
	from_hull(hull, float(spec.get("kg", -0.7)))
	surge_quad *= float(spec.get("resist", 2.0))
	top_speed = float(spec.get("top_speed", 9.0))
	var half: float = hull.length * 0.5
	var stern: float = half - minf(4.0, hull.length * 0.04)
	screw_at = Vector3(0.0, -hull.draught * 0.62, stern - minf(4.0, hull.length * 0.04))
	rudder_at = Vector3(0.0, -hull.draught * 0.55, stern + minf(1.5, hull.length * 0.02))
	rudder_area = float(spec.get("rudder", hull.length * hull.draught * 0.025))
	rudder_rate = deg_to_rad(float(spec.get("rudder_rate", 5.0)))
	# Thrust that matches her resistance at top speed (surge_quad by the
	# volume share sums to surge_quad on the whole hull).
	_thrust_max = surge_quad * top_speed * top_speed + surge_lin * top_speed
	for sl: Dictionary in spec.get("sails", []):
		sails.append(sl)
	var tops: float = float(spec.get("upperworks", hull.freeboard))
	windage = Vector2(hull.length * (hull.freeboard + tops) * 0.6, hull.beam * (hull.freeboard + tops) * 0.8)

func ring(order: int) -> void:
	telegraph = clampi(order, -2, 4)

func order_name() -> String:
	if top_speed <= 0.0:
		return "Sails furled" if sail_order <= 0.01 else ("Full sail" if sail_order > 0.8 else "Shortened sail")
	return TELEGRAPH[telegraph + 2]

func knots() -> float:
	return speed_ahead() / KNOT

func has_engine() -> bool:
	return top_speed > 0.0

func has_sails() -> bool:
	return not sails.is_empty()

## The apparent wind's angle off her bow (0 head to wind .. PI dead astern).
func wind_angle() -> float:
	var b := basis()
	var va := wind - vel
	va.y = 0.0
	if va.length() < 0.05: return PI
	var fwd := -b.z
	fwd.y = 0.0
	return acos(clampf(fwd.normalized().dot(-va.normalized()), -1.0, 1.0))

func steer(dt: float, water: Callable, ground: Callable = Callable()) -> void:
	var want: float = THROTTLE[telegraph + 2] if has_engine() else 0.0
	throttle = move_toward(throttle, want, ENGINE_RATE * dt)
	rudder = move_toward(rudder, clampf(rudder_order, -RUDDER_MAX, RUDDER_MAX), rudder_rate * dt)
	sail_set = move_toward(sail_set, clampf(sail_order, 0.0, 1.0), 0.08 * dt)
	var b := basis()
	var fwd := -b.z
	thrust = 0.0
	if has_engine():
		# Screws: thrust scaled by how deep they sit (racing in a heavy sea).
		var sp := to_world(screw_at)
		var depth := surface_at(sp.x, sp.z) - sp.y
		screw_wet = clampf(depth / maxf(hull.draught * 0.37, 0.3), 0.0, 1.0)
		thrust = _thrust_max * throttle * (0.7 if throttle < 0.0 else 1.0) * screw_wet
		add_force_at(fwd * thrust, sp)
	_sails(b)
	_windage(b)
	# Rudder: the flow past it, its angle of attack, the lift sideways.
	var rp := to_world(rudder_at)
	var v := b.transposed() * point_velocity(rp)
	var u := -v.z
	var wash := sqrt(maxf(thrust, 0.0) / (0.5 * RHO * maxf(rudder_area * 1.25, 0.5)))
	var flow := u + wash * 0.6
	if absf(flow) > 0.05:
		var beta := atan2(-v.x, absf(flow))
		var alpha := (rudder if flow >= 0.0 else -rudder) - beta
		var cl := 2.6 * sin(alpha) * cos(alpha) * 2.0
		if absf(alpha) > RUDDER_STALL: cl *= 0.45
		var q := 0.5 * RHO * rudder_area * (flow * flow + v.x * v.x)
		var lift := -cl * q
		var drag := -0.12 * cl * cl * q * signf(flow)
		add_force_at(b * Vector3(lift, 0.0, -drag), rp)
	step(dt, water, ground)

func _sails(b: Basis) -> void:
	sail_drive = 0.0
	if sails.is_empty() or sail_set <= 0.01: return
	var fwd := -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for sl: Dictionary in sails:
		var at := to_world(sl.ce)
		var va := wind - point_velocity(at)
		va.y = 0.0
		var spd := va.length()
		if spd < 0.1: continue
		var dn := va / spd                       # the way the air goes
		var beta := acos(clampf(fwd.dot(-dn), -1.0, 1.0))
		var square := bool(sl.get("square", false))
		var nogo := deg_to_rad(62.0 if square else 42.0)
		var cl: float
		var cd: float
		if beta < nogo:
			cl = 0.2 * beta / nogo               # luffing, shaking
			cd = 0.12
		else:
			cl = (0.95 if square else 1.3) * (1.0 - 0.85 * smoothstep(PI * 0.55, PI, beta))
			cd = 0.1 + (0.95 if square else 0.55) * smoothstep(PI * 0.3, PI, beta)
		var across := Vector3(-dn.z, 0.0, dn.x)
		if across.dot(fwd) < 0.0: across = -across
		var q := 0.5 * AIR * spd * spd * float(sl.area) * sail_set
		var f := (across * cl + dn * cd) * q
		sail_drive += f.dot(fwd)
		add_force_at(f, at)

func _windage(b: Basis) -> void:
	var at := to_world(Vector3(0.0, hull.freeboard * 0.9, 0.0))
	var va := wind - vel
	va.y = 0.0
	var spd := va.length()
	if spd < 0.1: return
	var side := absf((b.x).dot(va / spd))
	var area := windage.x * side + windage.y * (1.0 - side)
	add_force_at(va * spd * 0.5 * AIR * 0.9 * area, at)
