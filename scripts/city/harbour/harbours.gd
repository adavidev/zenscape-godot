extends RefCounted
## The island city's harbours: quays, timber jetties, slipways and rubble
## breakwaters that the villagers build out from a harbour works yard, round
## by round, and later reinforce with cement: dressed-stone and concrete
## quays, ferro-concrete piers (Hennebique, 1897 on) and breakwaters capped
## in concrete with armour blocks and a lighthouse on the head. As the
## breakwaters close round a basin its water lies still (`calm`, read by the
## sea's shader through harbour_view.gd and by anything that floats).
##
## Each "harbour" building (building_types.gd) owns one harbour. Its works
## are planned by wave function collapse (harbour_plan.gd) out to the
## round's reach (REACHES); when most of a round stands, the next is planned
## round the last, everything built so far kept as it is. The crew then
## work it piece by piece from the shore out (a piece is open to build once
## what it joins stands), paying wood and stone; once the harbour is in its
## second round and the town has cement (the lime kiln makes it), they go
## back over what stands and reinforce it, the breakwaters first.
##
## Built pieces get their gear by a second, small collapse (`_dress`):
## bollards, cranes, capstans, cargo, lamps, sheds and steps, by which side
## meets the water and what stands beside them (never two cranes or two
## lamps side by side).
##
## Plain data stepped by the city sim (sim meta "harbours"); planning and the
## calm run on a worker unless `sync` is set (tests, headless shots). With
## villagers hooked, they do the work (GOAP go_harbour / harbourwork in
## villagers.gd); without, each harbour's crew works it in the abstract.
## No scene, renderer or input dependencies.

const Plan = preload("res://scripts/city/harbour/harbour_plan.gd")
const Wfc = preload("res://scripts/island_town/town_wfc.gd")
const Types = preload("res://scripts/city/building_types.gd")

const K := Plan.Kind
## Each round's reach (cells from the harbour's anchor on the shore).
const REACHES := [10, 18, 28, 40]
## Share of a round's works that must stand before the next is planned.
const NEXT_ROUND := 0.85
## Reinforcing starts in this round (0-based) or once this many pieces stand.
const REINFORCE_ROUND := 1
const REINFORCE_BUILT := 60
## Goods kept back from harbour work (for houses and the rest).
const RESERVE := 12.0

## What a piece costs and takes (days) to build, by kind.
const BUILD := {
	K.QUAYK: {"stone": 3.0, "wood": 1.0}, K.JETTY: {"wood": 3.0},
	K.SLIP: {"wood": 3.0, "stone": 1.0}, K.MOLE: {"stone": 5.0}, K.HEAD: {"stone": 6.0, "wood": 1.0},
}
const BUILD_DAYS := {K.QUAYK: 0.06, K.JETTY: 0.045, K.SLIP: 0.05, K.MOLE: 0.07, K.HEAD: 0.09}
## And to reinforce it.
const REINFORCE := {
	K.QUAYK: {"cement": 2.0, "stone": 2.0}, K.JETTY: {"cement": 2.0, "stone": 1.0},
	K.SLIP: {"cement": 1.0, "stone": 1.0}, K.MOLE: {"cement": 3.0, "stone": 3.0}, K.HEAD: {"cement": 4.0, "stone": 3.0},
}
const REINFORCE_DAYS := {K.QUAYK: 0.07, K.JETTY: 0.06, K.SLIP: 0.05, K.MOLE: 0.08, K.HEAD: 0.12}
## How much of a wave each piece lets through, by tier (1 built, 2 reinforced).
const PASS := {K.QUAYK: [1.0, 0.0, 0.0], K.MOLE: [1.0, 0.35, 0.06], K.HEAD: [1.0, 0.35, 0.06],
	K.JETTY: [1.0, 1.0, 0.9], K.SLIP: [1.0, 0.6, 0.4]}

## Tiers.
const PLANNED := 0
const BUILT := 1
const REINFORCED := 2

## Gear (`_dress`).
enum Gear { NONE, BOLLARD, CRANE, CAPSTAN, CARGO, LAMP, SHED, STEPS }
const GEAR_COUNT := 8
const GEAR_WEIGHTS := [1.0, 0.8, 0.2, 0.12, 0.35, 0.22, 0.6, 0.16]

## Tasks.
enum { T_NONE, T_BUILD, T_REINFORCE }

var sim: RefCounted
var map: RefCounted
## Per cell: the plan's option + 1 (harbour_plan.gd), 0 nothing planned.
var piece := PackedByteArray()
## Per cell: PLANNED, BUILT or REINFORCED (where `piece` is set).
var tier := PackedByteArray()
## Per cell: the harbour id it belongs to, 0 none.
var owner := PackedInt32Array()
## Per cell: gear + 1 and its turn (bits 4-5), 0 none yet.
var gear := PackedByteArray()
## Per cell: how still the water lies (0 open sea .. 1 a closed basin).
var calm := PackedFloat32Array()
## Harbour id -> {id, building, anchor, round, reach, cells: Array[Vector2i]
## (its works), landing: {Vector2i: land cell its crew works from}, planned_day}
var harbours: Dictionary = {}
## Bumps when anything a viewer draws changes; `calm_version` when the calm does.
var version := 0
var calm_version := 0
## Plan and calm on the calling thread (tests and shots).
var sync := false
var built_count := 0
var reinforced_count := 0
var _next_id := 1
var _claims: Dictionary = {}       # cell index -> villager slot
var _plan_job := -1
var _plan_out: Dictionary = {}
var _calm_job := -1
var _calm_out := PackedFloat32Array()
var _calm_dirty := false
var _calm_t := 0.0
var _dress_dirty := false
var _dress_t := 0.0
var _abstract: Dictionary = {}     # harbour id -> days of work banked (no villagers)
var _sheltered := 0
var _has_cache: Dictionary = {}    # building id -> [Vector2i(version, day/20), has work]

func _init(city: RefCounted) -> void:
	sim = city
	map = city.map
	var n: int = map.width * map.height
	piece.resize(n)
	tier.resize(n)
	owner.resize(n)
	gear.resize(n)
	calm.resize(n)
	sim.placed.connect(_on_placed)
	sim.removed.connect(_on_removed)
	for b: Dictionary in sim.buildings.values(): _on_placed(b)

## --- Queries -------------------------------------------------------------

## The planned option at `c` (harbour_plan.gd), -1 none.
func option_at(c: Vector2i) -> int:
	if not map.inside(c): return -1
	return int(piece[map.index(c)]) - 1

func kind_at(c: Vector2i) -> int:
	var o := option_at(c)
	return Plan.kind_of(o) if o >= 0 else K.WATER

func tier_at(c: Vector2i) -> int:
	return int(tier[map.index(c)]) if map.inside(c) else 0

## Whether a piece stands at `c` (built or reinforced).
func stands(c: Vector2i) -> bool:
	return option_at(c) >= 0 and Plan.is_work(option_at(c)) and tier_at(c) >= BUILT

## How still the water lies at world `x`, `z` (bilinear over cells).
func calm_at(x: float, z: float) -> float:
	var g := Vector2((x - map.origin.x) / map.cell_size, (z - map.origin.y) / map.cell_size)
	var i := floori(g.x)
	var j := floori(g.y)
	var u := g.x - i
	var v := g.y - j
	return lerpf(lerpf(_calm(i, j), _calm(i + 1, j), u), lerpf(_calm(i, j + 1), _calm(i + 1, j + 1), u), v)

func _calm(i: int, j: int) -> float:
	if i < 0 or j < 0 or i >= map.width or j >= map.height: return 0.0
	return calm[j * map.width + i]

## Where ships can lie alongside: water faces of standing quays and jetty
## heads with `min_depth` m or more under them. [{cell, pos (world, at the
## deck's edge), face (Vector3 out to the water), depth, tier, kind}].
## For the battleships: berth at one, and the calm there keeps them still.
func berths(min_depth := 6.0) -> Array:
	var out: Array = []
	for h: Dictionary in harbours.values():
		for c: Vector2i in h.cells:
			if not stands(c): continue
			var k := kind_at(c)
			if k != K.QUAYK and k != K.JETTY: continue
			for d in 4:
				var nb: Vector2i = c + Plan.DIRS[d]
				if kind_at(nb) != K.WATER: continue
				var depth: float = -map.height_at(nb)
				if depth < min_depth: continue
				var dir := Vector3(Plan.DIRS[d].x, 0, Plan.DIRS[d].y)
				var p: Vector3 = map.world_at(c)
				p.y = map.sea_y + deck_height(k, tier_at(c))
				out.append({"cell": c, "pos": p + dir * map.cell_size * 0.5, "face": dir, "depth": depth, "tier": tier_at(c), "kind": k, "harbour": int(h.id)})
	return out

## Whether works stand (or are planned) at world `x`, `z`: a ship's course
## must keep off them (planned ones too, so it doesn't berth across a pier
## still to come).
func blocks(x: float, z: float) -> bool:
	var c: Vector2i = map.cell_at(Vector3(x, 0, z))
	var o := option_at(c)
	return o >= 0 and Plan.is_work(o)

## The deck or crest's height over the sea (m) for a kind and tier.
static func deck_height(kind: int, t: int) -> float:
	match kind:
		K.QUAYK: return 1.9 if t >= REINFORCED else 1.7
		K.JETTY: return 1.9 if t >= REINFORCED else 1.6
		K.MOLE, K.HEAD: return 2.4 if t >= REINFORCED else 1.4
		K.SLIP: return 0.4
	return 0.0

func pieces_planned() -> int:
	var n := 0
	for h: Dictionary in harbours.values(): n += (h.cells as Array).size()
	return n

## Water cells lying calm (0.6 or more), counted when the calm comes in.
func sheltered_cells() -> int:
	return _sheltered

## The harbour a building runs (its id), 0 none.
func harbour_of_building(bid: int) -> int:
	for h: Dictionary in harbours.values():
		if int(h.building) == bid: return int(h.id)
	return 0

## --- Work ----------------------------------------------------------------

## Whether the harbour run from building `bid` has work open now.
func has_task(bid: int) -> bool:
	var key := Vector2i(version, int(float(sim.day) * 20.0))
	var got: Variant = _has_cache.get(bid)
	if got != null and (got as Array)[0] == key: return (got as Array)[1]
	var hid := harbour_of_building(bid)
	var yes := hid != 0 and not _best_task(harbours[hid], -1, Vector2i(-1, -1)).is_empty()
	_has_cache[bid] = [key, yes]
	return yes

## Claims the nearest open task of building `bid`'s harbour for villager
## `slot` standing at `near`: {kind, cell, harbour, landing (the land cell
## to work from), pos (world, on the deck), days, cost}; {} when none.
func claim(bid: int, slot: int, near: Vector2i) -> Dictionary:
	release(slot)
	var hid := harbour_of_building(bid)
	if hid == 0: return {}
	var t := _best_task(harbours[hid], slot, near)
	if t.is_empty(): return t
	_claims[map.index(t.cell)] = slot
	version += 1
	return t

func release(slot: int) -> void:
	for k: int in _claims.keys():
		if int(_claims[k]) == slot:
			_claims.erase(k)
			version += 1

## Cells being worked now (for the pile drivers).
func works() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k: int in _claims:
		out.append(Vector2i(k % map.width, k / map.width))
	return out

func still_open(t: Dictionary) -> bool:
	var c: Vector2i = t.cell
	if option_at(c) < 0: return false
	var want := PLANNED if int(t.kind) == T_BUILD else BUILT
	return tier_at(c) == want

## Pays task `t`'s goods from the store; false when the town can't.
func pay(t: Dictionary) -> bool:
	var cost: Dictionary = t.cost
	if not _can_pay(cost): return false
	for g: String in cost:
		sim.goods[g] = float(sim.goods.get(g, 0.0)) - float(cost[g])
		sim.book(g, "harbour works", -float(cost[g]))
	return true

## Does task `t`: the piece stands (or is reinforced).
func complete(t: Dictionary) -> void:
	var i: int = map.index(t.cell)
	_claims.erase(i)
	if not still_open(t): return
	var k := kind_at(t.cell)
	if int(t.kind) == T_BUILD:
		tier[i] = BUILT
		built_count += 1
	else:
		tier[i] = REINFORCED
		reinforced_count += 1
	if k == K.MOLE or k == K.HEAD or k == K.QUAYK or k == K.SLIP: _calm_dirty = true
	_dress_dirty = true
	version += 1

## The best open task of harbour `h`: reinforcing (breakwaters first) once it
## is due and there is cement, else the nearest piece open to build.
func _best_task(h: Dictionary, slot: int, near: Vector2i) -> Dictionary:
	var reinforce := (int(h.round) >= REINFORCE_ROUND or built_count >= REINFORCE_BUILT) and float(sim.goods.get("cement", 0.0)) >= 2.0
	var best := {}
	var bd := INF
	var from := near if near.x >= 0 else Vector2i(h.anchor)
	for c: Vector2i in h.cells:
		var i: int = map.index(c)
		if _claims.has(i) and int(_claims[i]) != slot: continue
		var o := int(piece[i]) - 1
		var k := Plan.kind_of(o)
		var kind := T_NONE
		var cost: Dictionary
		if tier[i] == PLANNED and _joined(c, o):
			kind = T_BUILD
			cost = BUILD[k]
		elif tier[i] == BUILT and reinforce:
			kind = T_REINFORCE
			cost = REINFORCE[k]
		if kind == T_NONE or not _can_pay(cost): continue
		var d := Vector2(c - from).length()
		# Breakwaters before the rest when reinforcing (they still the basin).
		if kind == T_REINFORCE: d = d * 0.5 + (0.0 if k == K.MOLE or k == K.HEAD else 60.0)
		if d < bd:
			bd = d
			var land: Vector2i = h.landing.get(c, h.anchor)
			var p: Vector3 = map.world_at(c)
			p.y = map.sea_y + deck_height(k, int(tier[i]))
			best = {"kind": kind, "cell": c, "harbour": int(h.id), "landing": land, "pos": p,
				"days": float((BUILD_DAYS if kind == T_BUILD else REINFORCE_DAYS)[k]), "cost": cost}
	return best

## Whether planned piece `o` at `c` joins something that stands (or the
## land), so it can be built; a breakwater's head can be started from barges.
func _joined(c: Vector2i, o: int) -> bool:
	var k := Plan.kind_of(o)
	if k == K.HEAD: return true
	var sk: Array = Plan.sockets(o)
	for d in 4:
		if sk[d] == Plan.W: continue
		var nb: Vector2i = c + Plan.DIRS[d]
		if map.height_at(nb) > 0.0: return true
		var no := option_at(nb)
		if no >= 0 and Plan.is_work(no) and tier_at(nb) >= BUILT and Plan.sockets(no)[(d + 2) % 4] != Plan.W: return true
	return false

func _can_pay(cost: Dictionary) -> bool:
	for g: String in cost:
		var keep := 0.0 if g == "cement" else RESERVE
		if float(sim.goods.get(g, 0.0)) < float(cost[g]) + keep: return false
	return true

## --- The day ---------------------------------------------------------------

## Called from the city sim's step.
func step(days: float) -> void:
	var day: float = sim.day
	_take_plan()
	_take_calm()
	if _plan_job < 0:
		for id: int in _sorted_ids():
			var h: Dictionary = harbours[id]
			if _wants_round(h, day):
				_plan_round(h)
				break
	if sim.villagers == null: _work_abstract(days)
	if _dress_dirty and day >= _dress_t:
		_dress_t = day + 0.1
		_dress_dirty = false
		_dress()
	if _calm_dirty and day >= _calm_t and _calm_job < 0:
		_calm_t = day + 0.25
		_calm_dirty = false
		_start_calm()

func _sorted_ids() -> Array:
	var ids := harbours.keys()
	ids.sort()
	return ids

func _wants_round(h: Dictionary, day: float) -> bool:
	var b: Dictionary = sim.buildings.get(int(h.building), {})
	if b.is_empty() or (sim.has_method("is_site") and sim.is_site(b)): return false
	var r := int(h.round)
	if r < 0: return true
	if r + 1 >= REACHES.size() or day < float(h.planned_day) + 1.0: return false
	var total := 0
	var up := 0
	for c: Vector2i in h.cells:
		total += 1
		if tier_at(c) >= BUILT: up += 1
	return total == 0 or float(up) / total >= NEXT_ROUND

## Without villagers, each harbour's crew works its tasks in the abstract.
func _work_abstract(days: float) -> void:
	for id: int in _sorted_ids():
		var h: Dictionary = harbours[id]
		var b: Dictionary = sim.buildings.get(int(h.building), {})
		if b.is_empty() or int(b.crew) <= 0 or (sim.has_method("is_site") and sim.is_site(b)): continue
		_abstract[id] = float(_abstract.get(id, 0.0)) + days * float(b.crew) * 0.3
		while float(_abstract[id]) > 0.0:
			var t := _best_task(h, -1, Vector2i(h.anchor))
			if t.is_empty() or not pay(t):
				_abstract[id] = minf(float(_abstract[id]), 0.0)
				break
			_abstract[id] = float(_abstract[id]) - float(t.days)
			complete(t)

## --- Planning --------------------------------------------------------------

func _on_placed(b: Dictionary) -> void:
	if String(b.get("kind", "")) != "harbour": return
	var id := _next_id
	_next_id += 1
	harbours[id] = {"id": id, "building": int(b.id), "anchor": _anchor_for(b), "round": -1, "reach": 0,
		"cells": [], "landing": {}, "planned_day": -INF}

func _on_removed(b: Dictionary) -> void:
	# The works stay where they stand; nobody extends them now.
	pass

## The shore cell a harbour grows from: the land cell nearest the building
## that touches the sea.
func _anchor_for(b: Dictionary) -> Vector2i:
	var rect: Rect2i = b.rect
	var centre := rect.get_center()
	var best := centre
	var bd := INF
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var c := centre + Vector2i(dx, dy)
			if map.height_at(c) <= 0.0: continue
			var wet := false
			for d in Plan.DIRS:
				if map.inside(c + d) and map.height_at(c + d) <= 0.0: wet = true
			if not wet: continue
			var dd := float(dx * dx + dy * dy)
			if dd < bd:
				bd = dd
				best = c
	return best

func _plan_round(h: Dictionary) -> void:
	var r := int(h.round) + 1
	var reach: int = REACHES[r]
	var anchor: Vector2i = h.anchor
	var hid := int(h.id)
	var seed := int(hash([map.seed, hid]) & 0x7fffffff)
	# Snapshots, so the worker reads nothing that changes under it.
	var heights: PackedFloat32Array = map.heights
	var w: int = map.width
	var hh: int = map.height
	var pieces := piece.duplicate()
	var depth := func(c: Vector2i) -> float:
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= hh: return 50.0
		return -heights[c.y * w + c.x]
	var fixed := func(c: Vector2i) -> int:
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= hh: return -1
		var i: int = c.y * w + c.x
		if heights[i] > 0.0: return Plan.LAND
		return int(pieces[i]) - 1
	var job := func() -> void:
		var got := Plan.plan(anchor, r, depth, fixed, seed, Vector2i(w, hh))
		_plan_out = {"harbour": hid, "round": r, "reach": reach, "got": got}
	h.round = r
	h.planned_day = float(sim.day)
	if sync:
		job.call()
		_take_plan()
	else:
		_plan_out = {}
		_plan_job = WorkerThreadPool.add_task(job, false, "Harbour plan")

func _take_plan() -> void:
	if _plan_job >= 0:
		if not WorkerThreadPool.is_task_completed(_plan_job): return
		WorkerThreadPool.wait_for_task_completion(_plan_job)
		_plan_job = -1
	if _plan_out.is_empty(): return
	var out := _plan_out
	_plan_out = {}
	var h: Dictionary = harbours.get(int(out.harbour), {})
	if h.is_empty(): return
	h.reach = int(out.reach)
	h.planned_day = float(sim.day)
	var got: Dictionary = out.got
	if not got.ok: return
	var cells: Dictionary = got.cells
	var list: Array = h.cells
	for c: Vector2i in cells:
		var o := int(cells[c])
		var i: int = map.index(c)
		if piece[i] != 0 or not Plan.is_work(o): continue
		piece[i] = o + 1
		tier[i] = PLANNED
		owner[i] = int(h.id)
		list.append(c)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	_landings(h)
	version += 1

## Each work's landing: the land cell its run comes off, through what it
## joins (a detached breakwater: the anchor).
func _landings(h: Dictionary) -> void:
	var land := {}
	var queue: Array[Vector2i] = []
	for c: Vector2i in h.cells:
		var o := option_at(c)
		var sk: Array = Plan.sockets(o)
		for d in 4:
			if sk[d] == Plan.W: continue
			var nb: Vector2i = c + Plan.DIRS[d]
			if map.height_at(nb) > 0.0 and not land.has(c):
				land[c] = nb
				queue.append(c)
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		var sk: Array = Plan.sockets(option_at(c))
		for d in 4:
			if sk[d] == Plan.W: continue
			var nb: Vector2i = c + Plan.DIRS[d]
			if land.has(nb) or option_at(nb) < 0 or not Plan.is_work(option_at(nb)): continue
			if Plan.sockets(option_at(nb))[(d + 2) % 4] == Plan.W: continue
			land[nb] = land[c]
			queue.append(nb)
	for c: Vector2i in h.cells:
		if not land.has(c): land[c] = h.anchor
	h.landing = land

## --- The calm -------------------------------------------------------------

## How still each water cell near a harbour lies: rays out over the sea in
## RAYS directions, each carrying what the works it crosses let through
## (land and quays stop it, rubble lets a third through, concrete little);
## a cell the open sea reaches from few directions is calm.
const RAYS := 16

func _start_calm() -> void:
	var w: int = map.width
	var hh: int = map.height
	var heights: PackedFloat32Array = map.heights
	# What each cell lets through.
	var through := PackedFloat32Array()
	through.resize(w * hh)
	through.fill(1.0)
	for i in through.size():
		if heights[i] > 0.0: through[i] = 0.0
	var discs: Array = []
	for h: Dictionary in harbours.values():
		if int(h.reach) <= 0: continue
		discs.append([h.anchor, maxi(int(h.reach), 26) + 6])
		for c: Vector2i in h.cells:
			var i: int = map.index(c)
			var k := Plan.kind_of(int(piece[i]) - 1)
			through[i] = float((PASS[k] as Array)[int(tier[i]) if tier[i] > 0 else 0])
			if tier[i] == PLANNED: through[i] = 1.0
	var job := func() -> void: _calm_out = _calm_field(w, hh, through, discs)
	if sync:
		job.call()
		_take_calm()
	else:
		_calm_out = PackedFloat32Array()
		_calm_job = WorkerThreadPool.add_task(job, false, "Harbour calm")

static func _calm_field(w: int, hh: int, through: PackedFloat32Array, discs: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * hh)
	var dirs: Array[Vector2] = []
	for k in RAYS: dirs.append(Vector2(cos(TAU * k / RAYS), sin(TAU * k / RAYS)))
	for disc: Array in discs:
		var a: Vector2i = disc[0]
		var rr: int = disc[1]
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if dx * dx + dy * dy > rr * rr: continue
				var c := a + Vector2i(dx, dy)
				if c.x < 0 or c.y < 0 or c.x >= w or c.y >= hh: continue
				var ci := c.y * w + c.x
				if through[ci] <= 0.0 or out[ci] > 0.0: continue
				var open := 0.0
				for dv in dirs:
					var t := 1.0
					var p := Vector2(c)
					var s := 0
					while t > 0.02 and s < rr * 2 + 4:
						p += dv
						s += 1
						var q := Vector2i(roundi(p.x), roundi(p.y))
						if q.x < 0 or q.y < 0 or q.x >= w or q.y >= hh: break
						if (q - a).length_squared() > (rr + 2) * (rr + 2): break
						t *= through[q.y * w + q.x]
					open += t
				open /= RAYS
				out[ci] = maxf(clampf((0.5 - open) / 0.36, 0.0, 1.0), 0.0001)
	# Soften the edges (one 3x3 pass over what was touched).
	var soft := out.duplicate()
	for disc: Array in discs:
		var a: Vector2i = disc[0]
		var rr: int = disc[1]
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var c := a + Vector2i(dx, dy)
				if c.x < 1 or c.y < 1 or c.x >= w - 1 or c.y >= hh - 1: continue
				var sum := 0.0
				for oy in range(-1, 2):
					for ox in range(-1, 2): sum += out[(c.y + oy) * w + c.x + ox]
				soft[c.y * w + c.x] = sum / 9.0
	return soft

func _take_calm() -> void:
	if _calm_job >= 0:
		if not WorkerThreadPool.is_task_completed(_calm_job): return
		WorkerThreadPool.wait_for_task_completion(_calm_job)
		_calm_job = -1
	if _calm_out.is_empty(): return
	calm = _calm_out
	_calm_out = PackedFloat32Array()
	calm_version += 1
	_sheltered = 0
	for v in calm:
		if v >= 0.6: _sheltered += 1

## --- Gear ---------------------------------------------------------------

## Gear for standing quays and jetties that have none, by a small collapse
## over them: what each may carry by its sides (a crane, bollards, steps
## and capstans want the water's edge; a shed or cargo the back of a quay;
## a crane on a jetty only at its head), never two cranes, lamps, capstans
## or flights of steps side by side. Gear set before stays as it is.
func _dress() -> void:
	var cells: Array[Vector2i] = []
	var slot := {}
	for h: Dictionary in harbours.values():
		for c: Vector2i in h.cells:
			var k := kind_at(c)
			if (k != K.QUAYK and k != K.JETTY) or not stands(c) or gear[map.index(c)] != 0: continue
			slot[c] = cells.size()
			cells.append(c)
	if cells.is_empty(): return
	var n := cells.size()
	var domains := PackedInt32Array()
	domains.resize(n)
	var weights: Array = []
	var clash := [Gear.CRANE, Gear.LAMP, Gear.CAPSTAN, Gear.STEPS]
	for s in n:
		var c := cells[s]
		var o := option_at(c)
		var k := Plan.kind_of(o)
		var wet := _water_side(c) >= 0
		var dom := 1 << Gear.NONE
		if k == K.QUAYK:
			if wet: dom |= (1 << Gear.BOLLARD) | (1 << Gear.CRANE) | (1 << Gear.STEPS) | (1 << Gear.CAPSTAN) | (1 << Gear.LAMP)
			else: dom |= (1 << Gear.SHED) | (1 << Gear.CARGO) | (1 << Gear.LAMP)
		else:
			dom |= (1 << Gear.BOLLARD) | (1 << Gear.LAMP) | (1 << Gear.CARGO)
			if o >= Plan.END_S and o <= Plan.END_W: dom |= (1 << Gear.CRANE) | (1 << Gear.CAPSTAN)
		# Set neighbours: no clash with what they carry.
		for d in 4:
			var nb: Vector2i = c + Plan.DIRS[d]
			if slot.has(nb) or not map.inside(nb): continue
			var g := int(gear[map.index(nb)] & 15) - 1
			if g in clash: dom &= ~(1 << g)
		domains[s] = dom
		var w := PackedFloat32Array(GEAR_WEIGHTS)
		w.resize(GEAR_COUNT)
		weights.append(w)
	var table := PackedInt32Array()
	table.resize(GEAR_COUNT)
	for g in GEAR_COUNT:
		var m := (1 << GEAR_COUNT) - 1
		if g in clash: m &= ~(1 << g)
		table[g] = m
	var edges: Array = []
	for s in n:
		for d in [0, 1]:
			var j: int = slot.get(cells[s] + Plan.DIRS[d], -1)
			if j >= 0: edges.append([s, j, d])
	var order := PackedInt32Array()
	for s in n: order.append(s)
	var got := Wfc.solve_ordered(GEAR_COUNT, domains, weights, edges, [table, table], order, int(hash([map.seed, "gear", built_count])), 4)
	for s in n:
		var g: int = int(got.choice[s]) if got.ok else Gear.NONE
		var turn := maxi(_water_side(cells[s]), 0)
		gear[map.index(cells[s])] = (g + 1) | (turn << 4)
	version += 1

## The first side of `c` (0-3) that meets open water, -1 none.
func _water_side(c: Vector2i) -> int:
	for d in 4:
		var nb: Vector2i = c + Plan.DIRS[d]
		if map.height_at(nb) <= 0.0 and kind_at(nb) == K.WATER: return d
	return -1

## --- Saves ---------------------------------------------------------------

func to_dict() -> Dictionary:
	var cells: Array = []
	for h: Dictionary in harbours.values():
		for c: Vector2i in h.cells: cells.append([c.x, c.y, option_at(c), tier_at(c), int(h.id)])
	return {"cells": cells, "built": built_count, "reinforced": reinforced_count}
