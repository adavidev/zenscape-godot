extends RefCounted
## Where villagers can walk: every road cell of the city (city_sim.gd's
## `road_at`: drawn streets, laid roads and the island's own lanes), as a
## graph of 8-connected nodes, with stairs (sim.stairs_at, when the street
## lane has them) costing double.
##
## Paths are route fields, one per destination node, built on demand with
## Dial's bucket queue and kept in an LRU cache: for every node, the next node
## toward the destination and that step's cost, packed in one int. A thousand
## villagers heading to the market share one field, and a step is one read.
## No scene, renderer or input dependencies.

const STRAIGHT := 10
const DIAGONAL := 14
const UNREACHED := 0x3FFFFFFF
## Route field values: next node << ROUTE_SHIFT | step cost, or these.
const ROUTE_SHIFT := 11
const ROUTE_COST := (1 << ROUTE_SHIFT) - 1
const NO_ROUTE := -1
const ARRIVED := -2
const NEIGHBOURS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

var sim: RefCounted
var map: RefCounted
## Node -> map cell index.
var cells := PackedInt32Array()
## Map cell index -> node + 1 (0: not a road).
var node_of := PackedInt32Array()
## Node -> up to 8 neighbour nodes (-1 none), and the step cost to each.
var links := PackedInt32Array()
var link_cost := PackedInt32Array()
var stairs := PackedByteArray()
## Footpaths joining road islands to the main network: node -> [[node, cost], ...].
## Villagers cut across country on them where no road joins.
var extra: Dictionary = {}
var footpaths := 0
## Island id per node (roads joined by footpaths), after a rebuild: nodes
## with different ids can't be walked between (an archipelago's islands).
var island_ids := PackedInt32Array()
var version := 0
var fields_built := 0

var _fields: Array[PackedInt32Array] = []   # by target node; empty = not built
var _used := PackedInt32Array()               # target node -> last use tick
var _built := PackedInt32Array()              # target nodes with a field
var _tick := 0
## The step cost of the last next_hop's link.
var hop_cost := STRAIGHT
var cache_limit := 256
## Farm fields (fields.gd), when set: their cells are nodes too, after the
## road nodes (`field_from` on), added a field at a time (`add_field`) with
## no rebuild. Inside a field a step goes to the next cell across (never
## diagonally); the only way out is through the gate, to the road node
## outside it, and nothing links back in, so route fields never reach a
## field and never need building again for one. Villagers walk the last
## stretch in and out themselves (villagers.gd _walk_field, _walk_out).
var fields: RefCounted = null
const FIELD_STEP := STRAIGHT + 3
var field_from := 0
## Field node -> its field id.
var field_id := PackedInt32Array()

func _init(city: RefCounted) -> void:
	sim = city
	map = city.map
	rebuild()

func size() -> int:
	return cells.size()

func rebuild() -> void:
	version += 1
	var n: int = map.width * map.height
	node_of = PackedInt32Array()
	node_of.resize(n)
	cells = PackedInt32Array()
	var roads: PackedByteArray = sim.roads
	var isl: PackedByteArray = map.road
	var occ: PackedInt32Array = sim.occupied
	# Only the town's own land (city_sim.gd `region`: a nation's tile on a world map).
	var reg: Rect2i = sim.region if "region" in sim and (sim.region as Rect2i).has_area() else Rect2i(0, 0, map.width, map.height)
	for y in range(reg.position.y, reg.end.y):
		var row: int = y * map.width
		for x in range(reg.position.x, reg.end.x):
			var i := row + x
			if roads[i] != 0 or (isl[i] != 0 and occ[i] == 0):
				cells.append(i)
				node_of[i] = cells.size()
	var count := cells.size()
	_fields.clear()
	_fields.resize(count)
	_used = PackedInt32Array()
	_used.resize(count)
	_built = PackedInt32Array()
	links = PackedInt32Array()
	links.resize(count * 8)
	link_cost = PackedInt32Array()
	link_cost.resize(count * 8)
	stairs = PackedByteArray()
	stairs.resize(count)
	var has_stairs: bool = sim.has_method("stairs_at")
	var w: int = map.width
	for k in count:
		var i := cells[k]
		var c := Vector2i(i % w, i / w)
		if has_stairs and sim.stairs_at(c): stairs[k] = 1
	for k in count:
		var i := cells[k]
		var c := Vector2i(i % w, i / w)
		for d in 8:
			var o: Vector2i = c + NEIGHBOURS[d]
			var m := -1
			if map.inside(o):
				m = node_of[o.y * w + o.x] - 1
				# No cutting a corner between two non-road cells.
				if m >= 0 and d >= 4:
					if node_of[c.y * w + o.x] == 0 and node_of[o.y * w + c.x] == 0: m = -1
			links[k * 8 + d] = m
			if m >= 0:
				var cost := STRAIGHT if d < 4 else DIAGONAL
				if stairs[k] != 0 or stairs[m] != 0: cost *= 2
				link_cost[k * 8 + d] = cost
			else:
				link_cost[k * 8 + d] = 0
	_join_islands()
	island_ids = _components()
	field_from = count
	field_id = PackedInt32Array()
	if fields != null:
		for f: Dictionary in fields.fields.values(): add_field(f)

func is_field(node: int) -> bool:
	return node >= field_from

## Adds field `f`'s cells as nodes (see `fields`), unless its gate opens on
## no road node. Returns whether it did.
func add_field(f: Dictionary) -> bool:
	var id := int(f.id)
	var inner: Vector2i = fields.gate_cell(f)
	var two: Array[Vector2i] = fields.edge_cells(int(f.gate))
	var outer: Vector2i = two[1] if two[0] == inner else two[0]
	var out := node_at(outer)
	if out < 0 or is_field(out) or node_at(inner) >= 0: return false
	var w: int = map.width
	var first := cells.size()
	for i: int in f.cells:
		cells.append(i)
		node_of[i] = cells.size()
	var count := cells.size()
	links.resize(count * 8)
	link_cost.resize(count * 8)
	stairs.resize(count)
	island_ids.resize(count)
	field_id.resize(count - field_from)
	var isl := island_of(out)
	for k in range(first, count):
		var i := cells[k]
		var c := Vector2i(i % w, i / w)
		stairs[k] = 0
		island_ids[k] = isl
		field_id[k - field_from] = int(f.id)
		for d in 8:
			var m := -1
			var o: Vector2i = c + NEIGHBOURS[d]
			if d < 4:
				if fields.field_of[o.y * w + o.x] == id: m = node_of[o.y * w + o.x] - 1
				elif c == inner and o == outer: m = out
			links[k * 8 + d] = m
			link_cost[k * 8 + d] = FIELD_STEP if m >= 0 else 0
	return true

## The road node a field's gate opens on, for field node `node`, or -1.
func gate_out(node: int) -> int:
	for d in 4:
		var m := links[node * 8 + d]
		if m >= 0 and not is_field(m): return m
	return -1

## Joins every road island but the biggest to the nearest other one (within
## FOOTPATH_REACH cells) by a footpath, at FOOTPATH_COST a cell: a forest of
## joins that ties lanes, plot roads and drawn streets into one network.
const FOOTPATH_REACH := 120
const FOOTPATH_COST := 14
const BLOCK := 12
var _ring := DIAGONAL * 2 + 1

func _join_islands() -> void:
	extra.clear()
	footpaths = 0
	_ring = DIAGONAL * 2 + 1
	var count := cells.size()
	if count == 0: return
	var w: int = map.width
	# Nodes bucketed by blocks of BLOCK cells.
	var blocks := {}
	for k in count:
		var i := cells[k]
		var key := Vector2i((i % w) / BLOCK, (i / w) / BLOCK)
		if not blocks.has(key): blocks[key] = []
		(blocks[key] as Array).append(k)
	# Borůvka: each round, every island joins its nearest other island, until
	# one network is left or no island has a neighbour in reach.
	for round in 12:
		var comp := _components()
		var islands := 0
		for k in count: islands = maxi(islands, comp[k] + 1)
		if islands < 2: return
		# The biggest island doesn't search: the others find it.
		var sizes := PackedInt32Array()
		sizes.resize(islands)
		for k in count: sizes[comp[k]] += 1
		var biggest := 0
		for c in islands:
			if sizes[c] > sizes[biggest]: biggest = c
		var best_from := {}
		var best_to := {}
		var best_d := {}
		var reach_blocks := FOOTPATH_REACH / BLOCK + 1
		for k in count:
			var c := comp[k]
			if c == biggest: continue
			var i := cells[k]
			var at := Vector2i(i % w, i / w)
			var b := at / BLOCK
			var bd: int = best_d.get(c, FOOTPATH_REACH * FOOTPATH_REACH + 1)
			for r in reach_blocks + 1:
				if (r - 1) * (r - 1) * BLOCK * BLOCK > bd: break
				for dy in range(-r, r + 1):
					for dx in range(-r, r + 1):
						if absi(dx) != r and absi(dy) != r: continue
						var list: Variant = blocks.get(b + Vector2i(dx, dy))
						if list == null: continue
						for m: int in list:
							if comp[m] == c: continue
							var j := cells[m]
							var dd := (at - Vector2i(j % w, j / w)).length_squared()
							if dd < bd and not _wet(at, Vector2i(j % w, j / w)):
								bd = dd
								best_d[c] = dd
								best_from[c] = k
								best_to[c] = m
		if best_from.is_empty(): return
		for c: int in best_from:
			var a: int = best_from[c]
			var m: int = best_to[c]
			if cost_between(a, m) != STRAIGHT or _linked(a, m): continue
			var cost := clampi(int(sqrt(float(best_d[c])) * FOOTPATH_COST), STRAIGHT, ROUTE_COST)
			_add_extra(a, m, cost)
			_add_extra(m, a, cost)
			footpaths += 1
			_ring = maxi(_ring, cost + 1)

## Whether a footpath from `a` to `b` would cross open sea (more than
## WADE cells of it in a row): islands apart over water are left apart, for
## the airships (scripts/city/airships/) to join.
const WADE := 3

func _wet(a: Vector2i, b: Vector2i) -> bool:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	var run := 0
	for k in range(1, n):
		var c := Vector2i(roundi(lerpf(a.x, b.x, float(k) / n)), roundi(lerpf(a.y, b.y, float(k) / n)))
		if map.terrain_at(c) == "sea":
			run += 1
			if run > WADE: return true
		else:
			run = 0
	return false

func _linked(a: int, b: int) -> bool:
	var ex: Variant = extra.get(a)
	if ex == null: return false
	for e: Array in ex:
		if int(e[0]) == b: return true
	return false

## Island id per node over roads and footpaths.
func _components() -> PackedInt32Array:
	var count := cells.size()
	var comp := PackedInt32Array()
	comp.resize(count)
	comp.fill(-1)
	var id := 0
	for k in count:
		if comp[k] >= 0: continue
		var stack := PackedInt32Array([k])
		comp[k] = id
		while not stack.is_empty():
			var a := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			for d in 8:
				var m := links[a * 8 + d]
				if m >= 0 and comp[m] < 0:
					comp[m] = id
					stack.append(m)
			var ex: Variant = extra.get(a)
			if ex != null:
				for e: Array in ex:
					var m: int = e[0]
					if comp[m] < 0:
						comp[m] = id
						stack.append(m)
		id += 1
	return comp

func _add_extra(a: int, b: int, cost: int) -> void:
	if not extra.has(a): extra[a] = []
	(extra[a] as Array).append([b, cost])

## The step cost from `a` to its neighbour `b` (road or footpath).
func cost_between(a: int, b: int) -> int:
	var base := a * 8
	for d in 8:
		if links[base + d] == b: return link_cost[base + d]
	var ex: Variant = extra.get(a)
	if ex != null:
		for e: Array in ex:
			if int(e[0]) == b: return int(e[1])
	return STRAIGHT

func node_at(c: Vector2i) -> int:
	if not map.inside(c): return -1
	return node_of[map.index(c)] - 1

## The road node at `c`, -1 for none (or a field's).
func road_node_at(c: Vector2i) -> int:
	var n := node_at(c)
	return n if n >= 0 and n < field_from else -1

## The walkable island `node` is on, -1 for no node.
func island_of(node: int) -> int:
	return island_ids[node] if node >= 0 and node < island_ids.size() else -1

func cell_of(node: int) -> Vector2i:
	var i := cells[node]
	return Vector2i(i % map.width, i / map.width)

## The road node nearest `c` within `reach` cells (rings outward), or -1.
func nearest(c: Vector2i, reach := 6) -> int:
	var here := road_node_at(c)
	if here >= 0: return here
	for r in range(1, reach + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r: continue
				var n := road_node_at(c + Vector2i(dx, dy))
				if n >= 0: return n
	return -1

func has_field(target: int) -> bool:
	return not _fields[target].is_empty()

## The route field to `target` (see ROUTE_SHIFT; NO_ROUTE where cut off,
## ARRIVED at the target), or an empty array when it isn't built and `build`
## is false.
func field(target: int, build := true) -> PackedInt32Array:
	_tick += 1
	_used[target] = _tick
	var f := _fields[target]
	if not f.is_empty() or not build: return f
	var out := _dial(target)
	fields_built += 1
	_fields[target] = out
	_built.append(target)
	if _built.size() > cache_limit: _evict()
	return out

func _evict() -> void:
	var pick := 0
	for k in _built.size():
		if _used[_built[k]] < _used[_built[pick]]: pick = k
	_fields[_built[pick]] = PackedInt32Array()
	_built.remove_at(pick)

## Dial's algorithm: Dijkstra with a ring of buckets, since every step costs
## at most 2 * DIAGONAL.
func _dial(target: int) -> PackedInt32Array:
	var count := cells.size()
	var dist := PackedInt32Array()
	dist.resize(count)
	dist.fill(UNREACHED)
	var route := PackedInt32Array()
	route.resize(count)
	route.fill(NO_ROUTE)
	if target < 0 or target >= count: return route
	route[target] = ARRIVED
	var ring := _ring
	var buckets: Array[PackedInt32Array] = []
	for i in ring: buckets.append(PackedInt32Array())
	dist[target] = 0
	buckets[0].append(target)
	var pending := 1
	var d := 0
	while pending > 0:
		var b := d % ring
		var list: PackedInt32Array = buckets[b]
		if list.is_empty():
			d += 1
			continue
		buckets[b] = PackedInt32Array()
		pending -= list.size()
		for k in list:
			if dist[k] != d: continue
			var base := k * 8
			for e in 8:
				var m := links[base + e]
				if m < 0: continue
				var c := link_cost[base + e]
				var nd := d + c
				if nd < dist[m]:
					dist[m] = nd
					route[m] = (k << ROUTE_SHIFT) | c
					buckets[nd % ring].append(m)
					pending += 1
			var ex: Variant = extra.get(k)
			if ex != null:
				for x: Array in ex:
					var m: int = x[0]
					var c: int = mini(int(x[1]), ROUTE_COST)
					var nd: int = d + c
					if nd < dist[m]:
						dist[m] = nd
						route[m] = (k << ROUTE_SHIFT) | c
						buckets[nd % ring].append(m)
						pending += 1
		d += 1
	return route
