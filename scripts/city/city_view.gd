extends Node3D
## Draws the city sim (city_sim.gd) on the island: one MultiMesh per building
## kind and one for the player's roads, so a town of hundreds is a handful of
## draw calls. Rebuilt only when the sim places or removes something.
##
## Dressing: `dresser` (Callable(plot: Dictionary) -> Dictionary) is the WFC
## lane's hook (island-contract.md: WFC -> Core). When it returns a building
## with `modules`, each module is instanced from `modules_lib`
## (moduleId -> Mesh) in plot-local cells; anything else stands as a greybox
## block in the kind's colour.

const Types = preload("res://scripts/city/building_types.gd")
## Kinds another view draws (no greybox block here): the airship docks
## (scripts/city/airships/airship_view.gd).
const DRAWN_ELSEWHERE := ["airship_dock"]

var sim: RefCounted
var map: RefCounted
var dresser: Callable
var modules_lib: Dictionary = {}
## Batched kits (one mesh a piece for every style): moduleId -> library key,
## and (sRGB tint, moduleId) -> the instance's custom data. Unset, each
## moduleId is its own mesh and the custom data is the linear tint.
var batch_key: Callable
var custom_of: Callable
## Floor height of one level, for modules and greybox blocks (m).
var level_height := 3.2

var _kinds: Dictionary = {}     # kind -> MultiMeshInstance3D
var _modules: Dictionary = {}   # moduleId -> MultiMeshInstance3D
var _roads: MultiMeshInstance3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _dressed: Dictionary = {}   # building id -> WFC building
var _dirty := true
## Building sites (city_sim.gd stages): stone footings, then timber
## scaffolding round walls with no roof, then the roof on, still in its
## scaffold; a house taking on a storey stands in scaffolding again.
var _footings: MultiMeshInstance3D
var _poles: MultiMeshInstance3D
var _planks: MultiMeshInstance3D
const TIMBER := Color(0.47, 0.37, 0.27)
const FOOTING := Color(0.5, 0.46, 0.4)
## Pieces left off a building whose roof isn't on yet, and the dressing
## (yards, fences, lines, vines) that waits till it is finished.
const ROOF_PIECES := ["roof_", "parapet", "bell_gable", "line_across"]
const DRESSING := ["yard_", "edge_", "line_across", "wall_vine", "court", "garden"]

func setup(city: RefCounted) -> void:
	sim = city
	map = city.map
	sim.placed.connect(_on_change)
	sim.removed.connect(_on_change)
	_roads = _multi("Roads", _box(Vector3(map.cell_size, 0.12, map.cell_size)), Types.kind("road").color)
	_footings = _multi("Footings", _box(Vector3.ONE), FOOTING)
	_poles = _multi("ScaffoldPoles", _box(Vector3(0.14, 1.0, 0.14)), TIMBER)
	_planks = _multi("ScaffoldBoards", _box(Vector3(1.0, 0.07, 0.45)), TIMBER.lightened(0.12))
	if sim.has_signal("staged"): sim.staged.connect(_on_staged)
	_ghost = MeshInstance3D.new()
	_ghost.name = "Ghost"
	_ghost.mesh = BoxMesh.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	add_child(_ghost)

func _on_change(b: Dictionary) -> void:
	if b.is_empty(): return
	if b.kind != Types.ROAD and int(b.id) > 0:
		if sim.buildings.has(b.id) and dresser.is_valid():
			var built: Variant = dresser.call(sim.plot_for(b))
			if built is Dictionary and not (built as Dictionary).is_empty(): _dressed[b.id] = built
		else:
			_dressed.erase(b.id)
	_dirty = true

## A stage done: the same building, unless it took on a storey (dress it again).
func _on_staged(b: Dictionary) -> void:
	if int(b.get("extra", 0)) != int((_dressed.get(b.id, {}) as Dictionary).get("extra", 0)):
		_on_change(b)
		if _dressed.has(b.id): _dressed[b.id]["extra"] = int(b.get("extra", 0))
	_dirty = true

func _process(_delta: float) -> void:
	if _dirty: rebuild()

func rebuild() -> void:
	_dirty = false
	# Roads.
	var cells: Array[Vector2i] = []
	for i in sim.roads.size():
		if sim.roads[i] == 1: cells.append(Vector2i(i % map.width, i / map.width))
	_roads.multimesh.instance_count = cells.size()
	for n in cells.size():
		_roads.multimesh.set_instance_transform(n, Transform3D(Basis(), map.world_at(cells[n]) + Vector3.UP * 0.06))
	# Greybox blocks by kind, modules by id.
	var by_kind: Dictionary = {}
	var by_module: Dictionary = {}
	var footings: Array = []
	var poles: Array = []
	var planks: Array = []
	for b: Dictionary in sim.buildings.values():
		var stage := int(b.get("stage", Types.FINISHED))
		var first := not bool(b.get("done", true))
		if stage < Types.FINISHED and first and stage == Types.FOUNDATION:
			footings.append(_footing(b))
			continue
		var built: Dictionary = _dressed.get(b.id, {})
		var top := 0.0
		if built.has("modules") and _has_modules(built.modules):
			top = _place_modules(b, built, by_module, stage if first else Types.FINISHED)
		elif b.kind in DRAWN_ELSEWHERE:
			continue
		else:
			if not by_kind.has(b.kind): by_kind[b.kind] = []
			var t := _block(b)
			if first and stage < Types.FINISHED:
				# Greybox going up: a share of its height a stage.
				var k := 0.45 if stage == Types.WALLS else 0.8
				var bottom := t.origin.y - t.basis.y.y * 0.5
				t.basis.y *= k
				t.origin.y = bottom + t.basis.y.y * 0.5
			(by_kind[b.kind] as Array).append(t)
			top = t.origin.y + t.basis.y.y * 0.5
		if stage < Types.FINISHED: _scaffold(b, top, poles, planks)
	_fill(_footings, footings)
	_fill(_poles, poles)
	_fill(_planks, planks)
	for k: String in _kinds.keys():
		if not by_kind.has(k): (_kinds[k] as MultiMeshInstance3D).multimesh.instance_count = 0
	for k: String in by_kind:
		var mmi := _kind_multi(k)
		var list: Array = by_kind[k]
		mmi.multimesh.instance_count = list.size()
		for n in list.size(): mmi.multimesh.set_instance_transform(n, list[n])
	for id: String in _modules.keys():
		if not by_module.has(id): (_modules[id] as MultiMeshInstance3D).multimesh.instance_count = 0
	for id: String in by_module:
		var mmi := _module_multi(id)
		var list: Array = by_module[id]
		mmi.multimesh.instance_count = list.size()
		for n in list.size():
			mmi.multimesh.set_instance_transform(n, list[n][0])
			mmi.multimesh.set_instance_custom_data(n, list[n][1])
			mmi.multimesh.set_instance_color(n, Color.WHITE)

## A greybox block over a building's rect: on its highest cell, as tall as
## its floors (houses two, halls one and a half), a hair inside the rect.
func _block(b: Dictionary) -> Transform3D:
	var rect: Rect2i = b.rect
	var top := -INF
	var low := INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var h: float = map.height_at(Vector2i(x, y))
			top = maxf(top, h)
			low = minf(low, h)
	var floors := 2.0 if b.kind == "house" else (0.25 if b.kind in ["farm", "olive_grove", "airship_dock"] else 1.5)
	var size := Vector3(rect.size.x * map.cell_size * 0.9, floors * level_height + (top - low), rect.size.y * map.cell_size * 0.9)
	var a: Vector3 = map.world_at(rect.position)
	var centre := a + Vector3((rect.size.x - 1) * map.cell_size * 0.5, 0.0, (rect.size.y - 1) * map.cell_size * 0.5)
	centre.y = low + map.sea_y + size.y * 0.5
	return Transform3D(Basis().scaled(size), centre)

func _has_modules(mods: Variant) -> bool:
	if not mods is Array or (mods as Array).is_empty(): return false
	for m: Dictionary in mods:
		if modules_lib.has(_key(String(m.get("moduleId", "")))): return true
	return false

func _key(id: String) -> String:
	return String(batch_key.call(id)) if batch_key.is_valid() else id

## Places `built`'s modules for `b` as far as `stage` has them (walls with
## no roof, roofed with no dressing, or all). Returns the top's world height.
func _place_modules(b: Dictionary, built: Dictionary, out: Dictionary, stage := Types.FINISHED) -> float:
	var top := -INF
	var rect: Rect2i = b.rect
	var origin_h := float(built.get("originHeight", sim.plot_for(b).baseHeight))
	var storey := float(built.get("storey", level_height))
	var srgb: Color = built.get("tint", Color.WHITE)
	var tint := srgb.srgb_to_linear()
	tint.a = 1.0
	for m: Dictionary in built.modules:
		var mid := String(m.get("moduleId", ""))
		var id := _key(mid)
		if not modules_lib.has(id): continue
		if stage < Types.FINISHED:
			var piece := mid.get_slice("/", 1)
			if stage < Types.ROOFED and _starts(piece, ROOF_PIECES): continue
			if _starts(piece, DRESSING): continue
		var data: Color = custom_of.call(srgb, mid) if custom_of.is_valid() else tint
		var c := rect.position + Vector2i(int(m.get("x", 0)), int(m.get("y", 0)))
		var p: Vector3 = map.world_at(c)
		p.y = origin_h + map.sea_y + float(m.get("level", 0)) * storey
		# Modules face local +Z; rotation 1 faces east (+x).
		var basis := Basis(Vector3.UP, PI * 0.5 * int(m.get("rotation", 0)))
		var sy := float(m.get("scaleY", 1.0))
		if sy != 1.0: basis = basis * Basis.from_scale(Vector3(1.0, sy, 1.0))
		if not out.has(id): out[id] = []
		(out[id] as Array).append([Transform3D(basis, p), data])
		top = maxf(top, p.y + storey)
	return top if top > -INF else origin_h + map.sea_y + storey

static func _starts(piece: String, list: Array) -> bool:
	for k: String in list:
		if piece.begins_with(k): return true
	return false

## Stone footings over a site's rect: a low course on its lowest ground.
func _footing(b: Dictionary) -> Transform3D:
	var rect: Rect2i = b.rect
	var low := INF
	var top := -INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var h: float = map.height_at(Vector2i(x, y))
			low = minf(low, h)
			top = maxf(top, h)
	var size := Vector3(rect.size.x * map.cell_size * 0.92, (top - low) + 0.7, rect.size.y * map.cell_size * 0.92)
	var a: Vector3 = map.world_at(rect.position)
	var centre := a + Vector3((rect.size.x - 1) * map.cell_size * 0.5, 0.0, (rect.size.y - 1) * map.cell_size * 0.5)
	centre.y = low + map.sea_y + size.y * 0.5 - 0.3
	return Transform3D(Basis().scaled(size), centre)

## Timber scaffolding round a site's rect up to `top` (world y): standards
## at every cell corner along the edges, boards at each storey all round.
func _scaffold(b: Dictionary, top: float, poles: Array, planks: Array) -> void:
	var rect: Rect2i = b.rect
	var cs: float = map.cell_size
	var a: Vector3 = map.world_at(rect.position) - Vector3(cs * 0.5, 0, cs * 0.5)
	var low := INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			low = minf(low, map.height_at(Vector2i(x, y)))
	var y0: float = low + map.sea_y - 0.5
	var h := maxf(top + 1.0 - y0, 2.0)
	var w := rect.size.x * cs + 1.2
	var d := rect.size.y * cs + 1.2
	var o := a - Vector3(0.6, 0, 0.6)
	o.y = 0.0
	# Standards along the four sides.
	var nx := rect.size.x + 1
	var nz := rect.size.y + 1
	for k in nx:
		for z in [0.0, d]:
			poles.append(Transform3D(Basis().scaled(Vector3(1, h, 1)), o + Vector3(k * w / (nx - 1), y0 + h * 0.5, z)))
	for k in range(1, nz - 1):
		for x in [0.0, w]:
			poles.append(Transform3D(Basis().scaled(Vector3(1, h, 1)), o + Vector3(x, y0 + h * 0.5, k * d / (nz - 1))))
	# Boards a storey apart.
	var lift := level_height
	var yb := y0 + lift
	while yb < y0 + h - 0.3:
		planks.append(Transform3D(Basis().scaled(Vector3(w, 1, 1)), o + Vector3(w * 0.5, yb, 0.0)))
		planks.append(Transform3D(Basis().scaled(Vector3(w, 1, 1)), o + Vector3(w * 0.5, yb, d)))
		planks.append(Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis().scaled(Vector3(d, 1, 1)), o + Vector3(0.0, yb, d * 0.5)))
		planks.append(Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis().scaled(Vector3(d, 1, 1)), o + Vector3(w, yb, d * 0.5)))
		yb += lift

func _fill(mmi: MultiMeshInstance3D, list: Array) -> void:
	mmi.multimesh.instance_count = list.size()
	for n in list.size(): mmi.multimesh.set_instance_transform(n, list[n])

## The placement ghost over `rect`, green when it fits, red when not.
func show_ghost(rect: Rect2i, ok: bool) -> void:
	if rect.size == Vector2i.ZERO:
		_ghost.visible = false
		return
	var a: Vector3 = map.world_at(rect.position)
	var top := -INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			top = maxf(top, map.height_at(Vector2i(x, y)))
	var size := Vector3(rect.size.x * map.cell_size, 1.5, rect.size.y * map.cell_size)
	(_ghost.mesh as BoxMesh).size = size
	_ghost.global_position = a + Vector3((rect.size.x - 1) * map.cell_size * 0.5, 0.0, (rect.size.y - 1) * map.cell_size * 0.5)
	_ghost.global_position.y = maxf(top, 0.0) + map.sea_y + 0.75
	_ghost_mat.albedo_color = Color(0.3, 0.9, 0.4, 0.45) if ok else Color(0.95, 0.25, 0.2, 0.45)
	_ghost.visible = true

func hide_ghost() -> void:
	_ghost.visible = false

func _kind_multi(kind: String) -> MultiMeshInstance3D:
	if not _kinds.has(kind):
		_kinds[kind] = _multi("Kind_" + kind, _box(Vector3.ONE), Types.kind(kind).get("color", Color.WHITE))
	return _kinds[kind]

func _module_multi(id: String) -> MultiMeshInstance3D:
	if not _modules.has(id):
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Module_" + id
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		# Compatibility renders custom data without colours pitch black.
		mm.use_colors = true
		mm.mesh = modules_lib[id]
		mmi.multimesh = mm
		add_child(mmi)
		_modules[id] = mmi
	return _modules[id]

func _multi(n: String, mesh: Mesh, color: Color) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mmi.material_override = mat
	add_child(mmi)
	return mmi

static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
