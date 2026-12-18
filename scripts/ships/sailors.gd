extends Node3D
## Sailors who keep the men-of-war supplied from the port.
##
## A man-of-war at anchor uses up her stores, and her shot when she is in
## battle. Run low, she sends a steam pinnace in to the quay nearest her
## with a working party. The sailors go ashore and carry from the store
## pile at the head of the quay: crates of stores, or shells when her shot
## runs lower. They stow each load in the pinnace, and she runs out to the
## ship with a full load, hoists it in and comes back for more. When the
## ship is full, the party goes back aboard and the pinnace returns to her.
##
## Each sailor is a small goal-planning agent, on the villagers' planner
## (goap.gd) with an action table of its own: facts are bits, actions have
## pre / add / del bits, and a plan is the cheapest list of actions to the
## goal. The pinnace is a plain state machine. Drawn with MultiMeshes.

const Goap = preload("res://scripts/city/villagers/goap.gd")
const Harbours = preload("res://scripts/city/harbour/harbours.gd")
const HullForm = preload("res://scripts/ships/hull_form.gd")

# Facts.
const ASHORE := 1
const AT_DEPOT := 2
const AT_LANDING := 4
const CARRY := 8
const BOAT_IN := 16
const STOWED := 32
const ABOARD := 64

const GO_DEPOT := 0
const TAKE := 1
const GO_LANDING := 2
const STOW := 3
const EMBARK := 4
const LAND := 5
## [name, pre, add, del, cost]
const ACTIONS := [
	["go_depot", ASHORE, AT_DEPOT, AT_LANDING, 2],
	["take_load", AT_DEPOT, CARRY, 0, 1],
	["go_landing", ASHORE, AT_LANDING, AT_DEPOT, 2],
	["stow", AT_LANDING | CARRY | BOAT_IN, STOWED, CARRY, 1],
	["embark", AT_LANDING | BOAT_IN, ABOARD, ASHORE | AT_LANDING, 1],
	["land", ABOARD | BOAT_IN, ASHORE | AT_LANDING, ABOARD, 1],
]
const ALL := 63

const PARTY := 5                 # sailors in a working party
const BOAT_LOADS := 8            # loads a pinnace carries
const LOAD_SHARE := 0.1          # a load's share of a full ship's stores or shot
const WALK := 1.5                # m/s
const PINNACE := 6.0             # m/s, a fast steam pinnace (12 kn)
const REACH := 1600.0            # m: ships further from a landing don't send
const MAX_RUNS := 2
const LOW := 0.6                 # stores or shot below this sends a party

var navy: Node3D
var runs: Array[Dictionary] = []
var trips := 0                   # loads hoisted in (for checks)
var _plans := {}
var _people: MultiMeshInstance3D
var _caps: MultiMeshInstance3D
var _crates: MultiMeshInstance3D
var _shells: MultiMeshInstance3D
var _piles: MultiMeshInstance3D
var _boat_mesh: Mesh
var _check := 0.0

func setup(n: Node3D) -> void:
	navy = n
	var body := CapsuleMesh.new()
	body.radius = 0.28
	body.height = 1.65
	body.radial_segments = 6
	body.rings = 2
	body.material = _mat(Color(0.1, 0.13, 0.26))
	_people = _multi("Sailors", body)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.2
	cap.bottom_radius = 0.2
	cap.height = 0.12
	cap.radial_segments = 8
	cap.material = _mat(Color(0.95, 0.95, 0.92))
	_caps = _multi("Caps", cap)
	var crate := BoxMesh.new()
	crate.size = Vector3(0.6, 0.45, 0.45)
	crate.material = _mat(Color(0.52, 0.36, 0.2))
	_crates = _multi("Crates", crate)
	var shell := CylinderMesh.new()
	shell.top_radius = 0.1
	shell.bottom_radius = 0.16
	shell.height = 0.9
	shell.radial_segments = 6
	shell.material = _mat(Color(0.2, 0.2, 0.2))
	_shells = _multi("Shells", shell)
	var pile := BoxMesh.new()
	pile.size = Vector3(1.4, 0.9, 1.0)
	pile.material = _mat(Color(0.48, 0.33, 0.19))
	_piles = _multi("StorePiles", pile)
	# A steam pinnace: a 9 m hull, white above a black boot, a brass funnel.
	var form = HullForm.make({"length": 9.0, "beam": 2.4, "draught": 0.8, "freeboard": 0.9, "sheer_fwd": 0.35, "sheer_aft": 0.15,
		"ram": 0.0, "counter": 0.3, "bow_fine": 1.6, "stern_fine": 1.9, "bilge": 3.0, "tumblehome": 0.0, "bow_rake": 0.5, "keel_rise": 0.1})
	var hm: ArrayMesh = form.build_mesh(16, 5, 3)
	hm.surface_set_material(0, _mat(Color(0.08, 0.08, 0.09)))
	hm.surface_set_material(1, _mat(Color(0.92, 0.92, 0.88)))
	hm.surface_set_material(2, _mat(Color(0.62, 0.48, 0.3)))
	_boat_mesh = hm
	for s in navy.ships:
		if _navy_ship(s):
			s.stores = randf_range(0.35, 1.0)
			s.shot = randf_range(0.5, 1.0)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

func _multi(n: String, mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	add_child(mi)
	return mi

static func _navy_ship(s: Dictionary) -> bool:
	return String(s.get("role", "")) == "navy"

# --- the ships' wants --------------------------------------------------------------

func step(dt: float) -> void:
	if navy == null: return
	for s in navy.ships:
		if not _navy_ship(s): continue
		s.stores = maxf(float(s.get("stores", 1.0)) - dt / 1500.0, 0.0)
		if navy.stance_of(s) == "battle": s.shot = maxf(float(s.get("shot", 1.0)) - dt / 400.0, 0.0)
	_check -= dt
	if _check <= 0.0:
		_check = 3.0
		_start_runs()
	for r in runs: _run_step(r, dt)
	runs = runs.filter(func(r: Dictionary) -> bool: return not r.done)
	_draw()

func _wants(s: Dictionary) -> int:
	var need := ceili((1.0 - float(s.get("stores", 1.0))) / LOAD_SHARE) + ceili((1.0 - float(s.get("shot", 1.0))) / LOAD_SHARE)
	return need

func _start_runs() -> void:
	if runs.size() >= MAX_RUNS or navy.harbours == null: return
	for s in navy.ships:
		if runs.size() >= MAX_RUNS: return
		if not _navy_ship(s) or String(s.order.get("kind", "")) != "anchor" or s.get("rival", false) or s.get("battle", false): continue
		if float(s.get("stores", 1.0)) >= LOW and float(s.get("shot", 1.0)) >= LOW: continue
		if runs.any(func(r: Dictionary) -> bool: return r.ship == s): continue
		var land := _landing_for(s.body.origin())
		if land.is_empty(): continue
		runs.append(_new_run(s, land))
		s.working = true
		print("sailors: %s sends a working party for stores %.0f%% shot %.0f%%, landing at %s, %.0f m" % [s.body.name, float(s.stores) * 100.0, float(s.shot) * 100.0, str((land.landing as Vector3).snapped(Vector3.ONE)), Vector2(land.landing.x - s.body.origin().x, land.landing.z - s.body.origin().z).length()])

## The quay face nearest `p` with land behind it for the store pile.
func _landing_for(p: Vector3) -> Dictionary:
	var h = navy.harbours
	var best := {}
	var bd := REACH
	for bt: Dictionary in h.berths(1.5):
		var at: Vector3 = bt.pos
		var d := Vector2(at.x - p.x, at.z - p.z).length()
		if d >= bd: continue
		var depot := _depot_behind(bt)
		if depot == Vector3.INF: continue
		bd = d
		best = {"landing": at, "face": bt.face, "depot": depot}
	return best

func _depot_behind(bt: Dictionary) -> Vector3:
	var h = navy.harbours
	var face: Vector3 = bt.face
	var cs: float = h.map.cell_size
	for i in range(1, 8):
		var q: Vector3 = (bt.pos as Vector3) - face * cs * (float(i) + 0.5)
		if not h.blocks(q.x, q.z) and navy.depth_at(q.x, q.z) < -0.3:
			q = q - face * 1.5
			q.y = surface_y(q.x, q.z)
			return q
	return Vector3.INF

## Where a sailor stands at x, z: on a quay or pier's deck, else the ground.
func surface_y(x: float, z: float) -> float:
	var h = navy.harbours
	if h != null and h.blocks(x, z):
		var c: Vector2i = h.map.cell_at(Vector3(x, 0, z))
		return navy.sea_y + Harbours.deck_height(h.kind_at(c), h.tier_at(c))
	return maxf(float(navy.ground.call(x, z)), navy.sea_y + 0.2)

# --- a working party ---------------------------------------------------------------

func _new_run(s: Dictionary, land: Dictionary) -> Dictionary:
	var r := {"ship": s, "landing": land.landing, "face": land.face, "depot": land.depot, "done": false,
		"boat": {"state": "out", "pos": _ship_side(s), "load": [], "t": 0.0, "node": null}, "men": [], "left": _wants(s)}
	var bn := Node3D.new()
	var hull := MeshInstance3D.new()
	hull.mesh = _boat_mesh
	bn.add_child(hull)
	var fun := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.3
	fc.bottom_radius = 0.34
	fc.height = 2.6
	fc.radial_segments = 8
	var brass := _mat(Color(0.9, 0.68, 0.24))
	brass.metallic = 0.7
	brass.roughness = 0.35
	fc.material = brass
	fun.mesh = fc
	fun.position = Vector3(0.0, 2.0, 0.4)
	bn.add_child(fun)
	add_child(bn)
	r.boat.node = bn
	for i in PARTY:
		r.men.append({"facts": ABOARD, "plan": PackedInt32Array(), "act": -1, "t": 0.0, "pos": r.boat.pos, "load": "", "i": i})
	return r

func _ship_side(s: Dictionary) -> Vector3:
	var b: RefCounted = s.body
	var xf: Transform3D = b.transform()
	var p: Vector3 = xf * Vector3(b.hull.beam * 0.5 + 2.5, 0.0, 0.0)
	p.y = navy.sea_y
	return p

func _boat_landing(r: Dictionary) -> Vector3:
	var p: Vector3 = (r.landing as Vector3) + (r.face as Vector3) * 2.6
	p.y = navy.sea_y
	return p

func _run_step(r: Dictionary, dt: float) -> void:
	var s: Dictionary = r.ship
	var boat: Dictionary = r.boat
	# The ship weighed and went: the party is recalled at once.
	if String(s.order.get("kind", "")) != "anchor" and boat.state != "home":
		boat.state = "home"
		boat.t = 0.0
		print("sailors: %s weighed anchor; her party is recalled" % s.body.name)
		for m in r.men:
			m.facts = ABOARD
			m.act = -1
			m.load = ""
	match String(boat.state):
		"out":
			if _row(boat, _boat_landing(r), dt):
				boat.state = "in"
				print("sailors: %s's pinnace is alongside the quay; the party goes ashore" % s.body.name)
		"in":
			var aboard: int = r.men.filter(func(m: Dictionary) -> bool: return m.facts & ABOARD).size()
			var carrying: int = r.men.filter(func(m: Dictionary) -> bool: return String(m.load) != "" or int(m.act) == TAKE).size()
			var finished: bool = int(r.left) <= 0 and carrying == 0
			# Off with a full boat, or with the last loads once the whole
			# party is back in her.
			if (boat.load as Array).size() >= BOAT_LOADS or (finished and aboard == PARTY and not (boat.load as Array).is_empty()):
				boat.state = "to_ship"
			elif finished and aboard == PARTY:
				boat.state = "home"
				boat.t = 0.0
		"to_ship":
			if _row(boat, _ship_side(s), dt):
				boat.state = "hoist"
				boat.t = 0.6 * (boat.load as Array).size()
		"hoist":
			boat.t -= dt
			if boat.t <= 0.0:
				for l: String in boat.load:
					if l == "shell": s.shot = minf(float(s.shot) + LOAD_SHARE, 1.0)
					else: s.stores = minf(float(s.stores) + LOAD_SHARE, 1.0)
					trips += 1
				print("sailors: %s hoists in %d loads (stores %.0f%% shot %.0f%%)" % [s.body.name, (boat.load as Array).size(), float(s.stores) * 100.0, float(s.shot) * 100.0])
				boat.load = []
				# The last of it is in and the party with it: the pinnace is
				# hoisted in where she lies, no need to row back for nothing.
				var all_in: bool = r.men.all(func(m: Dictionary) -> bool: return m.facts & ABOARD)
				if int(r.left) <= 0 and all_in:
					(boat.node as Node).queue_free()
					r.done = true
					s.working = false
					print("sailors: %s's party is back aboard" % s.body.name)
					return
				boat.state = "back"
		"back":
			if _row(boat, _boat_landing(r), dt): boat.state = "in"
		"home":
			boat.t = float(boat.t) + dt
			# Back aboard, the pinnace is hoisted in (or given up on after
			# two minutes chasing a ship that has got under way).
			if _row(boat, _ship_side(s), dt) or float(boat.t) > 120.0:
				(boat.node as Node).queue_free()
				r.done = true
				s.working = false
				print("sailors: %s's party is back aboard" % s.body.name)
				return
	for m in r.men: _man_step(r, m, dt)
	var bn: Node3D = boat.node
	var to: Vector3 = boat.get("dir", Vector3.FORWARD)
	var wy := float(navy.water.call((boat.pos as Vector3).x, (boat.pos as Vector3).z))
	bn.transform = Transform3D(Basis.looking_at(to, Vector3.UP), Vector3((boat.pos as Vector3).x, wy, (boat.pos as Vector3).z))

func _row(boat: Dictionary, to: Vector3, dt: float) -> bool:
	var p: Vector3 = boat.pos
	var d := Vector3(to.x - p.x, 0.0, to.z - p.z)
	var l := d.length()
	if l > 0.1: boat.dir = d / l
	if l <= PINNACE * dt:
		boat.pos = to
		return true
	boat.pos = p + d / l * PINNACE * dt
	return false

func _man_step(r: Dictionary, m: Dictionary, dt: float) -> void:
	var boat: Dictionary = r.boat
	var b_in: bool = boat.state == "in"
	var facts: int = (int(m.facts) & ~BOAT_IN) | (BOAT_IN if b_in else 0)
	m.facts = facts
	if facts & ABOARD:
		if boat.node != null: m.pos = (boat.node as Node3D).transform * Vector3(0.0, 0.3, 0.8 * (float(m.i) - 2.0) - 1.0)
	if m.act < 0:
		var goal := STOWED if (int(r.left) > 0 or String(m.load) != "") else ABOARD
		if facts & goal == goal: return
		if boat.state == "home": return
		var key := Vector2i(goal, facts)
		if not _plans.has(key): _plans[key] = Goap.search(goal, facts, ALL, ACTIONS)
		var plan: PackedInt32Array = _plans[key]
		if plan.is_empty(): return
		# Ashore a man only fetches while loads are still wanted.
		if plan[0] == TAKE or plan[0] == GO_DEPOT:
			if int(r.left) <= 0: return
		m.act = plan[0]
		m.t = 0.0
		if m.act == TAKE: r.left = int(r.left) - 1
	_do(r, m, dt)

func _do(r: Dictionary, m: Dictionary, dt: float) -> void:
	var a: int = m.act
	m.t = float(m.t) + dt
	var fin := false
	match a:
		GO_DEPOT:
			fin = _walk(m, (r.depot as Vector3) + _spread(m, 1.2), dt)
		GO_LANDING:
			fin = _walk(m, (r.landing as Vector3) - (r.face as Vector3) * 1.0 + _spread(m, 1.0), dt)
		TAKE:
			fin = m.t > 1.5
			if fin:
				var s: Dictionary = r.ship
				m.load = "shell" if float(s.get("shot", 1.0)) < float(s.get("stores", 1.0)) and randf() < 0.75 else "crate"
		STOW:
			fin = m.t > 1.0
			if fin:
				(r.boat.load as Array).append(m.load)
				m.load = ""
		EMBARK, LAND:
			fin = m.t > 0.8
			if fin and a == LAND:
				m.pos = (r.landing as Vector3) - (r.face as Vector3) * 1.0 + _spread(m, 1.0)
	if fin:
		var row: Array = ACTIONS[a]
		m.facts = (int(m.facts) & ~int(row[3])) | int(row[2])
		if int(m.facts) & STOWED: m.facts = int(m.facts) & ~STOWED
		m.act = -1
		if a == TAKE or a == STOW:
			if a == TAKE: m.facts = int(m.facts) | CARRY
			else: m.facts = int(m.facts) & ~CARRY

func _spread(m: Dictionary, k: float) -> Vector3:
	var i := int(m.i)
	return Vector3(cos(i * 2.4) * k, 0.0, sin(i * 2.4) * k)

func _walk(m: Dictionary, to: Vector3, dt: float) -> bool:
	var p: Vector3 = m.pos
	var d := Vector3(to.x - p.x, 0.0, to.z - p.z)
	var l := d.length()
	var step := WALK * dt
	if l <= step:
		p = Vector3(to.x, 0.0, to.z)
	else:
		p += d / l * step
		m.dir = d / l
	p.y = surface_y(p.x, p.z)
	m.pos = p
	return l <= step

# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	var men: Array = []
	var crates: Array[Transform3D] = []
	var shells: Array[Transform3D] = []
	var piles: Array[Transform3D] = []
	for r in runs:
		piles.append(Transform3D(Basis(), (r.depot as Vector3) + Vector3(0, 0.45, 0)))
		piles.append(Transform3D(Basis(Vector3.UP, 0.4), (r.depot as Vector3) + Vector3(1.5, 0.45, 0.6)))
		for m in r.men: men.append(m)
		var bp: Vector3 = r.boat.pos
		var i := 0
		for l: String in r.boat.load:
			var at := (r.boat.node as Node3D).transform * Vector3((i / 4 - 0.5) * 0.7, 0.75, (i % 4 - 1.5) * 0.8 + 1.0)
			if l == "shell": shells.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))
			else: crates.append(Transform3D(Basis(), at))
			i += 1
	var mm := _people.multimesh
	var cm := _caps.multimesh
	mm.instance_count = men.size()
	cm.instance_count = men.size()
	for i in men.size():
		var m: Dictionary = men[i]
		var p: Vector3 = m.pos
		var dir: Vector3 = m.get("dir", Vector3.FORWARD)
		var walking := int(m.act) == GO_DEPOT or int(m.act) == GO_LANDING
		var bob := absf(sin(float(m.t) * 9.0)) * 0.06 if walking else 0.0
		mm.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0, 0.83 + bob, 0)))
		cm.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0, 1.68 + bob, 0)))
		if String(m.load) != "":
			var at := p + Vector3(0, 1.95 + bob, 0) + dir * 0.1
			if m.load == "shell": shells.append(Transform3D(Basis(Vector3(-dir.z, 0, dir.x), PI * 0.5) if dir.length() > 0.1 else Basis(), p + Vector3(0, 1.1 + bob, 0) + dir * 0.35))
			else: crates.append(Transform3D(Basis.looking_at(dir if dir.length() > 0.1 else Vector3.FORWARD, Vector3.UP), at))
	_fill(_crates, crates)
	_fill(_shells, shells)
	_fill(_piles, piles)

func _fill(mi: MultiMeshInstance3D, xfs: Array[Transform3D]) -> void:
	var mm := mi.multimesh
	mm.instance_count = xfs.size()
	for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
