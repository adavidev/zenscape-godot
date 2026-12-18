extends RefCounted
## Fields the farmers till on open land, and the fences round them.
##
## The land is split into property lines like a Voronoi diagram: seeds
## jittered on a grid Defs.PARCEL cells apart, each cell belonging to its
## nearest seed. Each farm lays out up to FIELDS_PER_FARM fields, each the
## open land of one parcel near it (no building, no road, gentle enough to
## plough), so neighbouring fields share their boundaries and the lines run
## at every angle, clipped by the roads and buildings. Its crew walks out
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
## Field id -> {id, farm, rect: Rect2i (bounds), cells: PackedInt32Array
## (in ploughing order: row by row across the plough's axis), pos: cell
## index -> its place in cells, edges: PackedInt32Array (the fence line round
## it), axis: Vector2 (the furrows' direction, in cells), parcel: Vector2i,
## kind, gate: edge id}
var fields: Dictionary = {}
## Bumps when anything a viewer draws changes.
var version := 0
## Bumps when the walkable cells change (a field laid out or cleared).
var layout_version := 0
var _next_id := 1
## Task key (cell * 4 + kind) -> villager slot holding it.
var _claims: Dictionary = {}
var harvested := 0.0
## Steps inside a field: target cell index -> each field cell's distance
## (by its place in the field's cells) from it.
var _dist: Dictionary = {}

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
	return two[0] if field_of[map.index(two[0])] == int(f.id) else two[1]

## The next cell from `from` towards `to` inside field `f` (both its cells),
## round any corner of its outline; (-1, -1) when there is none.
func step(f: Dictionary, from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to: return to
	var pos: Dictionary = f.pos
	var ti: int = map.index(to)
	var fi: int = map.index(from)
	if not pos.has(ti) or not pos.has(fi): return Vector2i(-1, -1)
	var dist: PackedInt32Array = _dist.get(ti, PackedInt32Array())
	if dist.is_empty():
		if _dist.size() > 512: _dist.clear()
		dist = _flood(f, ti)
		_dist[ti] = dist
	var here: int = dist[pos[fi]]
	var d := to - from
	var order: Array[Vector2i] = [Vector2i(signi(d.x), 0), Vector2i(0, signi(d.y)), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	if absi(d.y) > absi(d.x):
		order[0] = Vector2i(0, signi(d.y))
		order[1] = Vector2i(signi(d.x), 0)
	for s: Vector2i in order:
		if s == Vector2i.ZERO: continue
		var oi: int = map.index(from + s)
		if pos.has(oi) and dist[pos[oi]] < here: return from + s
	return Vector2i(-1, -1)

## Each of field `f`'s cells' steps from cell index `ti`.
func _flood(f: Dictionary, ti: int) -> PackedInt32Array:
	var cells: PackedInt32Array = f.cells
	var pos: Dictionary = f.pos
	var dist := PackedInt32Array()
	dist.resize(cells.size())
	dist.fill(1 << 30)
	dist[pos[ti]] = 0
	var queue: Array[int] = [ti]
	var head := 0
	var w: int = map.width
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var di: int = dist[pos[i]]
		for o: int in [i + 1, i - 1, i + w, i - w]:
			if pos.has(o) and dist[pos[o]] > di + 1:
				dist[pos[o]] = di + 1
				queue.append(o)
	return dist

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
				for g: String in got:
					sim.goods[g] = float(sim.goods.get(g, 0.0)) + float(got[g])
					sim.book(g, "clearing", float(got[g]))
				flora.clear_rect(Rect2i(t.cell, Vector2i.ONE))
		T_HARVEST:
			sown[i] = day
			# What the granary can't hold spoils in the field.
			var got := clampf(sim.store_cap("food") - float(sim.goods.get("food", 0.0)), 0.0, Defs.HARVEST_FOOD)
			sim.goods.food = float(sim.goods.get("food", 0.0)) + got
			sim.book("food", "fields", got)
			harvested += got
		T_FENCE:
			var e: int = t.edge
			built[e >> 1] |= 2 if e & 1 else 1
	version += 1

func tilled_count() -> int:
	# Over the fields' own cells (a whole-grid pass was ~30 ms on a world map,
	# four times a second for the HUD).
	var n := 0
	for f: Dictionary in fields.values():
		for i: int in f.cells:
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
		var hit: bool = not sim.buildings.has(int(f.farm))
		if not hit:
			for i: int in f.cells:
				if sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0:
					hit = true
					break
		if hit: gone.append(f.id)
	for id: int in gone: _clear(fields[id])
	return not gone.is_empty()

func _clear(f: Dictionary) -> void:
	for i: int in f.cells:
		ground[i] = WILD
		field_of[i] = 0
	_dist.clear()
	for e: int in f.edges:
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
	for i: int in f.cells:
		if ground[i] == PLANNED: n += 1
	return n

## The first open task of field `f` (ripe crops, then tilling, then fence),
## skipping what someone other than `slot` holds. The plough goes row by row
## (the cells' order), so the ploughed ground spreads across the field.
func _first_task(f: Dictionary, day: float, slot: int, _near: Vector2i) -> Dictionary:
	var w: int = map.width
	var id := int(f.id)
	var till := {"kind": T_NONE}
	for i: int in f.cells:
		var kind := T_NONE
		if ground[i] == TILLED and day - sown[i] >= Defs.GROW_DAYS: kind = T_HARVEST
		elif ground[i] == PLANNED and till.kind == T_NONE: kind = T_TILL
		if kind == T_NONE: continue
		var t := {"kind": kind, "cell": Vector2i(i % w, i / w), "edge": -1}
		if _held(t, slot): continue
		if kind == T_HARVEST: return t
		till = t
	if till.kind != T_NONE: return till
	for e: int in f.edges:
		if edge_fence(e) == 0 or edge_built(e): continue
		if not _can_pay(fence_cost(e)): return {"kind": T_NONE}
		# Work from the side inside this field.
		var two := edge_cells(e)
		var inner: Vector2i = two[0] if field_of[map.index(two[0])] == id else two[1]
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

## Whether cell `c` can be ploughed into a field.
func _open(c: Vector2i) -> bool:
	if not map.inside(c) or c.x < 1 or c.y < 1 or c.x >= map.width - 1 or c.y >= map.height - 1: return false
	var i: int = map.index(c)
	if field_of[i] != 0 or sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0: return false
	if not map.buildable(c): return false
	return map.slope_at(c) <= Defs.FIELD_MAX_SLOPE

## --- Parcels ---------------------------------------------------------------

## Parcel `k`'s seed (a key on the seed grid), in cell coordinates (a cell's
## centre is its coordinates).
func seed_at(k: Vector2i) -> Vector2:
	return (Vector2(k) + Vector2(0.1 + 0.8 * _hash(k.x, k.y, 1), 0.1 + 0.8 * _hash(k.x, k.y, 2))) * Defs.PARCEL

## The parcel cell `c` lies in: its nearest seed.
func parcel_of(c: Vector2i) -> Vector2i:
	var g := Vector2i(floori(c.x / Defs.PARCEL), floori(c.y / Defs.PARCEL))
	var best := g
	var bd := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var k := g + Vector2i(dx, dy)
			var d := seed_at(k).distance_squared_to(Vector2(c))
			if d < bd:
				bd = d
				best = k
	return best

static func _hash(x: int, y: int, s: int) -> float:
	var n: int = (x * 73856093) ^ (y * 19349663) ^ (s * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0

## Lays out the open land of the nearest parcel to farm `b` that has room
## and a road on its edge for the gate. `nth` is the farm's field count.
func _lay_out(b: Dictionary, nth: int, road_at: Callable) -> bool:
	var farm: Rect2i = b.rect
	var centre := Vector2(farm.get_center())
	var reach := float(Defs.FIELD_REACH)
	var lo := Vector2i(floori((farm.position.x - reach) / Defs.PARCEL) - 1, floori((farm.position.y - reach) / Defs.PARCEL) - 1)
	var hi := Vector2i(floori((farm.end.x + reach) / Defs.PARCEL) + 1, floori((farm.end.y + reach) / Defs.PARCEL) + 1)
	var keys: Array = []
	for ky in range(lo.y, hi.y + 1):
		for kx in range(lo.x, hi.x + 1):
			var k := Vector2i(kx, ky)
			var d := seed_at(k).distance_to(centre)
			if d <= reach + Defs.PARCEL: keys.append([d, k])
	keys.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	for e: Array in keys:
		var got := _parcel(e[1], farm, road_at, b.door)
		if got.is_empty(): continue
		_add(b, nth, got)
		return true
	return false

## Parcel `k`'s open land as a field, {set: cell index -> true, gate}, or {}
## when there is too little of it or no road along it.
func _parcel(k: Vector2i, farm: Rect2i, road_at: Callable, door: Vector2i) -> Dictionary:
	var sd := seed_at(k)
	var w: int = map.width
	var start := Vector2i(-1, -1)
	var sdist := INF
	var r := int(ceil(Defs.PARCEL))
	var sc := Vector2i(roundi(sd.x), roundi(sd.y))
	for y in range(sc.y - r, sc.y + r + 1):
		for x in range(sc.x - r, sc.x + r + 1):
			var c := Vector2i(x, y)
			if not _in_parcel(c, k, farm): continue
			var d := Vector2(c).distance_squared_to(sd)
			if d < sdist:
				sdist = d
				start = c
	if start.x < 0: return {}
	# Grow out from the seed over the parcel's open land.
	var set := {map.index(start): true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and set.size() < Defs.FIELD_MAX_CELLS:
		var c := queue[head]
		head += 1
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o := c + s
			var oi: int = map.index(o)
			if set.has(oi) or not _in_parcel(o, k, farm): continue
			set[oi] = true
			queue.append(o)
			if set.size() >= Defs.FIELD_MAX_CELLS: break
	if set.size() < Defs.FIELD_MIN_CELLS: return {}
	# Fill any hole (a steep cell, a rock): fenced round, ploughed over. A
	# hole with a building or road in it spoils the parcel.
	var box := Rect2i(start, Vector2i.ONE)
	for i: int in set: box = box.expand(Vector2i(i % w, i / w))
	box.size += Vector2i.ONE
	var outer := box.grow(1)
	var out := {}
	var edge: Array[Vector2i] = []
	for x in range(outer.position.x, outer.end.x):
		edge.append(Vector2i(x, outer.position.y))
		edge.append(Vector2i(x, outer.end.y - 1))
	for y in range(outer.position.y, outer.end.y):
		edge.append(Vector2i(outer.position.x, y))
		edge.append(Vector2i(outer.end.x - 1, y))
	head = 0
	for c: Vector2i in edge:
		if map.inside(c): out[map.index(c)] = true
	while head < edge.size():
		var c := edge[head]
		head += 1
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o := c + s
			if not box.has_point(o): continue
			var oi: int = map.index(o)
			if out.has(oi) or set.has(oi): continue
			out[oi] = true
			edge.append(o)
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var i: int = map.index(Vector2i(x, y))
			if set.has(i) or out.has(i): continue
			if field_of[i] != 0 or sim.occupied[i] != 0 or sim.roads[i] != 0 or map.road[i] != 0: return {}
			set[i] = true
	var gate := -1
	var gd := INF
	for e: int in _edges_round(set):
		var two := edge_cells(e)
		var outside: Vector2i = two[1] if set.has(map.index(two[0])) else two[0]
		if not road_at.call(outside): continue
		var d := Vector2(outside - door).length_squared()
		if d < gd:
			gd = d
			gate = e
	if gate < 0: return {}
	return {"set": set, "gate": gate}

func _in_parcel(c: Vector2i, k: Vector2i, farm: Rect2i) -> bool:
	return not farm.has_point(c) and _open(c) and parcel_of(c) == k

## The edges between the cells of `set` (cell index -> true) and the rest.
func _edges_round(set: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var w: int = map.width
	for i: int in set:
		var c := Vector2i(i % w, i / w)
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not set.has(map.index(c + s)): out.append(edge_between(c, c + s))
	return out

## Lays parcel land `got` out as a field of farm `b`.
func _add(b: Dictionary, nth: int, got: Dictionary) -> void:
	var set: Dictionary = got.set
	var w: int = map.width
	# The furrows run along the parcel's length (its principal axis).
	var mean := Vector2.ZERO
	for i: int in set: mean += Vector2(i % w, i / w)
	mean /= set.size()
	var sxx := 0.0
	var sxy := 0.0
	var syy := 0.0
	var slope := 0.0
	for i: int in set:
		var d := Vector2(i % w, i / w) - mean
		sxx += d.x * d.x
		sxy += d.x * d.y
		syy += d.y * d.y
		slope += map.slope_at(Vector2i(i % w, i / w))
	slope /= set.size()
	var axis := Vector2.from_angle(0.5 * atan2(2.0 * sxy, sxx - syy))
	var across := Vector2(-axis.y, axis.x)
	var order: Array = []
	for i: int in set:
		var c := Vector2(i % w, i / w)
		order.append([roundi(c.dot(across)), c.dot(axis), i])
	order.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0] or (a[0] == c[0] and a[1] < c[1]))
	var cells := PackedInt32Array()
	var pos := {}
	var box := Rect2i(Vector2i(order[0][2] % w, order[0][2] / w), Vector2i.ONE)
	for o: Array in order:
		pos[int(o[2])] = cells.size()
		cells.append(int(o[2]))
		box = box.expand(Vector2i(o[2] % w, o[2] / w))
	box.size += Vector2i.ONE
	# Dry stone on a hillside (the stones come out of the ploughing), split
	# rail on the flat; a farm's second field takes the other.
	var kind := STONE if slope > Defs.STONE_SLOPE else WOOD
	if nth % 2 == 1: kind = WOOD if kind == STONE else STONE
	var id := _next_id
	_next_id += 1
	var edges := _edges_round(set)
	fields[id] = {"id": id, "farm": int(b.id), "rect": box, "cells": cells, "pos": pos, "edges": edges,
		"axis": axis, "kind": kind, "gate": int(got.gate)}
	for i: int in cells:
		ground[i] = PLANNED
		field_of[i] = id
	for e: int in edges:
		var v := kind | (GATE if e == int(got.gate) else 0)
		var f := edge_fence(e)
		if f != 0:
			# A neighbour's fence already; the gate still opens in it.
			if v & GATE == 0: continue
			v = (f & 3) | GATE
		var i := e >> 1
		if e & 1: fence[i] = (fence[i] & 7) | (v << 3)
		else: fence[i] = (fence[i] & ~7) | v
	_dist.clear()
	version += 1
	layout_version += 1
