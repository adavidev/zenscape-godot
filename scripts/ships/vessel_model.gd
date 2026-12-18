extends "res://scripts/ships/battleship_model.gd"
## The rest of the harbour's company (ship_types.gd), built in code on each
## one's HullForm like the battleship: steel steamers in riveted plate, the
## wooden sailers and boats in planking, with their paint (topsides, boot
## topping at the waterline, a painted strake, the bottom), deckhouses,
## funnels, boats, gunports and the Adriatic boats' bow eyes.
##
## The rig from the type's masts: square-rigged masts with their yards and
## sails, gaff and lug sails, the fishing boats' lateen, a jib on the
## bowsprit's stay, shrouds and stays. Lug and lateen sails are tanned or
## ochre with the family's emblem painted on. `set_rig` sets the sails
## (furled to the yard or boom .. full) and trims them to the wind: square
## yards braced round, fore-and-aft booms let out to leeward, the cloth
## bellied to leeward.

var spec: Dictionary
var _livery := {}
const WHITE_C := Color(0.95, 0.95, 0.92)
const BLUE_C := Color(0.08, 0.15, 0.42)
## Each sail: {pivot (turns to trim), cloth (scales to furl), kind, mirror}.
var rigs: Array[Dictionary] = []
var _lee := 1.0

func build_vessel(form: RefCounted, sp: Dictionary, livery := {}) -> void:
	hull = form
	_livery = livery
	spec = sp
	var rig: Dictionary = sp.get("rig", {})
	_vessel_materials(livery, sp)
	var hm := MeshInstance3D.new()
	hm.name = "Hull"
	hm.mesh = hull.build_mesh(56 if hull.length > 40.0 else 36, 8, 5)
	hm.mesh.surface_set_material(0, _mats.bottom)
	hm.mesh.surface_set_material(1, _mats.top)
	hm.mesh.surface_set_material(2, _mats.deck)
	add_child(hm)
	_trim(livery, rig)
	_vessel_fittings(livery, rig)
	_rig(rig)
	var fit := MeshInstance3D.new()
	fit.name = "Fittings"
	fit.mesh = _commit()
	add_child(fit)
	_vessel_flags(String(sp.get("role", "merchant")))
	for fn: Dictionary in rig.get("funnels", []):
		var foot := _foot_at(float(fn.f))
		_smoke_at(Vector3(0.0, foot + float(fn.h) + 0.3, -float(fn.f) + float(fn.h) * float(fn.get("rake", 0.0))), clampf(float(fn.r) / 2.3, 0.35, 0.8))

## Sails set (0 furled .. 1 full) and trimmed to the wind (world velocity).
func set_rig(share: float, wind: Vector3, _rudder := 0.0) -> void:
	if rigs.is_empty(): return
	var wl := transform.basis.inverse() * wind
	wl.y = 0.0
	var beta := PI
	if wl.length() > 0.1:
		var dn := wl.normalized()
		beta = acos(clampf(dn.z, -1.0, 1.0))      # 0: head to wind
		if absf(dn.x) > 0.08: _lee = signf(dn.x)
	for r: Dictionary in rigs:
		var pivot: Node3D = r.pivot
		var cloth: Node3D = r.cloth
		var want := 0.0
		match String(r.kind):
			"square":
				want = -_lee * clampf((PI - beta) * 0.42, 0.0, 0.62)
				cloth.scale = Vector3(1.0, lerpf(0.05, 1.0, share), 1.0)
			"fore_aft":
				want = _lee * clampf((beta - 0.3) * 0.55, 0.08, 1.35) if share > 0.05 else 0.0
				cloth.scale = Vector3(_lee, lerpf(0.06, 1.0, share), 1.0)
			"jib":
				cloth.scale = Vector3(_lee, 1.0, 1.0)
				cloth.visible = share > 0.15
		if pivot != null:
			pivot.rotation.y = lerp_angle(pivot.rotation.y, want, 0.05)

# --- materials --------------------------------------------------------------

func _vessel_materials(livery: Dictionary, sp: Dictionary) -> void:
	var steel := float(sp.get("top_speed", 0.0)) > 0.0
	var top: Color = livery.get("top", Color(0.07, 0.07, 0.075))
	var bottom: Color = livery.get("bottom", Color(0.45, 0.12, 0.08))
	if steel:
		_mats.top = _plates(top, hull.length > 60.0)
		(_mats.top as ShaderMaterial).set_shader_parameter("plate", Vector2(4.8, 1.1))
		(_mats.top as ShaderMaterial).set_shader_parameter("scuttles", Vector4(hull.freeboard * 0.5, -hull.length * 0.33, hull.length * 0.3, 2.4))
		_mats.bottom = _plates(bottom, false, 0.75)
		(_mats.bottom as ShaderMaterial).set_shader_parameter("seam_dark", 0.25)
	else:
		_mats.top = _planked(top, 0.7)
		_mats.bottom = _planked(bottom, 0.85)
	_mats.deck = _std(Color(0.62, 0.5, 0.35), 0.9)
	(_mats.deck as StandardMaterial3D).albedo_texture = _plank_texture()
	(_mats.deck as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.boot = _std(livery.get("boot", Color(0.92, 0.91, 0.86)), 0.55)
	_mats.strake = _std(livery.get("strake", livery.get("boot", Color(0.92, 0.91, 0.86))), 0.6)
	_mats.bulwark = _planked(top, 0.7) if not steel else _plates(top, false)
	(_mats.bulwark as Material).set("cull_mode", BaseMaterial3D.CULL_DISABLED)
	_mats.house = _std(livery.get("house", Color(0.93, 0.92, 0.87)), 0.65)
	_mats.funnel = _std(livery.get("funnel", Color(0.88, 0.7, 0.42)), 0.7)
	_mats.awning = _std(livery.get("awning", Color(0.92, 0.9, 0.82)), 0.95)
	(_mats.awning as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.pbox = _std(livery.get("paddle_box", livery.get("house", Color(0.93, 0.92, 0.87))), 0.65)
	_mats.fband = _std(livery.get("band", Color(0.05, 0.05, 0.055)), 0.65)
	_mats.black = _std(Color(0.05, 0.05, 0.055), 0.6, 0.2)
	_mats.white = _std(Color(0.93, 0.92, 0.87), 0.6)
	_mats.wood = _std(Color(0.5, 0.36, 0.22), 0.85)
	_mats.spar = _std(Color(0.66, 0.5, 0.3), 0.55) if not steel else _std(Color(0.9, 0.74, 0.5), 0.65)
	_mats.rope = _std(Color(0.16, 0.13, 0.1), 0.9)
	_mats.brass = _std(Color(0.78, 0.62, 0.28), 0.35, 0.8)
	_mats.boat = _std(Color(0.92, 0.91, 0.86), 0.6)
	_mats.rudder = _std(top.lerp(Color(0.85, 0.2, 0.1), 0.5) if livery.has("emblem") else top, 0.7)
	var sail: Color = livery.get("sail", Color(0.93, 0.89, 0.78))
	_mats.sail = _canvas(sail, "")
	_mats.lug = _canvas(sail, String(livery.get("emblem", "")))

func _planked(c: Color, rough: float) -> StandardMaterial3D:
	var m := _std(c, rough)
	m.albedo_texture = _strake_texture()
	m.uv1_scale = Vector3(0.22, 3.6, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

var _strakes: ImageTexture
## Planking seen from outboard: a dark seam along each strake and a butt
## joint now and then, the grain a touch lighter and darker plank by plank.
func _strake_texture() -> ImageTexture:
	if _strakes != null: return _strakes
	var img := Image.create(64, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 64:
			var v := 0.92 + 0.05 * sin(float(x) * 0.31 + float(y) * 1.7)
			if y == 0: v = 0.55
			if x == 0 and y < 15: v = 0.7
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	_strakes = ImageTexture.create_from_image(img)
	return _strakes

## Sailcloth: vertical seams of the cloths, a little weathering low down,
## and an emblem (sun, moon, cross, stripes) for the painted Adriatic sails.
func _canvas(base: Color, emblem: String) -> StandardMaterial3D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var mark := base.darkened(0.55) if base.v < 0.8 else Color(0.62, 0.1, 0.08)
	if emblem != "" and base.v < 0.8: mark = Color(0.12, 0.1, 0.1) if base.r > 0.8 else Color(0.95, 0.85, 0.4)
	for y in n:
		for x in n:
			var c := base
			if x % 12 == 0: c = c.darkened(0.12)
			c = c.darkened(0.08 * float(y) / n + 0.03 * sin(float(x) * 0.2 + float(y) * 0.05))
			var u := (float(x) + 0.5) / n - 0.5
			var v := (float(y) + 0.5) / n - 0.42
			var r := sqrt(u * u + v * v)
			match emblem:
				"sun":
					var a := atan2(v, u)
					if r < 0.12 or (r < 0.24 and r > 0.15 and fmod(a + TAU, TAU / 12.0) < TAU / 36.0): c = mark
				"moon":
					var u2 := u - 0.06
					if r < 0.16 and sqrt(u2 * u2 + v * v) > 0.13: c = mark
				"cross":
					if (absf(u) < 0.035 and v > -0.2 and v < 0.24) or (absf(v + 0.06) < 0.035 and absf(u) < 0.15): c = mark
				"stripes":
					if fmod(float(y) / n, 0.2) < 0.06 and float(y) / n > 0.15: c = mark
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := _std(Color.WHITE, 0.95)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.3, 0.27, 0.2)
	return m

# --- hull paint -----------------------------------------------------------------

## The boot topping at the waterline, a painted strake under the rail, and the
## bulwark over the deck edge: strips laid on the hull's own sections.
func _trim(livery: Dictionary, rig: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	var k := clampf(hull.length / 40.0, 0.35, 1.4)
	var boot_lo := -0.08 * k
	var boot_hi := 0.16 + 0.22 * k
	_band(mesh, func(_s: float) -> float: return boot_lo, func(_s: float) -> float: return boot_hi, 0.025, _mats.boot)
	if livery.has("strake") or rig.get("ports", false):
		var fs := clampf(hull.freeboard / 2.3, 0.4, 1.4)
		_band(mesh, func(s: float) -> float: return hull.deck(s) - 0.62 * fs, func(s: float) -> float: return hull.deck(s) - 0.3 * fs, 0.03, _mats.strake)
	var bh := clampf(hull.length * 0.028, 0.35, 1.1)
	_band(mesh, func(s: float) -> float: return hull.deck(s) - 0.02, func(s: float) -> float: return hull.deck(s) + bh, 0.0, _mats.bulwark)
	var mi := MeshInstance3D.new()
	mi.name = "Paint"
	mi.mesh = mesh
	add_child(mi)

func _band(mesh: ArrayMesh, lo: Callable, hi: Callable, out: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	for side: float in [1.0, -1.0]:
		var prev: Array = []
		for i in n + 1:
			var s := clampf(sin((float(i) / n * 2.0 - 1.0) * PI * 0.5), -0.985, 0.985)
			var row: Array = []
			for y: float in [float(lo.call(s)), float(hi.call(s))]:
				var x: float = hull.half_breadth(s, y) + out
				row.append(Vector3(x * side, y, -hull.forward_of(s, y)))
			if not prev.is_empty():
				var quad := [prev[0], row[0], prev[1], prev[1], row[0], row[1]] if side > 0.0 else [prev[0], prev[1], row[0], prev[1], row[1], row[0]]
				for q: Vector3 in quad:
					st.set_normal(Vector3(side, 0.0, 0.0))
					st.set_uv(Vector2(-q.z, q.y))
					st.add_vertex(q)
			prev = row
	st.generate_normals()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

# --- deck fittings ----------------------------------------------------------------

## The top of whatever is under a point on the centreline (the deck, or a
## deckhouse's roof).
func _foot_at(f: float) -> float:
	var y := _deck_at(f)
	for h: Dictionary in spec.get("rig", {}).get("houses", []):
		if absf(f - float(h.f)) < float(h.l) * 0.5:
			y = maxf(y, _deck_at(float(h.f)) + float(h.get("y", 0.0)) + float(h.h))
	return y

func _vessel_fittings(livery: Dictionary, rig: Dictionary) -> void:
	var L: float = hull.length
	# Deckhouses, their roofs, a skylight on the long ones.
	for h: Dictionary in rig.get("houses", []):
		var f := float(h.f)
		var y := _deck_at(f) + float(h.get("y", 0.0))
		var key := "wood" if bool(h.get("teak", false)) else "house"
		_box(Vector3(float(h.w), float(h.h), float(h.l)), f, 0.0, y + float(h.h) * 0.5, key)
		_box(Vector3(float(h.w) + 0.25, 0.12, float(h.l) + 0.25), f, 0.0, y + float(h.h) + 0.06, "wood")
		if float(h.l) > 12.0:
			_box(Vector3(1.6, 0.5, 3.0), f - float(h.l) * 0.25, 0.0, y + float(h.h) + 0.35, "wood")
	# A ferry's awning deck: canvas on stanchions over the deck on her saloon
	# roof, with a rail round it.
	var aw: Dictionary = rig.get("awning", {})
	if not aw.is_empty():
		var f := float(aw.f)
		var y := _deck_at(f) + float(aw.get("y", 0.0))
		var hw := float(aw.w) * 0.5
		var hl := float(aw.l) * 0.5
		_box(Vector3(float(aw.w), 0.06, float(aw.l)), f, 0.0, y + float(aw.h), "awning")
		for side: float in [-1.0, 1.0]:
			# The valance, scalloped by its stripes' shadow at a distance.
			_box(Vector3(0.03, 0.32, float(aw.l)), f, side * hw, y + float(aw.h) - 0.16, "awning")
			_box(Vector3(0.05, 0.05, float(aw.l)), f, side * (hw - 0.15), y + 0.95, "white")
			var k := 0.0
			while k <= float(aw.l) + 0.01:
				_box(Vector3(0.07, float(aw.h), 0.07), f - hl + k, side * (hw - 0.15), y + float(aw.h) * 0.5, "black")
				k += float(aw.l) / maxf(roundf(float(aw.l) / 3.0), 1.0)
	# Paddle boxes either side amidships, the wheels' arcs over the deck, a
	# sponson walk fore and aft of each.
	var pd: Dictionary = rig.get("paddles", {})
	if not pd.is_empty():
		var f := float(pd.f)
		var r := float(pd.r)
		var w := float(pd.w)
		var axle := _deck_at(f) - 0.2
		for side: float in [-1.0, 1.0]:
			var x0: float = side * (hull.beam * 0.5 + 0.05) + (0.0 if side > 0.0 else -w)
			_cyl(r, r, w, f, x0, axle, "pbox", _along(Vector3.RIGHT), null, 20)
			_box(Vector3(w, 0.12, r * 3.4), f, side * (hull.beam * 0.5 + w * 0.5), _deck_at(f) - 0.05, "wood")
			# The box's face: the line's name board and the vents' fan.
			_box(Vector3(0.05, r * 0.5, r * 1.1), f, side * (hull.beam * 0.5 + w + 0.02), axle + r * 0.45, "black")
	# Funnels, raked, with a black top and the line's band.
	for fn: Dictionary in rig.get("funnels", []):
		var f := float(fn.f)
		var r := float(fn.r)
		var hgt := float(fn.h)
		var foot := _foot_at(f) - 0.1
		var b := Basis(Vector3.RIGHT, float(fn.get("rake", 0.0)))
		_cyl(r, r * 1.04, hgt, f, 0.0, foot, "funnel", b)
		var up := b.y
		var at := func(t: float) -> Vector3: return Vector3(0.0, foot, -f) + up * hgt * t
		var p1: Vector3 = at.call(0.84)
		_cyl(r * 1.03, r * 1.03, hgt * 0.16, -p1.z, 0.0, p1.y, "black", b)
		var p2: Vector3 = at.call(0.6)
		_cyl(r * 1.03, r * 1.03, hgt * 0.1, -p2.z, 0.0, p2.y, "fband", b)
		_cyl(0.12, 0.12, hgt + 0.6, f - r - 0.5, 0.0, foot, "funnel", b)     # steam pipe
		for side: float in [-1.0, 1.0]:
			_cyl(0.28, 0.28, 2.4, f + r + 1.2, side * r * 1.3, foot, "funnel")  # cowls
			_sphere(0.42, f + r + 1.4, side * r * 1.3, foot + 2.5, "black", Vector3(1.0, 1.0, 0.4))
	# Boats: on the house roof of a steamer, on deck aft of a sailer.
	var nb := int(rig.get("boats", 0 if L < 25.0 else 1))
	for i in nb:
		var side := -1.0 if i % 2 == 0 else 1.0
		var bf := -L * 0.12 - float(i / 2) * 7.0 if rig.has("funnels") else -L * 0.28
		var sc := clampf(L / 70.0, 0.45, 1.0)
		var y := _foot_at(bf) + 0.5 * sc
		_sphere(1.0, bf, side * (hull.beam * 0.5 - 1.3 * sc) * (0.85 if rig.has("funnels") else 0.4), y, "boat", Vector3(0.85, 0.5, 3.2) * sc)
	# Cargo hatches and a companion on the sailers' decks.
	if not rig.has("funnels") and L > 15.0:
		for hf: float in [L * 0.18, -L * 0.05]:
			_box(Vector3(hull.beam * 0.32, 0.45, L * 0.09), hf, 0.0, _deck_at(hf) + 0.22, "wood")
		_box(Vector3(1.2, 0.9, 1.4), -L * 0.36, 0.0, _deck_at(-L * 0.36) + 0.45, "house")
	# The steam yacht's gilt trail boards at the clipper bow.
	if rig.has("funnels") and hull.bow_rake > 2.0:
		for side: float in [-1.0, 1.0]:
			var f := L * 0.5 - 2.0
			var y := _deck_at(f) - 0.55
			_box(Vector3(0.06, 0.35, 4.0), f - 0.5, side * (_side_at(f - 0.5, y) + 0.04), y, "brass", side * 0.12)
	# Gunports painted along the strake (merchant brigs and barques kept them).
	if rig.get("ports", false):
		var fs := clampf(hull.freeboard / 2.3, 0.4, 1.4)
		var f := -L * 0.36
		while f < L * 0.34:
			var y := _deck_at(f) - 0.46 * fs
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.05, 0.3 * fs, 0.42 * fs), f, side * (_side_at(f, y) + 0.04), y, "black")
			f += clampf(L * 0.075, 2.2, 4.0)
	# Oculi: the eyes on the bow of the Adriatic boats.
	if rig.get("eyes", false):
		for side: float in [-1.0, 1.0]:
			var f := L * 0.5 - L * 0.07
			var y: float = _deck_at(f) - hull.freeboard * 0.35
			var x := _side_at(f, y)
			_sphere(0.26 * clampf(L / 15.0, 0.6, 1.2), f, side * (x + 0.02), y, "white", Vector3(0.12, 0.8, 1.4))
			_sphere(0.12 * clampf(L / 15.0, 0.6, 1.2), f + 0.03, side * (x + 0.05), y, "black", Vector3(0.12, 1.0, 1.0))
	# Rudder: the luggers' great painted rudder hung on the stern.
	if not rig.has("funnels"):
		var af: float = hull.half_length_aft(0.0)
		var big := 1.6 if rig.get("eyes", false) else 1.0
		_box(Vector3(0.14, hull.draught * 1.15 * big, clampf(L * 0.07, 0.7, 2.2)), -af + 0.3, 0.0, -hull.draught * 0.42 * big + 0.3, "rudder")
	# Windlass and bitts on the foredeck; a capstan on a big ship.
	if L > 15.0:
		_cyl(0.3 * clampf(L / 40.0, 0.4, 1.0), 0.3 * clampf(L / 40.0, 0.4, 1.0), hull.beam * 0.35, L * 0.4, -hull.beam * 0.175, _deck_at(L * 0.4) + 0.45, "wood", _along(Vector3.RIGHT))

# --- the rig ----------------------------------------------------------------------

func _spar(a: Vector3, b: Vector3, r: float, key := "spar") -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = maxf(a.distance_to(b), 0.01)
	c.radial_segments = 6 if r > 0.06 else 4
	c.rings = 1
	_add(c, Transform3D(_along(b - a), (a + b) * 0.5), key)

## A sail cloth on four corners (head fore, head aft, foot aft, foot fore;
## d = c for a triangle), bellied by `belly` most in its middle.
func _cloth(a: Vector3, b: Vector3, c: Vector3, d: Vector3, belly: Vector3, square := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 6
	var nv := 6
	var grid: Array = []
	for j in nv + 1:
		var v := float(j) / nv
		var row: Array = []
		for i in nu + 1:
			var u := float(i) / nu
			var p: Vector3 = a.lerp(b, u).lerp(d.lerp(c, u), v)
			var w := sin(PI * u) * (sin(PI * 0.5 * v) * (1.0 - 0.3 * v) if square else sin(PI * v))
			row.append(p + belly * w)
		grid.append(row)
	for j in nv:
		for i in nu:
			var q := [[i, j], [i + 1, j], [i, j + 1], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			for ij: Array in q:
				st.set_uv(Vector2(float(ij[0]) / nu, float(ij[1]) / nv))
				st.add_vertex(grid[ij[1]][ij[0]])
	st.generate_normals()
	return st.commit()

func _sail_node(parent: Node3D, mesh: ArrayMesh, mat: Material, origin: Vector3) -> Node3D:
	var cloth := Node3D.new()
	cloth.position = origin
	parent.add_child(cloth)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = -origin
	cloth.add_child(mi)
	return cloth

func _rig(rig: Dictionary) -> void:
	var masts: Array = rig.get("masts", [])
	if masts.is_empty(): return
	var L: float = hull.length
	var bow_y := _deck_at(L * 0.49)
	var bow_f: float = hull.half_length_fwd(bow_y) - 0.4
	var bs := float(rig.get("bowsprit", 0.0))
	var bs_end := Vector3(0.0, bow_y + 0.3 + bs * 0.2, -(bow_f + bs))
	if bs > 0.0:
		_spar(Vector3(0.0, bow_y + 0.3, -(bow_f - bs * 0.3)), bs_end, clampf(bs * 0.018, 0.06, 0.25))
	var tops: Array[Vector3] = []
	for i in masts.size():
		var m: Dictionary = masts[i]
		var f := float(m.f)
		var h := float(m.h)
		var foot := _deck_at(f)
		var rake := float(m.get("rake", 0.04 if String(m.rig) != "pole" else 0.02))
		var up := Vector3(0.0, cos(rake), sin(rake))
		var base := Vector3(0.0, foot, -f)
		var at := func(t: float) -> Vector3: return base + up * h * t
		var r := clampf(h * 0.013, 0.07, 0.45)
		_spar(base + Vector3.DOWN * 0.3, at.call(1.0), r)
		if h > 18.0:
			_cyl(r * 1.5, r * 1.5, 0.35, -(at.call(0.62) as Vector3).z, 0.0, (at.call(0.62) as Vector3).y, "black")
		# Shrouds to the rail each side, a forestay to the bowsprit or stem.
		var half_b := _side_at(f, foot) * 0.95
		for side: float in [-1.0, 1.0]:
			for k in (3 if h > 18.0 else 1):
				_spar(at.call(0.8), Vector3(side * half_b, foot + 0.4, -f + 0.6 + k * 1.1), 0.025, "rope")
		var stay_to: Vector3 = bs_end if (i == 0 and bs > 0.0) else (Vector3(0.0, bow_y + 0.4, -bow_f) if i == 0 else tops[i - 1])
		_spar(at.call(0.97), stay_to, 0.025, "rope")
		tops.append(at.call(0.8))
		match String(m.rig):
			"square": _square(m, base, up, h)
			"gaff": _gaff(base, up, h, float(m.get("boom", hull.length * 0.3)), 0.72)
			"lug": _lug(base, h)
			"lateen": _lateen(base, h)
			"pole":
				_spar(at.call(0.7) + Vector3(-hull.beam * 0.3, 0.0, 0.0), at.call(0.7) + Vector3(hull.beam * 0.3, 0.0, 0.0), r * 0.5)
		if bool(m.get("spanker", false)): _gaff(base, up, h, float(hull.length) * 0.3, 0.5)
	# The jib, from the bowsprit end (or the stem) up the forestay.
	if rig.get("jib", false):
		var m0: Dictionary = masts[0]
		var f0 := float(m0.f)
		var head := Vector3(0.0, _deck_at(f0) + float(m0.h) * 0.78, -f0 - float(m0.h) * 0.78 * 0.04)
		var tack := bs_end if bs > 0.0 else Vector3(0.0, bow_y + 0.4, -bow_f)
		var clew := Vector3(0.0, _deck_at(f0) + 1.4, -(f0 + (absf(tack.z) - f0) * 0.3))
		var pivot := Node3D.new()
		pivot.name = "Jib"
		add_child(pivot)
		var mesh := _cloth(head, head, clew, tack, Vector3(0.6, 0.0, 0.0) * clampf(tack.distance_to(clew) * 0.08, 0.2, 1.6))
		var cloth := _sail_node(pivot, mesh, _mats.sail, Vector3.ZERO)
		rigs.append({"pivot": null, "cloth": cloth, "kind": "jib"})

## A square-rigged mast: yards from the course up to the royal, a sail
## below each, the whole of it braced about the mast.
func _square(m: Dictionary, base: Vector3, up: Vector3, h: float) -> void:
	var n := int(m.get("yards", 4))
	var pivot := Node3D.new()
	pivot.position = base
	add_child(pivot)
	var w0: float = hull.beam * 2.0
	var ys: Array[float] = []
	var ws: Array[float] = []
	for i in n:
		ys.append(h * lerpf(0.42, 0.95, float(i) / maxf(n - 1, 1)))
		ws.append(w0 * (1.0 - 0.14 * i))
	var yard_mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var c := up * ys[i] + Vector3(0.0, 0.0, -0.35)
		var cyl := CylinderMesh.new()
		cyl.top_radius = clampf(ws[i] * 0.006, 0.05, 0.22)
		cyl.bottom_radius = cyl.top_radius
		cyl.height = ws[i]
		cyl.radial_segments = 6
		cyl.rings = 1
		st.append_from(cyl, 0, Transform3D(_along(Vector3.RIGHT), c))
		var foot_y: float = ys[i - 1] + 0.3 if i > 0 else 2.2
		var fw: float = ws[i - 1] * 0.97 if i > 0 else ws[0] * 0.92
		var top_c: Vector3 = c + Vector3(0.0, -0.15, 0.0)
		var foot_c := up * foot_y + Vector3(0.0, 0.0, -0.35)
		var mesh := _cloth(top_c + Vector3(-ws[i] * 0.48, 0, 0), top_c + Vector3(ws[i] * 0.48, 0, 0), foot_c + Vector3(fw * 0.5, 0, 0), foot_c + Vector3(-fw * 0.5, 0, 0),
			Vector3(0.0, 0.0, -1.0) * ws[i] * 0.09, true)
		var cloth := _sail_node(pivot, mesh, _mats.sail, top_c)
		rigs.append({"pivot": pivot, "cloth": cloth, "kind": "square"})
	st.commit(yard_mesh)
	var yards := MeshInstance3D.new()
	yards.mesh = yard_mesh
	yards.material_override = _mats.spar
	pivot.add_child(yards)

## A gaff sail abaft the mast: boom along the foot, the gaff up at the peak,
## both swinging about the mast with the sheet.
func _gaff(base: Vector3, up: Vector3, h: float, boom: float, throat_t: float) -> void:
	var pivot := Node3D.new()
	pivot.position = base
	add_child(pivot)
	var tack := Vector3(0.0, 1.3, 0.35)
	var clew := Vector3(0.0, 1.6, boom)
	var throat := up * h * throat_t + Vector3(0.0, 0.0, 0.3)
	var g := clampf(boom * 0.72, 2.0, h * 0.55)
	var peak := throat + Vector3(0.0, sin(deg_to_rad(38.0)), cos(deg_to_rad(38.0))) * g
	var r := clampf(boom * 0.012, 0.05, 0.2)
	var spars := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ab: Array in [[tack, clew], [throat, peak]]:
		var cyl := CylinderMesh.new()
		cyl.top_radius = r
		cyl.bottom_radius = r
		cyl.height = (ab[0] as Vector3).distance_to(ab[1])
		cyl.radial_segments = 6
		cyl.rings = 1
		st.append_from(cyl, 0, Transform3D(_along((ab[1] as Vector3) - ab[0]), ((ab[0] as Vector3) + ab[1]) * 0.5))
	spars.mesh = st.commit()
	spars.material_override = _mats.spar
	pivot.add_child(spars)
	var mesh := _cloth(throat, peak, clew, tack, Vector3(1.0, 0.0, 0.0) * boom * 0.07)
	var cloth := _sail_node(pivot, mesh, _mats.sail, tack)
	rigs.append({"pivot": pivot, "cloth": cloth, "kind": "fore_aft"})

## A lug sail: the yard slung a third of the way along, crossing the mast,
## the painted cloth loose-footed.
func _lug(base: Vector3, h: float) -> void:
	var pivot := Node3D.new()
	pivot.position = base
	add_child(pivot)
	var ly := h * 0.72
	var tack := Vector3(0.0, 0.7, -ly * 0.16)
	var clew := Vector3(0.0, 0.9, ly * 0.74)
	var throat := Vector3(0.0, h * 0.62, -ly * 0.24)
	var peak := Vector3(0.0, h * 0.98, ly * 0.62)
	var spars := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.07
	cyl.height = throat.distance_to(peak) + 0.4
	cyl.radial_segments = 5
	cyl.rings = 1
	spars.mesh = cyl
	spars.transform = Transform3D(_along(peak - throat), (throat + peak) * 0.5)
	spars.material_override = _mats.spar
	pivot.add_child(spars)
	var mesh := _cloth(throat, peak, clew, tack, Vector3(1.0, 0.0, 0.0) * ly * 0.06)
	var cloth := _sail_node(pivot, mesh, _mats.lug, tack)
	rigs.append({"pivot": pivot, "cloth": cloth, "kind": "fore_aft"})

## A lateen: a long yard slanting up aft from low over the bow, a three-
## cornered sail under it.
func _lateen(base: Vector3, h: float) -> void:
	var pivot := Node3D.new()
	pivot.position = base
	add_child(pivot)
	var ly := h * 1.35
	var fore := Vector3(0.0, 0.9, -ly * 0.42)
	var peak := Vector3(0.0, h * 1.25, ly * 0.5)
	var clew := Vector3(0.0, 0.8, ly * 0.4)
	var spars := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.07
	cyl.height = fore.distance_to(peak)
	cyl.radial_segments = 5
	cyl.rings = 1
	spars.mesh = cyl
	spars.transform = Transform3D(_along(peak - fore), (fore + peak) * 0.5)
	spars.material_override = _mats.spar
	pivot.add_child(spars)
	var mesh := _cloth(fore, peak, clew, clew, Vector3(1.0, 0.0, 0.0) * ly * 0.06)
	var cloth := _sail_node(pivot, mesh, _mats.sail, clew)
	rigs.append({"pivot": pivot, "cloth": cloth, "kind": "fore_aft"})

# --- colours ----------------------------------------------------------------------

## The ensign on a staff at the stern and a pennant at the masthead: a
## red-white-red merchant flag, a yacht club's blue burgee.
func _vessel_flags(role: String) -> void:
	var L: float = hull.length
	var k := clampf(L / 60.0, 0.3, 1.0)
	var af: float = hull.half_length_aft(_deck_at(-L * 0.5))
	var stern := Vector3(0.0, _deck_at(-L * 0.5) + clampf(L * 0.06, 0.8, 4.0) + 0.6 * k, af - 0.3)
	_spar(Vector3(0.0, _deck_at(-L * 0.5), af - 0.5), stern + Vector3(0.0, 0.2, -0.2), 0.04, "spar")
	var rig: Dictionary = spec.get("rig", {})
	var masts: Array = rig.get("masts", [])
	# Mastheads, the main (the tallest), and the gaff's peak on the aftermost
	# fore-and-aft mast (the ensign's place under way).
	var heads: Array = []
	var main := 0
	var peak := Vector3.INF
	for i in masts.size():
		var m: Dictionary = masts[i]
		var f := float(m.f)
		var h := float(m.h)
		var rake := float(m.get("rake", 0.04 if String(m.rig) != "pole" else 0.02))
		heads.append(Vector3(0.0, _deck_at(f) + h * cos(rake) + 0.2, -f + h * sin(rake)))
		if h > float(masts[main].h) + 0.5: main = i
		if String(m.rig) == "gaff" or m.get("spanker", false):
			peak = Vector3(0.0, _deck_at(f) + h * 0.72, -f + h * 0.72 * sin(rake) + minf(float(m.get("boom", h * 0.3)) * 0.55, 8.0))
	var bow_y := _deck_at(L * 0.49)
	var stem := Vector3(0.0, bow_y + clampf(L * 0.03, 0.5, 2.5), -(hull.half_length_fwd(bow_y) - 0.6))
	var fore: Vector3 = heads[0] if not heads.is_empty() else stem
	var ball := Vector3(0.0, lerpf(bow_y, fore.y, 0.6), lerpf(stem.z, fore.z, 0.55))
	if role == "navy":
		var drop := float(masts[0].h) * 0.3 if not masts.is_empty() else 0.0
		var yard := fore + Vector3(hull.beam * 0.45, -drop, 0.0)
		navy_flags(stern, stem, peak if peak != Vector3.INF else stern, heads if not heads.is_empty() else [stern], main, yard, ball, maxf(k, 0.8))
		return
	var ens: Texture2D = FlagKit.yacht_ensign() if role == "yacht" else FlagKit.merchant_ensign()
	var esz := Vector2(clampf(L * 0.06, 0.8, 3.6), clampf(L * 0.04, 0.5, 2.3))
	var lv: Dictionary = _livery
	var a: Color = lv.get("funnel", lv.get("top", Color.BLACK))
	var b: Color = lv.get("boot", WHITE_C)
	var c: Color = lv.get("band", lv.get("bottom", Color.BLACK))
	if role == "fishing":
		_flag(ens, esz, stern, ["moored"])
		if not heads.is_empty():
			var top: Color = lv.get("top", Color(0.8, 0.2, 0.1))
			var vc := top if top.get_luminance() < 0.8 else Color(0.8, 0.2, 0.1)
			_flag(FlagKit.vane(vc), Vector2(clampf(L * 0.12, 0.8, 1.6), 0.22), heads[main], ["moored", "neutral", "battle"])
		set_flags("moored", Vector3(-5.0, 0.0, 0.0))
		return
	_flag(ens, esz, stern, ["moored"])
	_flag(ens, esz * 0.9, peak if peak != Vector3.INF else stern, ["neutral", "battle"])
	if not heads.is_empty():
		var hf: Texture2D = FlagKit.burgee(a if a.get_luminance() < 0.7 else BLUE_C, b) if role == "yacht" else FlagKit.house_flag(a, c, b)
		_flag(hf, Vector2(clampf(L * 0.04, 0.9, 2.4), clampf(L * 0.025, 0.6, 1.5)), heads[main], ["moored", "neutral", "battle"])
	flag_set.append({"node": FlagKit.ball(self, ball, clampf(L * 0.01, 0.3, 0.6)), "stances": ["moored"]})
	set_flags("moored", Vector3(-5.0, 0.0, 0.0))
