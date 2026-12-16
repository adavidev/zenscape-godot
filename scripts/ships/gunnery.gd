extends Node3D
## The ships in the land battles (scripts/walkers/walkers.gd `battle`): when
## a battle starts, two of the Navy's men-of-war steam out to a station off
## the coast within gun range of the Rival's camp and bombard its walkers
## and men; the Rival brings two ironclads of its own (grey, red-banded) in
## from the sea to shell the town's side. The two squadrons duel when in
## range: a ship hit often enough is done for (the Rival's founder and sink;
## ours, disabled and burning, limp home). When the battle ends ours return
## to the roads and the Rival's steam off and are gone.
##
## Reads walkers.gd's battle, homes, units and alive(); a shell ashore goes
## through its incoming_shell, and its smoke and
## the camera's "hot spot" through _burst/_puff.
## A few ships and shells, nothing a frame: cheap on the Air.

const GUN_RANGE := 1800.0     # m, at the land
const SHIP_RANGE := 2400.0    # m, at ships
const RELOAD := 10.0          # s a gun (a turret, a battery side)
const SHELL_SPEED := 420.0    # m/s, as drawn
const POWER := 2.5            # walkers.incoming_shell's scale for a heavy gun
const HIT_SHIP := 0.28        # chance a shell at a ship hits her
const HP := 100.0
const OURS := 2
const TRAIN := 0.5            # rad/s a turret trains
const RIVAL_NAMES := ["Vendetta", "Furia", "Saetta", "Tempesta"]
const RIVAL_LIVERY := {"top": Color(0.44, 0.46, 0.48), "bottom": Color(0.32, 0.1, 0.08), "boot": Color(0.22, 0.22, 0.24),
	"funnel": Color(0.84, 0.78, 0.6), "band": Color(0.7, 0.12, 0.1)}

var navy: Node3D
var walkers: Node3D
## Ships in this battle: {s, side, station, reload: Array[float], aim: Array[float]}.
var engaged: Array = []
var _leaving: Array = []      # Rival ships steaming off after a battle
var _sinking: Array = []      # {s, t}
var _shells: Array = []
var _battle_no := -1
var _shell_mesh: SphereMesh
var _rival_n := 0
var shots := 0                # for checks
var hits := 0

func setup(n: Node3D, w: Node3D) -> void:
	navy = n
	walkers = w
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 0.5
	_shell_mesh.height = 1.0
	_shell_mesh.radial_segments = 6
	_shell_mesh.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.14, 0.13)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.2)
	m.emission_energy_multiplier = 1.5
	_shell_mesh.material = m

func _process(delta: float) -> void:
	if navy == null or walkers == null: return
	delta = minf(delta, 0.1)
	var on: bool = walkers.battle and float(walkers._over_t) < 0.0
	# A world map's war (scripts/city/nations.gd): the Navy stands in only
	# when it is your town the landing comes against.
	if on and bool(walkers.get("war")) and int(walkers.get("player_side")) != 0: on = false
	if on and int(walkers.battle_no) != _battle_no: _begin()
	elif not on and not engaged.is_empty(): _end()
	for e: Dictionary in engaged.duplicate(): _fight(e, delta)
	_shell_step(delta)
	_sink_step(delta)
	_leave_step(delta)

# --- the squadrons ---------------------------------------------------------------

## A battleship's belt and casemates stand more than an old ironclad's.
func _hp_of(s: Dictionary) -> float:
	return HP * 1.4 if String(s.kind) == "battleship" else HP

func _begin() -> void:
	_end()
	for s: Dictionary in _leaving: _remove(s)
	_leaving.clear()
	_battle_no = int(walkers.battle_no)
	var homes: Array = walkers.homes
	var front: Vector3 = (homes[0] + homes[1]) * 0.5
	var taken: Array = []
	# Ours: the men-of-war nearest the front.
	var ours: Array = []
	for s: Dictionary in navy.ships:
		if String(s.role) != "navy" or s.get("rival", false) or not String(s.kind) in ["battleship", "ironclad"]: continue
		if String(s.order.get("kind", "")) == "helm": continue
		ours.append(s)
	ours.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.body.pos as Vector3).distance_to(front) < (b.body.pos as Vector3).distance_to(front))
	for s: Dictionary in ours.slice(0, OURS):
		var at := _station(front.lerp(homes[1], 0.5), s.body.hull, taken, s.body.pos)
		if at == Vector3.INF: continue
		taken.append(at)
		s.hp = _hp_of(s)
		_engage(s, 0, at)
		await get_tree().process_frame   # a route search a frame, not all at once
	# Theirs: in from the sea on their side, to a station off the town's.
	for i in 2:
		var off_town := _sea_point(homes[1], homes[0], 1000.0, 2200.0, taken)
		if off_town == Vector3.INF: break
		# She is first seen a few minutes' steaming out beyond it.
		var spawn := _sea_point(homes[1], homes[0], homes[0].distance_to(off_town) + 600.0, homes[0].distance_to(off_town) + 1400.0, taken)
		if spawn == Vector3.INF: spawn = off_town
		var s: Dictionary = navy.add_vessel("ironclad", spawn, atan2(-(homes[0].x - spawn.x), -(homes[0].z - spawn.z)), RIVAL_LIVERY)
		var nm := String(RIVAL_NAMES[_rival_n % RIVAL_NAMES.size()])
		_rival_n += 1
		s.body.name = nm
		s.rival = true
		s.home = spawn
		s.stores = 1.0
		s.shot = 1.0
		s.hp = HP
		var at := _station(front.lerp(homes[0], 0.5), s.body.hull, taken, spawn)
		if at == Vector3.INF: at = spawn
		taken.append(at)
		_engage(s, 1, at)
		await get_tree().process_frame
	var n_ours := engaged.filter(func(e: Dictionary) -> bool: return int(e.side) == 0).size()
	var n_theirs := engaged.size() - n_ours
	if n_ours + n_theirs > 0:
		walkers.say_battle("%d of our men-of-war stand in to bombard; %d Rival ironclads come in from the sea" % [n_ours, n_theirs], front)

func _engage(s: Dictionary, side: int, at: Vector3) -> void:
	s.erase("anchor")
	s.battle = true
	s.t_next = 1.0e9
	navy._go(s, at, "anchor", true)
	var guns := 2
	engaged.append({"s": s, "side": side, "station": at, "reload": [randf_range(2.0, RELOAD), randf_range(4.0, RELOAD + 3.0)].slice(0, guns), "aim": [0.0, PI]})

func _end() -> void:
	for e: Dictionary in engaged:
		var s: Dictionary = e.s
		s.battle = false
		if s.get("rival", false):
			if not s.get("sinking", false):
				navy._go(s, s.home, "stop", true)
				s.leave_t = 0.0
				_leaving.append(s)
		else:
			s.t_next = 60.0
			navy._home(s)
	engaged.clear()

## A deep-water spot within gun range of `target` and clear of `avoid`,
## nearest the target, that a ship at `from` can steam to.
## Water within gun range of `target` for a hull, the nearest to `from`
## (straight-line, a little in favour of the closer rings) that she can reach
## by a water route; INF if none.
func _station(target: Vector3, hull: RefCounted, avoid: Array, from: Vector3) -> Vector3:
	var need: float = navy.need_of(hull) + 2.0
	var cands: Array = []
	var r := 350.0
	while r < GUN_RANGE * 0.75:
		var off := randf() * TAU
		for k in 24:
			var a := off + TAU * k / 24.0
			var p := target + Vector3(cos(a), 0.0, sin(a)) * r
			if not _roomy(p, need, avoid): continue
			cands.append([Vector2(p.x - from.x, p.z - from.z).length() + r * 0.4, p])
		r += 150.0
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for c: Array in cands.slice(0, 6):
		var p: Vector3 = c[1]
		if navy.water_route(from, p, hull).is_empty(): continue
		return Vector3(p.x, navy.sea_y, p.z)
	return Vector3.INF

## Open sea `lo`..`hi` m from `town`, on `side`'s bearing from it.
func _sea_point(side: Vector3, town: Vector3, lo: float, hi: float, avoid: Array) -> Vector3:
	var dir := Vector3(side.x - town.x, 0.0, side.z - town.z).normalized()
	var base := atan2(dir.z, dir.x)
	var r := lo
	while r <= hi:
		for k in 13:
			var a := base + (k / 2) * (0.25 if k % 2 == 0 else -0.25)
			var p := town + Vector3(cos(a), 0.0, sin(a)) * r
			if _roomy(p, 14.0, avoid): return Vector3(p.x, navy.sea_y, p.z)
		r += 200.0
	return Vector3.INF

func _roomy(p: Vector3, need: float, avoid: Array) -> bool:
	for o: Vector3 in avoid:
		if Vector2(o.x - p.x, o.z - p.z).length() < 240.0: return false
	for q: Vector3 in [Vector3.ZERO, Vector3(70, 0, 0), Vector3(-70, 0, 0), Vector3(0, 0, 70), Vector3(0, 0, -70)]:
		if not navy.passable(p.x + q.x, p.z + q.z, need): return false
	return true

# --- the guns --------------------------------------------------------------------

func _fight(e: Dictionary, delta: float) -> void:
	var s: Dictionary = e.s
	if not navy.ships.has(s) or s.get("sinking", false) or s.get("disabled", false):
		engaged.erase(e)
		return
	if String(s.order.get("kind", "")) == "anchor": s.t_next = 1.0e9
	var pos: Vector3 = s.body.pos
	var model: Node3D = s.model
	var turrets: Array = model.get("turrets") if model.get("turrets") != null else []
	var rel: Array = e.reload
	for g in rel.size():
		rel[g] = float(rel[g]) - delta
		var t := _target_for(e, pos)
		if t.is_empty(): continue
		var aim_at: Vector3 = t.at
		# A turret trains round to bear before it fires.
		var ready := true
		if g < turrets.size():
			var tn: Node3D = turrets[g]
			var local: Vector3 = model.global_transform.affine_inverse() * aim_at - tn.position
			var want := atan2(-local.x, -local.z)
			var err := wrapf(want - tn.rotation.y, -PI, PI)
			tn.rotation.y = wrapf(tn.rotation.y + clampf(err, -TRAIN * delta, TRAIN * delta), -PI, PI)
			ready = absf(err) < 0.08
		if float(rel[g]) > 0.0 or not ready: continue
		rel[g] = RELOAD * randf_range(0.85, 1.2)
		var from: Vector3
		if g < turrets.size():
			from = (turrets[g] as Node3D).global_transform * Vector3(0.0, 3.0, -15.0)
		else:
			var side_x: float = (float(s.body.hull.beam) * 0.5 + 1.0) * (1.0 if model.global_transform.basis.x.dot(aim_at - pos) > 0.0 else -1.0)
			from = model.global_transform * Vector3(side_x, float(s.body.hull.freeboard) + 1.5, -6.0 + 12.0 * g)
		_fire(e, from, t)

## What a gun of hers shoots at: a Rival ship in range now and then, else a
## walker (most often) or a man ashore within range.
func _target_for(e: Dictionary, pos: Vector3) -> Dictionary:
	var side := int(e.side)
	var ships: Array = []
	for o: Dictionary in engaged:
		if int(o.side) == side or o.s.get("sinking", false): continue
		if (o.s.body.pos as Vector3).distance_to(pos) < SHIP_RANGE: ships.append(o)
	var walkers_in: Array = []
	var men: Array = []
	for u: Dictionary in walkers.units:
		if u.dead or int(u.side) == side: continue
		if Vector2(u.pos.x - pos.x, u.pos.z - pos.z).length() > GUN_RANGE: continue
		if u.kind == "walker": walkers_in.append(u)
		else: men.append(u)
	# The Navy's first business is the Rival's ships; both concentrate on the
	# most hurt of them.
	if not ships.is_empty() and (randf() < (0.6 if side == 0 else 0.45) or (walkers_in.is_empty() and men.is_empty())):
		var o: Dictionary = ships[0]
		for c: Dictionary in ships:
			if float(c.s.get("hp", HP)) < float(o.s.get("hp", HP)): o = c
		return {"ship": o, "at": o.s.body.pos}
	if not walkers_in.is_empty() and (men.is_empty() or randf() < 0.6):
		var u: Dictionary = walkers_in[randi() % walkers_in.size()]
		return {"unit": u, "at": u.pos}
	if not men.is_empty():
		var u: Dictionary = men[randi() % men.size()]
		return {"unit": u, "at": u.pos}
	return {}

func _fire(e: Dictionary, from: Vector3, t: Dictionary) -> void:
	shots += 1
	var aim: Vector3 = t.at
	var d := Vector2(aim.x - from.x, aim.z - from.z).length()
	var to: Vector3
	var hit := false
	if t.has("ship"):
		var o: Dictionary = t.ship
		var stopped: bool = absf(float(o.s.body.speed_ahead())) < 1.0
		hit = randf() < HIT_SHIP * (1.5 if stopped else 1.0) * clampf(1.6 - d / SHIP_RANGE, 0.5, 1.3)
		if hit:
			to = aim + Vector3(randf_range(-4, 4), 3.0, randf_range(-12, 12))
		else:
			var a := randf() * TAU
			to = aim + Vector3(cos(a), 0, sin(a)) * randf_range(25.0, 70.0)
			to.y = navy.sea_y
	else:
		# Ashore a heavy shell lands within the spread of the guns at that range.
		var spread := 8.0 + d * 0.012
		var a := randf() * TAU
		to = aim + Vector3(cos(a), 0, sin(a)) * spread * sqrt(randf())
		to.y = maxf(float(walkers.map.ground_y(to.x, to.z)), navy.sea_y)
	var node := MeshInstance3D.new()
	node.mesh = _shell_mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = from
	var dist := from.distance_to(to)
	_shells.append({"node": node, "from": from, "to": to, "t": 0.0, "dur": maxf(dist / SHELL_SPEED, 0.3), "arc": dist * 0.09,
		"side": int(e.side), "ship": t.get("ship", {}), "hit": hit})
	walkers._puff(from, 1.7, Color(0.88, 0.86, 0.8, 0.85), 2.0, 5)
	walkers._puff(from, 1.0, Color(1.0, 0.62, 0.25, 0.95), 0.3, 3)

func _shell_step(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var sh: Dictionary = _shells[i]
		sh.t = float(sh.t) + delta / float(sh.dur)
		var k := minf(float(sh.t), 1.0)
		var p: Vector3 = (sh.from as Vector3).lerp(sh.to, k) + Vector3.UP * sin(k * PI) * float(sh.arc)
		(sh.node as Node3D).global_position = p
		if k < 1.0: continue
		(sh.node as Node).queue_free()
		_shells.remove_at(i)
		_land(sh)

func _land(sh: Dictionary) -> void:
	var at: Vector3 = sh.to
	var o: Dictionary = sh.ship
	if not o.is_empty():
		if bool(sh.hit) and navy.ships.has(o.s):
			hits += 1
			walkers._burst(at, true, 1.6)
			walkers._puff(at, 1.6, Color(1.0, 0.55, 0.2, 0.9), 1.0, 8)
			_ship_hurt(o, randf_range(9.0, 14.0))
		else:
			_splash(at)
		return
	var wet: bool = float(walkers.map.ground_y(at.x, at.z)) < navy.sea_y - 0.2
	if wet:
		_splash(at)
		return
	# The walkers' shell code: blast, splash on men, crater, cook-offs.
	var direct := {}
	for u: Dictionary in walkers.units:
		if not u.dead and int(u.side) != int(sh.side) and u.kind == "walker" and Vector2(u.pos.x - at.x, u.pos.z - at.z).length() < 3.0: direct = u
	walkers.incoming_shell(at, POWER, direct)

func _splash(at: Vector3) -> void:
	walkers._puff(Vector3(at.x, navy.sea_y, at.z), 2.0, Color(0.92, 0.95, 0.97, 0.9), 1.3, 6)

func _ship_hurt(o: Dictionary, dmg: float) -> void:
	var s: Dictionary = o.s
	if s.get("sinking", false) or s.get("disabled", false): return
	s.hp = float(s.get("hp", HP)) - dmg
	if float(s.hp) > 0.0: return
	var at: Vector3 = s.body.pos
	if s.get("rival", false):
		s.sinking = true
		s.battle = false
		s.order = {"kind": "stop"}
		_sinking.append({"s": s, "t": 0.0})
		walkers.say_battle("The Rival's %s is hit again and again: she is going down" % String(s.body.name), at)
	else:
		s.disabled = true
		s.battle = false
		s.t_next = 60.0
		navy._home(s)
		walkers.say_battle("Our %s is badly hit and burning; she makes for the roads" % String(s.body.name), at)
	engaged.erase(o)

# --- sinking and leaving ------------------------------------------------------------

func _sink_step(delta: float) -> void:
	for i in range(_sinking.size() - 1, -1, -1):
		var k: Dictionary = _sinking[i]
		k.t = float(k.t) + delta
		var s: Dictionary = k.s
		if not navy.ships.has(s):
			_sinking.remove_at(i)
			continue
		var b: RefCounted = s.body
		# She floods from aft forward, and down she goes by the stern.
		var f: PackedFloat32Array = b.flood
		var n := f.size()
		for c in n:
			var aft := 1.0 - float(c) / maxf(n - 1, 1)
			f[c] = clampf(float(k.t) / 40.0 * (0.6 + 0.8 * aft), 0.0, 0.97)
		b.flood = f
		if int(k.t * 2.0) != int((k.t - delta) * 2.0):
			walkers._puff(b.pos + Vector3.UP * 4.0, 2.0, Color(0.15, 0.14, 0.13, 0.8), 3.0, 8)
		if float(k.t) > 75.0 or (b.pos as Vector3).y < navy.sea_y - 12.0:
			_remove(s)
			_sinking.remove_at(i)
	# Our burning ships smoke all the way home.
	for s: Dictionary in navy.ships:
		if s.get("disabled", false):
			if randf() < delta * 0.6: walkers._puff((s.body.pos as Vector3) + Vector3.UP * 6.0, 1.6, Color(0.12, 0.11, 0.1, 0.75), 3.0, 6)
			if String(s.order.get("kind", "")) == "anchor":
				s.disabled = false
				s.hp = _hp_of(s)

func _leave_step(delta: float) -> void:
	for i in range(_leaving.size() - 1, -1, -1):
		var s: Dictionary = _leaving[i]
		s.leave_t = float(s.get("leave_t", 0.0)) + delta
		var far := (s.body.pos as Vector3).distance_to(s.home) < 200.0
		if far or float(s.leave_t) > 150.0 or not navy.ships.has(s):
			_remove(s)
			_leaving.remove_at(i)

func _remove(s: Dictionary) -> void:
	if not navy.ships.has(s): return
	navy.remove_vessel(s)
