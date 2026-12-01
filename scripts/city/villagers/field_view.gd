extends Node3D
## Draws the farm fields and fences (fields.gd) in the town's kit style
## (scripts/island_town/med_kit.gd: its pieces, geometry and material), set
## in the 1890s: ploughed furrows with the crop coming up green and ripening
## gold, split-rail fences of weathered chestnut, dry-stone walls (the kit's
## own), five-bar wooden field gates, and a wrought-iron gate between stone
## piers where a wall has its opening. One MultiMesh a kind of piece, rebuilt
## when the fields change and now and then as the crops grow.

const Kit = preload("res://scripts/island_town/med_kit.gd")
const Fields = preload("res://scripts/city/villagers/fields.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

## Days between redraws for crop growth.
const GROW_REDRAW := 0.1
const SPROUT := Color("5f8a34")
const RIPE := Color("c9a95a")
const RAIL := Color("8a7a66")
const POST := Color("6e5f4e")
const IRON := Color("1e1f22")
const PIER := Color("bdb3a0")

var fields: RefCounted
var sim: RefCounted
var map: RefCounted
var _soil: MultiMeshInstance3D
var _crop: MultiMeshInstance3D
var _pieces: Dictionary = {}    # name -> MultiMeshInstance3D
var _ver := -1
var _drawn_day := -INF
## The cells in and round the fields (map indices), and each tilled cell's
## pose on the ground, kept between redraws.
var _cells := PackedInt32Array()
var _pose: Dictionary = {}

func setup(f: RefCounted) -> void:
	fields = f
	sim = f.sim
	map = f.map
	var cell: float = map.cell_size
	_soil = _multi("Soil", _soil_mesh(cell), false)
	_crop = _multi("Crop", _crop_mesh(cell), true)
	_pieces["wood"] = _multi("SplitRail", _rail_mesh(cell), false)
	_pieces["stone"] = _multi("DryStone", Kit.mesh("edge_drystone", "hydra_stone", cell), false)
	_pieces["wood_gate"] = _multi("FieldGate", _field_gate_mesh(cell), false)
	_pieces["stone_gate"] = _multi("IronGate", _iron_gate_mesh(cell), false)

func _process(_delta: float) -> void:
	var day: float = sim.day
	if fields.version != _ver or day - _drawn_day >= GROW_REDRAW: rebuild()

func rebuild() -> void:
	var day: float = sim.day
	_drawn_day = day
	# Only the fields' own cells (and the edges round them) are looked at, not
	# the whole map: a scan of every cell cost ~80 ms, once a sim tenth of a day
	# (a second), and read as a stutter. The cells and their ground poses are
	# kept until the fields change; a growth redraw only re-poses the crop.
	if fields.version != _ver:
		_ver = fields.version
		_cells = PackedInt32Array()
		var w: int = map.width
		var seen := {}
		for f: Dictionary in fields.fields.values():
			var r: Rect2i = (f.rect as Rect2i).grow(1)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var c := Vector2i(x, y)
					if not map.inside(c): continue
					var i: int = map.index(c)
					if seen.has(i): continue
					seen[i] = true
					_cells.append(i)
		var soil: Array = []
		for i in _cells:
			if fields.ground[i] != Fields.TILLED: continue
			if not _pose.has(i): _pose[i] = _on_ground(Vector2i(i % w, i / w))
			soil.append(_pose[i])
		_fill(_soil, soil)
		var by: Dictionary = {"wood": [], "stone": [], "wood_gate": [], "stone_gate": []}
		for i in _cells:
			var b: int = fields.built[i]
			if b == 0: continue
			for side in 2:
				if b & (1 << side) == 0: continue
				var e: int = i * 2 + side
				var f: int = fields.edge_fence(e)
				var key := ("stone" if f & 3 == Fields.STONE else "wood") + ("_gate" if f & Fields.GATE else "")
				(by[key] as Array).append(_on_edge(e))
		for key: String in by: _fill(_pieces[key], by[key])
	var crop: Array = []
	for i in _cells:
		if fields.ground[i] != Fields.TILLED: continue
		var grow := clampf((day - fields.sown[i]) / Defs.GROW_DAYS, 0.0, 1.0)
		if grow < 0.08: continue
		var t: Transform3D = _pose[i]
		var k := Transform3D(t.basis * Basis.from_scale(Vector3(1.0, grow, 1.0)), t.origin)
		crop.append([k, SPROUT.lerp(RIPE, smoothstep(0.6, 1.0, grow))])
	_fill(_crop, crop)

## A cell's patch, laid on the ground's slope.
func _on_ground(c: Vector2i) -> Transform3D:
	var p: Vector3 = map.world_at(c)
	var h: float = map.cell_size * 0.5
	var y: float = map.ground_y(p.x, p.z)
	var dx: float = map.ground_y(p.x + h, p.z) - map.ground_y(p.x - h, p.z)
	var dz: float = map.ground_y(p.x, p.z + h) - map.ground_y(p.x, p.z - h)
	# Shear so the patch follows the slope, its rows still upright.
	var basis := Basis(Vector3(1.0, dx / (2.0 * h), 0.0), Vector3.UP, Vector3(0.0, dz / (2.0 * h), 1.0))
	# Lift the plane over any bump of the ground inside the cell.
	var lift := 0.0
	for sz in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for sx in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var gy: float = map.ground_y(p.x + sx * h, p.z + sz * h)
			var plane: float = y + (sx * dx + sz * dz) * 0.5
			lift = maxf(lift, gy - plane)
	return Transform3D(basis, Vector3(p.x, y + lift + 0.15, p.z))

## A fence piece on edge `e`: the kit's pieces stand on a cell's +Z side,
## so a south edge is its north cell's piece as is and an east edge its west
## cell's turned a quarter (rotation 1 faces east). Sheared to the slope.
func _on_edge(e: int) -> Transform3D:
	var i := e >> 1
	var c := Vector2i(i % map.width, i / map.width)
	var p: Vector3 = map.world_at(c)
	var h: float = map.cell_size * 0.5
	var south := e & 1 == 1
	var mid := p + (Vector3(0, 0, h) if south else Vector3(h, 0, 0))
	var along := Vector3(1, 0, 0) if south else Vector3(0, 0, -1)
	var a: Vector3 = mid - along * h
	var b: Vector3 = mid + along * h
	var ya: float = map.ground_y(a.x, a.z)
	var yb: float = map.ground_y(b.x, b.z)
	var turn := Basis() if south else Basis(Vector3.UP, PI * 0.5)
	# The piece's local x runs `along`; lean it so both ends meet the ground.
	var x_axis: Vector3 = turn.x + Vector3.UP * ((yb - ya) / (2.0 * h))
	var basis := Basis(x_axis, Vector3.UP, turn.z)
	var origin := p
	origin.y = (ya + yb) * 0.5 - 0.05
	return Transform3D(basis, origin)

func _fill(mmi: MultiMeshInstance3D, list: Array) -> void:
	var mm := mmi.multimesh
	mm.instance_count = list.size()
	for n in list.size():
		var item: Variant = list[n]
		if item is Array:
			mm.set_instance_transform(n, item[0])
			mm.set_instance_color(n, item[1])
		else:
			mm.set_instance_transform(n, item)
			mm.set_instance_color(n, Color.WHITE)
		mm.set_instance_custom_data(n, Color(1, 1, 1, 1))

func _multi(n: String, mesh: Mesh, coloured: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	# Compatibility renders custom data without colours pitch black.
	mm.use_colors = true
	mm.mesh = mesh
	mmi.multimesh = mm
	if coloured:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.95
		mmi.material_override = mat
	add_child(mmi)
	return mmi

## --- Pieces (the kit's geometry: centred on the cell, fence on its +Z side) ---

func _done(g: RefCounted) -> ArrayMesh:
	var m: ArrayMesh = g.commit()
	m.surface_set_material(0, Kit.material())
	return m

## Ploughed ground: a deep block of soil whose top rises and falls in
## furrows across the cell (crests under the crop rows), shaded by
## shaders/tilled_soil.gdshader, which bump-maps the furrows, clods and
## plough streaks onto it.
const FURROW_RISE := 0.14
func _soil_mesh(cell: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := cell * 0.5
	var rows := 5
	var steps := rows * 8
	var pitch := cell / rows
	var top := func(z: float) -> float: return FURROW_RISE * (0.5 - 0.5 * cos(TAU * (z + h) / pitch))
	for k in steps:
		var z0 := -h + cell * k / steps
		var z1 := -h + cell * (k + 1) / steps
		var y0: float = top.call(z0)
		var y1: float = top.call(z1)
		var n0 := Vector3(0, 1, -FURROW_RISE * 0.5 * TAU * sin(TAU * (z0 + h) / pitch) / pitch).normalized()
		var n1 := Vector3(0, 1, -FURROW_RISE * 0.5 * TAU * sin(TAU * (z1 + h) / pitch) / pitch).normalized()
		# Two triangles, wound clockwise seen from above (Godot's front).
		for v: Array in [[Vector3(-h, y0, z0), n0], [Vector3(h, y0, z0), n0], [Vector3(h, y1, z1), n1],
				[Vector3(-h, y0, z0), n0], [Vector3(h, y1, z1), n1], [Vector3(-h, y1, z1), n1]]:
			st.set_normal(v[1])
			st.add_vertex(v[0])
	# Sides, down deep so the coarse ground mesh never shows through on a slope.
	var lo := -1.2
	var quads := [
		[Vector3(-h, lo, h), Vector3(h, lo, h), Vector3(h, 0, h), Vector3(-h, 0, h), Vector3(0, 0, 1)],
		[Vector3(h, lo, -h), Vector3(-h, lo, -h), Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(0, 0, -1)],
		[Vector3(h, lo, h), Vector3(h, lo, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(1, 0, 0)],
		[Vector3(-h, lo, -h), Vector3(-h, lo, h), Vector3(-h, 0, h), Vector3(-h, 0, -h), Vector3(-1, 0, 0)],
	]
	for q: Array in quads:
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_normal(q[4])
			st.add_vertex(q[idx])
	var m := st.commit()
	m.surface_set_material(0, soil_material(cell))
	return m

static var _soil_mat: ShaderMaterial

static func soil_material(cell: float) -> ShaderMaterial:
	if _soil_mat == null:
		_soil_mat = ShaderMaterial.new()
		_soil_mat.shader = load("res://shaders/tilled_soil.gdshader")
		_soil_mat.set_shader_parameter("cell", cell)
	return _soil_mat

## The crop along the ridges (white: the instance colour paints it).
func _crop_mesh(cell: float) -> ArrayMesh:
	var g: RefCounted = Kit._Geo.new()
	var h := cell * 0.5
	var rows := 5
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for r in rows:
		var z := -h + (r + 0.5) * cell / rows
		var x := -h + 0.12
		while x < h - 0.15:
			var tall := rng.randf_range(0.5, 0.85)
			var dz := rng.randf_range(-0.1, 0.1)
			g.box(Vector3(x, 0.08, z + dz - 0.04), Vector3(x + 0.07, 0.08 + tall, z + dz + 0.04), Color.WHITE, false)
			x += rng.randf_range(0.1, 0.17)
	var m: ArrayMesh = g.commit()
	# Vertex colours stay white so the instance colour shows as it is.
	return m

## Split-rail: rough posts at the ends and the middle, three split rails.
func _rail_mesh(cell: float) -> ArrayMesh:
	var g: RefCounted = Kit._Geo.new()
	var h := cell * 0.5
	var z := h - 0.1
	for x in [-h + 0.06, 0.0]:
		g.box(Vector3(x - 0.07, -0.3, z - 0.07), Vector3(x + 0.07, 1.25, z + 0.07), POST, false)
	for k in 3:
		var y := 0.35 + k * 0.33
		var sag := 0.03 * (k % 2)
		g.box(Vector3(-h, y - sag, z - 0.05), Vector3(h, y + 0.08 - sag, z + 0.03), RAIL.lightened(0.05 * k), false)
	return _done(g)

## A five-bar wooden field gate, its brace across, hung on two stout posts.
func _field_gate_mesh(cell: float) -> ArrayMesh:
	var g: RefCounted = Kit._Geo.new()
	var h := cell * 0.5
	var z := h - 0.1
	for x in [-h + 0.1, h - 0.1]:
		g.box(Vector3(x - 0.11, -0.3, z - 0.11), Vector3(x + 0.11, 1.45, z + 0.11), POST.darkened(0.1), false)
	var x0 := -h + 0.25
	var x1 := h - 0.25
	for k in 5:
		var y := 0.2 + k * 0.24
		g.box(Vector3(x0, y, z - 0.03), Vector3(x1, y + 0.08, z + 0.03), RAIL.lightened(0.12), false)
	for x in [x0, x1]:
		g.box(Vector3(x, 0.2, z - 0.04), Vector3(x + 0.09, 1.24, z + 0.04), RAIL, false)
	# The diagonal brace, in short steps.
	var steps := 8
	for s in steps:
		var u := float(s) / steps
		var bx := lerpf(x0 + 0.1, x1 - 0.2, u)
		var by := lerpf(0.22, 1.1, u)
		g.box(Vector3(bx, by, z + 0.03), Vector3(bx + (x1 - x0) / steps, by + 0.1, z + 0.07), RAIL, false)
	return _done(g)

## Two dressed stone piers with caps and a wrought-iron gate between them:
## bars, rails, finials and a scroll on top.
func _iron_gate_mesh(cell: float) -> ArrayMesh:
	var g: RefCounted = Kit._Geo.new()
	var h := cell * 0.5
	var z := h - 0.2
	for x in [-h + 0.25, h - 0.25]:
		g.box(Vector3(x - 0.25, -0.3, z - 0.25), Vector3(x + 0.25, 1.6, z + 0.2), PIER, false)
		g.box(Vector3(x - 0.3, 1.6, z - 0.3), Vector3(x + 0.3, 1.72, z + 0.25), PIER.lightened(0.08), false)
		g.box(Vector3(x - 0.12, 1.72, z - 0.12), Vector3(x + 0.12, 1.88, z + 0.08), PIER.lightened(0.04), false)
	var x0 := -h + 0.5
	var x1 := h - 0.5
	for y in [0.15, 0.7, 1.3]:
		g.box(Vector3(x0, y, z - 0.03), Vector3(x1, y + 0.05, z + 0.01), IRON, false)
	var n := 11
	for k in n:
		var x := lerpf(x0 + 0.05, x1 - 0.05, float(k) / (n - 1))
		var top := 1.45 + 0.12 * sin(PI * float(k) / (n - 1))
		g.box(Vector3(x - 0.015, 0.05, z - 0.02), Vector3(x + 0.015, top, z), IRON, false)
		g.box(Vector3(x - 0.035, top, z - 0.03), Vector3(x + 0.035, top + 0.07, z + 0.01), IRON, false)
	# A scroll at the middle of the top rail.
	for s in 6:
		var a := TAU * s / 6.0
		var cx := 0.12 * cos(a)
		var cy := 1.0 + 0.12 * sin(a)
		g.box(Vector3(cx - 0.025, cy - 0.025, z - 0.02), Vector3(cx + 0.025, cy + 0.025, z), IRON, false)
	return _done(g)
