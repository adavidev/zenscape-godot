extends Node3D
## Trench lines (after the user's FactoriRTS trenches): planned along a drag,
## dug by sappers a segment at a time from the town end outwards, manned by
## riflemen at posts along the fire bays.
##
## A line is fire bays about BAY m long, every other one stepped STEP_BACK m
## back towards the town in slanting traverses (they stop a shell or a raider
## in the trench from raking all of it), with a winding communication trench
## back from its middle towards the town. Nothing is ruled straight: the line
## wanders, bends along the contour, and is smoothed into one curve. The front, away from the town, gets a sandbag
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
const CAVE_R := 3.2       # m a shell of power 1 brings the walls in round it
const CAVE_DEPTH := 0.85  # most of a segment's digging one close burst undoes
const REPAIR_BIAS := 30.0 # m: a caved-in segment beats new digging this much nearer
## Caved-in segments since the last `caved` (for the log and a line on screen).
signal caved(metres: float, at: Vector3)
var _caved_m := 0.0
var _caved_at := Vector3.ZERO
var caved_total := 0.0     # m caved in since the start (checks, the HUD)
var mended_total := 0.0    # m dug out again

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
var _cave_t := 0.0

func setup(a: Node3D) -> void:
	army = a
	for k: String in ["floor", "sandbags", "spoil", "stakes", "slump", "bags"]:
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
	# Not ruled straight: the line wanders, keeps to the lie of the ground
	# (it bends along the contour rather than up and down the slope), and its
	# bays step back and forth in slanting traverses, all of it smoothed into
	# one curve.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(a.x), roundi(a.z))) ^ hash(Vector2i(roundi(b.x), roundi(b.z)))
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var level := (float(army.map.ground_y(a.x, a.z)) + float(army.map.ground_y(b.x, b.z))) * 0.5
	var pts: Array[Vector3] = []
	var steps := maxi(ceili(length / 4.0), 2)
	for i in steps + 1:
		var t := length * i / steps
		var wob := sin(t * 0.045 + ph[0]) * 3.2 + sin(t * 0.11 + ph[1]) * 1.4
		var base := a + along * t + n * wob
		# Along the contour: of the spots across the line, the one nearest the level.
		var best := base
		var bd := INF
		for k in range(-3, 4):
			var q := base + n * (k * 2.0)
			var d := absf(float(army.map.ground_y(q.x, q.z)) - level) + absf(k) * 0.6
			if d < bd:
				bd = d
				best = q
		# The bays: every other one set back, slanting traverses between.
		var bay := t / BAY + sin(t * 0.07 + ph[2]) * 0.25
		var f := fposmod(bay, 2.0)
		var back_share := smoothstep(0.75, 1.0, f) - smoothstep(1.75, 2.0, f)
		pts.append(best - n * STEP_BACK * back_share)
	var segs: Array = []
	_resample(_smooth(pts), n, true, segs)
	if with_comm and to_home.length() > 10.0:
		var back := to_home.normalized()
		var c0 := _nearest_of(pts, mid)
		var reach := minf(COMM, to_home.length() - 6.0)
		var zig := back.cross(Vector3.UP)
		# It winds, so it can't be fired down end to end.
		var cp: Array[Vector3] = []
		for i in 7:
			var t := reach * i / 6.0
			cp.append(c0 + back * t + zig * sin(i * 1.3 + ph[1]) * (0.0 if i == 0 else 3.0))
		_resample(_smooth(cp), zig, false, segs)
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

## A segment every SEG m along the curve `pts`, each turned along it there.
## A traverse (across the front) is a fire step too, its front still `front`.
func _resample(pts: Array, front: Vector3, fire: bool, out: Array) -> void:
	var total := 0.0
	var cum: Array[float] = [0.0]
	for i in range(1, pts.size()):
		total += Vector2((pts[i] as Vector3).x - (pts[i - 1] as Vector3).x, (pts[i] as Vector3).z - (pts[i - 1] as Vector3).z).length()
		cum.append(total)
	if total < SEG: return
	var k := maxi(roundi(total / SEG), 1)
	var j := 0
	for m in k:
		var at := total * (m + 0.5) / k
		while j < cum.size() - 2 and cum[j + 1] < at: j += 1
		var p0: Vector3 = pts[j]
		var p1: Vector3 = pts[j + 1]
		var seg_l := maxf(cum[j + 1] - cum[j], 0.001)
		var p := p0.lerp(p1, (at - cum[j]) / seg_l)
		var d := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
		out.append({"p": p, "yaw": atan2(-d.x, -d.z), "n": front, "dug": 0.0, "claim": 0, "post": 0, "fire": fire, "slump": 0.0})

## Catmull-Rom through `pts`, a point every metre or so.
static func _smooth(pts: Array) -> Array:
	var out: Array = []
	var n := pts.size()
	for i in range(n - 1):
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, n - 1)]
		var k := maxi(ceili(p1.distance_to(p2)), 1)
		for j in k:
			var t := float(j) / k
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[n - 1])
	return out

static func _nearest_of(pts: Array, p: Vector3) -> Vector3:
	var best: Vector3 = pts[0]
	for q: Vector3 in pts:
		if q.distance_squared_to(p) < best.distance_squared_to(p): best = q
	return best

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

## A sapper's next job: a caved-in segment to dig out (those first, unless
## much further off), else the first undug, unclaimed segment of a line, the
## line nearest `from` first. Returns [line, index] or [].
func next_dig(from: Vector3, who: int, side := 0) -> Array:
	var best: Array = []
	var bd := INF
	for line: Dictionary in lines:
		if int(line.side) != side: continue
		var segs: Array = line.segs
		var fresh := true
		for i in segs.size():
			var s: Dictionary = segs[i]
			if float(s.dug) >= 1.0: continue
			var mine := int(s.claim) == 0 or int(s.claim) == who
			if float(s.slump) > 0.0:
				# Fallen in: worth digging out wherever it is along the line.
				if mine:
					var dr := (s.p as Vector3).distance_to(from) - REPAIR_BIAS
					if dr < bd:
						bd = dr
						best = [line, i]
				continue
			if not fresh: continue
			fresh = false   # each line's first open segment only: dug in order
			if not mine: continue
			var d := (s.p as Vector3).distance_to(from) + i * 0.5
			if d < bd:
				bd = d
				best = [line, i]
	return best

## A caved-in segment within r of p on `side`'s lines, nearest: [line, index]
## or []. `who` -1: claimed ones too (a rifleman helps a sapper at it).
func caved_near(p: Vector3, r: float, side := 0, who := 0) -> Array:
	var k := _key(p)
	var best: Array = []
	var bd := r * r
	var span := ceili(r / 6.0)
	for j in range(-span, span + 1):
		for i in range(-span, span + 1):
			for e: Array in _grid.get(k + Vector2i(i, j), []):
				if int(e[0].side) != side: continue
				var s: Dictionary = e[0].segs[e[1]]
				if float(s.slump) <= 0.0 or float(s.dug) >= 1.0: continue
				if who >= 0 and int(s.claim) != 0 and int(s.claim) != who: continue
				var d := Vector2(s.p.x - p.x, s.p.z - p.z).length_squared()
				if d < bd:
					bd = d
					best = e
	return best

## A burst at `at` brings the trench walls in round it: each dug segment in
## reach loses some of its digging (most near the burst), its parapet goes
## over and the earth slumps into it. Returns the [line, index] of the
## segments that fell in badly (the men in them are half buried).
func cave_in(at: Vector3, power := 1.0) -> Array:
	var r := CAVE_R * sqrt(maxf(power, 0.2))
	var hit: Array = []
	var k := _key(at)
	var span := ceili(r / 6.0)
	var lost := 0.0
	for j in range(-span, span + 1):
		for i in range(-span, span + 1):
			for e: Array in _grid.get(k + Vector2i(i, j), []):
				var s: Dictionary = e[0].segs[e[1]]
				var was := float(s.dug)
				if was <= 0.05: continue
				var d := Vector2(s.p.x - at.x, s.p.z - at.z).length()
				if d > r: continue
				var near := 1.0 - d / r
				var loss := CAVE_DEPTH * minf(power, 1.5) * (0.35 + 0.65 * near) * randf_range(0.8, 1.15)
				s.dug = clampf(was - loss, 0.05, 1.0)
				s.slump = maxf(float(s.slump), minf(near + 0.4, 1.0))
				if int(s.claim) != 0 and was >= 1.0: s.claim = 0
				lost += (was - float(s.dug)) * SEG
				if loss > 0.45: hit.append(e)
	if lost > 0.0:
		_dirty = true
		caved_total += lost
		_caved_m += lost
		_caved_at = at
	return hit

## A walker's feet across a trench: the walls crumble under it.
func trample(at: Vector3, amount := 0.3) -> void:
	var e := seg_near(at, 1.6, 0.3)
	if e.is_empty(): return
	var s: Dictionary = e[0].segs[e[1]]
	var was := float(s.dug)
	s.dug = maxf(was - amount, 0.1)
	s.slump = maxf(float(s.slump), 0.6)
	caved_total += (was - float(s.dug)) * SEG
	_dirty = true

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
	if float(s.dug) >= 1.0 and float(s.slump) > 0.0:
		s.slump = 0.0
		mended_total += SEG
		_dirty = true
		if fmod(mended_total, SEG * 5.0) < SEG * 0.5:
			print("trenches: dug out again %.0f m in all (%.0f m caved in all, %d m still fallen in)" % [mended_total, caved_total, caved_m(int(e[0].side))])
	return float(s.dug) >= 1.0

## Metres of `side`'s trench fallen in and not yet dug out.
func caved_m(side := 0) -> int:
	var n := 0.0
	for line: Dictionary in lines:
		if int(line.side) != side: continue
		for s: Dictionary in line.segs:
			if float(s.slump) > 0.0 and float(s.dug) < 1.0: n += SEG
	return roundi(n)

## True when the segment fell in and isn't dug out yet.
func is_caved(e: Array) -> bool:
	var s: Dictionary = e[0].segs[e[1]]
	return float(s.slump) > 0.0 and float(s.dug) < 1.0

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
	if _caved_m > 0.0:
		_cave_t -= delta
		if _cave_t <= 0.0:
			_cave_t = 4.0
			caved.emit(_caved_m, _caved_at)
			_caved_m = 0.0
	if _dirty:
		_dirty = false
		_rebuild()

func _rebuild() -> void:
	var xf := {"floor": [], "sandbags": [], "spoil": [], "stakes": [], "slump": [], "bags": []}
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
			var slump := float(s.slump)
			if slump > 0.0 and dug < 1.0:
				_rubble(s, b, p, x_axis * front, dug, slump, xf)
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

## A caved-in segment: the earth slumped into it (a mound across the trench,
## the higher the less is dug out again), the parapet's bags tumbled forward
## and into the floor, the spoil spread low.
func _rubble(s: Dictionary, b: Basis, p: Vector3, fx: Vector3, dug: float, slump: float, xf: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0)))
	var fill := clampf(1.0 - dug, 0.0, 1.0)
	xf.floor.append(Transform3D(b, p + Vector3.UP * 0.04))
	# The slumped earth: higher on the front side, where the wall came in.
	var hs := 0.25 + 0.75 * fill * slump
	var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.12, 0.12))
	xf.slump.append(Transform3D(b * tilt * Basis.from_scale(Vector3(1.0 + 0.3 * fill, hs, 1.0)), p + fx * (0.15 * fill)))
	# The bags thrown about: some still on the lip, some fallen in, some blown out front.
	if s.fire:
		var n_bags := 3 + rng.randi() % 3
		for i in n_bags:
			var where := rng.randf()
			var off := fx * (rng.randf_range(0.2, 1.6) if where < 0.6 else rng.randf_range(-0.5, 0.3))
			off += b.z * rng.randf_range(-SEG * 0.45, SEG * 0.45)
			var lift := 0.05 + hs * 0.6 * (1.0 if where >= 0.6 else 0.2)
			var rb := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			xf.bags.append(Transform3D(rb, p + off + Vector3.UP * lift))
	var low := Vector3(1.4, 0.35 + 0.3 * dug, 1.0)
	xf.spoil.append(Transform3D(b * Basis.from_scale(low), p - fx * (WIDTH * 0.5 + 0.55)))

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
		"slump":
			# A low rounded heap of loose earth filling the trench across.
			var b := SphereMesh.new()
			b.radius = 0.95
			b.height = 1.0
			b.radial_segments = 10
			b.rings = 4
			b.is_hemisphere = true
			m.albedo_color = Color(0.46, 0.35, 0.24)
			var st0 := SurfaceTool.new()
			st0.append_from(b, 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 1.05 * SEG / 1.9)), Vector3.UP * -b.get_aabb().position.y))
			var heap := st0.commit()
			heap.surface_set_material(0, m)
			return heap
		"bags":
			# One loose sandbag.
			var b := BoxMesh.new()
			b.size = Vector3(0.55, 0.22, 0.34)
			m.albedo_color = Color(0.66, 0.58, 0.42)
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
