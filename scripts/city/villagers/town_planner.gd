extends RefCounted
## The villagers' own town council: what to build next, where, and the
## streets to reach it, planned with GOAP (goap.gd's search) over the town's
## facts rather than one villager's. Its builds go up as sites
## (city_sim.gd `place(..., site = true)`) that the villagers' builders raise
## stage by stage (footings, walls, roof, finished), like the player's orders.
##
## Each check (PLAN_EVERY days) it reads the town (food, rooms, wood, stone,
## oil, trade, faith), takes the most pressing want it can plan for, and
## starts the plan's first step: a building on the nearest plot that fits, a
## storey on a full house, or, when no plot by a road fits, a new street out
## into open land for the next check to build along. At most `max_sites()`
## sites at once. No scene, renderer or input dependencies; deterministic.

const Goap = preload("res://scripts/city/villagers/goap.gd")
const Types = preload("res://scripts/city/building_types.gd")

## Town facts.
const FOOD_OK := 1 << 0
const ROOM_OK := 1 << 1
const WOOD_OK := 1 << 2
const STONE_OK := 1 << 3
const OLIVES_OK := 1 << 4
const OIL_OK := 1 << 5
const TRADE_OK := 1 << 6
const FAITH_OK := 1 << 7
const HAS_WOOD := 1 << 8        ## wood in store for a build
const HAS_STONE := 1 << 9
const HAS_COIN := 1 << 10
## A harbour works on the shore (scripts/city/harbour/), and cement for it.
const HARBOUR_OK := 1 << 11
const CEMENT_OK := 1 << 12

## Actions: name, pre, add, del, cost (goap.gd rows); the name says what to
## build ("raise" a storey on a house).
const ACTIONS := [
	["farm", HAS_WOOD, FOOD_OK, 0, 2],
	["fishery", HAS_WOOD, FOOD_OK, 0, 2],
	["house", HAS_WOOD | HAS_STONE, ROOM_OK, 0, 2],
	["raise", HAS_WOOD | HAS_STONE, ROOM_OK, 0, 3],
	["woodcutter", HAS_STONE, WOOD_OK | HAS_WOOD, 0, 2],
	["quarry", HAS_WOOD, STONE_OK | HAS_STONE, 0, 2],
	["olive_grove", HAS_WOOD, OLIVES_OK, 0, 2],
	["press", OLIVES_OK | HAS_WOOD | HAS_STONE, OIL_OK, 0, 2],
	["market", OIL_OK | HAS_WOOD | HAS_STONE, TRADE_OK, 0, 3],
	["chapel", HAS_STONE | HAS_COIN, FAITH_OK, 0, 3],
	["harbour", HAS_WOOD | HAS_STONE, HARBOUR_OK, 0, 3],
	["lime_kiln", HAS_WOOD | HAS_STONE, CEMENT_OK, 0, 2],
]
## Wants, most pressing first.
const GOALS := [FOOD_OK, ROOM_OK, WOOD_OK, STONE_OK, HARBOUR_OK, CEMENT_OK, OIL_OK, TRADE_OK, FAITH_OK]
const GOAL_NAMES := ["food", "room", "wood", "stone", "harbour", "cement", "oil", "trade", "faith"]

const PLAN_EVERY := 0.5
## Villagers one food building keeps fed (a farm with its fields, a fishery).
const FED_PER_FOOD := 10
## Rooms kept spare for the town to grow into.
const SPARE_ROOMS := 4
const PER_WOODCUTTER := 25
const PER_QUARRY := 30
const OIL_FROM := 25
const TRADE_FROM := 35
const FAITH_PER := 60
## Villagers before the town founds a harbour works; a kiln once its harbour
## is in its second round (harbours.gd REINFORCE_ROUND).
const HARBOUR_FROM := 15
## As the town grows it founds another harbour works for each HARBOUR_PER
## villagers past the first (up to HARBOUR_MAX), once the ones it has are
## past their first round, on its own stretch of shore: at least
## HARBOUR_APART cells from any other (a harbour's works reach 40).
const HARBOUR_PER := 50
const HARBOUR_MAX := 4
const HARBOUR_APART := 55
## Plots tried for a build, nearest the town's middle first.
const PLOTS_TRIED := 80
## How far (cells) a new street runs, and how far from the middle it may start.
const STREET_LEN := 9
const STREET_REACH := 40

var sim: RefCounted
var map: RefCounted
var villagers: RefCounted
## What the council last decided, for the HUD: "house (room)" etc.
var last := ""
var built := 0
var streets := 0
var _t := 0.0
var _no_fit: Dictionary = {}    # kind -> day it may be tried again

func _init(city: RefCounted, folk: RefCounted) -> void:
	sim = city
	map = city.map
	villagers = folk

func max_sites() -> int:
	return 1 + int(villagers.count) / 25

func sites() -> Array:
	var out: Array = []
	for b: Dictionary in sim.buildings.values():
		if sim.is_site(b): out.append(b)
	return out

## Called every sim step with the day.
func step(day: float) -> void:
	if day < _t: return
	_t = day + PLAN_EVERY
	if sites().size() >= max_sites(): return
	var state := facts()
	var avail := (1 << ACTIONS.size()) - 1
	for a in ACTIONS.size():
		if day < float(_no_fit.get(ACTIONS[a][0], -1.0)): avail &= ~(1 << a)
	for g in GOALS.size():
		var want: int = GOALS[g]
		if state & want: continue
		# Never more rooms while the town can't feed who it has.
		if want == ROOM_OK and state & FOOD_OK == 0: continue
		var plan := Goap.search(want, state, avail, ACTIONS)
		if plan.is_empty(): continue
		var what: String = ACTIONS[plan[0]][0]
		if _start(what, day):
			last = "%s (%s)" % [what.replace("_", " "), GOAL_NAMES[g]]
			return

## The town's facts now.
func facts() -> int:
	var s := 0
	var n: int = villagers.count
	var kinds := {}
	var sited := {}
	for b: Dictionary in sim.buildings.values():
		kinds[b.kind] = int(kinds.get(b.kind, 0)) + 1
		if sim.is_site(b) and not bool(b.get("done", true)): sited[b.kind] = true
	var food_b := int(kinds.get("farm", 0)) + int(kinds.get("fishery", 0))
	if food_b * FED_PER_FOOD >= n or float(sim.goods.get("food", 0.0)) > n * 8.0: s |= FOOD_OK
	# Rooms spare, counting houses going up.
	var spare: int = sim.housing() - n
	for b: Dictionary in sim.buildings.values():
		if sim.is_site(b) and b.kind == "house": spare += int(Types.kind("house").residents) if not bool(b.get("done", true)) else Types.STOREY_RESIDENTS
	if spare >= SPARE_ROOMS: s |= ROOM_OK
	if int(kinds.get("woodcutter", 0)) * PER_WOODCUTTER >= maxi(n, 1): s |= WOOD_OK
	if int(kinds.get("quarry", 0)) * PER_QUARRY >= maxi(n, 1): s |= STONE_OK
	if int(kinds.get("olive_grove", 0)) > int(kinds.get("press", 0)) or kinds.has("press"): s |= OLIVES_OK
	if n < OIL_FROM or kinds.has("press"): s |= OIL_OK
	if n < TRADE_FROM or kinds.has("market"): s |= TRADE_OK
	if int(kinds.get("chapel", 0)) * FAITH_PER >= n - 20: s |= FAITH_OK
	var hb: Object = sim.get_meta("harbours") if sim.has_meta("harbours") else null
	if n < HARBOUR_FROM or hb == null or int(kinds.get("harbour", 0)) >= _harbours_wanted(n, hb) or sited.has("harbour"): s |= HARBOUR_OK
	var due := false
	if hb != null:
		for h: Dictionary in hb.harbours.values():
			if int(h.round) >= 1: due = true
	if not due or kinds.has("lime_kiln"): s |= CEMENT_OK
	if float(sim.goods.get("wood", 0.0)) >= 15.0: s |= HAS_WOOD
	if float(sim.goods.get("stone", 0.0)) >= 15.0: s |= HAS_STONE
	if float(sim.goods.get("coin", 0.0)) >= 20.0: s |= HAS_COIN
	return s

## Harbour works the town wants at `n` villagers: one from HARBOUR_FROM, and
## one more each HARBOUR_PER, while every one it has is past its first round.
func _harbours_wanted(n: int, hb: Object) -> int:
	var have := 0
	var grown := true
	for h: Dictionary in hb.harbours.values():
		have += 1
		if int(h.round) < 1: grown = false
	var want := mini(1 + maxi(n - HARBOUR_FROM, 0) / HARBOUR_PER, HARBOUR_MAX)
	return want if grown or have == 0 else have

## Starts building `what`: true when a site (or a storey, or a street toward
## one) went down.
func _start(what: String, day: float) -> bool:
	if what == "raise":
		var h := _house_to_raise()
		if h.is_empty() or not sim.raise_storey(h):
			_no_fit[what] = day + 2.0
			return false
		built += 1
		return true
	var spot := _site_for(what)
	if not spot.is_empty():
		var b: Dictionary = sim.place(what, spot.at, int(spot.rotation), true)
		if not b.is_empty():
			built += 1
			return true
	# Nowhere by a road: lay a street out into open land, build next time.
	if what != "fishery" and what != "harbour" and _lay_street():
		last = "street toward a %s" % what.replace("_", " ")
		return true
	_no_fit[what] = day + 3.0
	return false

## The middle of town: the mean of its doors.
func centre() -> Vector2i:
	var sum := Vector2.ZERO
	var n := 0
	for b: Dictionary in sim.buildings.values():
		sum += Vector2(b.door)
		n += 1
	return Vector2i(sum / n) if n > 0 else Vector2i(map.width / 2, map.height / 2)

## The finished house with room to rise nearest the middle, {} none.
func _house_to_raise() -> Dictionary:
	var mid := centre()
	var best := {}
	var bd := INF
	for b: Dictionary in sim.buildings.values():
		if b.kind != "house" or sim.is_site(b) or int(b.get("extra", 0)) >= Types.MAX_EXTRA_STOREYS: continue
		var d := Vector2(b.door - mid).length_squared() * (1.0 + int(b.get("extra", 0)))
		if d < bd:
			bd = d
			best = b
	return best

## The nearest plot (the island's, else any open cell near a road) where
## `kind` fits, off the fields, joined to the town's roads: {at, rotation}.
func _site_for(kind: String) -> Dictionary:
	var mid := centre()
	var graph: RefCounted = villagers.graph
	var home_isl: int = graph.island_of(graph.nearest(mid, 12))
	var tries: Array = []
	for p: Dictionary in map.plots:
		tries.append(Vector2i(int(p.rect.x), int(p.rect.y)))
	tries.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - mid).length_squared() < (b - mid).length_squared())
	tries = tries.slice(0, PLOTS_TRIED)
	var found := _first_fit(kind, tries, home_isl)
	if not found.is_empty(): return found
	# Any cell along the roads near the middle.
	var near: Array = []
	for k in graph.field_from:
		var c: Vector2i = graph.cell_of(k)
		if (c - mid).length_squared() <= STREET_REACH * STREET_REACH: near.append(c)
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - mid).length_squared() < (b - mid).length_squared())
	var spots: Array = []
	var seen := {}
	var sz := Types.size(kind)
	for c: Vector2i in near.slice(0, 400):
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-sz.x, 0), Vector2i(0, 1), Vector2i(0, -sz.y), Vector2i(1, -sz.y + 1), Vector2i(-sz.x, -sz.y + 1)]:
			var at: Vector2i = c + o
			if seen.has(at): continue
			seen[at] = true
			spots.append(at)
	return _first_fit(kind, spots, home_isl)

func _first_fit(kind: String, spots: Array, home_isl: int) -> Dictionary:
	var graph: RefCounted = villagers.graph
	var fields: RefCounted = villagers.fields
	for at: Vector2i in spots:
		for rot in 4:
			var f: Dictionary = sim.fit(kind, at, rot)
			if f.why != "": continue
			var r: Rect2i = f.rect
			if _on_field(r, fields): continue
			if kind == "harbour" and _near_harbour(r): continue
			var door_node: int = graph.nearest(f.door, 2)
			if door_node < 0 or (home_isl >= 0 and graph.island_of(door_node) != home_isl): continue
			return {"at": at, "rotation": rot}
	return {}

## Whether a harbour yard at `r` would crowd another's works.
func _near_harbour(r: Rect2i) -> bool:
	for b: Dictionary in sim.buildings.values():
		if String(b.kind) != "harbour": continue
		if Vector2(((b.rect as Rect2i).get_center() - r.get_center())).length() < HARBOUR_APART: return true
	return false

func _on_field(r: Rect2i, fields: RefCounted) -> bool:
	if fields == null: return false
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var c := Vector2i(x, y)
			if map.inside(c) and fields.field_of[map.index(c)] != 0: return true
	return false

## Lays a straight street of up to STREET_LEN cells out from a road cell
## near the middle into open, buildable, gentle land with room either side.
func _lay_street() -> bool:
	var mid := centre()
	var graph: RefCounted = villagers.graph
	var best: Array = []
	var bd := INF
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for k in graph.field_from:
		var c: Vector2i = graph.cell_of(k)
		var d := (c - mid).length_squared()
		if d > STREET_REACH * STREET_REACH or d >= bd: continue
		for dir: Vector2i in dirs:
			var run := _street_run(c, dir)
			if run.size() < 4: continue
			bd = d
			best = run
			break
	if best.is_empty(): return false
	var laid := 0
	for c: Vector2i in best:
		if sim.place(Types.ROAD, c).is_empty(): break
		laid += 1
	if laid > 0: streets += 1
	return laid > 0

## The cells a street from road cell `c` heading `dir` would take: open,
## buildable and gentle, with open land beside it to build on.
func _street_run(c: Vector2i, dir: Vector2i) -> Array:
	var side := Vector2i(dir.y, dir.x)
	var out: Array = []
	var fields: RefCounted = villagers.fields
	for k in range(1, STREET_LEN + 1):
		var p: Vector2i = c + dir * k
		if not _open(p, fields) or map.slope_at(p) > 18.0: break
		# Something to build along it: open land on at least one side.
		if k == 1 and not (_open(p + side * 2, fields) or _open(p - side * 2, fields)): break
		out.append(p)
	return out

func _open(c: Vector2i, fields: RefCounted) -> bool:
	if not map.inside(c): return false
	var i: int = map.index(c)
	if sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0: return false
	if fields != null and fields.field_of[i] != 0: return false
	return map.buildable(c)
