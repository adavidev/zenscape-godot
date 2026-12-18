extends Node3D
## Draws the farm fields and fences (fields.gd) in the town's kit style
## (scripts/island_town/med_kit.gd: its pieces, geometry and material), set
## in the 1890s: ploughed furrows with the crop coming up green and ripening
## gold, split-rail fences of weathered chestnut, dry-stone walls (the kit's
## own), five-bar wooden field gates, and a wrought-iron gate between stone
## piers where a wall has its opening.
##
## Fields are Voronoi parcels on the cell grid. Their fence lines, staircases
## of cell edges, are drawn as the straight, angled property lines they stand
## for: every run of fence between junctions (where lines meet, or the kind
## changes) is simplified once (Douglas-Peucker), so two fields sharing a line
## share the same one. A field's soil is its outline cut into small pieces
## draped on the ground, each piece belonging to a cell and shown once that
## cell is ploughed (shaders/tilled_soil.gdshader: furrows along the plough's
## axis). The crop stands in rows on the furrows' crests and grows in its
## shader (shaders/field_crop.gdshader) by the sim's day. The shapes are
## worked out when the layout changes; a redraw after a task only picks which
## pieces show.

const Kit = preload("res://scripts/island_town/med_kit.gd")
const Fields = preload("res://scripts/city/villagers/fields.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

const RAIL := Color("8a7a66")
const POST := Color("6e5f4e")
const IRON := Color("1e1f22")
const PIER := Color("bdb3a0")
## How far (cells) a property line may stray from its cell edges.
const LINE_TOLERANCE := 0.8
## Soil and crop over the ground (m).
const LIFT := 0.12
## Furrow spacing (m); the crop stands on the crests.
const PITCH := 0.6
## Crop: one instance a stretch of row this long (m).
const ROW_PIECE := 1.5
## Least days between redraws after tasks.
const REDRAW_EVERY := 0.01

var fields: RefCounted
var sim: RefCounted
var map: RefCounted
var _soil: MeshInstance3D
var _crop: MultiMeshInstance3D
var _crop_mat: ShaderMaterial
var _pieces: Dictionary = {}    # name -> MultiMeshInstance3D
var _layout := -1
var _ver := -1
var _drawn_day := -INF
## Worked out per layout: soil pieces [owner cell, verts, normals, uvs, uv2s],
## the crop's buffer and each instance's owner cell, the fence runs
## {kind, points: PackedVector3Array, edges: PackedInt32Array} and the gates.
var _soil_parts: Array = []
var _crop_buf := PackedFloat32Array()
var _crop_owner := PackedInt32Array()
var _runs: Array = []
var _gates := PackedInt32Array()
## Field id -> {outline, soil, crop}: a field whose outline is unchanged
## keeps its shapes when another is laid out.
var _shapes: Dictionary = {}

func setup(f: RefCounted) -> void:
	fields = f
	sim = f.sim
	map = f.map
	var cell: float = map.cell_size
	_soil = MeshInstance3D.new()
	_soil.name = "Soil"
	add_child(_soil)
	_crop = _multi("Crop", _crop_mesh(), false)
	_crop_mat = ShaderMaterial.new()
	_crop_mat.shader = load("res://shaders/field_crop.gdshader")
	_crop_mat.set_shader_parameter("grow_days", Defs.GROW_DAYS)
	_crop.material_override = _crop_mat
	_pieces["wood"] = _multi("SplitRail", _rail_mesh(cell), false)
	_pieces["stone"] = _multi("DryStone", Kit.mesh("edge_drystone", "hydra_stone", cell), false)
	_pieces["wood_gate"] = _multi("FieldGate", _field_gate_mesh(cell), false)
	_pieces["stone_gate"] = _multi("IronGate", _iron_gate_mesh(cell), false)

func _process(_delta: float) -> void:
	var day: float = sim.day
	_crop_mat.set_shader_parameter("day", day)
	if fields.layout_version != _layout or (fields.version != _ver and day - _drawn_day >= REDRAW_EVERY): rebuild()

func rebuild() -> void:
	_drawn_day = sim.day
	_ver = fields.version
	if fields.layout_version != _layout:
		_layout = fields.layout_version
		_work_out()
	_draw_soil()
	_draw_crop()
	_draw_fences()

## --- Shapes ----------------------------------------------------------------

## A corner of the cell grid: corner (x, y) is cell (x, y)'s north-west one.
func _corner(x: int, y: int) -> int:
	return y * (map.width + 1) + x

func _corner_xy(k: int) -> Vector2i:
	return Vector2i(k % (map.width + 1), k / (map.width + 1))

## Corner `k` in world x, z.
func _corner_world(k: int) -> Vector2:
	var c := _corner_xy(k)
	var cs: float = map.cell_size
	return Vector2(map.origin.x + (c.x - 0.5) * cs, map.origin.y + (c.y - 0.5) * cs)

## Fence edge `e`'s two corners.
func _ends(e: int) -> Vector2i:
	var i := e >> 1
	var x: int = i % map.width
	var y: int = i / map.width
	if e & 1: return Vector2i(_corner(x, y + 1), _corner(x + 1, y + 1))
	return Vector2i(_corner(x + 1, y), _corner(x + 1, y + 1))

func _work_out() -> void:
	# Every fence edge round every field, and the corners they meet at.
	var at: Dictionary = {}    # corner -> Array of edges
	var seen: Dictionary = {}
	for f: Dictionary in fields.fields.values():
		for e: int in f.edges:
			if seen.has(e) or fields.edge_fence(e) == 0: continue
			seen[e] = true
			var two := _ends(e)
			for k: int in [two.x, two.y]:
				if not at.has(k): at[k] = []
				(at[k] as Array).append(e)
	# Runs between junctions, each simplified once; `keep` holds the corners
	# the property lines bend at.
	var keep: Dictionary = {}
	var done: Dictionary = {}
	_runs = []
	_gates = PackedInt32Array()
	for k: int in at:
		if not _junction(at, k): continue
		keep[k] = true
		for e: int in at[k]:
			if not done.has(e): _run(at, k, e, done, keep)
	for e: int in seen:
		if done.has(e): continue
		# A closed loop with no junction: start anywhere.
		var k: int = _ends(e).x
		keep[k] = true
		_run(at, k, e, done, keep)
	# Each field's outline: its cells' boundary, bent only at kept corners.
	_soil_parts = []
	var crop: Array = []
	var shapes: Dictionary = {}
	for f: Dictionary in fields.fields.values():
		var outline := _outline(f, keep)
		if outline.size() < 3: continue
		var sh: Dictionary = _shapes.get(int(f.id), {})
		if sh.is_empty() or sh.outline != outline:
			var soil: Array = []
			var rows: Array = []
			_soil_of(f, outline, soil)
			_crop_of(f, outline, rows)
			sh = {"outline": outline, "soil": soil, "crop": rows}
		shapes[int(f.id)] = sh
		_soil_parts.append_array(sh.soil)
		crop.append_array(sh.crop)
	_shapes = shapes
	# The buffer by hand (a dummy renderer keeps none): per instance the
	# transform's three rows, the colour, the custom data.
	_crop.multimesh.instance_count = crop.size()
	_crop_owner.resize(crop.size())
	_crop_buf = PackedFloat32Array()
	_crop_buf.resize(crop.size() * 20)
	for n in crop.size():
		var t: Transform3D = crop[n][0]
		var col: Color = crop[n][2]
		var row := [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
			t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, col.r, col.g, col.b, 1.0]
		for k in 16: _crop_buf[n * 20 + k] = row[k]
		_crop_owner[n] = crop[n][1]

func _junction(at: Dictionary, k: int) -> bool:
	var es: Array = at[k]
	return es.size() != 2 or fields.edge_fence(es[0]) != fields.edge_fence(es[1])

## Follows the run from junction `k` out along edge `e` to the next junction.
func _run(at: Dictionary, k: int, e: int, done: Dictionary, keep: Dictionary) -> void:
	var corners := PackedInt32Array([k])
	var edges := PackedInt32Array()
	var here := k
	var edge := e
	while true:
		done[edge] = true
		edges.append(edge)
		var two := _ends(edge)
		here = two.y if two.x == here else two.x
		corners.append(here)
		if here == k or _junction(at, here): break
		var es: Array = at[here]
		edge = es[0] if es[1] == edge else es[1]
		if done.has(edge): break
	var pts := PackedVector2Array()
	for c: int in corners: pts.append(Vector2(_corner_xy(c)))
	var kept := PackedInt32Array([0, corners.size() - 1])
	if corners[0] == corners[corners.size() - 1] and corners.size() > 3:
		# A loop: split it at its farthest corner from the start.
		var far := 1
		for n in corners.size():
			if pts[n].distance_squared_to(pts[0]) > pts[far].distance_squared_to(pts[0]): far = n
		kept.append(far)
		_simplify(pts, 0, far, kept)
		_simplify(pts, far, corners.size() - 1, kept)
	else:
		_simplify(pts, 0, corners.size() - 1, kept)
	kept.sort()
	var line := PackedVector3Array()
	var last := -1
	for n: int in kept:
		if n == last: continue
		last = n
		keep[corners[n]] = true
		var w := _corner_world(corners[n])
		line.append(Vector3(w.x, map.ground_y(w.x, w.y), w.y))
	var f: int = fields.edge_fence(e)
	if f & Fields.GATE:
		_gates.append_array(edges)
		return
	_runs.append({"kind": f & 3, "points": line, "edges": edges})

## Douglas-Peucker between points `a` and `b` of `pts`, adding the kept ones.
func _simplify(pts: PackedVector2Array, a: int, b: int, kept: PackedInt32Array) -> void:
	if b - a < 2: return
	var far := -1
	var fd := LINE_TOLERANCE
	for n in range(a + 1, b):
		var d := _off_line(pts[n], pts[a], pts[b])
		if d > fd:
			fd = d
			far = n
	if far < 0: return
	kept.append(far)
	_simplify(pts, a, far, kept)
	_simplify(pts, far, b, kept)

static func _off_line(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	if ab.length_squared() < 1e-6: return p.distance_to(a)
	return absf(ab.cross(p - a)) / ab.length()

## Field `f`'s outline in world x, z (clockwise on the map), through its
## kept corners only.
func _outline(f: Dictionary, keep: Dictionary) -> PackedVector2Array:
	var w: int = map.width
	var id := int(f.id)
	var nxt: Dictionary = {}    # corner -> Array of corners (directed boundary)
	var count := 0
	for i: int in f.cells:
		var x := i % w
		var y := i / w
		var sides := [[Vector2i(0, -1), _corner(x, y), _corner(x + 1, y)],
			[Vector2i(1, 0), _corner(x + 1, y), _corner(x + 1, y + 1)],
			[Vector2i(0, 1), _corner(x + 1, y + 1), _corner(x, y + 1)],
			[Vector2i(-1, 0), _corner(x, y + 1), _corner(x, y)]]
		for sd: Array in sides:
			var o: Vector2i = Vector2i(x, y) + sd[0]
			if map.inside(o) and fields.field_of[map.index(o)] == id: continue
			if not nxt.has(sd[1]): nxt[sd[1]] = []
			(nxt[sd[1]] as Array).append(sd[2])
			count += 1
	# Walk the longest loop; at a pinch turn right, hugging the same cell.
	var best := PackedInt32Array()
	var used: Dictionary = {}
	for start: int in nxt:
		if used.has(start): continue
		var loop := PackedInt32Array()
		var prev := -1
		var here := start
		var guard := count + 1
		while guard > 0:
			guard -= 1
			loop.append(here)
			used[here] = true
			var outs: Array = nxt[here]
			var go: int = outs[0]
			if outs.size() > 1 and prev >= 0:
				var din := _corner_xy(here) - _corner_xy(prev)
				var right := Vector2i(-din.y, din.x)
				for o: int in outs:
					if _corner_xy(o) - _corner_xy(here) == right: go = o
			prev = here
			here = go
			if here == start: break
		if loop.size() > best.size(): best = loop
	var out := PackedVector2Array()
	for k: int in best:
		if keep.has(k): out.append(_corner_world(k))
	return out

## The member cell of field `f` a point in cell `c` belongs to: `c` itself,
## else its nearest neighbour in the field, else -1.
func _owner(f: Dictionary, c: Vector2i) -> int:
	var id := int(f.id)
	for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var o := c + d
		if map.inside(o) and fields.field_of[map.index(o)] == id: return map.index(o)
	return -1

## Whether cell `c` and all round it are field `f`'s (so wholly inside its
## outline).
func _deep(f: Dictionary, c: Vector2i) -> bool:
	var id := int(f.id)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var o := c + Vector2i(dx, dy)
			if not map.inside(o) or fields.field_of[map.index(o)] != id: return false
	return true

func _soil_of(f: Dictionary, outline: PackedVector2Array, out: Array) -> void:
	var cs: float = map.cell_size
	var axis: Vector2 = f.axis
	var across := Vector2(-axis.y, axis.x)
	var r: Rect2i = (f.rect as Rect2i).grow(1)
	var hq := cs * 0.25
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if not map.inside(c): continue
			var own := _owner(f, c)
			if own < 0: continue
			var deep := _deep(f, c)
			var p: Vector3 = map.world_at(c)
			var normal := _ground_normal(Vector2(p.x, p.z))
			# Quarters of the cell, so the soil follows the ground's bumps.
			for q in 4:
				var o := Vector2(p.x + (q % 2 - 0.5) * cs * 0.5, p.z + (q / 2 - 0.5) * cs * 0.5)
				var sq := PackedVector2Array([o + Vector2(-hq, -hq), o + Vector2(hq, -hq), o + Vector2(hq, hq), o + Vector2(-hq, hq)])
				var polys: Array = [sq] if deep else Geometry2D.intersect_polygons(outline, sq)
				for poly: PackedVector2Array in polys:
					var tris := PackedInt32Array([0, 1, 2, 0, 2, 3]) if deep else Geometry2D.triangulate_polygon(poly)
					if tris.is_empty(): continue
					var verts := PackedVector3Array()
					var norms := PackedVector3Array()
					var uvs := PackedVector2Array()
					var uv2s := PackedVector2Array()
					for t in range(0, tris.size(), 3):
						# Godot's front face: (b - a) x (c - a) points down.
						var order: Array = [tris[t], tris[t + 1], tris[t + 2]]
						if (poly[tris[t + 1]] - poly[tris[t]]).cross(poly[tris[t + 2]] - poly[tris[t]]) < 0.0:
							order = [tris[t], tris[t + 2], tris[t + 1]]
						for n: int in order:
							var v: Vector2 = poly[n]
							verts.append(Vector3(v.x, map.ground_y(v.x, v.y) + LIFT, v.y))
							norms.append(normal)
							uvs.append(Vector2(v.dot(axis), v.dot(across)))
							uv2s.append(axis)
					out.append([own, verts, norms, uvs, uv2s])

func _ground_normal(v: Vector2) -> Vector3:
	var e: float = map.cell_size * 0.5
	var dx: float = map.ground_y(v.x + e, v.y) - map.ground_y(v.x - e, v.y)
	var dz: float = map.ground_y(v.x, v.y + e) - map.ground_y(v.x, v.y - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()

## The crop's row pieces in field `f`: [transform, owner cell, colour].
func _crop_of(f: Dictionary, outline: PackedVector2Array, out: Array) -> void:
	var axis: Vector2 = f.axis
	var across := Vector2(-axis.y, axis.x)
	var lo := INF
	var hi := -INF
	var alo := INF
	var ahi := -INF
	for v: Vector2 in outline:
		lo = minf(lo, v.dot(across))
		hi = maxf(hi, v.dot(across))
		alo = minf(alo, v.dot(axis))
		ahi = maxf(ahi, v.dot(axis))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f.id) * 7919
	var row := ceilf(lo / PITCH - 0.5)
	while (row + 0.5) * PITCH < hi:
		var a := (row + 0.5) * PITCH
		row += 1.0
		var line := PackedVector2Array([axis * (alo - 1.0) + across * a, axis * (ahi + 1.0) + across * a])
		for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, outline):
			var s0: Vector2 = seg[0]
			var s1: Vector2 = seg[seg.size() - 1]
			var length := s0.distance_to(s1)
			var n := floori((length - 0.3) / ROW_PIECE)
			if n <= 0: continue
			var dir := (s1 - s0) / length
			var start := (length - n * ROW_PIECE) * 0.5 + ROW_PIECE * 0.5
			for k in n:
				var m := s0 + dir * (start + k * ROW_PIECE)
				var own := _owner(f, map.cell_at(Vector3(m.x, 0.0, m.y)))
				if own < 0: continue
				var h := ROW_PIECE * 0.5
				var ya: float = map.ground_y(m.x - dir.x * h, m.y - dir.y * h)
				var yb: float = map.ground_y(m.x + dir.x * h, m.y + dir.y * h)
				var x_axis := Vector3(dir.x, (yb - ya) / ROW_PIECE, dir.y)
				var z_axis := Vector3(-dir.y, 0.0, dir.x)
				var t := Transform3D(Basis(x_axis, Vector3.UP, z_axis), Vector3(m.x, (ya + yb) * 0.5 + LIFT, m.y))
				out.append([t, own, Color(1, 1, 1).darkened(rng.randf() * 0.15)])

## --- Drawing ---------------------------------------------------------------

func _draw_soil() -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for part: Array in _soil_parts:
		if fields.ground[part[0]] != Fields.TILLED: continue
		verts.append_array(part[1])
		norms.append_array(part[2])
		uvs.append_array(part[3])
		uv2s.append_array(part[4])
	if verts.is_empty():
		_soil.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, soil_material())
	_soil.mesh = m

func _draw_crop() -> void:
	if _crop_owner.is_empty(): return
	# 12 floats of transform, 4 of colour, then the custom data: (the day it
	# was sown, shown), per instance.
	for n in _crop_owner.size():
		var i: int = _crop_owner[n]
		var on: bool = fields.ground[i] == Fields.TILLED
		_crop_buf[n * 20 + 16] = fields.sown[i] if on else 0.0
		_crop_buf[n * 20 + 17] = 1.0 if on else 0.0
	_crop.multimesh.buffer = _crop_buf

func _draw_fences() -> void:
	var cs: float = map.cell_size
	var by: Dictionary = {"wood": [], "stone": [], "wood_gate": [], "stone_gate": []}
	for run: Dictionary in _runs:
		var edges: PackedInt32Array = run.edges
		var built := 0
		for e: int in edges:
			if fields.edge_built(e): built += 1
		if built == 0: continue
		var pts: PackedVector3Array = run.points
		var total := 0.0
		for n in range(1, pts.size()): total += _flat(pts[n - 1], pts[n])
		# The fence goes up from the run's start as its edges are built.
		var left := total * built / edges.size()
		var key := "stone" if int(run.kind) == Fields.STONE else "wood"
		for n in range(1, pts.size()):
			if left <= 0.01: break
			var a: Vector3 = pts[n - 1]
			var b: Vector3 = pts[n]
			var length := _flat(a, b)
			if length < 0.01: continue
			var part := minf(length, left)
			left -= part
			_lay_fence(by[key], a, a.lerp(b, part / length), cs)
	for e: int in _gates:
		if not fields.edge_built(e): continue
		var f: int = fields.edge_fence(e)
		(by[("stone" if f & 3 == Fields.STONE else "wood") + "_gate"] as Array).append(_on_edge(e))
	for key: String in by: _fill(_pieces[key], by[key])

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))

## Kit fence pieces (a cell long, on the cell's +Z side) along a to b,
## stretched to fit a whole number of them and leaned to the ground.
func _lay_fence(list: Array, a: Vector3, b: Vector3, cs: float) -> void:
	var length := _flat(a, b)
	var n := maxi(1, roundi(length / cs))
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z) / length
	var perp := Vector3(-dir.z, 0.0, dir.x)
	var piece := length / n
	for k in n:
		var p0 := a + (b - a) * (float(k) / n)
		var p1 := a + (b - a) * (float(k + 1) / n)
		var y0: float = map.ground_y(p0.x, p0.z)
		var y1: float = map.ground_y(p1.x, p1.z)
		var mid := (p0 + p1) * 0.5
		var x_axis := dir * (piece / cs) + Vector3.UP * ((y1 - y0) / cs)
		var origin := Vector3(mid.x, (y0 + y1) * 0.5 - 0.05, mid.z) - perp * (cs * 0.5)
		list.append(Transform3D(Basis(x_axis, Vector3.UP, perp), origin))

## A gate on edge `e`: the kit's pieces stand on a cell's +Z side, so a
## south edge is its north cell's piece as is and an east edge its west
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
		mm.set_instance_transform(n, list[n])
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

static var _soil_mat: ShaderMaterial

static func soil_material() -> ShaderMaterial:
	if _soil_mat == null:
		_soil_mat = ShaderMaterial.new()
		_soil_mat.shader = load("res://shaders/tilled_soil.gdshader")
		_soil_mat.set_shader_parameter("pitch", PITCH)
	return _soil_mat

## A stretch of row: stalks in crossed pairs of thin blades along local x,
## standing from y = 0 (the shader grows them). White: the shader colours it.
func _crop_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := -ROW_PIECE * 0.5 + 0.05
	while x < ROW_PIECE * 0.5 - 0.05:
		var tall := rng.randf_range(0.5, 0.85)
		var dz := rng.randf_range(-0.08, 0.08)
		var lean := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
		var shade := Color(1, 1, 1).darkened(rng.randf() * 0.2)
		for blade in 2:
			var half := Vector3(0.05, 0, 0) if blade == 0 else Vector3(0, 0, 0.05)
			var base := Vector3(x, 0.0, dz)
			var top := base + Vector3(0, tall, 0) + lean
			var quad := [base - half, base + half, top + half * 0.4, top - half * 0.4]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(shade)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.0, (quad[idx] as Vector3).y / tall))
				st.add_vertex(quad[idx])
		x += rng.randf_range(0.1, 0.16)
	return st.commit()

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
