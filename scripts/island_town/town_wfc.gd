extends RefCounted
## A small wave function collapse solver over a graph of slots, for the
## island town's buildings (scripts/island_town/med_architecture.gd). Plain
## data, no nodes: safe on a worker, and the same problem and seed always
## give the same answer.
##
## A problem is:
##   options   the number of options (at most 31), shared by every slot;
##   domains   PackedInt32Array, one bitmask a slot of the options it may take;
##   weights   one PackedFloat32Array a slot (a weight an option; 0 forbids);
##   edges     [a, b, relation] triples: slot a and slot b, read through
##             `relations[relation]`;
##   relations one PackedInt32Array a relation: [i] is the mask of options
##             slot b may take when slot a takes option i. The solver also
##             reads it backwards (b to a), so a table need not be symmetric.
##
## `solve` collapses the slot with the fewest options left (ties broken by
## the seed), drawing its option by weight, and propagates (AC-3) after each
## pick. A contradiction starts again from the given domains with the next
## seed, up to `tries` times; past that it gives up and says so, leaving the
## caller to fall back. A solved slot's answer is the option's index.

const MAX_OPTIONS := 31

## Solves the problem. Gives {ok, choice: PackedInt32Array (-1 where
## unsolved), tries (how many starts it took), picks (how many collapses)}.
static func solve(options: int, domains: PackedInt32Array, weights: Array,
		edges: Array, relations: Array, seed: int, tries: int = 6) -> Dictionary:
	assert(options <= MAX_OPTIONS)
	var n := domains.size()
	domains = domains.duplicate()
	for i in range(n):
		var w: PackedFloat32Array = weights[i]
		for o in range(options):
			if w[o] <= 0.0: domains[i] &= ~(1 << o)
	# Adjacency: per slot, a flat list of [other, relation, forward(1)/back(0)].
	var adj: Array[PackedInt32Array] = []
	adj.resize(n)
	for i in range(n): adj[i] = PackedInt32Array()
	for e in edges:
		adj[e[0]].append_array([e[1],e[2],1])
		adj[e[1]].append_array([e[0],e[2],0])
	# Backward tables: back[r][j] = mask of a's options allowing b = j.
	var back: Array[PackedInt32Array] = []
	for table: PackedInt32Array in relations:
		var t := PackedInt32Array()
		t.resize(options)
		for i in range(options):
			var m := table[i]
			for j in range(options):
				if m & (1 << j): t[j] |= 1 << i
		back.append(t)
	var picks := 0
	for attempt in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed,attempt])
		var dom := domains.duplicate()
		var ok := _propagate_all(dom,adj,relations,back,options)
		while ok:
			var best := -1
			var best_count := 99
			var best_tie := 0.0
			for i in range(n):
				var c := _count(dom[i])
				if c <= 1: continue
				var tie := rng.randf()
				if c < best_count or (c == best_count and tie < best_tie):
					best = i
					best_count = c
					best_tie = tie
			if best < 0: break
			dom[best] = 1 << _draw(dom[best],weights[best],rng,options)
			picks += 1
			ok = _propagate(dom,adj,relations,back,options,[best])
		if ok:
			var choice := PackedInt32Array()
			choice.resize(n)
			for i in range(n): choice[i] = _first(dom[i])
			return {"ok":true,"choice":choice,"tries":attempt+1,"picks":picks}
	var none := PackedInt32Array()
	none.resize(n)
	none.fill(-1)
	return {"ok":false,"choice":none,"tries":tries,"picks":picks}

## `solve` for wide problems (a harbour's thousands of sea cells): the same
## propagation, but the slots collapse in the given `order` (say outward
## from the shore) instead of by the fewest options left, so a pick costs
## no scan of every slot. Gives the same shape as `solve`.
static func solve_ordered(options: int, domains: PackedInt32Array, weights: Array,
		edges: Array, relations: Array, order: PackedInt32Array, seed: int, tries: int = 6) -> Dictionary:
	assert(options <= MAX_OPTIONS)
	var n := domains.size()
	domains = domains.duplicate()
	for i in range(n):
		var w: PackedFloat32Array = weights[i]
		for o in range(options):
			if w[o] <= 0.0: domains[i] &= ~(1 << o)
	var adj: Array[PackedInt32Array] = []
	adj.resize(n)
	for i in range(n): adj[i] = PackedInt32Array()
	for e in edges:
		adj[e[0]].append_array([e[1],e[2],1])
		adj[e[1]].append_array([e[0],e[2],0])
	var back: Array[PackedInt32Array] = []
	for table: PackedInt32Array in relations:
		var t := PackedInt32Array()
		t.resize(options)
		for i in range(options):
			var m := table[i]
			for j in range(options):
				if m & (1 << j): t[j] |= 1 << i
		back.append(t)
	var picks := 0
	for attempt in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed,attempt])
		var dom := domains.duplicate()
		var ok := _propagate_all(dom,adj,relations,back,options)
		var k := 0
		while ok and k < order.size():
			var i := order[k]
			k += 1
			if _count(dom[i]) <= 1: continue
			dom[i] = 1 << _draw(dom[i],weights[i],rng,options)
			picks += 1
			ok = _propagate(dom,adj,relations,back,options,[i])
		if ok:
			var choice := PackedInt32Array()
			choice.resize(n)
			for i in range(n): choice[i] = _first(dom[i])
			return {"ok":true,"choice":choice,"tries":attempt+1,"picks":picks}
	var none := PackedInt32Array()
	none.resize(n)
	none.fill(-1)
	return {"ok":false,"choice":none,"tries":tries,"picks":picks}

## Every slot's domain trimmed against its neighbours' before any pick.
static func _propagate_all(dom: PackedInt32Array, adj: Array, rel: Array, back: Array, options: int) -> bool:
	var all := []
	for i in range(dom.size()):
		if dom[i] == 0: return false
		all.append(i)
	return _propagate(dom,adj,rel,back,options,all)

static func _propagate(dom: PackedInt32Array, adj: Array, rel: Array, back: Array, options: int, queue: Array) -> bool:
	var head := 0
	while head < queue.size():
		var a: int = queue[head]
		head += 1
		var links: PackedInt32Array = adj[a]
		var k := 0
		while k < links.size():
			var b := links[k]
			var table: PackedInt32Array = rel[links[k+1]] if links[k+2] == 1 else back[links[k+1]]
			k += 3
			var allowed := 0
			var m := dom[a]
			var i := 0
			while m != 0 and i < options:
				if m & 1: allowed |= table[i]
				m >>= 1
				i += 1
			var trimmed := dom[b] & allowed
			if trimmed != dom[b]:
				if trimmed == 0: return false
				dom[b] = trimmed
				queue.append(b)
	return true

static func _draw(mask: int, w: PackedFloat32Array, rng: RandomNumberGenerator, options: int) -> int:
	var total := 0.0
	for i in range(options):
		if mask & (1 << i): total += maxf(w[i],0.0001)
	var at := rng.randf()*total
	var last := -1
	for i in range(options):
		if mask & (1 << i):
			last = i
			at -= maxf(w[i],0.0001)
			if at <= 0.0: return i
	return last

static func _count(m: int) -> int:
	var c := 0
	while m != 0:
		m &= m-1
		c += 1
	return c

static func _first(m: int) -> int:
	if m == 0: return -1
	var i := 0
	while (m & 1) == 0:
		m >>= 1
		i += 1
	return i
