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
## The trees and the maquis are painted cards (shaders/island_canopy.gdshader):
## a trunk and a crown of leaf clumps that turn to the eye, each clump a
## painted cluster of leaf dabs from a small atlas made here at start
## (`_leaf_atlas`). A tree among others spreads its crown wider (and the scrub
## among them grows up into an understorey), so a wood reads as one lumpy
## canopy, and each tree takes a tint from a slow drift
## over the island (greener here, yellower there), as in the Adriatic woods.
##
## Flags: --no-flora (none drawn), --flora=X (how many of each cell's plants
## stand, 1), --trees=old (the faceted lump trees from before the cards).

const LaunchArgs = preload("res://scripts/launch_args.gd")
const SHADER := preload("res://shaders/island_flora.gdshader")
const CANOPY := preload("res://shaders/island_canopy.gdshader")
## The kinds drawn as painted cards (unless --trees=old).
const CARDED := ["olive", "cypress", "stone_pine", "maquis"]
const TREES := ["olive", "cypress", "stone_pine"]
## How many differently grown crowns each carded kind has (picked per plant).
const VARIANTS := 6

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
var _cards := true
static var _atlas: ImageTexture
## Blocks something has knocked plants over in: block -> {"cells": cell index
## -> [[group, instance], ...], "mms": group -> [near MultiMesh, far]}.
var _slots := {}
## Trees going over (`topple`) and lying where they fell.
var _falling: Array = []
const FALL_CAP := 60
const FALLEN_LIE := 90.0

func setup(island: RefCounted) -> void:
	name = "Flora"
	map = island
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--flora="): _density = clampf(a.get_slice("=", 1).to_float(), 0.0, 3.0)
		if a == "--trees=old": _cards = false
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

func _process(delta: float) -> void:
	if not _falling.is_empty(): _fall_step(minf(delta, 0.05))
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
	_hide_or_redraw(c, map.index(c))
	return YIELD.get(kind, {})

## Knocks over what stands on `c` (a walker shouldering through, a shell's
## blast): it is felled (and regrows in time, as a woodcutter's), and its trees
## topple away along `dir` and lie where they fell a while. Returns how many
## trees went over (0 if only scrub or crops were crushed, -1 if nothing stood).
func topple(c: Vector2i, dir: Vector3) -> int:
	if not map.inside(c): return -1
	var i: int = map.index(c)
	if kinds[i] == 0: return -1
	var kind := kind_at(c)
	var plants := _plants_at(c, i)
	kinds[i] = 0
	felled[i] = day
	var key := _block_of(c)
	var rec: Dictionary = _slots.get(key, {})
	if rec.has("cells") and (rec.cells as Dictionary).has(i):
		var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))
		for slot: Array in rec.cells[i]:
			for mm: MultiMesh in rec.mms.get(slot[0], []):
				if int(slot[1]) < mm.instance_count: mm.set_instance_transform(int(slot[1]), gone)
		(rec.cells as Dictionary).erase(i)
	else:
		# First time in this block: redrawn once, keeping its slots after.
		_slots[key] = {}
		_dirty[key] = true
	if not kind in TREES and kind != "maquis": return 0
	var n := 0
	dir.y = 0.0
	if dir.length() < 0.01: dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	dir = dir.normalized()
	for plant: Array in plants:
		if _falling.size() >= FALL_CAP:
			var old: Dictionary = _falling.pop_front()
			(old.node as Node).queue_free()
		var group: String = plant[0]
		var spec: Array = _meshes[kind]
		var variant := group.get_slice("#", 1).to_int() if "#" in group else -1
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = plant[2] != null
		mm.mesh = (spec[0] as Array)[variant] if variant >= 0 else spec[0]
		mm.instance_count = 1
		if plant[2] != null: mm.set_instance_color(0, plant[2])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if plant[2] == null: mi.material_override = _mats[kind]
		mi.top_level = true
		add_child(mi)
		var xf: Transform3D = plant[1]
		mi.global_transform = xf
		# A little off the push, each its own way.
		var d := dir.rotated(Vector3.UP, randf_range(-0.45, 0.45))
		_falling.append({"node": mi, "mm": mm, "xf": xf, "axis": Vector3.UP.cross(d).normalized(),
			"a": 0.03, "w": randf_range(0.25, 0.6), "max": (1.42 if kind != "maquis" else 1.25) + randf_range(-0.1, 0.08),
			"t": 0.0, "down": -1.0})
		n += 1
	return n

## The toppling trees: each falls like a pole from its root, gathering speed,
## bounces once on its crown, lies FALLEN_LIE s, then sinks away.
func _fall_step(delta: float) -> void:
	for k in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[k]
		f.t = float(f.t) + delta
		var a := float(f.a)
		if float(f.down) < 0.0:
			f.w = float(f.w) + (4.5 * sin(a) + 0.4) * delta
			a += float(f.w) * delta
			if a >= float(f.max):
				a = float(f.max)
				f.w = -float(f.w) * 0.18
				if absf(float(f.w)) < 0.12: f.down = float(f.t)
				else: f.w = minf(float(f.w), -0.05)
			f.a = a
		var xf: Transform3D = f.xf
		var t := Transform3D(Basis(f.axis as Vector3, a) * xf.basis, xf.origin)
		if float(f.down) >= 0.0:
			var lie := float(f.t) - float(f.down)
			if lie < 0.5: pass
			elif lie < FALLEN_LIE: continue
			else:
				var sink := (lie - FALLEN_LIE) / 6.0
				if sink >= 1.0:
					(f.node as Node).queue_free()
					_falling.remove_at(k)
					continue
				t.origin.y -= sink * 4.0
		(f.node as MultiMeshInstance3D).global_transform = t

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
			_hide_or_redraw(c, i)

## A cell's plants gone: hidden in place in its block's MultiMeshes when the
## block keeps its slots, else the block is redrawn once, keeping them after
## (a block redraw is ~25 ms in the cloud; a town building on one block took
## one per building and street).
func _hide_or_redraw(c: Vector2i, i: int) -> void:
	var key := _block_of(c)
	var rec: Dictionary = _slots.get(key, {})
	if rec.has("cells") and (rec.cells as Dictionary).has(i):
		var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))
		for slot: Array in rec.cells[i]:
			for mm: MultiMesh in rec.mms.get(slot[0], []):
				if int(slot[1]) < mm.instance_count: mm.set_instance_transform(int(slot[1]), gone)
		(rec.cells as Dictionary).erase(i)
		return
	if not rec.has("cells"): _slots[key] = {}
	_dirty[key] = true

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

## How wooded round `c` is: the share of its eight neighbours that hold a
## tree or scrub (0..1).
func _wooded(c: Vector2i) -> float:
	var n := 0
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		var k := c + d
		if not map.inside(k): continue
		var v := kinds[map.index(k)]
		if v != 0 and v < map.vegetation_names.size() and map.vegetation_names[v] in CARDED: n += 1
	return n / 8.0

## A tree's tint: a slow drift over the island between a cool deep green and
## a warm yellower one, and a little of its own.
static func _tint(wx: float, wz: float, r1: float, r2: float) -> Color:
	var drift := 0.5 + 0.3 * sin(wx * 0.011 + sin(wz * 0.007) * 2.0) * cos(wz * 0.013 - wx * 0.004) + 0.2 * sin(wx * 0.031 + wz * 0.027)
	var warm := Color(1.12, 1.07, 0.82)
	var cool := Color(0.86, 0.97, 0.96)
	var c := cool.lerp(warm, clampf(drift + (r1 - 0.5) * 0.35, 0.0, 1.0))
	var b := 0.9 + 0.2 * r2
	return Color(c.r * b, c.g * b, c.b * b, 1.0)

func _draw_block(key: Vector2i) -> void:
	if _blocks.has(key):
		(_blocks[key] as Node).queue_free()
		_blocks.erase(key)
	var per := {}   # kind -> Array[Transform3D]
	var tints := {} # kind -> Array[Color] (the carded kinds' tree tints)
	var x0 := key.x * BLOCK
	var y0 := key.y * BLOCK
	var cs: float = map.cell_size
	# A block that walkers or shells have been through keeps where each cell's
	# plants sit in its MultiMeshes, so the next one felled is hidden in place.
	var record := _slots.has(key)
	var slots := {}
	for y in range(y0, mini(y0 + BLOCK, map.height)):
		for x in range(x0, mini(x0 + BLOCK, map.width)):
			var c := Vector2i(x, y)
			var i: int = map.index(c)
			if kinds[i] == 0: continue
			for plant: Array in _plants_at(c, i):
				var group: String = plant[0]
				if not per.has(group):
					per[group] = []
					tints[group] = []
				if record:
					if not slots.has(i): slots[i] = []
					(slots[i] as Array).append([group, (per[group] as Array).size()])
				(per[group] as Array).append(plant[1])
				if plant[2] != null: (tints[group] as Array).append(plant[2])
	if record: _slots[key] = {"cells": slots, "mms": {}}
	if per.is_empty(): return
	var node := Node3D.new()
	node.name = "Block%d_%d" % [key.x, key.y]
	add_child(node)
	_blocks[key] = node
	# The block's plants relative to its middle, so the visibility ranges
	# measure from the block, not the world's origin.
	var centre := Vector3(map.origin.x + (x0 + BLOCK * 0.5) * cs, 0.0, map.origin.y + (y0 + BLOCK * 0.5) * cs)
	node.position = centre
	for group: String in per:
		var list: Array = per[group]
		var kind := group.get_slice("#", 0)
		var spec: Array = _meshes[kind]
		var variant := group.get_slice("#", 1).to_int() if "#" in group else -1
		# The busy low plants (wheat's many stalks most of all) swap to their
		# plain far look sooner.
		var near_end := NEAR * (0.3 if kind == "wheat" else (0.5 if kind in ["maquis", "prickly_pear", "vineyard"] else 0.8))
		for lod in 2:
			var carded := _cards and kind in CARDED
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = carded
			mm.mesh = (spec[lod] as Array)[variant] if variant >= 0 else spec[lod]
			mm.instance_count = list.size()
			for n in list.size(): mm.set_instance_transform(n, (list[n] as Transform3D).translated(-centre))
			if carded:
				var tl: Array = tints[group]
				for n in list.size(): mm.set_instance_color(n, tl[n])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			if not carded: mi.material_override = _mats[kind]
			# The carded trees' far look casts too (it starts inside the sun's
			# shadow reach), or the near blocks read as dark squares.
			var casts := kind in TREES and (lod == 0 or carded)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0 if lod == 0 else near_end
			mi.visibility_range_end = near_end if lod == 0 else (FAR if kind in ["olive", "cypress", "stone_pine", "wheat", "vineyard"] else FAR * 0.5)
			mi.visibility_range_begin_margin = 20.0
			mi.visibility_range_end_margin = 20.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			node.add_child(mi)
			if record:
				var mms: Dictionary = _slots[key].mms
				if not mms.has(group): mms[group] = []
				(mms[group] as Array).append(mm)


## The plants drawn on cell `c` (index `i`): [group ("kind" or
## "kind#variant"), transform, tint (carded kinds) or null] each.
func _plants_at(c: Vector2i, i: int) -> Array:
	var out: Array = []
	var v := kinds[i]
	if v == 0: return out
	var kind: String = map.vegetation_names[v]
	if not _meshes.has(kind): return out
	var cs: float = map.cell_size
	var x := c.x
	var y := c.y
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
		var carded := _cards and kind in CARDED
		if carded:
			# Among other trees the crown spreads to meet theirs.
			# The scrub in a wood grows up into its understorey.
			var near := _wooded(c)
			s *= 1.0 + 0.5 * near
			if kind == "maquis": s *= 1.0 + 1.1 * near
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s * (0.9 + 0.2 * r1), s))
		var group := kind
		if carded:
			# One of the kind's grown crowns, stretched its own way:
			# wider one way than the other, taller or squatter.
			var r3 := float((h >> 11) & 1023) / 1023.0
			var r4 := float((h >> 21) & 1023) / 1023.0
			group = "%s#%d" % [kind, int(r3 * VARIANTS) % VARIANTS]
			var hs := 0.78 + 0.5 * r4 if kind != "cypress" else 0.8 + 0.45 * r4
			basis = Basis(Vector3.UP, yaw).scaled(Vector3(s * (0.82 + 0.36 * r3), s * hs, s * (1.18 - 0.36 * r3)))
		out.append([group, Transform3D(basis, Vector3(wx, gy - 0.15, wz)), _tint(wx, wz, r1, r2) if carded else null])
	return out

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
	if _cards:
		var bark_l: Color = lin.call(bark)
		var crown_mat := func(sway: float) -> ShaderMaterial:
			var m := ShaderMaterial.new()
			m.shader = CANOPY
			m.set_shader_parameter("leaves", _leaf_atlas())
			m.set_shader_parameter("sway", sway)
			return m
		# Deep Aleppo-pine and holm-oak greens, the olive's grey-green, the
		# cypress almost black-green, the scrub olive-drab.
		var specs := {
			"olive": [Color(0.47, 0.53, 0.37), 0.5],
			"cypress": [Color(0.19, 0.30, 0.15), 0.35],
			"stone_pine": [Color(0.28, 0.40, 0.20), 0.3],
			"maquis": [Color(0.35, 0.42, 0.21), 0.6],
		}
		for kind: String in specs:
			var leaf: Color = lin.call(specs[kind][0])
			var cm: ShaderMaterial = crown_mat.call(float(specs[kind][1]))
			var trunk_mat := ShaderMaterial.new()
			trunk_mat.shader = SHADER
			trunk_mat.set_shader_parameter("sway", float(specs[kind][1]))
			var per_cell: int = _meshes[kind][2]
			var nears: Array = []
			var fars: Array = []
			for v in VARIANTS:
				nears.append(_card_tree(kind, bark_l, leaf, false, trunk_mat, cm, v))
				fars.append(_card_tree(kind, bark_l, leaf, true, trunk_mat, cm, v))
			_meshes[kind] = [nears, fars, per_cell, specs[kind][1]]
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

# --- the painted cards ---------------------------------------------------------

## A carded plant: its trunk (faceted, the flora shader) and its crown of leaf
## clumps (the canopy shader), as one mesh of two surfaces.
static func _card_tree(kind: String, bark: Color, leaf: Color, far: bool, trunk_mat: Material, crown_mat: Material, variant := 0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var clumps: Array = []   # [centre, half size, (the way out of the crown)]
	var crown := Vector3.ZERO
	var rng := RandomNumberGenerator.new()
	# The near and far looks of one variant grow from the same seed, so the
	# tree keeps its outline when it swaps.
	rng.seed = hash(kind) * 31 + variant * 7907
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean_a := rng.randf() * TAU
	match kind:
		"stone_pine":
			# A tall trunk leaning its own way, forking into two to four
			# limbs, each carrying a flat lump of crown: an umbrella with
			# lobes and gaps, lopsided, never quite round.
			var lean := rng.randf_range(0.2, 1.3)
			var tall := rng.randf_range(3.6, 5.6)
			var top := Vector3(cos(lean_a) * lean, tall, sin(lean_a) * lean)
			_trunk(st, Vector3.ZERO, top, 0.33, 0.22, bark, 4 if far else 6)
			var lobes := rng.randi_range(2, 4)
			var a0 := rng.randf() * TAU
			var spread := rng.randf_range(1.4, 2.6)
			crown = top + Vector3(0, 1.4, 0)
			for l in lobes:
				var a := a0 + TAU * l / lobes + rng.randf_range(-0.5, 0.5)
				var r := spread * rng.randf_range(0.55, 1.1)
				var lc := top + Vector3(cos(a) * r, rng.randf_range(0.9, 2.0), sin(a) * r)
				if not far: _trunk(st, top - Vector3(0, 0.3, 0), lc - Vector3(0, 0.4, 0), 0.17, 0.09, bark, 4)
				var lr := rng.randf_range(1.2, 2.0)
				if far: clumps.append([lc, lr * 1.25])
				else:
					_ring(clumps, rng, lc, rng.randi_range(3, 5), lr * 0.75, 0.35, lr * 0.62)
					clumps.append([lc + Vector3(0, 0.45, 0), lr * 0.55])
		"olive":
			# A short gnarled trunk, twisting, two or three limbs, a ragged
			# crown of a few uneven lumps, sometimes leaning hard.
			var lean := rng.randf_range(0.1, 0.9)
			var fork := Vector3(cos(lean_a) * lean * 0.5, rng.randf_range(0.9, 1.6), sin(lean_a) * lean * 0.5)
			_trunk(st, Vector3.ZERO, fork, 0.32, 0.22, bark, 4 if far else 5)
			var limbs := rng.randi_range(2, 3)
			var a0 := rng.randf() * TAU
			crown = fork + Vector3(cos(lean_a) * lean * 0.5, 1.3, sin(lean_a) * lean * 0.5)
			for l in limbs:
				var a := a0 + TAU * l / limbs + rng.randf_range(-0.6, 0.6)
				var r := rng.randf_range(0.6, 1.5)
				var lc := fork + Vector3(cos(a) * r + cos(lean_a) * lean * 0.4, rng.randf_range(1.0, 1.9), sin(a) * r + sin(lean_a) * lean * 0.4)
				if not far: _trunk(st, fork, lc - Vector3(0, 0.5, 0), 0.17, 0.09, bark, 4)
				var lr := rng.randf_range(0.8, 1.4)
				if far: clumps.append([lc, lr * 1.3])
				else:
					_ring(clumps, rng, lc, rng.randi_range(2, 4), lr * 0.6, 0.35, lr * 0.72)
		"cypress":
			# A flame, but each its own: taller or stouter, a slight bend, now
			# and then a second leader at the top.
			var hgt := rng.randf_range(7.0, 10.5)
			var wide := rng.randf_range(0.8, 1.3)
			var bend := Vector3(cos(lean_a), 0, sin(lean_a)) * rng.randf_range(0.0, 0.5)
			_trunk(st, Vector3.ZERO, Vector3(0, 1.2, 0), 0.18, 0.14, bark, 4)
			crown = Vector3(0, hgt * 0.5, 0)
			var n := 4 if far else rng.randi_range(10, 14)
			for k in n:
				var t := float(k) / (n - 1)
				var r := lerpf(1.15, 0.5, pow(t, rng.randf_range(1.4, 2.4))) * wide * (1.3 if far else 1.0)
				var j := Vector3(rng.randf_range(-0.18, 0.18), 0, rng.randf_range(-0.18, 0.18)) * wide
				# A column, not a ball: each clump faces out sideways
				# (and more up near the tip), not out from one middle.
				var a := rng.randf() * TAU
				clumps.append([Vector3(0, lerpf(1.9, hgt - 0.4, t), 0) + bend * t * t + j, r * rng.randf_range(0.85, 1.15), Vector3(cos(a), 0.2 + 0.6 * t, sin(a))])
			if not far and rng.randf() < 0.35:
				clumps.append([Vector3(0.45 * wide, hgt * 0.82, 0.1) + bend * 0.6, 0.5 * wide, Vector3(1, 0.6, 0)])
		"maquis":
			# A low sprawl of two to five lumps, never a single ball.
			crown = Vector3(0, 0.55, 0)
			if far: clumps.append([crown + Vector3(rng.randf_range(-0.2, 0.2), 0, 0), rng.randf_range(0.8, 1.1)])
			else:
				var n := rng.randi_range(2, 5)
				for k in n:
					var a := rng.randf() * TAU
					var r := rng.randf_range(0.0, 0.75)
					clumps.append([Vector3(cos(a) * r, rng.randf_range(0.35, 0.85), sin(a) * r), rng.randf_range(0.45, 0.8)])
	var have_trunk := kind != "maquis"
	if have_trunk:
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(0, trunk_mat)
	var cs := SurfaceTool.new()
	cs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reach := 0.0
	for cl: Array in clumps:
		var p: Vector3 = cl[0]
		var size: float = cl[1]
		var out: Vector3 = cl[2] if cl.size() > 2 else (p - crown) + Vector3(0, 0.35 * size, 0)
		out = out.normalized() if out.length() > 0.01 else Vector3.UP
		# Clumps low and deep in the crown sit in its shade.
		var shade := clampf(0.78 + 0.22 * out.y + 0.12 * (p - crown).length() / maxf(size, 0.5), 0.6, 1.1)
		var col := Color(leaf.r * shade, leaf.g * shade, leaf.b * shade)
		var seed := rng.randf()
		var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
		for uv: Vector2 in corners:
			cs.set_color(col)
			cs.set_normal(out)
			cs.set_uv(uv)
			cs.set_uv2(Vector2(size, seed))
			cs.add_vertex(p)
		reach = maxf(reach, size * 1.5)
	cs.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, crown_mat)
	# The corners spread out in the shader: grow the box to hold them.
	mesh.custom_aabb = mesh.get_aabb().grow(reach)
	return mesh

## `n` clumps of half size `size` round `centre`, `r` out and `dy` up or down.
static func _ring(clumps: Array, rng: RandomNumberGenerator, centre: Vector3, n: int, r: float, dy: float, size: float) -> void:
	if n == 1:
		clumps.append([centre, size])
		return
	var a0 := rng.randf() * TAU
	for k in n:
		var a := a0 + TAU * k / n + rng.randf_range(-0.3, 0.3)
		var rr := r * rng.randf_range(0.7, 1.05)
		clumps.append([centre + Vector3(cos(a) * rr, rng.randf_range(-dy, dy) * 0.6, sin(a) * rr), size * rng.randf_range(0.85, 1.15)])

## The painted clumps: four clusters of leaf dabs in a 2 x 2 atlas. Each
## pixel keeps its dab's brightness (R), its normal across the card (G, B:
## the dab's own little dome bent round the clump's) and its cover (A).
## Made once, at the first island.
static func _leaf_atlas() -> ImageTexture:
	if _atlas != null: return _atlas
	const S := 128
	var img := Image.create(S * 2, S * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.7, 0.5, 0.5, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071
	for v in 4:
		var ox := (v % 2) * S
		var oy := (v / 2) * S
		var dabs: Array = []
		for d in 70:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 0.34
			var p := Vector2(cos(a) * r, sin(a) * r * 0.92)
			var z := sqrt(maxf(0.0, 0.1369 - p.length_squared()))
			dabs.append([p, z, rng.randf_range(0.075, 0.13), rng.randf(), rng.randf() * TAU])
		# Back dabs first, so the front ones paint over them.
		dabs.sort_custom(func(x: Array, y: Array) -> bool: return x[1] < y[1])
		for dab: Array in dabs:
			var p: Vector2 = dab[0]
			var rad: float = dab[2] * S
			var cx: float = (p.x + 0.5) * S
			var cy: float = (p.y + 0.5) * S
			var g := Vector3(p.x, -p.y, dab[1]).normalized()
			var lit: float = 0.35 + 0.5 * float(dab[3]) + 0.25 * g.y
			for py in range(maxi(0, int(cy - rad * 1.3)), mini(S, int(cy + rad * 1.3) + 1)):
				for px in range(maxi(0, int(cx - rad * 1.3)), mini(S, int(cx + rad * 1.3) + 1)):
					var q := Vector2((px + 0.5 - cx) / rad, (py + 0.5 - cy) / rad)
					var ang := atan2(q.y, q.x)
					var edge := 1.0 + 0.22 * sin(ang * 5.0 + float(dab[4])) + 0.1 * sin(ang * 11.0 + float(dab[4]) * 2.0)
					var d2 := q.length_squared() / (edge * edge)
					if d2 >= 1.0: continue
					var dn := Vector3(q.x, -q.y, sqrt(1.0 - d2)).normalized()
					var n := (g * 0.55 + dn * 0.6).normalized()
					var shade := clampf(lit * (0.82 + 0.18 * dn.z), 0.0, 1.0)
					img.set_pixel(ox + px, oy + py, Color(shade, n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, 1.0))
	img.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(img)
	return _atlas
