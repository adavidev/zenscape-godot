extends RefCounted
## The island city's airships: docks (building kind "airship_dock") build
## them out of wood, and they fly between the docks over the sea, so the
## islands of an archipelago can be lived on as one town.
##
## A ship is a dictionary in `ships`:
##   {id, dock (the dock that built it), at (dock moored at, 0 in the air),
##    state ("hull" while being built, "moored", "flying", "player" while the
##    player has the helm, "homing" when the player let go of it in the air),
##    build (0..1), pos (world), heading (rad, 0 faces -z), cruise_y,
##    dest (world), dest_dock, job ("ferry", "fetch", "trade", "sell",
##    "return", "home"), riders (villager slots aboard), crew (slot at the
##    helm, -1 an unnamed crew, -2 none), cargo {good: amount}, trade_day}
##
## Villagers (scripts/city/villagers/villagers.gd) use it through `book`:
## a villager whose home or job is on another island walks to a dock on its
## own island (GOAP go_dock), then rides (ride_home / ride_work). The fleet
## loads who waits at a moored ship's dock and flies them to their dock; a
## dock worker at work there takes the helm, else after PILOT_WAIT a rider
## flies it themselves. Idle ships with crew fetch riders waiting at docks
## with no ship, and run trade: oil, olives or spare food out to another
## island's dock (or off the map, to the mainland) and coin back.
##
## Deterministic for the same steps; no scene, renderer or input
## dependencies. Hooked as sim meta "airships"; the sim steps it.

const Types = preload("res://scripts/city/building_types.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

const DOCK := "airship_dock"
## Goods a new hull takes, and crew-days (a full crew's shifts) to finish it.
const SHIP_COST := {"wood": 40.0, "coin": 8.0}
const BUILD_DAYS := 1.2
## Share of a crew's rate a hull grows at while nobody is at work on it.
const IDLE_BUILD := 0.3
## Days riders wait at a dock with no ship before an idle ship with no crew
## flies itself over for them.
const FETCH_WAIT := 0.08
## Ships a dock keeps building up to (plus what the player orders).
const SHIPS_PER_DOCK := 1
const MAX_ORDERS := 4
## Flight, in metres per sim day (the city's day is 10 s, so time-lapse).
const SPEED := 6500.0
const CLIMB := 2200.0
const TURN := 30.0                  ## rad per day
## Height over the dock a moored ship rides at its mast, and over the ground
## the route clears.
const MOOR_LIFT := 16.0
const CRUISE_CLEAR := 45.0
const MOOR_SPACING := 15.0
## Riders a ship carries.
const CAPACITY := 8
## Days riders wait for crew before one of them takes the helm.
const PILOT_WAIT := 0.06
## How often (days) moored ships look for work.
const DECIDE_EVERY := 0.01
## Trade: a ship's run at most once a TRADE_EVERY days, by day.
const TRADE_EVERY := 1.0
const TRADE_LOADS := [["oil", 4.0, 12.0, 3.0], ["olives", 10.0, 30.0, 0.6], ["food", 0.0, 40.0, 0.4]]
## Food kept back from trade per villager.
const FOOD_KEEP := 6.0
## How far past the map edge (m) a mainland run flies.
const MAINLAND_OUT := 500.0
## How near (m) a ship the player lets go of must be to a dock to moor there.
const MOOR_REACH := 70.0

var sim: RefCounted
var map: RefCounted
## The building kind, cost, build time and riders of this fleet's craft (the
## seaplanes, scripts/city/seaplanes/seaplanes.gd, are a fleet like this one
## with their own).
var dock_kind := DOCK
var ship_cost: Dictionary = SHIP_COST
var build_days := BUILD_DAYS
var capacity := CAPACITY
var ships: Array = []
## Villager slot -> {from, to, since}: waiting at dock `from` for dock `to`.
var waiting: Dictionary = {}
## Villager slot -> ship id.
var aboard: Dictionary = {}
## Dock id -> extra ships the player ordered (B over a dock).
var orders: Dictionary = {}
var built := 0
var trips := 0
var riders_flown := 0
var trade_runs := 0
var coin_earned := 0.0
var _next_id := 1
var _decide_t := 0.0
var _docks: Array[int] = []
var _docks_dirty := true
var _graph_ver := -1
var _dock_island: Dictionary = {}

func _init(city: RefCounted) -> void:
	sim = city
	map = city.map
	sim.removed.connect(_on_removed)
	sim.placed.connect(func(_b: Dictionary) -> void: _on_built())

func _on_built() -> void:
	_docks_dirty = true
	_dock_island.clear()

## --- Queries --------------------------------------------------------------

func villagers() -> RefCounted:
	return sim.villagers

## The docks, by id (cached; placed and removed buildings refresh it).
func docks() -> Array[int]:
	if _docks_dirty:
		_docks_dirty = false
		_docks.clear()
		var ids: Array = sim.buildings.keys()
		ids.sort()
		for id: int in ids:
			if sim.buildings[id].kind == dock_kind: _docks.append(id)
	return _docks

func ship(id: int) -> Dictionary:
	for s: Dictionary in ships:
		if int(s.id) == id: return s
	return {}

func count_state(state: String) -> int:
	var n := 0
	for s: Dictionary in ships:
		if s.state == state: n += 1
	return n

## The walkable island a dock stands on (0 for all without villagers).
func island_of_dock(dock: int) -> int:
	var v := villagers()
	if v == null: return 0
	if int(v.graph.version) != _graph_ver:
		_graph_ver = int(v.graph.version)
		_dock_island.clear()
	if _dock_island.has(dock): return int(_dock_island[dock])
	var n: int = v._door(dock)
	var isl: int = v.graph.island_of(n) if n >= 0 else -1
	_dock_island[dock] = isl
	return isl

## The dock on `island` nearest cell `c`, 0 none.
func dock_on(island: int, c: Vector2i) -> int:
	var best := 0
	var bd := INF
	for d: int in docks():
		if island_of_dock(d) != island: continue
		var dd := Vector2(sim.buildings[d].door - c).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best

func has_dock_on(island: int) -> bool:
	for d: int in docks():
		if island_of_dock(d) == island: return true
	return false

## Where a ship rides at dock `dock`'s mast, slot `k`.
func moor_pos(dock: int, k := 0) -> Vector3:
	var b: Dictionary = sim.buildings.get(dock, {})
	if b.is_empty(): return Vector3.ZERO
	var rect: Rect2i = b.rect
	var a: Vector3 = map.world_at(rect.position)
	var p := a + Vector3((rect.size.x - 1) * map.cell_size * 0.5, 0.0, (rect.size.y - 1) * map.cell_size * 0.5)
	var top := -INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			top = maxf(top, map.height_at(Vector2i(x, y)))
	p.y = maxf(top, 0.0) + map.sea_y + MOOR_LIFT
	var side := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
	p.x += side * MOOR_SPACING
	return p

## The ships moored at a dock, in slot order (slot 0 rides on the tower).
func at_dock(dock: int) -> Array:
	var out: Array = []
	for s: Dictionary in ships:
		if int(s.at) == dock and s.state == "moored": out.append(s)
	return out

## Where a hull is built: on the ground beside the dock, its gondola's keel on
## a cradle (HULL_LIFT is the keel's depth under the ship's axis).
const HULL_LIFT := 8.2
func hull_pos(dock: int) -> Vector3:
	var p := moor_pos(dock, 0)
	p.x += MOOR_SPACING * 1.3
	p.y = maxf(map.ground_y(p.x, p.z), map.sea_y) + HULL_LIFT
	return p

## The nearest ship to a world point the player could take the helm of
## (moored, built, nobody aboard) within `reach` m, else {}.
func nearest_free(p: Vector3, reach := 120.0) -> Dictionary:
	var best: Dictionary = {}
	var bd := reach * reach
	for s: Dictionary in ships:
		if s.state != "moored" and s.state != "homing": continue
		if not (s.riders as Array).is_empty() or int(s.crew) >= 0: continue
		var d := Vector2(s.pos.x - p.x, s.pos.z - p.z).length_squared()
		if d < bd:
			bd = d
			best = s
	return best

## The dock nearest a world point within `reach` m, 0 none.
func dock_near(p: Vector3, reach := MOOR_REACH) -> int:
	var best := 0
	var bd := reach * reach
	for d: int in docks():
		var m := moor_pos(d)
		var dd := Vector2(m.x - p.x, m.z - p.z).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best

## --- Villagers -------------------------------------------------------------

## Villager `i` waits at dock `from` for a ship to dock `to`.
func book(i: int, from: int, to: int) -> bool:
	if from == 0 or to == 0 or from == to: return false
	waiting[i] = {"from": from, "to": to, "since": float(sim.day)}
	return true

func unbook(i: int) -> void:
	waiting.erase(i)

func is_aboard(i: int) -> bool:
	return aboard.has(i)

## A villager died or left: off the ship and out of the queue.
func forget(i: int) -> void:
	waiting.erase(i)
	if aboard.has(i):
		var s := ship(int(aboard[i]))
		aboard.erase(i)
		if not s.is_empty():
			(s.riders as Array).erase(i)
			if int(s.crew) == i: s.crew = -1

## --- The player -------------------------------------------------------------

## Asks dock `dock` for one more ship.
func order(dock: int) -> bool:
	if not sim.buildings.has(dock) or sim.buildings[dock].kind != dock_kind: return false
	if int(orders.get(dock, 0)) >= MAX_ORDERS: return false
	orders[dock] = int(orders.get(dock, 0)) + 1
	return true

## The player takes the helm of `s` (from nearest_free).
func take_helm(s: Dictionary) -> bool:
	if s.is_empty() or (s.state != "moored" and s.state != "homing"): return false
	s.state = "player"
	s.at = 0
	s.job = ""
	return true

## The player lets go: moored at a dock in reach, else it flies itself to
## the nearest dock.
func leave_helm(s: Dictionary) -> void:
	if s.state != "player": return
	var d := dock_near(s.pos)
	if d != 0:
		_moor(s, d)
		return
	var home := _nearest_dock(s.pos)
	if home == 0:
		s.state = "moored"   # nowhere to go: it hangs where it is
		return
	s.state = "homing"
	_route(s, home, "home")

## --- The step ---------------------------------------------------------------

## `scale`: the sim's shift scale (a full crew over a shift is a day's work).
func step(days: float, scale := 1.0) -> void:
	if days <= 0.0: return
	_dock_island.clear()
	for d: int in docks(): _dock_island[d] = island_of_dock(d)
	_build(days, scale)
	var landed: Array = []
	for s: Dictionary in ships:
		if s.state == "flying" or s.state == "homing": _fly(s, days, landed)
	for l: Array in landed: _land_one(l[0], l[1])
	_decide_t -= days
	if _decide_t <= 0.0:
		_decide_t = DECIDE_EVERY
		_decide()
	# Riders who waited too long at a dock with no ship and no crew coming are
	# let go by the villagers themselves (RIDE_WAIT).

func _build(days: float, scale: float) -> void:
	for d: int in docks():
		var b: Dictionary = sim.buildings[d]
		var own := 0
		var hull: Dictionary = {}
		for s: Dictionary in ships:
			if int(s.dock) == d: own += 1
			if int(s.dock) == d and s.state == "hull": hull = s
		if hull.is_empty() and own < SHIPS_PER_DOCK + int(orders.get(d, 0)) and _afford():
			for g: String in ship_cost: sim.goods[g] = float(sim.goods.get(g, 0.0)) - float(ship_cost[g])
			if own >= SHIPS_PER_DOCK: orders[d] = maxi(int(orders.get(d, 0)) - 1, 0)
			hull = _new_ship(d)
		if hull.is_empty(): continue
		var jobs := maxf(float(Types.kind(dock_kind).jobs), 1.0)
		# The crew build it; with none at work, the islanders get it done slower.
		var rate := float(b.crew) / jobs * scale + IDLE_BUILD
		hull.build = minf(float(hull.build) + rate * days / build_days, 1.0)
		if float(hull.build) >= 1.0:
			# Done: she lifts off the cradle and goes up to the mast.
			built += 1
			_route(hull, d, "home")

func _afford() -> bool:
	for g: String in ship_cost:
		if float(sim.goods.get(g, 0.0)) < float(ship_cost[g]): return false
	return true

func _new_ship(d: int) -> Dictionary:
	var s := {
		"id": _next_id, "dock": d, "at": d, "state": "hull", "build": 0.0,
		"pos": Vector3.ZERO, "heading": 0.0, "cruise_y": 0.0, "dest": Vector3.ZERO, "dest_dock": 0,
		"job": "", "riders": [], "crew": -2, "cargo": {}, "trade_day": -INF,
	}
	_next_id += 1
	ships.append(s)
	s.pos = hull_pos(d)
	return s

## Moored ships look for work: riders first, then fetching, then trade.
func _decide() -> void:
	var v := villagers()
	# Riders waiting by dock.
	var by_dock: Dictionary = {}
	var keys: Array = waiting.keys()
	keys.sort()
	for i: int in keys:
		if v != null and (v.alive.size() <= i or v.alive[i] == 0):
			waiting.erase(i)
			continue
		var w: Dictionary = waiting[i]
		if not by_dock.has(w.from): by_dock[w.from] = []
		(by_dock[w.from] as Array).append(i)
	var served: Dictionary = {}
	for s: Dictionary in ships:
		if s.state != "moored" or int(s.at) == 0: continue
		var here := int(s.at)
		var crew_aboard := int(s.crew) >= -1 and int(s.crew) != -2
		# Crew still aboard from a run away from home: back home, taking riders for there.
		if crew_aboard and here != int(s.dock) and sim.buildings.has(int(s.dock)):
			_load(s, by_dock.get(here, []), int(s.dock), v)
			_depart(s, int(s.dock), "return")
			continue
		var list: Array = (by_dock.get(here, []) as Array).filter(func(k: int) -> bool: return waiting.has(k))
		if not list.is_empty():
			var to := int(waiting[list[0]].to)
			var pilot := int(s.crew) if crew_aboard else _crew_at(here)
			if pilot == -2:
				var since := float(waiting[list[0]].since)
				if float(sim.day) - since < PILOT_WAIT: continue
			_load(s, list, to, v)
			if pilot == -2:
				# A rider flies it: the ship stays where it lands.
				pilot = -3
			elif pilot >= 0 and not crew_aboard:
				_board_crew(s, pilot)
			elif pilot == -1:
				s.crew = -1
			_depart(s, to, "ferry")
			served[here] = true
			continue
		var crew := int(s.crew) if crew_aboard else _crew_at(here)
		# Fetch riders waiting at a dock with no ship there or coming (with
		# no crew here, it flies itself once they've waited FETCH_WAIT).
		var fetch := 0
		for d: int in by_dock:
			if served.has(d) or d == here or not sim.buildings.has(d): continue
			if not at_dock_moored(d).is_empty() or _coming(d): continue
			var first: Array = (by_dock[d] as Array).filter(func(k: int) -> bool: return waiting.has(k))
			if first.is_empty(): continue
			if crew == -2 and float(sim.day) - float(waiting[first[0]].since) < FETCH_WAIT: continue
			fetch = d
			break
		if fetch != 0:
			if crew >= 0 and not crew_aboard: _board_crew(s, crew)
			elif crew == -1: s.crew = -1
			served[fetch] = true
			_depart(s, fetch, "fetch")
			continue
		if crew == -2: continue
		# Trade, once a day, in working hours.
		if float(sim.day) - float(s.trade_day) < TRADE_EVERY: continue
		var h := float(sim.day) - floorf(float(sim.day))
		if h < 0.3 or h > 0.65: continue
		var load := _trade_load(v)
		if load.is_empty(): continue
		if crew >= 0 and not crew_aboard: _board_crew(s, crew)
		elif crew == -1: s.crew = -1
		for g: String in load: sim.goods[g] = float(sim.goods.get(g, 0.0)) - float(load[g])
		s.cargo = load
		s.trade_day = float(sim.day)
		var market := _market_for(here)
		if market != 0: _depart(s, market, "trade")
		else:
			_route_to(s, _mainland(s.pos), 0, "trade")
		trade_runs += 1

func at_dock_moored(d: int) -> Array:
	var out: Array = []
	for s: Dictionary in ships:
		if int(s.at) == d and s.state == "moored": out.append(s)
	return out

func _coming(d: int) -> bool:
	for s: Dictionary in ships:
		if (s.state == "flying" or s.state == "homing") and int(s.dest_dock) == d: return true
	return false

## A dock worker at work at dock `d` now: a villager slot, -1 an unnamed
## crew (counted workers, no villagers), -2 none.
func _crew_at(d: int) -> int:
	var b: Dictionary = sim.buildings.get(d, {})
	if b.is_empty() or int(b.crew) <= 0: return -2
	var v := villagers()
	if v == null: return -1
	for i in v.alive.size():
		if v.alive[i] != 0 and v.job[i] == d and v.inside[i] == d and v.act[i] == Defs.WORK and not aboard.has(i):
			return i
	return -2

func _board_crew(s: Dictionary, i: int) -> void:
	var v := villagers()
	if v == null: return
	s.crew = i
	aboard[i] = int(s.id)
	v.board(i, int(s.at))

## Riders at this dock bound for `to` go aboard, up to CAPACITY.
func _load(s: Dictionary, list: Array, to: int, v: RefCounted) -> void:
	for i: int in list:
		if (s.riders as Array).size() >= capacity: break
		if not waiting.has(i) or int(waiting[i].to) != to: continue
		waiting.erase(i)
		(s.riders as Array).append(i)
		aboard[i] = int(s.id)
		if v != null: v.inside[i] = int(s.at)

func _depart(s: Dictionary, to: int, job: String) -> void:
	_route(s, to, job)
	trips += 1

func _route(s: Dictionary, to: int, job: String) -> void:
	var k := at_dock(to).size()
	_route_to(s, moor_pos(to, k), to, job)

func _route_to(s: Dictionary, dest: Vector3, to: int, job: String) -> void:
	if s.state != "homing": s.state = "flying"
	s.at = 0
	s.dest = dest
	s.dest_dock = to
	s.job = job
	s.cruise_y = cruise_height(s.pos, dest)

## The height a route from `a` to `b` flies at: CRUISE_CLEAR over the highest
## ground under it.
func cruise_height(a: Vector3, b: Vector3) -> float:
	var top: float = map.sea_y
	var n := maxi(int(Vector2(b.x - a.x, b.z - a.z).length() / 24.0), 1)
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		top = maxf(top, map.ground_y(p.x, p.z))
	return maxf(maxf(top + CRUISE_CLEAR, maxf(a.y, b.y) + 6.0), map.sea_y + 60.0)

## One step of flight: up to cruise, across, down onto the mast.
func _fly(s: Dictionary, days: float, landed: Array) -> void:
	var p: Vector3 = s.pos
	var dest: Vector3 = s.dest
	var flat := Vector2(dest.x - p.x, dest.z - p.z)
	var hd := flat.length()
	var down_at := maxf((float(s.cruise_y) - dest.y) * SPEED / CLIMB * 0.6, 30.0)
	var want_y := dest.y if hd < down_at else float(s.cruise_y)
	var climb := CLIMB * days
	p.y = move_toward(p.y, want_y, climb)
	var level := absf(p.y - float(s.cruise_y)) < 8.0 or hd < down_at or p.y > float(s.cruise_y)
	if level and hd > 0.01:
		var go := minf(SPEED * days, hd)
		p.x += flat.x / hd * go
		p.z += flat.y / hd * go
		var want_h := atan2(-flat.x, -flat.y)
		s.heading = rotate_toward(float(s.heading), want_h, TURN * days)
	s.pos = p
	if Vector2(dest.x - p.x, dest.z - p.z).length() < 0.5 and absf(p.y - dest.y) < 0.5:
		landed.append([s, int(s.dest_dock)])

func _land_one(s: Dictionary, d: int) -> void:
	match String(s.job):
		"trade":
			# At the market: sold; back home with the coin.
			var coin := 0.0
			var dist := Vector2(s.pos.x - moor_pos(int(s.dock)).x, s.pos.z - moor_pos(int(s.dock)).z).length()
			for row: Array in TRADE_LOADS:
				coin += float((s.cargo as Dictionary).get(row[0], 0.0)) * float(row[3])
			s.cargo = {"coin": coin * (1.0 + dist / 1500.0)}
			if sim.buildings.has(int(s.dock)):
				_route(s, int(s.dock), "sell")
			else:
				var home := _nearest_dock(s.pos)
				if home != 0: _route(s, home, "sell")
				else: _settle(s, 0)
			return
		"sell":
			var c := float((s.cargo as Dictionary).get("coin", 0.0))
			sim.goods.coin = float(sim.goods.get("coin", 0.0)) + c
			coin_earned += c
			s.cargo = {}
	if d == 0 or not sim.buildings.has(d):
		var near := _nearest_dock(s.pos)
		if near == 0:
			_settle(s, 0)
			return
		_route(s, near, String(s.job))
		return
	# Riders off at their dock.
	var v := villagers()
	for i: int in (s.riders as Array).duplicate():
		aboard.erase(i)
		riders_flown += 1
		if v != null: v.land(i, d)
	s.riders = []
	var crew := int(s.crew)
	# Crew home again (or a rider-flown ship): off duty.
	if d == int(s.dock) or crew == -3:
		if crew >= 0:
			aboard.erase(crew)
			if v != null: v.land(crew, d)
		s.crew = -2
	_settle(s, d)

func _settle(s: Dictionary, d: int) -> void:
	s.state = "moored"
	s.job = ""
	s.at = d
	s.dest_dock = 0
	if d != 0:
		s.pos = moor_pos(d, at_dock(d).size() - 1)

func _moor(s: Dictionary, d: int) -> void:
	s.state = "moored"
	s.at = d
	s.job = ""
	s.pos = moor_pos(d, at_dock(d).size() - 1)
	s.cruise_y = s.pos.y

func _nearest_dock(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for d: int in docks():
		var m := moor_pos(d)
		var dd := Vector2(m.x - p.x, m.z - p.z).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best

## A dock on another island to sell at: the farthest, 0 none (the mainland).
func _market_for(here: int) -> int:
	var isl := island_of_dock(here)
	var best := 0
	var bd := -1.0
	var a := moor_pos(here)
	for d: int in docks():
		if island_of_dock(d) == isl: continue
		var m := moor_pos(d)
		var dd := Vector2(m.x - a.x, m.z - a.z).length_squared()
		if dd > bd:
			bd = dd
			best = d
	return best

## Off the nearest map edge, MAINLAND_OUT past it.
func _mainland(p: Vector3) -> Vector3:
	var r: Rect2 = map.world_rect()
	var gaps := [p.x - r.position.x, r.end.x - p.x, p.z - r.position.y, r.end.y - p.z]
	var k := 0
	for j in 4:
		if gaps[j] < gaps[k]: k = j
	var out := p
	match k:
		0: out.x = r.position.x - MAINLAND_OUT
		1: out.x = r.end.x + MAINLAND_OUT
		2: out.z = r.position.y - MAINLAND_OUT
		3: out.z = r.end.y + MAINLAND_OUT
	out.y = map.sea_y + 70.0
	return out

## What a trade run carries: the first good there's enough of to spare.
func _trade_load(v: RefCounted) -> Dictionary:
	for row: Array in TRADE_LOADS:
		var g: String = row[0]
		var have := float(sim.goods.get(g, 0.0))
		if g == "food": have -= FOOD_KEEP * float(v.count if v != null else sim.people)
		if have >= maxf(float(row[1]), 1.0):
			return {g: minf(have, float(row[2]))}
	return {}

## A dock came down: its hull goes, its ships fly to another dock.
func _on_removed(b: Dictionary) -> void:
	_on_built()
	if b.is_empty() or String(b.get("kind", "")) != dock_kind: return
	var d := int(b.id)
	orders.erase(d)
	for i: int in waiting.keys():
		if int(waiting[i].from) == d or int(waiting[i].to) == d: waiting.erase(i)
	for s: Dictionary in ships.duplicate():
		if s.state == "hull" and int(s.dock) == d:
			ships.erase(s)
			continue
		if int(s.at) == d:
			s.at = 0
			var other := _nearest_dock(s.pos)
			if other != 0 and other != d:
				s.state = "homing"
				_route(s, other, "home")
		if int(s.dock) == d:
			var other := _nearest_dock(s.pos)
			if other != d: s.dock = other

## --- Saves -------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out: Array = []
	for s: Dictionary in ships:
		out.append({"dock": s.dock, "at": s.at, "state": s.state, "build": s.build})
	return {"ships": out, "orders": orders.duplicate(), "built": built, "trips": trips, "trade_runs": trade_runs}
