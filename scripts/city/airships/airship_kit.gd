extends RefCounted
## Code-built art for the airships and their docks, at true scale (metres):
## a small Mediterranean dirigible of about 32 m, like the early Santos-Dumont
## and Forlanini ships. The envelope wears the hot air balloons' cloth
## (shaders/balloon_canvas.gdshader: gores, panel seams and stitches, patches,
## sun fade, the same palettes as instance uniforms), and the timber, rope and
## iron are painted by the balloons' gear shader (balloon_gear.gdshader, the
## vertex colour as tint), so airships and balloons are one family under the
## world's light. Each piece is one ArrayMesh, a ship a handful of draw calls.
##
## Ship space: the ship faces -z (its nose), +y up, the origin on the
## envelope's axis. The gondola hangs under it; its keel is at GONDOLA_KEEL.
##
##   envelope()   gored canvas, cream and terracotta, with seam lines,
##                a load band and the catenary rigging down to the gondola
##   gondola()    a caique-like hull (white, blue sheer strake, red bottom),
##                deck, cabin with a tiled roof, rails, rudder, outriggers
##   fins()       four spar-framed canvas fins and an elevator
##   propeller()  a three-bladed wooden propeller (spun by the view)
##   frame()      the ribs and stringers of an envelope on the stocks
##   dock()       a timber deck on stilts with a lattice mooring tower,
##                rails, crates, barrels and a windsock

const LENGTH := 32.0
const RADIUS := 4.2
## Where the envelope is fattest, from the nose (share of LENGTH).
const FAT_AT := 0.38
const GONDOLA_LEN := 9.0
const GONDOLA_HALF := 1.25
const GONDOLA_DEPTH := 1.3
## The gondola's deck and keel heights in ship space.
const GONDOLA_DECK := -6.6
const GONDOLA_KEEL := GONDOLA_DECK - GONDOLA_DEPTH
const GONDOLA_Z := -1.5
## Propeller hubs, ship space (mirrored in x).
const PROP_AT := Vector3(2.9, GONDOLA_DECK + 0.4, GONDOLA_Z + GONDOLA_LEN * 0.5 - 1.0)
const PROP_RADIUS := 1.25

const CREAM := Color(0.93, 0.89, 0.79)
const SAND := Color(0.86, 0.80, 0.66)
const TERRACOTTA := Color(0.74, 0.36, 0.24)
const SEAM := Color(0.62, 0.56, 0.46)
const HULL_WHITE := Color(0.92, 0.91, 0.87)
const AEGEAN := Color(0.16, 0.37, 0.62)
const ANTIFOUL := Color(0.58, 0.20, 0.16)
const OAK := Color(0.50, 0.34, 0.20)
const OAK_DARK := Color(0.36, 0.24, 0.14)
const DECK := Color(0.66, 0.52, 0.34)
const TILE := Color(0.70, 0.33, 0.22)
const ROPE := Color(0.42, 0.36, 0.28)
const BRASS := Color(0.74, 0.60, 0.30)
const IRON := Color(0.22, 0.22, 0.23)

static var _cache: Dictionary = {}

## Timber, rope, iron and paint: the balloons' gear shader.
static func material() -> ShaderMaterial:
	if _cache.has("mat"): return _cache.mat
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/balloon_gear.gdshader")
	_cache.mat = m
	return m

## The envelope's cloth: the balloons' canvas shader, gores counted along the
## ship (UV.x), crown at the top and "mouth" at the keel (UV.y).
static func cloth() -> ShaderMaterial:
	if _cache.has("cloth"): return _cache.cloth
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/balloon_canvas.gdshader")
	m.set_shader_parameter(&"gores", float(CLOTH_GORES))
	m.set_shader_parameter(&"panels", 10.0)
	_cache.cloth = m
	return m

## Gores (panels) along the envelope, and the canvas palettes ships take
## (the balloons' muted cloth and a few Mediterranean dyes).
const CLOTH_GORES := 22
const PALETTES: Array = [
	[Color("b5552f"), Color("e6dcc2"), Color("2f4f74")],
	[Color("e6dcc2"), Color("a8442c"), Color("c99a3e")],
	[Color("2f5f86"), Color("e9e1cb"), Color("b5552f")],
	[Color("98793c"), Color("683828"), Color("aca084")],
	[Color("5c2a25"), Color("ac9d7f"), Color("2f383b")],
	[Color("e2d6b8"), Color("4f6f5a"), Color("b0623a")],
]

## The envelope's radius at `t` (0 nose .. 1 tail): a blunt nose, a long
## taper to a fine tail.
static func radius_at(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	var u := t / FAT_AT if t < FAT_AT else (1.0 - t) / (1.0 - FAT_AT)
	var k := 0.55 if t < FAT_AT else 0.85
	return RADIUS * pow(sin(u * PI * 0.5), k)

static func z_at(t: float) -> float:
	return -LENGTH * 0.5 + t * LENGTH

## --- Pieces ------------------------------------------------------------------

## The envelope's cloth (cloth() material): a smooth body of revolution.
static func envelope() -> ArrayMesh:
	if _cache.has("envelope"): return _cache.envelope
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 36
	var rings := 64
	for r in rings + 1:
		var t := float(r) / rings
		for g in around + 1:
			var a := -PI * 0.5 + TAU * g / around      # from the top, round
			# UV.y: 0 on the top (the crown, sun-faded), 1 at the keel.
			var v := absf(wrapf(a + PI * 0.5, -PI, PI)) / PI
			st.set_uv(Vector2(t * CLOTH_GORES, v))
			st.set_color(Color.WHITE)
			var p := _ring(t, a)
			# The normal of a body of revolution, from the profile's slope.
			var dr := (radius_at(t + 0.002) - radius_at(t - 0.002)) / (0.004 * LENGTH)
			var n := Vector3(cos(a), -sin(a), -dr).normalized()
			if t <= 0.0: n = Vector3.FORWARD
			if t >= 1.0: n = Vector3.BACK
			st.set_normal(n)
			st.add_vertex(p)
	for r in rings:
		for g in around:
			var i := r * (around + 1) + g
			var j := i + around + 1
			st.add_index(i); st.add_index(j); st.add_index(i + 1)
			st.add_index(i + 1); st.add_index(j); st.add_index(j + 1)
	var m := st.commit()
	m.surface_set_material(0, cloth())
	_cache.envelope = m
	return m

## The rope and timber on the envelope: the load band, its rigging down to
## the gondola, the nose battens and a pennant (material()).
static func rigging() -> ArrayMesh:
	if _cache.has("rigging"): return _cache.rigging
	var st := _begin()
	# The load band (a rope girdle) and its rigging down to the gondola rails.
	for k in 7:
		var t := 0.22 + k * 0.075
		var z := z_at(t)
		for side: float in [-1.0, 1.0]:
			var a := PI * 0.5 + side * 0.72
			var p := _ring(t, a)
			var rail := Vector3(side * GONDOLA_HALF * 0.9, GONDOLA_DECK + 0.8, clampf(z, GONDOLA_Z - GONDOLA_LEN * 0.45, GONDOLA_Z + GONDOLA_LEN * 0.45))
			_beam(st, p, rail, 0.035, ROPE)
			# Crossed stays.
			var rail2 := rail + Vector3(0, 0, 1.2 * (1 if k % 2 == 0 else -1))
			_beam(st, p, rail2, 0.025, ROPE)
	for side: float in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		for k in 25:
			var t := 0.12 + k * 0.03
			var p := _ring(t, PI * 0.5 + side * 0.72)
			if k > 0: _beam(st, prev, p, 0.05, ROPE)
			prev = p
	# Nose cap and stiffening battens.
	var nose := Vector3(0, 0, -LENGTH * 0.5)
	for g in 8:
		var a := TAU * g / 8
		_beam(st, nose + Vector3(0, 0, 0.05), _ring(0.07, a) * 1.01, 0.06, OAK_DARK)
	# A pennant on a staff on the top.
	var top := _ring(0.5, -PI * 0.5)
	_beam(st, top, top + Vector3(0, 1.6, 0), 0.05, OAK_DARK)
	_tri(st, top + Vector3(0, 1.6, 0), top + Vector3(0, 1.0, 0), top + Vector3(0, 1.3, 1.8), AEGEAN)
	var m := _end(st)
	_cache.rigging = m
	return m

static func fins() -> ArrayMesh:
	if _cache.has("fins"): return _cache.fins
	var st := _begin()
	var t0 := 0.78
	var t1 := 0.97
	for k in 4:
		var a := PI * 0.5 * k + PI * 0.25 * 0.0
		var dir := Vector3(cos(a), sin(a), 0)
		var root0 := _ring(t0, a)
		var root1 := _ring(t1, a) + dir * 0.1
		var tip0 := root0 + dir * 3.0 + Vector3(0, 0, 1.6)
		var tip1 := Vector3(0, 0, z_at(t1) + 0.6) + dir * (radius_at(t1) + 3.0)
		# Canvas in stripes between spars.
		var n := 4
		for s in n:
			var u0 := float(s) / n
			var u1 := float(s + 1) / n
			var c := CREAM if s % 2 == 0 else TERRACOTTA
			_quad(st, root0.lerp(root1, u0), tip0.lerp(tip1, u0), tip0.lerp(tip1, u1), root0.lerp(root1, u1), c)
			_beam(st, root0.lerp(root1, u0), tip0.lerp(tip1, u0), 0.06, OAK_DARK)
		_beam(st, root1, tip1, 0.06, OAK_DARK)
		_beam(st, tip0, tip1, 0.07, OAK_DARK)
	var m := _end(st)
	_cache.fins = m
	return m

static func gondola() -> ArrayMesh:
	if _cache.has("gondola"): return _cache.gondola
	var st := _begin()
	var n := 18
	var arc := 10
	var secs: Array = []
	for i in n + 1:
		var u := float(i) / n
		var z := GONDOLA_Z - GONDOLA_LEN * 0.5 + u * GONDOLA_LEN
		# A caique: full in the middle, fine at the bow, a little transom aft.
		var w := GONDOLA_HALF * pow(sin(clampf(u * 1.06, 0.0, 1.0) * PI), 0.55)
		w = maxf(w, 0.08 if u < 0.5 else 0.35)
		var sheer := 0.25 * pow(abs(u - 0.5) * 2.0, 2.0)
		var row: Array = []
		for j in arc + 1:
			var a := PI * float(j) / arc
			row.append(Vector3(w * cos(a), GONDOLA_DECK + sheer - GONDOLA_DEPTH * sin(a) * (0.7 + 0.3 * w / GONDOLA_HALF), z))
		secs.append(row)
	for i in n:
		for j in arc:
			# Red bottom, white topsides, a blue sheer strake.
			var mid := absf(float(j) / arc - 0.5) * 2.0
			var c := ANTIFOUL if mid < 0.35 else (HULL_WHITE if mid < 0.8 else AEGEAN)
			if i % 3 == 0 and mid >= 0.35 and mid < 0.8: c = c.darkened(0.05)
			_quad(st, secs[i][j], secs[i + 1][j], secs[i + 1][j + 1], secs[i][j + 1], c)
	# Deck planks.
	for i in n:
		var l0: Vector3 = secs[i][arc]
		var r0: Vector3 = secs[i][0]
		var l1: Vector3 = secs[i + 1][arc]
		var r1: Vector3 = secs[i + 1][0]
		_quad(st, l0, l1, r1, r0, DECK if i % 2 == 0 else DECK.darkened(0.08))
	# Gunwale rails on stanchions.
	for side: int in [0, arc]:
		for i in n:
			var a: Vector3 = secs[i][side]
			var b: Vector3 = secs[i + 1][side]
			_beam(st, a + Vector3.UP * 0.9, b + Vector3.UP * 0.9, 0.05, OAK)
			if i % 2 == 0: _beam(st, a, a + Vector3.UP * 0.9, 0.04, OAK)
	# The cabin: whitewashed, blue door and shutters, a terracotta roof.
	var c0 := Vector3(-0.9, GONDOLA_DECK, GONDOLA_Z - 2.2)
	var c1 := Vector3(0.9, GONDOLA_DECK + 1.75, GONDOLA_Z + 1.2)
	_box(st, c0, c1, HULL_WHITE)
	_box(st, Vector3(-0.35, GONDOLA_DECK, c1.z), Vector3(0.35, GONDOLA_DECK + 1.5, c1.z + 0.03), AEGEAN)
	for z: float in [GONDOLA_Z - 1.6, GONDOLA_Z - 0.3]:
		for x: float in [-0.92, 0.92]:
			_box(st, Vector3(x - 0.02, GONDOLA_DECK + 0.8, z), Vector3(x + 0.02, GONDOLA_DECK + 1.35, z + 0.7), AEGEAN)
	var ridge := GONDOLA_DECK + 2.35
	_quad(st, Vector3(-1.1, c1.y, c0.z - 0.2), Vector3(0, ridge, c0.z - 0.2), Vector3(0, ridge, c1.z + 0.2), Vector3(-1.1, c1.y, c1.z + 0.2), TILE)
	_quad(st, Vector3(1.1, c1.y, c0.z - 0.2), Vector3(1.1, c1.y, c1.z + 0.2), Vector3(0, ridge, c1.z + 0.2), Vector3(0, ridge, c0.z - 0.2), TILE)
	for z: float in [c0.z - 0.2, c1.z + 0.2]:
		_tri(st, Vector3(-1.1, c1.y, z), Vector3(1.1, c1.y, z), Vector3(0, ridge, z), HULL_WHITE)
	# Tile courses.
	for k in 6:
		var f := float(k) / 6
		for side: float in [-1.0, 1.0]:
			var p := Vector3(side * 1.1 * (1.0 - f), c1.y + (ridge - c1.y) * f, 0)
			_beam(st, Vector3(p.x, p.y + 0.03, c0.z - 0.2), Vector3(p.x, p.y + 0.03, c1.z + 0.2), 0.04, TILE.darkened(0.15))
	# Rudder aft, on its post.
	var stern := GONDOLA_Z + GONDOLA_LEN * 0.5
	_beam(st, Vector3(0, GONDOLA_KEEL + 0.2, stern), Vector3(0, GONDOLA_DECK + 1.6, stern), 0.07, OAK_DARK)
	_quad(st, Vector3(0, GONDOLA_KEEL + 0.3, stern), Vector3(0, GONDOLA_DECK + 1.5, stern), Vector3(0, GONDOLA_DECK + 1.3, stern + 1.3), Vector3(0, GONDOLA_KEEL + 0.6, stern + 1.1), AEGEAN)
	# Outriggers to the two engine pods, braced to the deck.
	for side: float in [-1.0, 1.0]:
		var hub := Vector3(PROP_AT.x * side, PROP_AT.y, PROP_AT.z)
		var root := Vector3(side * GONDOLA_HALF * 0.8, GONDOLA_DECK + 0.2, hub.z)
		_beam(st, root, hub, 0.09, OAK_DARK)
		_beam(st, root + Vector3(0, 0, -1.2), hub, 0.06, OAK_DARK)
		_beam(st, root + Vector3(0, -0.8, 0), hub, 0.06, OAK_DARK)
		_box(st, hub + Vector3(-0.3, -0.3, -1.3), hub + Vector3(0.3, 0.3, -0.1), IRON)
	# A coil of rope, a barrel and a lantern on deck.
	_cyl(st, Vector3(0, GONDOLA_DECK, GONDOLA_Z - 3.4), 0.35, 0.5, OAK, 10)
	_cyl(st, Vector3(0.5, GONDOLA_DECK, GONDOLA_Z + 2.6), 0.32, 0.25, ROPE, 10)
	_beam(st, Vector3(0, GONDOLA_DECK, GONDOLA_Z - GONDOLA_LEN * 0.5 + 0.3), Vector3(0, GONDOLA_DECK + 1.2, GONDOLA_Z - GONDOLA_LEN * 0.5 - 0.6), 0.06, OAK_DARK)
	_box(st, Vector3(-0.12, GONDOLA_DECK + 1.05, GONDOLA_Z - GONDOLA_LEN * 0.5 - 0.7), Vector3(0.12, GONDOLA_DECK + 1.35, GONDOLA_Z - GONDOLA_LEN * 0.5 - 0.46), BRASS)
	var m := _end(st)
	_cache.gondola = m
	return m

static func propeller() -> ArrayMesh:
	if _cache.has("prop"): return _cache.prop
	var st := _begin()
	_cyl(st, Vector3(0, 0, -0.12), 0.14, 0.3, BRASS, 8, Vector3.BACK)
	for k in 3:
		var a := TAU * k / 3
		var d := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		var root := d * 0.12
		var tip := d * PROP_RADIUS
		var w0 := 0.11
		var w1 := 0.07
		# A little twist: the blade's chord leans back toward the tip.
		_quad(st, root - side * w0, tip - side * w1 + Vector3(0, 0, 0.05), tip + side * w1 - Vector3(0, 0, 0.05), root + side * w0, OAK if k != 0 else OAK.darkened(0.1))
		_quad(st, tip - side * w1, tip + side * w1, tip + side * w1 + d * 0.06, tip - side * w1 + d * 0.06, BRASS)
	var m := _end(st)
	_cache.prop = m
	return m

## The ribs and stringers of an envelope being built, `share` of them up (0..1).
static func frame(share: float) -> ArrayMesh:
	var key := "frame%d" % int(clampf(share, 0.0, 1.0) * 10.0)
	if _cache.has(key): return _cache[key]
	var st := _begin()
	var ribs := 12
	var up := int(ceil(clampf(share, 0.0, 1.0) * ribs))
	for r in up:
		var t := 0.04 + r * (0.92 / (ribs - 1))
		var prev := Vector3.ZERO
		for g in 17:
			var p := _ring(t, TAU * g / 16)
			if g > 0: _beam(st, prev, p, 0.09, OAK)
			prev = p
	# Keel and stringers along what's up so far.
	var last := 0.04 + maxi(up - 1, 0) * (0.92 / (ribs - 1))
	for g in 8:
		var a := TAU * g / 8
		var prev := Vector3.ZERO
		var steps := maxi(int(last * 20.0), 1)
		for k in steps + 1:
			var p := _ring(0.04 + (last - 0.04) * k / steps, a)
			if k > 0: _beam(st, prev, p, 0.07 if g != 2 else 0.14, OAK_DARK)
			prev = p
	var m := _end(st)
	_cache[key] = m
	return m

## The dock for a `size` (metres, x by z) footprint: a deck at `deck_y` over
## ground that falls to `low_y` (dock space: origin at the footprint's centre
## on the deck level's datum, y = 0 the deck), and a mooring tower `tower_h`
## high to the moored gondola's keel.
static func dock(size: Vector2, drop: float, tower_h: float) -> ArrayMesh:
	var key := "dock_%d_%d_%d_%d" % [int(size.x), int(size.y), int(drop * 10.0), int(tower_h * 10.0)]
	if _cache.has(key): return _cache[key]
	var st := _begin()
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	# Deck planks, running across, on joists.
	var planks := int(size.y / 0.5)
	for k in planks:
		var z0 := -hz + k * size.y / planks
		var z1 := z0 + size.y / planks - 0.03
		var c := DECK if k % 3 != 0 else DECK.darkened(0.07)
		_box(st, Vector3(-hx, -0.12, z0), Vector3(hx, 0.0, z1), c)
	for x: float in [-hx + 0.2, -hx * 0.33, hx * 0.33, hx - 0.2]:
		_box(st, Vector3(x - 0.12, -0.42, -hz), Vector3(x + 0.12, -0.12, hz), OAK_DARK)
	# Stilts down to the ground, X-braced.
	var legs: Array = []
	for x: float in [-hx + 0.3, 0.0, hx - 0.3]:
		for z: float in [-hz + 0.3, 0.0, hz - 0.3]:
			legs.append(Vector3(x, 0, z))
	for p: Vector3 in legs:
		_beam(st, p + Vector3(0, -0.4, 0), p + Vector3(0, -0.4 - drop, 0), 0.14, OAK_DARK)
	for x: float in [-hx + 0.3, hx - 0.3]:
		_beam(st, Vector3(x, -0.5, -hz + 0.3), Vector3(x, -0.4 - drop * 0.8, hz - 0.3), 0.06, OAK_DARK)
		_beam(st, Vector3(x, -0.5, hz - 0.3), Vector3(x, -0.4 - drop * 0.8, -hz + 0.3), 0.06, OAK_DARK)
	# Rails round three sides; the fourth is open for the steps.
	for side in [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)]]:
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		_beam(st, a + Vector3.UP * 1.05, b + Vector3.UP * 1.05, 0.05, OAK)
		_beam(st, a + Vector3.UP * 0.55, b + Vector3.UP * 0.55, 0.035, OAK)
		var posts := int(a.distance_to(b) / 1.5)
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts)
			_beam(st, p, p + Vector3.UP * 1.05, 0.05, OAK)
	# Steps down at the open (+z) side.
	for k in 5:
		var y := -0.25 - k * 0.35
		var z := hz + 0.3 + k * 0.32
		_box(st, Vector3(-0.8, y - 0.06, z), Vector3(0.8, y, z + 0.3), DECK)
	# The mooring tower: four legs leaning in, X-bracing every 1.8 m, a
	# railed platform and an iron mooring cup at the top.
	var base := 1.6
	var topw := 0.55
	var h := tower_h
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c: Vector2 in corners:
		_beam(st, Vector3(c.x * base, 0, c.y * base), Vector3(c.x * topw, h, c.y * topw), 0.12, OAK_DARK)
	var bays := maxi(int(h / 1.8), 2)
	for b in bays:
		var y0 := h * b / bays
		var y1 := h * (b + 1) / bays
		var w0 := lerpf(base, topw, float(b) / bays)
		var w1 := lerpf(base, topw, float(b + 1) / bays)
		for k in 4:
			var ca: Vector2 = corners[k]
			var cb: Vector2 = corners[(k + 1) % 4]
			_beam(st, Vector3(ca.x * w0, y0, ca.y * w0), Vector3(cb.x * w1, y1, cb.y * w1), 0.05, OAK)
			_beam(st, Vector3(cb.x * w0, y0, cb.y * w0), Vector3(ca.x * w1, y1, ca.y * w1), 0.05, OAK)
			_beam(st, Vector3(ca.x * w1, y1, ca.y * w1), Vector3(cb.x * w1, y1, cb.y * w1), 0.06, OAK_DARK)
	_box(st, Vector3(-topw - 0.4, h - 0.1, -topw - 0.4), Vector3(topw + 0.4, h, topw + 0.4), DECK)
	_cyl(st, Vector3(0, h, 0), 0.45, 0.35, IRON, 10)
	# A ladder up one face.
	_beam(st, Vector3(-0.3, 0, base + 0.05), Vector3(-0.3, h, topw + 0.05), 0.04, OAK)
	_beam(st, Vector3(0.3, 0, base + 0.05), Vector3(0.3, h, topw + 0.05), 0.04, OAK)
	for k in int(h / 0.4):
		var f := k * 0.4 / h
		var z := lerpf(base, topw, f) + 0.05
		_beam(st, Vector3(-0.3, k * 0.4, z), Vector3(0.3, k * 0.4, z), 0.03, OAK)
	# Crates, barrels and a coil of hawser.
	_box(st, Vector3(-hx + 0.4, 0, -hz + 0.4), Vector3(-hx + 1.3, 0.9, -hz + 1.3), OAK)
	_box(st, Vector3(-hx + 0.5, 0.9, -hz + 0.5), Vector3(-hx + 1.2, 1.5, -hz + 1.2), OAK.lightened(0.1))
	_box(st, Vector3(-hx + 1.4, 0, -hz + 0.4), Vector3(-hx + 2.2, 0.7, -hz + 1.1), OAK.darkened(0.1))
	for p: Vector3 in [Vector3(hx - 0.8, 0, -hz + 0.8), Vector3(hx - 1.7, 0, -hz + 0.7), Vector3(hx - 0.8, 0, -hz + 1.7)]:
		_cyl(st, p, 0.38, 0.95, OAK, 10)
		_cyl(st, p + Vector3(0, 0.2, 0), 0.4, 0.06, IRON, 10)
		_cyl(st, p + Vector3(0, 0.7, 0), 0.4, 0.06, IRON, 10)
	_cyl(st, Vector3(hx - 1.0, 0, hz - 1.0), 0.6, 0.25, ROPE, 12)
	# A windsock on a pole at a corner.
	var pole := Vector3(-hx + 0.3, 0, hz - 0.3)
	_beam(st, pole, pole + Vector3(0, 5.5, 0), 0.06, OAK_DARK)
	_cone(st, pole + Vector3(0, 5.3, 0), 0.35, 0.12, 1.8, TERRACOTTA, Vector3(1, -0.15, 0.3).normalized())
	var m := _end(st)
	_cache[key] = m
	return m

## --- Mesh helpers ----------------------------------------------------------------

static func _ring(t: float, a: float) -> Vector3:
	var r := radius_at(t)
	return Vector3(r * cos(a), -r * sin(a), z_at(t))

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	# The gear shader takes the colour as linear tint, its alpha the burner
	# light it catches (none here); UV (-1, -1) is "not wicker".
	var lin := col.srgb_to_linear()
	lin.a = 0.0
	st.set_color(lin)
	st.set_uv(Vector2(-1, -1))
	st.set_smooth_group(0xFFFFFFFF)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

## A square-section timber or rope from `a` to `b`, `w` thick.
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := b - a
	if d.length() < 0.001: return
	var f := d.normalized()
	var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
	var s := f.cross(up).normalized() * w * 0.5
	var u := s.cross(f).normalized() * w * 0.5
	var ca := [a + s + u, a - s + u, a - s - u, a + s - u]
	var cb := [b + s + u, b - s + u, b - s - u, b + s - u]
	for k in 4:
		_quad(st, ca[k], cb[k], cb[(k + 1) % 4], ca[(k + 1) % 4], col)

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	_quad(st, p[4], p[5], p[6], p[7], col)
	_quad(st, p[0], p[3], p[2], p[1], col.darkened(0.2))
	_quad(st, p[0], p[1], p[5], p[4], col.darkened(0.05))
	_quad(st, p[2], p[3], p[7], p[6], col.darkened(0.05))
	_quad(st, p[1], p[2], p[6], p[5], col.darkened(0.1))
	_quad(st, p[3], p[0], p[4], p[7], col.darkened(0.1))

## An upright cylinder (or along `axis`) standing on `at`.
static func _cyl(st: SurfaceTool, at: Vector3, r: float, h: float, col: Color, sides := 10, axis := Vector3.UP) -> void:
	var f := axis.normalized()
	var side := f.cross(Vector3.FORWARD if absf(f.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(f).normalized()
	var top := at + f * h
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := (side * cos(a0) + up * sin(a0)) * r
		var d1 := (side * cos(a1) + up * sin(a1)) * r
		_quad(st, at + d0, top + d0, top + d1, at + d1, col)
		_tri(st, top, top + d1, top + d0, col.lightened(0.05))
		_tri(st, at, at + d0, at + d1, col.darkened(0.2))

static func _cone(st: SurfaceTool, at: Vector3, r0: float, r1: float, length: float, col: Color, axis: Vector3) -> void:
	var f := axis.normalized()
	var side := f.cross(Vector3.UP).normalized()
	var up := side.cross(f).normalized()
	var end := at + f * length
	for k in 8:
		var a0 := TAU * k / 8
		var a1 := TAU * (k + 1) / 8
		var c := col if (k % 2 == 0) else CREAM
		_quad(st, at + (side * cos(a0) + up * sin(a0)) * r0, end + (side * cos(a0) + up * sin(a0)) * r1,
			end + (side * cos(a1) + up * sin(a1)) * r1, at + (side * cos(a1) + up * sin(a1)) * r0, c)
