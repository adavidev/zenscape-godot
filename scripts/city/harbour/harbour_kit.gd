extends RefCounted
## The harbour's pieces, built in code (vertex colours, one material), set
## between 1890 and 1906:
##
##   first works (tier 1)  timber and rubble: pitch-pine jetties on pile
##     bents with cross bracing and fender piles; quays of rubble fill
##     behind a timber crib face with a squared kerb log; slipways of
##     greased timber ways; rubble-mound breakwaters of rough quarry stone,
##     a tarred beacon pole with a lantern on the head.
##   reinforced (tier 2)   cement: dressed limestone quay walls with granite
##     coping and stone setts; ferro-concrete piers after Hennebique (1897),
##     square columns, a deck with downstand beams and iron railings;
##     concrete ramps; breakwaters capped in concrete with a parapet wave
##     wall and armour blocks on the slope, a lighthouse on the head
##     (white tower, red lantern, iron gallery).
##   gear                  timber posts or cast-iron bollards; a timber
##     derrick or a steam crane with its boiler house; capstans; barrels,
##     crates and sacks; an oil lamp on a post or a cast-iron gas lamp;
##     a fish shed in pantiles or a brick store; steps cut in the quay; a pile
##     driver at a piece being built; spar buoys marking the line of a
##     breakwater still to come; luggers moored at the pier heads.
##
## Pieces are centred on their cell (side `cell` m), y 0 at the sea's
## level; a turned piece's front faces its local +Z, turned `rotation`
## quarter turns about up (0 S, 1 E, 2 N, 3 W) as the town's kit does.

const DOWN := -14.0     ## how deep bodies and piles run (hidden in the sea bed)

## Colours.
const TIMBER := Color("7b6a55")
const TIMBER_DARK := Color("4e4236")
const TIMBER_WET := Color("3d362e")
const PLANK := Color("8f7f68")
const TAR := Color("2a2622")
const RUBBLE := [Color("9a958a"), Color("8a857a"), Color("a8a296"), Color("7f7a70")]
const FILL := Color("9c8f78")
const LIMESTONE := Color("d2cab8")
const GRANITE := Color("a7a39b")
const SETTS := Color("8a8478")
const CONCRETE := Color("bdb8ad")
const CONCRETE_DARK := Color("9f9a90")
const IRON := Color("25272a")
const RUST := Color("6d3b26")
const WHITE := Color("efece4")
const RED := Color("a8322b")
const BRASS := Color("b58a3c")
const GLASS := Color("f4e3a1")
const PANTILE := Color("b0603f")
const BRICK := Color("9a4b34")
const SLATE := Color("4d5258")
const CANVAS := Color("d9cfb6")
const ROPE := Color("a08a62")

## A small geometry builder: boxes (straight or turned), prisms and posts.
class Geo:
	var st := SurfaceTool.new()
	var n := 0
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
		var nrm := (b - a).cross(c - a).normalized()
		# Godot's front faces wind clockwise seen from the front.
		for v in [a, c, b, a, d, c]:
			st.set_color(col)
			st.set_normal(nrm)
			st.add_vertex(v)
		n += 2
	## An oriented box: centre, half sizes, basis.
	func obox(centre: Vector3, half: Vector3, b: Basis, col: Color) -> void:
		var x := b.x * half.x
		var y := b.y * half.y
		var z := b.z * half.z
		var p := func(sx: float, sy: float, sz: float) -> Vector3: return centre + x * sx + y * sy + z * sz
		quad(p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), col.lightened(0.04))   # top
		quad(p.call(-1, -1, 1), p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), col.darkened(0.3))  # bottom
		quad(p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), col)                    # +z
		quad(p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), col.darkened(0.06))  # -z
		quad(p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), col.darkened(0.03))     # +x
		quad(p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), col.darkened(0.09))  # -x
	func box(lo: Vector3, hi: Vector3, col: Color) -> void:
		obox((lo + hi) * 0.5, (hi - lo) * 0.5, Basis(), col)
	## A square post from `a` to `b`, `r` half wide.
	func post(a: Vector3, b: Vector3, r: float, col: Color) -> void:
		var up := (b - a)
		var len := up.length()
		if len < 0.001: return
		var y := up / len
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		obox((a + b) * 0.5, Vector3(r, len * 0.5, r), Basis(x, y, z), col)
	## An eight-sided column from `a` up `h`, radius `r`.
	func column(a: Vector3, h: float, r: float, col: Color, top_r := -1.0) -> void:
		var r2 := r if top_r < 0.0 else top_r
		var sides := 8
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var p0 := a + Vector3(cos(a0) * r, 0, sin(a0) * r)
			var p1 := a + Vector3(cos(a1) * r, 0, sin(a1) * r)
			var q0 := a + Vector3(cos(a0) * r2, h, sin(a0) * r2)
			var q1 := a + Vector3(cos(a1) * r2, h, sin(a1) * r2)
			quad(p1, p0, q0, q1, col.darkened(0.05 * (k % 3)))
			quad(a + Vector3(0, h, 0), q1, q0, a + Vector3(0, h, 0), col.lightened(0.05))
	## A gable roof over x0..x1 (ridge along z), eaves at `y`, ridge `rise` up.
	func gable(x0: float, x1: float, z0: float, z1: float, y: float, rise: float, col: Color) -> void:
		var mid := (x0 + x1) * 0.5
		quad(Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(mid, y + rise, z0), Vector3(mid, y + rise, z1), col)
		quad(Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(mid, y + rise, z1), Vector3(mid, y + rise, z0), col.darkened(0.12))
		st.set_color(col.darkened(0.2))
		for tri in [[Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(mid, y + rise, z0)], [Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(mid, y + rise, z1)]]:
			var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			for v: Vector3 in [tri[0], tri[2], tri[1]]:
				st.set_color(col.darkened(0.25))
				st.set_normal(nrm)
				st.add_vertex(v)
	func commit() -> ArrayMesh:
		var m := st.commit()
		if m == null: m = ArrayMesh.new()
		return m

static var _material: StandardMaterial3D
static var _meshes: Dictionary = {}

static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
	return _material

## The piece `id` for cells of side `cell` (m), cached.
static func mesh(id: String, cell: float) -> ArrayMesh:
	var key := "%s@%.2f" % [id, cell]
	if _meshes.has(key): return _meshes[key]
	var g := Geo.new()
	var h := cell * 0.5
	match id:
		"quay_body_1": _quay_body(g, h, 1)
		"quay_body_2": _quay_body(g, h, 2)
		"quay_edge_1": _quay_edge(g, h, 1)
		"quay_edge_2": _quay_edge(g, h, 2)
		"jetty_core_1": _jetty_core(g, h, 1)
		"jetty_core_2": _jetty_core(g, h, 2)
		"jetty_arm_1": _jetty_arm(g, h, 1)
		"jetty_arm_2": _jetty_arm(g, h, 2)
		"jetty_rail_2": _jetty_rail(g, h)
		"jetty_head_1": _jetty_head(g, h, 1)
		"jetty_head_2": _jetty_head(g, h, 2)
		"slip_1": _slip(g, h, 1)
		"slip_2": _slip(g, h, 2)
		"mole_core_1": _mole_core(g, h, 1)
		"mole_core_2": _mole_core(g, h, 2)
		"mole_arm_1": _mole_arm(g, h, 1)
		"mole_arm_2": _mole_arm(g, h, 2)
		"beacon_1": _beacon(g, h)
		"lighthouse_2": _lighthouse(g, h)
		"bollard_1": _bollard(g, h, 1)
		"bollard_2": _bollard(g, h, 2)
		"crane_1": _derrick(g, h)
		"crane_2": _steam_crane(g, h)
		"capstan_1": _capstan(g, h, 1)
		"capstan_2": _capstan(g, h, 2)
		"cargo_1": _cargo(g, h, 1)
		"cargo_2": _cargo(g, h, 2)
		"lamp_1": _lamp(g, h, 1)
		"lamp_2": _lamp(g, h, 2)
		"shed_1": _shed(g, h, 1)
		"shed_2": _shed(g, h, 2)
		"steps_1": _steps(g, h, 1)
		"steps_2": _steps(g, h, 2)
		"pile_driver": _pile_driver(g, h)
		"buoy": _buoy(g, h)
		"lugger": _lugger(g, h)
	var m := g.commit()
	if m.get_surface_count() > 0: m.surface_set_material(0, material())
	_meshes[key] = m
	return m

## --- Quays ----------------------------------------------------------------

## The quay's filled ground: rubble and gravel (1) or stone setts (2), its
## body down into the sea bed.
static func _quay_body(g: Geo, h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	g.box(Vector3(-h, DOWN, -h), Vector3(h, top, h), FILL.darkened(0.15) if t == 1 else LIMESTONE.darkened(0.1))
	if t == 1:
		# Packed gravel with a few cart ruts.
		g.box(Vector3(-h, top, -h), Vector3(h, top + 0.03, h), FILL)
		g.box(Vector3(-h, top + 0.03, -0.55), Vector3(h, top + 0.05, -0.4), FILL.darkened(0.12))
		g.box(Vector3(-h, top + 0.03, 0.4), Vector3(h, top + 0.05, 0.55), FILL.darkened(0.12))
	else:
		# Setts in courses.
		var rows := 6
		for r in rows:
			var z0 := -h + r * (2.0 * h / rows)
			g.box(Vector3(-h, top, z0 + 0.02), Vector3(h, top + 0.04, z0 + 2.0 * h / rows - 0.02), SETTS.lightened(0.04 * (r % 2)))

## The quay's face to the sea on its +Z side: a timber crib of piles and
## wales with a kerb log (1), or a dressed stone wall with granite coping (2).
static func _quay_edge(g: Geo, h: float, t: int) -> void:
	if t == 1:
		var top := 1.7
		g.box(Vector3(-h, DOWN, h - 0.25), Vector3(h, top - 0.1, h + 0.05), TIMBER_WET)
		var piles := 4
		for k in piles:
			var x := -h + (k + 0.5) * (2.0 * h / piles)
			g.box(Vector3(x - 0.16, DOWN, h - 0.02), Vector3(x + 0.16, top + 0.12, h + 0.28), TIMBER_DARK)
		for y in [-0.4, 0.6]:
			g.box(Vector3(-h, y, h + 0.05), Vector3(h, y + 0.25, h + 0.2), TIMBER)
		g.box(Vector3(-h, top - 0.05, h - 0.4), Vector3(h, top + 0.22, h - 0.05), PLANK)     # kerb log
	else:
		var top := 1.9
		var courses := 9
		for k in courses:
			var y0 := -3.0 + k * 0.55
			var shade := LIMESTONE.darkened(0.02 * (k % 3) + (0.25 if y0 < 0.0 else 0.0))
			g.box(Vector3(-h, y0, h - 0.3), Vector3(h, y0 + 0.53, h + 0.02 + 0.01 * (k % 2)), shade)
		g.box(Vector3(-h, DOWN, h - 0.3), Vector3(h, -3.0, h), LIMESTONE.darkened(0.35))
		g.box(Vector3(-h, top - 0.05, h - 0.6), Vector3(h, top + 0.18, h + 0.12), GRANITE)  # coping

## --- Jetties --------------------------------------------------------------

## The jetty's middle square (it joins its arms): deck and a pile bent.
static func _jetty_core(g: Geo, h: float, t: int) -> void:
	var w := 1.25
	if t == 1:
		var top := 1.6
		_planks(g, -w, w, -w, w, top)
		g.box(Vector3(-w, top - 0.45, -0.15), Vector3(w, top - 0.12, 0.15), TIMBER_DARK)     # cap beam
		for x in [-w + 0.15, w - 0.15]:
			g.box(Vector3(x - 0.15, DOWN, -0.15), Vector3(x + 0.15, top - 0.12, 0.15), TIMBER_WET)
	else:
		var top := 1.9
		g.box(Vector3(-w - 0.05, top - 0.25, -w - 0.05), Vector3(w + 0.05, top, w + 0.05), CONCRETE)
		g.box(Vector3(-w, top - 0.7, -0.2), Vector3(w, top - 0.25, 0.2), CONCRETE_DARK)
		for x in [-w + 0.2, w - 0.2]:
			g.box(Vector3(x - 0.2, DOWN, -0.2), Vector3(x + 0.2, top - 0.25, 0.2), CONCRETE_DARK)

## A jetty's arm from the middle out to its +Z side.
static func _jetty_arm(g: Geo, h: float, t: int) -> void:
	var w := 1.25
	if t == 1:
		var top := 1.6
		_planks(g, -w, w, w, h, top)
		# A bent at the cell's edge: two piles, cap, diagonal braces; stringers.
		var z := h - 0.12
		for x in [-w + 0.15, w - 0.15]:
			g.box(Vector3(x - 0.15, DOWN, z - 0.15), Vector3(x + 0.15, top - 0.12, z + 0.15), TIMBER_WET)
		g.box(Vector3(-w, top - 0.45, z - 0.15), Vector3(w, top - 0.12, z + 0.15), TIMBER_DARK)
		g.post(Vector3(-w + 0.15, -1.8, z), Vector3(w - 0.15, top - 0.5, z), 0.06, TIMBER_DARK)
		g.post(Vector3(w - 0.15, -1.8, z), Vector3(-w + 0.15, top - 0.5, z), 0.06, TIMBER_DARK)
		for x in [-w + 0.1, w - 0.1]:
			g.box(Vector3(x - 0.08, top - 0.32, w), Vector3(x + 0.08, top - 0.12, h), TIMBER)
		# Fender piles along the outside.
		for x in [-w - 0.12, w + 0.12]:
			g.box(Vector3(x - 0.1, -2.5, h * 0.5 + 0.2 - 0.1), Vector3(x + 0.1, top + 0.3, h * 0.5 + 0.2 + 0.1), TIMBER_DARK)
	else:
		var top := 1.9
		g.box(Vector3(-w - 0.05, top - 0.25, w), Vector3(w + 0.05, top, h), CONCRETE)
		for x in [-w + 0.12, w - 0.12]:
			g.box(Vector3(x - 0.14, top - 0.75, w), Vector3(x + 0.14, top - 0.25, h), CONCRETE_DARK)   # downstand beams
		var z := h - 0.25
		for x in [-w + 0.2, w - 0.2]:
			g.box(Vector3(x - 0.2, DOWN, z - 0.2), Vector3(x + 0.2, top - 0.25, z + 0.2), CONCRETE_DARK)
		g.box(Vector3(-w, top - 0.75, z - 0.12), Vector3(w, top - 0.25, z + 0.12), CONCRETE_DARK)

## Iron railings along both sides of a reinforced arm.
static func _jetty_rail(g: Geo, h: float) -> void:
	var w := 1.25
	var top := 1.9
	for x in [-w + 0.03, w - 0.03]:
		g.box(Vector3(x - 0.03, top + 0.95, -w), Vector3(x + 0.03, top + 1.0, h), IRON)
		g.box(Vector3(x - 0.02, top + 0.5, -w), Vector3(x + 0.02, top + 0.53, h), IRON)
		var posts := 3
		for k in posts:
			var z := lerpf(w, h, float(k) / (posts - 1)) - 0.05
			g.box(Vector3(x - 0.035, top, z - 0.035), Vector3(x + 0.035, top + 1.0, z + 0.035), IRON)

## A pier head's broader deck at a jetty's end (front toward +Z).
static func _jetty_head(g: Geo, h: float, t: int) -> void:
	if t == 1:
		var top := 1.6
		_planks(g, -h, h, -0.2, h, top)
		for x in [-h + 0.2, 0.0, h - 0.2]:
			g.box(Vector3(x - 0.15, DOWN, h - 0.3), Vector3(x + 0.15, top - 0.1, h), TIMBER_WET)
			g.box(Vector3(x - 0.11, -2.5, h), Vector3(x + 0.11, top + 0.35, h + 0.22), TIMBER_DARK)  # fenders
		g.box(Vector3(-h, top - 0.45, h - 0.3), Vector3(h, top - 0.1, h), TIMBER_DARK)
		g.box(Vector3(-h, top, h - 0.25), Vector3(h, top + 0.2, h - 0.05), PLANK)
	else:
		var top := 1.9
		g.box(Vector3(-h, top - 0.3, -0.2), Vector3(h, top, h), CONCRETE)
		for x in [-h + 0.25, h - 0.25]:
			g.box(Vector3(x - 0.22, DOWN, h - 0.45), Vector3(x + 0.22, top - 0.3, h - 0.05), CONCRETE_DARK)
		g.box(Vector3(-h, top, h - 0.25), Vector3(h, top + 0.15, h - 0.05), GRANITE)
		# Timber fenders hung on the concrete face.
		for x in [-h + 0.5, 0.0, h - 0.5]:
			g.box(Vector3(x - 0.1, -1.5, h), Vector3(x + 0.1, top, h + 0.18), TIMBER_DARK)

static func _planks(g: Geo, x0: float, x1: float, z0: float, z1: float, top: float) -> void:
	var n := maxi(int((x1 - x0) / 0.32), 1)
	for k in n:
		var a := lerpf(x0, x1, float(k) / n)
		var b := lerpf(x0, x1, float(k + 1) / n) - 0.03
		var shade := PLANK.darkened(0.06 * ((k * 7) % 3))
		g.box(Vector3(a, top - 0.12, z0), Vector3(b, top, z1), shade)

## --- Slipways -----------------------------------------------------------

## A slipway down its +Z side from the shore (-Z) into the water: timber
## ways on sleepers (1) or a concrete ramp with a granite kerb (2).
static func _slip(g: Geo, h: float, t: int) -> void:
	var y0 := 1.5
	var y1 := -1.6
	var slope := atan2(y0 - y1, 2.0 * h)
	var b := Basis(Vector3.RIGHT, slope)
	var mid := Vector3(0, (y0 + y1) * 0.5, 0)
	var len := Vector2(2.0 * h, y0 - y1).length()
	if t == 1:
		g.obox(mid + Vector3(0, -0.6, 0), Vector3(h * 0.95, 0.5, len * 0.5), b, RUBBLE[1])
		for x in [-0.7, 0.7]:
			g.obox(mid + Vector3(x, 0.05, 0), Vector3(0.12, 0.1, len * 0.5), b, TIMBER_DARK)
		for k in 6:
			var u := (k + 0.5) / 6.0
			var p := Vector3(0, lerpf(y0, y1, u) - 0.08, lerpf(-h, h, u))
			g.obox(p, Vector3(1.1, 0.06, 0.12), b, TIMBER)
		# A hand winch at the top.
		g.box(Vector3(-0.5, y0, -h), Vector3(-0.35, y0 + 0.9, -h + 0.3), TIMBER_DARK)
		g.box(Vector3(0.35, y0, -h), Vector3(0.5, y0 + 0.9, -h + 0.3), TIMBER_DARK)
		g.box(Vector3(-0.4, y0 + 0.55, -h + 0.05), Vector3(0.4, y0 + 0.75, -h + 0.25), IRON)
	else:
		g.obox(mid + Vector3(0, -0.5, 0), Vector3(h * 0.95, 0.5, len * 0.5), b, CONCRETE)
		for x in [-h * 0.95, h * 0.95]:
			g.obox(mid + Vector3(x, 0.05, 0), Vector3(0.12, 0.12, len * 0.5), b, GRANITE)
		for k in 8:
			var u := (k + 0.5) / 8.0
			g.obox(Vector3(0, lerpf(y0, y1, u) + 0.0, lerpf(-h, h, u)), Vector3(h * 0.85, 0.02, 0.04), b, CONCRETE_DARK)

## --- Breakwaters ----------------------------------------------------------

## A rubble mound's middle: rough stones round the crest (1); a concrete cap
## and parapet over the rubble, armour blocks round its foot (2).
static func _mole_core(g: Geo, h: float, t: int) -> void:
	_rubble(g, Vector3(0, 0, 0), h * 1.1, h * 1.1, 11 + t, t)
	if t == 2: _cap(g, -1.5, 1.5, -1.5, 1.5)

static func _mole_arm(g: Geo, h: float, t: int) -> void:
	_rubble(g, Vector3(0, 0, h * 0.55), h * 1.1, h * 0.6, 23 + t, t)
	if t == 2: _cap(g, -1.5, 1.5, 1.2, h)

## The mound of stones over a w x d footprint (half sizes).
static func _rubble(g: Geo, at: Vector3, w: float, d: float, seed: int, t: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# The mound's core, sloped: a stepped body into the sea bed.
	g.box(at + Vector3(-w * 1.25, DOWN, -d), at + Vector3(w * 1.25, -2.0, d), RUBBLE[3].darkened(0.2))
	g.box(at + Vector3(-w, -2.0, -d), at + Vector3(w, 0.2, d), RUBBLE[3].darkened(0.1))
	g.box(at + Vector3(-w * 0.65, 0.2, -d), at + Vector3(w * 0.65, 1.0, d), RUBBLE[2].darkened(0.1))
	# Boulders over it, bigger near the crest's faces.
	var count := int(16 + 18 * d / 1.5)
	for k in count:
		var side := -1.0 if k % 2 == 0 else 1.0
		var u := rng.randf()
		var x := side * lerpf(0.1, w * 1.15, sqrt(u))
		var y := lerpf(1.3, -1.6, u) + rng.randf_range(-0.2, 0.2)
		var z := rng.randf_range(-d, d)
		var s := rng.randf_range(0.22, 0.5) * (1.3 if u > 0.6 else 1.0)
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		g.obox(at + Vector3(x, y, z), Vector3(s, s * rng.randf_range(0.6, 0.9), s * rng.randf_range(0.7, 1.1)), b, RUBBLE[rng.randi() % RUBBLE.size()])
	if t == 2:
		# Armour blocks (cubes of concrete) tumbled on both slopes.
		for k in int(4 + 4 * d / 1.5):
			var side := -1.0 if k % 2 == 0 else 1.0
			var x := side * rng.randf_range(w * 0.8, w * 1.2)
			var z := rng.randf_range(-d * 0.9, d * 0.9)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
			g.obox(at + Vector3(x, rng.randf_range(-0.6, 0.6), z), Vector3(0.6, 0.6, 0.6), b, CONCRETE.darkened(rng.randf_range(0.0, 0.15)))

## The concrete cap and its parapet wave wall over x0..x1, z0..z1.
static func _cap(g: Geo, x0: float, x1: float, z0: float, z1: float) -> void:
	g.box(Vector3(x0, 1.0, z0), Vector3(x1, 2.4, z1), CONCRETE)
	g.box(Vector3(x0, 2.4, z0), Vector3(x0 + 0.7, 3.5, z1), CONCRETE_DARK)
	g.box(Vector3(x0 - 0.05, 3.5, z0), Vector3(x0 + 0.75, 3.62, z1), CONCRETE)

## A breakwater head's light, first a tarred beacon pole with a lantern
## and a ladder, and a buoy bell.
static func _beacon(g: Geo, _h: float) -> void:
	g.box(Vector3(-0.7, 1.0, -0.7), Vector3(0.7, 1.6, 0.7), RUBBLE[0])
	g.column(Vector3(0, 1.6, 0), 6.0, 0.16, TAR, 0.12)
	g.box(Vector3(-0.35, 7.5, -0.35), Vector3(0.35, 7.6, 0.35), IRON)
	g.box(Vector3(-0.25, 7.6, -0.25), Vector3(0.25, 8.2, 0.25), GLASS)
	g.box(Vector3(-0.3, 8.2, -0.3), Vector3(0.3, 8.35, 0.3), IRON)
	g.post(Vector3(0, 8.35, 0), Vector3(0, 8.7, 0), 0.04, IRON)
	for k in 10:
		g.box(Vector3(0.16, 2.0 + k * 0.55, -0.15), Vector3(0.2, 2.04 + k * 0.55, 0.15), TIMBER_DARK)

## The reinforced head's lighthouse: a white masonry tower with a red
## band, iron gallery and a red lantern with its glazing.
static func _lighthouse(g: Geo, _h: float) -> void:
	g.box(Vector3(-1.6, 1.0, -1.6), Vector3(1.6, 2.4, 1.6), CONCRETE)
	g.column(Vector3(0, 2.4, 0), 2.0, 1.15, WHITE, 1.05)
	g.column(Vector3(0, 4.4, 0), 1.0, 1.05, RED, 1.0)
	g.column(Vector3(0, 5.4, 0), 2.8, 1.0, WHITE, 0.9)
	g.column(Vector3(0, 8.2, 0), 0.15, 1.25, IRON)
	for k in 12:
		var a := TAU * k / 12.0
		g.post(Vector3(cos(a) * 1.2, 8.35, sin(a) * 1.2), Vector3(cos(a) * 1.2, 9.0, sin(a) * 1.2), 0.025, IRON)
	g.column(Vector3(0, 8.35, 0), 1.2, 0.7, GLASS)
	g.column(Vector3(0, 9.55, 0), 0.6, 0.78, RED, 0.12)
	g.post(Vector3(0, 10.15, 0), Vector3(0, 10.6, 0), 0.04, IRON)
	# A door and two small windows.
	g.box(Vector3(-0.35, 2.4, 1.0), Vector3(0.35, 4.0, 1.18), TIMBER_DARK)
	g.box(Vector3(-0.15, 6.2, 0.86), Vector3(0.15, 6.8, 0.98), TAR)

## --- Gear -------------------------------------------------------------

## Mooring posts at the edge (+Z): a pair of timber posts (1), a pair of
## cast-iron bollards (2). On the deck at `top`.
static func _bollard(g: Geo, h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	for x in [-h * 0.55, h * 0.55]:
		if t == 1:
			g.box(Vector3(x - 0.16, top, h - 0.55), Vector3(x + 0.16, top + 0.75, h - 0.23), TIMBER_DARK)
			g.box(Vector3(x - 0.18, top + 0.75, h - 0.57), Vector3(x + 0.18, top + 0.8, h - 0.21), TAR)
		else:
			g.column(Vector3(x, top, h - 0.4), 0.55, 0.17, IRON, 0.13)
			g.column(Vector3(x, top + 0.55, h - 0.4), 0.12, 0.24, IRON)

## A crane at the edge, its jib out over the water (+Z): a timber derrick
## with guys and a hand winch (1); a steam crane on an iron pedestal with
## its cab, boiler chimney and lattice jib (2).
static func _derrick(g: Geo, h: float) -> void:
	var top := 1.7
	g.box(Vector3(-0.6, top, -0.6), Vector3(0.6, top + 0.25, 0.6), TIMBER_DARK)
	g.post(Vector3(0, top, 0), Vector3(0, top + 8.5, 0), 0.16, TIMBER)
	g.post(Vector3(0, top + 1.0, 0.1), Vector3(0, top + 6.5, h + 3.0), 0.12, TIMBER)
	g.post(Vector3(0, top + 8.4, 0), Vector3(0, top + 6.5, h + 3.0), 0.03, ROPE)
	g.post(Vector3(0, top + 6.5, h + 3.0), Vector3(0, top + 3.2, h + 3.0), 0.025, ROPE)
	g.box(Vector3(-0.25, top + 2.8, h + 2.8), Vector3(0.25, top + 3.2, h + 3.2), IRON)
	for a in [Vector3(-h, 0, -h), Vector3(h, 0, -h)]:
		g.post(Vector3(0, top + 8.3, 0), a + Vector3(0, top, 0), 0.025, ROPE)
	g.box(Vector3(-0.45, top + 0.25, -0.75), Vector3(0.45, top + 0.95, -0.45), TIMBER_DARK)
	g.box(Vector3(-0.5, top + 0.6, -0.7), Vector3(0.5, top + 0.8, -0.5), IRON)

static func _steam_crane(g: Geo, h: float) -> void:
	var top := 1.9
	g.column(Vector3(0, top, 0), 0.9, 0.7, IRON, 0.55)
	g.box(Vector3(-0.95, top + 0.9, -1.3), Vector3(0.95, top + 2.8, 0.6), RUST.lightened(0.15))
	g.gable(-1.05, 1.05, -1.4, 0.7, top + 2.8, 0.5, SLATE)
	g.column(Vector3(0, top + 3.0, -1.0), 1.6, 0.14, IRON)
	g.box(Vector3(-0.5, top + 1.3, 0.6), Vector3(0.5, top + 2.2, 0.62), GLASS.darkened(0.3))
	# The lattice jib: two chords and their diagonals.
	var foot := Vector3(0, top + 1.1, 0.5)
	var tip := Vector3(0, top + 8.0, h + 4.0)
	for x in [-0.3, 0.3]:
		g.post(foot + Vector3(x, 0, 0), tip + Vector3(x * 0.4, 0, 0), 0.06, IRON)
	for k in 7:
		var u0 := k / 7.0
		var u1 := (k + 1) / 7.0
		g.post(foot.lerp(tip, u0) + Vector3(-0.28, 0, 0), foot.lerp(tip, u1) + Vector3(0.28, 0, 0), 0.03, IRON)
	g.post(Vector3(0, top + 2.8, -0.4), tip, 0.025, IRON)
	g.post(tip, tip + Vector3(0, -4.5, 0), 0.025, ROPE.darkened(0.4))
	g.box(tip + Vector3(-0.2, -4.9, -0.2), tip + Vector3(0.2, -4.5, 0.2), IRON)

static func _capstan(g: Geo, h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	var z := h - 0.9
	g.column(Vector3(0, top, z), 0.15, 0.45, IRON if t == 2 else TIMBER_DARK)
	g.column(Vector3(0, top + 0.15, z), 0.65, 0.3, IRON if t == 2 else TIMBER, 0.24)
	g.column(Vector3(0, top + 0.8, z), 0.12, 0.38, IRON if t == 2 else TIMBER_DARK)
	for k in 4:
		var a := TAU * k / 4.0 + 0.3
		g.post(Vector3(0, top + 0.6, z), Vector3(cos(a) * 1.0, top + 0.6, z + sin(a) * 1.0), 0.04, TIMBER)

## Cargo on the quay: barrels, crates and sacks (1), or bales and a cask
## stack under a tarpaulin (2).
static func _cargo(g: Geo, _h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + t
	for k in 3:
		var p := Vector3(-0.8 + k * 0.55, top, -0.5 + rng.randf_range(-0.2, 0.2))
		g.column(p, 0.85, 0.27, TIMBER.lightened(0.1), 0.24)
		g.column(p + Vector3(0, 0.2, 0), 0.06, 0.29, IRON)
		g.column(p + Vector3(0, 0.62, 0), 0.06, 0.28, IRON)
	g.box(Vector3(0.2, top, 0.1), Vector3(1.0, top + 0.7, 0.9), PLANK.lightened(0.1))
	g.box(Vector3(0.3, top + 0.7, 0.2), Vector3(0.9, top + 1.2, 0.8), PLANK)
	g.box(Vector3(-1.0, top, 0.3), Vector3(-0.3, top + 0.4, 0.9), CANVAS)
	if t == 2:
		g.box(Vector3(-1.1, top, -1.1), Vector3(-0.1, top + 1.1, -0.2), CANVAS.darkened(0.25))
		g.gable(-1.15, -0.05, -1.15, -0.15, top + 1.1, 0.3, CANVAS.darkened(0.35))

## A lamp at the edge: an oil lantern on a timber post (1), a cast-iron gas
## lamp standard with its lantern (2).
static func _lamp(g: Geo, h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	var x := h - 0.4
	var z := -h + 0.4
	if t == 1:
		g.box(Vector3(x - 0.08, top, z - 0.08), Vector3(x + 0.08, top + 3.2, z + 0.08), TIMBER_DARK)
		g.box(Vector3(x - 0.05, top + 3.0, z), Vector3(x + 0.05, top + 3.1, z + 0.5), TIMBER_DARK)
		g.box(Vector3(x - 0.13, top + 2.6, z + 0.37), Vector3(x + 0.13, top + 2.95, z + 0.63), GLASS)
		g.box(Vector3(x - 0.15, top + 2.95, z + 0.35), Vector3(x + 0.15, top + 3.02, z + 0.65), IRON)
	else:
		g.column(Vector3(x, top, z), 0.5, 0.16, IRON, 0.1)
		g.column(Vector3(x, top + 0.5, z), 3.0, 0.06, IRON, 0.05)
		g.box(Vector3(x - 0.3, top + 3.2, z - 0.03), Vector3(x + 0.3, top + 3.25, z + 0.03), IRON)
		g.column(Vector3(x, top + 3.3, z), 0.55, 0.14, GLASS, 0.22)
		g.column(Vector3(x, top + 3.85, z), 0.2, 0.25, IRON, 0.04)

## A shed at the back of the quay: a timber fish shed with a pantile roof
## (1); a brick store with a slate roof and loading door (2).
static func _shed(g: Geo, h: float, t: int) -> void:
	var top := 1.7 if t == 1 else 1.9
	var w := h - 0.15
	if t == 1:
		g.box(Vector3(-w, top, -w), Vector3(w, top + 2.4, w), TIMBER)
		for k in 7:
			var x := -w + k * (2.0 * w / 6.0)
			g.box(Vector3(x - 0.03, top, w), Vector3(x + 0.03, top + 2.4, w + 0.03), TIMBER_DARK)
		g.box(Vector3(-0.5, top, w), Vector3(0.5, top + 1.9, w + 0.05), TIMBER_DARK)
		g.gable(-w - 0.2, w + 0.2, -w - 0.2, w + 0.2, top + 2.4, 1.1, PANTILE)
	else:
		g.box(Vector3(-w, top, -w), Vector3(w, top + 3.2, w), BRICK)
		g.box(Vector3(-w - 0.02, top + 3.0, -w - 0.02), Vector3(w + 0.02, top + 3.2, w + 0.02), LIMESTONE)
		g.box(Vector3(-0.6, top, w), Vector3(0.6, top + 2.4, w + 0.06), TIMBER_DARK.darkened(0.2))
		g.box(Vector3(-0.7, top + 2.4, w), Vector3(0.7, top + 2.55, w + 0.08), LIMESTONE)
		g.gable(-w - 0.2, w + 0.2, -w - 0.2, w + 0.2, top + 3.2, 1.2, SLATE)

## Steps down the quay's face (+Z) to the water: a timber ladder (1) or
## a flight cut in the stone (2).
static func _steps(g: Geo, h: float, t: int) -> void:
	if t == 1:
		for x in [-0.3, 0.3]:
			g.box(Vector3(x - 0.05, -1.2, h + 0.28), Vector3(x + 0.05, 1.9, h + 0.36), TIMBER_DARK)
		for k in 8:
			g.box(Vector3(-0.3, -1.0 + k * 0.38, h + 0.28), Vector3(0.3, -0.96 + k * 0.38, h + 0.36), TIMBER)
	else:
		for k in 7:
			var y := 1.9 - (k + 1) * 0.42
			g.box(Vector3(-0.9, y, h - 0.6 + 0.3 * k * 0.0), Vector3(0.9, y + 0.42, h + 0.15 + k * 0.32), LIMESTONE.darkened(0.04 * (k % 2)))

## A pile driver over a piece being built: a timber frame, the iron monkey
## and its steam winch.
static func _pile_driver(g: Geo, _h: float) -> void:
	var top := 1.7
	g.box(Vector3(-1.2, top - 0.2, -1.2), Vector3(1.2, top, 1.2), TIMBER_DARK)
	for x in [-0.35, 0.35]:
		g.box(Vector3(x - 0.1, top, -0.1), Vector3(x + 0.1, top + 7.0, 0.1), TIMBER)
	g.box(Vector3(-0.45, top + 7.0, -0.15), Vector3(0.45, top + 7.25, 0.15), TIMBER_DARK)
	g.post(Vector3(0, top + 6.8, -0.1), Vector3(0, top, -1.1), 0.09, TIMBER)
	g.box(Vector3(-0.22, top + 4.0, -0.22), Vector3(0.22, top + 4.8, 0.22), IRON)
	g.box(Vector3(-0.15, top - 3.0, -0.15), Vector3(0.15, top + 2.5, 0.15), TIMBER_WET)
	g.box(Vector3(-0.8, top, 0.4), Vector3(0.2, top + 0.9, 1.1), RUST)
	g.column(Vector3(-0.3, top + 0.9, 0.75), 1.1, 0.12, IRON)

## A red spar buoy marking a breakwater still to be built.
static func _buoy(g: Geo, _h: float) -> void:
	g.column(Vector3(0, -0.6, 0), 1.0, 0.35, RED, 0.3)
	g.column(Vector3(0, 0.4, 0), 1.6, 0.07, RED.darkened(0.2), 0.05)
	g.box(Vector3(-0.15, 2.0, -0.15), Vector3(0.15, 2.3, 0.15), TAR)

## A small sailing lugger moored head to +Z: black tarred hull, a mast and
## its furled brown sail on the yard.
static func _lugger(g: Geo, _h: float) -> void:
	var l := 3.4
	var w := 1.05
	g.box(Vector3(-w * 0.8, -0.35, -l), Vector3(w * 0.8, 0.0, l * 0.8), TAR)
	g.box(Vector3(-w, 0.0, -l * 0.9), Vector3(w, 0.55, l * 0.75), TAR)
	g.obox(Vector3(0, 0.25, l * 0.82), Vector3(w * 0.55, 0.32, 0.5), Basis(Vector3.UP, PI * 0.25), TAR)
	g.box(Vector3(-w + 0.08, 0.55, -l * 0.9), Vector3(w - 0.08, 0.62, l * 0.75), PLANK.darkened(0.25))
	g.box(Vector3(-w * 0.9, 0.35, -l * 0.85), Vector3(w * 0.9, 0.45, l * 0.7), PLANK)
	g.box(Vector3(-w - 0.02, 0.45, -l * 0.9), Vector3(w + 0.02, 0.55, l * 0.75), Color("355e7a"))
	g.column(Vector3(0, 0.5, l * 0.25), 5.2, 0.09, TIMBER, 0.06)
	g.post(Vector3(0, 4.4, l * 0.25 - 1.4), Vector3(0, 5.0, l * 0.25 + 1.2), 0.05, TIMBER_DARK)
	g.post(Vector3(0, 4.55, l * 0.25 - 1.3), Vector3(0, 5.05, l * 0.25 + 1.1), 0.14, Color("8d4a2c"))
	g.column(Vector3(0, 0.5, -l * 0.6), 2.4, 0.06, TIMBER, 0.05)
