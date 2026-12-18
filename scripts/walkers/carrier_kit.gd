extends RefCounted
## Code-built art for the army's troop-carrier airship, at true scale (metres).
##
## The idea is the twin-hulled sky-ship of a fantasy painting (two hulls and a
## bridge between them), rebuilt from parts the years 1898-1910 really had:
## two rigid hulls in the manner of Zeppelin's LZ 1-LZ 4 (a long cylinder of
## doped linen over aluminium rings, a blunt nose, a keel girder under each),
## joined by three riveted Warren-truss bridges like a railway viaduct's;
## under each hull two boat-shaped cars (Zeppelin's first cars were boats,
## built to set down on the Bodensee), engines driving two-bladed propellers
## on outrigger brackets, and the multiplane box rudders of LZ 3. Slung under
## the bridges is the troop deck: planked, railed, with a canvas dodger, a
## small navigating bridge forward, two Maxim guns on pedestal mounts and rope
## ladders down each side. Its dress is the army's: grey-buff doped linen,
## dark grey cars with a red boot-top, the town's colours on the ensigns.
##
## It draws with the airships' own materials (the balloons' canvas shader for
## the hulls, the gear shader for steel, timber and rope), so it is one family
## with the town's packets and mail ships under the world's light.
##
## Ship space: -z the nose, +y up, origin on the centreline at the hulls'
## axis height. The deck's floor is at DECK_Y; the lowest thing is LOWEST.

const Kit = preload("res://scripts/city/airships/airship_kit.gd")

const HULL_LEN := 64.0
const HULL_R := 5.6
const HULL_X := 9.5                ## each hull's axis off the centreline
const KEEL_Y := -HULL_R - 0.5      ## the keel girders' top chord
const BRIDGE_Z := [-13.0, 0.0, 13.0]
const DECK_Y := -10.2              ## the troop deck's floor
const DECK_HALF := Vector2(5.6, 11.0)   ## half its width (x) and length (z)
const CAR_Z := [-17.0, 17.0]
const CAR_LEN := 8.0
const CAR_KEEL := -10.0
const LOWEST := -10.6              ## the deck's underside, the lowest point
const PROP_R := 1.6
## Where the props turn (each hull has two, on brackets off the keel), x>0 side;
## mirror for the port hull.
const PROPS := [Vector3(HULL_X + 4.2, KEEL_Y - 0.4, -17.0), Vector3(HULL_X + 4.2, KEEL_Y - 0.4, 17.0),
	Vector3(-HULL_X - 4.2, KEEL_Y - 0.4, -17.0), Vector3(-HULL_X - 4.2, KEEL_Y - 0.4, 17.0)]
## The ladders' feet on the deck (each side, amidships), x sign = side.
const LADDER_X := DECK_HALF.x + 0.4

## The army's dress.
const CLOTH := [Color("bdb193"), Color("c0b597"), Color("9d927a")]
const STEEL := Color(0.30, 0.31, 0.31)
const GIRDER := Color(0.42, 0.42, 0.40)
const CAR := Color(0.27, 0.29, 0.30)
const BOOT := Color("7a2a20")
const KHAKI := Color(0.62, 0.56, 0.42)
const DECK := Color(0.60, 0.48, 0.32)
const RAIL := Color(0.36, 0.30, 0.22)
const ROPE := Color(0.46, 0.39, 0.29)
const BRASS := Color(0.72, 0.58, 0.30)
const FLAG := [Color(0.2, 0.23, 0.36), Color(0.88, 0.85, 0.76)]
const FIN := [Color("b9b5a1"), Color("7a2a20")]

static var _cache: Dictionary = {}

## The hull's radius at t (0 nose .. 1 tail): a blunt round nose, a long
## parallel body like a Zeppelin's, a tapered stern.
static func radius_at(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	if t < 0.12: return HULL_R * sqrt(1.0 - pow(1.0 - t / 0.12, 2.0))
	if t < 0.72: return HULL_R
	var u := (t - 0.72) / 0.28
	return HULL_R * maxf(sqrt(1.0 - u * u * 0.94), 0.0)

static func _ring(t: float, a: float, x: float) -> Vector3:
	var r := radius_at(t)
	return Vector3(x + r * cos(a), -r * sin(a), -HULL_LEN * 0.5 + t * HULL_LEN)

## One hull's doped linen (the canvas shader), on the starboard (x>0) side;
## draw it twice, the second mirrored.
static func hull() -> ArrayMesh:
	if _cache.has("hull"): return _cache.hull
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 32
	var rings := 70
	for r in rings + 1:
		var t := float(r) / rings
		for g in around + 1:
			var a := -PI * 0.5 + TAU * g / around
			var v := absf(wrapf(a + PI * 0.5, -PI, PI)) / PI
			st.set_uv(Vector2(t * 15.0, v))
			st.set_color(Color.WHITE)
			var dr := (radius_at(t + 0.002) - radius_at(t - 0.002)) / (0.004 * HULL_LEN)
			var n := Vector3(cos(a), -sin(a), -dr).normalized()
			if t <= 0.0: n = Vector3.FORWARD
			if t >= 1.0: n = Vector3.BACK
			st.set_normal(n)
			st.add_vertex(_ring(t, a, 0.0))
	for r in rings:
		for g in around:
			var i := r * (around + 1) + g
			var j := i + around + 1
			st.add_index(i); st.add_index(j); st.add_index(i + 1)
			st.add_index(i + 1); st.add_index(j); st.add_index(j + 1)
	var m := st.commit()
	m.surface_set_material(0, cloth())
	_cache.hull = m
	return m

## The hulls' linen: the balloons' canvas, in long panels between the rings
## (a rigid hull's cover is laced on in big sheets, not sewn in gores).
static func cloth() -> ShaderMaterial:
	if _cache.has("cloth"): return _cache.cloth
	var m: ShaderMaterial = Kit.cloth().duplicate()
	m.set_shader_parameter(&"gores", 18.0)
	m.set_shader_parameter(&"panels", 5.0)
	_cache.cloth = m
	return m

## Everything that isn't linen: the keel girders, the three bridges, the
## cars, the rudders, the troop deck and its fittings, in one mesh.
static func frame() -> ArrayMesh:
	if _cache.has("frame"): return _cache.frame
	var st := Kit._begin()
	for sx: float in [-1.0, 1.0]:
		_keel(st, sx)
		_rudders(st, sx)
		for z: float in CAR_Z: _car(st, sx, z)
		_hull_bands(st, sx)
	for z: float in BRIDGE_Z: _bridge(st, z)
	_deck(st)
	# The mooring yoke between the noses: a braced spar with the cone the
	# mast's head takes, on the centreline.
	var nz := -HULL_LEN * 0.5 + 0.6
	Kit._beam(st, Vector3(-HULL_X, 0, nz), Vector3(HULL_X, 0, nz), 0.35, GIRDER)
	for sx: float in [-1.0, 1.0]:
		Kit._beam(st, Vector3(sx * HULL_X, -1.0, nz + 3.0), Vector3(0, 0, nz), 0.18, GIRDER)
		Kit._beam(st, Vector3(sx * HULL_X, 1.0, nz + 3.0), Vector3(0, 0, nz), 0.18, GIRDER)
	Kit._cyl(st, Vector3(0, 0, nz), 0.5, 1.2, STEEL, 10, Vector3.FORWARD)
	var m := Kit._end(st)
	_cache.frame = m
	return m

## The ring bands showing through the linen, a little proud of it, and the
## nose cap: the rigid hull's aluminium rings.
static func _hull_bands(st: SurfaceTool, sx: float) -> void:
	var x := HULL_X * sx
	for k in 15:
		var t := 0.06 + k * 0.064
		var prev := Vector3.ZERO
		for g in 25:
			var p := _ring(t, TAU * g / 24.0, 0.0) * Vector3(1.012, 1.012, 1.0) + Vector3(x, 0, 0)
			if g > 0: Kit._beam(st, prev, p, 0.05, Color(0.66, 0.63, 0.55))
			prev = p
	var nose := Vector3(x, 0, -HULL_LEN * 0.5 - 0.05)
	for g in 8:
		Kit._beam(st, nose, _ring(0.05, TAU * g / 8.0, 0.0) * 1.01 + Vector3(x, 0, 0), 0.1, STEEL)

## A triangular keel girder under the hull from nose to tail, with struts up
## into the rings.
static func _keel(st: SurfaceTool, sx: float) -> void:
	var x := HULL_X * sx
	var z0 := -HULL_LEN * 0.36
	var z1 := HULL_LEN * 0.3
	var w := 1.0
	var d := 1.3
	var tl := Vector3(x - w, KEEL_Y, 0)
	var tr := Vector3(x + w, KEEL_Y, 0)
	var bot := Vector3(x, KEEL_Y - d, 0)
	var bays := 24
	for k in bays + 1:
		var z := lerpf(z0, z1, float(k) / bays)
		var zn := lerpf(z0, z1, float(k + 1) / bays)
		var a := tl + Vector3(0, 0, z)
		var b := tr + Vector3(0, 0, z)
		var c := bot + Vector3(0, 0, z)
		Kit._beam(st, a, b, 0.07, GIRDER)
		Kit._beam(st, b, c, 0.07, GIRDER)
		Kit._beam(st, c, a, 0.07, GIRDER)
		if k < bays:
			Kit._beam(st, a, tl + Vector3(0, 0, zn), 0.12, GIRDER)
			Kit._beam(st, b, tr + Vector3(0, 0, zn), 0.12, GIRDER)
			Kit._beam(st, c, bot + Vector3(0, 0, zn), 0.14, GIRDER)
			# Diagonals, alternating.
			var flip := 1.0 if k % 2 == 0 else -1.0
			Kit._beam(st, a if flip > 0 else b, bot + Vector3(0, 0, zn), 0.05, GIRDER)
			# Struts up into the hull's ring.
			if k % 3 == 0:
				Kit._beam(st, a, Vector3(x - HULL_R * 0.55, -HULL_R * 0.8, z), 0.06, GIRDER)
				Kit._beam(st, b, Vector3(x + HULL_R * 0.55, -HULL_R * 0.8, z), 0.06, GIRDER)

## A Warren-truss bridge from keel to keel at z, and the steel hangers that
## carry the troop deck from it.
static func _bridge(st: SurfaceTool, z: float) -> void:
	var x0 := -HULL_X
	var x1 := HULL_X
	var top := KEEL_Y + 0.1
	var bot := KEEL_Y - 1.9
	var n := 10
	for side: float in [-0.7, 0.7]:
		var zz := z + side
		Kit._beam(st, Vector3(x0, top, zz), Vector3(x1, top, zz), 0.2, GIRDER)
		Kit._beam(st, Vector3(x0 + 1.0, bot, zz), Vector3(x1 - 1.0, bot, zz), 0.22, GIRDER)
		for k in n:
			var xa := lerpf(x0 + 1.0, x1 - 1.0, float(k) / n)
			var xb := lerpf(x0 + 1.0, x1 - 1.0, float(k + 1) / n)
			if k % 2 == 0: Kit._beam(st, Vector3(xa, bot, zz), Vector3((xa + xb) * 0.5, top, zz), 0.1, GIRDER)
			else: Kit._beam(st, Vector3((xa + xb) * 0.5 - (xb - xa), top, zz), Vector3(xa, bot, zz), 0.1, GIRDER)
			Kit._beam(st, Vector3((xa + xb) * 0.5, top, zz), Vector3(xb, bot, zz), 0.1, GIRDER)
		# Rivet plates at the ends.
		for ex: float in [x0 + 0.6, x1 - 0.6]:
			Kit._box(st, Vector3(ex - 0.5, bot - 0.1, zz - 0.06), Vector3(ex + 0.5, top + 0.1, zz + 0.06), STEEL)
	# Cross ties between the two faces.
	for k in n + 1:
		var x := lerpf(x0 + 1.0, x1 - 1.0, float(k) / n)
		Kit._beam(st, Vector3(x, bot, z - 0.7), Vector3(x, bot, z + 0.7), 0.06, GIRDER)
	# Hangers down to the deck's beams.
	for hx: float in [-DECK_HALF.x + 0.3, -DECK_HALF.x * 0.35, DECK_HALF.x * 0.35, DECK_HALF.x - 0.3]:
		for side: float in [-0.7, 0.7]:
			Kit._beam(st, Vector3(hx, bot, z + side), Vector3(hx, DECK_Y + 1.1, z + side), 0.07, STEEL)

## A boat-shaped car under the hull: a dark grey hull with a red boot-top,
## a canvas-hooded engine, windows forward, struts up to the keel, and the
## propeller brackets.
static func _car(st: SurfaceTool, sx: float, z: float) -> void:
	var x := HULL_X * sx
	var n := 10
	var arc := 8
	var half := 1.15
	var depth := 1.3
	var secs: Array = []
	for i in n + 1:
		var u := float(i) / n
		var zz := z - CAR_LEN * 0.5 + u * CAR_LEN
		var w := half * pow(sin(clampf(u * 1.04, 0.0, 1.0) * PI), 0.5)
		w = maxf(w, 0.08 if u < 0.5 else 0.3)
		var row: Array = []
		for j in arc + 1:
			var a := PI * float(j) / arc
			row.append(Vector3(x + w * cos(a), CAR_KEEL + depth - depth * sin(a), zz))
		secs.append(row)
	for i in n:
		for j in arc:
			var mid := absf(float(j) / arc - 0.5) * 2.0
			var c := BOOT if mid < 0.4 else (CAR if mid < 0.85 else Color(0.82, 0.78, 0.66))
			Kit._quad(st, secs[i][j], secs[i + 1][j], secs[i + 1][j + 1], secs[i][j + 1], c)
	for i in n:
		Kit._quad(st, secs[i][arc], secs[i + 1][arc], secs[i + 1][0], secs[i][0], DECK.darkened(0.1))
	var gun := CAR_KEEL + depth
	# The cabin forward: windows; the engine aft under a canvas hood.
	Kit._box(st, Vector3(x - 0.8, gun, z - 2.8), Vector3(x + 0.8, gun + 1.5, z - 0.6), CAR.lightened(0.1))
	for k in 3:
		var wz := z - 2.6 + k * 0.7
		for ex: float in [x - 0.82, x + 0.82]:
			Kit._box(st, Vector3(ex - 0.03, gun + 0.8, wz), Vector3(ex + 0.03, gun + 1.3, wz + 0.5), Color(0.55, 0.62, 0.62))
	Kit._box(st, Vector3(x - 0.75, gun, z - 0.3), Vector3(x + 0.75, gun + 1.1, z + 2.6), KHAKI)
	Kit._box(st, Vector3(x - 0.5, gun + 1.1, z + 0.6), Vector3(x + 0.5, gun + 1.5, z + 1.6), STEEL)
	Kit._beam(st, Vector3(x + 0.3 * sx, gun + 1.0, z + 2.2), Vector3(x + 0.6 * sx, gun + 2.2, z + 2.9), 0.12, STEEL)
	# Struts up to the keel girder.
	for dz: float in [-3.0, 0.0, 3.0]:
		for dx: float in [-0.8, 0.8]:
			Kit._beam(st, Vector3(x + dx, gun + 0.3, z + dz), Vector3(x + dx * 0.6, KEEL_Y - 1.3, z + dz * 0.8), 0.06, STEEL)
	# Outrigger brackets to the propeller shafts, braced, both sides of the car.
	for side: float in [-1.0, 1.0]:
		var hub := Vector3(x + side * 4.2, KEEL_Y - 0.4, z)
		var root := Vector3(x + side * 0.9, KEEL_Y - 1.2, z)
		Kit._beam(st, root, hub, 0.1, STEEL)
		Kit._beam(st, root + Vector3(0, 0, -1.4), hub, 0.06, STEEL)
		Kit._beam(st, root + Vector3(0, 0, 1.4), hub, 0.06, STEEL)
		Kit._beam(st, Vector3(x + side * 0.6, gun + 1.0, z), hub, 0.05, STEEL)
		Kit._cyl(st, hub + Vector3(0, 0, -0.6), 0.2, 0.55, BRASS, 8, Vector3.BACK)
	# A brass lamp at the bow.
	Kit._box(st, Vector3(x - 0.12, gun + 0.2, z - CAR_LEN * 0.5 - 0.1), Vector3(x + 0.12, gun + 0.5, z - CAR_LEN * 0.5 + 0.15), BRASS)

## LZ 3's box rudders: cruciform fins, and between the horizontal ones a
## cell of parallel planes, each hull's own.
static func _rudders(st: SurfaceTool, sx: float) -> void:
	var x := HULL_X * sx
	var t0 := 0.8
	var t1 := 0.97
	for k in 4:
		var a := PI * 0.5 * k
		var dir := Vector3(cos(a), sin(a), 0)
		var root0 := _ring(t0, a, 0.0) + Vector3(x, 0, 0)
		var root1 := _ring(t1, a, 0.0) + Vector3(x, 0, 0)
		var tip0 := root0 + dir * 3.2 + Vector3(0, 0, 2.5)
		var tip1 := root1 + dir * 2.4 + Vector3(0, 0, 0.8)
		for s in 4:
			var u0 := float(s) / 4
			var u1 := float(s + 1) / 4
			Kit._quad(st, root0.lerp(root1, u0), tip0.lerp(tip1, u0), tip0.lerp(tip1, u1), root0.lerp(root1, u1), FIN[s % 2])
		Kit._beam(st, root1, tip1, 0.08, STEEL)
		Kit._beam(st, tip0, tip1, 0.08, STEEL)
		Kit._beam(st, root0, tip0, 0.06, STEEL)
	# The box cells on the horizontal fins, both sides.
	for side: float in [-1.0, 1.0]:
		var zc := -HULL_LEN * 0.5 + HULL_LEN * 0.94
		var cx := x + side * (radius_at(0.94) + 1.6)
		for k in 3:
			var y := -0.9 + k * 0.9
			Kit._quad(st, Vector3(cx - 1.0, y, zc - 1.2), Vector3(cx + 1.0, y, zc - 1.2), Vector3(cx + 1.0, y, zc + 0.6), Vector3(cx - 1.0, y, zc + 0.6), FIN[0].darkened(0.05 * k))
		for ex: float in [cx - 1.0, cx + 1.0]:
			Kit._beam(st, Vector3(ex, -0.9, zc - 1.2), Vector3(ex, 0.9, zc - 1.2), 0.05, STEEL)
			Kit._beam(st, Vector3(ex, -0.9, zc + 0.6), Vector3(ex, 0.9, zc + 0.6), 0.05, STEEL)
	# The ensign on a staff at the stern of each hull.
	var tail := Vector3(x, 0, HULL_LEN * 0.5)
	Kit._beam(st, tail, tail + Vector3(0, 0, 1.6), 0.07, STEEL)
	var fp := tail + Vector3(0, -0.2, 1.6)
	Kit._quad(st, fp, fp + Vector3(0, -1.0, 0), fp + Vector3(0, -1.0, 2.6), fp + Vector3(0, 0, 2.6), FLAG[0])
	Kit._quad(st, fp + Vector3(0, -1.0, 0), fp + Vector3(0, -2.0, 0), fp + Vector3(0, -2.0, 2.6), fp + Vector3(0, -1.0, 2.6), FLAG[1])

## The troop deck slung between the hulls: planks on steel beams, rails with
## a khaki canvas dodger, a navigating bridge forward, two Maxim guns on
## pedestal mounts, ammunition boxes, and a rope ladder at each side.
static func _deck(st: SurfaceTool) -> void:
	var hx := DECK_HALF.x
	var hz := DECK_HALF.y
	var planks := 28
	for k in planks:
		var z0 := -hz + k * hz * 2.0 / planks
		var z1 := z0 + hz * 2.0 / planks - 0.04
		Kit._box(st, Vector3(-hx, DECK_Y - 0.12, z0), Vector3(hx, DECK_Y, z1), DECK if k % 3 != 0 else DECK.darkened(0.08))
	for z: float in [-hz + 0.3, -hz * 0.4, hz * 0.4, hz - 0.3]:
		Kit._box(st, Vector3(-hx, LOWEST, z - 0.15), Vector3(hx, DECK_Y - 0.12, z + 0.15), STEEL)
	for x: float in [-hx + 0.15, hx - 0.15]:
		Kit._box(st, Vector3(x - 0.15, LOWEST, -hz), Vector3(x + 0.15, DECK_Y - 0.12, hz), STEEL)
	# Hangers' cross beams at the deck's head height, under the bridges.
	for z: float in BRIDGE_Z:
		if absf(z) > hz: continue
		for side: float in [-0.7, 0.7]:
			Kit._beam(st, Vector3(-hx + 0.3, DECK_Y + 1.1, z + side), Vector3(hx - 0.3, DECK_Y + 1.1, z + side), 0.05, STEEL)
	# Rails with a canvas dodger round the edge, open at the ladders.
	var rail_h := 1.05
	var edges := [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]]
	for sx: float in [-1.0, 1.0]:
		edges.append([Vector3(hx * sx, 0, -hz), Vector3(hx * sx, 0, -1.2)])
		edges.append([Vector3(hx * sx, 0, 1.2), Vector3(hx * sx, 0, hz)])
	for e: Array in edges:
		var a: Vector3 = e[0] + Vector3(0, DECK_Y, 0)
		var b: Vector3 = e[1] + Vector3(0, DECK_Y, 0)
		Kit._beam(st, a + Vector3.UP * rail_h, b + Vector3.UP * rail_h, 0.06, RAIL)
		var out := (b - a).cross(Vector3.UP).normalized() * 0.02
		Kit._quad(st, a + out + Vector3.UP * 0.05, b + out + Vector3.UP * 0.05, b + out + Vector3.UP * (rail_h - 0.1), a + out + Vector3.UP * (rail_h - 0.1), KHAKI)
		Kit._quad(st, b - out + Vector3.UP * 0.05, a - out + Vector3.UP * 0.05, a - out + Vector3.UP * (rail_h - 0.1), b - out + Vector3.UP * (rail_h - 0.1), KHAKI.darkened(0.1))
		var posts := maxi(int(a.distance_to(b) / 1.6), 1)
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts)
			Kit._beam(st, p, p + Vector3.UP * rail_h, 0.06, RAIL)
	# The navigating bridge forward: a raised railed platform, the wheel and
	# a binnacle, a canvas weather screen.
	var bz := -hz + 0.4
	Kit._box(st, Vector3(-2.0, DECK_Y, bz), Vector3(2.0, DECK_Y + 0.5, bz + 2.4), DECK.darkened(0.15))
	Kit._box(st, Vector3(-2.0, DECK_Y + 0.5, bz), Vector3(2.0, DECK_Y + 1.7, bz + 0.1), KHAKI.darkened(0.05))
	Kit._cyl(st, Vector3(0.6, DECK_Y + 0.5, bz + 1.2), 0.18, 1.0, BRASS, 8)
	Kit._cyl(st, Vector3(-0.6, DECK_Y + 1.1, bz + 1.0), 0.45, 0.06, RAIL, 12, Vector3.BACK)
	Kit._beam(st, Vector3(-0.6, DECK_Y + 0.5, bz + 1.0), Vector3(-0.6, DECK_Y + 1.1, bz + 1.0), 0.08, STEEL)
	# Two Maxim guns on pedestals at the after corners, ammunition by them.
	for sx: float in [-1.0, 1.0]:
		var g := Vector3(sx * (hx - 1.0), DECK_Y, hz - 1.0)
		Kit._cyl(st, g, 0.14, 0.9, STEEL, 8)
		Kit._box(st, g + Vector3(-0.12, 0.9, -0.5), g + Vector3(0.12, 1.15, 0.3), STEEL)
		Kit._beam(st, g + Vector3(0, 1.02, -0.5), g + Vector3(sx * 0.4, 1.06, -1.4), 0.07, STEEL)
		Kit._box(st, g + Vector3(-0.35, 0.8, 0.0), g + Vector3(0.35, 1.3, 0.05), STEEL.lightened(0.1))
		Kit._box(st, g + Vector3(-sx * 1.6, 0, -0.4), g + Vector3(-sx * 1.0, 0.35, 0.1), Color(0.36, 0.38, 0.28))
		Kit._box(st, g + Vector3(-sx * 1.6, 0.35, -0.4), g + Vector3(-sx * 1.0, 0.7, 0.1), Color(0.33, 0.35, 0.26))
	# Kit lockers along the centreline.
	for k in 3:
		var z := -3.5 + k * 3.5
		Kit._box(st, Vector3(-0.4, DECK_Y, z - 0.9), Vector3(0.4, DECK_Y + 0.55, z + 0.9), RAIL)
	# The rope ladders down each side, amidships.
	for sx: float in [-1.0, 1.0]:
		var x := sx * (hx + 0.05)
		for dz: float in [-0.45, 0.45]:
			Kit._beam(st, Vector3(x, DECK_Y + 1.05, dz), Vector3(x + sx * 0.2, DECK_Y - 4.5, dz), 0.04, ROPE)
		for k in 12:
			var y := DECK_Y - 0.2 - k * 0.37
			var xx := x + sx * 0.2 * (0.2 + k / 12.0)
			Kit._beam(st, Vector3(xx, y, -0.45), Vector3(xx, y, 0.45), 0.05, RAIL)

static func propeller() -> ArrayMesh:
	if _cache.has("prop"): return _cache.prop
	var st := Kit._begin()
	Kit._cyl(st, Vector3(0, 0, -0.15), 0.16, 0.35, BRASS, 8, Vector3.BACK)
	for k in 2:
		var a := PI * k
		var d := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		var midp := d * PROP_R * 0.65
		var tip := d * PROP_R
		Kit._quad(st, d * 0.15 - side * 0.1, midp - side * 0.2 + Vector3(0, 0, 0.05), midp + side * 0.2 - Vector3(0, 0, 0.05), d * 0.15 + side * 0.1, Kit.VARNISH)
		Kit._quad(st, midp - side * 0.2 + Vector3(0, 0, 0.05), tip - side * 0.1, tip + side * 0.1, midp + side * 0.2 - Vector3(0, 0, 0.05), Kit.VARNISH.darkened(0.08))
	var m := Kit._end(st)
	_cache.prop = m
	return m

## The army's mooring mast: a riveted lattice tower `h` m high with a railed
## head and the mooring cone, a winch house at its foot.
static func mast(h: float) -> ArrayMesh:
	var key := "mast%d" % int(h * 10.0)
	if _cache.has(key): return _cache[key]
	var st := Kit._begin()
	var base := 2.4
	var topw := 0.7
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c: Vector2 in corners:
		Kit._beam(st, Vector3(c.x * base, -2.0, c.y * base), Vector3(c.x * topw, h, c.y * topw), 0.16, GIRDER)
	var bays := maxi(int(h / 2.2), 2)
	for b in bays:
		var y0 := h * b / bays
		var y1 := h * (b + 1) / bays
		var w0 := lerpf(base, topw, float(b) / bays)
		var w1 := lerpf(base, topw, float(b + 1) / bays)
		for k in 4:
			var ca: Vector2 = corners[k]
			var cb: Vector2 = corners[(k + 1) % 4]
			Kit._beam(st, Vector3(ca.x * w0, y0, ca.y * w0), Vector3(cb.x * w1, y1, cb.y * w1), 0.06, GIRDER)
			Kit._beam(st, Vector3(cb.x * w0, y0, cb.y * w0), Vector3(ca.x * w1, y1, ca.y * w1), 0.06, GIRDER)
			Kit._beam(st, Vector3(ca.x * w1, y1, ca.y * w1), Vector3(cb.x * w1, y1, cb.y * w1), 0.08, STEEL)
	Kit._box(st, Vector3(-topw - 0.6, h - 0.1, -topw - 0.6), Vector3(topw + 0.6, h, topw + 0.6), DECK)
	for c: Vector2 in corners:
		Kit._beam(st, Vector3(c.x * (topw + 0.6), h, c.y * (topw + 0.6)), Vector3(c.x * (topw + 0.6), h + 1.0, c.y * (topw + 0.6)), 0.05, RAIL)
	Kit._cyl(st, Vector3(0, h, 0), 0.55, 0.5, STEEL, 10)
	Kit._cyl(st, Vector3(0, h + 0.5, 0), 0.25, 0.8, BRASS, 8)
	# A winch house of corrugated iron at the foot, the cable up the tower.
	Kit._box(st, Vector3(base + 0.5, -1.0, -1.5), Vector3(base + 3.5, 2.4, 1.5), Color(0.5, 0.48, 0.44))
	Kit._box(st, Vector3(base + 0.4, 2.4, -1.6), Vector3(base + 3.6, 2.7, 1.6), Color("7a2a20"))
	Kit._beam(st, Vector3(base + 0.5, 1.8, 0), Vector3(0.2, h, 0.2), 0.04, ROPE)
	# The flag on a staff at the head.
	Kit._beam(st, Vector3(topw, h, topw), Vector3(topw, h + 4.0, topw), 0.06, STEEL)
	var fp := Vector3(topw, h + 3.9, topw)
	Kit._quad(st, fp, fp + Vector3(0, -0.6, 0), fp + Vector3(0, -0.6, 1.8), fp + Vector3(0, 0, 1.8), FLAG[0])
	Kit._quad(st, fp + Vector3(0, -0.6, 0), fp + Vector3(0, -1.2, 0), fp + Vector3(0, -1.2, 1.8), fp + Vector3(0, -0.6, 1.8), FLAG[1])
	var m := Kit._end(st)
	_cache[key] = m
	return m
