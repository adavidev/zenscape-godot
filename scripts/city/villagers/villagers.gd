extends RefCounted
## The island city's villagers: each one a person with needs, a home, a job,
## a partner and children, walking the city's roads and choosing what to do
## next with GOAP (goap.gd) over the actions and goals in villager_defs.gd.
##
## Hooked on the city sim (`sim.villagers = this`), they replace its counted
## population: the sim's people are the adults here, food is eaten meal by
## meal from the town's store, a building's crew is whoever is at work there
## now, and the town grows by births and settlers into spare homes.
##
## Cheap per head, so the town can grow large:
##  - Data is struct-of-arrays (packed arrays indexed by villager slot).
##  - Plans come from one shared cache: villagers in the same situation share
##    a plan, so almost every think is a dictionary lookup.
##  - Thinking is budgeted (THINK_BUDGET a step); the rest queue.
##  - Walking reads shared distance fields (walk_graph.gd), FIELD_BUDGET new
##    ones a step; a step of walking is a few array reads.
##  - Needs are brought up to date for 1 in NEED_STRIDE villagers a step.
##
## Health comes first: a hurt villager drops what they're doing, goes home,
## eats, sleeps and recovers. Hunger, exhaustion and dark streets at night
## hurt them. At dusk adults fetch oil (wood if there is none) and light the
## street lamps; lamps go out at dawn.
##
## Lamps are the street lane's `sim.lamps` ({id, cell, pos, street, side,
## lit}, lit through `sim.set_lamp`) when it has any; otherwise this module
## spaces its own along the roads (`own_lamps`). No scene, renderer or input
## dependencies; deterministic for a seed and the same steps.

const Defs = preload("res://scripts/city/villagers/villager_defs.gd")
const Goap = preload("res://scripts/city/villagers/goap.gd")
const WalkGraph = preload("res://scripts/city/villagers/walk_graph.gd")
const Fields = preload("res://scripts/city/villagers/fields.gd")
const Types = preload("res://scripts/city/building_types.gd")
const CitySim = preload("res://scripts/city/city_sim.gd")
const Hours = preload("res://scripts/city/building_hours.gd")

signal born(i: int)
signal died(i: int, why: String)

var sim: RefCounted
var map: RefCounted
var graph: RefCounted
var planner: RefCounted
var rng := RandomNumberGenerator.new()

## --- Per villager (slot) -------------------------------------------------
var alive := PackedByteArray()
var age := PackedFloat32Array()
var lifespan := PackedFloat32Array()
var hunger := PackedFloat32Array()
var energy := PackedFloat32Array()
var health := PackedFloat32Array()
var social := PackedFloat32Array()
var home := PackedInt32Array()          # building id, 0 none
var job := PackedInt32Array()           # building id, 0 none
var partner := PackedInt32Array()       # slot, -1 none
var family := PackedInt32Array()        # family id (0 single)
var kids := PackedInt32Array()
var child_cd := PackedFloat32Array()
var homeless_t := PackedFloat32Array()
var node := PackedInt32Array()          # road node they stand on / last left
var next := PackedInt32Array()          # road node they walk to, -1 standing
var prog := PackedFloat32Array()        # 0..1 along node -> next
var edge := PackedFloat32Array()        # cost of the node -> next link
var inside := PackedInt32Array()        # building id they are in, 0 outdoors
var loc := PackedInt32Array()           # AT_* fact bits
var carry := PackedInt32Array()         # HAS_FUEL
var fuel := PackedInt32Array()          # lamps the carried fuel still lights
var goal := PackedInt32Array()
var plans: Array = []                   # PackedInt32Array per slot (shared, read-only)
var step_i := PackedInt32Array()
var act := PackedInt32Array()           # running action id, -1 none
var act_t := PackedFloat32Array()       # days left of a timed action
var target := PackedInt32Array()        # node a GO action walks to
var target_ref := PackedInt32Array()    # lamp index / building id it serves
var recheck := PackedFloat32Array()
var blocked := PackedInt32Array()       # goal that just failed
var blocked_until := PackedFloat32Array()
var queued := PackedByteArray()
var task: Array = []                    # the field task held (fields.gd claim), {} none

var count := 0                          # live villagers
var _free: Array[int] = []
var _think: PackedInt32Array = PackedInt32Array()
var _think_head := 0
var _occupants: Dictionary = {}         # house id -> residents
var _workers: Dictionary = {}           # building id -> assigned
var present: Dictionary = {}            # building id -> at work now
var _at_square: Dictionary = {}         # square node -> slots chatting or courting there
var _next_family := 1
var _jobs_dirty := true
var _graph_dirty := false
var _graph_ms := 0
## ms between walk-graph rebuilds: longer while buildings are coming down (a
## raid ploughing through the town), so a run of them costs one rebuild.
var _graph_wait := 400
var _watched := false
var _need_slice := 0
var _need_acc := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _settler_t := 0.0
var _last_hour := -1.0
var _fields_left := 0
var _fed_share := 1.0
var births := 0
var deaths := 0
var settlers := 0
var leavers := 0
var thinks := 0
## Farm fields and fences (fields.gd), also sim meta "fields" for the view.
var fields: RefCounted
var _field_work: Dictionary = {}        # farm id -> it has field work now
var _graph_layout := -1                 # fields.layout_version the graph was built on
var _field_plan_t := 0.0
## Harbour building id -> it has harbour work now (sim meta "harbours").
var _harbour_work: Dictionary = {}
## The town council (town_planner.gd), when hooked: plans and starts builds.
var council: RefCounted = null

## War (scripts/city/danger.gd, sim meta "danger"): who fled from where.
var fled_from: Dictionary = {}          # slot -> Vector3 they ran from
var flees := 0
var returns := 0
var _war_cursor := 0
var _leaving: Dictionary = {}           # slot -> going home soon (RETURN_SPREAD)
var _refuge_graph := -1
var war_usec := 0                       # time in _war, for the log
var war_steps := 0
var _refuges: Dictionary = {}           # walk island -> [node], this look

## --- Lamps ---------------------------------------------------------------
## Index k: road node, claim (slot + 1), lit; `lamp_ids[k]` is sim.lamps' id
## (or -1 for our own). `node_lamp[node]` is the lamp lighting that node, -1.
var lamp_node := PackedInt32Array()
var lamp_claim := PackedInt32Array()
var lamp_lit := PackedByteArray()
var lamp_ids := PackedInt32Array()
var node_lamp := PackedInt32Array()
var own_lamps := false
var lamps_lit := 0
var _lamp_sig := ""
## Fallback lamp posts when the street lane has none: world feet.
var own_lamp_pos: Array[Vector3] = []

func _init(city: RefCounted, seed := 0) -> void:
	sim = city
	map = city.map
	rng.seed = hash([seed, map.seed, "villagers"])
	planner = Goap.new()
	graph = WalkGraph.new(city)
	graph.cache_limit = Defs.FIELD_CACHE
	fields = Fields.new(city)
	graph.fields = fields
	_graph_layout = fields.layout_version
	sim.set_meta("fields", fields)
	sim.placed.connect(_on_change)
	sim.removed.connect(_on_change)
	# A site finished a stage: builders move on, a finished house takes people.
	if sim.has_signal("staged"): sim.staged.connect(func(_b: Dictionary) -> void:
		_jobs_dirty = true
		_cap_dirty = true)
	if sim.has_signal("lamps_changed"): sim.lamps_changed.connect(_on_lamps_changed)
	_refresh_lamps()

## Settlers for the sim's starting people (homeless till they find a house).
func populate(n: int) -> void:
	for k in n:
		_spawn(rng.randf_range(Defs.START_AGE_MIN, Defs.START_AGE_MAX), 0, _landing(), 0)

## --- Queries -------------------------------------------------------------

func adults() -> int:
	var n := 0
	for i in alive.size():
		if alive[i] != 0 and age[i] >= Defs.ADULT_AGE: n += 1
	return n

func children() -> int:
	return count - adults()

func families() -> int:
	var seen := {}
	for i in alive.size():
		if alive[i] != 0 and family[i] > 0: seen[family[i]] = true
	return seen.size()

func homeless() -> int:
	var n := 0
	for i in alive.size():
		if alive[i] != 0 and home[i] == 0: n += 1
	return n

func outdoors() -> int:
	var n := 0
	for i in alive.size():
		if alive[i] != 0 and inside[i] == 0: n += 1
	return n

## Share of villagers not going hungry, for the sim's happiness.
func fed_share() -> float:
	return _fed_share

func residents(house: int) -> int:
	return int(_occupants.get(house, 0))

## Rooms left in a house.
func room(house: int) -> int:
	return int(_cap.get(house, 0)) - int(_occupants.get(house, 0))

## People each house holds (sim.residents_of), kept up to date on changes.
var _cap: Dictionary = {}
var _cap_dirty := true

func _refresh_cap() -> void:
	_cap_dirty = false
	_cap.clear()
	for b: Dictionary in sim.buildings.values():
		var n: int = sim.residents_of(b)
		if n > 0: _cap[int(b.id)] = n

## World position of villager `i` (feet), or null indoors.
func position_of(i: int) -> Variant:
	if alive[i] == 0 or inside[i] != 0 or node[i] < 0: return null
	var a: Vector3 = map.world_at(graph.cell_of(node[i]))
	# Out on the works: from the shore along what stands to the piece.
	if act[i] == Defs.HARBOURWORK and not (task[i] as Dictionary).is_empty():
		var t: Dictionary = task[i]
		var u := clampf((1.0 - act_t[i] / maxf(float(t.days), 0.001)) * 4.0, 0.0, 1.0)
		var to: Vector3 = t.pos
		var mid := Vector3(a.x, maxf(a.y, to.y), a.z)
		return mid.lerp(to, u) if u > 0.0 else a
	if next[i] < 0: return a
	var b: Vector3 = map.world_at(graph.cell_of(next[i]))
	return a.lerp(b, prog[i])

## One adult in LAMPLIGHTERS lights the lamps at dusk; the rest have evenings.
func lamplighter(i: int) -> bool:
	return i % Defs.LAMPLIGHTERS == 0

func doing(i: int) -> String:
	if alive[i] == 0: return "gone"
	if act[i] < 0: return "thinking"
	return String(Defs.ACTIONS[act[i]][0])

## --- The step ---------------------------------------------------------------

## Advances everyone `days` (the sim calls this from its step, after `day`).
func step(days: float) -> void:
	if days <= 0.0: return
	var t0 := Time.get_ticks_msec()
	if not _watched: _watch_streets()
	if _graph_dirty and (t0 - _graph_ms > _graph_wait or count < 50):
		_rebuild_graph()
	var day: float = sim.day
	_clock(day)
	_needs(days, day)
	_fields_left = Defs.FIELD_BUDGET
	present.clear()
	var night := Defs.is_night(day)
	_world_cache()
	_war(day)
	var speed := Defs.WALK_CELLS_PER_DAY * days * float(WalkGraph.STRAIGHT)
	for i in alive.size():
		if alive[i] == 0: continue
		var a := act[i]
		if a < 0:
			if queued[i] == 0 and day >= recheck[i]: _queue(i)
			continue
		if Defs.is_go(a):
			_walk(i, speed * (Defs.CHILD_SLOW if age[i] < Defs.ADULT_AGE else 1.0) * (Defs.FLEE_RUN if a == Defs.FLEE else 1.0), night, days)
		else:
			_tick_action(i, a, days, day)
		if act[i] >= 0 and day >= recheck[i] and queued[i] == 0:
			recheck[i] = day + Defs.RECHECK
			if _urgent(i, day, night): _queue(i)
	_think_some(day)
	_tend_fields(day)
	if council != null: council.step(day)
	_life(days, day)
	if _jobs_dirty: _assign_jobs()
	_crews()
	sim.people = adults()

## Dawn puts the lamps out; claims clear for the next dusk.
func _clock(day: float) -> void:
	var h := Defs.hour(day)
	if _last_hour >= 0.0 and _last_hour < Defs.DAWN and h >= Defs.DAWN:
		for k in lamp_node.size():
			lamp_claim[k] = 0
			if lamp_lit[k] != 0: _set_lit(k, false)
	_last_hour = h

## Hunger, tiredness, loneliness and health, for one slice of villagers.
func _needs(days: float, day: float) -> void:
	var stride := Defs.NEED_STRIDE
	for s in stride: _need_acc[s] += days
	var s0 := _need_slice
	var dt := _need_acc[s0]
	_need_acc[s0] = 0.0
	_need_slice = (s0 + 1) % stride
	var night := Defs.is_night(day)
	var hungry := 0
	var seen := 0
	for i in range(s0, alive.size(), stride):
		if alive[i] == 0: continue
		seen += 1
		hunger[i] = minf(hunger[i] + Defs.HUNGER_RATE * dt, 1.0)
		var a := act[i]
		if a != Defs.SLEEP and a != Defs.SLEEP_ROUGH:
			energy[i] = maxf(energy[i] - Defs.ENERGY_DRAIN * dt, 0.0)
		social[i] = maxf(social[i] - Defs.SOCIAL_DRAIN * dt, 0.0)
		var hurt := 0.0
		if hunger[i] >= Defs.STARVE_AT: hurt += Defs.STARVE_HURT
		if energy[i] <= Defs.EXHAUST_AT: hurt += Defs.EXHAUST_HURT
		if night and inside[i] == 0 and node[i] >= 0 and _dark(node[i]): hurt += Defs.DARK_HURT
		if hurt > 0.0: health[i] = maxf(health[i] - hurt * dt, 0.0)
		elif hunger[i] < 0.5 and energy[i] > 0.4: health[i] = minf(health[i] + Defs.MEND * dt, 1.0)
		if hunger[i] >= 0.8: hungry += 1
		var was := age[i]
		age[i] += dt
		if was < Defs.ADULT_AGE and age[i] >= Defs.ADULT_AGE: _jobs_dirty = true
		if child_cd[i] > 0.0: child_cd[i] -= dt
		if home[i] == 0 and age[i] >= Defs.ADULT_AGE: homeless_t[i] += dt
		else: homeless_t[i] = 0.0
	if seen > 0: _fed_share = lerpf(_fed_share, 1.0 - float(hungry) / seen, 0.25)

func _dark(n: int) -> bool:
	var k := node_lamp[n] if n < node_lamp.size() else -1
	return k < 0 or lamp_lit[k] == 0

## --- Walking -------------------------------------------------------------

func _walk(i: int, speed: float, night: bool, days: float) -> void:
	var t := target[i]
	if t < 0:
		_fail(i)
		return
	var budget := speed
	# Mid-step: no field needed.
	if next[i] >= 0:
		var need := (1.0 - prog[i]) * edge[i]
		if budget < need:
			prog[i] += budget / edge[i]
			return
		budget -= need
		node[i] = next[i]
		next[i] = -1
		prog[i] = 0.0
	if act[i] == Defs.GO_FIELD:
		_walk_field(i, budget)
		return
	# In a field: out through its gate to the roads first.
	while graph.is_field(node[i]):
		var nx := _field_exit(node[i])
		if nx < 0:
			_fail(i)
			return
		next[i] = nx
		edge[i] = float(WalkGraph.FIELD_STEP)
		if budget < edge[i]:
			prog[i] = budget / edge[i]
			return
		budget -= edge[i]
		node[i] = nx
		next[i] = -1
		prog[i] = 0.0
	if node[i] == t:
		_arrive(i)
		return
	var f: PackedInt32Array = graph.field(t, false)
	if f.is_empty():
		if _fields_left <= 0: return    # wait for a field next step
		_fields_left -= 1
		f = graph.field(t)
	while budget > 0.0:
		var r := f[node[i]] if node[i] < f.size() else WalkGraph.NO_ROUTE
		if r < 0:
			if r == WalkGraph.ARRIVED: _arrive(i)
			else: _fail(i)
			return
		next[i] = r >> WalkGraph.ROUTE_SHIFT
		edge[i] = float(r & WalkGraph.ROUTE_COST)
		if budget < edge[i]:
			prog[i] = budget / edge[i]
			return
		budget -= edge[i]
		node[i] = next[i]
		next[i] = -1
		prog[i] = 0.0
	if node[i] == t: _arrive(i)

## Out to a field task: by the roads to the road outside the field's gate
## (one route field for the whole field, shared by its crew), in at the
## gate, then straight across the open field to the cell, a row and a
## furrow at a time.
func _walk_field(i: int, budget: float) -> void:
	var t: Dictionary = task[i]
	if t.is_empty():
		_fail(i)
		return
	var fid: int = t.field
	var gate_in: int = graph.node_at(t.gate)
	var out: int = graph.gate_out(gate_in) if gate_in >= 0 and graph.is_field(gate_in) else -1
	if out < 0:
		_fail(i)
		return
	while budget > 0.0:
		if node[i] == target[i]:
			_arrive(i)
			return
		var nxt := -1
		var cost: int = WalkGraph.FIELD_STEP
		if graph.is_field(node[i]):
			if graph.field_id[node[i] - graph.field_from] == fid:
				var f: Dictionary = fields.fields.get(fid, {})
				var s: Vector2i = fields.step(f, graph.cell_of(node[i]), t.cell) if not f.is_empty() else Vector2i(-1, -1)
				nxt = graph.node_at(s) if s.x >= 0 else -1
			else:
				nxt = _field_exit(node[i])
		elif node[i] == out:
			nxt = gate_in
		else:
			var f: PackedInt32Array = graph.field(out, false)
			if f.is_empty():
				if _fields_left <= 0: return
				_fields_left -= 1
				f = graph.field(out)
			var r := f[node[i]] if node[i] < f.size() else WalkGraph.NO_ROUTE
			if r >= 0:
				nxt = r >> WalkGraph.ROUTE_SHIFT
				cost = r & WalkGraph.ROUTE_COST
		if nxt < 0:
			_fail(i)
			return
		next[i] = nxt
		edge[i] = float(cost)
		if budget < edge[i]:
			prog[i] = budget / edge[i]
			return
		budget -= edge[i]
		node[i] = nxt
		next[i] = -1
		prog[i] = 0.0
	if node[i] == target[i]: _arrive(i)

## The next node out of the field from field node `n`: across to the gate,
## then through it to the road. -1 if lost.
func _field_exit(n: int) -> int:
	var fid: int = graph.field_id[n - graph.field_from]
	var f: Dictionary = fields.fields.get(fid, {})
	if f.is_empty(): return -1
	var here: Vector2i = graph.cell_of(n)
	var gate: Vector2i = fields.gate_cell(f)
	if here == gate: return graph.gate_out(n)
	var s: Vector2i = fields.step(f, here, gate)
	return graph.node_at(s) if s.x >= 0 else -1

func _arrive(i: int) -> void:
	next[i] = -1
	prog[i] = 0.0
	var a := act[i]
	if a == Defs.FLEE:
		# Clear of the fighting: they wait it out here.
		loc[i] = 0
		act[i] = Defs.SHELTER
		act_t[i] = float(sim.day) + Defs.SHELTER_MIN
		return
	var bit := 0
	match a:
		Defs.GO_HOME:
			bit = Defs.AT_HOME
			inside[i] = home[i]
		Defs.GO_WORK:
			bit = Defs.AT_WORK
			inside[i] = job[i]
		Defs.GO_FUEL:
			bit = Defs.AT_FUEL
			inside[i] = target_ref[i]
		Defs.GO_LAMP: bit = Defs.AT_LAMP
		Defs.GO_SQUARE: bit = Defs.AT_SQUARE
		Defs.GO_DOCK: bit = Defs.AT_DOCK
		Defs.GO_FIELD: bit = Defs.AT_FIELD
		Defs.GO_HARBOUR: bit = Defs.AT_HARBOUR
	loc[i] = bit
	_advance(i)

## --- Actions -------------------------------------------------------------

## Starts plan step `step_i[i]`, or thinks again when the plan is done.
func _begin(i: int) -> void:
	var p: PackedInt32Array = plans[i]
	if step_i[i] >= p.size():
		act[i] = -1
		_queue(i)
		return
	var a := p[step_i[i]]
	act[i] = a
	act_t[i] = float(Defs.DURATION.get(a, 0.0))
	var day: float = sim.day
	match a:
		Defs.GO_HOME: _go(i, _door(home[i]), home[i])
		Defs.GO_WORK:
			# Setting off for work: take a lunch from the store, so hunger on a
			# long walk or a long shift doesn't send them back home to eat.
			if carry[i] & Defs.HAS_MEAL == 0 and _food_ok:
				sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
				sim.book("food", "meals", -Defs.MEAL_FOOD)
				carry[i] |= Defs.HAS_MEAL
			_go(i, _door(job[i]), job[i])
		Defs.GO_FUEL:
			var fb := _nearest_kind(i, ["press", "market"])
			_go(i, _door(fb), fb)
		Defs.GO_FIELD:
			var t: Dictionary = fields.claim(job[i], i, _cell(i), day)
			var n: int = graph.node_at(t.cell) if int(t.kind) != Fields.T_NONE else -1
			if n < 0:
				fields.release(i)
				_fail(i)
				return
			task[i] = t
			if carry[i] & Defs.HAS_MEAL == 0 and _food_ok:
				sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
				sim.book("food", "meals", -Defs.MEAL_FOOD)
				carry[i] |= Defs.HAS_MEAL
			_go(i, n, job[i])
		Defs.FIELDWORK:
			var t: Dictionary = task[i]
			if t.is_empty() or not fields.still_open(t, day) or node[i] != graph.node_at(t.cell) or not Defs.is_workday(day):
				_fail(i)
				return
			if int(t.kind) == Fields.T_FENCE:
				var cost: Dictionary = fields.fence_cost(t.edge)
				for g: String in cost:
					if float(sim.goods.get(g, 0.0)) < float(cost[g]):
						_fail(i)
						return
				for g: String in cost:
					sim.goods[g] = float(sim.goods[g]) - float(cost[g])
					sim.book(g, "fences", -float(cost[g]))
			act_t[i] = fields.duration(t)
		Defs.GO_HARBOUR:
			var hb := _harbours()
			var t: Dictionary = hb.claim(job[i], i, _cell(i)) if hb != null else {}
			var n: int = _harbour_node(t) if not t.is_empty() else -1
			if n < 0:
				if hb != null: hb.release(i)
				_fail(i)
				return
			t["harbour_task"] = true
			task[i] = t
			if carry[i] & Defs.HAS_MEAL == 0 and _food_ok:
				sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
				sim.book("food", "meals", -Defs.MEAL_FOOD)
				carry[i] |= Defs.HAS_MEAL
			_go(i, n, job[i])
		Defs.HARBOURWORK:
			var hb := _harbours()
			var t: Dictionary = task[i]
			if hb == null or t.is_empty() or not t.has("harbour_task") or not hb.still_open(t) or not Defs.is_workday(day) or not hb.pay(t):
				_fail(i)
				return
			act_t[i] = float(t.days)
		Defs.GO_SQUARE: _go(i, _square(i), 0)
		Defs.GO_LAMP:
			var k := _claim_lamp(i)
			_go(i, lamp_node[k] if k >= 0 else -1, k)
		Defs.EAT_HOME, Defs.EAT_WORK:
			if float(sim.goods.get("food", 0.0)) < Defs.MEAL_FOOD:
				_fail(i)
				return
			sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
			sim.book("food", "meals", -Defs.MEAL_FOOD)
		Defs.SLEEP, Defs.SLEEP_ROUGH:
			var h := Defs.hour(day)
			if Defs.is_night(day):
				act_t[i] = (Defs.DAWN + 0.02 - h) if h < Defs.DAWN else (1.0 - h + Defs.DAWN + 0.02)
			else:
				var gain := Defs.SLEEP_GAIN * (Defs.ROUGH_SHARE if a == Defs.SLEEP_ROUGH else 1.0)
				act_t[i] = maxf((1.0 - energy[i]) / gain, 0.02)
		Defs.WORK:
			act_t[i] = minf(act_t[i], _shift(i).y - Defs.hour(day))
			if act_t[i] <= 0.0 or job[i] == 0:
				_fail(i)
				return
		Defs.TAKE_FUEL, Defs.TAKE_FUEL_HOME:
			if not _take_fuel():
				_fail(i)
				return
			carry[i] |= Defs.HAS_FUEL
			fuel[i] = Defs.FUEL_LAMPS
		Defs.LIGHT_LAMP:
			var k := target_ref[i]
			if k < 0 or k >= lamp_node.size() or node[i] != lamp_node[k]:
				_fail(i)
				return
		Defs.CHAT: _join_square(i)
		Defs.COURT:
			_join_square(i)
			if not _court(i): act_t[i] = 0.15     # wait at the square for someone
			else: act_t[i] = 0.0
		Defs.FIND_HOME:
			var hse := _free_house(1, i)
			if hse == 0:
				_fail(i)
				return
			_move_in(i, hse)
		Defs.MOVE_HOUSE:
			var members := _household(i)
			var hse := _free_house(members.size() + 1, i)
			if hse == 0:
				_fail(i)
				return
			for m: int in members: _move_in(m, hse)
		Defs.HAVE_CHILD:
			if room(home[i]) <= 0 or partner[i] < 0:
				_fail(i)
				return
		Defs.GO_DOCK:
			var dk := _dock_here(i)
			_go(i, _door(dk), dk)
		Defs.RIDE_HOME, Defs.RIDE_WORK:
			# Wait at this dock for a ship to the dock nearest home (or work).
			var fleet := _fleet()
			var want := home[i] if a == Defs.RIDE_HOME else job[i]
			var from := _dock_here(i)
			var to := _dock_by(want)
			if fleet == null or want == 0 or from == 0 or to == 0 or to == from or not fleet.book(i, from, to):
				_fail(i)
				return
			act_t[i] = Defs.RIDE_WAIT
			return
	if not Defs.is_go(a) and act_t[i] <= 0.0: _finish(i)

func _join_square(i: int) -> void:
	var n := node[i]
	var list: Array = _at_square.get(n, [])
	# Drop who has moved on, then join.
	var keep: Array = []
	for k: int in list:
		if k != i and alive[k] != 0 and node[k] == n and (act[k] == Defs.COURT or act[k] == Defs.CHAT): keep.append(k)
	keep.append(i)
	_at_square[n] = keep

func _go(i: int, to: int, ref: int) -> void:
	if to < 0 or (node[i] < 0 and inside[i] == 0):
		_fail(i)
		return
	# Nobody walks into the fighting.
	var dz := _danger()
	if dz != null and dz.any():
		var tw: Vector3 = map.world_at(graph.cell_of(to))
		if dz.hot(tw):
			# They wait it out where they are (a fail would think again at once,
			# into the next errand over there, a storm of re-plans).
			_shelter(i, tw)
			return
	target[i] = to
	target_ref[i] = ref
	if inside[i] != 0:
		var d := _door(inside[i])
		if d >= 0: node[i] = d
		inside[i] = 0
	loc[i] = 0
	next[i] = -1
	prog[i] = 0.0

func _tick_action(i: int, a: int, days: float, _day: float) -> void:
	if a == Defs.SHELTER:
		# Waiting out the fighting: food from the town's stores (carried out or
		# sent after them), a doze at night; _war lets them go when it's quiet.
		if hunger[i] >= Defs.RIDE_EAT_AT and float(sim.goods.get("food", 0.0)) >= Defs.MEAL_FOOD:
			sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
			hunger[i] = maxf(hunger[i] - Defs.MEAL_HUNGER, 0.0)
		if Defs.is_night(_day) or energy[i] < 0.25:
			energy[i] = minf(energy[i] + Defs.SLEEP_GAIN * Defs.ROUGH_SHARE * days, 1.0)
		return
	if a == Defs.RIDE_HOME or a == Defs.RIDE_WORK:
		# Aboard, the ship lands them (land); waiting, they give up in time.
		var fleet := _fleet()
		# Docks and ships keep stores: a hungry rider eats while they wait or fly.
		if hunger[i] >= Defs.RIDE_EAT_AT and float(sim.goods.get("food", 0.0)) >= Defs.MEAL_FOOD:
			sim.goods.food = float(sim.goods.food) - Defs.MEAL_FOOD
			sim.book("food", "meals", -Defs.MEAL_FOOD)
			hunger[i] = maxf(hunger[i] - Defs.MEAL_HUNGER, 0.0)
		if fleet != null and fleet.is_aboard(i): return
		act_t[i] -= days
		if act_t[i] <= 0.0 or fleet == null:
			if fleet != null: fleet.unbook(i)
			_fail(i)
		return
	match a:
		Defs.SLEEP: energy[i] = minf(energy[i] + Defs.SLEEP_GAIN * days, 1.0)
		Defs.SLEEP_ROUGH: energy[i] = minf(energy[i] + Defs.SLEEP_GAIN * Defs.ROUGH_SHARE * days, 1.0)
		Defs.RECOVER: health[i] = minf(health[i] + Defs.RECOVER_GAIN * days, 1.0)
		Defs.CHAT: social[i] = minf(social[i] + Defs.CHAT_GAIN * days, 1.0)
		Defs.WORK, Defs.FIELDWORK, Defs.HARBOURWORK:
			if job[i] == 0:
				_fail(i)
				return
			present[job[i]] = int(present.get(job[i], 0)) + 1
		Defs.COURT:
			if partner[i] >= 0: act_t[i] = 0.0
	act_t[i] -= days
	if act_t[i] <= 0.0:
		if a == Defs.COURT and partner[i] < 0:
			_fail(i)
			return
		_finish(i)

## A timed action ends: its lasting effect, then the next plan step.
func _finish(i: int) -> void:
	match act[i]:
		Defs.EAT_HOME, Defs.EAT_WORK: hunger[i] = maxf(hunger[i] - Defs.MEAL_HUNGER, 0.0)
		Defs.EAT_PACKED:
			hunger[i] = maxf(hunger[i] - Defs.MEAL_HUNGER, 0.0)
			carry[i] &= ~Defs.HAS_MEAL
		Defs.FIELDWORK:
			fields.complete(task[i], float(sim.day))
			task[i] = {}
			# Done here: the next task is somewhere else in the field.
			loc[i] &= ~Defs.AT_FIELD
		Defs.HARBOURWORK:
			var hb := _harbours()
			if hb != null: hb.complete(task[i])
			task[i] = {}
			loc[i] &= ~Defs.AT_HARBOUR
			# The next piece off the same stretch of shore: on with it, no walk.
			if hb != null and Defs.is_workday(float(sim.day)):
				var t: Dictionary = hb.claim(job[i], i, _cell(i))
				if not t.is_empty() and _harbour_node(t) == node[i]:
					t["harbour_task"] = true
					task[i] = t
					loc[i] |= Defs.AT_HARBOUR
				elif hb != null: hb.release(i)
		Defs.LIGHT_LAMP:
			var k := target_ref[i]
			fuel[i] -= 1
			if fuel[i] <= 0: carry[i] &= ~Defs.HAS_FUEL
			# This lamp is done: "at a lamp" means at one that wants lighting.
			loc[i] &= ~Defs.AT_LAMP
			if k >= 0 and k < lamp_node.size() and lamp_lit[k] == 0: _set_lit(k, true)
		Defs.HAVE_CHILD:
			var c := _spawn(0.0, home[i], _door(home[i]), family[i])
			if c >= 0:
				inside[c] = home[i]
				loc[c] = Defs.AT_HOME
				births += 1
				for p: int in [i, partner[i]]:
					if p >= 0:
						kids[p] += 1
						child_cd[p] = Defs.CHILD_COOLDOWN
	_advance(i)

func _advance(i: int) -> void:
	step_i[i] += 1
	_begin(i)

func _fail(i: int) -> void:
	_let_go_task(i)
	if act[i] == Defs.GO_LAMP and target_ref[i] >= 0 and target_ref[i] < lamp_claim.size():
		if lamp_claim[target_ref[i]] == i + 1: lamp_claim[target_ref[i]] = 0
	blocked[i] = goal[i]
	blocked_until[i] = float(sim.day) + 0.15
	act[i] = -1
	next[i] = -1
	prog[i] = 0.0
	_queue(i)

## --- Thinking ------------------------------------------------------------

func _queue(i: int) -> void:
	if queued[i] != 0: return
	queued[i] = 1
	_think.append(i)

func _think_some(day: float) -> void:
	var n := 0
	while _think_head < _think.size() and n < Defs.THINK_BUDGET:
		var i := _think[_think_head]
		_think_head += 1
		if alive[i] == 0: continue
		queued[i] = 0
		n += 1
		_think_one(i, day)
	if _think_head > 1024 and _think_head * 2 > _think.size():
		_think = _think.slice(_think_head)
		_think_head = 0

## Whether something now matters more than what villager `i` is doing: the
## cheap test a busy villager runs every RECHECK before a full think.
func _urgent(i: int, day: float, night: bool) -> bool:
	var g := goal[i]
	if act[i] == Defs.RIDE_HOME or act[i] == Defs.RIDE_WORK: return false
	if act[i] == Defs.FLEE or act[i] == Defs.SHELTER: return false
	if g == Defs.G_HEALTH: return false
	if health[i] < 0.5: return true
	if g == Defs.G_FOOD: return false
	if hunger[i] >= Defs.STARVE_AT: return true
	if night: return g != Defs.G_SLEEP
	if g == Defs.G_SLEEP: return false
	if hunger[i] > 0.55 or energy[i] < 0.25: return true
	if g == Defs.G_LAMP or g == Defs.G_HOME: return false
	var adult := age[i] >= Defs.ADULT_AGE
	if home[i] == 0 and _room_max > 0: return true
	if adult and _lamps_free > 0 and Defs.is_dusk(day) and lamplighter(i): return true
	if g == Defs.G_WORK: return false
	return adult and job[i] != 0 and _on_shift(i, day)

## Picks the best goal it can plan for; keeps a running plan for the same goal.
func _think_one(i: int, day: float) -> void:
	if act[i] == Defs.FLEE or act[i] == Defs.SHELTER: return
	thinks += 1
	recheck[i] = day + Defs.RECHECK
	var state := _facts(i, day)
	var avail := _avail(i, day)
	var scores := _scores(i, day)
	var best := Defs.G_IDLE
	var best_s := 0.0
	var best_plan := PackedInt32Array()
	# Highest score first among goals that have a plan; a handful at most.
	var tried := 0
	while tried < scores.size():
		var g := -1
		var gs := -1.0
		for k in scores.size():
			if scores[k] > gs:
				gs = scores[k]
				g = k
		if g < 0 or gs <= 0.0: break
		scores[g] = -1.0
		tried += 1
		var want: int = Defs.GOALS[g]
		if (state & want) == want: continue
		var p: PackedInt32Array = planner.plan(want, state, avail)
		if p.is_empty(): continue
		best = g
		best_s = gs
		best_plan = p
		break
	if act[i] >= 0:
		# Busy: switch only for a clearly better goal (health always wins).
		if best == goal[i] or best_plan.is_empty(): return
		if best_s < _score_of(i, goal[i], day) + 10.0: return
		_drop(i)
	goal[i] = best
	if best_plan.is_empty():
		best_plan = planner.plan(Defs.GOALS[Defs.G_IDLE], state, avail)
		goal[i] = Defs.G_IDLE
	if best_plan.is_empty():
		act[i] = -1
		recheck[i] = day + Defs.IDLE_RECHECK
		# Nothing to do: wait a little, then think again.
		plans[i] = PackedInt32Array([Defs.SLEEP_ROUGH]) if Defs.is_night(day) and home[i] == 0 else PackedInt32Array()
		if not (plans[i] as PackedInt32Array).is_empty():
			step_i[i] = 0
			_begin(i)
		return
	plans[i] = best_plan
	step_i[i] = 0
	_begin(i)

## Lets go of a running action (claims, waits) before a switch.
func _drop(i: int) -> void:
	_let_go_task(i)
	var a := act[i]
	if a == Defs.GO_LAMP and target_ref[i] >= 0 and target_ref[i] < lamp_claim.size():
		if lamp_claim[target_ref[i]] == i + 1: lamp_claim[target_ref[i]] = 0
	if Defs.is_go(a):
		# Stop on the nearer end of the step.
		if next[i] >= 0 and prog[i] > 0.5: node[i] = next[i]
		next[i] = -1
		prog[i] = 0.0
	act[i] = -1

## The facts a villager plans from.
func _facts(i: int, day: float) -> int:
	var s := loc[i] | carry[i]
	if hunger[i] < 0.35: s |= Defs.FED
	if energy[i] > 0.6 and not Defs.is_night(day): s |= Defs.RESTED
	if health[i] > 0.8: s |= Defs.HEALTHY
	if social[i] > 0.6: s |= Defs.SOCIAL
	# A home or job on another island is only "had" once there (ride_home/work).
	if home[i] != 0 and not _away(i, home[i]):
		s |= Defs.HAS_HOME
		if room(home[i]) > 0 and (partner[i] < 0 or home[partner[i]] == home[i]): s |= Defs.ROOM
	if job[i] != 0 and not _away(i, job[i]): s |= Defs.HAS_JOB
	if partner[i] >= 0: s |= Defs.PARTNERED
	return s

## The actions the world allows this villager now, one bit per action.
func _avail(i: int, day: float) -> int:
	var adult := age[i] >= Defs.ADULT_AGE
	var m := (1 << Defs.ACTIONS.size()) - 1
	var off := 0
	if not _food_ok: off |= (1 << Defs.EAT_HOME) | (1 << Defs.EAT_WORK)
	if job[i] == 0 or not adult: off |= (1 << Defs.WORK) | (1 << Defs.GO_WORK) | (1 << Defs.EAT_WORK)
	if not _fuel_store: off |= (1 << Defs.GO_FUEL) | (1 << Defs.TAKE_FUEL)
	if not _fuel_ok: off |= (1 << Defs.TAKE_FUEL) | (1 << Defs.TAKE_FUEL_HOME)
	if not adult or not lamplighter(i) or not Defs.is_dusk(day) or _lamps_free <= 0: off |= (1 << Defs.GO_LAMP) | (1 << Defs.LIGHT_LAMP)
	if not adult: off |= (1 << Defs.TAKE_FUEL) | (1 << Defs.TAKE_FUEL_HOME)
	if sim.buildings.is_empty(): off |= (1 << Defs.GO_SQUARE)
	if not adult or partner[i] >= 0: off |= (1 << Defs.COURT)
	if home[i] != 0 or _room_max < 1: off |= (1 << Defs.FIND_HOME)
	if partner[i] < 0 or _room_max < 3 + kids[i]: off |= (1 << Defs.MOVE_HOUSE)
	if not adult or partner[i] < 0 or kids[i] >= Defs.MAX_CHILDREN or child_cd[i] > 0.0 or not _food_rich: off |= (1 << Defs.HAVE_CHILD)
	# Rough sleep is for the homeless, and for a rider worn out far from home
	# (stranded at a dock, waiting on a ship).
	if home[i] != 0 and not (energy[i] < Defs.STRANDED_TIRED and _away(i, home[i])): off |= (1 << Defs.SLEEP_ROUGH)
	# Airships: a ride only to a home or job on another island with a dock
	# there, from a dock on this one.
	var ride_home := false
	var ride_work := false
	if _fleet() != null and _fleet().docks().size() >= 2:
		ride_home = home[i] != 0 and _away(i, home[i]) and _dock_by(home[i]) != 0
		ride_work = adult and job[i] != 0 and _away(i, job[i]) and _dock_by(job[i]) != 0
	if (ride_home or ride_work) and _dock_here(i) == 0:
		ride_home = false
		ride_work = false
	if not ride_home: off |= (1 << Defs.RIDE_HOME)
	if not ride_work: off |= (1 << Defs.RIDE_WORK)
	if not ride_home and not ride_work: off |= (1 << Defs.GO_DOCK)
	if not adult or job[i] == 0 or not bool(_field_work.get(job[i], false)): off |= (1 << Defs.GO_FIELD) | (1 << Defs.FIELDWORK)
	if not adult or job[i] == 0 or not bool(_harbour_work.get(job[i], false)): off |= (1 << Defs.GO_HARBOUR) | (1 << Defs.HARBOURWORK)
	return m & ~off

## Utility of every goal: health first, then food and sleep, home, lamps,
## work, family, company.
func _scores(i: int, day: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(Defs.GOALS.size())
	for g in s.size(): s[g] = _score_of(i, g, day)
	if blocked[i] >= 0 and day < blocked_until[i]: s[blocked[i]] = 0.0
	return s

func _score_of(i: int, g: int, day: float) -> float:
	var adult := age[i] >= Defs.ADULT_AGE
	var h := Defs.hour(day)
	var night := Defs.is_night(day)
	match g:
		Defs.G_HEALTH: return 100.0 + (1.0 - health[i]) * 50.0 if health[i] < 0.5 else 0.0
		Defs.G_FOOD:
			if hunger[i] >= Defs.STARVE_AT: return 96.0
			return 55.0 + hunger[i] * 30.0 if hunger[i] > 0.55 else 0.0
		Defs.G_SLEEP:
			if night: return 70.0
			return 62.0 + (0.25 - energy[i]) * 40.0 if energy[i] < 0.25 else 0.0
		Defs.G_HOME: return 52.0 if home[i] == 0 else 0.0
		Defs.G_LAMP: return 50.0 if adult and lamplighter(i) and Defs.is_dusk(day) and _lamps_free > 0 else 0.0
		Defs.G_WORK: return 40.0 if adult and job[i] != 0 and _on_shift(i, day) else 0.0
		Defs.G_CHILD:
			if adult and _food_rich and partner[i] >= 0 and child_cd[i] <= 0.0 and kids[i] < Defs.MAX_CHILDREN and h >= Defs.WORK_END and not night:
				return 34.0
			return 0.0
		Defs.G_PARTNER:
			return 30.0 if adult and partner[i] < 0 and h >= Defs.WORK_END - 0.05 and not night else 0.0
		Defs.G_SOCIAL:
			if night: return 0.0
			if social[i] < 0.4: return 22.0
			return 12.0 if h >= Defs.WORK_END else 0.0
		Defs.G_IDLE: return 1.0
	return 0.0

## The hours `i` works (building_hours.gd: the fishery early, the market late).
func _shift(i: int) -> Vector2:
	var b: Dictionary = sim.buildings.get(job[i], {})
	if b.is_empty(): return Vector2(Defs.WORK_START, Defs.WORK_END)
	return Hours.shift(String(sim.job_kind(b)))

func _on_shift(i: int, day: float) -> bool:
	var s := _shift(i)
	var h := Defs.hour(day)
	return h >= s.x and h < s.y

## --- Places ----------------------------------------------------------------

func _door(bid: int) -> int:
	var b: Dictionary = sim.buildings.get(bid, {})
	if b.is_empty(): return -1
	return graph.nearest(b.door, 3)

func _square(i: int) -> int:
	var here := _cell(i)
	var best := 0
	var bd := INF
	for id: int in _squares:
		var b: Dictionary = sim.buildings.get(id, {})
		if b.is_empty(): continue
		var d := Vector2(b.door - here).length_squared()
		if d < bd:
			bd = d
			best = id
	if best == 0:
		var ids: Array = sim.buildings.keys()
		if ids.is_empty(): return -1
		ids.sort()
		best = ids[0]
	return _door(best)

## The building of one of `kinds` nearest villager `i` as the crow flies, 0 none.
func _nearest_kind(i: int, kinds: Array) -> int:
	var here := _cell(i)
	var best := 0
	var bd := INF
	for b: Dictionary in sim.buildings.values():
		if not b.kind in kinds: continue
		var d := Vector2(b.door - here).length_squared()
		if d < bd:
			bd = d
			best = int(b.id)
	return best

func _cell(i: int) -> Vector2i:
	if inside[i] != 0:
		var b: Dictionary = sim.buildings.get(inside[i], {})
		if not b.is_empty(): return b.door
	return graph.cell_of(node[i]) if node[i] >= 0 else Vector2i.ZERO

## --- Airships (sim meta "airships", scripts/city/airships/airships.gd) ------

func _fleet() -> RefCounted:
	# Airships and seaplanes as one (scripts/city/transit.gd) when both are hooked.
	if sim.has_meta("transit"): return sim.get_meta("transit")
	return sim.get_meta("airships") if sim.has_meta("airships") else null

## The walkable island villager `i` stands on.
func island_here(i: int) -> int:
	if inside[i] != 0: return graph.island_of(_door(inside[i]))
	return graph.island_of(node[i])

## Whether building `bid` is on another island than villager `i` (a cut-off
## island with no dock counts as here, so nothing changes without airships).
func _away(i: int, bid: int) -> bool:
	# Cheap way out first: no airships, or fewer than two docks.
	var fleet := _fleet()
	if fleet == null or fleet.docks().size() < 2: return false
	return _apart(island_here(i), graph.island_of(_door(bid)))

## Whether two walkable islands are apart with a dock on each (else 'apart'
## means nothing: a villager can't get there either way).
func _apart(here: int, there: int) -> bool:
	if here < 0 or there < 0 or here == there: return false
	var fleet := _fleet()
	return fleet != null and fleet.has_dock_on(here) and fleet.has_dock_on(there)

## The dock on villager `i`'s island nearest them, 0 none.
func _dock_here(i: int) -> int:
	var fleet := _fleet()
	if fleet == null: return 0
	return fleet.dock_on(island_here(i), _cell(i))

## The dock on building `bid`'s island nearest it, 0 none.
func _dock_by(bid: int) -> int:
	var fleet := _fleet()
	if fleet == null or not sim.buildings.has(bid): return 0
	return fleet.dock_on(graph.island_of(_door(bid)), sim.buildings[bid].door)

## A ship (airships.gd) takes villager `i` aboard as its crew, from the dock
## they work at: off work, out of sight till it lands them back (land).
func board(i: int, dock: int) -> void:
	if alive[i] == 0: return
	if act[i] == Defs.WORK: present[job[i]] = maxi(int(present.get(job[i], 0)) - 1, 0)
	act[i] = Defs.RIDE_WORK
	act_t[i] = Defs.RIDE_WAIT
	plans[i] = PackedInt32Array([Defs.RIDE_WORK])
	step_i[i] = 0
	goal[i] = Defs.G_WORK
	inside[i] = dock
	next[i] = -1
	prog[i] = 0.0

## A ship sets villager `i` down at dock `dock`; their plan goes on from there.
func land(i: int, dock: int) -> void:
	if alive[i] == 0: return
	var d := _door(dock)
	if d >= 0: node[i] = d
	inside[i] = 0
	next[i] = -1
	prog[i] = 0.0
	loc[i] = Defs.AT_DOCK
	if act[i] == Defs.RIDE_HOME or act[i] == Defs.RIDE_WORK: _finish(i)
	else: _queue(i)

func _take_fuel() -> bool:
	if float(sim.goods.get("oil", 0.0)) >= Defs.LAMP_OIL:
		sim.goods.oil = float(sim.goods.oil) - Defs.LAMP_OIL
		sim.book("oil", "lamps", -Defs.LAMP_OIL)
		return true
	if float(sim.goods.get("wood", 0.0)) >= Defs.LAMP_WOOD:
		sim.goods.wood = float(sim.goods.wood) - Defs.LAMP_WOOD
		sim.book("wood", "lamps", -Defs.LAMP_WOOD)
		return true
	return false

## The house with room for `n` nearest villager `i`'s work (or where they
## stand when they have none), 0 none.
func _free_house(n: int, i: int) -> int:
	var here := _cell(i)
	if job[i] != 0 and sim.buildings.has(job[i]): here = sim.buildings[job[i]].door
	var best := 0
	var bd := INF
	for b: Dictionary in sim.buildings.values():
		if not _cap.has(int(b.id)) or room(int(b.id)) < n: continue
		if _door(int(b.id)) < 0: continue
		var d := Vector2(b.door - here).length_squared()
		if _away(i, int(b.id)): d *= Defs.AWAY_PENALTY
		if d < bd:
			bd = d
			best = int(b.id)
	return best

func _move_in(i: int, hse: int) -> void:
	if home[i] == hse: return
	if home[i] != 0: _occupants[home[i]] = maxi(int(_occupants.get(home[i], 1)) - 1, 0)
	home[i] = hse
	_occupants[hse] = int(_occupants.get(hse, 0)) + 1
	if inside[i] != 0 and inside[i] != hse:
		var d := _door(inside[i])
		if d >= 0: node[i] = d
		inside[i] = 0
	loc[i] &= ~Defs.AT_HOME

## Villager `i`, their partner and the children living with them.
func _household(i: int) -> Array[int]:
	var out: Array[int] = [i]
	var p := partner[i]
	if p >= 0: out.append(p)
	if home[i] == 0: return out
	for k in alive.size():
		if alive[k] != 0 and age[k] < Defs.ADULT_AGE and family[k] == family[i] and family[i] > 0 and not k in out:
			out.append(k)
	return out

## Two lonely adults at the same square become a family: one courting, the
## other chatting or courting there too.
func _court(i: int) -> bool:
	var n := node[i]
	var j := -1
	for k: int in _at_square.get(n, []):
		if k != i and alive[k] != 0 and partner[k] < 0 and node[k] == n and age[k] >= Defs.ADULT_AGE and (act[k] == Defs.COURT or act[k] == Defs.CHAT):
			j = k
			break
	if j < 0: return false
	partner[i] = j
	partner[j] = i
	var fam := _next_family
	_next_family += 1
	family[i] = fam
	family[j] = fam
	# Move in together where there's room.
	if home[i] != 0 and room(home[i]) >= 1: _move_in(j, home[i])
	elif home[j] != 0 and room(home[j]) >= 1: _move_in(i, home[j])
	if act[j] == Defs.COURT: act_t[j] = 0.0
	return true

## --- Lamps ----------------------------------------------------------------

## World facts every think reads, gathered once a step.
var _food_ok := true
var _food_rich := true
var _fuel_ok := true
var _fuel_store := false
var _lamps_free := 0
var _room_max := 0
var _squares: Array[int] = []

func _world_cache() -> void:
	_food_ok = float(sim.goods.get("food", 0.0)) >= Defs.MEAL_FOOD
	_food_rich = float(sim.goods.get("food", 0.0)) >= count * Defs.FOOD_DAYS_SPARE
	_fuel_ok = float(sim.goods.get("oil", 0.0)) >= Defs.LAMP_OIL or float(sim.goods.get("wood", 0.0)) >= Defs.LAMP_WOOD
	_fuel_store = false
	_room_max = 0
	_squares.clear()
	for b: Dictionary in sim.buildings.values():
		if b.kind == "press" or b.kind == "market": _fuel_store = true
		if b.kind == "market" or b.kind == "chapel": _squares.append(int(b.id))
	if _cap_dirty: _refresh_cap()
	for id: int in _cap: _room_max = maxi(_room_max, int(_cap[id]) - int(_occupants.get(id, 0)))
	_field_work.clear()
	if _graph_layout == fields.layout_version and Defs.is_workday(float(sim.day)):
		for f: Dictionary in fields.fields.values():
			var fid := int(f.farm)
			if not _field_work.has(fid): _field_work[fid] = fields.has_task(fid, float(sim.day))
	_harbour_work.clear()
	var hb := _harbours()
	if hb != null and Defs.is_workday(float(sim.day)):
		for b: Dictionary in sim.buildings.values():
			if b.kind == "harbour" and not sim.is_site(b): _harbour_work[int(b.id)] = hb.has_task(int(b.id))
	_lamps_free = 0
	for k in lamp_node.size():
		if lamp_lit[k] == 0 and lamp_claim[k] == 0: _lamps_free += 1

## The nearest unlit, unclaimed lamp to villager `i`, claimed; -1 none.
func _claim_lamp(i: int) -> int:
	var here := _cell(i)
	var best := -1
	var bd := INF
	for k in lamp_node.size():
		if lamp_lit[k] != 0 or lamp_claim[k] != 0: continue
		var d := Vector2(graph.cell_of(lamp_node[k]) - here).length_squared()
		if d < bd:
			bd = d
			best = k
	if best >= 0:
		lamp_claim[best] = i + 1
		_lamps_free -= 1
	return best

func _set_lit(k: int, on: bool) -> void:
	lamp_lit[k] = 1 if on else 0
	lamps_lit += 1 if on else -1
	if not own_lamps and lamp_ids[k] >= 0 and sim.has_method("set_lamp"):
		sim.set_lamp(lamp_ids[k], on)

func _on_lamps_changed(_a = null) -> void:
	# Our own set_lamp calls land here too; only a new set of lamps (a street
	# drawn or taken up, which also changes the roads) matters.
	if _lamp_signature() != _lamp_sig: _graph_dirty = true

func _on_streets() -> void:
	_graph_dirty = true

## The street lane's StreetNet (sim meta "streets"), when it is in: a street
## drawn or taken up changes the roads without a placed signal.
func _watch_streets() -> void:
	_watched = true
	if not sim.has_meta("streets"): return
	var net: Object = sim.get_meta("streets")
	if net.has_signal("changed") and not net.is_connected("changed", _on_streets): net.connect("changed", _on_streets)

func _lamp_signature() -> String:
	var l: Variant = sim.get("lamps")
	if not l is Array: return ""
	var a: Array = l
	return "%d:%s:%s" % [a.size(), str(a[0].get("id", 0)) if a.size() > 0 else "", str(a[-1].get("id", 0)) if a.size() > 0 else ""]

## The lamps villagers light: the street lane's, else our own along the roads.
func _refresh_lamps() -> void:
	_lamp_sig = _lamp_signature()
	lamp_node = PackedInt32Array()
	lamp_ids = PackedInt32Array()
	var lit := PackedByteArray()
	var theirs: Variant = sim.get("lamps")
	own_lamps = not (theirs is Array and not (theirs as Array).is_empty())
	own_lamp_pos.clear()
	if not own_lamps:
		for l: Dictionary in theirs:
			var n: int = graph.nearest(l.get("cell", Vector2i.ZERO), 3)
			if n < 0: continue
			lamp_node.append(n)
			lamp_ids.append(int(l.get("id", -1)))
			lit.append(1 if bool(l.get("lit", false)) else 0)
	else:
		# Every FALLBACK_LAMP_SPACING cells along the roads, none closer.
		var taken := {}
		var sp := Defs.FALLBACK_LAMP_SPACING
		for k in graph.field_from:
			var c: Vector2i = graph.cell_of(k)
			var key := Vector2i(c.x / sp, c.y / sp)
			if taken.has(key): continue
			var nb := 0
			for d in 8:
				if graph.links[k * 8 + d] >= 0: nb += 1
			if nb < 2: continue
			taken[key] = true
			lamp_node.append(k)
			lamp_ids.append(-1)
			lit.append(0)
			own_lamp_pos.append(map.world_at(c))
	lamp_lit = lit
	lamp_claim = PackedInt32Array()
	lamp_claim.resize(lamp_node.size())
	lamps_lit = 0
	for v in lamp_lit: lamps_lit += v
	_light_map()

## Which lamp lights each road node: a breadth-first walk out from every
## lamp, LAMP_REACH steps.
func _light_map() -> void:
	node_lamp = PackedInt32Array()
	node_lamp.resize(graph.size())
	node_lamp.fill(-1)
	var front := PackedInt32Array()
	for k in lamp_node.size():
		if node_lamp[lamp_node[k]] < 0:
			node_lamp[lamp_node[k]] = k
			front.append(lamp_node[k])
	for r in Defs.LAMP_REACH:
		var nxt := PackedInt32Array()
		for n in front:
			for d in 8:
				var m: int = graph.links[n * 8 + d]
				if m >= 0 and node_lamp[m] < 0:
					node_lamp[m] = node_lamp[n]
					nxt.append(m)
		front = nxt

## --- Life ------------------------------------------------------------------

func _spawn(years: float, house: int, at: int, fam: int) -> int:
	if at < 0: return -1
	var i: int
	if not _free.is_empty(): i = _free.pop_back()
	else:
		i = alive.size()
		_grow(i + 1)
	alive[i] = 1
	age[i] = years
	lifespan[i] = Defs.OLD_AGE + rng.randf() * Defs.OLD_AGE_SPREAD
	hunger[i] = rng.randf_range(0.0, 0.3)
	energy[i] = rng.randf_range(0.7, 1.0)
	health[i] = 1.0
	social[i] = rng.randf_range(0.3, 0.8)
	child_cd[i] = 0.0
	homeless_t[i] = 0.0
	home[i] = 0
	job[i] = 0
	partner[i] = -1
	family[i] = fam
	kids[i] = 0
	node[i] = at
	next[i] = -1
	prog[i] = 0.0
	inside[i] = 0
	loc[i] = 0
	carry[i] = 0
	fuel[i] = 0
	goal[i] = Defs.G_IDLE
	plans[i] = PackedInt32Array()
	task[i] = {}
	step_i[i] = 0
	act[i] = -1
	act_t[i] = 0.0
	target[i] = -1
	target_ref[i] = -1
	blocked[i] = -1
	blocked_until[i] = 0.0
	recheck[i] = 0.0
	queued[i] = 0
	if house != 0: _move_in(i, house)
	count += 1
	_jobs_dirty = true
	_queue(i)
	born.emit(i)
	return i

## Room for `n` slots in every per-villager array.
func _grow(n: int) -> void:
	alive.resize(n); queued.resize(n)
	age.resize(n); lifespan.resize(n); hunger.resize(n); energy.resize(n); health.resize(n)
	social.resize(n); edge.resize(n); child_cd.resize(n); homeless_t.resize(n); prog.resize(n); act_t.resize(n)
	recheck.resize(n); blocked_until.resize(n)
	home.resize(n); job.resize(n); partner.resize(n); family.resize(n); kids.resize(n)
	node.resize(n); next.resize(n); fuel.resize(n); inside.resize(n); loc.resize(n); carry.resize(n)
	goal.resize(n); step_i.resize(n); act.resize(n); target.resize(n); target_ref.resize(n)
	blocked.resize(n)
	plans.resize(n)
	task.resize(n)

func _remove(i: int, why: String) -> void:
	if alive[i] == 0: return
	_drop(i)
	fled_from.erase(i)
	_leaving.erase(i)
	var fleet := _fleet()
	if fleet != null: fleet.forget(i)
	if home[i] != 0: _occupants[home[i]] = maxi(int(_occupants.get(home[i], 1)) - 1, 0)
	if job[i] != 0: _workers[job[i]] = maxi(int(_workers.get(job[i], 1)) - 1, 0)
	var p := partner[i]
	if p >= 0 and alive[p] != 0: partner[p] = -1
	alive[i] = 0
	home[i] = 0
	job[i] = 0
	partner[i] = -1
	count -= 1
	_free.append(i)
	_jobs_dirty = true
	died.emit(i, why)

func _life(days: float, _day: float) -> void:
	for i in alive.size():
		if alive[i] == 0: continue
		if health[i] <= 0.0:
			deaths += 1
			_remove(i, "ill")
		elif age[i] >= lifespan[i]:
			deaths += 1
			_remove(i, "old")
		elif hunger[i] >= 0.99 and not _food_ok and health[i] < 0.5 and rng.randf() < days * 2.0:
			leavers += 1
			_remove(i, "hungry")
		elif homeless_t[i] >= Defs.HOMELESS_LEAVE:
			leavers += 1
			_remove(i, "left")
	# Settlers come while there are empty homes and food to spare.
	_settler_t += days
	if _settler_t >= Defs.SETTLER_EVERY:
		_settler_t = 0.0
		var spare: int = sim.housing() - count
		if spare > 0 and _food_rich and _fed_share > 0.8:
			if _spawn(rng.randf_range(Defs.ADULT_AGE + 1.0, 30.0), 0, _landing(), 0) >= 0: settlers += 1

## Where settlers step ashore: the harbour's road, else the first road node.
func _landing() -> int:
	if graph.size() == 0: return -1
	var h: Variant = map.harbor
	if h is Dictionary and h.has("x") and h.has("y"):
		var n: int = graph.nearest(Vector2i(int(h.x), int(h.y)), 12)
		if n >= 0: return n
	for b: Dictionary in sim.buildings.values():
		var d: int = graph.nearest(b.door, 3)
		if d >= 0: return d
	return 0

## --- Jobs and crews ----------------------------------------------------------

## Adults to jobs in the sim's JOB_ORDER (food first), keeping who's there.
func _assign_jobs() -> void:
	_jobs_dirty = false
	_workers.clear()
	# A job on another island goes to someone from there, or to someone who
	# can move there: never to a commuter from an island away when the job's
	# island has no houses (they'd live on the ships and wear out at docks).
	if _cap_dirty: _refresh_cap()
	var housed := {}
	for h: int in _cap.keys(): housed[graph.island_of(_door(h))] = true
	for i in alive.size():
		if alive[i] == 0 or job[i] == 0: continue
		var b: Dictionary = sim.buildings.get(job[i], {})
		var j_isl: int = graph.island_of(_door(job[i])) if not b.is_empty() else -1
		var from: int = graph.island_of(_door(home[i])) if home[i] != 0 else island_here(i)
		# Builders fly out only to raise an island's first houses: once it has
		# homes, its own people build there (fliers spent the day on the ships).
		var site: bool = not b.is_empty() and sim.job_kind(b) == "site"
		var stranded: bool = not b.is_empty() and _apart(from, j_isl) and (housed.has(j_isl) if site else not housed.has(j_isl))
		if b.is_empty() or stranded or age[i] < Defs.ADULT_AGE or int(_workers.get(job[i], 0)) >= sim.jobs_of(b):
			job[i] = 0
			continue
		_workers[job[i]] = int(_workers.get(job[i], 0)) + 1
	var idle: Array[int] = []
	for i in alive.size():
		if alive[i] != 0 and job[i] == 0 and age[i] >= Defs.ADULT_AGE: idle.append(i)
	if idle.is_empty():
		_staff_sites(housed)
		return
	var idle_at: Array[Vector2i] = []
	var idle_isl: Array[int] = []
	for k in idle:
		idle_at.append(_cell(k))
		idle_isl.append(island_here(k))
	var moved: Array[int] = []
	var ids: Array = sim.buildings.keys()
	ids.sort()
	# Kinds in JOB_ORDER (food first); each place takes the idle adults who
	# live nearest it, so commutes stay short.
	for kind: String in CitySim.JOB_ORDER:
		for id: int in ids:
			var b: Dictionary = sim.buildings[id]
			if sim.job_kind(b) != kind: continue
			var free: int = sim.jobs_of(b) - int(_workers.get(id, 0))
			var b_isl: int = graph.island_of(_door(id)) if free > 0 else -1
			while free > 0 and not idle.is_empty():
				var pick := 0
				var bd := INF
				for k in idle.size():
					var d := Vector2(idle_at[k] - b.door).length_squared()
					if _apart(idle_isl[k], b_isl):
						# Builders fly out only to raise an island's first houses.
						if (kind == "site" and housed.has(b_isl)) or (kind != "site" and not housed.has(b_isl)): continue
						d *= Defs.AWAY_PENALTY
					if d < bd:
						bd = d
						pick = k
				if bd == INF: break
				var who := idle[pick]
				moved.append(who)
				idle[pick] = idle[idle.size() - 1]
				idle_at[pick] = idle_at[idle.size() - 1]
				idle_isl[pick] = idle_isl[idle.size() - 1]
				idle.resize(idle.size() - 1)
				idle_at.resize(idle.size())
				idle_isl.resize(idle.size())
				job[who] = id
				_workers[id] = int(_workers.get(id, 0)) + 1
				free -= 1
			if idle.is_empty(): break
		if idle.is_empty(): break
	_settle_near_work(moved)
	_staff_sites(housed)

## A site short of builders takes them from nearby trades (never the farms,
## fisheries or other sites): the town grows even when everyone has a job.
func _staff_sites(housed: Dictionary) -> void:
	var rank := {}
	for k in CitySim.JOB_ORDER.size(): rank[CitySim.JOB_ORDER[k]] = k
	for b: Dictionary in sim.buildings.values():
		if not sim.is_site(b): continue
		var id := int(b.id)
		var short: int = sim.jobs_of(b) - int(_workers.get(id, 0))
		if short <= 0: continue
		var b_isl: int = graph.island_of(_door(id))
		var cands: Array = []
		for i in alive.size():
			if alive[i] == 0 or job[i] == 0 or age[i] < Defs.ADULT_AGE: continue
			if act[i] == Defs.RIDE_HOME or act[i] == Defs.RIDE_WORK: continue
			var w: Dictionary = sim.buildings.get(job[i], {})
			if w.is_empty(): continue
			var wk: String = sim.job_kind(w)
			if wk == "site" or wk == "farm" or wk == "fishery": continue
			if _apart(island_here(i), b_isl): continue
			cands.append([Vector2(_cell(i) - b.door).length_squared(), i])
		cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for c: Array in cands.slice(0, short):
			var i: int = c[1]
			_workers[job[i]] = maxi(int(_workers.get(job[i], 0)) - 1, 0)
			job[i] = id
			_workers[id] = int(_workers.get(id, 0)) + 1
			if act[i] == Defs.GO_WORK or act[i] == Defs.WORK:
				# Off to the site now, not the old trade.
				_let_go_task(i)
				act[i] = -1
				next[i] = -1
				prog[i] = 0.0
				_queue(i)

## Newly hired villagers who live far from work move, with their household,
## to the house with room nearest it, when that halves the walk.
func _settle_near_work(who: Array[int]) -> void:
	for i in who:
		if alive[i] == 0 or job[i] == 0 or home[i] == 0: continue
		var work: Vector2i = sim.buildings[job[i]].door
		var now := Vector2(sim.buildings[home[i]].door - work).length()
		if now <= Defs.NEAR_WORK: continue
		var members := _household(i)
		var work_isl: int = graph.island_of(_door(job[i]))
		var best := 0
		var bd := now * 0.5
		for b: Dictionary in sim.buildings.values():
			var id := int(b.id)
			if id == home[i] or not _cap.has(id) or room(id) < members.size(): continue
			var d := Vector2(b.door - work).length()
			if d < bd and _door(id) >= 0 and not _apart(graph.island_of(_door(id)), work_isl):
				bd = d
				best = id
		if best != 0:
			for m: int in members: _move_in(m, best)

## Each building's crew is who is at work there now, scaled so a day shift
## (WORK_START..WORK_END) makes a day's goods.
func _crews() -> void:
	for b: Dictionary in sim.buildings.values(): b.crew = int(present.get(b.id, 0))

func shift_scale() -> float:
	return 1.0 / Defs.SHIFT_SHARE

## --- Changes on the map ----------------------------------------------------

func _on_change(b: Dictionary) -> void:
	_graph_dirty = true
	_jobs_dirty = true
	_cap_dirty = true
	if b.is_empty() or int(b.get("id", 0)) <= 0: return
	if sim.buildings.has(b.id): return
	# A building came down: its people are out on the street, its workers idle.
	_graph_wait = 2500
	_graph_ms = maxi(_graph_ms, Time.get_ticks_msec() - 400)
	var id := int(b.id)
	for i in alive.size():
		if alive[i] == 0: continue
		if home[i] == id:
			home[i] = 0
			loc[i] &= ~Defs.AT_HOME
		if job[i] == id: job[i] = 0
		if inside[i] == id: inside[i] = 0
	_occupants.erase(id)
	_workers.erase(id)
	_jobs_dirty = true

func _rebuild_graph() -> void:
	_graph_dirty = false
	_graph_ms = Time.get_ticks_msec()
	_graph_wait = 400
	fields.clear_overlaps()
	_graph_layout = fields.layout_version
	var at: Array[Vector2i] = []
	at.resize(alive.size())
	for i in alive.size():
		at[i] = graph.cell_of(node[i]) if alive[i] != 0 and node[i] >= 0 and node[i] < graph.size() else Vector2i(-1, -1)
	graph.rebuild()
	for i in alive.size():
		if alive[i] == 0: continue
		var n: int = graph.nearest(at[i], 8) if at[i].x >= 0 else -1
		if n < 0 and home[i] != 0: n = _door(home[i])
		if n < 0: n = 0 if graph.size() > 0 else -1
		node[i] = n
		next[i] = -1
		prog[i] = 0.0
		if act[i] >= 0 and Defs.is_go(act[i]):
			_drop(i)
			_queue(i)
		if node[i] < 0 and act[i] >= 0: _drop(i)
	_refresh_lamps()
	_at_square.clear()

## --- War (scripts/city/danger.gd) ----------------------------------------------

func _danger() -> Object:
	return sim.get_meta("danger") if sim.has_meta("danger") else null

## Where villager `i` is (the door of the building they're in), null nowhere.
func _place(i: int) -> Variant:
	if inside[i] == 0 and node[i] < 0: return null
	return map.world_at(_cell(i))

## Each step, WAR_SLICE villagers: whoever is in a war zone runs to a refuge on their
## island clear of it; whoever was walking into one stops where they are;
## and once the place they fled from has been quiet a while (danger.HOLD),
## they think again, which takes them home.
func _war(day: float) -> void:
	var dz := _danger()
	if dz == null: return
	if not dz.any() and fled_from.is_empty(): return
	var t0 := Time.get_ticks_usec()
	# Refuges stay put while they're quiet (each is a route field): one the
	# fighting comes near, or a rebuilt walk graph, and that island picks again.
	if graph.version != _refuge_graph:
		_refuge_graph = graph.version
		_refuges.clear()
	for isl: int in _refuges.keys():
		for n: int in _refuges[isl]:
			if n >= graph.size() or dz.hot(map.world_at(graph.cell_of(n)), 20.0):
				_refuges.erase(isl)
				break
	# A slice of the town a step (WAR_SLICE), not everyone at once.
	var n_all := alive.size()
	var fleet := _fleet()
	var todo := mini(Defs.WAR_SLICE, n_all)
	var calms := 0
	for k in todo:
		var i := (_war_cursor + k) % n_all
		if alive[i] == 0: continue
		var a := act[i]
		if (a == Defs.RIDE_HOME or a == Defs.RIDE_WORK) and fleet != null and fleet.is_aboard(i): continue
		var pv: Variant = _place(i)
		if pv == null: continue
		var p: Vector3 = pv
		if a == Defs.SHELTER:
			if dz.hot(p): _flee(i, dz, p)
			elif float(sim.day) >= act_t[i] and not dz.hot(fled_from.get(i, p), Defs.CALM_CLEAR):
				# Quiet: home again, but not the whole town in one step (each
				# a think and a walk home): a moment apart, a few a step.
				if not _leaving.has(i):
					_leaving[i] = true
					act_t[i] = float(sim.day) + rng.randf() * Defs.RETURN_SPREAD
				elif calms < Defs.CALMS_PER_STEP:
					calms += 1
					_calm(i)
			continue
		if a == Defs.FLEE:
			if not dz.hot(fled_from.get(i, p), Defs.CALM_CLEAR) and not dz.hot(p):
				if calms < Defs.CALMS_PER_STEP:
					calms += 1
					_calm(i)    # quiet again before they got there: back they go
			elif target[i] < 0 or dz.hot(map.world_at(graph.cell_of(target[i])), 30.0): _flee(i, dz, p)
			continue
		if not dz.any():
			if fled_from.has(i): fled_from.erase(i)
			continue
		if dz.hot(p):
			_flee(i, dz, p)
		elif a >= 0 and Defs.is_go(a) and target[i] >= 0 and a != Defs.GO_FIELD:
			var t: Vector3 = map.world_at(graph.cell_of(target[i]))
			if dz.hot(t): _shelter(i, t)
	_war_cursor = (_war_cursor + todo) % maxi(n_all, 1)
	war_usec += Time.get_ticks_usec() - t0
	war_steps += 1

## Sends villager `i` (at `p`) running to the nearest refuge on their island,
## or, with none clear, keeps them where they are.
func _flee(i: int, dz: Object, p: Vector3) -> void:
	_leaving.erase(i)
	var isl := island_here(i)
	if not _refuges.has(isl): _refuges[isl] = _pick_refuges(isl, p, dz)
	var best := -1
	var bd := INF
	for n: int in _refuges[isl]:
		var d: float = map.world_at(graph.cell_of(n)).distance_squared_to(p)
		if d < bd:
			bd = d
			best = n
	var fleet := _fleet()
	if fleet != null and (act[i] == Defs.RIDE_HOME or act[i] == Defs.RIDE_WORK): fleet.unbook(i)
	if act[i] >= 0: _drop(i)
	if not fled_from.has(i):
		fled_from[i] = p
		flees += 1
	if best < 0 or best == node[i] and inside[i] == 0:
		_shelter(i, p)
		return
	if inside[i] != 0:
		var dn := _door(inside[i])
		if dn >= 0: node[i] = dn
		inside[i] = 0
	plans[i] = PackedInt32Array([Defs.FLEE])
	step_i[i] = 0
	act[i] = Defs.FLEE
	target[i] = best
	target_ref[i] = -1
	loc[i] = 0
	next[i] = -1
	prog[i] = 0.0

## Villager `i` stops and waits where they are (indoors if they're in).
func _shelter(i: int, from: Vector3) -> void:
	if act[i] >= 0 and act[i] != Defs.SHELTER: _drop(i)
	if not fled_from.has(i):
		fled_from[i] = from
		flees += 1
	plans[i] = PackedInt32Array([Defs.SHELTER])
	step_i[i] = 0
	act[i] = Defs.SHELTER
	act_t[i] = float(sim.day) + Defs.SHELTER_MIN

## Quiet again where `i` fled from: back to their own life (home first).
func _calm(i: int) -> void:
	fled_from.erase(i)
	_leaving.erase(i)
	returns += 1
	act[i] = -1
	plans[i] = PackedInt32Array()
	recheck[i] = 0.0
	_queue(i)

## Up to REFUGES road nodes on walk island `isl` clear of the war zones by
## REFUGE_CLEAR, the nearest `p` first, spread 150 m apart. Few, as each is
## a route field.
func _pick_refuges(isl: int, p: Vector3, dz: Object) -> Array:
	var n_all: int = graph.field_from if graph.field_from > 0 else graph.size()
	var stride := maxi(n_all / 700, 1)
	var cand: Array = []
	for n in range(0, n_all, stride):
		if graph.island_of(n) != isl: continue
		var w: Vector3 = map.world_at(graph.cell_of(n))
		if dz.hot(w, Defs.REFUGE_CLEAR): continue
		cand.append([w.distance_squared_to(p), n, w])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var out: Array = []
	var at: Array = []
	for c: Array in cand:
		var ok := true
		for q: Vector3 in at:
			if q.distance_to(c[2]) < 150.0: ok = false
		if not ok: continue
		out.append(c[1])
		at.append(c[2])
		if out.size() >= Defs.REFUGES: break
	return out

## How many are running or sheltering now.
func fleeing() -> int:
	var n := 0
	for i: int in fled_from:
		if alive[i] != 0 and (act[i] == Defs.FLEE or act[i] == Defs.SHELTER): n += 1
	return n

## --- Fields ------------------------------------------------------------

## Lets go of the field task villager `i` holds.
func _let_go_task(i: int) -> void:
	if i < task.size() and not (task[i] as Dictionary).is_empty():
		if (task[i] as Dictionary).has("harbour_task"):
			var hb := _harbours()
			if hb != null: hb.release(i)
		else: fields.release(i)
		task[i] = {}

## The walk node a harbour task is worked from: the road nearest its
## landing, or for a stretch of shore no road comes near, the nearest within
## reach of it.
func _harbour_node(t: Dictionary) -> int:
	var n: int = graph.nearest(t.landing, 16)
	if n < 0: n = graph.nearest(t.landing, 48)
	return n

## The harbours (scripts/city/harbour/harbours.gd), when the city has them.
func _harbours() -> RefCounted:
	return sim.get_meta("harbours") if sim.has_meta("harbours") else null

## Farms with a crew lay out fields now and then; the walk graph takes
## their cells in as they come, and is built again when one is cleared.
func _tend_fields(day: float) -> void:
	if day < _field_plan_t: return
	_field_plan_t = day + Defs.FIELD_PLAN_EVERY
	var changed: bool = fields.clear_overlaps()
	var farms: Array = []
	for id: int in sim.buildings:
		var b: Dictionary = sim.buildings[id]
		if b.kind == "farm" and int(_workers.get(id, 0)) > 0: farms.append(id)
	farms.sort()
	if changed:
		_graph_dirty = true     # a field went: build the graph again without it
		return
	if fields.plan(farms, func(c: Vector2i) -> bool: return graph.road_node_at(c) >= 0):
		# New fields join the graph as they are, no rebuild.
		for f: Dictionary in fields.fields.values():
			if graph.node_at(fields.gate_cell(f)) < 0: graph.add_field(f)
		if not _graph_dirty: _graph_layout = fields.layout_version
