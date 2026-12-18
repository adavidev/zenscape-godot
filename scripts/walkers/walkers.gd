extends Node3D
## The town's army under RTS orders: walking ironclads (walker_model.gd),
## riflemen and sappers (troop_view.gd), and the trench lines the sappers dig
## (trenches.gd).
##
## Yours start as a platoon by the town; a rival's raiding column walks in
## from the far side of the island now and then, shelling your walkers and
## then the town's buildings. Orders, with no building tool in hand:
##   left drag      box-select your walkers (Shift adds)
##   left click     select one (Shift adds/removes), on empty ground clears
##   right click    move there in formation; on an enemy, attack it
##   Ctrl+right     attack-move: walk there, fighting whatever comes in range
##   Ctrl+A         select all yours, Esc deselects, V raises a new walker at
##                  the town (stone, wood and coin from the town's stores),
##                  I raises a squad (6 riflemen, 2 sappers; food and coin)
##   O              the trench planner: drag a line, the sappers dig it
##   right click a trench with riflemen selected: they man it
## Free sappers dig the planned lines from the town end outwards and fall back
## when an enemy comes within SAPPER_FLEE; free riflemen man a line once
## GARRISON_AT of it is dug, a post every few metres, and take half damage in
## it (a shell's blast a third). A riflemen you order is yours until you send
## him back to a trench.
## Walkers pick their way round water, cliffs and buildings on a coarse grid
## (AStarGrid2D, 2x2 map cells a node); idle ones fire at anything in range.
## Walkers show their hurts (scarred, sooted paint, smoke past half, fire past
## three quarters, a limp below LIMP_HP), and a wrecked one may cook off
## (COOK_OFF): the turret blown off, a fireball, the ammunition popping, a
## tall black column. Every shell leaves a crater and scorch (scars.gd), so
## the ground where the fighting was stays battle-scarred.
## Other guns (ships) land shells through incoming_shell().
## Walkers are big and heavy: the trees and crops under one are knocked flat
## (trees topple away from it, scripts/city/island_flora.gd `topple`, and slow
## it a moment), and one that shoulders into a building knocks pieces out of
## it (scripts/city/city_view.gd `knock`) that fly as rubble (debris.gd).
## Yours keep to the streets and only clip a corner; a raider's walker
## ploughs straight through the town's houses where that's the shorter way
## (its own grid, where a building is costly but not solid). Shells knock
## pieces out where they burst and fell the trees round them; a building with
## half its pieces gone comes down in a heap of rubble and dust.

const Model = preload("res://scripts/walkers/walker_model.gd")
const Trenches = preload("res://scripts/walkers/trenches.gd")
const TroopView = preload("res://scripts/walkers/troop_view.gd")
const Commander = preload("res://scripts/walkers/commander.gd")
const Scars = preload("res://scripts/walkers/scars.gd")
const Puffs = preload("res://scripts/walkers/puffs.gd")
const Debris = preload("res://scripts/walkers/debris.gd")
const Carriers = preload("res://scripts/walkers/carriers.gd")
const AirWing = preload("res://scripts/walkers/air_wing.gd")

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
## A walker (V): coin is its biggest part, the town's war chest (the store
## caps wood and stone at a few hundred, so they can't pay for an army alone).
const COST := {"stone": 60.0, "wood": 30.0, "coin": 120.0}
const BUILDING_HITS := 4     # shell hits that bring a greybox building down
const BODY := 5.0            # m: a walker's reach (hull and legs) into trees and walls
const CRUSH_COST := 1.6      # a building node's cost to a raider ploughing through
const DUST := Color(0.74, 0.68, 0.58, 0.75)
## Lots a walker strides over rather than into (fields, groves, slipways, quays).
const OPEN_KINDS := ["farm", "olive_grove", "seaplane_slip", "ferry_landing", "harbour", "quarry"]
## Per kind: speed (m/s), turn (rad/s), range, reload (s), hp, spacing (m).
const STATS := {
	"walker": {"speed": 7.0, "turn": 1.1, "range": 150.0, "reload": 4.0, "hp": 100.0, "spacing": 12.0},
	"rifle": {"speed": 3.2, "turn": 8.0, "range": 110.0, "reload": 2.6, "hp": 10.0, "spacing": 3.0},
	"sapper": {"speed": 3.2, "turn": 8.0, "range": 0.0, "reload": 0.0, "hp": 10.0, "spacing": 3.0},
}
const SQUAD_COST := {"food": 30.0, "coin": 20.0}
const DIG_TIME := 2.0        # s a sapper takes on a trench segment
const SAPPER_FLEE := 45.0    # m: an enemy this close sends sappers back
const COVER := 0.5           # damage taken in a trench
const TRAMPLE := 0.12        # of a segment's digging a walker's step across it undoes
const MEND_RATE := 0.5       # a rifleman digs out fallen earth at half a sapper's pace
const MEND_REACH := 5.0      # m from his post (posts are ~5 m apart) a rifleman will dig out
const BURIED := 9.0          # hurt to a man whose bit of trench falls in on him
const BLAST := 7.0           # m a shell's blast reaches infantry

var map: RefCounted
var sim: RefCounted
var cam: Camera3D
var units: Array = []
var selected: Array = []
var home := Vector3.ZERO
## Each side's home: the town (0) and, in a battle, the rival's camp (1).
var homes: Array = [Vector3.ZERO, Vector3.ZERO]
var raids := true
var _next_id := 1
var _astar := AStarGrid2D.new()
var _gw := 0
var _gh := 0
var _shells: Array = []
var _fx: Array = []
var _buckets := {}
var _marks: Array = []
var _raid_t := RAID_FIRST
var _raid_spots: Array[Vector2i] = []
## Path nodes' steps from the town over open ground (-1: not reachable).
var _reach := PackedInt32Array()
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
var trenches: Node3D
var _cave_said := -100000
var mended_by_rifles := 0    # segments riflemen dug out at their posts (checks)
var scars: Node3D
var puffs: MultiMeshInstance3D
var debris: MultiMeshInstance3D
## The town's drawing (scripts/city/city_view.gd), for knocking pieces out of
## its buildings; null leaves them whole until they fall.
var view: Node3D
var _astar_crush := AStarGrid2D.new()
var troops: Node3D
## The troop-carrier airships (carriers.gd).
var carriers: Node3D
## The air arm: the seaplane station and service seaplanes (air_wing.gd).
var air: Node3D
## Each side's colour in a war (the nations'), for the air arm's cockades.
var colours: Array = [null, null]
var _squad := 1
var _clock := 0.0
var _think_t := 0.0
## The trench planner (O): on, and the drag's ends on the ground.
var trench_tool := false
var _plan_from: Variant = null
var _plan_to: Variant = null
## A battle (start_battle): both sides under AI commanders (commander.gd),
## reinforced as it goes, a winner, then a rematch.
var battle := false
var commanders: Array = []
var wins := [0, 0]
var battle_no := 0
var _reinforce_t := 0.0
var _over_t := -1.0
## Where the fighting is (the battle camera's point), and how fresh.
var hot := Vector3.ZERO
var heat := 0.0
const REINFORCE_EVERY := 70.0
const REINFORCE_FOR := 300.0  # s of a battle with reinforcements; then it's to the last
const BATTLE_MAX := 720.0     # s, then it's won on strength
## The town keeps a garrison outside battles: a squad when riflemen run low,
## sappers, a walker (paid from the stores), every MUSTER_EVERY s (--no-muster).
const MUSTER_EVERY := 60.0
var muster := true
var _muster_t := MUSTER_EVERY
var _battle_t := 0.0
## A war between island nations (start_war, scripts/city/nations.gd): each
## side's name, walker livery and soldiers' tunic; the side the player
## commands (-1 none: two rivals fighting); no rematch, `battle_over` instead.
var war := false
var names: Array = ["the Navy", "the Rival"]
var liveries: Array = ["navy", "rival"]
var player_side := 0
var caps: Array = [{"men": MAX_MEN, "walkers": MAX_WALKERS}, {"men": MAX_MEN, "walkers": MAX_WALKERS}]
signal battle_over(winner: int, fallen: Array)
## F2 calls this instead when set (a world map's wars).
var on_f2 := Callable()
var _fallen := [0, 0]
## The nodes the last reach search got to; the home nation's cells (a world
## map's tile; the whole grid on a single island), so searches stay on it.
var _reached: Array[Vector2i] = []
var land_box := Rect2i()
const MAX_WALKERS := 6
## How often a unit looks afresh for its nearest foe (s), and the side of the
## buckets units are sorted into each frame for keeping apart (m).
const FOE_EVERY := 0.3
const BUCKET := 16.0
## A walker's hurts: a limp below LIMP_HP; a wreck cooks off this often.
const LIMP_HP := 35.0
const COOK_OFF := 0.5
const MAX_MEN := 24

signal said(text: String)
## Called with (at, power) where a shell bursts (scripts/city/danger.gd marks
## the war zones civilians keep out of).
var on_blast := Callable()

func setup(m: RefCounted, s: RefCounted, camera: Camera3D, centre: Vector3) -> void:
	map = m
	sim = s
	cam = camera
	home = centre
	homes[0] = centre
	_ground = func(x: float, z: float) -> float: return float(map.ground_y(x, z))
	_gw = int(map.width) / K
	_gh = int(map.height) / K
	_astar.region = Rect2i(0, 0, _gw, _gh)
	_astar.cell_size = Vector2(1, 1)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	_astar_crush.region = _astar.region
	_astar_crush.cell_size = Vector2(1, 1)
	_astar_crush.diagonal_mode = _astar.diagonal_mode
	_astar_crush.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar_crush.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar_crush.update()
	for j in _gh:
		for i in _gw:
			var n := Vector2i(i, j)
			_astar.set_point_solid(n, not _land_ok(n))
			if not _astar.is_point_solid(n):
				var sl := 0.0
				for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					sl = maxf(sl, float(map.slope_at(n * K + d)))
				_astar.set_point_weight_scale(n, 1.0 + sl / 15.0)
				_astar_crush.set_point_weight_scale(n, 1.0 + sl / 15.0)
			_astar_crush.set_point_solid(n, _astar.is_point_solid(n))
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
	_find_raid_spots(null, land_box)
	trenches = Trenches.new()
	trenches.name = "Trenches"
	add_child(trenches)
	trenches.setup(self)
	trenches.caved.connect(_on_caved)
	troops = TroopView.new()
	troops.name = "Troops"
	add_child(troops)
	scars = Scars.new()
	scars.name = "Scars"
	add_child(scars)
	scars.setup(map)
	puffs = Puffs.new()
	puffs.name = "Puffs"
	add_child(puffs)
	debris = Debris.new()
	debris.name = "Debris"
	add_child(debris)
	debris.setup(map)
	carriers = Carriers.new()
	carriers.name = "Carriers"
	add_child(carriers)
	carriers.setup(self)
	air = AirWing.new()
	air.name = "AirWing"
	add_child(air)
	air.setup(self)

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
			var land := _land_ok(n)
			_astar.set_point_solid(n, solid or not land)
			# A raider's grid: a building costs, but it can be gone through.
			_astar_crush.set_point_solid(n, not land)
			if land:
				var w := _astar_crush.get_point_weight_scale(n)
				var base: float = w / CRUSH_COST if w >= CRUSH_COST else w
				_astar_crush.set_point_weight_scale(n, base * CRUSH_COST if solid else base)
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

## Open ground the town's men can walk to (on the town's walk island).
func reachable(p: Vector3) -> bool:
	var n := node_of(p)
	if _reach.is_empty(): return walkable(p)
	return _reach[n.y * _gw + n.x] >= 0 and not _astar.is_point_solid(n)

func walkable(p: Vector3, crush := false) -> bool:
	var n := node_of(p)
	return not (_astar_crush if crush else _astar).is_point_solid(n)

## A raider's walker: it goes through the town's buildings, not round them.
func _crushes(u: Dictionary) -> bool:
	return u.kind == "walker" and int(u.side) == 1

func _nearest_open(n: Vector2i, reach := 14, grid: AStarGrid2D = null) -> Vector2i:
	if grid == null: grid = _astar
	if grid.is_in_boundsv(n) and not grid.is_point_solid(n): return n
	for r in range(1, reach + 1):
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				if maxi(absi(i), absi(j)) != r: continue
				var m := n + Vector2i(i, j)
				if grid.is_in_boundsv(m) and not grid.is_point_solid(m): return m
	return Vector2i(-1, -1)

func _path(from: Vector3, to: Vector3, crush := false) -> PackedVector3Array:
	var grid := _astar_crush if crush else _astar
	var a := _nearest_open(node_of(from), 4, grid)
	var b := _nearest_open(node_of(to), 14, grid)
	var out := PackedVector3Array()
	if a.x < 0 or b.x < 0: return out
	var ids := grid.get_id_path(a, b, true)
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
func _find_raid_spots(from: Variant = null, box := Rect2i()) -> void:
	var start := _nearest_open(node_of(home if from == null else from))
	if start.x < 0: return
	var nb := Rect2i(box.position / K, box.size / K) if box.has_area() else Rect2i(0, 0, _gw, _gh)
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
			if not _astar.is_in_boundsv(m) or not nb.has_point(m) or _astar.is_point_solid(m): continue
			if dist[m.y * _gw + m.x] >= 0: continue
			dist[m.y * _gw + m.x] = d0 + 1
			q.append(m)
	_reach = dist
	_reached = q
	if from != null: return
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
	var u := _unit(side, "walker", at, yaw)
	var model := Model.new()
	model.build(liveries[clampi(side, 0, 1)])
	add_child(model)
	model.yaw = yaw
	at.y = float(map.ground_y(at.x, at.z))
	model.global_position = at
	model.settle(_ground)
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_mats.sel if side == player_side else _ring_mats.foe
	ring.visible = false
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(ring)
	u.model = model
	u.ring = ring
	return u

func _unit(side: int, kind: String, at: Vector3, yaw: float) -> Dictionary:
	at.y = float(map.ground_y(at.x, at.z))
	var st: Dictionary = STATS[kind]
	var u := {"id": _next_id, "side": side, "kind": kind, "model": null, "ring": null, "pos": at, "yaw": yaw,
		"vel": Vector3.ZERO, "hp": st.hp, "path": PackedVector3Array(), "mode": "idle", "target": 0,
		"reload": randf() * maxf(float(st.reload), 0.1), "dead": false, "dead_t": 0.0, "goal": at, "stuck": 0.0,
		"squad": 0, "free": true, "job": [], "post": [], "cover": false, "digging": false,
		"cook": -1.0, "pops": 0.0, "pop_t": 0.0}
	_next_id += 1
	units.append(u)
	return u

## A squad of `rifles` riflemen and `sappers` sappers round `at`.
func spawn_squad(side: int, at: Vector3, rifles := 6, sappers := 2) -> Array:
	var made := []
	var c := _nearest_open(node_of(at))
	if c.x < 0: return made
	var base := world_of(c)
	var sq := _squad
	_squad += 1
	for i in rifles + sappers:
		var p := base + Vector3((i % 4 - 1.5) * 3.0, 0.0, (i / 4) * 3.0)
		if not walkable(p): p = base
		var u := _unit(side, "rifle" if i < rifles else "sapper", p, PI)
		u.squad = sq
		made.append(u)
	return made

## I: a squad by the town, if the stores can pay.
func raise_squad() -> String:
	for k: String in SQUAD_COST:
		if float(sim.goods.get(k, 0.0)) < float(SQUAD_COST[k]):
			return "A squad needs %d food and %d coin" % [SQUAD_COST.food, SQUAD_COST.coin]
	for k: String in SQUAD_COST: sim.goods[k] = float(sim.goods[k]) - float(SQUAD_COST[k])
	var got := spawn_squad(0, home + Vector3(0, 0, 30))
	select(got, false)
	return "A squad musters: %d riflemen and 2 sappers" % (got.size() - 2)

## The sappers' own first front, facing the way raids come from: a line
## `dist` m out from the town, `length` m long.
func plan_front(dist := 70.0, length := 64.0, side_of := 0, toward: Variant = null) -> Dictionary:
	if _raid_spots.is_empty() and toward == null: return {}
	var from: Vector3 = homes[side_of]
	var d: Vector3
	if toward != null:
		d = (toward as Vector3) - from
	else:
		var mean := Vector3.ZERO
		for n: Vector2i in _raid_spots: mean += world_of(n)
		mean /= _raid_spots.size()
		d = Vector3(mean.x - from.x, 0.0, mean.z - from.z)
		if d.length() < 60.0: d = world_of(_raid_spots[_raid_spots.size() / 2]) - from
	d.y = 0.0
	d = d.normalized()
	# Out along it until there is open ground for a line.
	for k in 6:
		var mid := from + d * (dist + k * 15.0)
		var side := d.cross(Vector3.UP)
		var line: Dictionary = trenches.plan(mid - side * length * 0.5, mid + side * length * 0.5, true, side_of)
		if not line.is_empty() and (line.segs as Array).size() > 20: return line
		if not line.is_empty(): trenches.lines.erase(line)
	return {}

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

func alive(side: int, kind := "") -> Array:
	return units.filter(func(u: Dictionary) -> bool: return int(u.side) == side and not u.dead and (kind == "" or u.kind == kind))

# --- orders -----------------------------------------------------------------

func select(list: Array, add: bool) -> void:
	if not add:
		for u: Dictionary in selected:
			if u.ring != null: (u.ring as MeshInstance3D).visible = false
		selected.clear()
	if not list.is_empty() and carriers != null: carriers.select({})
	for u: Dictionary in list:
		if u.dead or int(u.side) != player_side or selected.has(u) or int(u.get("aboard", 0)) != 0: continue
		selected.append(u)
		if u.ring != null: (u.ring as MeshInstance3D).visible = true

func _screen_of(u: Dictionary) -> Variant:
	var p: Vector3 = (u.model.global_position + Vector3.UP * 5.0) if u.model != null else (u.pos as Vector3) + Vector3.UP * 1.6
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
		if u.kind != "walker": reach *= 0.5
		if d < reach and d < bd * 2.5:
			bd = d
			best = u
	return best

## Moves the selection to `to` in a block facing the way they go.
func order_move(to: Vector3, attack_move := false, group: Variant = null) -> void:
	var who: Array = selected if group == null else group
	if who.is_empty(): return
	var tanks := who.filter(func(u: Dictionary) -> bool: return u.kind == "walker")
	var foot := who.filter(func(u: Dictionary) -> bool: return u.kind != "walker")
	var back := Vector3.ZERO
	if not tanks.is_empty():
		_formation(tanks, to, attack_move, 12.0)
		var mid := Vector3.ZERO
		for u: Dictionary in tanks: mid += u.pos
		back = Vector3(mid.x / tanks.size() - to.x, 0.0, mid.z / tanks.size() - to.z).normalized() * 22.0
	if not foot.is_empty(): _formation(foot, to + back, attack_move, 3.2)
	for u: Dictionary in foot:
		u.free = false
		_release(u)
	if group == null: _mark(to, "attack" if attack_move else "move")

func _formation(group: Array, to: Vector3, attack_move: bool, spacing: float) -> void:
	for u: Dictionary in group: _release(u)
	var mid := Vector3.ZERO
	for u: Dictionary in group: mid += u.pos
	mid /= group.size()
	var fwd := Vector3(to.x - mid.x, 0.0, to.z - mid.z)
	fwd = fwd.normalized() if fwd.length() > 1.0 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	var n := group.size()
	var cols := ceili(sqrt(n * 2.0))
	var rows := ceili(float(n) / cols)
	var slots: Array[Vector3] = []
	for i in n:
		var col := i % cols
		var row := i / cols
		var in_row := mini(cols, n - row * cols)
		slots.append(to + right * (col - (in_row - 1) * 0.5) * spacing - fwd * (row - (rows - 1) * 0.5) * spacing)
	# Left-hand walkers to left-hand slots, front ones to the front.
	var order := group.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.pos as Vector3).dot(right) - (a.pos as Vector3).dot(fwd) * 0.01 < (b.pos as Vector3).dot(right) - (b.pos as Vector3).dot(fwd) * 0.01)
	for i in n:
		var u: Dictionary = order[i]
		_send(u, slots[i], "amove" if attack_move else "move")

func order_attack(target: Dictionary) -> void:
	for u: Dictionary in selected:
		if u.kind == "sapper": continue
		u.free = false
		_release(u)
		u.mode = "attack"
		u.target = target.id
		u.path = PackedVector3Array()
		u.goal = target.pos
	_mark(target.pos, "attack")

func _send(u: Dictionary, to: Vector3, mode: String) -> void:
	u.mode = mode
	u.goal = to
	u.target = 0
	var path := _path(u.pos, to, _crushes(u))
	# The last stretch straight to the spot itself (the grid's nodes are 6 m).
	to.y = float(map.ground_y(to.x, to.z))
	if walkable(to, _crushes(u)) and (path.is_empty() or path[path.size() - 1].distance_to(to) > 0.5):
		if not path.is_empty() or Vector2(to.x - u.pos.x, to.z - u.pos.z).length() > 0.5: path.append(to)
	u.path = path
	u.stuck = 0.0
	# Already there (or no way): a move ends; a post or a dig starts where he stands.
	if u.path.is_empty() and mode != "post" and mode != "dig" and mode != "board": u.mode = "idle"

## Riflemen to posts along `line` (right click on a trench).
func order_man(line: Dictionary) -> int:
	var n := 0
	for u: Dictionary in selected:
		if u.kind != "rifle": continue
		_release(u)
		u.free = true
		var post: Array = trenches.free_post(u.pos, line)
		if post.is_empty(): continue
		_take_post(u, post)
		n += 1
	_mark(line.mid, "move")
	return n

func _take_post(u: Dictionary, post: Array) -> void:
	var s: Dictionary = post[0].segs[post[1]]
	s.post = u.id
	u.post = post
	_send(u, s.p, "post")

## Lets go of a sapper's dig or a rifleman's post.
func _release(u: Dictionary) -> void:
	if not (u.job as Array).is_empty():
		var s: Dictionary = u.job[0].segs[u.job[1]]
		if int(s.claim) == int(u.id): s.claim = 0
		u.job = []
	if not (u.post as Array).is_empty():
		var s: Dictionary = u.post[0].segs[u.post[1]]
		if int(s.post) == int(u.id): s.post = 0
		u.post = []
	u.digging = false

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
		if e.physical_keycode == KEY_F2 and on_f2.is_valid():
			on_f2.call()
			return true
		if e.physical_keycode == KEY_F2:
			if battle:
				stop_battle()
				said.emit("Battle stopped")
			else: start_battle()
			return true
		if e.physical_keycode == KEY_I:
			said.emit(raise_squad())
			return true
		# The troopship (carriers.gd): M selects her (again: home to her mast),
		# U sets her men down, Y all aboard.
		if e.physical_keycode == KEY_M and not carriers.list.is_empty():
			if carriers.selected.is_empty():
				select([], false)
				carriers.select(carriers.list[0])
				if cam.get("pivot") != null: cam.set("pivot", Vector3(carriers.selected.pos.x, cam.get("pivot").y, carriers.selected.pos.z))
				said.emit("Troopship selected: right click to fly and set the men down (Ctrl: hold), U set down, Y all aboard, M home")
			else: said.emit(carriers.order_fly(carriers.selected, carriers.moor_pos(), "moor"))
			return true
		# The air arm (air_wing.gd): Shift+P selects the service seaplanes
		# (again: all home).
		if e.physical_keycode == KEY_P and e.shift_pressed:
			if air.selected.is_empty():
				select([], false)
				carriers.select({})
			said.emit(air.key_select())
			return true
		if e.physical_keycode == KEY_ESCAPE and not air.selected.is_empty():
			air.select([])
			return true
		if e.physical_keycode == KEY_U and not carriers.selected.is_empty():
			said.emit(carriers.order_deploy(carriers.selected))
			return true
		if e.physical_keycode == KEY_Y and not carriers.list.is_empty():
			if not selected.is_empty():
				var mid := Vector3.ZERO
				for u: Dictionary in selected: mid += u.pos
				mid /= selected.size()
				var best: Dictionary = carriers.list[0]
				for c: Dictionary in carriers.list:
					if (c.pos as Vector3).distance_to(mid) < (best.pos as Vector3).distance_to(mid): best = c
				said.emit(carriers.order_board(selected.duplicate(), best))
				select([], false)
			elif not carriers.selected.is_empty():
				said.emit(carriers.order_all_aboard(carriers.selected))
			return true
		if e.physical_keycode == KEY_O:
			trench_tool = not trench_tool
			_plan_from = null
			said.emit("Trench planner: drag a line on the ground (right click or O to put it away)" if trench_tool else "Trench planner put away")
			return true
		if e.physical_keycode == KEY_ESCAPE and trench_tool:
			trench_tool = false
			_plan_from = null
			return true
	if trench_tool:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var hit: Variant = cam.call("ground_hit", e.position)
			if e.pressed:
				_plan_from = hit
				_plan_to = hit
			elif _plan_from != null:
				if hit != null: _plan_to = hit
				var line: Dictionary = trenches.plan(_plan_from, _plan_to)
				_plan_from = null
				if line.is_empty(): said.emit("No room for a trench there")
				else: said.emit("Trench line planned: %d m" % roundi((line.segs as Array).size() * Trenches.SEG))
			return true
		if e is InputEventMouseMotion and _plan_from != null:
			var hit: Variant = cam.call("ground_hit", e.position)
			if hit != null: _plan_to = hit
			return true
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and not e.pressed and not (cam.get("orbited") == true):
			trench_tool = false
			_plan_from = null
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
				if hit.ring != null: (hit.ring as MeshInstance3D).visible = false
			elif hit.kind != "walker":
				# A soldier: his whole squad.
				select(alive(0).filter(func(o: Dictionary) -> bool: return int(o.squad) == int(hit.squad)), add)
			else: select([hit], add)
			return true
		var ship: Dictionary = carriers.at_screen(e.position)
		if not ship.is_empty():
			select([], false)
			carriers.select(ship)
			return true
		var plane: Dictionary = air.at_screen(e.position)
		if not plane.is_empty():
			select([], false)
			carriers.select({})
			if add and not air.selected.has(plane): air.select(air.selected + [plane])
			else: air.select([plane])
			said.emit("Service seaplane %d (%s): right click to bomb, Ctrl+right to guard there" % [int(plane.id), String(plane.state).replace("_", " ")])
			return true
		if not air.selected.is_empty():
			air.select([])
		if not carriers.selected.is_empty():
			carriers.select({})
		if not add and not selected.is_empty():
			select([], false)
		return false
	if e is InputEventMouseMotion and _dragging:
		_drag_to = e.position
		return _drag_from.distance_to(_drag_to) > 8.0
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and not e.pressed:
		if cam.get("orbited") == true: return false
		if selected.is_empty() and not air.selected.is_empty():
			var foe_u := unit_at(e.position, 1 - maxi(air.station_side(), 0))
			var to: Variant = foe_u.pos if not foe_u.is_empty() else cam.call("ground_hit", e.position)
			if to == null: return false
			if e.ctrl_pressed: said.emit(air.order_guard(to, air.selected))
			else: said.emit(air.order_bomb(to, foe_u, air.selected))
			_mark(to, "move" if e.ctrl_pressed else "attack")
			return true
		if selected.is_empty() and not carriers.selected.is_empty():
			var to: Variant = cam.call("ground_hit", e.position)
			if to == null: return false
			said.emit(carriers.order_fly(carriers.selected, to, "hold" if e.ctrl_pressed else "deploy"))
			_mark(to, "move")
			return true
		if selected.is_empty(): return false
		var ship: Dictionary = carriers.at_screen(e.position)
		if not ship.is_empty() and selected.any(func(u: Dictionary) -> bool: return u.kind != "walker"):
			said.emit(carriers.order_board(selected.duplicate(), ship))
			select([], false)
			return true
		var foe := unit_at(e.position, 1)
		if not foe.is_empty():
			order_attack(foe)
			return true
		var p: Variant = cam.call("ground_hit", e.position)
		if p == null: return false
		var has_rifles := selected.any(func(u: Dictionary) -> bool: return u.kind == "rifle")
		var line: Dictionary = trenches.line_near(p, 6.0) if has_rifles else {}
		if not line.is_empty() and order_man(line) > 0: return true
		order_move(p, e.ctrl_pressed)
		return true
	return false

func plan_line() -> Variant:
	if not trench_tool or _plan_from == null or _plan_to == null: return null
	var a: Vector3 = _plan_from
	var b: Vector3 = _plan_to
	if cam.is_position_behind(a) or cam.is_position_behind(b): return null
	return [cam.unproject_position(a), cam.unproject_position(b)]

func drag_rect() -> Variant:
	if not _dragging or _drag_from.distance_to(_drag_to) <= 8.0: return null
	return Rect2(_drag_from, Vector2.ZERO).expand(_drag_to)

# --- the step ---------------------------------------------------------------

func _process(delta: float) -> void:
	if map == null: return
	delta = minf(delta, 0.1)
	_clock += delta
	if raids and not battle: _raid_step(delta)
	if muster and not battle: _muster_step(delta)
	if battle: _battle_step(delta)
	heat = maxf(heat - delta * 0.15, 0.0)
	_think_t -= delta
	var slow := _think_t <= 0.0
	if slow: _think_t = 0.5
	_bucket_units()
	for u: Dictionary in units.duplicate():
		if u.dead:
			u.dead_t += delta
			if u.kind == "walker": _wreck_step(u, delta)
			if u.model != null: u.model.step(delta, Vector3.ZERO, _ground)
			continue
		# Aboard a troopship or on her ladders: she has them.
		if int(u.get("aboard", 0)) != 0: continue
		_think(u, delta)
		if u.kind != "walker":
			if slow and u.free: _soldier_job(u)
			_move(u, delta)
			_soldier_step(u, delta)
			continue
		_move(u, delta)
		_crush(u, delta)
		_aim_and_fire(u, delta)
		var model: Node3D = u.model
		model.global_position = u.pos
		model.yaw = u.yaw
		model.set_damage(1.0 - float(u.hp) / float(STATS.walker.hp))
		model.step(delta, u.vel, _ground)
		if (u.ring as MeshInstance3D).visible:
			(u.ring as MeshInstance3D).global_transform = Transform3D(Basis(), u.pos + Vector3.UP * 0.5)
	carriers.step(delta)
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
		if units[i].dead and (units[i].dead_t > 120.0 or units[i].model == null):
			if units[i].model != null: (units[i].model as Node3D).queue_free()
			units.remove_at(i)
	troops.draw(units, _clock)
	if _overlay != null: _overlay.queue_redraw()

func _think(u: Dictionary, delta: float) -> void:
	var reach := float(STATS[u.kind].range)
	var foe := _foe(u, reach) if reach > 0.0 else {}
	if u.mode == "attack":
		var t := by_id(int(u.target))
		if t.is_empty() or t.dead:
			u.mode = "idle"
			u.path = PackedVector3Array()
			return
		var d := (t.pos as Vector3).distance_to(u.pos)
		if d < reach * 0.85:
			u.path = PackedVector3Array()
		elif u.path.is_empty() or (t.pos as Vector3).distance_to(u.goal) > 20.0:
			u.goal = t.pos
			u.path = _path(u.pos, t.pos, _crushes(u))
	# Attack-moving: stop to fight whatever is in range, then walk on.
	# (Men close to 80 m, walkers to 120, before they stop.)
	u["path_hold"] = u.mode == "amove" and not foe.is_empty() and (foe.pos as Vector3).distance_to(u.pos) < reach * (0.73 if u.kind != "walker" else 0.8)

## The nearest foe within `reach`, looked for afresh only every FOE_EVERY s
## (each unit at its own moment) and kept in between while it lives and
## stays in reach: the search over every unit is the army's dearest step.
func _foe(u: Dictionary, reach: float) -> Dictionary:
	var f: Dictionary = u.get("foe", {})
	if _clock >= float(u.get("foe_at", 0.0)):
		u.foe_at = _clock + FOE_EVERY * randf_range(0.8, 1.2)
		f = _nearest_foe(u, reach)
		u.foe = f
	if f.is_empty() or f.dead or (f.pos as Vector3).distance_to(u.pos) > reach: return {}
	return f

func _nearest_foe(u: Dictionary, reach: float) -> Dictionary:
	var best := {}
	var bd := reach
	for o: Dictionary in units:
		if o.dead or int(o.side) == int(u.side) or int(o.get("aboard", 0)) != 0: continue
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
		var small: bool = u.kind != "walker"
		var reach := (0.6 if small else 3.0) if path.size() == 1 else (2.5 if small else 7.0)
		if to.length() < reach:
			path.remove_at(0)
			u.path = path
			if path.is_empty():
				if u.mode != "attack" and u.mode != "post" and u.mode != "dig" and u.mode != "board": u.mode = "idle"
				if u.kind == "sapper" and u.mode == "idle" and reachable(u.pos): u.free = true
		else:
			want = to.normalized()
	# Turn to face the way, then walk; slow on a slope or when not yet facing.
	var speed := 0.0
	var st: Dictionary = STATS[u.kind]
	if want != Vector3.ZERO:
		var face := atan2(-want.x, -want.z)
		var dy := wrapf(face - float(u.yaw), -PI, PI)
		u.yaw = float(u.yaw) + clampf(dy, -float(st.turn) * delta, float(st.turn) * delta)
		var facing := maxf(cos(dy), 0.0)
		var sl := float(map.slope_at(map.cell_at(u.pos)))
		speed = float(st.speed) * facing * facing * clampf(1.1 - sl / 60.0, 0.4, 1.0)
		if u.kind == "walker" and float(u.hp) < LIMP_HP: speed *= 0.65
		# Shouldering through trees and walls takes some way off.
		speed *= 1.0 - 0.55 * clampf(float(u.get("bash", 0.0)), 0.0, 1.0)
	var fwd := Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw)))
	var v := fwd * speed
	# Keep apart from each other (men at a post or digging hold their place).
	var holding: bool = u.kind != "walker" and path.is_empty() and (u.mode == "post" or u.mode == "dig")
	if not holding:
		var near := 0
		for o: Dictionary in _near(u.pos):
			if o == u or o.dead: continue
			var keep := (float(st.spacing) + float(STATS[o.kind].spacing)) * 0.4
			var d := Vector3(u.pos.x - o.pos.x, 0.0, u.pos.z - o.pos.z)
			if absf(d.x) > keep or absf(d.z) > keep: continue
			var l := d.length()
			if l < keep and l > 0.01:
				v += d / l * (keep - l) * 0.8
				near += 1
				if near > 6: break
	var next: Vector3 = u.pos + v * delta
	var crush := _crushes(u)
	if not walkable(next, crush):
		# Slide along whichever axis is open.
		var nx := Vector3(next.x, 0.0, u.pos.z)
		var nz := Vector3(u.pos.x, 0.0, next.z)
		if walkable(nx, crush): next = nx
		elif walkable(nz, crush): next = nz
		else: next = u.pos
	next.y = float(map.ground_y(next.x, next.z))
	u.vel = (next - u.pos) / maxf(delta, 0.001)
	u.vel.y = 0.0
	# Re-plan if stuck on the way.
	if want != Vector3.ZERO and u.vel.length() < 0.3:
		u.stuck = float(u.stuck) + delta
		if u.stuck > 3.0:
			u.stuck = 0.0
			u.path = _path(next, u.goal, _crushes(u))
			if (u.path as PackedVector3Array).is_empty() and u.mode != "attack" and u.mode != "board": u.mode = "idle"
	else:
		u.stuck = 0.0
	u.pos = next

## Infantry: cover, rifle fire, digging.
func _soldier_step(u: Dictionary, delta: float) -> void:
	u.cover = trenches.in_cover(u.pos)
	u.digging = false
	if u.kind == "sapper":
		if u.mode == "dig" and not (u.job as Array).is_empty() and (u.path as PackedVector3Array).is_empty():
			var s: Dictionary = u.job[0].segs[u.job[1]]
			var d := Vector2(s.p.x - u.pos.x, s.p.z - u.pos.z).length()
			if d >= 2.5 and (u.vel as Vector3).length() < 0.2:
				# The grid left him short: straight to the segment itself.
				u.path = PackedVector3Array([s.p])
			elif d < 2.5:
				u.digging = true
				var n := Vector3(s.n)
				u.yaw = atan2(-n.x, -n.z)
				if trenches.dig(u.job, delta / DIG_TIME):
					_release(u)
					u.mode = "idle"
					u.free = true
					_soldier_job(u)
		return
	u.reload = maxf(float(u.reload) - delta, 0.0)
	var target := {}
	if u.mode == "attack": target = by_id(int(u.target))
	var reach := float(STATS.rifle.range)
	if target.is_empty() or (target.pos as Vector3).distance_to(u.pos) > reach: target = _foe(u, reach)
	if target.is_empty():
		_mend(u, delta)
		return
	if (u.vel as Vector3).length() < 0.3:
		var dd: Vector3 = target.pos - u.pos
		u.yaw = atan2(-dd.x, -dd.z)
	if u.reload > 0.0 or (u.vel as Vector3).length() > 0.3: return
	u.reload = float(STATS.rifle.reload) * randf_range(0.85, 1.25)
	var at: Vector3 = (u.pos as Vector3) + Vector3.UP * (0.4 if u.cover else 1.4)
	_puff(at + Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw))) * 0.8, 0.25, Color(0.9, 0.88, 0.8, 0.7), 0.7, 3)
	if target.kind == "walker":
		if randf() < 0.55: _hurt(target, randf_range(0.5, 0.9))
	else:
		var chance := 0.3 * (0.45 if target.cover else 1.0) * (0.7 if (target.vel as Vector3).length() > 0.5 else 1.0)
		if randf() < chance: _hurt(target, randf_range(4.0, 7.0))

## A rifleman at his post with nothing to shoot at digs out the fallen-in
## trench beside it (slower than a sapper; he keeps his rifle to hand).
func _mend(u: Dictionary, delta: float) -> void:
	if u.mode != "post" or not (u.path as PackedVector3Array).is_empty(): return
	u.mend_t = float(u.get("mend_t", 0.0)) - delta
	var e: Array = u.get("mend", [])
	if e.is_empty() or not trenches.is_caved(e):
		if float(u.mend_t) > 0.0: return
		u.mend_t = 1.0
		e = trenches.caved_near(u.pos, MEND_REACH, int(u.side), -1)
		u.mend = e
		if e.is_empty(): return
	var s: Dictionary = e[0].segs[e[1]]
	u.digging = true
	var d: Vector3 = (s.p as Vector3) - u.pos
	if d.length() > 0.3: u.yaw = atan2(-d.x, -d.z)
	if trenches.dig(e, delta * MEND_RATE / DIG_TIME):
		u.mend = []
		mended_by_rifles += 1

## A free soldier's next job: sappers dig, riflemen man a dug line.
func _soldier_job(u: Dictionary) -> void:
	if u.kind == "sapper":
		var foe := _nearest_foe(u, SAPPER_FLEE)
		if not foe.is_empty():
			if u.mode != "flee":
				_release(u)
				var away: Vector3 = (homes[int(u.side)] as Vector3) + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
				_send(u, away, "move")
				u.mode = "flee"
			return
		if u.mode == "flee": u.mode = "idle"
		if u.mode == "dig" and not (u.job as Array).is_empty(): return
		var job: Array = trenches.next_dig(u.pos, int(u.id), int(u.side))
		if job.is_empty(): return
		var s: Dictionary = job[0].segs[job[1]]
		s.claim = u.id
		u.job = job
		# Stand behind the segment (the town side), facing the front.
		_send(u, (s.p as Vector3) - Vector3(s.n) * 1.1, "dig")
		if u.mode == "idle":
			u.mode = "dig"
			u.path = PackedVector3Array()
		return
	if u.kind == "rifle" and (u.post as Array).is_empty() and u.mode == "idle":
		var post: Array = trenches.free_post(u.pos, {}, int(u.side))
		if not post.is_empty(): _take_post(u, post)

## Damage from outside (the ships' guns): `cause` is for the log only.
func hurt(t: Dictionary, dmg: float, cause := "") -> void:
	if log_events and cause != "": print("walkers: %s hurts %s %d for %.0f" % [cause, t.kind, int(t.id), dmg])
	_hurt(t, dmg)

## A shell from another gun (a ship's) landing at `at`: smoke, the blast on
## the men round it, a crater. `power` 1 is a walker's gun (a battleship's
## big gun maybe 2 to 3); `direct` a unit it struck square.
func incoming_shell(at: Vector3, power := 1.0, direct := {}) -> void:
	power = maxf(power, 0.2)
	_burst(at, power >= 1.5 or not direct.is_empty(), sqrt(power))
	_blast(at, power)
	if not direct.is_empty() and not direct.dead:
		if direct.kind == "walker":
			_sparks(at)
			_hurt(direct, 20.0 * power * randf_range(0.9, 1.3))
		else:
			_hurt(direct, 100.0)
	var gy := float(map.ground_y(at.x, at.z))
	if at.y - gy < 1.5: scars.shell(Vector3(at.x, gy, at.z), 3.5 * sqrt(power))
	_shell_lands(at, power, -1)

func _hurt(t: Dictionary, dmg: float) -> void:
	if t.dead: return
	if t.kind != "walker" and t.cover: dmg *= COVER
	t.hp = float(t.hp) - dmg
	if t.hp <= 0.0: _kill(t)

func _aim_and_fire(u: Dictionary, delta: float) -> void:
	u.reload = maxf(float(u.reload) - delta, 0.0)
	var target := {}
	if u.mode == "attack": target = by_id(int(u.target))
	if target.is_empty() or (target.pos as Vector3).distance_to(u.pos) > RANGE: target = _foe(u, RANGE)
	if not target.is_empty() and target.kind != "walker":
		# A walker's gun at men: only the nearest walker, else the nearest knot of men.
		var w := _nearest_foe_kind(u, RANGE, "walker")
		if not w.is_empty(): target = w
	var model: Node3D = u.model
	var aim_at := Vector3.ZERO
	var building := {}
	if target.is_empty() and int(u.side) == 1:
		# The town's buildings: looked for twice a second, not every frame.
		if _clock >= float(u.get("bld_at", 0.0)):
			u.bld_at = _clock + 0.5
			u.bld = _building_in_range(u)
		building = u.bld
		if not building.is_empty() and not sim.buildings.has(int(building.id)): building = {}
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
	var small: bool = not target.is_empty() and target.kind != "walker"
	var to := aim_at + (Vector3.UP * 0.3 if small else Vector3.UP * 2.5)
	if not building.is_empty() and view != null:
		# At a building: one of its pieces still standing.
		var pcs: Array = view.pieces_of(int(building.id))
		if not pcs.is_empty(): to = pcs[randi() % pcs.size()][1]
	if small:
		# At men it's a blast on the ground, near them or not.
		to += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(0.0, 3.0 if hit else 9.0)
		to.y = float(map.ground_y(to.x, to.z))
		hit = false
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
		_blast(s.to)
		var on_building: bool = bool(s.hit) and int(s.building) >= 0 and sim.buildings.has(int(s.building))
		var t := by_id(int(s.target)) if s.hit else {}
		var on_walker: bool = not t.is_empty() and not t.dead and t.kind == "walker"
		if not on_walker:
			var to: Vector3 = s.to
			if not on_building: scars.shell(Vector3(to.x, float(map.ground_y(to.x, to.z)), to.z), randf_range(3.0, 4.2))
			_shell_lands(to, 1.0, int(s.building) if on_building else -1)
		if not s.hit: continue
		if on_walker:
			_sparks(s.to)
			_hurt(t, randf_range(18.0, 26.0))
		elif on_building:
			var push: Vector3 = (s.to as Vector3) - (s.from as Vector3)
			push.y = 0.0
			_smash(sim.buildings[int(s.building)], s.to, 3.8, 4, push.normalized() * 5.0, "shell")

## A shell's blast on the men near where it lands; a trench takes most of it.
func _blast(at: Vector3, power := 1.0) -> void:
	if on_blast.is_valid(): on_blast.call(at, power)
	var reach := BLAST * sqrt(power)
	for o: Dictionary in units:
		if o.dead or o.kind == "walker": continue
		var d := Vector2(o.pos.x - at.x, o.pos.z - at.z).length()
		if d > reach: continue
		var dmg := 16.0 * power * (1.0 - d / reach)
		if o.cover: dmg *= 0.35 / COVER   # with _hurt's COVER: 35% of the blast in a trench
		_hurt(o, dmg)
	# The trench walls round the burst fall in; a man in a bit that went is half buried.
	if at.y - float(map.ground_y(at.x, at.z)) > 2.5: return
	var fell: Array = trenches.cave_in(at, power)
	if fell.is_empty(): return
	for o: Dictionary in _near(at):
		if o.dead or o.kind == "walker" or not o.cover: continue
		for e: Array in fell:
			var sp: Vector3 = e[0].segs[e[1]].p
			if Vector2(o.pos.x - sp.x, o.pos.z - sp.z).length() < 1.3:
				o.cover = false
				_hurt(o, BURIED * randf_range(0.6, 1.2))
				break

func _on_caved(m: float, at: Vector3) -> void:
	if log_events: print("walkers: %.0f m of trench caved in near (%.0f, %.0f); %.0f m in all, %.0f m dug out again" % [m, at.x, at.z, trenches.caved_total, trenches.mended_total])
	if m >= 3.0 and Time.get_ticks_msec() > _cave_said + 15000:
		_cave_said = Time.get_ticks_msec()
		said.emit("Shellfire caved in %d m of trench: the sappers will dig it out" % roundi(m))

# --- knocking the world about -----------------------------------------------

func _flora() -> Object:
	return sim.get_meta("flora") if sim != null and sim.has_meta("flora") else null

## A walker's weight on what's under and round it: the trees and crops in
## reach go down (trees toppling away from it), and the buildings it
## shoulders into lose pieces (a raider's ploughing through lose them fast).
func _crush(u: Dictionary, delta: float) -> void:
	u.bash = maxf(float(u.get("bash", 0.0)) - delta * 1.5, 0.0)
	if (u.vel as Vector3).length() < 0.4: return
	u.crush_t = float(u.get("crush_t", 0.0)) - delta
	if float(u.crush_t) > 0.0: return
	u.crush_t = 0.12
	var fwd := Vector3(-sin(float(u.yaw)), 0.0, -cos(float(u.yaw)))
	var mid: Vector3 = u.pos + fwd * 1.5
	# Its feet break the trench walls it crosses (a raider's stamp harder).
	trenches.trample(u.pos, TRAMPLE * (2.0 if _crushes(u) else 1.0))
	var c0: Vector2i = map.cell_at(mid)
	var fl := _flora()
	var hit := {}
	var r := ceili(BODY / float(map.cell_size))
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var c := c0 + Vector2i(di, dj)
			if not map.inside(c): continue
			var w: Vector3 = map.world_at(c)
			var off := Vector3(w.x - mid.x, 0.0, w.z - mid.z)
			if off.length() > BODY: continue
			if fl != null:
				var n: int = fl.topple(c, fwd + off.normalized() * 0.35)
				if n > 0:
					u.bash = minf(float(u.bash) + 0.3, 1.0)
					var gy := float(map.ground_y(w.x, w.z))
					_puff(Vector3(w.x, gy + 1.5, w.z), 1.4, DUST, 2.2, 5)
					_puff(Vector3(w.x, gy + 4.0, w.z), 1.0, Color(0.36, 0.42, 0.26, 0.8), 1.6, 5)
			var b: Dictionary = sim.building_at(c)
			if b.is_empty() or not b.has("id") or b.kind in OPEN_KINDS: continue
			var bid := int(b.id)
			var d := off.length()
			if not hit.has(bid) or d < float(hit[bid][1]): hit[bid] = [w, d, b]
	for bid: int in hit:
		_ram(u, hit[bid][2], hit[bid][0], fwd)

## Walker `u` against building `b` at `at` (the building's cell nearest it).
func _ram(u: Dictionary, b: Dictionary, at: Vector3, fwd: Vector3) -> void:
	if not u.has("rams"): u.rams = {}
	var rams: Dictionary = u.rams
	var bid := int(b.id)
	if _clock < float(rams.get(bid, 0.0)): return
	var crushing := _crushes(u)
	rams[bid] = _clock + (0.45 if crushing else 1.1)
	u.bash = 1.0
	var speed := (u.vel as Vector3).length()
	if not crushing:
		# Ours keep to the streets: pushed off the wall, a corner knocked if
		# it came in at speed.
		var away := Vector3(u.pos.x - at.x, 0.0, u.pos.z - at.z)
		if away.length() > 0.01:
			var to: Vector3 = u.pos + away.normalized() * 0.6
			if walkable(to): u.pos = Vector3(to.x, float(map.ground_y(to.x, to.z)), to.z)
		if speed < 2.0: return
	var hit_at := Vector3(at.x, float(map.ground_y(at.x, at.z)) + 3.5, at.z)
	_smash(b, hit_at, 3.4, 3 if crushing else 1, fwd * (3.0 + speed * 0.5), "raider" if crushing else "ours")

## Knocks pieces out of building `b` round `at` and throws them as rubble
## along `push`; past half its pieces gone (a greybox one, BUILDING_HITS
## hits) it comes down.
func _smash(b: Dictionary, at: Vector3, radius: float, most: int, push: Vector3, cause: String) -> void:
	var bid := int(b.id)
	var fell: Array = view.knock(bid, at, radius, most) if view != null else []
	if fell.is_empty():
		debris.shatter(at, push, Color(0.78, 0.73, 0.64), 5, 0.8)
	for k in fell.size():
		var e: Array = fell[k]
		debris.shatter(e[0], push, e[1], 4 if k < 8 else 1, 0.9 if e[2] else 1.1)
	_puff(at, 2.6, DUST, 3.5, 10)
	_bhits[bid] = int(_bhits.get(bid, 0)) + 1
	var share: float = view.intact(bid) if view != null else 1.0
	var greybox: bool = share >= 0.999 and (view == null or (view.pieces_of(bid) as Array).is_empty())
	if share < 0.5 or (greybox and int(_bhits[bid]) >= BUILDING_HITS) or int(_bhits[bid]) >= 14:
		_collapse(b, push, cause)
	elif log_events and not fell.is_empty():
		print("walkers: %s knocks %d pieces off %s %d (%.0f%% standing)" % [cause, fell.size(), b.kind, bid, share * 100.0])

## Building `b` comes down: what stood falls as a heap of rubble in a cloud
## of dust, and the town loses it.
func _collapse(b: Dictionary, push: Vector3, cause: String) -> void:
	var bid := int(b.id)
	var rect: Rect2i = b.rect
	var centre: Vector3 = map.world_at(rect.position) + Vector3((rect.size.x - 1), 0.0, (rect.size.y - 1)) * float(map.cell_size) * 0.5
	centre.y = float(map.ground_y(centre.x, centre.z))
	var rest: Array = view.knock(bid, centre, 1e9, 100000) if view != null else []
	var each := clampi(110 / maxi(rest.size(), 1), 1, 4)
	for e: Array in rest:
		var out := Vector3((e[0] as Vector3).x - centre.x, 0.0, (e[0] as Vector3).z - centre.z) * 0.35
		debris.shatter(e[0], push * 0.3 + out, e[1], each, 1.1)
	if rest.is_empty():
		for k in 24:
			var at := centre + Vector3(randf_range(-1, 1) * rect.size.x, randf_range(1.0, 5.0), randf_range(-1, 1) * rect.size.y) * float(map.cell_size) * 0.45
			debris.shatter(at, push * 0.3, Color(0.78, 0.73, 0.64), 2, 1.1)
	for k in 4:
		var at := centre + Vector3(randf_range(-3, 3), 2.0 + k * 2.5, randf_range(-3, 3))
		_puff(at, 4.0 + k, DUST, 6.0, 12)
	hot = centre
	heat = 1.0
	var what := String(b.kind).replace("_", " ")
	match cause:
		"raider": said.emit("A raiding walker smashed through a %s" % what)
		"ours": said.emit("Our walker knocked down a %s" % what)
		_: said.emit("Shellfire brought down a %s" % what)
	var t0 := Time.get_ticks_usec()
	sim.demolish(rect.position)
	if log_events: print("walkers: %s brings down %s %d (%d pieces, %.1f ms)" % [cause, b.kind, bid, rest.size(), (Time.get_ticks_usec() - t0) / 1000.0])

## Where any shell bursts on the ground: the trees round it are blown over
## and a building it lands on or by loses pieces (`skip`: one already hit).
func _shell_lands(at: Vector3, power: float, skip: int) -> void:
	var c0: Vector2i = map.cell_at(at)
	var fl := _flora()
	var reach := 4.0 * sqrt(power)
	var r := ceili(reach / float(map.cell_size))
	var near := {}
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var c := c0 + Vector2i(di, dj)
			if not map.inside(c): continue
			var w: Vector3 = map.world_at(c)
			var off := Vector3(w.x - at.x, 0.0, w.z - at.z)
			if off.length() > reach: continue
			if fl != null: fl.topple(c, off)
			var b: Dictionary = sim.building_at(c)
			if not b.is_empty() and b.has("id") and int(b.id) != skip and not b.kind in OPEN_KINDS: near[int(b.id)] = b
	for bid: int in near:
		if sim.buildings.has(bid): _smash(near[bid], at + Vector3.UP * 1.5, 3.0 * sqrt(power), 2 + int(power), Vector3.ZERO, "shell")

func _bucket_units() -> void:
	_buckets.clear()
	for u: Dictionary in units:
		if u.dead or int(u.get("aboard", 0)) != 0: continue
		var k := Vector2i(floori(u.pos.x / BUCKET), floori(u.pos.z / BUCKET))
		var b: Array = _buckets.get(k, [])
		if b.is_empty(): _buckets[k] = b
		b.append(u)

## The live units in the buckets round p (within a bucket's side).
func _near(p: Vector3) -> Array:
	var k := Vector2i(floori(p.x / BUCKET), floori(p.z / BUCKET))
	var out := []
	for j in range(-1, 2):
		for i in range(-1, 2):
			var b: Array = _buckets.get(k + Vector2i(i, j), [])
			if not b.is_empty(): out.append_array(b)
	return out

func _nearest_foe_kind(u: Dictionary, reach: float, kind: String) -> Dictionary:
	var best := {}
	var bd := reach
	for o: Dictionary in units:
		if o.dead or int(o.side) == int(u.side) or o.kind != kind: continue
		var d := (o.pos as Vector3).distance_to(u.pos)
		if d < bd:
			bd = d
			best = o
	return best

func _kill(u: Dictionary) -> void:
	if not u.dead and battle: _fallen[clampi(int(u.side), 0, 1)] += 1 if u.kind != "walker" else 5
	if u.kind != "walker":
		u.dead = true
		_release(u)
		selected.erase(u)
		troops.grave(Vector3(u.pos.x, float(map.ground_y(u.pos.x, u.pos.z)), u.pos.z), float(u.yaw))
		return
	u.dead = true
	u.dead_t = 0.0
	u.path = PackedVector3Array()
	u.vel = Vector3.ZERO
	(u.ring as MeshInstance3D).visible = false
	selected.erase(u)
	(u.model as Node3D).call("wreck")
	_burst(u.pos + Vector3.UP * 5.0, true, 2.2)
	scars.burn(u.pos, 9.0)
	if randf() < COOK_OFF: u.cook = randf_range(1.0, 4.0)
	said.emit("Our walker is down" if int(u.side) == 0 else "A raiding walker is wrecked")

## A wreck's last act: the cook-off (if its magazine catches) and the
## ammunition popping after it.
func _wreck_step(u: Dictionary, delta: float) -> void:
	if float(u.cook) > 0.0:
		u.cook = float(u.cook) - delta
		if float(u.cook) <= 0.0: _cook_off(u)
	if float(u.pops) > 0.0:
		u.pops = float(u.pops) - delta
		u.pop_t = float(u.pop_t) - delta
		if float(u.pop_t) <= 0.0:
			u.pop_t = randf_range(0.12, 0.6)
			var at: Vector3 = u.pos + Vector3(randf_range(-2, 2), randf_range(3.0, 5.5), randf_range(-2, 2))
			_puff(at, randf_range(0.5, 0.9), Color(1.0, 0.82, 0.5, 0.95), 0.35, 5)
			if randf() < 0.4: _puff(at, 0.8, Color(0.15, 0.14, 0.13, 0.8), 2.0, 4)

func _cook_off(u: Dictionary) -> void:
	u.cook = -1.0
	u.pops = randf_range(3.5, 7.0)
	u.dead_t = minf(float(u.dead_t), 20.0)   # the column stands a good while
	var at: Vector3 = u.pos + Vector3.UP * 4.0
	if u.model != null: (u.model as Node3D).call("cook_off", _ground)
	hot = at
	heat = 1.0
	_puff(at, 4.2, Color(1.0, 0.62, 0.22, 0.95), 0.9, 16)
	_puff(at + Vector3.UP * 2.0, 3.0, Color(1.0, 0.85, 0.55, 0.9), 0.5, 10)
	_puff(at, 3.6, Color(0.08, 0.07, 0.06, 0.9), 5.0, 14)
	_blast(u.pos, 3.0)
	for o: Dictionary in units:
		if o.dead or o.kind != "walker": continue
		var d := (o.pos as Vector3).distance_to(u.pos)
		if d < 15.0: _hurt(o, 14.0 * (1.0 - d / 15.0))
	scars.burn(u.pos, 18.0)
	scars.shell(u.pos, 6.0)
	said.emit("Our walker cooks off!" if int(u.side) == 0 else "A raiding walker cooks off!")

## Sparks and a shower of flakes where a shell strikes armour.
func _sparks(at: Vector3) -> void:
	_puff(at, 0.7, Color(1.0, 0.9, 0.6, 1.0), 0.3, 8)
	_puff(at, 0.9, Color(0.35, 0.3, 0.26, 0.8), 1.4, 6)

func _burst(at: Vector3, big: bool, size := 1.0) -> void:
	hot = at if heat <= 0.05 else hot.lerp(at, 0.25)
	heat = 1.0
	_puff(at, (2.2 if big else 1.4) * size, Color(0.25, 0.22, 0.2, 0.85))
	if big: _puff(at + Vector3.UP, 1.2 * size, Color(1.0, 0.6, 0.25, 0.9), 0.5)

func _puff(at: Vector3, size: float, col: Color, life := 2.2, amount := 10) -> void:
	puffs.puff(at, size, col, life, amount)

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
	# Infantry walk in behind them.
	for m: Dictionary in spawn_squad(1, p - (home - p).normalized() * 20.0, 6, 0):
		_send(m, home + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)), "amove")
		m.free = false
	said.emit("Raiders! %d walkers and a rifle squad coming in from the %s" % [made, _bearing(p)])
	if log_events: print("walkers: raid of %d at %s" % [made, p])
	return made

func _bearing(p: Vector3) -> String:
	var d := p - home
	var a := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][int(round(a / 45.0)) % 8]

func summary() -> String:
	if battle:
		var air_s: String = air.summary()
		return battle_summary() + ("   " + air_s if air_s != "" else "")
	var mine := alive(0, "walker").size()
	var foes := alive(1).size()
	var m: Vector2 = trenches.metres()
	var s := "Walkers %d   Riflemen %d   Sappers %d   Trenches %d / %d m dug" % [mine, alive(0, "rifle").size(), alive(0, "sapper").size(), roundi(m.x), roundi(m.y)]
	var fallen: int = trenches.caved_m(0)
	if fallen > 0: s += " (%d m caved in)" % fallen
	var ship: String = carriers.summary()
	if ship != "": s += "   " + ship
	var planes: String = air.summary()
	if planes != "": s += "   " + planes
	if trench_tool: s += "   [TRENCH PLANNER: drag a line]"
	if not selected.is_empty(): s += " (%d selected)" % selected.size()
	if foes > 0: s += "   RAIDERS: %d walkers, %d men" % [alive(1, "walker").size(), alive(1, "rifle").size()]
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
		walkers.carriers.draw_overlay(self)
		walkers.air.draw_overlay(self)
		var pl: Variant = walkers.plan_line()
		if pl != null:
			draw_line(pl[0], pl[1], Color(0.95, 0.8, 0.45, 0.95), 3.0)
		for u: Dictionary in walkers.units:
			if u.dead: continue
			if u.kind != "walker":
				if walkers.selected.has(u):
					var ss: Variant = walkers._screen_of(u)
					if ss != null: draw_circle(ss, 4.0, Color(0.5, 1.0, 0.5, 0.9))
				continue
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

# --- battles ----------------------------------------------------------------

## Clears the field and sets two armies against each other: ours at the town,
## the rival's camped `dist` m off across the island, each with walkers, two
## squads and a front its sappers dig facing the other.
func _clear_field() -> void:
	for u: Dictionary in units:
		if u.model != null: (u.model as Node3D).queue_free()
	units.clear()
	selected.clear()
	for sh: Dictionary in _shells: (sh.node as Node).queue_free()
	_shells.clear()
	trenches.clear()

## A war's battle (scripts/city/nations.gd): `def` holds its town at
## `def_home`; `att` lands on that island's shore nearest `from` (the
## attacker's harbour) and marches on it. Each side a Dictionary: name,
## livery (walker_model.gd), tunic (Color), walkers, squads, men (cap),
## walker_cap; `player_is` the side you command (-1: you only watch). False
## when there is no shore to land on.
func start_war(def_home: Vector3, from: Vector3, def: Dictionary, att: Dictionary, box := Rect2i(), player_is := -1) -> bool:
	_clear_field()
	_find_raid_spots(def_home, box)
	if _reached.size() < 20: return false
	# The landing: reachable open ground at the water's edge, the nearest to
	# the attacker's harbour, at least 250 m from the town.
	var best := Vector2i(-1, -1)
	var bd := INF
	var fallback := Vector2i(-1, -1)
	var fd := INF
	for n: Vector2i in _reached:
		var p := world_of(n)
		var town_d := Vector2(p.x - def_home.x, p.z - def_home.z).length()
		if town_d < 250.0: continue
		var wet := false
		for o: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var m := n + o
			if _astar.is_in_boundsv(m) and _astar.is_point_solid(m) and map.terrain_at(m * K) == "sea": wet = true
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < fd and town_d < 900.0:
			fd = d
			fallback = n
		if wet and d < bd and town_d < 900.0:
			bd = d
			best = n
	if best.x < 0: best = fallback
	if best.x < 0: return false
	war = true
	names = [def.get("name", "the Navy"), att.get("name", "the Rival")]
	liveries = [def.get("livery", "navy"), att.get("livery", "rival")]
	colours = [def.get("colour", null), att.get("colour", null)]
	player_side = player_is
	caps = [{"men": int(def.get("men", MAX_MEN)), "walkers": int(def.get("walker_cap", MAX_WALKERS))},
		{"men": int(att.get("men", MAX_MEN)), "walkers": int(att.get("walker_cap", MAX_WALKERS))}]
	troops.set_tunics(def.get("tunic", null), att.get("tunic", null))
	homes[0] = def_home
	homes[1] = world_of(best)
	_begin([int(def.get("walkers", 3)), int(att.get("walkers", 3))], [int(def.get("squads", 2)), int(att.get("squads", 2))])
	said.emit("War: %s lands on %s's shore to the %s of its town" % [names[1], names[0], _bearing(homes[1])])
	if log_events: print("walkers: war battle %d, %s lands at %s (%.0f m from %s's town)" % [battle_no, names[1], homes[1], homes[1].distance_to(def_home), names[0]])
	return true

func start_battle(walkers_each := 4, dist := 450.0) -> bool:
	_clear_field()
	if war: _end_war_field()
	# The rival's camp: open ground about `dist` from the town by road.
	if _raid_spots.is_empty(): return false
	var best := _raid_spots[0]
	var bd := INF
	for n: Vector2i in _raid_spots:
		var d := absf(world_of(n).distance_to(home) - dist)
		if d < bd:
			bd = d
			best = n
	homes[1] = world_of(best)
	_begin([walkers_each, walkers_each], [2, 2])
	said.emit("Battle %d: the Navy holds the town, the Rival camps to the %s" % [battle_no, _bearing(homes[1])])
	if log_events: print("walkers: battle %d, rival camp at %s (%.0f m)" % [battle_no, homes[1], homes[1].distance_to(home)])
	return true

func _begin(walkers_of: Array, squads_of: Array) -> void:
	battle = true
	battle_no += 1
	_over_t = -1.0
	_battle_t = 0.0
	_fallen = [0, 0]
	_reinforce_t = REINFORCE_EVERY
	for side in 2:
		var walkers_each: int = walkers_of[side]
		var at: Vector3 = homes[side]
		var other: Vector3 = homes[1 - side]
		var toward := (other - at)
		toward.y = 0.0
		toward = toward.normalized()
		var across := toward.cross(Vector3.UP)
		var face := atan2(-toward.x, -toward.z)
		for i in walkers_each:
			var p := at + toward * 25.0 + across * (i - (walkers_each - 1) * 0.5) * SPACING
			var c := _nearest_open(node_of(p), 6)
			if c.x >= 0: spawn(side, world_of(c), face)
		for k in int(squads_of[side]):
			spawn_squad(side, at + across * 14.0 * (k - (int(squads_of[side]) - 1) * 0.5) * 2.0)
		plan_front(60.0, 70.0, side, other)
	commanders = [Commander.new(self, 0), Commander.new(self, 1)]
	hot = (homes[0] + homes[1]) * 0.5
	heat = 0.5

## After a war's battle: the field cleared, the town's own reach and raid
## spots again, our liveries back.
func _end_war_field() -> void:
	war = false
	battle = false
	commanders.clear()
	_clear_field()
	names = ["the Navy", "the Rival"]
	liveries = ["navy", "rival"]
	colours = [null, null]
	player_side = 0
	caps = [{"men": MAX_MEN, "walkers": MAX_WALKERS}, {"men": MAX_MEN, "walkers": MAX_WALKERS}]
	troops.set_tunics(null, null)
	homes[0] = home
	_find_raid_spots(null, land_box)

func stop_battle() -> void:
	battle = false
	commanders.clear()

func say_battle(text: String, at: Vector3) -> void:
	said.emit(text)
	if log_events: print("walkers: ", text)
	hot = at
	heat = maxf(heat, 0.6)

func _battle_step(delta: float) -> void:
	for c: RefCounted in commanders: c.step(delta)
	if _over_t >= 0.0:
		_over_t -= delta
		if _over_t < 0.0:
			if war: _end_war_field()
			else: start_battle()
		return
	_battle_t += delta
	# Reinforcements, both sides alike, up to a cap, for the battle's first part.
	_reinforce_t -= delta
	if _reinforce_t <= 0.0 and _battle_t < REINFORCE_FOR:
		_reinforce_t = REINFORCE_EVERY
		for side in 2:
			# None through to a camp the enemy has reached: an assault can finish.
			var overrun := false
			for o: Dictionary in alive(1 - side):
				if (o.pos as Vector3).distance_to(homes[side]) < 90.0: overrun = true
			if overrun: continue
			if alive(side, "rifle").size() + alive(side, "sapper").size() < int(caps[side].men):
				spawn_squad(side, homes[side], 6, 1)
			if alive(side, "walker").size() < int(caps[side].walkers) and randf() < 0.6:
				var c := _nearest_open(node_of(homes[side]), 8)
				if c.x >= 0: spawn(side, world_of(c), 0.0)
	if _battle_t > BATTLE_MAX:
		var a: float = commanders[0].strength(0)
		var b: float = commanders[1].strength(1)
		var w := 0 if a >= b else 1
		wins[w] += 1
		_over_t = 20.0
		if war:
			say_battle("Time: %s holds the field on strength. The armies stand down in 20 s" % names[w], homes[1 - w])
			battle_over.emit(w, _fallen.duplicate())
			return
		say_battle("Time: %s wins battle %d on strength (Navy %d, Rival %d). A new battle in 20 s" % [
			"the Navy" if w == 0 else "the Rival", battle_no, wins[0], wins[1]], homes[1 - w])
		return
	# A side with no walkers and no riflemen has lost.
	for side in 2:
		if alive(side, "walker").is_empty() and alive(side, "rifle").is_empty():
			wins[1 - side] += 1
			_over_t = 20.0
			if war:
				say_battle("%s wins the battle%s. The armies stand down in 20 s" % [names[1 - side],
					" and takes the shore" if side == 0 else ", the landing thrown back into the sea"], homes[side])
				battle_over.emit(1 - side, _fallen.duplicate())
				return
			say_battle("%s wins battle %d (Navy %d, Rival %d). A new battle in 20 s" % [
				"The Navy" if side == 1 else "The Rival", battle_no, wins[0], wins[1]], homes[side])
			return

func battle_summary() -> String:
	if war:
		return "WAR   %s %d walkers %d men (%s)  vs  %s %d walkers %d men (%s)" % [names[0],
			alive(0, "walker").size(), alive(0, "rifle").size() + alive(0, "sapper").size(), commanders[0].phase if commanders.size() > 0 else "-",
			names[1], alive(1, "walker").size(), alive(1, "rifle").size() + alive(1, "sapper").size(), commanders[1].phase if commanders.size() > 1 else "-"]
	var s := "BATTLE %d   Navy %d walkers %d men (%s)  vs  Rival %d walkers %d men (%s)   wins %d-%d" % [battle_no,
		alive(0, "walker").size(), alive(0, "rifle").size() + alive(0, "sapper").size(), commanders[0].phase if commanders.size() > 0 else "-",
		alive(1, "walker").size(), alive(1, "rifle").size() + alive(1, "sapper").size(), commanders[1].phase if commanders.size() > 1 else "-",
		wins[0], wins[1]]
	return s

func _muster_step(delta: float) -> void:
	_muster_t -= delta
	if _muster_t > 0.0: return
	_muster_t = MUSTER_EVERY
	var g: Dictionary = sim.goods
	if alive(0, "rifle").size() < 6 and float(g.get("food", 0.0)) >= 60.0 and float(g.get("coin", 0.0)) >= 40.0:
		g.food = float(g.food) - float(SQUAD_COST.food)
		g.coin = float(g.coin) - float(SQUAD_COST.coin)
		var need_sappers := maxi(2 - alive(0, "sapper").size(), 0)
		spawn_squad(0, home + Vector3(0, 0, 30), 6, need_sappers)
		said.emit("The town musters a rifle squad")
	elif alive(0, "sapper").size() < 2 and float(g.get("food", 0.0)) >= 20.0:
		g.food = float(g.food) - 10.0
		spawn_squad(0, home + Vector3(0, 0, 30), 0, 1)
	if alive(0, "walker").size() < 2 and float(g.get("stone", 0.0)) >= 400.0 and float(g.get("coin", 0.0)) >= 100.0:
		raise_walker()
