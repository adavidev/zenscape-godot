extends SceneTree
## Ship buoyancy (scripts/ships/): a pre-dreadnought on the buoyant body
## floats at her design waterline, rights herself from a heel with a roll
## period like the real ships' (10 to 20 s), works up to about 17 knots, turns
## under full rudder, rides a passing swell (pitching and heaving, never
## sinking), loses buoyancy where she floods, and stops when she drives onto a
## shoal. Headless: all of it is the physics, no rendering.
const Warship = preload("res://scripts/ships/warship.gd")
const DT := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	_floats_level()
	_rights_herself()
	_works_up_and_turns()
	_rides_a_swell()
	_floods()
	_runs_aground()
	print("PASS: ship buoyancy" if failures == 0 else "FAIL: ship buoyancy")
	quit(1 if failures else 0)

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("  FAIL ", what)

static func flat(_x: float, _z: float) -> float: return 0.0

func _ship() -> RefCounted:
	var s := Warship.new()
	s.place(Vector3.ZERO, 0.0)
	return s

func _floats_level() -> void:
	var s := _ship()
	check(s.mass > 1.0e7 and s.mass < 1.8e7, "displacement of a pre-dreadnought (%.0f t)" % (s.mass / 1000.0))
	s.pos.y += 1.5
	for i in 60 * 60: s.step(DT, flat)
	check(absf(s.origin().y) < 0.15, "settles at her waterline (%.2f m)" % s.origin().y)
	check(absf(rad_to_deg(s.trim())) < 0.5, "floats on an even keel (trim %.2f)" % rad_to_deg(s.trim()))

func _rights_herself() -> void:
	var s := _ship()
	for i in 600: s.step(DT, flat)
	s.rot = Quaternion(Vector3.FORWARD, deg_to_rad(12.0)) * s.rot
	var last: float = s.heel()
	var ups: Array[float] = []
	for i in 60 * 70:
		s.step(DT, flat)
		var h: float = s.heel()
		if last < 0.0 and h >= 0.0: ups.append(i * DT)
		last = h
	check(ups.size() >= 2, "rolls back and forth (%d crossings)" % ups.size())
	if ups.size() >= 2:
		var period := ups[1] - ups[0]
		check(period > 10.0 and period < 20.0, "roll period %.1f s" % period)
	check(absf(rad_to_deg(s.heel())) < 3.0, "the roll dies away (%.1f)" % rad_to_deg(s.heel()))

func _works_up_and_turns() -> void:
	var s := _ship()
	s.ring(4)
	for i in 60 * 240: s.steer(DT, flat)
	check(s.knots() > 15.5 and s.knots() < 19.0, "flank speed %.1f kn" % s.knots())
	s.rudder_order = Warship.RUDDER_MAX
	var y0: float = s.yaw()
	var p0: Vector3 = s.origin()
	var far := 0.0
	var turned := 0.0
	var last: float = y0
	for i in 60 * 120:
		s.steer(DT, flat)
		turned += wrapf(s.yaw() - last, -PI, PI)
		last = s.yaw()
		far = maxf(far, s.origin().distance_to(p0))
	check(turned < -PI, "starboard rudder turns her to starboard (%.0f deg)" % rad_to_deg(turned))
	check(far > 200.0 and far < 800.0, "tactical diameter %.0f m" % far)
	check(absf(rad_to_deg(s.heel())) < 8.0, "heels modestly in the turn (%.1f)" % rad_to_deg(s.heel()))

func _rides_a_swell() -> void:
	var s := _ship()
	var t := [0.0]
	# A 3 m swell, 140 m long, coming from ahead.
	var sea := func(_x: float, z: float) -> float:
		var k := TAU / 140.0
		return 1.5 * sin(k * z + sqrt(9.81 * k) * t[0])
	var lo := INF
	var hi := -INF
	var pitch := 0.0
	for i in 60 * 90:
		t[0] += DT
		s.step(DT, sea)
		if i > 60 * 30:
			lo = minf(lo, s.origin().y)
			hi = maxf(hi, s.origin().y)
			pitch = maxf(pitch, absf(rad_to_deg(s.trim())))
	check(hi - lo > 0.3 and hi - lo < 4.0, "heaves with the swell (%.2f m)" % (hi - lo))
	check(pitch > 0.3 and pitch < 6.0, "pitches with the swell (%.1f deg)" % pitch)
	check(lo > -3.0, "never goes under (%.2f)" % lo)

func _floods() -> void:
	var s := _ship()
	for c in s.col_base.size():
		if s.col_base[c].x > 0.0 and s.col_base[c].z < 0.0: s.flood[c] = 0.6
	for i in 60 * 80: s.step(DT, flat)
	check(rad_to_deg(s.heel()) > 1.0, "lists to the flooded side (%.1f)" % rad_to_deg(s.heel()))
	check(rad_to_deg(s.trim()) < -0.3, "goes down by the flooded bow (%.1f)" % rad_to_deg(s.trim()))
	check(s.origin().y < -0.3, "settles deeper (%.2f)" % s.origin().y)

func _runs_aground() -> void:
	var s := _ship()
	# A beach rising ahead: 30 m deep, shoaling to 2 m over 300 m from z = -300.
	var bed := func(_x: float, z: float) -> float: return -30.0 + clampf((-300.0 - z) / 300.0, 0.0, 1.0) * 28.0
	s.ring(4)
	for i in 60 * 200: s.steer(DT, flat, bed)
	check(s.grounded > 0.0, "touches the bed")
	check(absf(s.knots()) < 1.0, "comes to a stop aground (%.1f kn)" % s.knots())
	check(s.origin().z > -620.0, "stops on the shoal, not through it (%.0f)" % s.origin().z)
