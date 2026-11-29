extends "res://scripts/ships/buoyant_body.gd"
## A steam warship on a buoyant body: a reciprocating engine on twin screws
## and a balanced rudder, both as forces on the hull, so she gathers way,
## carries it, heels in a turn and loses her grip when the screws come out of
## the water in a heavy sea.
##
##   telegraph  the engine room order, -2 (full astern) to 4 (flank), as the
##              bridge rings it (TELEGRAPH); the shafts follow it slowly
##              (ENGINE_RATE a second), so a change of speed takes time.
##   screws     thrust along the keel at the screws' place under the stern,
##              scaled by how deep they are (racing screws give nothing).
##   rudder     a foil at the stern: lift from its angle against the water's
##              flow there (the ship's speed, the screws' wash and the stern's
##              own sideways swing), stalling past RUDDER_STALL.
##
## Resistance and thrust are both twice the period's for her size (about
## 15,000 ihp and 17.5 knots), so she gets under way in about a minute instead of
## three; her top speed is the same.

const HullForm = preload("res://scripts/ships/hull_form.gd")

const TELEGRAPH := ["Full astern", "Half astern", "Stop", "Slow ahead", "Half ahead", "Full ahead", "Flank"]
const THROTTLE := [-0.6, -0.3, 0.0, 0.25, 0.5, 0.78, 1.0]
const ENGINE_RATE := 0.12
const RUDDER_MAX := deg_to_rad(35.0)
const RUDDER_RATE := deg_to_rad(5.0)     ## steering engine, rad/s
const RUDDER_STALL := deg_to_rad(32.0)
const KNOT := 0.5144

var hull: RefCounted
var name := "HMS Ship"
## Top speed (m/s) with the shafts at 1.
var top_speed := 9.0
var rudder_area := 24.0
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

func _init(form: RefCounted = null) -> void:
	hull = form if form != null else HullForm.new()
	from_hull(hull, -0.7)
	surge_quad *= 2.0
	var stern: float = hull.length * 0.5 - 4.0
	screw_at = Vector3(0.0, -hull.draught * 0.62, stern - 4.0)
	rudder_at = Vector3(0.0, -hull.draught * 0.55, stern + 1.5)
	# Thrust that matches her resistance at top speed (surge_quad by the
	# volume share sums to surge_quad on the whole hull).
	_thrust_max = surge_quad * top_speed * top_speed + surge_lin * top_speed

func ring(order: int) -> void:
	telegraph = clampi(order, -2, 4)

func order_name() -> String:
	return TELEGRAPH[telegraph + 2]

func knots() -> float:
	return speed_ahead() / KNOT

var _screw_sea := NAN
var _screw_n := 0

func steer(dt: float, water: Callable, ground: Callable = Callable()) -> void:
	var want: float = THROTTLE[telegraph + 2]
	throttle = move_toward(throttle, want, ENGINE_RATE * dt)
	rudder = move_toward(rudder, clampf(rudder_order, -RUDDER_MAX, RUDDER_MAX), RUDDER_RATE * dt)
	var b := basis()
	var fwd := -b.z
	# Screws: thrust scaled by how deep they sit (racing in a heavy sea).
	var sp := to_world(screw_at)
	# The sea at the screws is read every fourth step (its height_at is costly).
	if _screw_n % 4 == 0 or is_nan(_screw_sea): _screw_sea = float(water.call(sp.x, sp.z))
	_screw_n += 1
	var depth := _screw_sea - sp.y
	screw_wet = clampf(depth / 3.0, 0.0, 1.0)
	thrust = _thrust_max * throttle * (0.7 if throttle < 0.0 else 1.0) * screw_wet
	add_force_at(fwd * thrust, sp)
	# Rudder: the flow past it, its angle of attack, the lift sideways.
	var rp := to_world(rudder_at)
	var v := b.transposed() * point_velocity(rp)
	var u := -v.z
	var wash := sqrt(maxf(thrust, 0.0) / (0.5 * RHO * 30.0))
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
