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
## the route clears. Ships cruise lofty: CRUISE_CLEAR over the highest ground
## on the way and at least LOFT over the sea, each ship a little higher or
## lower than the next (CRUISE_SPREAD) so a fleet stacks in the sky.
const MOOR_LIFT := 16.0
const CRUISE_CLEAR := 120.0
const LOFT := 210.0
const CRUISE_SPREAD := 70.0
## Flight in the air (m/s and seconds; SPEED, CLIMB and TURN above are per
## sim day and are turned into these by `day_seconds`):
##   AIR_GLIDE  the descent's slope (metres out per metre down)
##   GATE       how far downwind of the mast the final approach begins, so
##              she comes in nose into the wind as a real ship moored
##   HAUL       the reach (m) at which the mast party's lines take her in
##   ACC, VACC  how fast she gathers way and climb (m/s^2)
##   SUBSTEP    the most seconds one integration step covers
const AIR_GLIDE := 5.5
const GATE := 150.0
const HAUL := 28.0
const ACC := 0.9
const VACC := 0.5
const SUBSTEP := 0.25
## How fast a moored ship swings to face the wind at her mast (rad/s).
const WEATHERCOCK := 0.06
## Ships at one dock lie MOOR_SPACING apart, more than a hull's length, so
## swinging to the wind they never touch; the hull on the stocks lies off to
## the side of them (HULL_OFF).
const MOOR_SPACING := 42.0
const HULL_OFF := 40.0
## Keeping apart in the air: a ship is a capsule KEEP_R round its centre
## across and KEEP_H up and down (a 32 m envelope, gondola under); flyers
## within LOOK m of one another at nearly one height step up or down out of
## each other's way (the higher up, the lower down), and any that still
## overlap are eased apart (PUSH m/s).
const KEEP_R := 36.0
const KEEP_H := 13.0
const LOOK := 240.0
const STACK := 28.0
const PUSH := 6.0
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
## When nobody of the crew is at work, hands are hired for the trip (the
## craft goes home after it) instead of a rider taking her over and leaving
## her where she lands. The ferries (scripts/city/ferries/ferries.gd) hire.
var hire_crew := false
var ships: Array = []
## Real seconds per sim day (the launcher's DAY_SECONDS) and the wind the
## ships fly in (world x, z; m/s, the way the air goes). The launcher sets
## both each frame from the sky (EndlessLook's wind, as the sea and the trees
## have it); with no sky the project's default breeze.
var day_seconds := 300.0
var wind := Vector2(0.943858, 0.33035) * 6.5
## Other airships the fleet keeps clear of (the launcher fills it: the
## army's troopship): [centre, across, up and down].
var obstacles: Array = []
## Villager slot -> {from, to, since, urgent}: waiting at dock `from` for
## dock `to`. Urgent riders (people getting away from fighting) board first,
## and a craft goes for them at once, with no crew wait.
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
	# Off the tower, clear of the ground (and the roofs) under her too.
	if side != 0: p.y = maxf(p.y, maxf(map.ground_y(p.x, p.z), map.sea_y) + MOOR_LIFT + 6.0)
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
	p.z += HULL_OFF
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

## Villager `i` waits at dock `from` for a ship to dock `to`; `urgent` puts
## them first in the queue and sends a craft without waiting for crew.
func book(i: int, from: int, to: int, urgent := false) -> bool:
	if from == 0 or to == 0 or from == to: return false
	waiting[i] = {"from": from, "to": to, "since": float(sim.day), "urgent": urgent}
	return true

## Seats in the craft moored at dock `d` or on their way to it.
func seats_at(d: int) -> int:
	var n := 0
	for s: Dictionary in ships:
		if s.state == "hull": continue
		if (int(s.at) == d and s.state == "moored") or ((s.state == "flying" or s.state == "homing") and int(s.dest_dock) == d):
			n += maxi(capacity - (s.riders as Array).size(), 0)
	return n

## Riders waiting at dock `d`.
func waiting_at(d: int) -> int:
	var n := 0
	for i: int in waiting:
		if int(waiting[i].from) == d: n += 1
	return n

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
	if dock_kind == DOCK: _plan_clear()
	for s: Dictionary in ships:
		if s.state == "flying" or s.state == "homing": _fly(s, days, landed)
		elif s.state == "moored" and dock_kind == DOCK and wind.length() > 0.5:
			# At her mast she swings nose into the wind.
			s.heading = rotate_toward(float(s.heading), into_wind(), WEATHERCOCK * days * day_seconds)
	if dock_kind == DOCK: _push_apart(days * day_seconds)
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
			for g: String in ship_cost:
				sim.goods[g] = float(sim.goods.get(g, 0.0)) - float(ship_cost[g])
				sim.book(g, "build " + dock_kind, -float(ship_cost[g]))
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
	_war()
	var v := villagers()
	# Riders waiting by dock.
	var by_dock: Dictionary = {}
	var keys: Array = waiting.keys()
	# Urgent riders first, then by slot.
	keys.sort_custom(func(a: int, b: int) -> bool:
		var ua := bool(waiting[a].get("urgent", false))
		var ub := bool(waiting[b].get("urgent", false))
		return ua if ua != ub else a < b)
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
		if unsafe(here): continue
		var crew_aboard := int(s.crew) >= -1 and int(s.crew) != -2
		# Crew still aboard from a run away from home: back home, taking riders
		# for there (once it's quiet there).
		if crew_aboard and here != int(s.dock) and sim.buildings.has(int(s.dock)):
			# Sent to fetch riders: they go where they are bound first.
			var fetched: Array = (by_dock.get(here, []) as Array).filter(func(k: int) -> bool: return waiting.has(k))
			if bool(s.get("fetching", false)) and not fetched.is_empty() and not unsafe(int(waiting[fetched[0]].to)):
				s.fetching = false
				var bound := int(waiting[fetched[0]].to)
				_load(s, fetched, bound, v)
				_depart(s, bound, "ferry")
				continue
			if unsafe(int(s.dock)): continue
			s.fetching = false
			_load(s, by_dock.get(here, []), int(s.dock), v)
			_depart(s, int(s.dock), "return")
			continue
		var list: Array = (by_dock.get(here, []) as Array).filter(func(k: int) -> bool: return waiting.has(k))
		if not list.is_empty():
			var to := int(waiting[list[0]].to)
			if unsafe(to): continue
			var pilot := int(s.crew) if crew_aboard else _crew_at(here)
			var urgent := bool(waiting[list[0]].get("urgent", false))
			if pilot == -2 and not urgent:
				var since := float(waiting[list[0]].since)
				if float(sim.day) - since < PILOT_WAIT: continue
			_load(s, list, to, v)
			if pilot == -2:
				# Hired hands take her (and home after), or a rider flies
				# it: the ship stays where it lands.
				pilot = -1 if hire_crew else -3
			if pilot >= 0 and not crew_aboard:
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
			if served.has(d) or d == here or not sim.buildings.has(d) or unsafe(d): continue
			if not at_dock_moored(d).is_empty() or _coming(d): continue
			var first: Array = (by_dock[d] as Array).filter(func(k: int) -> bool: return waiting.has(k))
			if first.is_empty(): continue
			if crew == -2 and not bool(waiting[first[0]].get("urgent", false)) and float(sim.day) - float(waiting[first[0]].since) < FETCH_WAIT: continue
			fetch = d
			break
		if fetch != 0:
			if crew >= 0 and not crew_aboard: _board_crew(s, crew)
			elif crew == -1 or (crew == -2 and hire_crew): s.crew = -1
			served[fetch] = true
			s.fetching = true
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
		for g: String in load:
			sim.goods[g] = float(sim.goods.get(g, 0.0)) - float(load[g])
			sim.book(g, "exports", -float(load[g]))
		s.cargo = load
		s.trade_day = float(sim.day)
		var market := _market_for(here)
		if market != 0 and unsafe(market): market = 0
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
	var k := free_slot(to, s)
	s.slot = k
	_route_to(s, moor_pos(to, k), to, job)

## The lowest mooring slot at `dock` that no ship moored there holds and no
## ship flying in has taken (two ships routed at once used to take one
## slot, and met at it).
func free_slot(dock: int, me: Dictionary = {}) -> int:
	var used := {}
	for o: Dictionary in ships:
		if o == me: continue
		var st := String(o.state)
		if (st == "moored" and int(o.at) == dock) or ((st == "flying" or st == "homing") and int(o.dest_dock) == dock):
			used[int(o.get("slot", 0))] = true
	var k := 0
	while used.has(k): k += 1
	return k

## Her slot at `d` on mooring: the one she was routed to if it is still
## hers, else the lowest free one.
func _slot_at(s: Dictionary, d: int) -> int:
	var k := int(s.get("slot", -1))
	if k >= 0 and int(s.get("dest_dock", 0)) == d and free_slot(d, s) <= k:
		var taken := false
		for o: Dictionary in ships:
			if o != s and String(o.state) == "moored" and int(o.at) == d and int(o.get("slot", 0)) == k: taken = true
		if not taken: return k
	return free_slot(d, s)

func _route_to(s: Dictionary, dest: Vector3, to: int, job: String) -> void:
	if s.state != "homing": s.state = "flying"
	s.at = 0
	s.dest = dest
	s.dest_dock = to
	s.job = job
	s.cruise_y = cruise_height(s.pos, dest)
	if dock_kind == DOCK:
		s.cruise_y = float(s.cruise_y) + CRUISE_SPREAD * fposmod(float(s.id) * 0.618034, 1.0)
		s.final = false

## The height a route from `a` to `b` flies at: CRUISE_CLEAR over the highest
## ground under it, LOFT over the sea at least.
func cruise_height(a: Vector3, b: Vector3) -> float:
	var top: float = map.sea_y
	var n := maxi(int(Vector2(b.x - a.x, b.z - a.z).length() / 24.0), 1)
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		top = maxf(top, map.ground_y(p.x, p.z))
	return maxf(maxf(top + CRUISE_CLEAR, maxf(a.y, b.y) + 6.0), map.sea_y + LOFT)

## Every ship and obstacle in the sky now: [ship or {}, centre, across, up
## and down, can move].
func _sky() -> Array:
	var out: Array = []
	for s: Dictionary in ships:
		var st := String(s.state)
		if st == "hull": continue
		out.append([s, s.pos, KEEP_R, KEEP_H, st == "flying" or st == "homing"])
	for o: Array in obstacles: out.append([{}, o[0], float(o[1]), float(o[2]), false])
	return out

## Flyers near one another at nearly one height: the one above keeps at
## least a step over the other, the one below a step under (by id when
## level); a flyer coming over a moored ship or the troopship goes over it.
## Sets each flyer's `y_lo` and `y_hi`, the band its height is held in.
func _plan_clear() -> void:
	var sky := _sky()
	for a: Array in sky:
		if a[4]:
			(a[0] as Dictionary).y_lo = -INF
			(a[0] as Dictionary).y_hi = INF
	for i in sky.size():
		var a: Array = sky[i]
		for j in range(i + 1, sky.size()):
			var b: Array = sky[j]
			if not (a[4] or b[4]): continue
			var pa: Vector3 = a[1]
			var pb: Vector3 = b[1]
			var hd := Vector2(pa.x - pb.x, pa.z - pb.z).length()
			var reach := LOOK * 0.5 * (float(a[2]) + float(b[2])) / KEEP_R
			if hd > reach: continue
			var need := STACK * 0.5 * (float(a[3]) + float(b[3])) / KEEP_H
			var dy := pa.y - pb.y
			if absf(dy) >= need + 4.0: continue
			var a_up := dy > 0.0 or (dy == 0.0 and int((a[0] as Dictionary).get("id", 0)) < int((b[0] as Dictionary).get("id", 0)))
			if not b[4]: a_up = true      # over what cannot move
			if not a[4]: a_up = false
			if a[4] and (b[4] or not _bound_for(a[0], pb)):
				var s: Dictionary = a[0]
				if a_up: s.y_lo = maxf(float(s.y_lo), pb.y + need)
				else: s.y_hi = minf(float(s.y_hi), pb.y - need)
			if b[4] and (a[4] or not _bound_for(b[0], pa)):
				var s: Dictionary = b[0]
				if a_up: s.y_hi = minf(float(s.y_hi), pa.y - need)
				else: s.y_lo = maxf(float(s.y_lo), pa.y + need)

## Whether flyer `s` is coming in to moor beside the ship at `p` (its own
## mast's neighbour; the slots keep them apart there).
func _bound_for(s: Dictionary, p: Vector3) -> bool:
	if not bool(s.get("final", false)): return false
	var d: Vector3 = s.dest
	return Vector2(d.x - p.x, d.z - p.z).length() > KEEP_R - 1.0 and Vector2(d.x - s.pos.x, d.z - s.pos.z).length() < 120.0

## The last word: flyers whose capsules still overlap anything are eased
## apart, across and up or down.
func _push_apart(secs: float) -> void:
	if secs <= 0.0: return
	var sky := _sky()
	for i in sky.size():
		for j in range(i + 1, sky.size()):
			var a: Array = sky[i]
			var b: Array = sky[j]
			if not (a[4] or b[4]): continue
			var pa: Vector3 = (a[0] as Dictionary).pos if a[4] else a[1]
			var pb: Vector3 = (b[0] as Dictionary).pos if b[4] else b[1]
			var r := float(a[2]) * 0.5 + float(b[2]) * 0.5
			var hh := float(a[3]) * 0.5 + float(b[3]) * 0.5
			var flat := Vector2(pa.x - pb.x, pa.z - pb.z)
			var hd := flat.length()
			var dy := pa.y - pb.y
			if hd >= r or absf(dy) >= hh: continue
			var dir := flat / hd if hd > 0.01 else Vector2(1, 0).rotated(float(i * 7 + j))
			var step := minf(PUSH * secs, r - hd)
			var up := minf(PUSH * 0.5 * secs, hh - absf(dy)) * (1.0 if dy >= 0.0 else -1.0)
			var share := 0.5 if a[4] and b[4] else 1.0
			if a[4]:
				var s: Dictionary = a[0]
				s.pos = (s.pos as Vector3) + Vector3(dir.x * step * share, up * share, dir.y * step * share)
			if b[4]:
				var s: Dictionary = b[0]
				s.pos = (s.pos as Vector3) - Vector3(dir.x * step * share, up * share, dir.y * step * share)

## The heading (0 faces -z) that points a ship's nose into the wind.
func into_wind() -> float:
	return atan2(wind.x, wind.y)

## The heading to steer so the ground track runs along `track` (unit, world
## x, z) at airspeed `v` in the wind: she crabs, her nose set up into it.
func crab_heading(track: Vector2, v: float) -> float:
	var n := Vector2(-track.y, track.x)
	var side := wind.dot(n)
	var along := sqrt(maxf(v * v - side * side, v * v * 0.09))
	var air := track * along - n * side
	return atan2(-air.x, -air.y)

## One step of flight. She climbs away from the mast under way (slowly
## while the ground ahead is still close under her), rises to her cruise
## height on a long slant, flies with the wind (crabbing into it to hold her
## course, so she makes way slowly upwind and fast downwind, her ground track
## the sum of the air's and her own), comes down a long glide toward a gate
## downwind of the mast, turns in nose to the wind and creeps up to the mast,
## where the lines take her in. She steers by heading and turn rate, so her
## turns are arcs, never pivots.
func _fly(s: Dictionary, days: float, landed: Array) -> void:
	var total := days * day_seconds
	var n := clampi(ceili(total / SUBSTEP), 1, 400)
	var dt := total / n
	for k in n:
		if _fly_step(s, dt):
			landed.append([s, int(s.dest_dock)])
			return

func _fly_step(s: Dictionary, dt: float) -> bool:
	var v_top := SPEED / day_seconds
	var vz_top := CLIMB / day_seconds
	var turn_top := TURN / day_seconds
	var p: Vector3 = s.pos
	var h := float(s.heading)
	var air := float(s.get("air", 0.0))
	var vy := float(s.get("vy", 0.0))
	var dest: Vector3 = s.dest
	var d2 := Vector2(dest.x, dest.z)
	var p2 := Vector2(p.x, p.z)
	var hd := p2.distance_to(d2)
	var wl := wind.length()
	var wdir := wind / wl if wl > 0.01 else Vector2.ZERO
	var final := bool(s.get("final", false))
	# Toward the gate downwind of the mast, then in to the mast.
	var gate := d2 - wdir * GATE
	if not final and (p2.distance_to(gate) < 60.0 or hd < 70.0): final = true
	s.final = final
	var target := d2 if final else gate
	var to := target - p2
	var track := to.normalized() if to.length() > 0.01 else -wdir
	# The airspeed she wants: full in the cruise, easing off on the final
	# (never below what stems the wind there), slow while she climbs clear.
	var v_want := v_top
	if final: v_want = maxf(clampf(hd / 170.0, 0.12, 1.0) * v_top, wl + 1.2)
	var fwd := Vector2(-sin(h), -cos(h))
	var under := maxf(map.ground_y(p.x, p.z), map.sea_y)
	var ahead := p2 + fwd * 90.0
	var floor_y := maxf(under, maxf(map.ground_y(ahead.x, ahead.y), map.sea_y)) + 28.0
	var near_mast := final and hd < 80.0
	if p.y < floor_y and not near_mast: v_want = minf(v_want, 0.25 * v_top)
	var want_h := crab_heading(track, maxf(maxf(air, v_want), 1.0))
	if final and hd < HAUL * 2.0 and wl > 0.5:
		want_h = lerp_angle(into_wind(), want_h, clampf((hd - HAUL) / HAUL, 0.0, 1.0))
	var err := wrapf(want_h - h, -PI, PI)
	v_want *= clampf(0.45 + 0.55 * cos(err), 0.3, 1.0)
	h = rotate_toward(h, want_h, turn_top * (1.0 + 0.6 * (1.0 - minf(air / v_top, 1.0))) * dt)
	air = move_toward(air, v_want, ACC * dt)
	fwd = Vector2(-sin(h), -cos(h))
	var ground_v := fwd * air + wind
	# Height: the cruise, or the glide down to the mast; never low over the
	# land short of the mast.
	var to_go := hd if final else p2.distance_to(gate) + GATE
	var want_y := minf(float(s.cruise_y), dest.y + to_go / AIR_GLIDE)
	if not near_mast: want_y = maxf(want_y, under + 28.0)
	# Held over or under another's way (_plan_clear); the ground first.
	var held := false
	if not (final and hd < HAUL * 1.5):
		var hi := float(s.get("y_hi", INF))
		var lo := float(s.get("y_lo", -INF))
		if hi < want_y:
			want_y = maxf(hi, under + 28.0)
			held = true
		if lo > want_y:
			want_y = lo
			held = true
	var vy_want := clampf((want_y - p.y) * (0.4 if held else 0.22), -vz_top, vz_top)
	vy = move_toward(vy, vy_want, VACC * (2.0 if held else 1.0) * dt)
	p.x += ground_v.x * dt
	p.z += ground_v.y * dt
	p.y += vy * dt
	# A waypoint, not a mast (a mainland run's end, a point she was sent to):
	# near enough is there, so ships sent to one point don't pile onto it.
	if int(s.get("dest_dock", 0)) == 0 and hd < 40.0 and absf(p.y - dest.y) < 40.0:
		s.pos = p
		s.heading = wrapf(h, -PI, PI)
		s.air = air
		s.vy = vy
		return true
	# The mast party's lines: in reach, she is hauled in to the mast.
	if final and hd < HAUL and absf(p.y - dest.y) < 30.0:
		var pull := minf(3.0 * dt, hd)
		var at := Vector2(p.x, p.z)
		at = at.move_toward(d2, pull + ground_v.length() * dt)
		p.x = at.x
		p.z = at.y
		p.y = move_toward(p.y, dest.y, 2.0 * dt)
		air = minf(air, wl + 0.5)
	s.pos = p
	s.heading = wrapf(h, -PI, PI)
	s.air = air
	s.vy = vy
	if Vector2(dest.x - p.x, dest.z - p.z).length() < 0.5 and absf(p.y - dest.y) < 0.5:
		s.pos = dest
		s.air = 0.0
		s.vy = 0.0
		return true
	return false

func _land_one(s: Dictionary, d: int) -> void:
	if String(s.job) == "hold":
		# Out at her holding point: she waits there (hold_for) till it's quiet.
		_settle(s, 0)
		return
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
			sim.book("coin", "exports", c)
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
	if d != 0: s.slot = _slot_at(s, d)
	s.state = "moored"
	s.job = ""
	s.at = d
	s.dest_dock = 0
	if d != 0:
		s.pos = moor_pos(d, int(s.slot))

func _moor(s: Dictionary, d: int) -> void:
	s.slot = _slot_at(s, d)
	s.state = "moored"
	s.at = d
	s.job = ""
	s.pos = moor_pos(d, int(s.slot))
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

## What a trade run carries: the first good there's enough of to spare
## (past the town's reserve of it).
func _trade_load(v: RefCounted) -> Dictionary:
	for row: Array in TRADE_LOADS:
		var g: String = row[0]
		var have := float(sim.goods.get(g, 0.0))
		if g == "food": have -= FOOD_KEEP * float(v.count if v != null else sim.people)
		# Only what the town can spare past its own reserve (city_sim.reserve).
		elif sim.has_method("reserve"): have -= float(sim.reserve(g))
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

## --- War (scripts/city/danger.gd, sim meta "danger") ------------------------

## m round a mast (or slipway) a war zone must keep off for ships to use it.
const WAR_MARGIN := 60.0
## m past a war zone's edge a ship holds, with nowhere quiet to go.
const HOLD_OFF := 450.0
var fled := 0          ## ships sent off from the fighting (for checks)
var came_back := 0

func _danger() -> Object:
	return sim.get_meta("danger") if sim.has_meta("danger") else null

## Whether dock `d` is in or by a war zone.
func unsafe(d: int) -> bool:
	var dz := _danger()
	if dz == null or d == 0 or not dz.any() or not sim.buildings.has(d): return false
	return dz.hot(moor_pos(d), WAR_MARGIN)

## Ships at a dock in a war zone cast off for a quiet dock (with no riders
## aboard) or a holding point clear of it; ships bound for one turn away and
## hold. Each goes back where it was bound when it's quiet there.
func _war() -> void:
	var dz := _danger()
	if dz == null: return
	for s: Dictionary in ships:
		var st := String(s.state)
		if st == "moored":
			var at := int(s.at)
			if at != 0:
				if unsafe(at): _flee(s, at, "")
			elif s.has("hold_for") and not dz.hot(s.pos, WAR_MARGIN):
				_resume(s)
			elif s.has("hold_for"):
				# The fighting came to her: further off.
				_flee(s, int(s.hold_for), String(s.get("hold_job", "")))
		elif st == "flying":
			var d := int(s.dest_dock)
			if String(s.job) == "hold" and s.has("hold_for") and _can_divert(s):
				# Quiet again before she got out there: straight back.
				_resume(s)
			elif d != 0 and String(s.job) != "hold" and unsafe(d) and _can_divert(s):
				_flee(s, d, String(s.job))

## Back where `s` was bound (her own dock if that's gone), once it's quiet there.
func _resume(s: Dictionary) -> void:
	var d := int(s.hold_for)
	if d == 0 or not sim.buildings.has(d): d = int(s.dock) if sim.buildings.has(int(s.dock)) else _nearest_dock(s.pos)
	if d == 0 or unsafe(d): return
	var job := String(s.get("hold_job", ""))
	s.erase("hold_for")
	s.erase("hold_job")
	came_back += 1
	_route(s, d, job if job != "" else "return")

## Ship `s` keeps clear of the fighting by dock `from`; `job` is what she was
## about there ("" just lying at it), done when she goes back.
func _flee(s: Dictionary, from: int, job: String) -> void:
	fled += 1
	# A ship with no crew aboard: the dock hands take her up.
	if int(s.crew) == -2: s.crew = -1
	var riders := not (s.riders as Array).is_empty()
	var cargo := not (s.get("cargo", {}) as Dictionary).is_empty()
	if not riders and not cargo and job == "":
		var best := 0
		var bd := INF
		for d: int in docks():
			if d == from or unsafe(d): continue
			var dd := moor_pos(d).distance_squared_to(s.pos)
			if dd < bd:
				bd = dd
				best = d
		if best != 0:
			s.erase("hold_for")
			s.erase("hold_job")
			_route(s, best, "refuge")
			return
	s.hold_for = from
	s.hold_job = job
	_route_to(s, _hold_point(s), 0, "hold")

## Where a ship waits out the fighting with no quiet dock: off the nearest
## war zone, HOLD_OFF past its edge, at a cruising height.
func _hold_point(s: Dictionary) -> Vector3:
	var dz := _danger()
	var p: Vector3 = s.pos
	var c: Variant = dz.nearest(p) if dz != null else null
	if c == null: return p
	var r := 0.0
	for sp: Dictionary in dz.spots:
		if (sp.p as Vector3).distance_to(c) < 1.0: r = float(sp.r)
	var out: Vector3 = dz.away(p, r + HOLD_OFF + WAR_MARGIN)
	var w: Rect2 = map.world_rect()
	out.x = clampf(out.x, w.position.x - 200.0, w.end.x + 200.0)
	out.z = clampf(out.z, w.position.y - 200.0, w.end.y + 200.0)
	out.y = maxf(cruise_height(p, out), p.y)
	return out

## Whether `s` can turn away now (an airship always can).
func _can_divert(_s: Dictionary) -> bool:
	return true

## --- Saves -------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out: Array = []
	for s: Dictionary in ships:
		out.append({"dock": s.dock, "at": s.at, "state": s.state, "build": s.build})
	return {"ships": out, "orders": orders.duplicate(), "built": built, "trips": trips, "trade_runs": trade_runs}
