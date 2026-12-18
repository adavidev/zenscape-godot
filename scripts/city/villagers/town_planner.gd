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
const GOALS := [FOOD_OK, ROOM_OK, WOOD_OK, STONE_OK, HARBOUR_OK, CEMENT_OK, OLIVES_OK, OIL_OK, TRADE_OK, FAITH_OK]
const GOAL_NAMES := ["food", "room", "wood", "stone", "harbour", "cement", "olives", "oil", "trade", "faith"]

const PLAN_EVERY := 0.5
## Villagers one food building keeps fed (a farm with its fields, a fishery).
const FED_PER_FOOD := 10
## Rooms kept spare for the town to grow into.
const SPARE_ROOMS := 4
## ...and one spare room per SPARE_PER villagers past that, so a bigger town
## keeps building ahead of its settlers instead of standing still.
const SPARE_PER := 8
## Infill: a house first tries to open a lane into a gap inside the town
## (open land with buildings within INFILL_GAP cells on both sides), at most
## every INFILL_EVERY days, so the town thickens instead of only sprawling.
const INFILL_GAP := 10
const INFILL_EVERY := 2.0
## At most one maker more per this many villagers (past the first).
const FOOD_SITES_PER := 120
const PER_WOODCUTTER := 25
const PER_QUARRY := 40
const PER_PRESS := 120
const PER_MARKET := 150
## Share of the presses' olives the groves must pick before another press.
const OLIVE_FED := 0.8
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
## Wider rings a new street may start from when the middle is full.
const STREET_REACHES := [40, 70, 100]
## Shortest street worth laying, and the steepest ground it climbs.
const STREET_MIN := 3
const STREET_SLOPE := 22.0
## Lanes: each ALLEY_EVERY days the villagers pave up to ALLEY_CELLS open
## cells that lie between buildings (a building within ALLEY_GAP cells on
## both sides, across or along, or a door's step) and touch a road already,
## so the gaps in the town fill with paving from the streets inward.
const ALLEY_EVERY := 1.0
const ALLEY_CELLS := 40
const ALLEY_GAP := 3

var sim: RefCounted
var map: RefCounted
var villagers: RefCounted
## What the council last decided, for the HUD: "house (room)" etc.
var last := ""
var built := 0
var streets := 0
## Lane cells the villagers have paved between buildings.
var alleys := 0
var _t := 0.0
var _alley_t := 0.0
var _alley_seen := -1
var _infill_t := 0.0
var _no_fit: Dictionary = {}    # kind -> day it may be tried again
## Streets laid out with nothing built along them yet (arrays of cells).
var _empty_streets: Array = []
## No new street while this many laid ones still stand empty.
const EMPTY_STREETS_MAX := 2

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
	if day >= _alley_t:
		_alley_t = day + ALLEY_EVERY
		# Only when something was built since: the pass walks every building.
		var seen: int = sim.buildings.size() * 7 + built
		if seen != _alley_seen:
			_alley_seen = seen
			alleys += _pave_alleys()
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
		# Groves for presses that stand; the oil want plans the first grove.
		if want == OLIVES_OK and sim.count("press") == 0: continue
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
		if sim.is_site(b) and not bool(b.get("done", true)): sited[b.kind] = int(sited.get(b.kind, 0)) + 1
	var food_b := int(kinds.get("farm", 0)) + int(kinds.get("fishery", 0))
	# Enough food: in store past the reserve (the store's cap keeps the farms
	# from hoarding).
	# A big town short of food puts up several farms at once (one per
	# FOOD_SITES_PER villagers), else one at a time.
	var food_sites := int(sited.get("farm", 0)) + int(sited.get("fishery", 0))
	if float(sim.goods.get("food", 0.0)) >= sim.reserve("food") or food_sites >= 1 + n / FOOD_SITES_PER: s |= FOOD_OK
	# Rooms spare, counting houses going up.
	var spare: int = sim.housing() - n
	for b: Dictionary in sim.buildings.values():
		if sim.is_site(b) and b.kind == "house": spare += int(Types.kind("house").residents) if not bool(b.get("done", true)) else Types.STOREY_RESIDENTS
	if spare >= maxi(SPARE_ROOMS, n / SPARE_PER): s |= ROOM_OK
	# Wood and stone: another maker only while the store is under the town's
	# reserve, none while one is going up, and never past one per
	# PER_WOODCUTTER / PER_QUARRY villagers (a short store then means the
	# makers are starved of trees or hands, and the market buys it in).
	if _enough("wood", "woodcutter", kinds, sited, n, PER_WOODCUTTER): s |= WOOD_OK
	if _enough("stone", "quarry", kinds, sited, n, PER_QUARRY): s |= STONE_OK
	# Olives: groves enough to keep the presses going (a press eats what
	# about two groves pick) and olives in store while oil runs short, or no
	# press to feed.
	var presses := int(kinds.get("press", 0))
	var groves := int(kinds.get("olive_grove", 0))
	var press_eats := float(Types.kind("press").eats.olives)
	var pressed: bool = presses == 0 or float(sim.goods.get("olives", 0.0)) >= press_eats or float(sim.goods.get("oil", 0.0)) >= sim.reserve("oil")
	if sited.has("olive_grove") or (groves > 0 and pressed and _olive_supply() >= OLIVE_FED * presses * press_eats): s |= OLIVES_OK
	if n < OIL_FROM or sited.has("press") or (presses > 0 and (float(sim.goods.get("oil", 0.0)) >= sim.reserve("oil") or presses >= 1 + n / PER_PRESS)): s |= OIL_OK
	if n < TRADE_FROM or sited.has("market") or int(kinds.get("market", 0)) >= 1 + n / PER_MARKET: s |= TRADE_OK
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

## Whether the town has enough of good `g` (or of its makers, `kind`).
func _enough(g: String, kind: String, kinds: Dictionary, sited: Dictionary, n: int, per: int) -> bool:
	if sited.has(kind): return true
	var have := int(kinds.get(kind, 0))
	if have == 0: return false
	if have >= 1 + n / per: return true
	return float(sim.goods.get(g, 0.0)) >= sim.reserve(g)

## Olives the town's groves pick in a full day, by the olive trees round them.
func _olive_supply() -> float:
	var out := 0.0
	var per := float(Types.kind("olive_grove").makes.olives)
	for b: Dictionary in sim.buildings.values():
		if b.kind == "olive_grove" and not sim.is_site(b): out += per * sim.nature(b)
	return out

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
	if what == "house" and day >= _infill_t:
		_infill_t = day + INFILL_EVERY
		if _lay_infill():
			last = "lane into the town for a house"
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

## Kinds that sit away from the town (on the shore or other islands) and
## so don't count toward where its middle is.
const OUTLYING := ["airship_dock", "seaplane_slip", "ferry_landing", "harbour", "fishery", "farm", "olive_grove", "woodcutter", "quarry"]

## The middle of town: the mean of its houses' doors (else every building's).
## Docks and slipways stand on every island, so they'd pull it out to sea.
func centre() -> Vector2i:
	var sum := Vector2.ZERO
	var n := 0
	for b: Dictionary in sim.buildings.values():
		if b.kind != "house": continue
		sum += Vector2(b.door)
		n += 1
	if n == 0:
		for b: Dictionary in sim.buildings.values():
			if OUTLYING.has(b.kind): continue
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
	# First along the streets laid for new building.
	var along := _beside_empty_streets(kind)
	var found := _first_fit(kind, along, home_isl)
	if not found.is_empty(): return found
	found = _first_fit(kind, tries, home_isl)
	if not found.is_empty(): return found
	# Any cell along the roads near the middle with open land beside it.
	var near: Array = []
	var far: int = STREET_REACHES[STREET_REACHES.size() - 1]
	var fields: RefCounted = villagers.fields
	for k in graph.field_from:
		var c: Vector2i = graph.cell_of(k)
		if (c - mid).length_squared() > far * far: continue
		for o: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			if _open(c + o, fields):
				near.append(c)
				break
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - mid).length_squared() < (b - mid).length_squared())
	var spots: Array = []
	var seen := {}
	var sz := Types.size(kind)
	for c: Vector2i in near.slice(0, 160):
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-sz.x, 0), Vector2i(0, 1), Vector2i(0, -sz.y), Vector2i(1, -sz.y + 1), Vector2i(-sz.x, -sz.y + 1)]:
			var at: Vector2i = c + o
			if seen.has(at): continue
			seen[at] = true
			spots.append(at)
	return _first_fit(kind, spots, home_isl)

## Plants a woodcutter or grove wants round it before the first fit is
## taken; short of that, the best of the first NATURE_TRIES fits (both
## still work bare ground, at city_sim's WOOD_FLOOR or a grove's 0.4).
const NATURE_GOOD := {"woodcutter": 36, "olive_grove": 12}
const NATURE_TRIES := 16

func _first_fit(kind: String, spots: Array, home_isl: int) -> Dictionary:
	if not NATURE_GOOD.has(kind) or not sim.has_meta("flora"): return _fit_from(kind, spots, home_isl, 0)
	var best := {}
	var most := -1
	var from := 0
	for t in NATURE_TRIES:
		var f := _fit_from(kind, spots, home_isl, from)
		if f.is_empty(): break
		from = int(f.next)
		var r: Rect2i = sim.fit(kind, f.at, int(f.rotation)).rect
		var n: int = sim.nature_count(kind, sim.fit(kind, f.at, int(f.rotation)).door if kind == "woodcutter" else r.get_center())
		if n >= int(NATURE_GOOD[kind]): return f
		if n > most:
			most = n
			best = f
	return best

## The first fit in `spots` from index `from`: {at, rotation, next}.
func _fit_from(kind: String, spots: Array, home_isl: int, from: int) -> Dictionary:
	var graph: RefCounted = villagers.graph
	var fields: RefCounted = villagers.fields
	for si in range(from, spots.size()):
		var at: Vector2i = spots[si]
		for rot in 4:
			var f: Dictionary = sim.fit(kind, at, rot)
			if f.why != "": continue
			var r: Rect2i = f.rect
			if _on_field(r, fields): continue
			if kind == "harbour" and _near_harbour(r): continue
			var door_node: int = graph.nearest(f.door, 2)
			if door_node < 0 or (home_isl >= 0 and graph.island_of(door_node) != home_isl): continue
			return {"at": at, "rotation": rot, "next": si + 1}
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

## Paves the open cells between buildings that touch a road (see ALLEY_*),
## growing inward from the streets a few rings a check. Returns cells paved.
func _pave_alleys() -> int:
	var fields: RefCounted = villagers.fields
	var doors := {}
	var want := {}
	for b: Dictionary in sim.buildings.values():
		if b.kind == "harbour" or b.kind == "farm" or b.kind == "olive_grove": continue
		var r: Rect2i = b.rect
		doors[b.door] = true
		for y in range(r.position.y - 2, r.end.y + 2):
			for x in range(r.position.x - 2, r.end.x + 2):
				var c := Vector2i(x, y)
				if want.has(c) or not _alley_open(c, fields): continue
				if doors.has(c) or _between(c): want[c] = true
	var out: Array = []
	# Rings outward from the roads: a cell joins once a neighbour is paved.
	var added := {}
	for ring in 4:
		var grew := false
		for c: Vector2i in want:
			if added.has(c) or out.size() >= ALLEY_CELLS: continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var k := c + d
				if sim.road_at(k) or added.has(k):
					added[c] = true
					out.append(c)
					grew = true
					break
		if not grew or out.size() >= ALLEY_CELLS: break
	return sim.pave(out) if not out.is_empty() else 0

func _alley_open(c: Vector2i, fields: RefCounted) -> bool:
	if not map.inside(c): return false
	var i: int = map.index(c)
	if sim.occupied[i] != 0 or sim.road_at(c): return false
	if fields != null and fields.field_of[i] != 0: return false
	return map.buildable(c) and map.slope_at(c) <= 24.0

## Whether `c` lies between buildings: one within ALLEY_GAP cells each way
## along x, or each way along y.
func _between(c: Vector2i) -> bool:
	for axis: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		if _built_within(c, axis) and _built_within(c, -axis): return true
	return false

func _built_within(c: Vector2i, dir: Vector2i) -> bool:
	for k in range(1, ALLEY_GAP + 1):
		var p := c + dir * k
		if not map.inside(p): return false
		var id: int = sim.occupied[map.index(p)]
		if id == 0: continue
		var b: Dictionary = sim.buildings.get(id - 1, {})
		return not (b.is_empty() or b.kind == "farm" or b.kind == "olive_grove" or b.kind == "harbour")
	return false

## Opens a lane from a road into the biggest gap inside the town: of the
## straight runs out of road cells near the middle, the one with the most
## cells walled in by buildings on both sides (INFILL_GAP). True when laid.
func _lay_infill() -> bool:
	_prune_streets()
	if _empty_streets.size() >= EMPTY_STREETS_MAX: return false
	var mid := centre()
	var graph: RefCounted = villagers.graph
	var best: Array = []
	var score := 2
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for k in graph.field_from:
		var c: Vector2i = graph.cell_of(k)
		if (c - mid).length_squared() > STREET_REACH * STREET_REACH: continue
		for dir: Vector2i in dirs:
			var run := _street_run(c, dir)
			if run.size() < 3: continue
			var inner := 0
			for p: Vector2i in run:
				if _walled(p, Vector2i(dir.y, dir.x)): inner += 1
			if inner > score:
				score = inner
				best = run
	if best.is_empty(): return false
	var laid := 0
	for c: Vector2i in best:
		if sim.place(Types.ROAD, c).is_empty(): break
		laid += 1
	if laid > 0:
		streets += 1
		_empty_streets.append(best.slice(0, laid))
	return laid > 0

## Whether buildings stand within INFILL_GAP of `p` both ways along `side`.
func _walled(p: Vector2i, side: Vector2i) -> bool:
	var hits := 0
	for s: Vector2i in [side, -side]:
		for k in range(1, INFILL_GAP + 1):
			var q := p + s * k
			if not map.inside(q): break
			var id: int = sim.occupied[map.index(q)]
			if id == 0: continue
			var b: Dictionary = sim.buildings.get(id - 1, {})
			if not b.is_empty() and b.kind != "farm" and b.kind != "olive_grove" and b.kind != "harbour": hits += 1
			break
	return hits == 2

## Lays a straight street of up to STREET_LEN cells out from a road cell
## near the middle into open, buildable, gentle land with room either side.
## Once the middle is built up, out to the edge of town and beyond.
func _lay_street() -> bool:
	# Fill the streets already laid before laying more.
	_prune_streets()
	if _empty_streets.size() >= EMPTY_STREETS_MAX: return false
	var mid := centre()
	var graph: RefCounted = villagers.graph
	var best: Array = []
	var bd := INF
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for reach: int in STREET_REACHES:
		for k in graph.field_from:
			var c: Vector2i = graph.cell_of(k)
			var d := (c - mid).length_squared()
			if d > reach * reach or d >= bd: continue
			for dir: Vector2i in dirs:
				var run := _street_run(c, dir)
				if run.size() < STREET_MIN: continue
				bd = d
				best = run
				break
		if not best.is_empty(): break
	if best.is_empty(): return false
	var laid := 0
	for c: Vector2i in best:
		if sim.place(Types.ROAD, c).is_empty(): break
		laid += 1
	if laid > 0:
		streets += 1
		_empty_streets.append(best.slice(0, laid))
	return laid > 0

## Drops streets that now have a building beside them.
func _prune_streets() -> void:
	var keep: Array = []
	for st: Array in _empty_streets:
		var used := false
		for c: Vector2i in st:
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := c + o
				if map.inside(q) and sim.occupied[map.index(q)] != 0: used = true
			if used: break
		if not used: keep.append(st)
	_empty_streets = keep

## Plots beside the empty streets, for `kind`.
func _beside_empty_streets(kind: String) -> Array:
	var out: Array = []
	var sz := Types.size(kind)
	for st: Array in _empty_streets:
		for c: Vector2i in st:
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-sz.x, 0), Vector2i(0, 1), Vector2i(0, -sz.y), Vector2i(1, -sz.y + 1), Vector2i(-sz.x, -sz.y + 1)]:
				out.append(c + o)
	return out

## The cells a street from road cell `c` heading `dir` would take: open,
## buildable and gentle, with open land beside it to build on.
func _street_run(c: Vector2i, dir: Vector2i) -> Array:
	var side := Vector2i(dir.y, dir.x)
	var out: Array = []
	var fields: RefCounted = villagers.fields
	for k in range(1, STREET_LEN + 1):
		var p: Vector2i = c + dir * k
		if not _open(p, fields) or map.slope_at(p) > STREET_SLOPE: break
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
