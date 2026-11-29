extends RefCounted
## A harbour's works laid out by wave function collapse (the town's solver,
## scripts/island_town/town_wfc.gd), the same way the houses' facades and
## roofs are: plain data, safe on a worker, the same problem and seed always
## give the same plan.
##
## Every sea cell in reach of the harbour is a slot. Its options are the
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
## Weights come from the sea bed (quays and slipways in the shallows,
## jetties out to the depth a steamer draws, breakwaters on to 30 m) and
## from a sketch of where the breakwater should run: an arc round the
## harbour at the round's reach, from the shore on one side to the shore on
## the other, with its mouth where the water is deepest. The solver keeps
## the pieces consistent; what it leaves unconnected to the land (a jetty
## run that never reaches the shore) goes back to water after.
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
## Cells from the shore a quay may reach out (reclaimed ground).
const QUAY_REACH := 2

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

## Plans the works round `anchor` (a shore cell) out to `reach` cells.
## `depth` gives a cell's water depth in m (<= 0 on land) and `fixed` a
## cell's piece already settled (built or planned before: -1 none), both
## callables over Vector2i. Returns {ok, cells: {Vector2i: option}, arc,
## mouth, tries, slots}.
static func plan(anchor: Vector2i, reach: int, depth: Callable, fixed: Callable, seed: int, size: Vector2i) -> Dictionary:
	if _sockets.is_empty(): _build_tables()
	var r2 := reach * reach
	# Slots: every sea cell in reach, and the land cells touching them.
	var index := {}
	var cells: Array[Vector2i] = []
	for dy in range(-reach - 1, reach + 2):
		for dx in range(-reach - 1, reach + 2):
			var c := anchor + Vector2i(dx, dy)
			if c.x < 1 or c.y < 1 or c.x >= size.x - 1 or c.y >= size.y - 1: continue
			if dx * dx + dy * dy > r2: continue
			index[c] = cells.size()
			cells.append(c)
	var n := cells.size()
	var deep := PackedFloat32Array()
	deep.resize(n)
	for k in n: deep[k] = float(depth.call(cells[k]))
	# Shore distance (cells through the sea from land), for quays and slipways.
	var shore := PackedInt32Array()
	shore.resize(n)
	shore.fill(9999)
	var queue: Array[int] = []
	for k in n:
		if deep[k] <= 0.0:
			shore[k] = 0
			queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		for d in DIRS:
			var j: int = index.get(cells[k] + d, -1)
			if j < 0 or shore[j] <= shore[k] + 1: continue
			shore[j] = shore[k] + 1
			queue.append(j)
	var arc := _arc(anchor, reach, cells, index, deep, fixed)
	# Only the free sea cells are slots; land, the works settled before and
	# the cells past the reach bound them through their sockets.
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
		# Out from the shore: the way the shore distance grows fastest.
		var sd := func(d: int) -> int: return shore[index[c + DIRS[d]]] if index.has(c + DIRS[d]) else shore[k] + 1
		var gx: int = absi(int(sd.call(1)) - int(sd.call(3)))
		var gy: int = absi(int(sd.call(0)) - int(sd.call(2)))
		var off := c - anchor
		var out_ns: bool = gy > gx or (gy == gx and absi(off.y) >= absi(off.x))
		_weigh(w, c, anchor, reach, deep[k], shore[k], arc.get(c, -1), out_ns)
		var dom := all
		for d in 4:
			var j: int = index.get(c + DIRS[d], -1)
			if j >= 0 and slot[j] >= 0: continue
			# The neighbour's side facing this cell: solid land, a settled
			# piece's own, or (past the reach) water.
			var face := W
			if j >= 0: face = S if settled[j] == LAND else int(_sockets[settled[j]][(d + 2) % 4])
			elif fixed.call(c + DIRS[d]) >= 0:
				var fo: int = fixed.call(c + DIRS[d])
				face = S if fo == LAND else int(_sockets[fo][(d + 2) % 4])
			for o in COUNT:
				if not _meets(int(_sockets[o][d]), face): dom &= ~(1 << o)
		if dom & ~(1 << OPEN) == 0 or dom == 0: dom |= 1 << OPEN
		w[OPEN] = maxf(w[OPEN], 0.01)
		domains[s] = dom
		weights.append(w)
	var edges: Array = []
	for s in m:
		var c := cells[free[s]]
		var so: int = index.get(c + DIRS[0], -1)
		if so >= 0 and slot[so] >= 0: edges.append([s, slot[so], 0])
		var e: int = index.get(c + DIRS[1], -1)
		if e >= 0 and slot[e] >= 0: edges.append([s, slot[e], 1])
	# Collapse outward from the shore, so each run grows off what it joins.
	var order_keys: Array = []
	for s in m:
		var k := free[s]
		order_keys.append([shore[k] * 1000 + int(Vector2(cells[k] - anchor).length() * 4.0), s])
	order_keys.sort()
	var order := PackedInt32Array()
	for ok: Array in order_keys: order.append(int(ok[1]))
	var got := Wfc.solve_ordered(COUNT, domains, weights, edges, _relations, order, seed, 8)
	var out := {}
	if got.ok:
		var choice: PackedInt32Array = got.choice
		for s in m: out[cells[free[s]]] = choice[s]
		_prune(out, index, cells, deep, fixed)
	return {"ok": got.ok, "cells": out, "arc": arc, "tries": got.tries, "slots": m}

## The weights of one free sea cell's options.
static func _weigh(w: PackedFloat32Array, c: Vector2i, anchor: Vector2i, reach: int, d: float, shore: int, arc_option: int, radial_ns: bool) -> void:
	var off := Vector2(c - anchor)
	var r := off.length() / maxf(reach, 1.0)
	w[OPEN] = 1.0 + 0.08 * d + (0.6 if r > 0.8 else 0.0)
	# Quays line the shore (and fill out a cell or two in the shallows).
	if shore <= QUAY_REACH and d < DEEPEST[Kind.QUAYK]:
		w[QUAY] = 2.6 if shore == 1 else 0.7
	# Slipways off the shore, a few.
	if shore == 1 and d < DEEPEST[Kind.SLIP]:
		for k in 4: w[SLIP_S + k] = 0.12
	# Jetties inside the breakwater, out from the shore (along the radius).
	if d > 0.3 and d < DEEPEST[Kind.JETTY] and r < 0.82:
		var deeper := clampf(d / 5.0, 0.2, 1.6)
		w[JETTY_NS] = 1.6 if radial_ns else 0.04
		w[JETTY_EW] = 0.04 if radial_ns else 1.6
		for k in 4:
			# An end looks back to the shore along the radius.
			var back_ns := k == 0 or k == 2
			w[END_S + k] = (0.14 if back_ns == radial_ns else 0.02) * deeper
			w[TEE_S + k] = 0.012
	# Breakwaters along the sketched arc, all but nothing elsewhere.
	if d > 0.4 and d < DEEPEST[Kind.MOLE]:
		if arc_option >= 0:
			w[arc_option] = 40.0
			w[OPEN] *= 0.05
			w[QUAY] *= 0.2

## The breakwater's sketch: the longest run of sea cells on the circle at
## 0.9 of the reach, its two ends on the land (or the deep), with a mouth
## cut where the water is deepest. {Vector2i: the option its run wants}.
static func _arc(anchor: Vector2i, reach: int, cells: Array[Vector2i], index: Dictionary, deep: PackedFloat32Array, fixed: Callable) -> Dictionary:
	var rad := float(reach) * 0.9
	if rad < 5.0: return {}
	# Walk the circle cell to cell (4-connected) and keep the sea runs.
	var steps := int(ceil(TAU * rad * 2.0))
	var ring: Array[Vector2i] = []
	for s in steps:
		var a := TAU * float(s) / steps
		var c := anchor + Vector2i(roundi(cos(a) * rad), roundi(sin(a) * rad))
		if not ring.is_empty():
			var last: Vector2i = ring[ring.size() - 1]
			if c == last: continue
			if c.x != last.x and c.y != last.y: ring.append(Vector2i(c.x, last.y))
		if ring.is_empty() or c != ring[0]: ring.append(c)
	var wet := func(c: Vector2i) -> bool:
		var k: int = index.get(c, -1)
		if k < 0: return false
		var f: int = fixed.call(c)
		if f >= 0 and kind_of(f) != Kind.MOLE and kind_of(f) != Kind.HEAD: return false
		return deep[k] > 0.4 and deep[k] < DEEPEST[Kind.MOLE]
	# Rotate the ring to start on a dry cell, then split into wet runs.
	var start := -1
	for k in ring.size():
		if not wet.call(ring[k]):
			start = k
			break
	if start < 0: return {}     # all sea round: nothing to root on
	var runs: Array = []
	var run: Array[Vector2i] = []
	for k in ring.size() + 1:
		var c: Vector2i = ring[(start + k) % ring.size()]
		if wet.call(c): run.append(c)
		elif not run.is_empty():
			runs.append(run)
			run = []
	if runs.is_empty(): return {}
	var best: Array = runs[0]
	for rr: Array in runs:
		if rr.size() > best.size(): best = rr
	if best.size() < 6: return {}
	# The mouth: a gap round the deepest cell (not too near either end).
	var gap := clampi(best.size() / 7, 3, 6)
	var mid := gap + 1
	var md := -1.0
	for k in range(gap + 1, best.size() - gap - 1):
		var dd: float = deep[index[best[k]]]
		if dd > md:
			md = dd
			mid = k
	var keep: Array[Vector2i] = []
	var pieces: Array = []
	var cur: Array[Vector2i] = []
	for k in best.size():
		if absi(k - mid) <= gap / 2:
			if not cur.is_empty(): pieces.append(cur)
			cur = []
			continue
		cur.append(best[k])
	if not cur.is_empty(): pieces.append(cur)
	var out := {}
	for p: Array in pieces:
		var set := {}
		for c: Vector2i in p: set[c] = true
		for k in p.size():
			var c: Vector2i = p[k]
			var sides := 0
			for d in 4:
				var nb := c + DIRS[d]
				var joined: bool = set.has(nb) and (absi(p.find(nb) - k) == 1)
				# The run's first and last cells root on the land.
				if not joined and (k == 0 or k == p.size() - 1):
					var j: int = index.get(nb, -1)
					if j >= 0 and deep[j] <= 0.0: joined = true
				if joined: sides |= 1 << d
			out[c] = _mole_for(sides)
	return out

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
