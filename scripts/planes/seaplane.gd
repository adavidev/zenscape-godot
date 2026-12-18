extends RefCounted
## One seaplane in real time: on the water a buoyant body on her floats
## (float_body.gd) driven by her propeller's thrust, the lift and drag of the
## air on her and her rudder in the slipstream; off the water a flight model
## of speed, heading, bank and climb (a turn is a banked one, at g tan(bank)
## over her speed). She lifts off when her wings carry her and the floats come
## clear, and touches down when her floats meet the sea, handing her speed to
## the buoyant body, whose water drag brings her up.
##
## An autopilot flies her for whoever owns her (the liner's flight,
## ships/liner_air.gd): `taxi_to`, `take_off`, `fly_to`, `circle`, `land_at`;
## each sets what she is doing and `step` does it. `phase`: "water" (taxi or
## lying still), "run" (the take-off run), "air", "approach", "flare".
##
## Units SI. Heading 0 faces -z, as the ships.

const FloatBody = preload("res://scripts/planes/float_body.gd")
const SeaReads = preload("res://scripts/planes/sea_reads.gd")

const AIR := 1.2
const G := 9.81
## Her wings (m^2), drag area (m^2), thrust (N) at full throttle and speeds.
const WING := {"floatplane": 50.0, "flying_boat": 38.0}
const DRAG_AREA := 1.7
const THRUST := 3600.0
const V_LIFT := 21.0
const V_CRUISE := 31.0
const V_APPROACH := 24.0
const BANK_MOST := 0.5
const CLIMB_MOST := 3.2

var kind := "floatplane"
var wing := 40.0
var body: RefCounted
var phase := "water"
var airborne := false
var throttle := 0.0
var rudder := 0.0
## In the air.
var pos := Vector3.ZERO
var heading := 0.0
var speed := 0.0
var climb := 0.0
var bank := 0.0
var pitch := 0.0
var _bank_cmd := 0.0
var _climb_cmd := 0.0
var _speed_cmd := V_CRUISE
## The sea: world height Callable and the rest level.
var sea := Callable()
var sea_y := 0.0
var wind := Vector3.ZERO
## The autopilot's order.
var order := {"kind": "idle"}
var _sea_here := 0.0
var _sea_t := 0.0

func _init(plane_kind := "floatplane", water := Callable(), rest_y := 0.0) -> void:
	kind = plane_kind
	wing = float(WING.get(kind, 40.0))
	body = FloatBody.new(kind)
	sea = water
	sea_y = rest_y

## Puts her on the water at `at` heading `h`, still.
func set_down(at: Vector3, h: float) -> void:
	body.place(Vector3(at.x, sea_y, at.z), h)
	airborne = false
	phase = "water"
	heading = h
	throttle = 0.0

func on_water() -> bool:
	return not airborne

func transform() -> Transform3D:
	if not airborne: return body.transform()
	var b := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -bank)
	return Transform3D(b, pos)

func position() -> Vector3:
	return pos if airborne else body.origin()

func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))

func ground_speed() -> float:
	return speed if airborne else body.speed_ahead()

## How fast her propeller turns (0..1), for the view.
func prop_rate() -> float:
	return clampf(0.15 + throttle, 0.0, 1.2) if (airborne or throttle > 0.01) else 0.0

## --- Orders ------------------------------------------------------------------------

func taxi_to(p: Vector3, v := 4.0) -> void:
	order = {"kind": "taxi", "to": p, "v": v}

func take_off(dir: Vector3) -> void:
	order = {"kind": "takeoff", "dir": Vector3(dir.x, 0.0, dir.z).normalized()}

func fly_to(p: Vector3, v := V_CRUISE) -> void:
	order = {"kind": "fly", "to": p, "v": v}

func circle(centre: Vector3, radius: float, alt: float, dir := 1.0, lead := 0.0) -> void:
	order = {"kind": "circle", "c": centre, "r": radius, "alt": alt, "dir": dir, "lead": lead}

## Down onto the water at `touch`, running along `dir`.
func land_at(touch: Vector3, dir: Vector3) -> void:
	order = {"kind": "land", "at": touch, "dir": Vector3(dir.x, 0.0, dir.z).normalized()}

func stop() -> void:
	order = {"kind": "idle"}

## Where the order is (the land order's touch point, a taxi's end, ...).
func done() -> bool:
	return bool(order.get("done", false))

## --- The step ----------------------------------------------------------------------

func step(dt: float) -> void:
	if airborne: _air(dt)
	else: _water(dt)

func _water(dt: float) -> void:
	var b: RefCounted = body
	var k := String(order.kind)
	var h: float = b.yaw()
	heading = h
	var v: float = b.speed_ahead()
	var cl := 0.12
	match k:
		"idle":
			throttle = move_toward(throttle, 0.0, dt)
			rudder = 0.0
			phase = "water"
		"taxi":
			var to: Vector3 = order.to
			var d := Vector2(to.x - b.pos.x, to.z - b.pos.z)
			var want := atan2(-d.x, -d.y)
			rudder = clampf(wrapf(want - h, -PI, PI) * 2.0, -1.0, 1.0)
			var slow := clampf(d.length() / 25.0, 0.0, 1.0)
			var vt := float(order.v) * slow
			throttle = clampf(0.08 + (vt - v) * 0.12, 0.0, 0.45)
			phase = "water"
			if d.length() < 4.0:
				order.done = true
				throttle = 0.0
		"takeoff":
			var dir: Vector3 = order.dir
			var want := atan2(-dir.x, -dir.z)
			rudder = clampf(wrapf(want - h, -PI, PI) * 3.0, -1.0, 1.0)
			throttle = move_toward(throttle, 1.0, dt * 0.8)
			# Stick back as she gathers way: her wings take the weight off the floats.
			cl = lerpf(0.2, 1.05, clampf((v - 8.0) / (V_LIFT - 8.0), 0.0, 1.0))
			phase = "run"
		_:
			throttle = move_toward(throttle, 0.0, dt)
	# Gently at speed: hard rudder on the run swings her sideways onto a
	# float (and over), so the rudder's travel narrows as she goes faster.
	# Taxiing, she runs off her way before she turns (a seaplane turned hard at
	# speed digs a float and goes over).
	if k == "takeoff": rudder *= clampf(6.0 / maxf(absf(v), 0.1), 0.25, 1.0)
	else: rudder *= clampf((9.0 - absf(v)) / 4.0, 0.0, 1.0)
	var fwd: Vector3 = -b.basis().z
	fwd.y = 0.0
	fwd = fwd.normalized()
	b.add_force_at(fwd * THRUST * throttle, b.pos)
	b.aero(cl, wing, DRAG_AREA, wind)
	b.planing()
	# The rudder in her slipstream, and the water rudder under her tail.
	var wash := v + 14.0 * throttle
	var side: Vector3 = b.basis().x
	var tail: Vector3 = b.to_world(Vector3(0.0, 1.0, 6.0))
	var f := rudder * (0.5 * AIR * wash * absf(wash) * 2.2 + 260.0 * absf(v))
	b.add_force_at(side * f, tail)
	# The elevator in her slipstream holds her trim (bows a little up on the
	# run, level at rest): the water's drag under her pitches her nose down.
	var want_trim := 0.05 if k == "takeoff" else 0.02
	var pr: float = b.ang.dot(b.basis().x)
	var elev := clampf((want_trim - b.trim()) * 6.0 - pr * 2.0, -1.0, 1.0)
	b.add_force_at(Vector3.UP * -elev * 0.5 * AIR * wash * absf(wash) * 5.0, tail)
	# Yaw damping on the water (her floats' keel).
	b.yaw_lin = b.mass * 6.0
	# The sea's samples, a read now and then within the shared budget.
	if SeaReads.take():
		var k2 := int(Engine.get_physics_frames()) % 4
		b.refresh(k2, sea)
	b.step(dt, sea)
	# Over on her back anyway: the crew right her (a game's mercy).
	if b.basis().y.y < 0.2:
		b.place(Vector3(b.origin().x, sea_y, b.origin().z), b.yaw())
	# Off: fast enough and her floats out of the water (or barely in).
	if k == "takeoff" and v > V_LIFT and b.wet_volume < b.design_volume * 0.25:
		airborne = true
		pos = b.origin()
		heading = b.yaw()
		speed = v
		climb = maxf(b.vel.y, 0.5)
		pitch = 0.08
		bank = 0.0
		phase = "air"
		order.done = true

func _air(dt: float) -> void:
	var k := String(order.kind)
	match k:
		"fly":
			var to: Vector3 = order.to
			_steer(to, float(order.v))
			_alt(to.y)
			if Vector2(to.x - pos.x, to.z - pos.z).length() < 40.0: order.done = true
		"takeoff":
			_bank_cmd = 0.0
			_climb_cmd = CLIMB_MOST
			_speed_cmd = V_CRUISE
		"circle":
			var c: Vector3 = order.c
			var r := float(order.r)
			var dirn := float(order.dir)
			var a := atan2(pos.z - c.z, pos.x - c.x)
			var ahead := a + dirn * (0.35 + float(order.get("lead", 0.0)))
			var tp := c + Vector3(cos(ahead), 0.0, sin(ahead)) * r
			_steer(tp, float(order.get("v", V_CRUISE)))
			_alt(float(order.alt))
		"land":
			_land(dt)
		_:
			_bank_cmd = 0.0
			_alt(pos.y)
	# The machine follows: bank, climb and speed at their rates; a banked turn.
	bank = move_toward(bank, _bank_cmd, 0.7 * dt)
	climb = move_toward(climb, _climb_cmd, (1.2 if phase == "flare" else 2.0) * dt)
	speed = move_toward(speed, _speed_cmd, (1.6 if _speed_cmd > speed else 1.2) * dt)
	speed = maxf(speed, V_LIFT * 0.9)
	heading = wrapf(heading - G * tan(bank) / maxf(speed, 5.0) * dt, -PI, PI)
	pos += forward() * speed * dt + Vector3.UP * climb * dt
	var aoa := clampf(0.06 * pow(V_CRUISE / speed, 2.0), 0.0, 0.2)
	pitch = lerpf(pitch, atan2(climb, speed) + aoa, clampf(dt * 3.0, 0.0, 1.0))
	throttle = clampf(0.55 + (_speed_cmd - speed) * 0.1 + climb * 0.1, 0.25, 1.0)
	# The sea under her (a read every second or so when low).
	_sea_t -= dt
	if _sea_t <= 0.0 and pos.y < sea_y + 30.0:
		_sea_t = 0.8
		if SeaReads.take(): _sea_here = float(sea.call(pos.x, pos.z)) - sea_y
	var floor_y := sea_y + _sea_here + 0.05
	if pos.y <= floor_y + 0.02 and (k == "land" or climb < 0.0):
		_touch_down(floor_y)

func _steer(to: Vector3, v: float) -> void:
	var d := Vector2(to.x - pos.x, to.z - pos.z)
	var want := atan2(-d.x, -d.y)
	var err := wrapf(want - heading, -PI, PI)
	# err > 0: she wants to turn left (heading up), a left bank (negative).
	_bank_cmd = clampf(-err * 1.4, -BANK_MOST, BANK_MOST)
	_speed_cmd = v

func _alt(y: float) -> void:
	_climb_cmd = clampf((y - pos.y) * 0.2, -CLIMB_MOST * 1.2, CLIMB_MOST)

## The approach: line up on the landing run from 500 m out, glide down a
## steady slope, flare over the water, and sit down.
func _land(_dt: float) -> void:
	var at: Vector3 = order.at
	var dir: Vector3 = order.dir
	var rel := Vector3(pos.x - at.x, 0.0, pos.z - at.z)
	var along := rel.dot(dir)            # negative: short of the touch point
	var off := rel.dot(Vector3(-dir.z, 0.0, dir.x))
	if along > -60.0 and phase != "flare" and phase != "approach":
		# Past it or too close to line up: go round, out along the line.
		_steer(at - dir * 520.0 + Vector3(-dir.z, 0.0, dir.x) * 80.0, V_CRUISE)
		_alt(sea_y + 50.0)
		return
	var gate := at - dir * 480.0
	if phase != "approach" and phase != "flare":
		# To the gate on the line, coming at it along the line: if she would
		# meet it head on or across, out past it first (a racetrack).
		var out := gate - dir * 700.0
		if bool(order.get("outbound", false)):
			_steer(out, V_CRUISE)
			if Vector2(out.x - pos.x, out.z - pos.z).length() < 120.0: order.outbound = false
		else:
			# Onto the line: aim 250 m on along it from abreast of her (not
			# past the gate), so she meets the gate heading down the line.
			var gk := minf(along + 250.0, -480.0)
			_steer(at + dir * gk, V_CRUISE)
		_alt(sea_y + 45.0)
		if Vector2(gate.x - pos.x, gate.z - pos.z).length() < 80.0:
			if forward().dot(dir) > 0.8: phase = "approach"
			else: order.outbound = true
		return
	# On the line: aim at a point ahead on it (her cross-track error closes).
	var aim := at + dir * minf(along + 160.0, 60.0) - Vector3(-dir.z, 0.0, dir.x) * off * 0.2
	_steer(aim, V_APPROACH)
	var h := pos.y - (sea_y + _sea_here)
	# A shallow approach (about 3.7 degrees), then the flare: her sink checked
	# more and more as she nears the water (it slows with her height), the
	# throttle off so she bleeds speed and holds her nose up to sit down.
	var want_h := maxf(-along, 0.0) * 0.065 + 1.0
	if h < 6.0 or phase == "flare":
		phase = "flare"
		_climb_cmd = -clampf(0.2 + h * 0.2, 0.2, 1.6)
		_speed_cmd = V_APPROACH - 5.0
	else:
		_climb_cmd = clampf((want_h - h) * 0.35 - speed * 0.085, -3.2, 0.5)

func _touch_down(floor_y: float) -> void:
	airborne = false
	var b: RefCounted = body
	var at := Vector3(pos.x, floor_y - 0.05, pos.z)
	b.place(at, heading)
	b.vel = forward() * speed + Vector3.UP * minf(climb, 0.0) * 0.5
	b.rot = Quaternion(Vector3.UP, heading) * Quaternion(Vector3.RIGHT, clampf(pitch, -0.05, 0.12))
	throttle = 0.0
	phase = "water"
	order = {"kind": "idle", "landed": true}
