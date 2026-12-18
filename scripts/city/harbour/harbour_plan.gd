extends RefCounted
## A harbour's works laid out by wave function collapse (the town's solver,
## scripts/island_town/town_wfc.gd), the same way the houses' facades and
## roofs are: plain data, safe on a worker, the same problem and seed always
## give the same plan.
##
## Every sea cell in the harbour's frame is a slot. Its options are the
## pieces of an 1890s harbour, each turned to face its way: open water, a
## quay (filled ground walled against the sea), a timber jetty (straight, a
## tee or its end), a slipway, and a breakwater mole (straight, a corner or
## its head, where the light stands). Land round them is a fixed slot.
##
## Pieces meet by their sides' sockets:
##   water  meets water or solid
##   solid  (land, quay) meets anything
##   deck   (a jetty's run) meets deck or solid: a jetty runs on to its end
##   mole   (a breakwater's run) meets mole or solid
##   anchor (a slipway's top) meets solid only
## so a jetty always ends in a pier head or on the shore, a mole in its head
## or on the land, and a slipway always comes down off the shore.
##
## The layout comes first, square to the coast the way the period built
## them (`_layout`): a quay along the shore, straight piers out from it every
## few cells, some with a tee at the head, a slipway or two, and a
## breakwater in two arms, up each flank and along the front, with a mouth
## between their heads (or, off a headland, standing free in front). The
## solver settles every piece against its neighbours and what was built
## before; what it leaves unconnected to the land goes back to water after.
##
## Directions and rotations share their index, as in med_architecture.gd:
## 0 S (+y), 1 E (+x), 2 N (-y), 3 W (-x).

const Wfc = preload("res://scripts/island_town/town_wfc.gd")

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

enum { OPEN, LAND, QUAY, JETTY_NS, JETTY_EW, END_S, END_E, END_N, END_W,
	TEE_S, TEE_E, TEE_N, TEE_W, SLIP_S, SLIP_E, SLIP_N, SLIP_W,
	MOLE_NS, MOLE_EW, CORNER_SE, CORNER_EN, CORNER_NW, CORNER_WS,
	HEAD_S, HEAD_E, HEAD_N, HEAD_W }
const COUNT := 27

## Sockets.
enum { W, S, D, M, A }

## Piece kinds (what an option is, without its turn).
enum Kind { WATER, LANDK, QUAYK, JETTY, SLIP, MOLE, HEAD }

## The deepest water (m) each kind is built in.
const DEEPEST := {Kind.QUAYK: 5.0, Kind.JETTY: 11.0, Kind.SLIP: 3.0, Kind.MOLE: 30.0, Kind.HEAD: 30.0}

static var _sockets: Array = []
static var _relations: Array = []

## Sockets of option `o` on its [S, E, N, W] sides.
static func sockets(o: int) -> Array:
	if _sockets.is_empty(): _build_tables()
	return _sockets[o]

static func kind_of(o: int) -> int:
	if o == OPEN: return Kind.WATER
	if o == LAND: return Kind.LANDK
	if o == QUAY: return Kind.QUAYK
	if o <= TEE_W: return Kind.JETTY
	if o <= SLIP_W: return Kind.SLIP
	if o <= CORNER_WS: return Kind.MOLE
	return Kind.HEAD

## Whether option `o` is built (anything but water and land).
static func is_work(o: int) -> bool:
	return o != OPEN and o != LAND and o >= 0

## The turn (0-3) a piece faces: an end, slipway or head its open side
## (away from where it joins), a straight run its axis (0 N-S, 1 E-W).
static func turn_of(o: int) -> int:
	if o >= END_S and o <= END_W: return (o - END_S + 2) % 4
	if o >= TEE_S and o <= TEE_W: return o - TEE_S
	if o >= SLIP_S and o <= SLIP_W: return (o - SLIP_S + 2) % 4
	if o >= HEAD_S and o <= HEAD_W: return (o - HEAD_S + 2) % 4
	if o == JETTY_EW or o == MOLE_EW: return 1
	if o >= CORNER_SE and o <= CORNER_WS: return o - CORNER_SE
	return 0

static func _build_tables() -> void:
	_sockets.resize(COUNT)
	_sockets[OPEN] = [W, W, W, W]
	_sockets[LAND] = [S, S, S, S]
	_sockets[QUAY] = [S, S, S, S]
	_sockets[JETTY_NS] = [D, W, D, W]
	_sockets[JETTY_EW] = [W, D, W, D]
	for d in 4:
		var e := [W, W, W, W]
		e[d] = D
		_sockets[END_S + d] = e
		var t := [D, D, D, D]
		t[d] = W
		_sockets[TEE_S + d] = t
		var s := [W, W, W, W]
		s[d] = A
		_sockets[SLIP_S + d] = s
		var h := [W, W, W, W]
		h[d] = M
		_sockets[HEAD_S + d] = h
		# Corner d joins sides d and d+1 (S+E, E+N, N+W, W+S).
		var c := [W, W, W, W]
		c[d] = M
		c[(d + 1) % 4] = M
		_sockets[CORNER_SE + d] = c
	_sockets[MOLE_NS] = [M, W, M, W]
	_sockets[MOLE_EW] = [W, M, W, M]
	# Relations: 0 = b is a's south neighbour, 1 = b is a's east neighbour.
	_relations.clear()
	for dir in [0, 1]:
		var table := PackedInt32Array()
		table.resize(COUNT)
		for i in COUNT:
			var m := 0
			for j in COUNT:
				if not _meets(_sockets[i][dir], _sockets[j][(dir + 2) % 4]): continue
				# Jetties keep a berth of water between them: no two runs side by side.
				if kind_of(i) == Kind.JETTY and kind_of(j) == Kind.JETTY and _sockets[i][dir] == W: continue
				m |= 1 << j
			table[i] = m
		_relations.append(table)

static func _meets(a: int, b: int) -> bool:
	if a == S or b == S: return true
	if a == W: return b == W
	if a == D: return b == D
	if a == M: return b == M
	return false     # anchor only on solid

## --- The problem ------------------------------------------------------------

## Half the harbour's width along the shore (cells) each round's quays and
## piers reach, and how far out the piers run.
const SPAN := [7, 11, 16, 21]
const PIER_LEN := [4, 6, 8, 9]
## Piers stand every PIER_STEP cells (3 m) along the quay: slips of 15 m or
## more between tee heads, 21 m between plain ones, for boats to lie in.
const PIER_STEP := 8
## The breakwater's two arms come off the shore this far either side of the
## anchor, and close the basin this far out past the furthest shore.
const FLANK := 17
const BASIN := [15, 12, 9, 7]
## The mouth: between these offsets along the shore (on the far arm's side).
const MOUTH := [7, 11]

## Plans the works round `anchor` (a shore cell) for round `stage` (0-3).
## `depth` gives a cell's water depth in m (<= 0 on land) and `fixed` a
## cell's piece already settled (built or planned before: -1 none), both
## callables over Vector2i. Returns {ok, cells: {Vector2i: option}, layout,
## tries, slots}.
##
## The harbour is laid out the way the period built them, square to the
## coast: a quay along the shore, straight piers out from it every few
## cells, and a breakwater in two arms, one up each flank and along the
## front, with a mouth between their heads. The layout is sketched first
## (the same for every round, so each round only adds to the last); the
## collapse then settles every piece against its neighbours and the sea bed,
## and the round keeps what its stage reaches: round 0 the middle quay and
## its piers, round 1 the wider quay and the near arm up its flank, round 2
## the near arm along the front, round 3 the far arm and the quays beyond.
static func plan(anchor: Vector2i, stage: int, depth: Callable, fixed: Callable, seed: int, size: Vector2i) -> Dictionary:
	if _sockets.is_empty(): _build_tables()
	stage = clampi(stage, 0, SPAN.size() - 1)
	var lay := _layout(anchor, depth, size)
	if lay.is_empty(): return {"ok": false, "cells": {}, "layout": {}, "tries": 0, "slots": 0}
	var sketch: Dictionary = lay.sketch
	var stage_of: Dictionary = lay.stage
	var frame: Array = lay.frame
	var index := {}
	var cells: Array[Vector2i] = []
	for c: Vector2i in frame:
		index[c] = cells.size()
		cells.append(c)
	var n := cells.size()
	var deep := PackedFloat32Array()
	deep.resize(n)
	for k in n: deep[k] = float(depth.call(cells[k]))
	var slot := PackedInt32Array()
	slot.resize(n)
	slot.fill(-1)
	var free: Array[int] = []
	var settled := PackedInt32Array()
	settled.resize(n)
	for k in n:
		var f: int = fixed.call(cells[k])
		if deep[k] <= 0.0: f = LAND
		settled[k] = f
		if f < 0:
			slot[k] = free.size()
			free.append(k)
	var m := free.size()
	var domains := PackedInt32Array()
	domains.resize(m)
	var weights: Array = []
	var all := ((1 << COUNT) - 1) & ~(1 << LAND)
	for s in m:
		var k := free[s]
		var c := cells[k]
		var w := PackedFloat32Array()
		w.resize(COUNT)
		w[OPEN] = 1.0
		var want: int = sketch.get(c, -1)
		var dom := 1 << OPEN
		if want >= 0:
			dom = all
			w[want] = 40.0
			w[OPEN] = 0.02
			# The pier heads may come out as a tee or a plain end.
			var kd := kind_of(want)
			if kd == Kind.JETTY:
				for e in 4:
					w[END_S + e] = maxf(w[END_S + e], 0.05)
		for d in 4:
			var j: int = index.get(c + DIRS[d], -1)
			if j >= 0 and slot[j] >= 0: continue
			var face := W
			if j >= 0: face = S if settled[j] == LAND else int(_sockets[settled[j]][(d + 2) % 4])
			elif fixed.call(c + DIRS[d]) >= 0:
				var fo: int = fixed.call(c + DIRS[d])
				face = S if fo == LAND else int(_sockets[fo][(d + 2) % 4])
			for o in COUNT:
				if not _meets(int(_sockets[o][d]), face): dom &= ~(1 << o)
		if dom == 0: dom = 1 << OPEN
		domains[s] = dom
		weights.append(w)
	var edges: Array = []
	for s in m:
		var c := cells[free[s]]
		var so: int = index.get(c + DIRS[0], -1)
		if so >= 0 and slot[so] >= 0: edges.append([s, slot[so], 0])
		var e: int = index.get(c + DIRS[1], -1)
		if e >= 0 and slot[e] >= 0: edges.append([s, slot[e], 1])
	# Collapse the sketch first, from the shore out, then the open water.
	var order_keys: Array = []
	for s in m:
		var c := cells[free[s]]
		var key := int(lay.out_of.get(c, 999)) * 100 + absi(int(lay.along_of.get(c, 0)))
		if not sketch.has(c): key += 1000000
		order_keys.append([key, s])
	order_keys.sort()
	var order := PackedInt32Array()
	for ok: Array in order_keys: order.append(int(ok[1]))
	var got := Wfc.solve_ordered(COUNT, domains, weights, edges, _relations, order, seed, 8)
	var out := {}
	if got.ok:
		var choice: PackedInt32Array = got.choice
		for s in m: out[cells[free[s]]] = choice[s]
		_prune(out, index, cells, deep, fixed)
		# This round keeps what its stage reaches.
		for c: Vector2i in out.keys():
			if int(stage_of.get(c, 99)) > stage: out.erase(c)
	return {"ok": got.ok, "cells": out, "layout": lay, "tries": got.tries, "slots": m}

## The harbour's sketch, square to the coast round `anchor`: which way is
## out to sea (`n`, one of DIRS) and along the shore (`t`), and the piece
## each cell of the quay, piers and breakwater should be, with the round
## (stage) that builds it. {sketch: {Vector2i: option}, stage: {Vector2i:
## int}, frame: [Vector2i] (the cells the collapse covers), out_of, along_of:
## {Vector2i: int} (each cell's offsets out and along), n, t}.
static func _layout(anchor: Vector2i, depth: Callable, size: Vector2i) -> Dictionary:
	var inside := func(c: Vector2i) -> bool: return c.x >= 1 and c.y >= 1 and c.x < size.x - 1 and c.y < size.y - 1
	var wet := func(c: Vector2i) -> bool: return inside.call(c) and float(depth.call(c)) > 0.0
	# Out to sea: square to the shore at the anchor, the way the water
	# round it lies (the sum of the wet cells' offsets), not along a channel.
	var pull := Vector2.ZERO
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			if dx * dx + dy * dy > 64: continue
			if wet.call(anchor + Vector2i(dx, dy)): pull += Vector2(dx, dy)
	var nd := 0
	var most := -INF
	for d in 4:
		var dot := pull.dot(Vector2(DIRS[d]))
		if dot > most:
			most = dot
			nd = d
	var td := (nd + 1) % 4
	var nv := DIRS[nd]
	var tv := DIRS[td]
	var at := func(u: int, v: int) -> Vector2i: return anchor + tv * u + nv * v
	var reach_u: int = int(SPAN[SPAN.size() - 1]) + 2
	# The shore along each line out: the first sea cell past the land.
	var shore := {}
	for u in range(-reach_u, reach_u + 1):
		var seen_land := false
		for v in range(-24, 24):
			var c: Vector2i = at.call(u, v)
			if not inside.call(c): break
			if not wet.call(c):
				seen_land = true
			elif seen_land:
				shore[u] = v
				break
	if not shore.has(0) and not shore.has(1) and not shore.has(-1): return {}
	var sketch := {}
	var stage := {}
	var out_of := {}
	var along_of := {}
	var put := func(u: int, v: int, o: int, st: int) -> void:
		var c: Vector2i = at.call(u, v)
		if not wet.call(c) or sketch.has(c): return
		sketch[c] = o
		stage[c] = st
	var span_stage := func(u: int) -> int:
		for k in SPAN.size():
			if absi(u) <= SPAN[k]: return k
		return 99
	var back := (nd + 2) % 4
	# The breakwater: how far out the front runs, past the furthest shore.
	var far_shore := -99
	for u in range(-FLANK, FLANK + 1):
		if shore.has(u): far_shore = maxi(far_shore, int(shore[u]))
	var front := -1
	# Measured from the shore round the anchor (the median line), so a
	# coast that runs off at a slant doesn't push the front out of reach.
	var mid_lines: Array = []
	for u in range(-SPAN[1], SPAN[1] + 1):
		if shore.has(u): mid_lines.append(int(shore[u]))
	mid_lines.sort()
	var base: int = int(mid_lines[mid_lines.size() / 2]) if not mid_lines.is_empty() else far_shore
	for b: int in BASIN:
		var v := base + b
		var good := 0
		var dry := 0
		var cnt := 0
		for u in range(-FLANK, FLANK + 1):
			cnt += 1
			var dd := float(depth.call(at.call(u, v)))
			if dd > 0.0 and dd < DEEPEST[Kind.MOLE]: good += 1
			elif dd <= 0.0: dry += 1
		# Most of the line buildable water, the rest land it can rest on.
		if float(good) >= cnt * 0.4 and float(good + dry) >= cnt * 0.8:
			front = v
			break
	# The arms as paths from their roots on the shore: up the flank, then
	# along the front towards the mouth. The near arm (u < 0) is the long one.
	var arms: Array = []
	if front > 0:
		for side in [-1, 1]:
			var uf: int = side * FLANK
			var path: Array[Vector2i] = []
			var stop: int = MOUTH[0] if side < 0 else MOUTH[1]
			var u: int = uf - side
			if shore.has(uf) and int(shore[uf]) < front - 1:
				for v in range(int(shore[uf]), front + 1): path.append(Vector2i(uf, v))
			else:
				# The coast falls away on this side (a headland): no arm up the
				# flank, only the front, standing off on its own as at Plymouth.
				u = side * (FLANK - 4)
				if absi(u - stop) < 4: continue
			while (u <= stop - 1) if side < 0 else (u >= stop + 1):
				path.append(Vector2i(u, front))
				u -= side
			arms.append([side, path])
	for arm: Array in arms:
		var side: int = arm[0]
		var path: Array = arm[1]
		var cs: Array[Vector2i] = []
		for uv: Vector2i in path: cs.append(at.call(uv.x, uv.y))
		for k in cs.size():
			var c: Vector2i = cs[k]
			var dd := float(depth.call(c))
			if dd <= 0.0 or dd >= DEEPEST[Kind.MOLE] or not inside.call(c): continue
			var sides := 0
			for d in 4:
				var nb: Vector2i = c + DIRS[d]
				var joined := false
				if k > 0 and cs[k - 1] == nb: joined = float(depth.call(nb)) < DEEPEST[Kind.MOLE]
				if k + 1 < cs.size() and cs[k + 1] == nb: joined = float(depth.call(nb)) < DEEPEST[Kind.MOLE]
				# The root (or a run that comes ashore) rests on the land.
				if not joined and k == 0 and d == back and not wet.call(nb): joined = true
				if joined: sides |= 1 << d
			if sides == 0: continue
			var uv: Vector2i = path[k]
			var st := 1 if uv.x == side * FLANK else 2
			if side > 0: st = 3
			sketch[c] = _mole_for(sides)
			stage[c] = st
	# Piers every PIER_STEP cells along the shore, centred on the anchor.
	var u0 := 0
	while u0 - PIER_STEP >= -SPAN[SPAN.size() - 1] + 1: u0 -= PIER_STEP
	var near_flank := func(u: int) -> bool: return front > 0 and absi(absi(u) - FLANK) <= 2
	# The quay: a straight wall in front of each pier's stretch of shore
	# (reclaimed ground behind it, as the period built them), so boats lie
	# along a face, not in a staircase. It stops short of the breakwater's
	# arms and keeps clear water off the front.
	var run_front := {}
	for u in range(-reach_u + 2, reach_u - 1):
		if not shore.has(u) or near_flank.call(u): continue
		var r := roundi(float(u - u0) / PIER_STEP)
		run_front[r] = maxi(int(run_front.get(r, -99)), int(shore[u]))
	var quay_end := {}
	for u in range(-reach_u + 2, reach_u - 1):
		if not shore.has(u) or near_flank.call(u): continue
		var v: int = shore[u]
		var st: int = span_stage.call(u)
		if st > 3: continue
		var r := roundi(float(u - u0) / PIER_STEP)
		var last: int = clampi(int(run_front[r]), v, v + 4)
		for vv in range(v, last + 1):
			if front > 0 and vv >= front - 7: break
			var c: Vector2i = at.call(u, vv)
			if float(depth.call(c)) >= DEEPEST[Kind.QUAYK]: break
			put.call(u, vv, QUAY, st)
			quay_end[u] = vv
	# Piers, straight out from the quay, the longer ones with a tee at the
	# head; their tips keep well clear of the breakwater.
	var run := JETTY_NS if nd == 0 or nd == 2 else JETTY_EW
	var slip_done := 0
	for u in range(u0, SPAN[SPAN.size() - 1], PIER_STEP):
		if absi(absi(u) - FLANK) <= 3 or not shore.has(u): continue
		var st: int = span_stage.call(u)
		if st > 3: continue
		var v0: int = int(quay_end.get(u, int(shore[u]) - 1))
		var length: int = PIER_LEN[st]
		var limit := front - 5 if front > 0 and absi(u) < FLANK else v0 + length
		# Across a channel, a pier takes at most a third of the way over.
		var open := 0
		while open < 40 and wet.call(at.call(u, v0 + 1 + open)): open += 1
		if open < 40: limit = mini(limit, v0 + open / 3)
		var tip := v0
		for v in range(v0 + 1, mini(v0 + length, limit) + 1):
			var dd := float(depth.call(at.call(u, v)))
			if dd <= 0.3 or dd >= DEEPEST[Kind.JETTY]: break
			tip = v
		if tip - v0 < 2:
			# Too short for a pier: a slipway off the quay instead, now and then.
			if slip_done < 2 and wet.call(at.call(u, v0 + 1)) and float(depth.call(at.call(u, v0 + 1))) < DEEPEST[Kind.SLIP]:
				put.call(u, v0 + 1, SLIP_S + back, st)
				slip_done += 1
			continue
		for v in range(v0 + 1, tip): put.call(u, v, run, st)
		var tee: bool = tip - v0 >= 5 and wet.call(at.call(u - 1, tip)) and wet.call(at.call(u + 1, tip))
		if tee:
			put.call(u, tip, TEE_S + nd, st)
			put.call(u - 1, tip, END_S + td, st)
			put.call(u + 1, tip, END_S + (td + 2) % 4, st)
		else:
			put.call(u, tip, END_S + back, st)
	# The cells the collapse covers: the whole frame round the sketch.
	var frame: Array[Vector2i] = []
	var vmax := (front if front > 0 else far_shore + 10) + 2
	for u in range(-reach_u, reach_u + 1):
		for v in range(-3, vmax + 1):
			var c: Vector2i = at.call(u, v)
			if not inside.call(c): continue
			frame.append(c)
			out_of[c] = v - int(shore.get(u, 0))
			along_of[c] = u
	return {"sketch": sketch, "stage": stage, "frame": frame, "out_of": out_of, "along_of": along_of, "n": nd, "t": td, "front": front}

## The mole option whose mole sides are exactly `sides` (a bit per dir).
static func _mole_for(sides: int) -> int:
	match sides:
		5: return MOLE_NS
		10: return MOLE_EW
		3: return CORNER_SE
		6: return CORNER_EN
		12: return CORNER_NW
		9: return CORNER_WS
		1: return HEAD_S
		2: return HEAD_E
		4: return HEAD_N
		8: return HEAD_W
	return MOLE_NS if sides & 5 else MOLE_EW

## Pieces that reach no land go back to water: a jetty or quay must join
## the shore through what it touches. A breakwater may stand off on its own
## (built from barges, as at Plymouth) when it runs for 5 cells or more.
static func _prune(out: Dictionary, index: Dictionary, cells: Array[Vector2i], deep: PackedFloat32Array, fixed: Callable) -> void:
	var seen := {}
	for c0: Vector2i in out.keys():
		if seen.has(c0) or not is_work(int(out[c0])): continue
		# The piece's component: joined through deck, mole, anchor or solid sides.
		var comp: Array[Vector2i] = [c0]
		seen[c0] = true
		var landed := false
		var moles := 0
		var head := 0
		while head < comp.size():
			var c: Vector2i = comp[head]
			head += 1
			var o: int = out[c]
			if kind_of(o) == Kind.MOLE or kind_of(o) == Kind.HEAD: moles += 1
			var sk: Array = _sockets[o]
			for d in 4:
				if sk[d] == W: continue
				var nb := c + DIRS[d]
				var j: int = index.get(nb, -1)
				var on_land: bool = (j >= 0 and deep[j] <= 0.0) or (j < 0 and fixed.call(nb) == LAND)
				if on_land:
					landed = true
					continue
				if not out.has(nb):
					# A settled piece joins it to the shore already.
					var fo: int = fixed.call(nb)
					if is_work(fo) and int(_sockets[fo][(d + 2) % 4]) != W: landed = true
					continue
				var no: int = out[nb]
				if not is_work(no) or seen.has(nb): continue
				if _sockets[no][(d + 2) % 4] == W: continue
				seen[nb] = true
				comp.append(nb)
		var keep := landed or moles >= 5
		# Something settled before (built) always stays.
		for c: Vector2i in comp:
			if fixed.call(c) >= 0: keep = true
		if keep: continue
		for c: Vector2i in comp: out[c] = OPEN
