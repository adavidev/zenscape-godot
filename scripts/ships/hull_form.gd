extends RefCounted
## A ship's hull as a parametric form: one shape function that both the hull's
## mesh (`build_mesh`) and its buoyancy (`columns`) are made from, so what you
## see is what floats. Reusable for any displacement hull; the defaults are a
## pre-dreadnought battleship of the 1890s (about Majestic's size).
##
## Frame (the same as the buoyant body's): origin on the design waterline
## amidships, -z the bow, +z the stern, +x starboard, +y up. `s` runs along the
## hull from -1 (stern) to +1 (bow); `f = -z` is metres forward.
##
## The shape: a plan (waterplane half-breadth along s, fine at the bow and
## fuller aft), sections that are super-ellipses below the waterline (boxy
## with a round bilge midships, V at the ends) and tumble home above it, a
## sheer that lifts the deck toward the bow, a ram that pushes the stem
## forward under water (`ram`, `ram_depth`), a counter stern that overhangs
## aft above it, and a keel that rises at the stern for the rudder and screws.

var length := 120.0
var beam := 22.0
var draught := 8.0
## Deck over the waterline amidships, and how much higher at the bow / stern.
var freeboard := 5.2
var sheer_fwd := 2.6
var sheer_aft := 0.3
## Plan fullness (bigger: fuller, more parallel midbody).
var bow_fine := 2.4
var stern_fine := 3.2
## Section exponent midships (bigger: boxier, harder bilge); ends go to V.
var bilge := 3.2
var ram := 4.5
var ram_depth := 4.0
var counter := 4.0
var tumblehome := 0.07
var keel_rise := 0.5
## A clipper or raked stem: how far the stem leans forward at the deck (m).
var bow_rake := 0.0

## A hull from a table of the vars above (ship_types.gd's `hull`).
static func make(params: Dictionary) -> RefCounted:
	var h = load("res://scripts/ships/hull_form.gd").new()
	for k: String in params: h.set(k, params[k])
	return h

func half_length_fwd(y: float) -> float:
	var rake := bow_rake * pow(clampf(y / maxf(freeboard + sheer_fwd, 0.1), 0.0, 1.0), 1.5)
	return length * 0.5 + ram * exp(-pow((y + ram_depth) / 2.0, 2.0)) * (1.0 if y < 0.5 else 0.0) + rake

func half_length_aft(y: float) -> float:
	return length * 0.5 + counter * clampf((y + 1.0) / 3.0, 0.0, 1.0)

## The keel's height (negative) at s: flat, rising over the last tenth aft.
func keel(s: float) -> float:
	var aft := clampf((-s - 0.82) / 0.18, 0.0, 1.0)
	var fwd := clampf((s - 0.9) / 0.1, 0.0, 1.0)
	return -draught * (1.0 - keel_rise * aft * aft - 0.25 * fwd * fwd)

func deck(s: float) -> float:
	return freeboard + sheer_fwd * pow(maxf(s, 0.0), 2.0) + sheer_aft * pow(maxf(-s, 0.0), 2.0)

## The waterplane's half-breadth share at s (0 at the ends, 1 amidships).
func plan(s: float) -> float:
	var t := absf(s)
	return maxf(1.0 - pow(t, bow_fine if s >= 0.0 else stern_fine), 0.0)

## The section's share of the plan at height y (below WL: a super-ellipse
## from the keel; above: tumblehome, and a little flare in the bow).
func section(s: float, y: float) -> float:
	if y < 0.0:
		var d := clampf(y / keel(s), 0.0, 1.0)
		var m := lerpf(bilge, 1.25, pow(absf(s), 3.0))
		return pow(maxf(1.0 - pow(d, m), 0.0), 1.0 / m)
	var u := y / maxf(freeboard, 0.1)
	var flare := 0.18 * clampf((s - 0.6) / 0.4, 0.0, 1.0) * u
	return 1.0 - tumblehome * u * u + flare

func half_breadth(s: float, y: float) -> float:
	return beam * 0.5 * plan(s) * section(s, y)

## Metres forward of a point at (s, y) on the hull.
func forward_of(s: float, y: float) -> float:
	return s * (half_length_fwd(y) if s >= 0.0 else half_length_aft(y))

## Whether a body-frame point is inside the hull (for buoyancy and probes).
func inside(p: Vector3) -> bool:
	var f := -p.z
	var ext := half_length_fwd(p.y) if f >= 0.0 else half_length_aft(p.y)
	var s := f / ext
	if absf(s) >= 1.0: return false
	if p.y < keel(s) or p.y > deck(s): return false
	return absf(p.x) < half_breadth(s, p.y)

## The hull as buoyancy columns: vertical prisms in the body frame, each
## {base: Vector3 (its bottom), len: m, area: m^2, df, dx}. Made by marching a
## grid of dx by df across the waterplane and filling each from the lowest to
## the highest point inside the hull.
func columns(dx := 2.75, df := 6.0, dy := 0.25) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nx := int(ceil(beam / dx))
	var f0 := -length * 0.5 - counter
	var f1 := length * 0.5 + ram + bow_rake
	var nf := int(ceil((f1 - f0) / df))
	for j in nf:
		var f := f0 + (j + 0.5) * (f1 - f0) / nf
		for i in nx:
			var x := -beam * 0.5 + (i + 0.5) * beam / nx
			var lo := INF
			var hi := -INF
			var y := -draught - 0.5
			while y < freeboard + sheer_fwd + 1.0:
				if inside(Vector3(x, y, -f)):
					lo = minf(lo, y)
					hi = maxf(hi, y)
				y += dy
			if lo < hi:
				out.append({"base": Vector3(x, lo, -f), "len": hi - lo + dy, "area": (beam / nx) * ((f1 - f0) / nf),
					"dx": beam / nx, "df": (f1 - f0) / nf})
	return out

## The hull's volume under the design waterline (m^3), from the columns.
static func volume_below(cols: Array[Dictionary], level := 0.0) -> float:
	var v := 0.0
	for c: Dictionary in cols:
		var b: Vector3 = c.base
		v += float(c.area) * clampf(level - b.y, 0.0, float(c.len))
	return v

## The hull mesh: two surfaces, the bottom under the waterline (0) and the
## topsides over it (1), and the deck (2). Normals are worked out from the
## grid itself so the hull is smooth along and across.
func build_mesh(stations := 72, rows_below := 10, rows_above := 7) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_side_surface(mesh, stations, rows_below, true)
	_side_surface(mesh, stations, rows_above, false)
	_deck_surface(mesh, stations)
	return mesh

func _station_s(i: int, stations: int) -> float:
	var u := float(i) / float(stations) * 2.0 - 1.0
	return sin(u * PI * 0.5)

func _point(s: float, h: float, below: bool) -> Vector3:
	var y := keel(s) * (1.0 - h) if below else deck(s) * h
	# A hair off the very ends so every section keeps a little width.
	var f := forward_of(s, y)
	return Vector3(half_breadth(s, y), y, -f)

func _side_surface(mesh: ArrayMesh, stations: int, rows: int, below: bool) -> void:
	var grid: Array = []
	for i in stations + 1:
		var s := clampf(_station_s(i, stations), -0.999, 0.999)
		var col: Array[Vector3] = []
		for k in rows + 1:
			var h := float(k) / float(rows)
			if below: h = 1.0 - pow(1.0 - h, 1.6)   # rows bunch at the bilge
			col.append(_point(s, h, below))
		grid.append(col)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for side in [1.0, -1.0]:
		var base := verts.size()
		for i in stations + 1:
			for k in rows + 1:
				var p: Vector3 = grid[i][k]
				var a: Vector3 = grid[mini(i + 1, stations)][k] - grid[maxi(i - 1, 0)][k]
				var b: Vector3 = grid[i][mini(k + 1, rows)] - grid[i][maxi(k - 1, 0)]
				var n := b.cross(a)
				if n.length_squared() < 1e-8: n = Vector3(1, 0, 0)
				n = n.normalized()
				if n.x < 0.0 and absf(p.x) > 0.5: n = -n
				verts.append(Vector3(p.x * side, p.y, p.z))
				norms.append(Vector3(n.x * side, n.y, n.z))
				uvs.append(Vector2(-p.z, p.y))
		for i in stations:
			for k in rows:
				var a0 := base + i * (rows + 1) + k
				var a1 := a0 + rows + 1
				if side > 0.0:
					idx.append_array([a0, a1, a0 + 1, a1, a1 + 1, a0 + 1])
				else:
					idx.append_array([a0, a0 + 1, a1, a1, a0 + 1, a1 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

func _deck_surface(mesh: ArrayMesh, stations: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: Array = []
	for i in stations + 1:
		var s := clampf(_station_s(i, stations), -0.999, 0.999)
		var p := _point(s, 1.0, false)
		var row := [Vector3(-p.x, p.y, p.z), Vector3(p.x, p.y, p.z)]
		if not prev.is_empty():
			for q: Vector3 in [prev[0], row[0], prev[1], prev[1], row[0], row[1]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(q.x, -q.z))
				st.add_vertex(q)
		prev = row
	st.commit(mesh)
