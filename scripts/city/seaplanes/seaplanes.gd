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
## A trip is a path of legs ({p, v (m a sim day), mode: "slip", "water" or
## "air"}): down the slipway when new, taxi out from the mooring to the head
## of a clear run of water, the take-off run, the climb out, the cruise over
## everything between, the approach down to the water off the far slipway, the
## landing run and the taxi in to the mooring. Moored, they lie to a buoy off
## their slipway. Each ship dict also carries `path`, `leg`, `on_water` and
## `plane` (the kind), for the view (seaplane_view.gd).

const SLIP := "seaplane_slip"
const KINDS := ["flying_boat", "floatplane"]
## Metres a sim day (the city's day is 10 s, so time-lapse, as the airships).
const AIR_SPEED := 9000.0
const TAXI_SPEED := 700.0
const RUN_SPEED := 2600.0
const SLIP_SPEED := 160.0
## The take-off and landing runs (m), the climb out and the approach (m out,
## m up), the cruise's clearance over the ground.
const RUN_LEN := 150.0
const CLIMB_OUT := 380.0
const APPROACH := 420.0
const APPROACH_UP := 40.0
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
	var from_dock := int(s.dock) if launch else _dock_under(s.pos)
	if launch:
		var m := mooring(int(s.dock))
		path.append(_leg(m.foot, SLIP_SPEED, "slip"))
		path.append(_leg(dest, TAXI_SPEED, "water"))
		s.path = path
		s.leg = 0
		return
	var start: Vector3 = s.pos
	var cruise_y := float(s.cruise_y)
	if bool(s.get("on_water", false)):
		# Taxi out to the run's head, the run, and up and away.
		var run := _run_from(from_dock, start, float(s.heading))
		var head: Vector3 = run[0]
		var dir: Vector3 = run[1]
		path.append(_leg(head, TAXI_SPEED, "water"))
		var lift := head + dir * RUN_LEN
		path.append(_leg(lift, RUN_SPEED, "water"))
		var up := lift + dir * CLIMB_OUT
		up.y = maxf(cruise_y * 0.5 + map.sea_y * 0.5, map.sea_y + 25.0)
		path.append(_leg(up, AIR_SPEED * 0.7, "air"))
		start = up
	if to != 0 and sim.buildings.has(to):
		var m := mooring(to)
		var dir_in := -(m.run as Vector3)
		var stop: Vector3 = (m.buoy as Vector3) - dir_in * 24.0
		stop.y = map.sea_y
		var touch := stop - dir_in * RUN_LEN
		var gate := touch - dir_in * APPROACH
		gate.y = map.sea_y + APPROACH_UP
		var over := gate - dir_in * 160.0
		over.y = maxf(cruise_y, gate.y)
		var top := start.lerp(over, 0.5)
		top.y = cruise_y
		path.append(_leg(top, AIR_SPEED, "air"))
		path.append(_leg(over, AIR_SPEED, "air"))
		path.append(_leg(gate, AIR_SPEED * 0.6, "air"))
		path.append(_leg(touch, AIR_SPEED * 0.4, "air"))
		path.append(_leg(stop, RUN_SPEED * 0.6, "water"))
		path.append(_leg(dest, TAXI_SPEED, "water"))
	else:
		# Off the map (a mainland run): out at cruise height.
		var out := dest
		out.y = maxf(cruise_y, dest.y)
		path.append(_leg(out, AIR_SPEED, "air"))
	s.path = path
	s.leg = 0

func _leg(p: Vector3, v: float, mode: String) -> Dictionary:
	return {"p": p, "v": v, "mode": mode}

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

## One step along the path's legs.
func _fly(s: Dictionary, days: float, landed: Array) -> void:
	var path: Array = s.get("path", [])
	if path.is_empty():
		super(s, days, landed)
		return
	var left := days
	var leg := int(s.leg)
	var p: Vector3 = s.pos
	while left > 0.0 and leg < path.size():
		var L: Dictionary = path[leg]
		var to: Vector3 = L.p
		var d := p.distance_to(to)
		var go := float(L.v) * left
		var flat := Vector2(to.x - p.x, to.z - p.z)
		if flat.length() > 2.0 and String(L.mode) != "slip":
			var want := atan2(-flat.x, -flat.y)
			s.heading = rotate_toward(float(s.heading), want, TURN * 1.6 * left)
		s.on_water = String(L.mode) != "air"
		if go >= d:
			p = to
			left -= d / maxf(float(L.v), 1.0)
			leg += 1
		else:
			p = p.move_toward(to, go)
			left = 0.0
	s.pos = p
	s.leg = leg
	if leg >= path.size():
		s.path = []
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
	s.on_water = d != 0
	if d != 0:
		var m := mooring(d)
		if not m.is_empty():
			var o: Vector3 = -(m.out as Vector3)
			s.heading = atan2(-o.x, -o.z)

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
		var to := 0
		var far := -1.0
		for d: int in docks():
			if d == here: continue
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
