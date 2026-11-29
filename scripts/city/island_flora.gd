extends Node3D
## The island's own trees, scrub and crops (island.json `vegetation`, the world
## lane's bake: tools/islandgen/islandgen.js), drawn for the island city:
## olives, cypresses, stone pines, maquis, prickly pear, vineyard rows and
## wheat. The engine's spruce woods are off in the Mediterranean world
## (scripts/endless/world/profiles/mediterranean.gd); this is the island's.
##
## Drawn as MultiMeshes a BLOCK x BLOCK cell square and kind, each in two
## looks: the near one (a few crown lumps, a trunk) to NEAR m, the far one (one
## lump) from there to FAR m. Everything sways in the wind (shaders/
## island_flora.gdshader), the wheat most.
##
## The city's hooks: what stands where (`kind_at`), how many of which kinds
## stand round a cell (`count_near`), and `fell` (a woodcutter's, or a
## building's ground cleared: the plants on its cells go and their blocks are
## redrawn). Felled cells regrow after REGROW sim days unless built on.
##
## Flags: --no-flora (none drawn), --flora=X (how many of each cell's plants
## stand, 1).

const LaunchArgs = preload("res://scripts/launch_args.gd")
const SHADER := preload("res://shaders/island_flora.gdshader")

const BLOCK := 48
const NEAR := 420.0
const FAR := 1700.0
## Sim days before a felled cell grows back (if nothing was built on it).
const REGROW := 30.0
## What each kind gives the city when felled or worked (for the sim's use).
const YIELD := {"olive": {"olives": 2.0, "wood": 1.0}, "stone_pine": {"wood": 4.0}, "cypress": {"wood": 3.0},
	"maquis": {"wood": 0.5}, "prickly_pear": {"food": 0.5}, "vineyard": {"grapes": 2.0}, "wheat": {"food": 3.0}}
const WOOD := ["stone_pine", "cypress", "olive", "maquis"]

var map: RefCounted
## Per cell: the kind's index in map.vegetation_names (0 none), as drawn now.
var kinds := PackedByteArray()
## Per cell: the sim day it was felled (regrows REGROW days later), or -1.
var felled := {}
var day := 0.0
var _blocks := {}          # Vector2i -> Node3D holding its MultiMeshInstances
var _dirty := {}
var _meshes := {}          # kind -> [near Mesh, far Mesh, per-cell count, sway]
var _mats := {}
var _density := 1.0
var _sim: RefCounted

func setup(island: RefCounted) -> void:
	name = "Flora"
	map = island
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--flora="): _density = clampf(a.get_slice("=", 1).to_float(), 0.0, 3.0)
	kinds = map.vegetation.duplicate()
	_build_meshes()
	if "--no-flora" in LaunchArgs.user_args(): return
	var t0 := Time.get_ticks_msec()
	var bw := ceili(float(map.width) / BLOCK)
	var bh := ceili(float(map.height) / BLOCK)
	for by in bh:
		for bx in bw:
			_draw_block(Vector2i(bx, by))
	print("island flora: %d plants in %d blocks, %d ms" % [count_all(), _blocks.size(), Time.get_ticks_msec() - t0])

## Regrows felled cells with the city's days (and not under its buildings).
## The ground under what it builds is cleared by scripts/city/island_cover.gd.
func watch(sim: RefCounted) -> void:
	_sim = sim

func _process(_delta: float) -> void:
	if _sim != null and "day" in _sim: _regrow(float(_sim.day))
	if _dirty.is_empty(): return
	for key: Vector2i in _dirty: _draw_block(key)
	_dirty.clear()

# --- the city's hooks ----------------------------------------------------------

func kind_at(c: Vector2i) -> String:
	if not map.inside(c): return "none"
	var v := kinds[map.index(c)]
	return map.vegetation_names[v] if v < map.vegetation_names.size() else "none"

## How many cells within `radius` cells of `c` hold one of `wanted` (all kinds if empty).
func count_near(c: Vector2i, radius: int, wanted: Array = []) -> int:
	var n := 0
	for y in range(c.y - radius, c.y + radius + 1):
		for x in range(c.x - radius, c.x + radius + 1):
			var k := Vector2i(x, y)
			if (k - c).length_squared() > radius * radius or not map.inside(k): continue
			var v := kinds[map.index(k)]
			if v == 0: continue
			if wanted.is_empty() or map.vegetation_names[v] in wanted: n += 1
	return n

## The nearest cell within `radius` of `c` holding one of `wanted`, or (-1, -1).
func nearest(c: Vector2i, radius: int, wanted: Array) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for y in range(c.y - radius, c.y + radius + 1):
		for x in range(c.x - radius, c.x + radius + 1):
			var k := Vector2i(x, y)
			if not map.inside(k): continue
			var v := kinds[map.index(k)]
			if v == 0 or not map.vegetation_names[v] in wanted: continue
			var d := float((k - c).length_squared())
			if d < bd and d <= radius * radius:
				bd = d
				best = k
	return best

## Fells what stands on `c`: gives its YIELD ({} if nothing stood there).
func fell(c: Vector2i) -> Dictionary:
	var kind := kind_at(c)
	if kind == "none": return {}
	kinds[map.index(c)] = 0
	felled[map.index(c)] = day
	_dirty[_block_of(c)] = true
	return YIELD.get(kind, {})

## Clears every cell of `rect` for good (built on): no regrowth.
func clear_rect(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not map.inside(c): continue
			var i: int = map.index(c)
			felled.erase(i)
			if kinds[i] == 0: continue
			kinds[i] = 0
			_dirty[_block_of(c)] = true

func count_all() -> int:
	var n := 0
	for v in kinds: if v != 0: n += 1
	return n

func _regrow(now: float) -> void:
	day = now
	if felled.is_empty(): return
	for i: int in felled.keys():
		if now - float(felled[i]) < REGROW: continue
		felled.erase(i)
		var c := Vector2i(i % map.width, i / map.width)
		if _sim != null and _sim.has_method("building_at") and not (_sim.building_at(c) as Dictionary).is_empty(): continue
		kinds[i] = map.vegetation[i]
		_dirty[_block_of(c)] = true

# --- drawing -------------------------------------------------------------------

func _block_of(c: Vector2i) -> Vector2i:
	return Vector2i(c.x / BLOCK, c.y / BLOCK)

func _draw_block(key: Vector2i) -> void:
	if _blocks.has(key):
		(_blocks[key] as Node).queue_free()
		_blocks.erase(key)
	var per := {}   # kind -> Array[Transform3D]
	var x0 := key.x * BLOCK
	var y0 := key.y * BLOCK
	var cs: float = map.cell_size
	for y in range(y0, mini(y0 + BLOCK, map.height)):
		for x in range(x0, mini(x0 + BLOCK, map.width)):
			var c := Vector2i(x, y)
			var i: int = map.index(c)
			var v := kinds[i]
			if v == 0: continue
			var kind: String = map.vegetation_names[v]
			if not _meshes.has(kind): continue
			var spec: Array = _meshes[kind]
			var count := int(spec[2])
			var h := hash(i * 7919 + 17)
			for k in count:
				var r1 := float((h >> (k * 3)) & 1023) / 1023.0
				var r2 := float((h >> (k * 5 + 7)) & 1023) / 1023.0
				if k > 0 and r1 > _density: continue
				# Spread within the cell: one plant jittered, or a few on a grid.
				var off := Vector2((r1 - 0.5) * 0.7, (r2 - 0.5) * 0.7) * cs
				if count > 1: off = Vector2((k % 2 - 0.5) * 0.5 + (r1 - 0.5) * 0.3, (k / 2 - 0.5) * 0.5 + (r2 - 0.5) * 0.3) * cs
				var wx: float = map.origin.x + x * cs + off.x
				var wz: float = map.origin.y + y * cs + off.y
				var gy: float = map.ground_y(wx, wz)
				if gy < map.sea_y + 0.3: continue
				var s := 0.8 + 0.45 * r2
				var yaw := r1 * TAU
				if kind == "vineyard":
					# Rows along the slope's contour.
					var gx: float = map.ground_y(wx + 1.0, wz) - map.ground_y(wx - 1.0, wz)
					var gz: float = map.ground_y(wx, wz + 1.0) - map.ground_y(wx, wz - 1.0)
					yaw = atan2(gx, gz) + PI * 0.5 if absf(gx) + absf(gz) > 0.05 else 0.0
					s = 1.0
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s * (0.9 + 0.2 * r1), s))
				if not per.has(kind): per[kind] = []
				(per[kind] as Array).append(Transform3D(basis, Vector3(wx, gy - 0.15, wz)))
	if per.is_empty(): return
	var node := Node3D.new()
	node.name = "Block%d_%d" % [key.x, key.y]
	add_child(node)
	_blocks[key] = node
	# The block's plants relative to its middle, so the visibility ranges
	# measure from the block, not the world's origin.
	var centre := Vector3(map.origin.x + (x0 + BLOCK * 0.5) * cs, 0.0, map.origin.y + (y0 + BLOCK * 0.5) * cs)
	node.position = centre
	for kind: String in per:
		var list: Array = per[kind]
		var spec: Array = _meshes[kind]
		# The busy low plants (wheat's many stalks most of all) swap to their
		# plain far look sooner.
		var near_end := NEAR * (0.3 if kind == "wheat" else (0.5 if kind in ["maquis", "prickly_pear", "vineyard"] else 0.8))
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = spec[lod]
			mm.instance_count = list.size()
			for n in list.size(): mm.set_instance_transform(n, (list[n] as Transform3D).translated(-centre))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = _mats[kind]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 and kind in ["olive", "cypress", "stone_pine"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0 if lod == 0 else near_end
			mi.visibility_range_end = near_end if lod == 0 else (FAR if kind in ["olive", "cypress", "stone_pine", "wheat", "vineyard"] else FAR * 0.5)
			mi.visibility_range_begin_margin = 20.0
			mi.visibility_range_end_margin = 20.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			node.add_child(mi)

# --- the meshes ----------------------------------------------------------------

func _build_meshes() -> void:
	var lin := func(c: Color) -> Color: return c.srgb_to_linear()
	var olive_leaf := Color(0.47, 0.53, 0.36)
	var olive_silver := Color(0.62, 0.66, 0.55)
	var bark := Color(0.42, 0.36, 0.29)
	var pine := Color(0.27, 0.38, 0.22)
	var cypress := Color(0.17, 0.27, 0.15)
	var scrub := Color(0.38, 0.44, 0.24)
	var pear := Color(0.45, 0.60, 0.38)
	var vine := Color(0.42, 0.55, 0.22)
	var wheat := Color(0.84, 0.74, 0.47)
	var wheat_low := Color(0.58, 0.55, 0.33)
	# [near, far, plants a cell, sway]
	_meshes["olive"] = [_olive(lin.call(bark), lin.call(olive_leaf), lin.call(olive_silver), false),
		_olive(lin.call(bark), lin.call(olive_leaf), lin.call(olive_silver), true), 1, 0.5]
	_meshes["cypress"] = [_cypress(lin.call(bark), lin.call(cypress), false), _cypress(lin.call(bark), lin.call(cypress), true), 1, 0.35]
	_meshes["stone_pine"] = [_pine(lin.call(bark), lin.call(pine), false), _pine(lin.call(bark), lin.call(pine), true), 1, 0.3]
	_meshes["maquis"] = [_bush(lin.call(scrub), 3, 1.0, 1), _bush(lin.call(scrub), 1, 1.0, 0), 2, 0.6]
	_meshes["prickly_pear"] = [_pear(lin.call(pear), false), _pear(lin.call(pear), true), 1, 0.15]
	_meshes["vineyard"] = [_vines(lin.call(bark), lin.call(vine), false), _vines(lin.call(bark), lin.call(vine), true), 1, 0.4]
	_meshes["wheat"] = [_wheat(lin.call(wheat_low), lin.call(wheat), false), _wheat(lin.call(wheat_low), lin.call(wheat), true), 4, 1.0]
	for kind: String in _meshes:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("sway", float(_meshes[kind][3]))
		_mats[kind] = m

## A lump of foliage: an icosahedron (subdivided once when `detail`),
## each vertex pushed in or out a little, flat shaded.
static func _blob(st: SurfaceTool, centre: Vector3, radius: Vector3, col: Color, under: Color, detail: int, seed: int) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for i in v.size(): v[i] = v[i].normalized()
	for _d in detail:
		var mids := {}
		var nf: Array = []
		for tri: Array in f:
			var m: Array[int] = []
			for e in 3:
				var a: int = tri[e]
				var b: int = tri[(e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mids.has(key):
					mids[key] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m.append(mids[key])
			nf.append([tri[0], m[0], m[2]])
			nf.append([tri[1], m[1], m[0]])
			nf.append([tri[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		f = nf
	var p: Array[Vector3] = []
	for i in v.size():
		var n := v[i]
		var bump := 1.0 + 0.16 * sin(n.x * 7.1 + seed) * cos(n.z * 6.3 + seed * 1.7) + 0.08 * sin(n.y * 9.0 + seed)
		p.append(centre + n * radius * bump)
	for tri: Array in f:
		for e in 3:
			var n: Vector3 = v[tri[e]]
			st.set_color(col.lerp(under, clampf(-n.y * 0.8 + 0.2, 0.0, 1.0)))
			st.add_vertex(p[tri[e]])

## A tapered, faceted trunk from `a` to `b`.
static func _trunk(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, sides: int) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := up.cross(side)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var d0 := side * cos(a0) + fwd * sin(a0)
		var d1 := side * cos(a1) + fwd * sin(a1)
		var q := [a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1]
		st.set_color(col.darkened(0.15))
		for k in [0, 1, 2, 0, 2, 3]:
			if k >= 2: st.set_color(col)
			st.add_vertex(q[k])

static func _commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()

static func _olive(bark: Color, leaf: Color, silver: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if far:
		_trunk(st, Vector3.ZERO, Vector3(0, 1.6, 0), 0.25, 0.2, bark, 4)
		_blob(st, Vector3(0, 2.8, 0), Vector3(2.3, 1.5, 2.3), leaf, silver, 0, 1)
		return _commit(st)
	# A gnarled trunk that forks, a wide silvery crown of a few lumps.
	_trunk(st, Vector3.ZERO, Vector3(0.25, 1.3, 0.1), 0.32, 0.24, bark, 6)
	_trunk(st, Vector3(0.25, 1.3, 0.1), Vector3(0.9, 2.3, 0.4), 0.2, 0.12, bark, 5)
	_trunk(st, Vector3(0.25, 1.3, 0.1), Vector3(-0.6, 2.2, -0.3), 0.18, 0.11, bark, 5)
	_blob(st, Vector3(0.9, 2.9, 0.4), Vector3(1.5, 1.0, 1.4), leaf, silver, 1, 2)
	_blob(st, Vector3(-0.7, 2.8, -0.3), Vector3(1.4, 0.95, 1.3), leaf, silver, 1, 5)
	_blob(st, Vector3(0.1, 3.4, 0.0), Vector3(1.2, 0.8, 1.2), leaf.lightened(0.05), silver, 1, 9)
	return _commit(st)

static func _cypress(bark: Color, leaf: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, Vector3.ZERO, Vector3(0, 1.0, 0), 0.2, 0.15, bark, 4)
	if far:
		_blob(st, Vector3(0, 5.0, 0), Vector3(0.85, 4.4, 0.85), leaf, leaf.darkened(0.2), 0, 3)
		return _commit(st)
	# A flame: a tall spindle of stacked lumps, tapering to a point.
	for k in 5:
		var y := 1.6 + k * 1.75
		var r := 1.0 - k * 0.15
		_blob(st, Vector3(0.05 * sin(k * 2.0), y, 0.05 * cos(k * 1.3)), Vector3(r, 1.4, r), leaf, leaf.darkened(0.25), 1, k * 3 + 1)
	return _commit(st)

static func _pine(bark: Color, leaf: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The umbrella pine: a tall bare trunk, leaning, a flat wide crown.
	_trunk(st, Vector3.ZERO, Vector3(0.5, 4.5, 0.2), 0.35, 0.25, bark, 4 if far else 6)
	if far:
		_blob(st, Vector3(0.6, 6.2, 0.2), Vector3(3.8, 1.3, 3.6), leaf, leaf.darkened(0.3), 0, 2)
		return _commit(st)
	_trunk(st, Vector3(0.5, 4.5, 0.2), Vector3(1.8, 5.6, 0.6), 0.2, 0.12, bark, 5)
	_trunk(st, Vector3(0.5, 4.5, 0.2), Vector3(-1.0, 5.5, -0.5), 0.2, 0.12, bark, 5)
	_blob(st, Vector3(1.6, 6.3, 0.5), Vector3(2.4, 0.9, 2.2), leaf, leaf.darkened(0.3), 1, 4)
	_blob(st, Vector3(-0.9, 6.2, -0.4), Vector3(2.2, 0.85, 2.3), leaf, leaf.darkened(0.3), 1, 8)
	_blob(st, Vector3(0.4, 6.8, 0.1), Vector3(2.0, 0.7, 2.0), leaf.lightened(0.05), leaf.darkened(0.3), 1, 13)
	return _commit(st)

static func _bush(leaf: Color, lumps: int, size: float, detail: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in lumps:
		var a := k * 2.4
		var o := Vector3(cos(a), 0, sin(a)) * (0.45 if lumps > 1 else 0.0) * size
		_blob(st, o + Vector3(0, 0.45 * size, 0), Vector3(0.75, 0.55, 0.75) * size * (1.0 - k * 0.12), leaf, leaf.darkened(0.3), detail, k * 5 + 2)
	return _commit(st)

static func _pear(pad: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if far:
		_blob(st, Vector3(0, 0.7, 0), Vector3(0.9, 0.7, 0.9), pad, pad.darkened(0.2), 0, 1)
		return _commit(st)
	# Flat pads stacked on pads.
	var pads := [[Vector3(0, 0.45, 0), 0.0], [Vector3(0.3, 1.0, 0.05), 0.6], [Vector3(-0.3, 1.05, -0.05), -0.5], [Vector3(0.1, 1.55, 0.1), 0.2], [Vector3(-0.15, 1.6, 0.25), 1.2]]
	for p: Array in pads:
		_blob(st, p[0], Basis(Vector3.UP, p[1]) * Vector3(0.42, 0.5, 0.12), pad, pad.darkened(0.25), 0, int(p[1] * 10))
	return _commit(st)

static func _vines(post: Color, leaf: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A row segment along x, a cell long: posts and a leafy hedge on its wire.
	if not far:
		for px in [-1.4, 1.4]: _trunk(st, Vector3(px, 0, 0), Vector3(px, 1.4, 0), 0.05, 0.05, post, 4)
	for k in (1 if far else 3):
		var x := 0.0 if far else -1.0 + k
		_blob(st, Vector3(x, 1.0, 0), Vector3(1.6 if far else 0.8, 0.55, 0.45), leaf, leaf.darkened(0.35), 0, k * 4 + 3)
	return _commit(st)

static func _wheat(low: Color, top: Color, far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A tuft of stalks, each a thin blade leaning out a little, its ear gold
	# and wider at the top; the far one a few broad blades. Two-sided.
	var stalks := 6 if far else 34
	for b in stalks:
		var r1 := fposmod(sin(b * 12.9898) * 43758.5453, 1.0)
		var r2 := fposmod(sin(b * 78.233) * 12345.678, 1.0)
		var foot := Vector3((r1 - 0.5) * 1.6, 0.0, (r2 - 0.5) * 1.6)
		var lean := Vector3((r2 - 0.5) * 0.25, 0.0, (r1 - 0.5) * 0.25)
		var hgt := 0.85 + 0.3 * r1
		var a := r2 * PI
		var side := Vector3(cos(a), 0.0, sin(a)) * (0.22 if far else 0.04)
		var ear := Vector3(cos(a), 0.0, sin(a)) * (0.3 if far else 0.07)
		var top_at := foot + lean + Vector3(0.0, hgt, 0.0)
		var mid := foot + lean * 0.6 + Vector3(0.0, hgt * 0.72, 0.0)
		var q := [foot - side, foot + side, mid + side, mid - side]
		var c := [low, low, low.lerp(top, 0.6), low.lerp(top, 0.6)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(c[k])
			st.set_normal(Vector3.UP)
			st.add_vertex(q[k])
		var e := [mid - ear, mid + ear, top_at + ear * 0.4, top_at - ear * 0.4]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(top.lightened(0.08 * r1))
			st.set_normal(Vector3.UP)
			st.add_vertex(e[k])
	return st.commit()
