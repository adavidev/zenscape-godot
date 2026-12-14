extends Node3D
## Trench lines (after the user's FactoriRTS trenches): planned along a drag,
## dug by sappers a segment at a time from the town end outwards, manned by
## riflemen at posts along the fire bays.
##
## A line is fire bays BAY m long, every other one stepped STEP_BACK m back
## towards the town (the traverses between them stop a shell or a raider in
## the trench from raking all of it), with a communication trench back from
## its middle towards the town. The front, away from the town, gets a sandbag
## parapet; the back the spoil. Drawn as MultiMeshes (floor, sandbags, spoil,
## stakes for what is only planned), rebuilt when a segment's digging moves on.

const SEG := 1.6          # m per segment
const BAY := 12.0         # m of a fire bay
const STEP_BACK := 4.0    # m every other bay sits back
const COMM := 36.0        # m of communication trench back towards the town
const WIDTH := 1.4
const MAX_LEN := 160.0
const POST_GAP := 3       # segments between riflemen's posts
const GARRISON_AT := 0.4  # share of a line's fire bays dug before it's manned

var army: Node3D           # walkers.gd: walkable(), map, home
var lines: Array = []      # {id, segs: [{p, yaw, n (front normal), dug, claim, post, fire}], dug_n, planned_n}
var _next := 1
var _dirty := false
var _grid := {}            # Vector2i(6 m) -> [[line, seg index]]
var _mm := {}              # name -> MultiMeshInstance3D
## Map cells under trenches broken into since the last `opened` (for the
## plants and grass to clear: island_cover.clear_cells), sent every few seconds.
signal opened(cells: Array[Vector2i])
var _opened: Array[Vector2i] = []
var _open_t := 0.0

func setup(a: Node3D) -> void:
	army = a
	for k: String in ["floor", "sandbags", "spoil", "stakes"]:
		var mi := MultiMeshInstance3D.new()
		mi.name = k
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _piece(k)
		mi.multimesh = mm
		if k == "stakes" or k == "floor": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_mm[k] = mi

## Plans a line from a to b (world). The front faces away from the town.
## Returns the line, or {} when nothing of it can be dug.
func plan(a: Vector3, b: Vector3, with_comm := true, side := 0) -> Dictionary:
	var home: Vector3 = army.homes[side]
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := minf(along.length(), MAX_LEN)
	if length < 4.0: return {}
	along = along.normalized()
	var mid := a + along * length * 0.5
	var n := Vector3(-along.z, 0.0, along.x)
	var to_home := Vector3(home.x - mid.x, 0.0, home.z - mid.z)
	if n.dot(to_home) > 0.0: n = -n   # n points to the front, away from home
	# The bays and traverses, as a polyline.
	var pts: Array[Vector3] = []
	var bays := maxi(ceili(length / BAY), 1)
	for i in bays:
		var off := -n * (STEP_BACK if i % 2 == 1 else 0.0)
		var s0 := a + along * minf(i * BAY, length) + off
		var s1 := a + along * minf((i + 1) * BAY, length) + off
		pts.append(s0)
		pts.append(s1)
	var segs: Array = []
	_resample(pts, n, true, segs)
	if with_comm and to_home.length() > 10.0:
		var back := to_home.normalized()
		var c0 := mid - n * (STEP_BACK if (bays / 2) % 2 == 1 else 0.0)
		var c1 := c0 + back * minf(COMM, to_home.length() - 6.0)
		# A zig in it, so it can't be fired down end to end.
		var zig := back.cross(Vector3.UP)
		_resample([c0, c0.lerp(c1, 0.5) + zig * 3.0, c1], zig, false, segs)
	var keep: Array = []
	for s: Dictionary in segs:
		var p: Vector3 = s.p
		if not army.reachable(p): continue
		if _near_dug(p, 0.9): continue
		p.y = float(army.map.ground_y(p.x, p.z))
		s.p = p
		keep.append(s)
	if keep.size() < 3: return {}
	# Dug from the town end outwards: nearest the town first.
	keep.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return (x.p as Vector3).distance_squared_to(home) < (y.p as Vector3).distance_squared_to(home))
	var line := {"id": _next, "segs": keep, "front": n, "mid": mid, "side": side}
	_next += 1
	lines.append(line)
	for i in keep.size():
		var key := _key(keep[i].p)
		if not _grid.has(key): _grid[key] = []
		_grid[key].append([line, i])
	_dirty = true
	return line

func _resample(pts: Array, front: Vector3, fire: bool, out: Array) -> void:
	for i in range(pts.size() - 1):
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var d := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
		var l := d.length()
		if l < 0.1: continue
		var k := maxi(roundi(l / SEG), 1)
		var dir := d / l
		var yaw := atan2(-dir.x, -dir.z)
		# A traverse (across the front) is a fire step too, its front still `front`.
		for j in k:
			var p := p0 + dir * (l * (j + 0.5) / k)
			out.append({"p": p, "yaw": yaw, "n": front, "dug": 0.0, "claim": 0, "post": 0, "fire": fire})

func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))

func _near_dug(p: Vector3, r: float) -> bool:
	return not seg_near(p, r, 0.01).is_empty()

## The [line, index] of a segment within r of p dug at least `dug`, else [].
func seg_near(p: Vector3, r: float, dug := 0.0) -> Array:
	var k := _key(p)
	var best: Array = []
	var bd := r * r
	for j in range(-1, 2):
		for i in range(-1, 2):
			for e: Array in _grid.get(k + Vector2i(i, j), []):
				var s: Dictionary = e[0].segs[e[1]]
				if float(s.dug) < dug: continue
				var d := Vector2(s.p.x - p.x, s.p.z - p.z).length_squared()
				if d < bd:
					bd = d
					best = e
	return best

## True when p stands in a dug trench (cover).
func in_cover(p: Vector3) -> bool:
	return not seg_near(p, 1.3, 0.8).is_empty()

## A sapper's next job: the first undug, unclaimed segment, the line nearest
## `from` first. Returns [line, index] or [].
func next_dig(from: Vector3, who: int, side := 0) -> Array:
	var best: Array = []
	var bd := INF
	for line: Dictionary in lines:
		if int(line.side) != side: continue
		var segs: Array = line.segs
		for i in segs.size():
			var s: Dictionary = segs[i]
			if float(s.dug) >= 1.0 or (int(s.claim) != 0 and int(s.claim) != who): continue
			var d := (s.p as Vector3).distance_to(from) + i * 0.5
			if d < bd:
				bd = d
				best = [line, i]
			break   # each line's first open segment only: dug in order
	return best

func dig(e: Array, amount: float) -> bool:
	var s: Dictionary = e[0].segs[e[1]]
	var was := float(s.dug)
	s.dug = minf(was + amount, 1.0)
	if floori(was * 4.0) != floori(float(s.dug) * 4.0): _dirty = true
	if was <= 0.0:
		# The trench and its berms: the cells within 2 m of the segment.
		var p: Vector3 = s.p
		for dz in [-2.0, 0.0, 2.0]:
			for dx in [-2.0, 0.0, 2.0]:
				var c: Vector2i = army.map.cell_at(p + Vector3(dx, 0.0, dz))
				if not _opened.has(c): _opened.append(c)
	return float(s.dug) >= 1.0

## How much of the line's fire bays is dug (0..1).
func share_dug(line: Dictionary) -> float:
	var n := 0
	var d := 0
	for s: Dictionary in line.segs:
		if not s.fire: continue
		n += 1
		if float(s.dug) >= 1.0: d += 1
	return float(d) / maxf(n, 1.0)

## An unmanned post on a manned-enough line, nearest `from`: [line, index] or [].
func free_post(from: Vector3, only_line := {}, side := 0) -> Array:
	var best: Array = []
	var bd := INF
	for line: Dictionary in lines:
		if int(line.side) != side: continue
		if not only_line.is_empty() and line != only_line: continue
		if only_line.is_empty() and share_dug(line) < GARRISON_AT: continue
		var segs: Array = line.segs
		var k := 0
		for i in segs.size():
			var s: Dictionary = segs[i]
			if not s.fire: continue
			k += 1
			if k % POST_GAP != 0 or int(s.post) != 0 or float(s.dug) < 1.0: continue
			var d := (s.p as Vector3).distance_to(from)
			if d < bd:
				bd = d
				best = [line, i]
	return best

func line_near(p: Vector3, r := 8.0) -> Dictionary:
	var e := seg_near(p, r)
	return e[0] if not e.is_empty() else {}

func metres() -> Vector2:
	var dug := 0.0
	var all := 0.0
	for line: Dictionary in lines:
		for s: Dictionary in line.segs:
			all += SEG
			dug += SEG * float(s.dug)
	return Vector2(dug, all)

func _process(delta: float) -> void:
	_open_t -= delta
	if _open_t <= 0.0 and not _opened.is_empty():
		_open_t = 3.0
		opened.emit(_opened.duplicate())
		_opened.clear()
	if _dirty:
		_dirty = false
		_rebuild()

func _rebuild() -> void:
	var xf := {"floor": [], "sandbags": [], "spoil": [], "stakes": []}
	for line: Dictionary in lines:
		for s: Dictionary in line.segs:
			var p: Vector3 = s.p
			var dug := float(s.dug)
			var b := Basis(Vector3.UP, float(s.yaw))
			var n: Vector3 = s.n
			# Which side of the segment is its front (its local x, signed).
			var x_axis := b.x
			var front := 1.0 if x_axis.dot(n) > 0.0 else -1.0
			if dug <= 0.0:
				xf.stakes.append(Transform3D(b, p + Vector3.UP * 0.05))
				continue
			var h := snappedf(dug, 0.25)
			xf.floor.append(Transform3D(b.scaled(Vector3(1.0, 1.0, 1.0)), p + Vector3.UP * 0.04))
			var up := Vector3(1.0, maxf(h, 0.25), 1.0)
			var berm_front := Transform3D(b * Basis.from_scale(up), p + x_axis * front * (WIDTH * 0.5 + 0.45))
			var berm_back := Transform3D(b * Basis.from_scale(up), p - x_axis * front * (WIDTH * 0.5 + 0.45))
			if s.fire:
				xf.sandbags.append(berm_front)
			else:
				xf.spoil.append(berm_front)
			xf.spoil.append(berm_back)
	for k: String in xf:
		var mm: MultiMesh = (_mm[k] as MultiMeshInstance3D).multimesh
		var list: Array = xf[k]
		mm.instance_count = list.size()
		for i in list.size(): mm.set_instance_transform(i, list[i])

static func _piece(kind: String) -> Mesh:
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	var mesh: PrimitiveMesh
	match kind:
		"floor":
			var b := BoxMesh.new()
			b.size = Vector3(WIDTH, 0.08, SEG + 0.05)
			m.albedo_color = Color(0.17, 0.12, 0.08)
			mesh = b
		"sandbags":
			# A parapet two bags high, the bags read as courses in the texture.
			var b := BoxMesh.new()
			b.size = Vector3(0.9, 0.75, SEG + 0.08)
			m.albedo_color = Color(0.72, 0.64, 0.46)
			m.albedo_texture = _bag_texture()
			m.uv1_scale = Vector3(1.0, 1.0, 1.0)
			mesh = b
		"spoil":
			var b := PrismMesh.new()
			b.size = Vector3(1.0, 0.6, SEG + 0.1)
			m.albedo_color = Color(0.5, 0.38, 0.26)
			mesh = b
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.08, 0.1, SEG * 0.6)
			m.albedo_color = Color(0.95, 0.93, 0.85)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh = b
	# Pieces sit on the ground: their foot at y 0.
	var st := SurfaceTool.new()
	st.append_from(mesh, 0, Transform3D(Basis(), Vector3.UP * (mesh.get_aabb().size.y * 0.5)))
	var out := st.commit()
	out.surface_set_material(0, m)
	return out

static func _bag_texture() -> ImageTexture:
	var w := 32
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var row := y / 8
			var xx := (x + (4 if row % 2 == 1 else 0)) % 16
			var edge := (y % 8 == 0) or (xx == 0)
			var shade := 0.62 if edge else 0.95 - 0.08 * sin(float(xx) / 16.0 * PI) * 0.0 - 0.06 * absf(float(y % 8) - 4.0) / 4.0
			img.set_pixel(x, y, Color(shade, shade, shade))
	return ImageTexture.create_from_image(img)

## Every line gone (a new battle).
func clear() -> void:
	lines.clear()
	_grid.clear()
	_opened.clear()
	_dirty = true
