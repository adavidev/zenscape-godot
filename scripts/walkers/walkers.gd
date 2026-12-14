extends Node3D
## Walking ironclads under RTS orders (walker_model.gd draws one).
##
## Yours start as a platoon by the town; a rival's raiding column walks in
## from the far side of the island now and then, shelling your walkers and
## then the town's buildings. Orders, with no building tool in hand:
##   left drag      box-select your walkers (Shift adds)
##   left click     select one (Shift adds/removes), on empty ground clears
##   right click    move there in formation; on an enemy, attack it
##   Ctrl+right     attack-move: walk there, fighting whatever comes in range
##   Ctrl+A         select all yours, Esc deselects, V raises a new walker at
##                  the town (stone, wood and coin from the town's stores)
## Walkers pick their way round water, cliffs and buildings on a coarse grid
## (AStarGrid2D, 2x2 map cells a node); idle ones fire at anything in range.

const Model = preload("res://scripts/walkers/walker_model.gd")

const K := 2                 # map cells per path node
const SPEED := 7.0           # m/s on the flat
const TURN := 1.1            # rad/s
const TURRET_TURN := 1.6
const RANGE := 150.0
const RELOAD := 4.0
const SHELL_SPEED := 130.0
const HP := 100.0
const SPACING := 12.0
const MAX_SLOPE := 34.0
const WADE := -1.2           # deepest water a walker wades (m below sea)
const RAID_FIRST := 75.0     # s until the first raid
const RAID_EVERY := 180.0
const COST := {"stone": 80.0, "wood": 40.0, "coin": 30.0}
const BUILDING_HITS := 4     # shell hits that bring a building down

var map: RefCounted
var sim: RefCounted
var cam: Camera3D
var units: Array = []
var selected: Array = []
var home := Vector3.ZERO
var raids := true
var _next_id := 1
var _astar := AStarGrid2D.new()
var _gw := 0
var _gh := 0
var _shells: Array = []
var _fx: Array = []
var _marks: Array = []
var _raid_t := RAID_FIRST
var _raid_spots: Array[Vector2i] = []
var _bhits := {}
var _overlay: Control
var _drag_from := Vector2.ZERO
var _dragging := false
var _drag_to := Vector2.ZERO
var _ground: Callable
var _shell_mesh: SphereMesh
var _ring_mesh: TorusMesh
var _ring_mats := {}
var log_events := false

signal said(text: String)

func setup(m: RefCounted, s: RefCounted, camera: Camera3D, centre: Vector3) -> void:
	map = m
	sim = s
	cam = camera
	home = centre
	_ground = func(x: float, z: float) -> float: return float(map.ground_y(x, z))
	_gw = int(map.width) / K
	_gh = int(map.height) / K
	_astar.region = Rect2i(0, 0, _gw, _gh)
	_astar.cell_size = Vector2(1, 1)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for j in _gh:
		for i in _gw:
			var n := Vector2i(i, j)
			_astar.set_point_solid(n, not _land_ok(n))
			if not _astar.is_point_solid(n):
				var sl := 0.0
				for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					sl = maxf(sl, float(map.slope_at(n * K + d)))
				_astar.set_point_weight_scale(n, 1.0 + sl / 15.0)
	for b: Dictionary in sim.buildings.values(): _mark_building(b, true)
	sim.placed.connect(func(b: Dictionary) -> void: _mark_building(b, true))
	sim.removed.connect(func(b: Dictionary) -> void: _mark_building(b, false))
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 0.35
	_shell_mesh.height = 0.7
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.8, 0.45)
	_shell_mesh.material = sm
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 5.0
	_ring_mesh.outer_radius = 5.5
	_ring_mesh.rings = 32
	_ring_mesh.ring_segments = 4
	for k: String in ["sel", "foe", "move", "attack"]:
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.no_depth_test = true
		rm.albedo_color = {"sel": Color(0.45, 1.0, 0.45, 0.85), "foe": Color(1.0, 0.35, 0.25, 0.85),
			"move": Color(0.55, 0.9, 1.0, 0.9), "attack": Color(1.0, 0.45, 0.3, 0.9)}[k]
		_ring_mats[k] = rm
	_find_raid_spots()

func set_overlay_layer(layer: CanvasLayer) -> void:
	_overlay = _Overlay.new()
	_overlay.walkers = self
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)

# --- the grid ---------------------------------------------------------------

func _land_ok(n: Vector2i) -> bool:
	for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var c := n * K + d
		if not map.inside(c): return false
		if float(map.height_at(c)) < WADE: return false
		if float(map.slope_at(c)) > MAX_SLOPE: return false
	return true

func _mark_building(b: Dictionary, solid: bool) -> void:
	var r: Rect2i = b.rect
	for j in range(r.position.y / K, (r.end.y - 1) / K + 1):
		for i in range(r.position.x / K, (r.end.x - 1) / K + 1):
			var n := Vector2i(i, j)
			if not _astar.is_in_boundsv(n): continue
			_astar.set_point_solid(n, solid or not _land_ok(n))
	if not solid: _bhits.erase(int(b.id))

func node_of(p: Vector3) -> Vector2i:
	var c: Vector2i = map.cell_at(p)
	return Vector2i(clampi(c.x / K, 0, _gw - 1), clampi(c.y / K, 0, _gh - 1))

func world_of(n: Vector2i) -> Vector3:
	var p: Vector3 = map.world_at(n * K)
	p.x += float(map.cell_size) * 0.5 * (K - 1)
	p.z += float(map.cell_size) * 0.5 * (K - 1)
	p.y = float(map.ground_y(p.x, p.z))
	return p

func walkable(p: Vector3) -> bool:
	var n := node_of(p)
	return not _astar.is_point_solid(n)

func _nearest_open(n: Vector2i, reach := 14) -> Vector2i:
	if _astar.is_in_boundsv(n) and not _astar.is_point_solid(n): return n
	for r in range(1, reach + 1):
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				if maxi(absi(i), absi(j)) != r: continue
				var m := n + Vector2i(i, j)
				if _astar.is_in_boundsv(m) and not _astar.is_point_solid(m): return m
	return Vector2i(-1, -1)

func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _nearest_open(node_of(from), 4)
	var b := _nearest_open(node_of(to))
	var out := PackedVector3Array()
	if a.x < 0 or b.x < 0: return out
	var ids := _astar.get_id_path(a, b, true)
	# Thin it: keep the corners only.
	var last_d := Vector2i.ZERO
	for i in ids.size():
		if i == 0: continue
		var d: Vector2i = ids[i] - ids[i - 1]
		if i > 1 and d == last_d: out[out.size() - 1] = world_of(ids[i])
		else: out.append(world_of(ids[i]))
		last_d = d
	if not out.is_empty() and b == node_of(to): out[out.size() - 1] = Vector3(to.x, float(map.ground_y(to.x, to.z)), to.z)
	return out

## The rival's way in: open ground on your walkers' walk island, 350-700 m
## from the town, far from your buildings.
func _find_raid_spots() -> void:
	var start := _nearest_open(node_of(home))
	if start.x < 0: return
	var dist := PackedInt32Array()
	dist.resize(_gw * _gh)
	dist.fill(-1)
	var q: Array[Vector2i] = [start]
	dist[start.y * _gw + start.x] = 0
	var head := 0
	while head < q.size():
		var n: Vector2i = q[head]
		head += 1
		var d0 := dist[n.y * _gw + n.x]
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m := n + s
			if not _astar.is_in_boundsv(m) or _astar.is_point_solid(m): continue
			if dist[m.y * _gw + m.x] >= 0: continue
			dist[m.y * _gw + m.x] = d0 + 1
			q.append(m)
	var cell_m := float(map.cell_size) * K
	var best: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	for n: Vector2i in q:
		var m := float(dist[n.y * _gw + n.x]) * cell_m
		var straight := world_of(n).distance_to(home)
		if straight > 350.0 and m < 900.0: best.append(n)
		elif straight > 200.0: far.append(n)
	_raid_spots = best if not best.is_empty() else far

# --- units ------------------------------------------------------------------

func spawn(side: int, at: Vector3, yaw := 0.0) -> Dictionary:
	var model := Model.new()
	model.build("navy" if side == 0 else "rival")
	add_child(model)
	model.yaw = yaw
	at.y = float(map.ground_y(at.x, at.z))
	model.global_position = at
	model.settle(_ground)
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_mats.sel if side == 0 else _ring_mats.foe
	ring.visible = false
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(ring)
	var u := {"id": _next_id, "side": side, "model": model, "pos": at, "yaw": yaw, "vel": Vector3.ZERO,
		"hp": HP, "path": PackedVector3Array(), "mode": "idle", "target": 0, "reload": randf() * RELOAD,
		"ring": ring, "dead": false, "dead_t": 0.0, "goal": at, "stuck": 0.0}
	_next_id += 1
	units.append(u)
	return u

## The starting platoon, in a line by the town.
func spawn_platoon(n := 4) -> int:
	var c := _nearest_open(node_of(home))
	if c.x < 0: return 0
	var made := 0
	for i in n * 4:
		if made >= n: break
		var off := Vector3((i % 4 - 1.5) * SPACING, 0.0, (i / 4) * SPACING + 18.0)
		var p := world_of(c) + off
		if not walkable(p): continue
		spawn(0, p, PI)
		made += 1
	return made

## V: a new walker by the town, if the stores can pay.
func raise_walker() -> String:
	for k: String in COST:
		if float(sim.goods.get(k, 0.0)) < float(COST[k]):
			return "A walker needs %d stone, %d wood and %d coin" % [COST.stone, COST.wood, COST.coin]
	var c := _nearest_open(node_of(home + Vector3(0, 0, 24)))
	if c.x < 0: return "No open ground by the town"
	for k: String in COST: sim.goods[k] = float(sim.goods[k]) - float(COST[k])
	var u := spawn(0, world_of(c), PI)
	select([u], false)
	return "A walker steams out of the town"

func by_id(id: int) -> Dictionary:
	for u: Dictionary in units:
		if int(u.id) == id: return u
	return {}

func alive(side: int) -> Array:
	return units.filter(func(u: Dictionary) -> bool: return int(u.side) == side and not u.dead)

# --- orders -----------------------------------------------------------------

func select(list: Array, add: bool) -> void:
	if not add:
		for u: Dictionary in selected: (u.ring as MeshInstance3D).visible = false
		selected.clear()
	for u: Dictionary in list:
		if u.dead or int(u.side) != 0 or selected.has(u): continue
		selected.append(u)
		(u.ring as MeshInstance3D).visible = true

func _screen_of(u: Dictionary) -> Variant:
	var p: Vector3 = u.model.global_position + Vector3.UP * 5.0
	if cam.is_position_behind(p): return null
	return cam.unproject_position(p)

func unit_at(screen: Vector2, side := -1) -> Dictionary:
	var best := {}
	var bd := 36.0
	for u: Dictionary in units:
		if u.dead or (side >= 0 and int(u.side) != side): continue
		var s: Variant = _screen_of(u)
		if s == null: continue
		var d := (s as Vector2).distance_to(screen)
		var reach := bd * clampf(240.0 / maxf(cam.global_position.distance_to(u.pos), 1.0), 0.6, 2.5)
		if d < reach and d < bd * 2.5:
			bd = d
			best = u
	return best

## Moves the selection to `to` in a block facing the way they go.
func order_move(to: Vector3, attack_move := false) -> void:
	if selected.is_empty(): return
	var mid := Vector3.ZERO
	for u: Dictionary in selected: mid += u.pos
	mid /= selected.size()
	var fwd := Vector3(to.x - mid.x, 0.0, to.z - mid.z)
	fwd = fwd.normalized() if fwd.length() > 1.0 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	var n := selected.size()
	var cols := ceili(sqrt(n * 2.0))
	var rows := ceili(float(n) / cols)
	var slots: Array[Vector3] = []
	for i in n:
		var col := i % cols
		var row := i / cols
		var in_row := mini(cols, n - row * cols)
		slots.append(to + right * (col - (in_row - 1) * 0.5) * SPACING - fwd * (row - (rows - 1) * 0.5) * SPACING)
	# Left-hand walkers to left-hand slots, front ones to the front.
	var order := selected.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.pos as Vector3).dot(right) - (a.pos as Vector3).dot(fwd) * 0.01 < (b.pos as Vector3).dot(right) - (b.pos as Vector3).dot(fwd) * 0.01)
	for i in n:
		var u: Dictionary = order[i]
		_send(u, slots[i], "amove" if attack_move else "move")
	_mark(to, "attack" if attack_move else "move")

func order_attack(target: Dictionary) -> void:
	for u: Dictionary in selected:
		u.mode = "attack"
		u.target = target.id
		u.path = PackedVector3Array()
		u.goal = target.pos
	_mark(target.pos, "attack")

func _send(u: Dictionary, to: Vector3, mode: String) -> void:
	u.mode = mode
	u.goal = to
	u.target = 0
	u.path = _path(u.pos, to)
	u.stuck = 0.0
	if u.path.is_empty(): u.mode = "idle"

func _mark(at: Vector3, kind: String) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _ring_mesh
	m.material_override = _ring_mats[kind]
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = Vector3(at.x, float(map.ground_y(at.x, at.z)) + 0.4, at.z)
	_marks.append({"node": m, "t": 0.0})

## The city's input: returns true when the walkers took the event.
func handle(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_A and e.ctrl_pressed:
			select(alive(0), false)
			return true
		if e.physical_keycode == KEY_ESCAPE and not selected.is_empty():
			select([], false)
			return true
		if e.physical_keycode == KEY_V:
			said.emit(raise_walker())
			return true
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_dragging = true
			_drag_from = e.position
			_drag_to = e.position
			return false
		if not _dragging: return false
		_dragging = false
		var add: bool = e.shift_pressed
		if _drag_from.distance_to(e.position) > 8.0:
			var r := Rect2(_drag_from, Vector2.ZERO).expand(e.position)
			var got := []
			for u: Dictionary in alive(0):
				var s: Variant = _screen_of(u)
				if s != null and r.has_point(s): got.append(u)
			select(got, add)
			return true
		var hit := unit_at(e.position, 0)
		if not hit.is_empty():
			if add and selected.has(hit):
				selected.erase(hit)
				(hit.ring as MeshInstance3D).visible = false
			else: select([hit], add)
			return true
		if not add and not selected.is_empty():
			select([], false)
		return false
	if e is InputEventMouseMotion and _dragging:
		_drag_to = e.position
		return _drag_from.distance_to(_drag_to) > 8.0
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and not e.pressed:
		if selected.is_empty() or (cam.get("orbited") == true): return false
		var foe := unit_at(e.position, 1)
		if not foe.is_empty():
			order_attack(foe)
			return true
		var p: Variant = cam.call("ground_hit", e.position)
		if p == null: return false
		order_move(p, e.ctrl_pressed)
		return true
	return false

func drag_rect() -> Variant:
	if not _dragging or _drag_from.distance_to(_drag_to) <= 8.0: return null
	return Rect2(_drag_from, Vector2.ZERO).expand(_drag_to)

# --- the step ---------------------------------------------------------------

func _process(delta: float) -> void:
	if map == null: return
	delta = minf(delta, 0.1)
	if raids: _raid_step(delta)
	for u: Dictionary in units:
		if u.dead:
			u.dead_t += delta
			u.model.step(delta, Vector3.ZERO, _ground)
			continue
		_think(u, delta)
		_move(u, delta)
		_aim_and_fire(u, delta)
		var model: Node3D = u.model
		model.global_position = u.pos
		model.yaw = u.yaw
		model.step(delta, u.vel, _ground)
		if (u.ring as MeshInstance3D).visible:
			(u.ring as MeshInstance3D).global_transform = Transform3D(Basis(), u.pos + Vector3.UP * 0.5)
	_shell_step(delta)
	_fx_step(delta)
	for i in range(_marks.size() - 1, -1, -1):
		var m: Dictionary = _marks[i]
		m.t += delta
		var n: MeshInstance3D = m.node
		n.scale = Vector3.ONE * (1.0 - m.t * 0.6)
		if m.t > 1.0:
			n.queue_free()
			_marks.remove_at(i)
	# Drop wrecks after a while.
	for i in range(units.size() - 1, -1, -1):
		if units[i].dead and units[i].dead_t > 120.0:
			(units[i].model as Node3D).queue_free()
			units.remove_at(i)
	if _overlay != null: _overlay.queue_redraw()

func _think(u: Dictionary, delta: float) -> void:
	var foe := _nearest_foe(u, RANGE)
	if u.mode == "attack":
		var t := by_id(int(u.target))
		if t.is_empty() or t.dead:
			u.mode = "idle"
			u.path = PackedVector3Array()
			return
		var d := (t.pos as Vector3).distance_to(u.pos)
		if d < RANGE * 0.85:
			u.path = PackedVector3Array()
		elif u.path.is_empty() or (t.pos as Vector3).distance_to(u.goal) > 20.0:
			u.goal = t.pos
			u.path = _path(u.pos, t.pos)
	# Attack-moving: stop to fight whatever is in range, then walk on.
	u["path_hold"] = u.mode == "amove" and not foe.is_empty()

func _nearest_foe(u: Dictionary, reach: float) -> Dictionary:
	var best := {}
	var bd := reach
	for o: Dictionary in units:
		if o.dead or int(o.side) == int(u.side): continue
		var d := (o.pos as Vector3).distance_to(u.pos)
		if d < bd:
			bd = d
			best = o
	return best

func _move(u: Dictionary, delta: float) -> void:
	var path: PackedVector3Array = u.path
	var want := Vector3.ZERO
	var hold: bool = u.get("path_hold", false) and u.mode == "amove"
	if not path.is_empty() and not hold:
		var wp := path[0]
		var to := Vector3(wp.x - u.pos.x, 0.0, wp.z - u.pos.z)
		var reach := 3.0 if path.size() == 1 else 7.0
		if to.length() < reach:
			path.remove_at(0)
			u.path = path
			if path.is_empty():
				if u.mode != "attack": u.mode = "idle"
		else:
			want = to.normalized()
	# Turn to face the way, then walk; slow on a slope or when not yet facing.
	var speed := 0.0
	if want != Vector3.ZERO:
		var face := atan2(-want.x, -want.z)
		var dy := wrapf(face - float(u.yaw), -PI, PI)
		u.yaw = float(u.yaw) + clampf(dy, -TURN * delta, TURN * delta)
		var facing := maxf(cos(dy), 0.0)
		var sl := float(map.slope_at(map.cell_at(u.pos)))
		speed = SPEED * facing * facing * clampf(1.1 - sl / 60.0, 0.4, 1.0)
	var fwd := Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw)))
	var v := fwd * speed
	# Keep apart from each other.
	for o: Dictionary in units:
		if o == u or o.dead: continue
		var d := Vector3(u.pos.x - o.pos.x, 0.0, u.pos.z - o.pos.z)
		var l := d.length()
		if l < SPACING * 0.8 and l > 0.01:
			v += d / l * (SPACING * 0.8 - l) * 0.8
	var next: Vector3 = u.pos + v * delta
	if not walkable(next):
		# Slide along whichever axis is open.
		var nx := Vector3(next.x, 0.0, u.pos.z)
		var nz := Vector3(u.pos.x, 0.0, next.z)
		if walkable(nx): next = nx
		elif walkable(nz): next = nz
		else: next = u.pos
	next.y = float(map.ground_y(next.x, next.z))
	u.vel = (next - u.pos) / maxf(delta, 0.001)
	u.vel.y = 0.0
	# Re-plan if stuck on the way.
	if want != Vector3.ZERO and u.vel.length() < 0.3:
		u.stuck = float(u.stuck) + delta
		if u.stuck > 3.0:
			u.stuck = 0.0
			u.path = _path(next, u.goal)
			if (u.path as PackedVector3Array).is_empty() and u.mode != "attack": u.mode = "idle"
	else:
		u.stuck = 0.0
	u.pos = next

func _aim_and_fire(u: Dictionary, delta: float) -> void:
	u.reload = maxf(float(u.reload) - delta, 0.0)
	var target := {}
	if u.mode == "attack": target = by_id(int(u.target))
	if target.is_empty() or (target.pos as Vector3).distance_to(u.pos) > RANGE: target = _nearest_foe(u, RANGE)
	var model: Node3D = u.model
	var aim_at := Vector3.ZERO
	var building := {}
	if target.is_empty() and int(u.side) == 1:
		building = _building_in_range(u)
		if not building.is_empty(): aim_at = _building_pos(building)
	elif not target.is_empty():
		aim_at = target.pos
	var want := 0.0
	if aim_at != Vector3.ZERO:
		var d := aim_at - (u.pos as Vector3)
		want = wrapf(atan2(-d.x, -d.z) - float(u.yaw), -PI, PI)
		model.gun_pitch = clampf(Vector2(d.x, d.z).length() * 0.0012 + atan2(d.y, Vector2(d.x, d.z).length()), -0.1, 0.35)
	else:
		model.gun_pitch = lerpf(model.gun_pitch, 0.0, delta)
	var err := wrapf(want - model.turret_yaw, -PI, PI)
	model.turret_yaw = wrapf(model.turret_yaw + clampf(err, -TURRET_TURN * delta, TURRET_TURN * delta), -PI, PI)
	if aim_at == Vector3.ZERO or absf(err) > 0.06 or u.reload > 0.0: return
	u.reload = RELOAD * randf_range(0.9, 1.15)
	model.fire()
	var from: Vector3 = (model.muzzle as Node3D).global_position
	var moving: bool = not target.is_empty() and (target.vel as Vector3).length() > 0.5
	var hit := randf() < (0.5 if moving else 0.72)
	var to := aim_at + Vector3.UP * 2.5
	if not hit:
		to += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(6.0, 14.0)
		to.y = float(map.ground_y(to.x, to.z))
	var shell := MeshInstance3D.new()
	shell.mesh = _shell_mesh
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	shell.global_position = from
	var dist := from.distance_to(to)
	_shells.append({"node": shell, "from": from, "to": to, "t": 0.0, "dur": maxf(dist / SHELL_SPEED, 0.15),
		"arc": dist * 0.06, "hit": hit, "target": int(target.get("id", 0)), "building": int(building.get("id", -1))})
	_puff(from, 1.0, Color(0.85, 0.82, 0.75, 0.8))

func _building_in_range(u: Dictionary) -> Dictionary:
	var best := {}
	var bd := RANGE * 0.9
	for b: Dictionary in sim.buildings.values():
		var d := _building_pos(b).distance_to(u.pos)
		if d < bd:
			bd = d
			best = b
	return best

func _building_pos(b: Dictionary) -> Vector3:
	var r: Rect2i = b.rect
	var c := r.position + r.size / 2
	var p: Vector3 = map.world_at(c)
	return p

func _shell_step(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var s: Dictionary = _shells[i]
		s.t += delta / float(s.dur)
		var k := minf(float(s.t), 1.0)
		var p: Vector3 = (s.from as Vector3).lerp(s.to, k) + Vector3.UP * sin(k * PI) * float(s.arc)
		(s.node as Node3D).global_position = p
		if k < 1.0: continue
		(s.node as Node3D).queue_free()
		_shells.remove_at(i)
		_burst(s.to, bool(s.hit))
		if not s.hit: continue
		var t := by_id(int(s.target))
		if not t.is_empty() and not t.dead:
			t.hp = float(t.hp) - randf_range(18.0, 26.0)
			if t.hp <= 0.0: _kill(t)
		elif int(s.building) >= 0 and sim.buildings.has(int(s.building)):
			var bid := int(s.building)
			_bhits[bid] = int(_bhits.get(bid, 0)) + 1
			if _bhits[bid] >= BUILDING_HITS:
				var b: Dictionary = sim.buildings[bid]
				said.emit("Raiders shelled a %s to rubble" % String(b.kind).replace("_", " "))
				sim.demolish((b.rect as Rect2i).position)

func _kill(u: Dictionary) -> void:
	u.dead = true
	u.dead_t = 0.0
	u.path = PackedVector3Array()
	u.vel = Vector3.ZERO
	(u.ring as MeshInstance3D).visible = false
	selected.erase(u)
	(u.model as Node3D).call("wreck")
	_burst(u.pos + Vector3.UP * 5.0, true, 2.2)
	said.emit("Our walker is down" if int(u.side) == 0 else "A raiding walker is wrecked")

func _burst(at: Vector3, big: bool, size := 1.0) -> void:
	_puff(at, (2.2 if big else 1.4) * size, Color(0.25, 0.22, 0.2, 0.85))
	if big: _puff(at + Vector3.UP, 1.2 * size, Color(1.0, 0.6, 0.25, 0.9), 0.5)

func _puff(at: Vector3, size: float, col: Color, life := 2.2) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 60.0
	p.gravity = Vector3(0, 0.8, 0)
	p.initial_velocity_min = 2.0 * size
	p.initial_velocity_max = 5.0 * size
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 1.5 * size
	p.scale_amount_max = 2.6 * size
	var ramp := Gradient.new()
	ramp.set_color(0, col)
	ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = ramp
	p.mesh = Model.puff_mesh()
	add_child(p)
	p.global_position = at
	p.emitting = true
	_fx.append({"node": p, "t": life + 0.5})

func _fx_step(delta: float) -> void:
	for i in range(_fx.size() - 1, -1, -1):
		_fx[i].t -= delta
		if _fx[i].t <= 0.0:
			(_fx[i].node as Node).queue_free()
			_fx.remove_at(i)

# --- raids ------------------------------------------------------------------

func _raid_step(delta: float) -> void:
	_raid_t -= delta
	if _raid_t > 0.0: return
	_raid_t = RAID_EVERY
	if alive(1).size() >= 3 or _raid_spots.is_empty(): return
	raid(2 + int(randf() < 0.4))

## Sends `n` rival walkers in from a far spot, attack-moving on the town.
func raid(n: int) -> int:
	if _raid_spots.is_empty(): return 0
	var c: Vector2i = _raid_spots[randi() % _raid_spots.size()]
	var p := world_of(c)
	var made := 0
	for i in n:
		var q := p + Vector3((i - (n - 1) * 0.5) * SPACING, 0.0, 0.0)
		if not walkable(q): q = p + Vector3(0, 0, i * SPACING)
		var d := home - q
		var u := spawn(1, q, atan2(-d.x, -d.z))
		_send(u, home + Vector3(randf_range(-20, 20), 0, randf_range(-20, 20)), "amove")
		made += 1
	said.emit("Raiders! %d walkers coming in from the %s" % [made, _bearing(p)])
	if log_events: print("walkers: raid of %d at %s" % [made, p])
	return made

func _bearing(p: Vector3) -> String:
	var d := p - home
	var a := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][int(round(a / 45.0)) % 8]

func summary() -> String:
	var mine := alive(0).size()
	var foes := alive(1).size()
	var s := "Walkers: %d" % mine
	if not selected.is_empty(): s += " (%d selected)" % selected.size()
	if foes > 0: s += "   RAIDERS: %d" % foes
	else: s += "   next raid in %ds" % int(_raid_t)
	return s

## The 2D layer: the drag box and health bars.
class _Overlay extends Control:
	var walkers: Node
	func _draw() -> void:
		var r: Variant = walkers.drag_rect()
		if r != null:
			draw_rect(r, Color(0.5, 1.0, 0.5, 0.12), true)
			draw_rect(r, Color(0.6, 1.0, 0.6, 0.9), false, 1.5)
		for u: Dictionary in walkers.units:
			if u.dead: continue
			var hurt := float(u.hp) < HP
			if not (walkers.selected.has(u) or hurt or int(u.side) == 1): continue
			var s: Variant = walkers._screen_of(u)
			if s == null: continue
			var p: Vector2 = s - Vector2(0, 26)
			var w := 36.0
			var k := clampf(float(u.hp) / HP, 0.0, 1.0)
			draw_rect(Rect2(p - Vector2(w * 0.5, 0), Vector2(w, 5)), Color(0, 0, 0, 0.6), true)
			var c := Color(0.4, 0.9, 0.4) if int(u.side) == 0 else Color(0.95, 0.35, 0.25)
			draw_rect(Rect2(p - Vector2(w * 0.5 - 1, -1), Vector2((w - 2) * k, 3)), c, true)
