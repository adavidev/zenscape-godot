extends Node3D
## A ship's flight (navy.gd builds one for a ship_types.gd entry with
## "planes", the cruising liner): two folding-wing floatplanes stowed on her
## after deck, wings folded back, and a derrick on her mainmast to work them,
## as the cross-channel steamers taken up as seaplane carriers in 1914 did.
##
## `launch` sends the pair up, one after the other: the derrick's whip takes
## the plane up off its trolley, the boom swings her out over the side and
## lowers her to the water, her wings are spread alongside, she taxis clear
## and takes off into the wind (scripts/planes/seaplane.gd), and the two
## patrol round the ship on opposite sides of a circle, her defence against
## torpedo boats. `recall` (or their patrol's time running out while the ship
## lies still) brings them down: each lands into the wind off her beam,
## taxis alongside, folds her wings and is hoisted back aboard. They are
## recovered only while the ship is stopped or at anchor; under way they
## keep circling her.
##
## Each plane's state: stowed, hoist_out, spread, taxi_out, takeoff, patrol,
## landing, taxi_in, folding, hoist_in.

const Seaplane = preload("res://scripts/planes/seaplane.gd")
const PlaneModel = preload("res://scripts/planes/plane_model.gd")
const AK = preload("res://scripts/city/airships/airship_kit.gd")
const Spray = preload("res://scripts/planes/plane_spray.gd")

const LIFT := 3.5               ## m the whip lifts her clear of the deck
const HOIST := [4.0, 6.0, 7.0]  ## s: lift, swing out, lower
const SPREAD_S := 7.0
const OFF_BEAM := 10.0          ## m off the ship's side she is lowered to (clear of her wings)
const TAXI_OUT := 110.0
const PATROL_R := 520.0
const PATROL_ALT := 160.0
const PATROL_S := 240.0
const BOOM_LEN := 28.0
const BOOM_FOOT := 2.0          ## m over the deck, the gooseneck on the mast

var navy: Node3D
var ship: Dictionary
var planes: Array[Dictionary] = []
var launches := 0
var recoveries := 0
var _mast_z := 22.0
var _boom: MeshInstance3D
var _whip: MeshInstance3D
var _rest_hook := Vector3.ZERO
var _hook := Vector3.ZERO       # ship frame, where the whip's hook is now
var _queue: Array[int] = []
var _recall := false
var _was_order := ""

func setup(fleet: Node3D, s: Dictionary) -> void:
	navy = fleet
	ship = s
	var sp: Dictionary = s.get("spec", {})
	var pl: Dictionary = sp.get("planes", {})
	_mast_z = -float(pl.get("mast", -22.0))
	var hull: RefCounted = s.body.hull
	var slots: Array = pl.get("slots", [-28.0, -41.0])
	for i in slots.size():
		var f := float(slots[i])
		var p := Seaplane.new(String(pl.get("kind", "floatplane")), navy.water, navy.sea_y)
		var m := PlaneModel.new()
		m.name = "%sPlane%d" % [String(s.model.name), i + 1]
		m.build(p.kind, i)
		m.set_fold(0.0)
		add_child(m)
		var deck: float = hull.deck(clampf(f / (hull.length * 0.5), -1.0, 1.0))
		# Her floats on a timber trolley on the deck.
		var slot := Vector3(0.0, deck + 0.29 + 0.45, -f)
		var side := 1.0 if i % 2 == 0 else -1.0
		var off: float = hull.half_breadth(clampf(f / (hull.length * 0.5), -0.99, 0.99), 0.0) + OFF_BEAM
		planes.append({"plane": p, "model": m, "state": "stowed", "t": 0.0, "slot": slot, "side": side,
			"water": Vector3(side * off, 0.0, -f), "prev": Transform3D(), "cur": Transform3D(), "since": 0.0, "i": i})
	_rest_hook = Vector3(0.0, hull.deck(-0.4) + 9.0, _mast_z + 12.0)
	_hook = _rest_hook
	_build_derrick()

## The derrick: a boom from the mainmast's gooseneck and the whip down from
## its head to the hook, re-placed as it works.
func _build_derrick() -> void:
	var st := AK._begin()
	AK._beam(st, Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 0.32, Color(0.62, 0.5, 0.32))
	_boom = MeshInstance3D.new()
	_boom.name = "Derrick"
	_boom.mesh = AK._end(st)
	add_child(_boom)
	var st2 := AK._begin()
	AK._beam(st2, Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 0.06, Color(0.25, 0.24, 0.22))
	_whip = MeshInstance3D.new()
	_whip.name = "Whip"
	_whip.mesh = AK._end(st2)
	add_child(_whip)

## --- Orders ------------------------------------------------------------------------

## Both planes up, one after the other (those stowed).
func launch() -> bool:
	_recall = false
	var any := false
	for pd in planes:
		if pd.state == "stowed" and not _queue.has(int(pd.i)):
			_queue.append(int(pd.i))
			any = true
	return any

## Both planes down and back aboard as soon as she lies still.
func recall() -> void:
	_recall = true
	_queue.clear()

func aloft() -> int:
	var n := 0
	for pd in planes:
		if pd.state in ["takeoff", "patrol", "landing"]: n += 1
	return n

func stowed() -> int:
	var n := 0
	for pd in planes:
		if pd.state == "stowed": n += 1
	return n

func status() -> String:
	var bits: Array[String] = []
	for pd in planes: bits.append(String(pd.state).replace("_", " "))
	return " / ".join(bits)

## --- The step ----------------------------------------------------------------------

func _ship_xf() -> Transform3D:
	return ship.cur

func _still() -> bool:
	var k := String(ship.order.get("kind", ""))
	var b: RefCounted = ship.body
	return (k == "anchor" or k == "stop" or k == "fish" or k == "berth") and absf(b.speed_ahead()) < 1.5

func _upwind() -> Vector3:
	var w: Vector3 = navy.wind
	if w.length() < 0.1: return -_ship_xf().basis.z
	return -w.normalized()

func _physics_process(dt: float) -> void:
	if ship.is_empty(): return
	# She sends them up when she weighs for a cruise.
	var k := String(ship.order.get("kind", ""))
	if k == "go" and _was_order == "anchor" and stowed() == planes.size(): launch()
	_was_order = k
	var xf := _ship_xf()
	var busy := false        # the derrick is working one of them
	for pd in planes:
		if pd.state in ["hoist_out", "hoist_in"]: busy = true
	if not busy and not _queue.is_empty():
		var pd: Dictionary = planes[_queue[0]]
		var alongside := false
		for o in planes:
			if o != pd and o.state in ["spread", "folding"]: alongside = true
		if not alongside:
			_queue.pop_front()
			if pd.state == "stowed":
				pd.state = "hoist_out"
				pd.t = 0.0
				busy = true
	for pd in planes:
		_plane_step(pd, dt, xf)
		pd.prev = pd.cur
		pd.cur = _plane_xf(pd, xf)
	if not busy:
		_hook = _hook.move_toward(_rest_hook, 3.0 * dt)

func _plane_step(pd: Dictionary, dt: float, xf: Transform3D) -> void:
	var p: RefCounted = pd.plane
	p.wind = navy.wind
	pd.t = float(pd.t) + dt
	var t := float(pd.t)
	match String(pd.state):
		"stowed":
			pass
		"hoist_out":
			_hook = _hoist_path(pd, t)
			if t >= HOIST[0] + HOIST[1] + HOIST[2]:
				var at: Vector3 = xf * (pd.water as Vector3)
				p.set_down(at, _yaw(xf))
				_to_state("spread", pd)
		"spread":
			p.step(dt)
			(pd.model as Node).set_fold(t / SPREAD_S)
			if t >= SPREAD_S:
				var side: Vector3 = xf.basis.x * float(pd.side)
				side.y = 0.0
				p.taxi_to(p.position() + side.normalized() * TAXI_OUT, 5.0)
				_to_state("taxi_out", pd)
		"taxi_out":
			p.step(dt)
			if p.done() or t > 60.0:
				p.take_off(_upwind())
				_to_state("takeoff", pd)
				launches += 1
		"takeoff":
			p.step(dt)
			if p.airborne and p.pos.y > navy.sea_y + 35.0:
				_to_state("patrol", pd)
		"patrol":
			var c: Vector3 = xf.origin
			# The pair on opposite sides of the circle: the second keeps half a
			# turn from the first, a little faster or slower to hold it.
			var v := Seaplane.V_CRUISE
			for o in planes:
				if o == pd or o.state != "patrol" or int(o.i) > int(pd.i): continue
				var op: Vector3 = (o.plane as RefCounted).pos
				var a_o := atan2(op.z - c.z, op.x - c.x)
				var a_me := atan2(p.pos.z - c.z, p.pos.x - c.x)
				v += clampf(wrapf(a_o + PI - a_me, -PI, PI) * 5.0, -6.0, 6.0)
			p.circle(c, PATROL_R, navy.sea_y + PATROL_ALT + float(pd.i) * 25.0, 1.0)
			p.order.v = v
			p.step(dt)
			if (_recall or t > PATROL_S) and _still():
				var up := _upwind()
				var beam := Vector3(-up.z, 0.0, up.x) * float(pd.side)
				var touch := xf.origin - up * 320.0 + beam * (90.0 + 30.0 * float(pd.i))
				touch.y = navy.sea_y
				p.land_at(touch, up)
				_to_state("landing", pd)
		"landing":
			p.step(dt)
			if not p.airborne:
				_to_state("taxi_in", pd)
		"taxi_in":
			var at: Vector3 = xf * (pd.water as Vector3)
			if String(p.order.kind) != "taxi": p.taxi_to(at, 4.0)
			p.order.to = at
			p.step(dt)
			# Wait off her side while the derrick is busy with the other one.
			var other_busy := false
			for o in planes:
				if o != pd and o.state in ["hoist_in", "hoist_out", "folding"]: other_busy = true
			if (p.done() or p.position().distance_to(at) < 8.0) and not other_busy:
				_to_state("folding", pd)
		"folding":
			p.stop()
			p.step(dt)
			(pd.model as Node).set_fold(1.0 - t / SPREAD_S)
			if t >= SPREAD_S: _to_state("hoist_in", pd)
		"hoist_in":
			var total: float = HOIST[0] + HOIST[1] + HOIST[2]
			_hook = _hoist_path(pd, total - t)
			if t >= total:
				recoveries += 1
				_to_state("stowed", pd)

func _to_state(state: String, pd: Dictionary) -> void:
	pd.state = state
	pd.t = 0.0

static func _yaw(xf: Transform3D) -> float:
	var f := -xf.basis.z
	return atan2(-f.x, -f.z)

## Where the hook is (ship frame) `t` seconds into a hoist out: up off the
## trolley, swung out over the side, down to the water.
func _hoist_path(pd: Dictionary, t: float) -> Vector3:
	var slot: Vector3 = pd.slot
	var water: Vector3 = pd.water
	var up := slot + Vector3.UP * LIFT
	var out := Vector3(water.x, up.y + 1.0, water.z)
	var a: float = HOIST[0]
	var b: float = HOIST[1]
	if t <= a: return slot.lerp(up, smoothstep(0.0, a, t)) + Vector3.UP * 4.2
	if t <= a + b: return up.lerp(out, smoothstep(a, a + b, t)) + Vector3.UP * 4.2
	return out.lerp(Vector3(water.x, 0.0, water.z), smoothstep(a + b, a + b + float(HOIST[2]), t)) + Vector3.UP * 4.2

## The plane's transform in the world now.
func _plane_xf(pd: Dictionary, xf: Transform3D) -> Transform3D:
	var p: RefCounted = pd.plane
	match String(pd.state):
		"stowed":
			return xf * Transform3D(Basis(), pd.slot)
		"hoist_out", "hoist_in":
			# Hanging from the hook (4.2 m over her origin), turning a little.
			var sway := sin(float(pd.t) * 1.3) * 0.05
			return xf * Transform3D(Basis(Vector3.UP, sway), _hook - Vector3.UP * 4.2)
	return p.transform()

func _process(_delta: float) -> void:
	if ship.is_empty(): return
	var u := Engine.get_physics_interpolation_fraction()
	var eye: Vector3 = navy._eye_at()
	for pd in planes:
		var a: Transform3D = pd.prev
		var c: Transform3D = pd.cur
		var m: Node3D = pd.model
		if pd.state == "stowed" or pd.state == "hoist_out" or pd.state == "hoist_in":
			# On board: with the ship's drawn (interpolated) place.
			var mx: Transform3D = (ship.model as Node3D).transform
			m.transform = mx * (ship.cur as Transform3D).affine_inverse() * c
		else:
			m.transform = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(c.basis.get_rotation_quaternion(), u)), a.origin.lerp(c.origin, u))
		m.turn_prop((pd.plane as RefCounted).prop_rate(), _delta)
		m.visible = m.position.distance_to(eye) < 6000.0
		# Her wake and spray on the water near the eye.
		var pl: RefCounted = pd.plane
		var afloat: bool = not (pd.state in ["stowed", "hoist_out", "hoist_in"]) and not pl.airborne
		if pd.get("spray") == null and afloat and m.position.distance_to(eye) < 900.0:
			var sp := Spray.new()
			sp.name = m.name + "Spray"
			add_child(sp)
			sp.setup(String(pl.kind), navy.water, float(navy.sea_y))
			pd.spray = sp
		if pd.get("spray") != null:
			(pd.spray as Node3D).track(_delta, m.transform, pl.ground_speed() if afloat else 0.0, afloat)
	# The derrick: boom from the gooseneck to over the hook, the whip down.
	var mx: Transform3D = (ship.model as Node3D).transform
	var hull: RefCounted = ship.body.hull
	var foot := Vector3(0.0, hull.deck(clampf(-_mast_z / (hull.length * 0.5), -1.0, 1.0)) + BOOM_FOOT, _mast_z)
	var hook_top := _hook + Vector3.UP * 0.5
	var flat := Vector2(hook_top.x - foot.x, hook_top.z - foot.z)
	var reach := minf(flat.length(), BOOM_LEN * 0.98)
	var dir := Vector3(flat.x, 0.0, flat.y).normalized() if flat.length() > 0.01 else Vector3.BACK
	var rise := sqrt(maxf(BOOM_LEN * BOOM_LEN - reach * reach, 0.0))
	var head := foot + dir * reach + Vector3.UP * rise
	_place_line(_boom, mx * foot, mx * head)
	_place_line(_whip, mx * head, mx * hook_top)
	var vis := eye.distance_to(mx.origin) < 4000.0
	_boom.visible = vis
	_whip.visible = vis

## A unit line mesh (0 to -z) stretched from a to b.
static func _place_line(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		mi.visible = false
		return
	var z := -d / l
	var x := z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := z.cross(x).normalized()
	mi.transform = Transform3D(Basis(x, y, z * l), a)
