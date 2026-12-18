extends RefCounted
## The island city's simulation: goods, people, buildings and roads on the
## island grid (island_map.gd), stepped in sim days. Deterministic: the same
## orders and steps give the same city. No scene, renderer or input
## dependencies, so it runs headless in tests and at any frame rate.
##
## A building stands on a rect of cells. Everything but a road must touch a
## road (its own or the island's) on one edge, and its door faces that road.
## People live in houses; workers go to buildings with jobs, food first.
## Each day: buildings make goods by the share of their crew, eat their
## inputs, people eat food, and the town grows into spare houses while fed
## (or shrinks while hungry).

const Types = preload("res://scripts/city/building_types.gd")

signal placed(building: Dictionary)
signal removed(building: Dictionary)
## Lamps added, removed, lit or put out (street_net.gd; the villagers light them).
signal lamps_changed
## A building site went up a stage, or a house took on a storey (Types.WALLS ...).
signal staged(building: Dictionary)

var map: RefCounted
var goods: Dictionary = {}
var people := 0
var day := 0.0
## Building id -> {id, kind, rect: Rect2i, rotation, door: Vector2i, edge, crew,
## stage (Types.FOUNDATION .. FINISHED), progress (builder-days into the
## stage), done (finished once), extra (storeys raised or being raised),
## extra_built}
var buildings: Dictionary = {}
## Per cell: building id + 1 standing there, 0 empty.
var occupied := PackedInt32Array()
## Per cell: 1 where the player laid a road (island roads are map.road).
var roads := PackedByteArray()
## Per cell: 1 where a drawn street is stairs (street_net.gd).
var stairs := PackedByteArray()
## Street lamps: {id, cell, pos, street, side, lit} (street_net.gd).
var lamps: Array = []
var happiness := 0.5
## The villagers (scripts/city/villagers/villagers.gd), when hooked: they
## step with the sim and take over people, eating, growth and crews.
var villagers: RefCounted = null
var _next_id := 1
var _growth := 0.0
## The town's books since the start: good -> {what -> amount}, made (+) by
## each kind of workplace and spent (-) on its inputs and on building. What
## the villagers eat and burn is the rest of a day's change.
var ledger: Dictionary = {}
## Each good's change over the last whole sim day (for the HUD), and the
## store as it stood when that day began.
var trend: Dictionary = {}
var _day_start: Dictionary = {}
var _day_i := -1
## Finished houses, counted once a step (the store grows with them).
var _houses := 0
## On a world map (island_map.gd `nations`), the nation this town is and the
## cells it holds: it builds only there, and the villagers' walk graph and
## the plant cover look only there. The whole grid on a single island.
var nation := 0
var region := Rect2i()
## Order jobs are filled in: food, then raw goods, then the rest.
## How far (cells) a building looks for the plants it lives on (`nature`).
const NATURE_RADIUS := {"woodcutter": 12, "olive_grove": 8, "farm": 8}
## A woodcutter with its own trees felled still brings in this share of its
## rate (deadwood, brush, timber hauled from further off), so the ones the
## town built early aren't idle hands once their trees are down.
const WOOD_FLOOR := 0.35
## Wood a felled tree is worth to a woodcutter's count.
const FELL_WOOD := 3.5
## Food first, then the builders: "site" is every building still going up
## (Types.BUILD_CREW builders each), so a young town houses its settlers
## before its docks, slipways and ferry landings (two hands each, one of each on every
## island of an archipelago) take the rest. The harbour works come next,
## so the harbour grows from the start.
const JOB_ORDER := ["farm", "fishery", "site", "airship_dock", "seaplane_slip", "ferry_landing", "harbour", "woodcutter", "quarry", "lime_kiln", "olive_grove", "press", "market", "chapel"]

func _init(island: RefCounted) -> void:
	map = island
	var n: int = map.width * map.height
	occupied.resize(n)
	roads.resize(n)
	stairs.resize(n)
	region = Rect2i(0, 0, map.width, map.height)
	for k: String in Types.START: goods[k] = float(Types.START[k])
	people = Types.START_PEOPLE

## --- Queries -------------------------------------------------------------

func road_at(c: Vector2i) -> bool:
	if not map.inside(c): return false
	return roads[map.index(c)] != 0 or (map.is_road(c) and occupied[map.index(c)] == 0)

func stairs_at(c: Vector2i) -> bool:
	return map.inside(c) and stairs[map.index(c)] != 0

## Lights or puts out a lamp by id.
func set_lamp(lamp_id: int, lit: bool) -> void:
	for l: Dictionary in lamps:
		if int(l.id) == lamp_id and bool(l.lit) != lit:
			l.lit = lit
			lamps_changed.emit()
			return

func building_at(c: Vector2i) -> Dictionary:
	if not map.inside(c): return {}
	var id := occupied[map.index(c)]
	return buildings.get(id - 1, {}) if id > 0 else {}

func housing() -> int:
	var n := 0
	for b: Dictionary in buildings.values(): n += residents_of(b)
	return n

func jobs() -> int:
	var n := 0
	for b: Dictionary in buildings.values(): n += jobs_of(b)
	return n

## --- Stages ---------------------------------------------------------------

## Whether `b` is still going up (or taking on a storey).
func is_site(b: Dictionary) -> bool:
	return int(b.get("stage", Types.FINISHED)) < Types.FINISHED

## People `b` houses: none till it is first finished, then its kind's and
## STOREY_RESIDENTS for each storey raised.
func residents_of(b: Dictionary) -> int:
	if not bool(b.get("done", true)): return 0
	var n := int(Types.kind(b.kind).residents)
	if n > 0: n += Types.STOREY_RESIDENTS * int(b.get("extra_built", 0))
	return n

## Jobs at `b`: builders while it is a site, else its kind's (none at a
## building still to be finished for the first time).
func jobs_of(b: Dictionary) -> int:
	if is_site(b): return Types.BUILD_CREW
	return int(Types.kind(b.kind).jobs)

## The JOB_ORDER entry `b` is staffed under.
func job_kind(b: Dictionary) -> String:
	return "site" if is_site(b) else String(b.kind)

## Builder-days one stage of `b` takes.
func stage_work(b: Dictionary) -> float:
	var r: Rect2i = b.rect
	return maxf(Types.STAGE_WORK * r.get_area(), Types.STAGE_WORK_MIN)

## Raises a storey on finished house `b` (paid now, built from the walls up),
## or returns false.
func raise_storey(b: Dictionary) -> bool:
	if b.kind != "house" or is_site(b) or int(b.get("extra", 0)) >= Types.MAX_EXTRA_STOREYS: return false
	for g: String in Types.STOREY_COST:
		if float(goods.get(g, 0.0)) < float(Types.STOREY_COST[g]): return false
	for g: String in Types.STOREY_COST:
		goods[g] = float(goods[g]) - float(Types.STOREY_COST[g])
		book(g, "build storey", -float(Types.STOREY_COST[g]))
	b["extra"] = int(b.get("extra", 0)) + 1
	b["stage"] = Types.WALLS
	b["progress"] = 0.0
	_assign()
	staged.emit(b)
	return true

func count(kind: String) -> int:
	var n := 0
	for b: Dictionary in buildings.values():
		if b.kind == kind: n += 1
	return n

func can_afford(kind: String) -> bool:
	var cost: Dictionary = Types.kind(kind).get("cost", {})
	for g: String in cost:
		if float(goods.get(g, 0.0)) < float(cost[g]): return false
	return true

## Why `kind` can't stand at `at` (the rect's top-left) turned `rotation`
## quarter turns, or "" when it can. The door edge it would face is in
## `check(...).edge` via `fit`.
func why_not(kind: String, at: Vector2i, rotation := 0) -> String:
	return String(fit(kind, at, rotation).get("why", ""))

## Where `kind` would stand: {rect, edge, door, why}. `why` is "" when it fits.
func fit(kind: String, at: Vector2i, rotation := 0) -> Dictionary:
	var t := Types.kind(kind)
	if t.is_empty(): return {"why": "no such building"}
	var s := Types.turned_size(kind, rotation)
	var rect := Rect2i(at, s)
	var out := {"rect": rect, "edge": "", "door": Vector2i(-1, -1), "why": ""}
	if not can_afford(kind):
		out.why = "too dear"
		return out
	var max_slope := float(t.max_slope)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not map.inside(c):
				out.why = "off the island"
				return out
			if not region.has_point(c):
				out.why = "another nation's land"
				return out
			if occupied[map.index(c)] != 0 or roads[map.index(c)] != 0 or map.is_road(c):
				out.why = "taken"
				return out
			if not map.buildable(c):
				out.why = "can't build on " + String(map.terrain_at(c))
				return out
			if map.slope_at(c) > max_slope:
				out.why = "too steep"
				return out
	if kind == Types.ROAD: return out
	var near := String(t.near)
	if near != "":
		var found := false
		var reach := int(t.get("near_reach", 1))
		if reach > 1:
			var around := rect.grow(reach)
			for y in range(around.position.y, around.end.y):
				for x in range(around.position.x, around.end.x):
					if not found and map.terrain_at(Vector2i(x, y)) == near: found = true
		else:
			for e: String in map.EDGES:
				for c: Vector2i in map.edge_cells(rect, e):
					if map.terrain_at(c) == near: found = true
		if not found:
			out.why = "needs " + near + " beside it"
			return out
	# The door: the first edge (turned with the building) that meets a road.
	for k in 4:
		var e: String = map.EDGES[(k + 2 + rotation) % 4]
		for c: Vector2i in map.edge_cells(rect, e):
			if road_at(c):
				out.edge = e
				out.door = c
				return out
	out.why = "needs a road"
	return out

## --- Orders --------------------------------------------------------------

## Builds `kind` at `at` if it fits and is paid for; returns the building or {}.
## Places `kind` at `at`; `site` leaves it as footings for the builders.
func place(kind: String, at: Vector2i, rotation := 0, site := false) -> Dictionary:
	var f := fit(kind, at, rotation)
	if f.why != "": return {}
	var cost: Dictionary = Types.kind(kind).get("cost", {})
	for g: String in cost:
		goods[g] = float(goods.get(g, 0.0)) - float(cost[g])
		book(g, "build " + kind, -float(cost[g]))
	var rect: Rect2i = f.rect
	if kind == Types.ROAD:
		roads[map.index(rect.position)] = 1
		var r := {"id": 0, "kind": kind, "rect": rect, "rotation": 0, "door": rect.position, "edge": "", "crew": 0}
		placed.emit(r)
		return r
	var id := _next_id
	_next_id += 1
	var b := {"id": id, "kind": kind, "rect": rect, "rotation": rotation, "door": f.door, "edge": f.edge, "crew": 0,
		"stage": Types.FOUNDATION if site else Types.FINISHED, "progress": 0.0, "done": not site, "extra": 0, "extra_built": 0}
	buildings[id] = b
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			occupied[map.index(Vector2i(x, y))] = id + 1
	_assign()
	placed.emit(b)
	return b

## A road cell laid where a placed road couldn't go (a track down a steep
## shore to a slipway): free, and as a player road otherwise.
func lay_track(c: Vector2i) -> void:
	if not map.inside(c) or road_at(c): return
	roads[map.index(c)] = 1
	placed.emit({"id": 0, "kind": Types.ROAD, "rect": Rect2i(c, Vector2i.ONE), "rotation": 0, "door": c, "edge": "", "crew": 0})

## Road cells the villagers pave themselves (the lanes between houses), all
## at once and free: one change for the views, not one per cell.
func pave(cells: Array) -> int:
	var n := 0
	var box := Rect2i()
	for c: Vector2i in cells:
		if not map.inside(c) or road_at(c) or occupied[map.index(c)] != 0: continue
		roads[map.index(c)] = 1
		box = Rect2i(c, Vector2i.ONE) if n == 0 else box.expand(c).expand(c + Vector2i.ONE)
		n += 1
	if n > 0: placed.emit({"id": 0, "kind": Types.ROAD, "rect": box, "rotation": 0, "door": box.position, "edge": "", "crew": 0})
	return n

## Takes down what stands at `c` (a building or a player road); half the cost back.
func demolish(c: Vector2i) -> bool:
	if not map.inside(c): return false
	var i: int = map.index(c)
	if roads[i] != 0:
		roads[i] = 0
		removed.emit({"id": 0, "kind": Types.ROAD, "rect": Rect2i(c, Vector2i.ONE)})
		return true
	var b := building_at(c)
	if b.is_empty(): return false
	var rect: Rect2i = b.rect
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			occupied[map.index(Vector2i(x, y))] = 0
	buildings.erase(b.id)
	var cost: Dictionary = Types.kind(b.kind).get("cost", {})
	for g: String in cost: goods[g] = float(goods.get(g, 0.0)) + floorf(float(cost[g]) * 0.5)
	_assign()
	removed.emit(b)
	return true

## How much of good `g` the store holds (INF for coin and untracked goods).
func store_cap(g: String) -> float:
	if not Types.STORE_BASE.has(g): return INF
	return float(Types.STORE_BASE[g]) + float(Types.STORE_PER_HOUSE.get(g, 0.0)) * _houses

## What the town wants on hand of good `g` (0 when it keeps no reserve).
func reserve(g: String) -> float:
	if not Types.RESERVE_BASE.has(g): return 0.0
	var n: int = villagers.count if villagers != null else people
	return minf(float(Types.RESERVE_BASE[g]) + float(Types.RESERVE_PER_HEAD.get(g, 0.0)) * n, store_cap(g) * Types.RESERVE_MAX)

## Market `b`'s crew trade with the ships and the mainland: buy in what the
## town is short of (the shortest first) while it has coin to spare, then
## sell what fills the store, up to MARKET_TRADE units a full crew's day.
func _trade(b: Dictionary, days: float) -> void:
	var t := Types.kind(b.kind)
	var left := Types.MARKET_TRADE * float(b.crew) / maxf(float(t.jobs), 1.0) * days
	if left <= 0.0: return
	var short: Array = []
	var upto := 1.0 if float(goods.get("coin", 0.0)) > Types.COIN_RICH else Types.BUY_UNDER
	for g: String in Types.PRICE:
		var want := reserve(g)
		if want > 0.0 and float(goods.get(g, 0.0)) < want * upto: short.append(g)
	short.sort_custom(func(a: String, c: String) -> bool: return float(goods.get(a, 0.0)) / reserve(a) < float(goods.get(c, 0.0)) / reserve(c))
	for g: String in short:
		var unit := float(Types.PRICE[g]) * Types.BUY_MARKUP
		var spend := float(goods.get("coin", 0.0)) - Types.COIN_KEEP
		var n := minf(minf(reserve(g) * upto - float(goods.get(g, 0.0)), left), spend / unit)
		if n <= 0.0: continue
		goods[g] = float(goods.get(g, 0.0)) + n
		goods.coin = float(goods.get("coin", 0.0)) - n * unit
		book(g, "market buys", n)
		book("coin", "market buys", -n * unit)
		left -= n
	for g: String in Types.PRICE:
		if left <= 0.0: return
		var over := float(goods.get(g, 0.0)) - store_cap(g) * Types.SELL_AT
		var n := minf(over, left)
		if n <= 0.0: continue
		goods[g] = float(goods.get(g, 0.0)) - n
		var unit := float(Types.PRICE[g]) * Types.SELL_SHARE
		goods.coin = float(goods.get("coin", 0.0)) + n * unit
		book(g, "market sells", -n)
		book("coin", "market sells", n * unit)
		left -= n

## Pays `worker_days` of wages from the store, as far as the coin goes.
func _pay(worker_days: float) -> void:
	var c := minf(worker_days * Types.WAGE, maxf(float(goods.get("coin", 0.0)), 0.0))
	if c <= 0.0: return
	goods.coin = float(goods.coin) - c
	book("coin", "wages", -c)

## Books `amount` of good `g` (+ made, - spent) under `what`.
func book(g: String, what: String, amount: float) -> void:
	var row: Dictionary = ledger.get(g, {})
	row[what] = float(row.get(what, 0.0)) + amount
	ledger[g] = row

## --- The day ---------------------------------------------------------------

func step(days: float) -> void:
	if days <= 0.0: return
	day += days
	if villagers != null:
		_step_villagers(days)
		return
	_assign()
	_work_all(days)
	# People eat.
	var want := people * Types.FOOD_PER_RESIDENT * days
	var food := float(goods.get("food", 0.0))
	var fed := 1.0 if want <= 0.0 else clampf(food / want, 0.0, 1.0)
	goods.food = maxf(food - want, 0.0)
	# Happiness eases toward what the town offers.
	var target := 0.35 + 0.4 * fed + 0.075 * minf(count("chapel"), 2.0) + (0.1 if float(goods.get("oil", 0.0)) > 0.0 else 0.0)
	happiness = lerpf(happiness, clampf(target, 0.0, 1.0), clampf(days * 0.5, 0.0, 1.0))
	# Growth into spare homes while fed and content; hunger drives people off.
	var room := housing() - people
	if fed >= 1.0 and room > 0:
		_growth += days * (0.5 + happiness) * 1.5
	elif fed < 0.6:
		_growth -= days * (1.0 - fed) * 2.0
	elif room < 0:
		_growth -= days * 1.0
	while _growth >= 1.0 and housing() > people:
		people += 1
		_growth -= 1.0
	while _growth <= -1.0 and people > 0:
		people -= 1
		_growth += 1.0
	_growth = clampf(_growth, -1.0, 1.0)
	_assign()
	if has_meta("airships"): get_meta("airships").step(days, 1.0)
	if has_meta("seaplanes"): get_meta("seaplanes").step(days, 1.0)
	if has_meta("ferries"): get_meta("ferries").step(days, 1.0)
	if has_meta("harbours"): get_meta("harbours").step(days)

## The day with villagers: they move, eat meal by meal and set each
## building's crew to who is at work there now; a full crew over a shift
## (villager_defs WORK_START..WORK_END) makes a day's goods.
func _step_villagers(days: float) -> void:
	villagers.step(days)
	var scale: float = villagers.shift_scale()
	_work_all(days * scale)
	if has_meta("airships"): get_meta("airships").step(days, scale)
	if has_meta("seaplanes"): get_meta("seaplanes").step(days, scale)
	if has_meta("ferries"): get_meta("ferries").step(days, scale)
	if has_meta("harbours"): get_meta("harbours").step(days)
	var fed: float = villagers.fed_share()
	var target := 0.35 + 0.4 * fed + 0.075 * minf(count("chapel"), 2.0) + (0.1 if float(goods.get("oil", 0.0)) > 0.0 else 0.0)
	happiness = lerpf(happiness, clampf(target, 0.0, 1.0), clampf(days * 0.5, 0.0, 1.0))

## Every workplace and site works its share, in JOB_ORDER (inputs go to
## the first). One pass to sort them; finished houses have nothing to do.
func _work_all(days: float) -> void:
	if int(day) != _day_i:
		_day_i = int(day)
		for g: String in goods: trend[g] = float(goods[g]) - float(_day_start.get(g, goods[g]))
		_day_start = goods.duplicate()
	var by: Dictionary = {}
	_houses = 0
	for b: Dictionary in buildings.values():
		var k: String = b.kind
		if k == "house" and bool(b.get("done", true)): _houses += 1
		if int(b.get("stage", Types.FINISHED)) < Types.FINISHED: k = "site"
		elif k == "house": continue
		if by.has(k): (by[k] as Array).append(b)
		else: by[k] = [b]
	for kind: String in JOB_ORDER:
		var list: Variant = by.get(kind)
		if list == null: continue
		for b: Dictionary in list: _work(b, days)

func _work(b: Dictionary, days: float) -> void:
	if is_site(b):
		_build(b, days)
		return
	var t := Types.kind(b.kind)
	var jobs_here := int(t.jobs)
	if jobs_here <= 0 or int(b.crew) <= 0: return
	var share := float(b.crew) / jobs_here * days
	# Inputs limit the share.
	var eats: Dictionary = t.eats
	for g: String in eats:
		var need := float(eats[g]) * share
		if need > 0.0: share = minf(share, float(goods.get(g, 0.0)) / float(eats[g]))
	if share <= 0.0:
		if b.kind == "market": _trade(b, days)
		return
	var makes: Dictionary = t.makes
	var k := nature(b)
	# A full store: the crew make only what still fits (none, when full).
	for g: String in makes:
		var room := store_cap(g) - float(goods.get(g, 0.0))
		if room <= 0.0: share = 0.0
		elif float(makes[g]) * share * k > room: share = room / (float(makes[g]) * maxf(k, 0.001))
	if share <= 0.0:
		if b.kind == "market": _trade(b, days)
		return
	_pay(share * jobs_here)
	for g: String in eats:
		goods[g] = float(goods.get(g, 0.0)) - float(eats[g]) * share
		book(g, b.kind, -float(eats[g]) * share)
	for g: String in makes:
		goods[g] = float(goods.get(g, 0.0)) + float(makes[g]) * share * k
		book(g, b.kind, float(makes[g]) * share * k)
	if b.kind == "market": _trade(b, days)
	# A woodcutter fells the trees it cuts (one per FELL_WOOD wood); they grow back in time.
	if b.kind == "woodcutter" and has_meta("flora"):
		var flora: Object = get_meta("flora")
		b["fell_acc"] = float(b.get("fell_acc", 0.0)) + float(makes.get("wood", 0.0)) * share * k / FELL_WOOD
		while float(b.fell_acc) >= 1.0:
			b.fell_acc = float(b.fell_acc) - 1.0
			var tree: Vector2i = flora.nearest(b.door, NATURE_RADIUS.woodcutter, flora.WOOD)
			if tree.x < 0: break
			flora.fell(tree)
			b["nature_day"] = -INF

## Builders on site `b` put in their share of a crew's day; a stage done,
## the next begins, and the last finishes it.
func _build(b: Dictionary, days: float) -> void:
	if int(b.crew) <= 0: return
	_pay(float(b.crew) * days)
	b.progress = float(b.get("progress", 0.0)) + float(b.crew) / Types.BUILD_CREW * days
	if float(b.progress) < stage_work(b): return
	b.progress = 0.0
	b.stage = int(b.stage) + 1
	if int(b.stage) >= Types.FINISHED:
		b.stage = Types.FINISHED
		b.done = true
		b.extra_built = int(b.get("extra", 0))
	_assign()
	staged.emit(b)

## How the land round a building helps it (1 is the table's own rate), from the
## island's plants (sim meta "flora", scripts/city/island_flora.gd): a
## woodcutter cuts as much as the trees within reach give (WOOD_FLOOR with
## none), an olive grove wants olive trees round it, a farm does better on
## wheat land. Counted again once a sim day, or after a fell.
func nature(b: Dictionary) -> float:
	if not NATURE_RADIUS.has(b.kind) or not has_meta("flora"): return 1.0
	if day - float(b.get("nature_day", -INF)) < 1.0: return float(b.get("nature", 1.0))
	var n := nature_count(b.kind, b.door if b.kind == "woodcutter" else (b.rect as Rect2i).get_center())
	var k := 1.0
	match b.kind:
		"woodcutter": k = clampf(float(n) / 40.0, WOOD_FLOOR, 1.5)
		"olive_grove": k = 0.4 + 0.8 * minf(float(n) / 15.0, 1.0)
		"farm": k = 1.0 + 0.5 * minf(float(n) / 20.0, 1.0)
	b["nature"] = k
	b["nature_day"] = day
	return k

## The plants that count for `kind` within its reach of `at`.
func nature_count(kind: String, at: Vector2i) -> int:
	if not NATURE_RADIUS.has(kind) or not has_meta("flora"): return -1
	var flora: Object = get_meta("flora")
	var wanted: Array = flora.WOOD if kind == "woodcutter" else (["olive"] if kind == "olive_grove" else ["wheat"])
	return flora.count_near(at, NATURE_RADIUS[kind], wanted)

## Workers to jobs, in JOB_ORDER, one building at a time, oldest first.
func _assign() -> void:
	if villagers != null: return
	var free := people
	var ids := buildings.keys()
	ids.sort()
	for b: Dictionary in buildings.values(): b.crew = 0
	for kind: String in JOB_ORDER:
		for id: int in ids:
			var b: Dictionary = buildings[id]
			if job_kind(b) != kind: continue
			var take := mini(jobs_of(b), free)
			b.crew = take
			free -= take

## --- The contract ----------------------------------------------------------

## A building as a contract plot for the WFC pass (island-contract.md).
func plot_for(b: Dictionary) -> Dictionary:
	var rect: Rect2i = b.rect
	var hints := {}
	for e: String in map.EDGES: hints[e] = _edge_hint(rect, e)
	var base := 0.0
	var top := -INF
	var lo := INF
	var steep := 0.0
	var cells := PackedFloat32Array()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			var h: float = map.height_at(c)
			cells.append(snappedf(h, 0.01))
			base += h
			top = maxf(top, h)
			lo = minf(lo, h)
			steep = maxf(steep, map.slope_at(c))
	base /= float(rect.size.x * rect.size.y)
	var centre := rect.position + rect.size / 2
	return {
		"id": int(b.id),
		"rect": {"x": rect.position.x, "y": rect.position.y, "w": rect.size.x, "h": rect.size.y},
		"entranceEdge": String(b.edge), "roadCell": {"x": b.door.x, "y": b.door.y},
		"baseHeight": snappedf(base, 0.01), "heightRange": snappedf(top - lo, 0.01), "maxSlope": snappedf(steep, 0.1),
		"style": map.style_at(centre),
		"seed": int(hash([map.seed, b.id, rect.position.x, rect.position.y]) & 0x7fffffff),
		"edgeHints": hints,
		"heights": Array(cells),
		"buildingType": String(Types.kind(b.kind).get("wfc", "")),
		# Storeys raised on a house (Types.MAX_EXTRA_STOREYS), for the WFC pass.
		"extraStoreys": int(b.get("extra", 0)),
	}

func _edge_hint(rect: Rect2i, edge: String) -> String:
	var tally := {"road": 0, "plot": 0, "sea": 0, "cliff": 0, "open": 0}
	for c: Vector2i in map.edge_cells(rect, edge):
		if road_at(c): tally.road += 1
		elif map.inside(c) and occupied[map.index(c)] != 0: tally.plot += 1
		elif map.terrain_at(c) == "sea": tally.sea += 1
		elif map.terrain_at(c) == "cliff" or map.slope_at(c) > 35.0: tally.cliff += 1
		else: tally.open += 1
	var best := "open"
	for k: String in ["road", "plot", "sea", "cliff", "open"]:
		if tally[k] > tally[best]: best = k
	return best

## --- Saves -----------------------------------------------------------------

func to_dict() -> Dictionary:
	var bl: Array = []
	var ids := buildings.keys()
	ids.sort()
	for id: int in ids:
		var b: Dictionary = buildings[id]
		bl.append({"kind": b.kind, "x": b.rect.position.x, "y": b.rect.position.y, "rotation": b.rotation})
	var rl: Array = []
	for i in roads.size():
		if roads[i] != 0: rl.append(i)
	return {"day": day, "people": people, "goods": goods.duplicate(), "happiness": happiness, "buildings": bl, "roads": rl}
