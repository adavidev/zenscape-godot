extends RefCounted
## Fields the farmers till on open land, and the fences round them.
##
## Each farm lays out up to FIELDS_PER_FARM fields of empty land near it
## (no building, no road, gentle enough to plough). Its crew walks out
## through the field's gate to work them: till each cell, put up the fence
## edge by edge (split-rail of wood on the flat, dry stone on a hillside,
## one gate onto the road), and harvest the crop when it is ripe. Harvests
## add to the town's food.
##
## A field's fence line blocks walking from the day it is laid out
## (walk_graph.gd asks `blocks`); its gate does not. A building or road laid over a field clears it, and the farm lays out
## another. No scene, renderer or input dependencies.

const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

const WILD := 0
const PLANNED := 1
const TILLED := 2
## Fence kinds (bits 0-1 of an edge) and the gate bit.
const WOOD := 1
const STONE := 2
const GATE := 4
## Tasks.
enum { T_NONE, T_TILL, T_FENCE, T_HARVEST }

var sim: RefCounted
var map: RefCounted
## Per cell: WILD, PLANNED (in a field, not yet tilled) or TILLED.
var ground := PackedByteArray()
## Per cell: the day it was last sown (tilled or harvested).
var sown := PackedFloat32Array()
## Per cell: the field id + 1 it belongs to, 0 none.
var field_of := PackedInt32Array()
## Fence edges: per cell, its east edge (bits 0-2) and its south edge
## (bits 3-5), each a kind (WOOD, STONE) | GATE; planned or built.
var fence := PackedByteArray()
## Per cell: bit 0 the east edge is built, bit 1 the south edge is built.
var built := PackedByteArray()
## Field id -> {id, farm, rect: Rect2i, kind, gate: edge id}
var fields: Dictionary = {}
## Bumps when anything a viewer draws changes.
var version := 0
## Bumps when the walkable cells change (a field laid out or cleared).
var layout_version := 0
var _next_id := 1
## Task key (cell * 4 + kind) -> villager slot holding it.
var _claims: Dictionary = {}
var harvested := 0.0

func _init(city: RefCounted) -> void:
	sim = city
	map = city.map
	var n: int = map.width * map.height
	ground.resize(n)
	sown.resize(n)
	field_of.resize(n)
	fence.resize(n)
	built.resize(n)

## --- Queries -------------------------------------------------------------

## Whether villagers can stand on cell index `i` (a field's cell).
func walkable(i: int) -> bool:
	return field_of[i] != 0

## Edge id between orthogonal neighbours `a` and `b` (cells), -1 otherwise.
func edge_between(a: Vector2i, b: Vector2i) -> int:
	var d := b - a
	if d == Vector2i(1, 0): return map.index(a) * 2
	if d == Vector2i(-1, 0): return map.index(b) * 2
	if d == Vector2i(0, 1): return map.index(a) * 2 + 1
	if d == Vector2i(0, -1): return map.index(b) * 2 + 1
	return -1

## The planned fence on edge `e` (kind | GATE), 0 none.
func edge_fence(e: int) -> int:
	var v := fence[e >> 1]
	return (v >> 3) & 7 if e & 1 else v & 7

func edge_built(e: int) -> bool:
	return built[e >> 1] & (2 if e & 1 else 1) != 0

## Whether a fence (not its gate) runs between neighbours `a` and `b`. A
## field's line is kept from the day it is laid out, built or not, so the
## walk graph never changes as the fence goes up: in and out by the gate.
func blocks(a: Vector2i, b: Vector2i) -> bool:
	var e := edge_between(a, b)
	if e < 0: return false
	var f := edge_fence(e)
	return f != 0 and f & GATE == 0

## The two cells either side of edge `e`.
func edge_cells(e: int) -> Array[Vector2i]:
	var i := e >> 1
	var c := Vector2i(i % map.width, i / map.width)
	return [c, c + (Vector2i(0, 1) if e & 1 else Vector2i(1, 0))]

## Whether the farm `farm` has work in its fields now.
func has_task(farm: int, day: float) -> bool:
	for f: Dictionary in fields.values():
		if int(f.farm) != farm: continue
		if _first_task(f, day, -1, Vector2i.ZERO).kind != T_NONE: return true
	return false

## Claims the nearest open task in farm `farm`'s fields for villager `slot`
## at `near`: {kind, cell, edge, field, gate}, kind T_NONE when there is none.
func claim(farm: int, slot: int, near: Vector2i, day: float) -> Dictionary:
	release(slot)
	var best := {"kind": T_NONE}
	var bd := INF
	for f: Dictionary in fields.values():
		if int(f.farm) != farm: continue
		var t := _first_task(f, day, slot, near)
		if t.kind == T_NONE: continue
		var d := Vector2(Vector2i(t.cell) - near).length_squared()
		if d < bd:
			bd = d
			best = t
			best.field = int(f.id)
			best.gate = gate_cell(f)
	if best.kind != T_NONE: _claims[_key(best)] = slot
	return best

## Field `f`'s gate cell: the field's cell just inside the gate.
func gate_cell(f: Dictionary) -> Vector2i:
	var two := edge_cells(int(f.gate))
	return two[0] if (f.rect as Rect2i).has_point(two[0]) else two[1]

func release(slot: int) -> void:
	for k: int in _claims.keys():
		if int(_claims[k]) == slot: _claims.erase(k)

## Whether task `t` still wants doing (nobody did it meanwhile).
func still_open(t: Dictionary, day: float) -> bool:
	var i: int = map.index(t.cell)
	match int(t.kind):
		T_TILL: return field_of[i] != 0 and ground[i] == PLANNED
		T_HARVEST: return field_of[i] != 0 and ground[i] == TILLED and day - sown[i] >= Defs.GROW_DAYS
		T_FENCE: return edge_fence(t.edge) != 0 and not edge_built(t.edge)
	return false

## Days task `t` takes.
func duration(t: Dictionary) -> float:
	match int(t.kind):
		T_TILL: return Defs.TILL_DAYS
		T_HARVEST: return Defs.HARVEST_DAYS
		T_FENCE: return Defs.FENCE_DAYS
	return 0.0

## What fence edge `e` costs in goods.
func fence_cost(e: int) -> Dictionary:
	return {"stone": Defs.STONE_FENCE_STONE} if edge_fence(e) & 3 == STONE else {"wood": Defs.WOOD_FENCE_WOOD}

## Does task `t`: tills, harvests (food into the store) or builds the fence.
func complete(t: Dictionary, day: float) -> void:
	_claims.erase(_key(t))
	if not still_open(t, day): return
	var i: int = map.index(t.cell)
	match int(t.kind):
		T_TILL:
			ground[i] = TILLED
			sown[i] = day
			# Ploughing grubs up what grew there (scripts/city/island_flora.gd):
			# its wood or crop goes to the store, and it doesn't grow back.
			if sim.has_meta("flora"):
				var flora: Object = sim.get_meta("flora")
				var got: Dictionary = flora.fell(t.cell)
				for g: String in got: sim.goods[g] = float(sim.goods.get(g, 0.0)) + float(got[g])
				flora.clear_rect(Rect2i(t.cell, Vector2i.ONE))
		T_HARVEST:
			sown[i] = day
			sim.goods.food = float(sim.goods.get("food", 0.0)) + Defs.HARVEST_FOOD
			harvested += Defs.HARVEST_FOOD
		T_FENCE:
			var e: int = t.edge
			built[e >> 1] |= 2 if e & 1 else 1
	version += 1

func tilled_count() -> int:
	var n := 0
	for i in ground.size():
		if ground[i] == TILLED: n += 1
	return n

func fence_count() -> int:
	var n := 0
	for i in built.size():
		if built[i] & 1: n += 1
		if built[i] & 2: n += 1
	return n

## --- Laying out ------------------------------------------------------------

## Lays out a field for every farm with fewer than FIELDS_PER_FARM whose
## last field is tilled. Returns whether any was added.
func plan(farm_ids: Array, road_at: Callable) -> bool:
	var added := false
	for id: int in farm_ids:
		var b: Dictionary = sim.buildings.get(id, {})
		if b.is_empty(): continue
		var have := 0
		var busy := false
		for f: Dictionary in fields.values():
			if int(f.farm) != id: continue
			have += 1
			if _untilled(f) > 0: busy = true
		if have >= Defs.FIELDS_PER_FARM or busy: continue
		# No land found last time: look again later, not every check.
		if float(sim.day) < float(b.get("field_retry", 0.0)): continue
		if _lay_out(b, have, road_at): added = true
		else: b["field_retry"] = float(sim.day) + Defs.FIELD_RETRY
	return added

## Clears every field a building or road now stands on. Returns whether any was.
func clear_overlaps() -> bool:
	var gone: Array = []
	for f: Dictionary in fields.values():
		var r: Rect2i = f.rect
		var hit: bool = not sim.buildings.has(int(f.farm))
		for y in range(r.position.y, r.end.y):
			if hit: break
			for x in range(r.position.x, r.end.x):
				var i: int = map.index(Vector2i(x, y))
				if sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0:
					hit = true
					break
		if hit: gone.append(f.id)
	for id: int in gone: _clear(fields[id])
	return not gone.is_empty()

func _clear(f: Dictionary) -> void:
	var r: Rect2i = f.rect
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i: int = map.index(Vector2i(x, y))
			ground[i] = WILD
			field_of[i] = 0
	for e: int in _perimeter(r):
		# An edge another field shares stays.
		var two := edge_cells(e)
		var keep := false
		for c: Vector2i in two:
			if map.inside(c) and field_of[map.index(c)] != 0: keep = true
		if keep: continue
		var i := e >> 1
		if e & 1:
			fence[i] &= 7
			built[i] &= ~2
		else:
			fence[i] &= ~7
			built[i] &= ~1
	fields.erase(f.id)
	version += 1
	layout_version += 1

func _untilled(f: Dictionary) -> int:
	var n := 0
	var r: Rect2i = f.rect
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if ground[map.index(Vector2i(x, y))] == PLANNED: n += 1
	return n

## The first open task of field `f` (ripe crops, then tilling, then fence),
## skipping what someone other than `slot` holds.
func _first_task(f: Dictionary, day: float, slot: int, near: Vector2i) -> Dictionary:
	var r: Rect2i = f.rect
	var till := {"kind": T_NONE}
	var td := INF
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var i: int = map.index(c)
			var kind := T_NONE
			if ground[i] == TILLED and day - sown[i] >= Defs.GROW_DAYS: kind = T_HARVEST
			elif ground[i] == PLANNED: kind = T_TILL
			if kind == T_NONE: continue
			var t := {"kind": kind, "cell": c, "edge": -1}
			if _held(t, slot): continue
			if kind == T_HARVEST: return t
			var d := Vector2(c - near).length_squared()
			if d < td:
				td = d
				till = t
	if till.kind != T_NONE: return till
	for e: int in _perimeter(r):
		if edge_fence(e) == 0 or edge_built(e): continue
		if not _can_pay(fence_cost(e)): return {"kind": T_NONE}
		# Work from the side inside this field.
		var two := edge_cells(e)
		var inner: Vector2i = two[0] if r.has_point(two[0]) else two[1]
		var t := {"kind": T_FENCE, "cell": inner, "edge": e}
		if not _held(t, slot): return t
	return {"kind": T_NONE}

func _held(t: Dictionary, slot: int) -> bool:
	var k := _key(t)
	return _claims.has(k) and int(_claims[k]) != slot

func _key(t: Dictionary) -> int:
	if int(t.kind) == T_FENCE: return -1 - int(t.edge)
	return map.index(t.cell) * 4 + int(t.kind)

func _can_pay(cost: Dictionary) -> bool:
	for g: String in cost:
		if float(sim.goods.get(g, 0.0)) < float(cost[g]) + Defs.FENCE_RESERVE: return false
	return true

## The edges round rect `r`.
func _perimeter(r: Rect2i) -> Array[int]:
	var out: Array[int] = []
	for x in range(r.position.x, r.end.x):
		out.append(map.index(Vector2i(x, r.position.y - 1)) * 2 + 1)
		out.append(map.index(Vector2i(x, r.end.y - 1)) * 2 + 1)
	for y in range(r.position.y, r.end.y):
		out.append(map.index(Vector2i(r.position.x - 1, y)) * 2)
		out.append(map.index(Vector2i(r.end.x - 1, y)) * 2)
	return out

## Whether cell `c` can be ploughed into a field.
func _open(c: Vector2i) -> bool:
	if not map.inside(c) or c.x < 1 or c.y < 1 or c.x >= map.width - 1 or c.y >= map.height - 1: return false
	var i: int = map.index(c)
	if field_of[i] != 0 or sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0: return false
	if not map.buildable(c): return false
	return map.slope_at(c) <= Defs.FIELD_MAX_SLOPE

## Finds the nearest rect of open land near farm `b` with a road on its edge
## for the gate, and lays it out as a field. `nth` is the farm's field count.
func _lay_out(b: Dictionary, nth: int, road_at: Callable) -> bool:
	var farm: Rect2i = b.rect
	var centre := farm.get_center()
	var best := {}
	var bd := INF
	for s: Vector2i in Defs.FIELD_SIZES:
		for turn in 2:
			var size := s if turn == 0 else Vector2i(s.y, s.x)
			var reach := Defs.FIELD_REACH
			for oy in range(-reach - size.y, reach + farm.size.y + 1):
				for ox in range(-reach - size.x, reach + farm.size.x + 1):
					var r := Rect2i(farm.position + Vector2i(ox, oy), size)
					var d := Vector2(r.get_center() - centre).length_squared()
					if d >= bd: continue
					if r.intersects(farm.grow(0)): continue
					var gate := _fits(r, road_at, b.door)
					if gate < 0: continue
					bd = d
					best = {"rect": r, "gate": gate}
		if not best.is_empty(): break     # the biggest size that fits wins
	if best.is_empty(): return false
	var rect: Rect2i = best.rect
	var slope := 0.0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			slope += map.slope_at(Vector2i(x, y))
	slope /= rect.get_area()
	# Dry stone on a hillside (the stones come out of the ploughing), split
	# rail on the flat; a farm's second field takes the other.
	var kind := STONE if slope > Defs.STONE_SLOPE else WOOD
	if nth % 2 == 1: kind = WOOD if kind == STONE else STONE
	var id := _next_id
	_next_id += 1
	fields[id] = {"id": id, "farm": int(b.id), "rect": rect, "kind": kind, "gate": int(best.gate)}
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var i: int = map.index(Vector2i(x, y))
			ground[i] = PLANNED
			field_of[i] = id
	for e: int in _perimeter(rect):
		if edge_fence(e) != 0: continue     # a neighbour's fence already
		var v := kind | (GATE if e == int(best.gate) else 0)
		var i := e >> 1
		if e & 1: fence[i] = (fence[i] & 7) | (v << 3)
		else: fence[i] = (fence[i] & ~7) | v
	version += 1
	layout_version += 1
	return true

## Whether rect `r` can be a field: the gate edge (onto a road, the one
## nearest `door`), or -1.
func _fits(r: Rect2i, road_at: Callable, door: Vector2i) -> int:
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var c := Vector2i(x, y)
			if r.has_point(c):
				if not _open(c): return -1
			elif map.inside(c) and field_of[map.index(c)] != 0:
				return -1     # keep a lane between fields
	var gate := -1
	var gd := INF
	for e: int in _perimeter(r):
		var two := edge_cells(e)
		var outer: Vector2i = two[1] if r.has_point(two[0]) else two[0]
		if not road_at.call(outer): continue
		var d := Vector2(outer - door).length_squared()
		if d < gd:
			gd = d
			gate = e
	return gate
