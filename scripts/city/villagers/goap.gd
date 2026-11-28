extends RefCounted
## Goal-oriented action planning over bitmask world states, with one plan
## cache shared by every villager.
##
## A state is an int of fact bits (villager_defs.gd). An action applies when
## all its `pre` bits hold; it clears `del` then sets `add`. `plan` is a
## uniform-cost search from a start state to any state holding all the goal's
## bits, over the actions an `avail` mask allows.
##
## Villagers in the same situation (same goal, same facts, same world) get
## the same plan, so the cache turns planning into a dictionary lookup for
## almost every think: a town of thousands plans a few dozen times in all.
## No scene, renderer or input dependencies.

const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

const MAX_DEPTH := 6
const MAX_NODES := 512

## (goal, start, avail) packed -> PackedInt32Array of action ids ([] = none).
var _cache: Dictionary = {}
var searches := 0
var hits := 0

func clear() -> void:
	_cache.clear()

func cache_size() -> int:
	return _cache.size()

## The cheapest action list that takes `start` to a state with all of `goal`,
## using only actions whose bit is set in `avail`. Empty when the goal holds
## already or cannot be reached (check `reachable` to tell them apart).
func plan(goal: int, start: int, avail: int) -> PackedInt32Array:
	var key := (goal << 40) | ((avail & 0xFFFFF) << 20) | (start & 0xFFFFF)
	var got: Variant = _cache.get(key)
	if got != null:
		hits += 1
		return got
	searches += 1
	var p := search(goal, start, avail, Defs.ACTIONS)
	_cache[key] = p
	return p

func reachable(goal: int, start: int, avail: int) -> bool:
	return (start & goal) == goal or not plan(goal, start, avail).is_empty()

## Uniform-cost search. `actions` rows are [name, pre, add, del, cost].
static func search(goal: int, start: int, avail: int, actions: Array) -> PackedInt32Array:
	if (start & goal) == goal: return PackedInt32Array()
	# Open list as parallel arrays; the frontier stays tiny (tens of states).
	var states := PackedInt64Array([start])
	var costs := PackedInt32Array([0])
	var depth := PackedInt32Array([0])
	var parent := PackedInt32Array([-1])
	var via := PackedInt32Array([-1])
	var closed := PackedByteArray([0])
	var best: Dictionary = {start: 0}
	while true:
		# The cheapest open node.
		var pick := -1
		for i in states.size():
			if closed[i] == 0 and (pick < 0 or costs[i] < costs[pick]): pick = i
		if pick < 0 or states.size() > MAX_NODES: return PackedInt32Array()
		closed[pick] = 1
		var s := states[pick]
		if (s & goal) == goal:
			var out := PackedInt32Array()
			var at := pick
			while via[at] >= 0:
				out.append(via[at])
				at = parent[at]
			out.reverse()
			return out
		if depth[pick] >= MAX_DEPTH: continue
		for a in actions.size():
			if (avail >> a) & 1 == 0: continue
			var row: Array = actions[a]
			var pre: int = row[1]
			if (s & pre) != pre: continue
			var n: int = (s & ~int(row[3])) | int(row[2])
			if n == s: continue
			var c: int = costs[pick] + int(row[4])
			if best.has(n) and int(best[n]) <= c: continue
			best[n] = c
			states.append(n)
			costs.append(c)
			depth.append(depth[pick] + 1)
			parent.append(pick)
			via.append(a)
			closed.append(0)
	return PackedInt32Array()
