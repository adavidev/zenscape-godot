extends SceneTree
## suite: slow
## The island city's villagers (scripts/city/villagers/): the GOAP planner
## finds the cheap chain and shares plans through its cache; on a starter
## town they find homes, work, eat, light the lamps at dusk (out at dawn),
## pair up, have children and grow the town; a hurt villager puts health
## first; and a big town steps inside the per-step budget.

const IslandMap = preload("res://scripts/city/island_map.gd")
const CitySim = preload("res://scripts/city/city_sim.gd")
const Villagers = preload("res://scripts/city/villagers/villagers.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")
const Goap = preload("res://scripts/city/villagers/goap.gd")

## Average ms a step for up to BIG villagers (a 60 fps frame has ~16), at x1
## and x4 speed.
const BIG := 2000
const STEP_BUDGET_MS := 4.0
const STEP_BUDGET_X4_MS := 8.0
const DT1 := 1.0 / 60.0 / 10.0
## A frame at x4 speed with a 10 s day.
const DT := 4.0 / 60.0 / 10.0

var failures := 0

func _initialize() -> void:
	_planner()
	var t := _town()
	_life(t)
	_health_first(t)
	_big()
	print("Villager checks: ", failures, " failures")
	quit(1 if failures else 0)

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)
	else:
		print("ok: ", what)

func _planner() -> void:
	var g := Goap.new()
	var all := (1 << Defs.ACTIONS.size()) - 1
	var start := Defs.HAS_HOME | Defs.AT_WORK
	var p := g.plan(Defs.HEALTHY, start, all)
	var names := []
	for a in p: names.append(Defs.ACTIONS[a][0])
	check(names.slice(-2) == ["sleep", "recover"] and "go_home" in names and names.size() == 4, "Health plan from work eats, goes home, sleeps, recovers (%s)" % [names])
	var p2 := g.plan(Defs.HEALTHY, start, all)
	check(p2 == p and g.hits == 1 and g.searches == 1, "A second villager in the same spot gets the cached plan")
	var lamp := g.plan(Defs.LAMP_LIT, Defs.HAS_HOME | Defs.AT_HOME, all)
	names = []
	for a in lamp: names.append(Defs.ACTIONS[a][0])
	check(names == ["take_fuel_home", "go_lamp", "light_lamp"], "A lamplighter takes oil from home, walks to the lamp, lights it (%s)" % [names])
	var no_home := all & ~(1 << Defs.FIND_HOME)
	check(g.plan(Defs.HEALTHY, 0, no_home).is_empty(), "No plan to recover at home when there is no home to find")

func _town() -> Dictionary:
	var map: RefCounted = IslandMap.load_file("res://assets/islands/caldera/island.json")
	if map == null: map = IslandMap.load_file()
	var sim: RefCounted = CitySim.new(map)
	var order := ["house", "farm", "house", "fishery", "house", "farm", "woodcutter", "house", "farm", "olive_grove", "press", "market", "house", "chapel", "quarry"]
	sim.goods.wood = 4000.0
	sim.goods.stone = 4000.0
	sim.goods.coin = 1000.0
	sim.goods.food = 200.0
	# A compact town: the plots nearest the middle one.
	var plots: Array = map.plots.duplicate()
	var mid: Dictionary = plots[plots.size() / 2]
	var at := Vector2(mid.rect.x, mid.rect.y)
	plots.sort_custom(func(a, b): return Vector2(a.rect.x, a.rect.y).distance_squared_to(at) < Vector2(b.rect.x, b.rect.y).distance_squared_to(at))
	var i := 0
	for p: Dictionary in plots:
		for tries in order.size():
			var k: String = order[(i + tries) % order.size()]
			if not sim.place(k, Vector2i(int(p.rect.x), int(p.rect.y))).is_empty():
				i += 1
				break
		if i >= 60: break
	var v: RefCounted = Villagers.new(sim, 7)
	sim.villagers = v
	v.populate(CitySim.new(map).people)
	return {"map": map, "sim": sim, "v": v}

func _life(t: Dictionary) -> void:
	var sim: RefCounted = t.sim
	var v: RefCounted = t.v
	print("town: %d buildings, %d homes, %d road nodes, %d lamps (own %s)" % [sim.buildings.size(), sim.housing(), v.graph.size(), v.lamp_node.size(), v.own_lamps])
	check(v.graph.size() > 0 and v.lamp_node.size() > 0, "The town has roads to walk and lamps to light")
	var start: int = v.count
	var lit_dusk := 0
	var lit_noon := -1
	var worked := 0
	var housed_day1 := 0
	var steps := int(30.0 / DT)
	for s in steps:
		sim.step(DT)
		var h := Defs.hour(sim.day)
		if absf(h - 0.85) < DT * 0.5: lit_dusk = maxi(lit_dusk, v.lamps_lit)
		if absf(h - 0.5) < DT * 0.5 and sim.day > 1.0: lit_noon = maxi(lit_noon, v.lamps_lit)
		if v.present.size() > 0: worked += 1
		if absf(sim.day - 1.0) < DT * 0.5: housed_day1 = v.count - v.homeless()
	print("after 30 days: %d villagers (%d adults, %d children), %d families, %d births, %d deaths, %d settlers, %d left; %d homeless; food %d; plans searched %d, cached %d, hit %d; fields %d; thinks %d" % [
		v.count, v.adults(), v.children(), v.families(), v.births, v.deaths, v.settlers, v.leavers, v.homeless(), int(sim.goods.food),
		v.planner.searches, v.planner.cache_size(), v.planner.hits, v.graph.fields_built, v.thinks])
	check(housed_day1 >= mini(start, sim.housing()) - 1, "Settlers move into houses on the first day (%d of %d)" % [housed_day1, start])
	check(worked > steps / 10, "Villagers go to work (crews on %d of %d steps)" % [worked, steps])
	var want := mini(v.lamp_node.size() / 4, v.adults())
	check(lit_dusk >= want, "Lamps are lit by bedtime (%d of %d, wanted %d)" % [lit_dusk, v.lamp_node.size(), want])
	check(lit_noon == 0, "Lamps are out by day (%d lit at noon)" % lit_noon)
	check(v.families() > 0 and v.births > 0, "Villagers pair up and have children (%d families, %d births)" % [v.families(), v.births])
	check(v.count > start, "The town grows (%d -> %d)" % [start, v.count])
	check(sim.people == v.adults(), "The sim's people are the villagers' adults")
	var hit := float(v.planner.hits) / maxf(v.planner.hits + v.planner.searches, 1.0)
	check(hit > 0.75, "Plans are shared: %d searches for %d plans asked (%.0f%% from the cache)" % [v.planner.searches, v.planner.hits + v.planner.searches, hit * 100.0])

func _health_first(t: Dictionary) -> void:
	var sim: RefCounted = t.sim
	var v: RefCounted = t.v
	# Noon on a workday: someone at work gets hurt.
	while Defs.hour(sim.day) < 0.45 or Defs.hour(sim.day) > 0.5: sim.step(DT)
	var who := -1
	for i in v.alive.size():
		if v.alive[i] != 0 and v.home[i] != 0 and v.age[i] >= Defs.ADULT_AGE and v.health[i] > 0.5:
			who = i
			break
	check(who >= 0, "Someone to hurt")
	if who < 0: return
	v.health[who] = 0.3
	var saw_recover := false
	for s in int(1.5 / DT):
		sim.step(DT)
		if v.alive[who] == 0: break
		if v.goal[who] == Defs.G_HEALTH and v.act[who] == Defs.RECOVER: saw_recover = true
	check(saw_recover, "A hurt villager goes home and recovers (doing %s)" % v.doing(who))
	check(v.alive[who] != 0 and v.health[who] > 0.5, "...and mends (health %.2f)" % (v.health[who] if v.alive[who] != 0 else 0.0))

func _big() -> void:
	var t := _town()
	var sim: RefCounted = t.sim
	var v: RefCounted = t.v
	# A big town: houses on every plot that takes one, then BIG villagers.
	sim.goods.food = 1e6
	for p: Dictionary in t.map.plots:
		sim.place("house", Vector2i(int(p.rect.x), int(p.rect.y)))
	# ...and along every road where one fits, till there are homes for BIG.
	var g: RefCounted = v.graph
	for k in g.size():
		if sim.housing() >= BIG: break
		var c: Vector2i = g.cell_of(k)
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-2, 0), Vector2i(0, 1), Vector2i(0, -2)]:
			if not sim.place("house", c + o).is_empty(): break
	for k in mini(BIG, sim.housing()) - v.count: v._spawn(randf_range(8.0, 40.0), 0, v._landing(), 0)
	for s in 400: sim.step(DT)     # settle in (and build the first fields)
	var n := 150
	var t0 := Time.get_ticks_usec()
	for s in n: sim.step(DT)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	t0 = Time.get_ticks_usec()
	for s in n: sim.step(DT1)
	var ms1 := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("big town: %d villagers, %d homes, %.2f ms a step at x1, %.2f at x4, %d outdoors, %d plans cached, %d fields" % [v.count, sim.housing(), ms1, ms, v.outdoors(), v.planner.cache_size(), v.graph.fields_built])
	check(ms1 < STEP_BUDGET_MS, "%d villagers step in %.2f ms at x1 (budget %.1f)" % [v.count, ms1, STEP_BUDGET_MS])
	check(ms < STEP_BUDGET_X4_MS, "...and %.2f ms at x4 (budget %.1f)" % [ms, STEP_BUDGET_X4_MS])
