extends "res://scripts/city/airships/airships.gd"
## The island city's seaplanes: slipways on the shore (building kind
## "seaplane_slip") build them of spruce, ash and doped linen round a bought
## engine, and they fly between the slipways, so they serve the villagers as
## the airships do (the same booking, crews, riders, fetching and trade runs:
## this fleet is an airship fleet with its own craft and its own way of
## getting about). Hooked as sim meta "seaplanes"; with the airships, the
## villagers see both through scripts/city/transit.gd.
##
## Two kinds of the years 1912-1914, built in turn:
##   flying_boat  a Curtiss-type pusher biplane flying boat: a varnished
##                mahogany hull with a planing step, wing-tip floats.
##   floatplane   a Short-type tractor biplane on two main floats and a tail
##                float (the "Folder", whose wings fold back for stowing).
##
## A trip is a path of legs ({p, v0, v1 (m/s at the leg's start and end;
## speed changes evenly over it, v^2 linear in distance), mode: "slip",
## "water" or "air"}): down the slipway when new, taxi out from the mooring to
## the head of a clear run of water, the take-off run (from a crawl to flying
## speed, about 20 s and 220 m), the lift-off held low over the water while
## she gathers speed and the climb steepening out of it, the cruise over
## everything between (flown in banked turns), a long, shallow
## approach (about 3.5 degrees) lined up on the landing run, the flare (her
## sink checked over the last 120 m, nose up, speed bleeding off), the
## touch-down and the run off her way on the water, and the taxi in to the
## mooring. Moored, they lie to a buoy off their slipway. Each ship dict also
## carries `path`, `leg`, `leg_at` (where the leg began), `on_water`, `plane`
## (the kind) and `v`, `vy` (speed and climb now, m/s), for the view
## (seaplane_view.gd), which trims her on the water and pitches her in the air
## from them.

const SLIP := "seaplane_slip"
const KINDS := ["flying_boat", "floatplane"]
## Metres a sim day for one metre a second: the city's day is DAY_SECONDS
## (300 s) at speed x1, so legs flown in m/s keep real-time speeds there.
const MS := 300.0
## Speeds (m/s): the cruise, taxiing, down the slip, off the water (her
## floats come out at V_LIFT), the approach and the touch-down.
const V_AIR := 30.0
const V_TAXI := 3.0
const V_SLIP := 0.55
const V_LIFT := 22.0
const V_APPROACH := 25.0
const V_TOUCH := 20.0
## The take-off run, the climb out, the landing run (m); the approach's slope
## and the height it starts from, the flare's length and height.
const RUN_LEN := 220.0
const CLIMB_OUT := 520.0
const CLIMB_SLOPE := 0.13
const ROLL_LEN := 170.0
const GLIDE := 0.06
const APPROACH_UP := 40.0
const FLARE_LEN := 120.0
const FLARE_UP := 4.0
## Flying her between points: metres a step, the bank her turns are flown at,
## the steepest climb or descent, how near a point counts as reached.
const STEER_STEP := 30.0
const BANK_TURN := 0.42
const STEER_SLOPE := 0.1
const STEER_REACH := 90.0
## A taxiing turn's radius (m).
const TAXI_TURN_R := 14.0
## The fastest her heading may swing (rad/s), against a snap when a trip
## is re-planned under her.
const HEAD_RATE := 1.5
## Moorings: depth wanted under a buoy (m), how far out from the slipway's
## shore they may be looked for (cells), and spacing between buoys (m).
const MOOR_DEPTH := 1.6
const MOOR_REACH_CELLS := 28
const BUOY_SPACING := 16.0

## The island mail: a slipway with a seaplane lying idle at her buoy sends
## her off with the mail (to another slipway, or out to the mainland when it
## is the only one) every MAIL_EVERY days in working hours, a hired pilot at
## the controls if her own crew are not at work.
const MAIL_EVERY := 0.5

var _moor_cache: Dictionary = {}     # slip id -> {buoy, out, along, top, foot}
var mail_runs := 0

func _init(city: RefCounted) -> void:
	super(city)
	dock_kind = SLIP
	ship_cost = {"wood": 16.0, "coin": 6.0}
	build_days = 0.8
	capacity = 2

func _on_built() -> void:
	super()
	_moor_cache.clear()

## --- Where they lie ------------------------------------------------------------

## The slipway's place on the shore and its water: the buoy (on deep enough
## water nearest the slipway), the way out to sea from it, along the shore,
## the slip's head (on land) and its foot (in the water).
func mooring(dock: int) -> Dictionary:
	if _moor_cache.has(dock): return _moor_cache[dock]
	var b: Dictionary = sim.buildings.get(dock, {})
	if b.is_empty(): return {}
	var rect: Rect2i = b.rect
	var cc := rect.position + rect.size / 2
	var centre: Vector3 = map.world_at(cc)
	var best := Vector2i(-1, -1)
	var bd := INF
	var shore := Vector2i(-1, -1)
	var sd := INF
	for dy in range(-MOOR_REACH_CELLS, MOOR_REACH_CELLS + 1):
		for dx in range(-MOOR_REACH_CELLS, MOOR_REACH_CELLS + 1):
			var c := cc + Vector2i(dx, dy)
			if not map.inside(c): continue
			var h: float = map.height_at(c)
			var d2 := float(dx * dx + dy * dy)
			if h < -0.3 and d2 < sd:
				sd = d2
				shore = c
			if h > -MOOR_DEPTH or d2 >= bd: continue
			# Not tucked behind a point: the cells round it are water too.
			var open := true
			for o: Vector2i in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
				if map.height_at(c + o) > -0.5: open = false
			if not open: continue
			bd = d2
			best = c
	if best.x < 0: best = shore if shore.x >= 0 else cc + Vector2i(0, 4)
	var buoy: Vector3 = map.world_at(best)
	buoy.y = map.sea_y
	var out := Vector3(buoy.x - centre.x, 0.0, buoy.z - centre.z)
	out = out.normalized() if out.length() > 0.5 else Vector3.FORWARD
	# A little further out than the first deep cell, clear of the shore.
	buoy += out * 8.0
	var along := Vector3(-out.z, 0.0, out.x)
	# The slip runs from the shed (the building's middle) down to the water.
	var top := centre
	top.y = maxf(map.ground_y(top.x, top.z), map.sea_y) + 0.3
	var foot := top
	for k in 40:
		var p := centre + out * float(k) * 1.5
		if map.ground_y(p.x, p.z) < map.sea_y - 0.6:
			foot = Vector3(p.x, map.sea_y, p.z)
			break
	var m := {"buoy": buoy, "out": out, "along": along, "top": top, "foot": foot,
		"run": _clear_run(buoy, out)}
	_moor_cache[dock] = m
	return m

## The way a take-off from the buoy runs (it ends `RUN_LEN` + CLIMB_OUT on, over
## water all the way): the way out first, then turned more and more to either
## side until one is clear.
func _clear_run(from: Vector3, out: Vector3) -> Vector3:
	for k in 9:
		var a := deg_to_rad(22.0) * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
		var d := out.rotated(Vector3.UP, a)
		var ok := true
		var n := int((RUN_LEN + 40.0 + CLIMB_OUT * 0.5) / 8.0)
		for j in n:
			var p := from + d * (20.0 + float(j) * 8.0)
			if map.ground_y(p.x, p.z) > map.sea_y - 0.5:
				ok = false
				break
		if ok: return d
	return out

## Where a seaplane rides at slipway `dock`'s buoys, slot `k`.
func moor_pos(dock: int, k := 0) -> Vector3:
	var m := mooring(dock)
	if m.is_empty(): return Vector3.ZERO
	var side := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
	var p: Vector3 = m.buoy + (m.along as Vector3) * float(side) * BUOY_SPACING + (m.out as Vector3) * float(absi(side)) * 4.0
	p.y = map.sea_y
	return p

## A hull is built on the slipway's head, nose to the water.
func hull_pos(dock: int) -> Vector3:
	var m := mooring(dock)
	return m.top if not m.is_empty() else Vector3.ZERO

func _new_ship(d: int) -> Dictionary:
	var s := super(d)
	s.plane = KINDS[(int(s.id) - 1) % KINDS.size()]
	s.on_water = false
	s.path = []
	s.leg = 0
	var m := mooring(d)
	if not m.is_empty():
		var o: Vector3 = m.out
		s.heading = atan2(-o.x, -o.z)
	return s

## --- Trips -------------------------------------------------------------------------

func _route_to(s: Dictionary, dest: Vector3, to: int, job: String) -> void:
	var launch: bool = s.state == "hull"
	super(s, dest, to, job)
	var path: Array = []
	s.leg_at = s.pos
	var from_dock := int(s.dock) if launch else _dock_under(s.pos)
	if launch:
		var m := mooring(int(s.dock))
		path.append(_leg(m.foot, V_SLIP, V_SLIP, "slip"))
		path.append(_leg(dest, V_TAXI, V_TAXI, "water"))
		s.path = path
		s.leg = 0
		return
	var start: Vector3 = s.pos
	var cruise_y := float(s.cruise_y)
	var v_now := maxf(float(s.get("v", 0.0)), 0.0)
	# The air part of the trip as points {p, v}, rounded before it is laid.
	var air: Array = []
	if bool(s.get("on_water", false)):
		# Taxi out to the run's head, the run, and up and away.
		var run := _run_from(from_dock, start, float(s.heading))
		var dir: Vector3 = run[1]
		# Swung round on the water (a taxiing turn, TAXI_TURN_R) until she
		# points down the run, and off from there.
		var v_in := maxf(minf(v_now, V_TAXI), 1.0)
		var head := start
		for q: Vector3 in _turn_arc(start, float(s.heading), dir):
			path.append(_leg(q, v_in, V_TAXI, "water"))
			v_in = V_TAXI
			head = q
		head += dir * 12.0
		path.append(_leg(head, V_TAXI, V_TAXI, "water"))
		var lift := head + dir * RUN_LEN
		path.append(_leg(lift, V_TAXI, V_LIFT, "water"))
		# Off: held low over the water while she gathers speed (a slope
		# growing from nothing, h ~ d^1.6), then climbing at CLIMB_SLOPE.
		var hh := maxf(maxf(cruise_y * 0.5 + map.sea_y * 0.5, map.sea_y + 25.0) - map.sea_y, 10.0)
		var dl := maxf(CLIMB_OUT, 1.6 * hh / CLIMB_SLOPE)
		air.append({"p": lift, "v": V_LIFT})
		for u: float in [0.06, 0.13, 0.22, 0.34, 0.48, 0.64, 0.82, 1.0]:
			var q := lift + dir * dl * u
			q.y = map.sea_y + hh * pow(u, 1.6)
			air.append({"p": q, "v": lerpf(V_LIFT, V_AIR, sqrt(u))})
		start = air[-1].p
	else:
		air.append({"p": start, "v": maxf(v_now, V_AIR * 0.9)})
	if to != 0 and sim.buildings.has(to):
		var m := mooring(to)
		var dir_in := -(m.run as Vector3)
		var stop: Vector3 = (m.buoy as Vector3) - dir_in * 24.0
		stop.y = map.sea_y
		var touch := stop - dir_in * ROLL_LEN
		# The approach: down a GLIDE slope from APPROACH_UP to FLARE_UP, then
		# the flare (h ~ u^1.8 over FLARE_LEN, its slope the glide's where it
		# starts), lined up on the run all the way.
		var glide_len := (APPROACH_UP - FLARE_UP) / GLIDE
		var gate := touch - dir_in * (FLARE_LEN + glide_len)
		gate.y = map.sea_y + APPROACH_UP
		# Down to the gate from the cruise no steeper than ~6 degrees.
		var over_y := maxf(cruise_y, gate.y)
		var over := gate - dir_in * maxf(900.0, (over_y - gate.y) / 0.1 + 300.0)
		over.y = over_y
		var top := start.lerp(over, 0.5)
		top.y = cruise_y
		# Flown there as a pilot would: banked turns at her rate of turn, then
		# onto the approach line from well out, lined up by the gate.
		var h0 := float(s.heading) if air.size() < 2 else _yaw_of((air[-1].p as Vector3) - (air[-2].p as Vector3))
		air.append_array(_steer_path(air[-1].p, h0, float(air[-1].v), [{"p": top, "v": V_AIR}, {"p": over, "v": V_AIR}], gate, dir_in))
		air.append({"p": gate, "v": V_APPROACH})
		for u: float in [0.5]:
			var q := gate.lerp(touch - dir_in * FLARE_LEN, u)
			air.append({"p": q, "v": V_APPROACH})
		for u: float in [1.0, 0.75, 0.55, 0.38, 0.24, 0.12, 0.05, 0.0]:
			var q := touch - dir_in * FLARE_LEN * u
			q.y = map.sea_y + 0.22 + (FLARE_UP - 0.22) * pow(u, 1.8)
			air.append({"p": q, "v": lerpf(V_TOUCH, V_APPROACH - 1.0, u)})
		_lay_air(path, air)
		# On the water: her way runs off fast at first (the water's drag grows
		# as the square of her speed), then she settles off the step.
		var mid := touch.lerp(stop, 0.55)
		mid.y = map.sea_y
		path.append(_leg(mid, V_TOUCH, 8.0, "water"))
		path.append(_leg(stop, 8.0, V_TAXI, "water"))
		path.append(_leg(dest, V_TAXI, 0.6, "water"))
	else:
		# Off the map (a mainland run): out at cruise height.
		var out := dest
		out.y = maxf(cruise_y, dest.y)
		var h0 := float(s.heading) if air.size() < 2 else _yaw_of((air[-1].p as Vector3) - (air[-2].p as Vector3))
		air.append_array(_steer_path(air[-1].p, h0, float(air[-1].v), [{"p": out, "v": V_AIR}], Vector3.ZERO, Vector3.ZERO))
		air.append({"p": out, "v": V_AIR})
		_lay_air(path, air)
	s.path = path
	s.leg = 0

## Points round a turning circle from `p`, heading `h`, until she faces `dir`
## (none when she already does).
func _turn_arc(p: Vector3, h: float, dir: Vector3) -> Array:
	var want := atan2(-dir.x, -dir.z)
	var turn := wrapf(want - h, -PI, PI)
	if absf(turn) < 0.2: return []
	var sgn := signf(turn)
	var fwd := Vector3(-sin(h), 0.0, -cos(h))
	# Left turn (heading up) about a centre on her left.
	var left := Vector3(-cos(h), 0.0, sin(h))
	var c := p + left * sgn * TAXI_TURN_R
	var n := maxi(int(absf(turn) / 0.35), 2)
	var out: Array = []
	for i in range(1, n + 1):
		var a := turn * float(i) / float(n)
		var r := (p - c).rotated(Vector3.UP, a)
		var q := c + r
		q.y = map.sea_y
		out.append(q)
	return out

func _leg(p: Vector3, v0: float, v1: float, mode: String) -> Dictionary:
	return {"p": p, "v0": v0, "v1": v1, "mode": mode}

## The air points as legs.
func _lay_air(path: Array, pts: Array) -> void:
	for i in range(1, pts.size()):
		path.append(_leg(pts[i].p, float(pts[i - 1].v), float(pts[i].v), "air"))

static func _yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

## Her way through the air from `p` (heading `h`, `v` m/s) by `targets`
## ({p, v}) and then, when `line_dir` is given, onto the line through
## `line_at` along it, as points every STEER_STEP m: she turns no faster than
## a BANK_TURN bank allows at her speed, climbs or sinks no steeper than
## STEER_SLOPE, and joins the line by a point running ahead of her on it. If
## she comes abreast of `line_at` off the line, she goes out and round again.
## The list ends abreast of `line_at` (or at the last target).
func _steer_path(p: Vector3, h: float, v: float, targets: Array, line_at: Vector3, line_dir: Vector3) -> Array:
	var out: Array = []
	var i := 0
	var go_round := Vector3.INF
	var side := Vector3(-line_dir.z, 0.0, line_dir.x)
	for _n in 3000:
		var tgt: Vector3
		var tv := V_AIR
		if i < targets.size():
			tgt = targets[i].p
			tv = float(targets[i].v)
			if Vector2(tgt.x - p.x, tgt.z - p.z).length() < STEER_REACH:
				i += 1
				continue
		elif line_dir != Vector3.ZERO:
			var rel := Vector3(p.x - line_at.x, 0.0, p.z - line_at.z)
			var along := rel.dot(line_dir)
			var off := rel.dot(side)
			if go_round.is_finite():
				tgt = go_round
				if Vector2(tgt.x - p.x, tgt.z - p.z).length() < STEER_REACH * 1.5: go_round = Vector3.INF
			elif along > -STEER_STEP:
				var lined := absf(off) < 25.0 and Vector3(-sin(h), 0.0, -cos(h)).dot(line_dir) > 0.95
				if lined: break
				go_round = line_at - line_dir * 1100.0 + side * signf(off + 0.01) * 300.0
				go_round.y = line_at.y + 30.0
				continue
			else:
				tgt = line_at + line_dir * minf(along + 280.0, 0.0) - side * off * 0.15
				tgt.y = line_at.y
				tv = V_APPROACH
		else:
			break
		var want := atan2(-(tgt.x - p.x), -(tgt.z - p.z))
		var turn := STEER_STEP * 9.81 * tan(BANK_TURN) / (v * v)
		h = wrapf(h + clampf(wrapf(want - h, -PI, PI), -turn, turn), -PI, PI)
		v = move_toward(v, tv, 0.5 * STEER_STEP / maxf(v, 1.0))
		p += Vector3(-sin(h), 0.0, -cos(h)) * STEER_STEP
		p.y += clampf(tgt.y - p.y, -STEER_SLOPE * STEER_STEP, STEER_SLOPE * STEER_STEP)
		# Never down into the land under her.
		p.y = maxf(p.y, map.ground_y(p.x, p.z) + 30.0)
		out.append({"p": p, "v": v})
	return out

## The slipway whose buoys a point on the water is at, 0 none.
func _dock_under(p: Vector3) -> int:
	var best := 0
	var bd := 90.0 * 90.0
	for d: int in docks():
		var m: Vector3 = mooring(d).get("buoy", Vector3.INF)
		var dd := Vector2(m.x - p.x, m.z - p.z).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best

## [head of the run, its way] for a take-off from `p` at slipway `d` (or
## straight on, clear of the shore, anywhere else).
func _run_from(d: int, p: Vector3, h: float) -> Array:
	if d != 0:
		var m := mooring(d)
		var dir: Vector3 = m.run
		var head: Vector3 = (m.buoy as Vector3) + dir * 20.0
		head.y = map.sea_y
		return [head, dir]
	var f := Vector3(-sin(h), 0.0, -cos(h))
	return [p + f * 10.0, _clear_run(p, f)]

func cruise_height(a: Vector3, b: Vector3) -> float:
	# Lower than the airships: over the sea at 90 m, over land well clear of it.
	var top: float = map.sea_y
	var n := maxi(int(Vector2(b.x - a.x, b.z - a.z).length() / 24.0), 1)
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		top = maxf(top, map.ground_y(p.x, p.z))
	return maxf(top + 60.0, map.sea_y + 90.0)

## One step along the path's legs, at each leg's speed (v^2 eased from v0
## to v1 with distance along it), her heading turning to the way she goes.
func _fly(s: Dictionary, days: float, landed: Array) -> void:
	var path: Array = s.get("path", [])
	if path.is_empty():
		super(s, days, landed)
		return
	var left := days
	var leg := int(s.leg)
	var p: Vector3 = s.pos
	var from: Vector3 = s.get("leg_at", p)
	var v := 0.0
	var vy := 0.0
	var guard := 0
	while left > 0.0 and leg < path.size() and guard < 400:
		guard += 1
		var L: Dictionary = path[leg]
		var to: Vector3 = L.p
		var v0 := float(L.get("v0", float(L.get("v", 0.0)) / MS))
		var v1 := float(L.get("v1", v0))
		var span := maxf(from.distance_to(to), 0.01)
		var d := p.distance_to(to)
		var u := clampf(1.0 - d / span, 0.0, 1.0)
		v = maxf(sqrt(maxf(lerpf(v0 * v0, v1 * v1, u), 0.0)), 0.3)
		var wet := String(L.mode) != "air"
		if wet != bool(s.get("on_water", wet)) and String(L.mode) != "slip":
			print("seaplane %d %s at (%.0f, %.0f) %.1f m/s, day %.2f" % [int(s.id), "alights" if wet else "off the water", p.x, p.z, v, float(sim.day)])
		s.on_water = wet
		# A few metres at a time, so the speed follows the leg's.
		var go := minf(v * MS * left, 12.0)
		var flat := Vector2(to.x - p.x, to.z - p.z)
		if d > 0.01: vy = (to.y - p.y) / d * v
		if String(L.mode) != "slip" and Vector2(to.x - from.x, to.z - from.z).length() > 0.5:
			# Her heading eased through the path's corners: halfway between this
			# leg's way and the last one's where it starts, this leg's at its
			# middle, halfway to the next one's at its end.
			var here := atan2(-(to.x - from.x), -(to.z - from.z))
			var prev := float(s.get("last_way", here))
			var next := here
			if leg + 1 < path.size():
				var n2: Vector3 = path[leg + 1].p
				if Vector2(n2.x - to.x, n2.z - to.z).length() > 0.5: next = atan2(-(n2.x - to.x), -(n2.z - to.z))
			var want := lerp_angle(lerp_angle(prev, here, 0.5), here, u * 2.0) if u < 0.5 else lerp_angle(here, lerp_angle(here, next, 0.5), (u - 0.5) * 2.0)
			s.heading = wrapf(rotate_toward(float(s.heading), want, HEAD_RATE * go / v), -PI, PI)
		if go >= d:
			if Vector2(to.x - from.x, to.z - from.z).length() > 0.5: s.last_way = atan2(-(to.x - from.x), -(to.z - from.z))
			p = to
			left -= d / (v * MS)
			leg += 1
			from = to
		else:
			p = p.move_toward(to, go)
			left -= go / (v * MS)
	s.pos = p
	s.leg = leg
	s.leg_at = from
	s.v = v
	s.vy = vy
	if leg >= path.size():
		s.path = []
		s.v = 0.0
		s.vy = 0.0
		s.on_water = int(s.dest_dock) != 0
		landed.append([s, int(s.dest_dock)])

## What leg `s` is on ("" moored or on the stocks).
static func mode_of(s: Dictionary) -> String:
	var path: Array = s.get("path", [])
	var leg := int(s.get("leg", 0))
	if path.is_empty() or leg >= path.size(): return ""
	return String(path[leg].mode)

func _settle(s: Dictionary, d: int) -> void:
	super(s, d)
	s.path = []
	s.leg = 0
	# She lies to her buoy heading as she came in (her next trip's taxi swings
	# her round).
	s.on_water = d != 0

## --- War --------------------------------------------------------------------

## A seaplane with nowhere quiet to alight goes off toward the mainland.
func _hold_point(s: Dictionary) -> Vector3:
	return _mainland(s.pos)

## Only in the air: on the water or the slip she goes on as she was.
func _can_divert(s: Dictionary) -> bool:
	return mode_of(s) == "air"

## --- The mail -------------------------------------------------------------------

func _decide() -> void:
	super()
	var h := float(sim.day) - floorf(float(sim.day))
	if h < 0.25 or h > 0.75: return
	for s: Dictionary in ships:
		if s.state != "moored" or int(s.at) == 0 or int(s.at) != int(s.dock): continue
		if not (s.riders as Array).is_empty() or int(s.crew) != -2: continue
		if float(sim.day) - float(s.get("mail_day", -INF)) < MAIL_EVERY: continue
		s.mail_day = float(sim.day)
		var here := int(s.at)
		if unsafe(here): continue
		var to := 0
		var far := -1.0
		for d: int in docks():
			if d == here or unsafe(d): continue
			var dd := moor_pos(d).distance_squared_to(moor_pos(here))
			# Not always the same one: the farthest, skipping the last one flown to.
			if d == int(s.get("mail_to", 0)) and docks().size() > 2: continue
			if dd > far:
				far = dd
				to = d
		s.crew = -1
		mail_runs += 1
		if to != 0:
			s.mail_to = to
			_depart(s, to, "ferry")
		else:
			s.cargo = {}
			_route_to(s, _mainland(s.pos), 0, "trade")
			trips += 1
