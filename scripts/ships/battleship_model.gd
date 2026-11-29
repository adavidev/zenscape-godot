extends Node3D
## A pre-dreadnought battleship of the 1890s, built in code on a HullForm so
## its look and its buoyancy are one shape. In the Victorian navy's
## Mediterranean livery: black riveted hull over a red bottom, white upperworks,
## buff funnels and masts with black tops, teak decks.
##
## What she carries, bow to stern: a ram under the stem, the jack, capstans and
## anchors on the forecastle, a twin 12-inch gunhouse on its armoured barbette,
## the conning tower under a flying bridge, a military foremast with two
## fighting tops, two tall funnels ringed with the squadron's bands and their
## cowl ventilators, boats on booms, a casemated 6-inch battery on each side,
## torpedo-net shelves, the mainmast, the after bridge, the after gunhouse,
## a stern walk and the ensign.
##
## Frame: as HullForm (origin on the waterline amidships, -z ahead). The two
## gunhouses are their own nodes (`turrets`, they can train), and the funnels
## each carry a smoke emitter (`set_steam`).

const PLATES := preload("res://shaders/ship_plates.gdshader")

var hull: RefCounted
var turrets: Array[Node3D] = []
var smoke: Array[CPUParticles3D] = []
var flags: Array[MeshInstance3D] = []
var flag_set: Array = []          # [{node, stances}], see flag_kit.gd
var _stance := ""
const FlagKit = preload("res://scripts/ships/flag_kit.gd")
var _mats := {}
var _st := {}
var _t := 0.0

## livery: {"bands": n funnel bands (0..3), "band": Color, "name": String}
func build(form: RefCounted, livery := {}) -> void:
	hull = form
	_make_materials(livery)
	var hm := MeshInstance3D.new()
	hm.name = "Hull"
	hm.mesh = hull.build_mesh()
	hm.mesh.surface_set_material(0, _mats.bottom)
	hm.mesh.surface_set_material(1, _mats.topside)
	hm.mesh.surface_set_material(2, _mats.deck)
	add_child(hm)
	_fittings(livery)
	var fit := MeshInstance3D.new()
	fit.name = "Fittings"
	fit.mesh = _commit()
	add_child(fit)
	var fore := _turret(36.0, false)
	var aft := _turret(-39.0, true)
	turrets = [fore, aft]
	_flags()
	_smoke()

func _process(delta: float) -> void:
	_t += delta

## The boilers' draw (0..1): more and darker smoke as she works up.
func set_steam(share: float) -> void:
	for p in smoke:
		p.initial_velocity_min = 3.0 + 5.0 * share
		p.initial_velocity_max = 5.0 + 7.0 * share

# --- materials ---------------------------------------------------------------

func _plates(paint: Color, scuttle: bool, rough := 0.55) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PLATES
	m.set_shader_parameter("paint", Vector3(paint.r, paint.g, paint.b))
	m.set_shader_parameter("scuttle_on", 1.0 if scuttle else 0.0)
	m.set_shader_parameter("roughness_v", rough)
	return m

static func _std(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _make_materials(livery: Dictionary) -> void:
	_mats.topside = _plates(Color(0.065, 0.065, 0.07), true)
	_mats.bottom = _plates(Color(0.43, 0.12, 0.08), false, 0.75)
	(_mats.bottom as ShaderMaterial).set_shader_parameter("seam_dark", 0.25)
	_mats.deck = _std(Color(0.62, 0.5, 0.35), 0.9)
	(_mats.deck as StandardMaterial3D).albedo_texture = _plank_texture()
	(_mats.deck as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.white = _std(Color(0.93, 0.92, 0.87), 0.65)
	_mats.buff = _std(Color(0.92, 0.74, 0.47), 0.7)
	_mats.black = _std(Color(0.05, 0.05, 0.055), 0.6, 0.2)
	_mats.hullside = _plates(Color(0.065, 0.065, 0.07), false)
	_mats.gun = _std(Color(0.16, 0.17, 0.18), 0.4, 0.6)
	_mats.brass = _std(Color(0.72, 0.58, 0.28), 0.35, 0.8)
	_mats.band = _std(livery.get("band", Color(0.9, 0.9, 0.88)), 0.65)
	_mats.boat = _std(Color(0.92, 0.91, 0.86), 0.6)
	_mats.wood = _std(Color(0.5, 0.36, 0.22), 0.85)

func _plank_texture() -> ImageTexture:
	var img := Image.create(16, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 16:
			var v := 1.0 - 0.06 * sin(float(y) * 0.7 + x) - (0.45 if x == 0 or y == 0 else 0.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# --- merged geometry ----------------------------------------------------------

func _surf(key: String) -> SurfaceTool:
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = st
	return _st[key]

func _commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in _st:
		var st: SurfaceTool = _st[key]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[key])
	_st.clear()
	return mesh

func _add(m: Mesh, xf: Transform3D, key: String, st: SurfaceTool = null) -> void:
	(st if st != null else _surf(key)).append_from(m, 0, xf)

## A box `size` centred at `c` (f forward, so z = -f), turned `yaw` about y.
func _box(size: Vector3, f: float, x: float, y: float, key: String, yaw := 0.0, st: SurfaceTool = null) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(b, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, -f)), key, st)

## A cylinder up from (x, y, f), or along an axis given as a basis.
func _cyl(r_top: float, r_bot: float, h: float, f: float, x: float, y: float, key: String, b := Basis(), st: SurfaceTool = null, seg := 16) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	var base := Vector3(x, y, -f)
	_add(c, Transform3D(b, base + b.y * h * 0.5), key, st)

func _sphere(r: float, f: float, x: float, y: float, key: String, scale := Vector3.ONE, st: SurfaceTool = null) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	_add(s, Transform3D(Basis().scaled(scale), Vector3(x, y, -f)), key, st)

func _deck_at(f: float) -> float:
	return hull.deck(clampf(f / (hull.length * 0.5), -1.0, 1.0))

func _side_at(f: float, y: float) -> float:
	return hull.half_breadth(clampf(f / (hull.length * 0.5), -0.99, 0.99), y)

## A basis whose y axis points along `dir` (for barrels, booms, staffs).
static func _along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))

# --- the ship ---------------------------------------------------------------

func _fittings(livery: Dictionary) -> void:
	var d0 := _deck_at(0.0)
	var top := d0 + 2.5          # the superstructure's roof
	# The amidships superstructure (the upper-deck battery's roof, boats on it).
	_box(Vector3(15.0, 2.5, 44.0), 1.0, 0.0, d0 + 1.25, "white")
	_box(Vector3(15.4, 0.25, 44.4), 1.0, 0.0, top, "wood")
	# Upper casemates (6-inch) at the superstructure's corners and sides.
	for f: float in [19.0, 8.0, -6.0, -17.0]:
		for side: float in [-1.0, 1.0]:
			_cyl(1.35, 1.35, 2.3, f, side * 7.4, d0 + 0.1, "white")
			_cyl(0.13, 0.18, 5.2, f, side * 8.4, d0 + 1.4, "gun", _along(Vector3(side, 0.02, -0.15)))
	# Main-deck casemates in the hull side, and the torpedo-net shelf above them.
	for f: float in [26.0, 13.0, -12.0, -24.0]:
		for side: float in [-1.0, 1.0]:
			var y := d0 - 2.1
			var xs := _side_at(f, y)
			_cyl(1.25, 1.25, 2.0, f, side * (xs - 0.4), y - 1.0, "hullside")
			_cyl(0.12, 0.17, 4.6, f, side * (xs + 0.6), y, "gun", _along(Vector3(side, 0.0, -0.1 * signf(f))))
	for side: float in [-1.0, 1.0]:
		var n := 16
		for i in n:
			var f0 := lerpf(-44.0, 33.0, float(i) / n)
			var f1 := lerpf(-44.0, 33.0, float(i + 1) / n)
			var fm := (f0 + f1) * 0.5
			var y := _deck_at(fm) - 0.8
			_box(Vector3(0.7, 0.35, f1 - f0 + 0.05), fm, side * (_side_at(fm, y) + 0.3), y, "black")
	# Forecastle: capstans, bitts, anchors at the hawse, the jack staff.
	for side: float in [-1.0, 1.0]:
		_cyl(0.7, 0.8, 0.9, 50.0, side * 2.2, _deck_at(50.0), "black")
		_cyl(0.25, 0.25, 0.8, 44.0, side * 4.5, _deck_at(44.0), "black")
		var ya := _deck_at(55.0) - 2.4
		_box(Vector3(0.5, 2.6, 1.9), 54.0, side * (_side_at(54.0, ya) + 0.25), ya, "black", side * 0.35)
	# The conning tower and the flying bridge over it.
	_cyl(1.9, 2.0, 3.4, 27.5, 0.0, _deck_at(27.5), "black")
	_cyl(2.0, 2.0, 0.35, 27.5, 0.0, _deck_at(27.5) + 3.4, "black")
	var bridge_y := _deck_at(26.0) + 8.2
	_box(Vector3(19.0, 0.3, 3.6), 25.0, 0.0, bridge_y, "wood")
	for x: float in [-6.0, 6.0]:
		_cyl(0.18, 0.18, bridge_y - _deck_at(25.0), 24.0, x, _deck_at(25.0), "white")
	_box(Vector3(6.0, 2.3, 3.0), 25.0, 0.0, bridge_y + 1.3, "white")   # chart house
	_box(Vector3(19.0, 0.9, 0.08), 26.8, 0.0, bridge_y + 0.6, "white")  # weather cloth
	for side: float in [-1.0, 1.0]:
		_cyl(0.45, 0.5, 0.8, 25.0, side * 8.6, bridge_y + 0.15, "brass")   # searchlights
	# Foremast: a military mast with two fighting tops, a topmast and yard.
	_mast(21.0, top, 33.0, [16.0, 23.0], 2.5)
	# Funnels, banded, with their steam pipes and cowl ventilators.
	var bands := int(livery.get("bands", 0))
	for f: float in [10.0, -4.0]:
		_funnel(f, top, d0 + 21.0, bands)
	for vf: float in [15.0, 3.0, -9.5]:
		for side: float in [-1.0, 1.0]:
			_cowl(vf, side * 5.6, top, 4.8 if vf != 3.0 else 3.6)
	# Boats on their booms, and a steam pinnace.
	for bf: float in [3.0, -11.0]:
		for side: float in [-1.0, 1.0]:
			_box(Vector3(10.5, 0.25, 0.3), bf + 2.5, 0.0, top + 1.6, "wood")
			_box(Vector3(10.5, 0.25, 0.3), bf - 2.5, 0.0, top + 1.6, "wood")
			_sphere(1.0, bf, side * 4.0, top + 2.4, "boat", Vector3(0.95, 0.55, 4.4))
	_sphere(1.0, -17.5, 0.0, top + 1.1, "boat", Vector3(1.1, 0.7, 4.0))
	_cyl(0.18, 0.18, 1.6, -16.0, 0.0, top + 1.3, "brass")
	# Mainmast, with one top, a gaff for the ensign at sea.
	_mast(-20.0, top, 28.0, [15.0], 2.1)
	_cyl(0.12, 0.14, 7.0, -21.0, 0.0, top + 19.0, "buff", _along(Vector3(0.0, 0.25, 1.0)))
	# After bridge and its superstructure.
	_box(Vector3(9.0, 2.4, 6.0), -27.5, 0.0, _deck_at(-27.5) + 1.2, "white")
	_box(Vector3(14.0, 0.3, 3.0), -27.5, 0.0, _deck_at(-27.5) + 5.4, "wood")
	for x: float in [-4.0, 4.0]:
		_cyl(0.16, 0.16, 3.0, -27.5, x, _deck_at(-27.5) + 2.4, "white")
	# Skylights and hatches on the quarterdeck, the stern walk, the staffs.
	_box(Vector3(3.0, 0.8, 4.0), -50.0, 0.0, _deck_at(-50.0) + 0.4, "wood")
	_box(Vector3(2.0, 0.7, 2.0), 42.0, 0.0, _deck_at(42.0) + 0.35, "wood")
	var stern_f: float = -(hull.half_length_aft(3.0)) + 0.6
	_box(Vector3(9.0, 0.2, 1.4), stern_f - 0.4, 0.0, 3.0, "wood")
	_box(Vector3(9.0, 0.8, 0.06), stern_f - 1.05, 0.0, 3.5, "white")
	_cyl(0.07, 0.1, 7.0, stern_f + 1.0, 0.0, _deck_at(-58.0), "buff")
	var bow_f: float = hull.half_length_fwd(_deck_at(60.0)) - 1.0
	_cyl(0.06, 0.09, 5.0, bow_f, 0.0, _deck_at(59.0), "buff")

func _mast(f: float, foot: float, height: float, tops: Array, top_r: float) -> void:
	_cyl(0.7, 0.9, height, f, 0.0, foot, "buff")
	for h: float in tops:
		_cyl(top_r, top_r * 0.85, 1.7, f, 0.0, foot + h, "white")
		_cyl(top_r + 0.1, top_r + 0.1, 0.2, f, 0.0, foot + h + 1.7, "black")
		for a in 4:
			var dir := Vector3(cos(a * PI * 0.5 + 0.6), 0.0, sin(a * PI * 0.5 + 0.6))
			_cyl(0.05, 0.08, 2.0, f, dir.x * (top_r - 0.4), foot + h + 1.2, "gun", _along(dir + Vector3.UP * 0.05))
	_cyl(0.22, 0.32, 12.0, f, 0.0, foot + height, "buff")
	_cyl(0.12, 0.12, 13.0, f, -6.5, foot + height + 3.5, "buff", _along(Vector3.RIGHT))
	# Shrouds: stays down to the deck edge, two each side.
	for side: float in [-1.0, 1.0]:
		for df: float in [-2.5, 2.5]:
			var a := Vector3(0.0, foot + height - 1.0, -f)
			var b := Vector3(side * 7.0, foot - 2.0, -(f + df - 3.5))
			var c := CylinderMesh.new()
			c.top_radius = 0.04
			c.bottom_radius = 0.04
			c.height = a.distance_to(b)
			c.radial_segments = 4
			c.rings = 1
			_add(c, Transform3D(_along(a - b), (a + b) * 0.5), "black")

func _funnel(f: float, foot: float, top_y: float, bands: int) -> void:
	var h := top_y - foot
	var sc := Basis().scaled(Vector3(0.8, 1.0, 1.25))
	_add_cyl_scaled(2.3, h, f, foot, sc, "buff")
	_add_cyl_scaled(2.36, 1.8, f, top_y - 1.8, sc, "black")
	for i in bands:
		_add_cyl_scaled(2.34, 0.7, f, top_y - 4.0 - i * 1.3, sc, "band")
	_add_cyl_scaled(2.6, 1.0, f, foot, sc, "buff")   # the casing's foot
	_cyl(0.22, 0.22, h + 0.8, f - 3.0, 0.0, foot, "buff")   # the steam pipe aft

func _add_cyl_scaled(r: float, h: float, f: float, y: float, sc: Basis, key: String) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 20
	c.rings = 1
	_add(c, Transform3D(sc, Vector3(0.0, y + h * 0.5, -f)), key)

func _cowl(f: float, x: float, foot: float, h: float) -> void:
	_cyl(0.42, 0.42, h, f, x, foot, "buff")
	# The bell, turned to face forward into the wind.
	var bell := CylinderMesh.new()
	bell.top_radius = 1.0
	bell.bottom_radius = 0.45
	bell.height = 1.3
	bell.radial_segments = 14
	bell.rings = 1
	_add(bell, Transform3D(_along(Vector3(0.0, 0.6, -1.0)), Vector3(x, foot + h + 0.3, -f - 0.35)), "buff")
	_sphere(0.62, f + 0.45, x, foot + h + 0.15, "black", Vector3(1.0, 1.0, 0.3))

## A twin 12-inch gunhouse on its barbette at f; its own node so it can train.
func _turret(f: float, aft: bool) -> Node3D:
	var y := _deck_at(f)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Barbette (fixed, merged into this turret's mesh at its foot).
	_cyl(6.0, 6.2, 1.8, 0.0, 0.0, -0.4, "", Basis(), st, 28)
	var hood := SurfaceTool.new()
	hood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cyl(5.0, 5.2, 2.9, 0.0, 0.0, 1.4, "", Basis(), hood, 28)
	_box(Vector3(8.6, 2.2, 3.2), 3.6, 0.0, 2.6, "", 0.0, hood)            # the sloped face
	_box(Vector3(3.2, 0.9, 2.4), -1.2, 0.0, 4.55, "", 0.0, hood)          # sighting hood
	var guns := SurfaceTool.new()
	guns.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-1.55, 1.55]:
		_cyl(0.33, 0.55, 12.5, 4.5, x, 2.7, "", _along(Vector3(0.0, 0.04, -1.0)), guns, 14)
		_cyl(0.42, 0.42, 0.5, 16.7, x, 3.2, "", _along(Vector3(0.0, 0.04, -1.0)), guns, 14)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, _mats.black)
	hood.commit(mesh)
	mesh.surface_set_material(1, _mats.white)
	guns.commit(mesh)
	mesh.surface_set_material(2, _mats.gun)
	var n := MeshInstance3D.new()
	n.name = "Turret%s" % ("Aft" if aft else "Fore")
	n.mesh = mesh
	n.position = Vector3(0.0, y, -f)
	n.rotation.y = PI if aft else 0.0
	add_child(n)
	return n

func _flags() -> void:
	var d0 := _deck_at(0.0)
	var top := d0 + 2.5
	var stern := Vector3(0.0, _deck_at(-58.0) + 7.0, hull.half_length_aft(3.0) - 1.6)
	var bow_f: float = hull.half_length_fwd(_deck_at(60.0)) - 1.0
	var jack_at := Vector3(0.0, _deck_at(59.0) + 5.0, -bow_f)
	var peak := Vector3(0.0, top + 20.7, 27.8)
	var fore := Vector3(0.0, top + 33.0 + 12.0, -21.0)
	var main := Vector3(0.0, top + 28.0 + 12.0, 20.0)
	navy_flags(stern, jack_at, peak, [fore, main], 1, Vector3(6.0, top + 36.5, -21.0), Vector3(0.0, top + 24.0, -24.0), 1.4)

## A man-of-war's flags at her staffs, gaff and mastheads (model frame):
## `heads` the mastheads, `main` which one flies the pennant, `yardarm` the
## fore yardarm, `ball` the anchor ball's place; `k` scales the bunting.
func navy_flags(stern: Vector3, jack_at: Vector3, peak: Vector3, heads: Array, main: int, yardarm: Vector3, ball: Vector3, k: float) -> void:
	var E := FlagKit.white_ensign()
	_flag(E, Vector2(5.0, 2.5) * k, stern, ["moored", "battle"])
	_flag(FlagKit.jack(), Vector2(2.4, 1.2) * k, jack_at, ["moored"])
	_flag(E, Vector2(4.4, 2.2) * k, peak, ["neutral", "battle"])
	_flag(FlagKit.pennant(), Vector2(13.0, 0.55) * k, heads[main], ["moored", "neutral", "battle"])
	for i in heads.size():
		var h: Vector3 = heads[i]
		_flag(E, Vector2(4.0, 2.0) * k, h + Vector3(0.0, -0.9 if i == main else 0.0, 0.0), ["battle"])
	_flag(FlagKit.battle_flag(), Vector2(1.8, 1.3) * k, yardarm, ["battle"])
	flag_set.append({"node": FlagKit.ball(self, ball, 0.6 * k), "stances": ["moored"]})
	set_flags("moored", Vector3(-5.0, 0.0, 0.0))

func _flag(tex: Texture2D, size: Vector2, at: Vector3, stances: Array) -> MeshInstance3D:
	var n := FlagKit.flag(self, tex, size, at)
	flag_set.append({"node": n, "stances": stances})
	return n

## Shows the flags for her stance ("moored", "neutral" or "battle") and
## streams them in the air going past her (world velocity).
func set_flags(stance: String, air: Vector3) -> void:
	if flag_set.is_empty(): return
	if stance != _stance:
		_stance = stance
	FlagKit.fly(flag_set, stance, transform.basis.inverse() * air)

func _flag_mesh(tex: Texture2D, size: Vector2) -> MeshInstance3D:
	var pivot := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(size.x * 0.5, 0.0, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	q.material = m
	pivot.mesh = q
	add_child(pivot)
	return pivot

## The white ensign: a red St George's cross on white, the union in the canton.
func _ensign_texture() -> ImageTexture:
	var w := 96
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.93, 0.93, 0.9))
	var red := Color(0.75, 0.08, 0.1)
	for y in h:
		for x in w:
			if absi(y - h / 2) <= 3 or absi(x - w * 5 / 8) <= 3: img.set_pixel(x, y, red)
	_union(img, Rect2i(0, 0, w / 2, h / 2))
	return ImageTexture.create_from_image(img)

func _jack_texture() -> ImageTexture:
	var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
	_union(img, Rect2i(0, 0, 64, 32))
	return ImageTexture.create_from_image(img)

func _union(img: Image, r: Rect2i) -> void:
	var blue := Color(0.05, 0.12, 0.38)
	var white := Color(0.95, 0.95, 0.93)
	var red := Color(0.78, 0.08, 0.12)
	for y in r.size.y:
		for x in r.size.x:
			var u := float(x) / r.size.x
			var v := float(y) / r.size.y
			var c := blue
			var diag := minf(absf(u - v), absf(u - (1.0 - v)))
			if diag < 0.09: c = white
			if diag < 0.035: c = red
			if absf(u - 0.5) < 0.1 or absf(v - 0.5) < 0.17: c = white
			if absf(u - 0.5) < 0.055 or absf(v - 0.5) < 0.1: c = red
			img.set_pixel(r.position.x + x, r.position.y + y, c)

func _smoke() -> void:
	var top_y := _deck_at(0.0) + 21.4
	for f: float in [10.0, -4.0]:
		_smoke_at(Vector3(0.0, top_y, -f), 1.0)

## A funnel's smoke emitter at `at` (body frame), `size` its puffs' scale.
func _smoke_at(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.amount = int(70 * clampf(size, 0.4, 1.0))
	p.lifetime = 14.0 * clampf(size, 0.5, 1.0)
	p.local_coords = false
	p.position = at
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 12.0
	p.gravity = Vector3(1.2, 0.6, 0.4)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 6.0
	p.damping_min = 0.4
	p.damping_max = 0.8
	p.scale_amount_min = 3.0 * size
	p.scale_amount_max = 4.5 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.6))
	curve.add_point(Vector2(1.0, 3.5))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.12, 0.11, 0.1, 0.75))
	ramp.set_color(1, Color(0.55, 0.55, 0.55, 0.0))
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _puff_texture()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.mesh = q
	add_child(p)
	smoke.append(p)

var _puff: ImageTexture
func _puff_texture() -> ImageTexture:
	if _puff != null: return _puff
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (0.8 + 0.2 * sin(x * 1.7) * cos(y * 1.3))))
	_puff = ImageTexture.create_from_image(img)
	return _puff
