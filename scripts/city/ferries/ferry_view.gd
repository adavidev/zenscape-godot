extends Node3D
## Draws the city's ferries (ferries.gd): each landing its booking office and
## waiting shelter on the shore and its timber stage on piles out to the
## T-head, with bollards and a lamp; each ferry her model (the ship kit's
## vessel_model.gd on her ship type's hull form), on the stocks beside the
## stage while she is built, then on the water: riding the swell (one sea
## read a frame, shared round the fleet), smoke as she works up, a wake under
## way near the eye.

const VesselModel = preload("res://scripts/ships/vessel_model.gd")
const HullForm = preload("res://scripts/ships/hull_form.gd")
const Wake = preload("res://scripts/ships/ship_wake.gd")
const Fleet = preload("res://scripts/city/ferries/ferries.gd")

const WAKE_NEAR := 1100.0
const PILE_EVERY := 3.2
const STAGE_W := 3.2

var fleet: RefCounted
var water := Callable()
var eye: Node3D
var sea_material: ShaderMaterial
var _ferries: Dictionary = {}    # id -> {model, wake, cradle, sea_y, sea_t, kind}
var _landings: Dictionary = {}   # dock id -> Node3D
var _rr := 0
var _t := 0.0
var _mats: Dictionary = {}

func setup(ferries: RefCounted, sea: Callable = Callable()) -> void:
	fleet = ferries
	water = sea
	_mats.timber = _std(Color(0.42, 0.33, 0.24), 0.9)
	_mats.pile = _std(Color(0.22, 0.18, 0.14), 0.95)
	_mats.deck = _std(Color(0.55, 0.47, 0.36), 0.92)
	_mats.stucco = _std(Color(0.86, 0.80, 0.68), 0.85)
	_mats.roof = _std(Color(0.62, 0.30, 0.20), 0.8)
	_mats.shutter = _std(Color(0.22, 0.38, 0.30), 0.7)
	_mats.iron = _std(Color(0.08, 0.08, 0.09), 0.5, 0.3)
	_mats.awning = _std(Color(0.88, 0.84, 0.74), 0.95)
	_mats.stripe = _std(Color(0.62, 0.22, 0.16), 0.95)
	_mats.glass = _std(Color(1.0, 0.86, 0.55), 0.3)
	(_mats.glass as StandardMaterial3D).emission_enabled = true
	(_mats.glass as StandardMaterial3D).emission = Color(1.0, 0.8, 0.45)
	(_mats.glass as StandardMaterial3D).emission_energy_multiplier = 1.5

static func _std(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _eye_at() -> Vector3:
	if eye == null: return Vector3.ZERO
	return eye.global_position if eye.is_inside_tree() else eye.position

func _sea(x: float, z: float) -> float:
	return float(water.call(x, z)) if water.is_valid() else float(fleet.map.sea_y)

func _process(dt: float) -> void:
	if fleet == null: return
	_t += dt
	_sync_landings()
	var e := _eye_at()
	var alive := {}
	var ships: Array = fleet.ships
	# One sea read a frame, round the fleet.
	if not ships.is_empty():
		_rr = (_rr + 1) % ships.size()
	for k in ships.size():
		var s: Dictionary = ships[k]
		var id := int(s.id)
		alive[id] = true
		var f: Dictionary = _ferries.get(id, {})
		if f.is_empty():
			f = _make(s)
			_ferries[id] = f
		var model: Node3D = f.model
		var p: Vector3 = s.pos
		var h := float(s.heading)
		if s.state == "hull":
			# On the stocks: her keel on the cradle, the model coming together.
			var b := float(s.build)
			model.visible = b > 0.05
			(f.cradle as Node3D).visible = true
			var hull: RefCounted = f.hull
			model.transform = Transform3D(Basis(Vector3.UP, h), p + Vector3(0.0, float(hull.draught) + 0.6, 0.0))
			(f.cradle as Node3D).transform = Transform3D(Basis(Vector3.UP, h), p)
			var fit: Node3D = model.get_node_or_null("Fittings")
			if fit != null: fit.visible = b > 0.6
			for sm: CPUParticles3D in model.smoke: sm.emitting = false
			continue
		(f.cradle as Node3D).visible = false
		model.visible = true
		for sm: CPUParticles3D in model.smoke: sm.emitting = true
		var fit2: Node3D = model.get_node_or_null("Fittings")
		if fit2 != null: fit2.visible = true
		if k == _rr: f.sea_y = _sea(p.x, p.z)
		var sy := float(f.get("sea_y", fleet.map.sea_y))
		f.sea_s = lerpf(float(f.get("sea_s", sy)), sy, minf(dt * 2.0, 1.0))
		var v := float(s.get("v", 0.0))
		# A gentle pitch and roll on the swell, and a little squat under way.
		var ph := float(id) * 1.7
		var roll := 0.018 * sin(_t * 0.9 + ph) + 0.01 * sin(_t * 1.7 + ph * 0.3)
		var pitch := 0.01 * sin(_t * 0.7 + ph * 1.3) - 0.004 * v
		var basis := Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
		model.transform = Transform3D(basis, Vector3(p.x, float(f.sea_s), p.z))
		model.set_steam(clampf(v / Fleet.V_SERVICE, 0.05, 1.0))
		var wake: Node = f.wake
		var near := p.distance_to(e) < WAKE_NEAR
		if near or v > 0.3:
			var hull2: RefCounted = f.hull
			var xf: Transform3D = model.transform
			var bow := xf * Vector3(0.0, 0.0, -hull2.half_length_fwd(0.0))
			var stern := xf * Vector3(0.0, 0.0, hull2.half_length_aft(0.0) - 1.5)
			wake.set("refresh", near)
			wake.track(dt, bow, stern, xf.basis.x, v if near else 0.0)
	for id: int in _ferries.keys():
		if alive.has(id): continue
		(_ferries[id].model as Node).queue_free()
		(_ferries[id].wake as Node).queue_free()
		(_ferries[id].cradle as Node).queue_free()
		_ferries.erase(id)

func _make(s: Dictionary) -> Dictionary:
	var sp: Dictionary = Fleet.spec_of(s)
	var hull: RefCounted = HullForm.make(sp.hull)
	var model := VesselModel.new()
	var lv: Array = sp.get("liveries", [{}])
	model.build_vessel(hull, sp, lv[(int(s.id) / 2) % lv.size()])
	var names: Array = sp.get("names", ["Ferry"])
	model.name = "Ferry%d" % int(s.id)
	model.set_meta("ship_name", String(names[(int(s.id) / 2) % names.size()]))
	add_child(model)
	var wake := Wake.new()
	wake.name = model.name + "Wake"
	wake.water = water
	wake.beam = float(hull.beam)
	wake.sea_rest = float(fleet.map.sea_y)
	if sea_material != null: wake.sea_material = sea_material
	add_child(wake)
	var cradle := _cradle(hull)
	add_child(cradle)
	return {"model": model, "wake": wake, "cradle": cradle, "hull": hull}

## The building ways: blocks and shores under her keel, sloping to the water.
func _cradle(hull: RefCounted) -> Node3D:
	var n := Node3D.new()
	n.name = "Stocks"
	var L := float(hull.length)
	var k := -L * 0.4
	while k <= L * 0.4:
		_box(n, Vector3(float(hull.beam) * 0.7, float(hull.draught) + 0.6, 0.6), Vector3(0.0, (float(hull.draught) + 0.6) * 0.5, k), _mats.timber)
		for side: float in [-1.0, 1.0]:
			var sh := _box(n, Vector3(0.25, float(hull.draught) + float(hull.freeboard), 0.25), Vector3(side * float(hull.beam) * 0.62, (float(hull.draught) + float(hull.freeboard)) * 0.5, k), _mats.timber)
			sh.rotation.z = side * 0.35
		k += 4.0
	# The ways: two long baulks down to the water.
	for side: float in [-1.0, 1.0]:
		_box(n, Vector3(0.5, 0.4, L * 1.1), Vector3(side * 1.4, 0.2, 0.0), _mats.timber)
	return n

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, r: float, h: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

## --- Landings ------------------------------------------------------------------------

func _sync_landings() -> void:
	var docks: Array = fleet.docks()
	for d: int in docks:
		if _landings.has(d): continue
		var n := _landing(d)
		if n != null:
			add_child(n)
			_landings[d] = n
	for d: int in _landings.keys():
		if docks.has(d): continue
		(_landings[d] as Node).queue_free()
		_landings.erase(d)

## A landing: the stage on piles from the shore out to the T-head (in a frame
## whose -z runs out to sea), the office and shelter on the shore.
func _landing(d: int) -> Node3D:
	var m: Dictionary = fleet.landing(d)
	if m.is_empty(): return null
	var map: RefCounted = fleet.map
	var sea := float(map.sea_y)
	var out: Vector3 = m.out
	var root := Node3D.new()
	root.name = "Landing%d" % d
	var yaw := atan2(-out.x, -out.z)
	var shore: Vector3 = m.shore
	var head: Vector3 = m.head
	var office: Vector3 = m.office
	root.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(shore.x, sea, shore.z))
	var len := maxf(Vector2(head.x - shore.x, head.z - shore.z).length(), 6.0)
	var deck_y := 1.9
	var back := 4.0
	# The stage: plank deck, stringers, piles in pairs, a rail each side.
	_box(root, Vector3(STAGE_W, 0.2, len + back), Vector3(0.0, deck_y, -(len - back) * 0.5), _mats.deck)
	var z := back
	while z > -len:
		for side: float in [-1.0, 1.0]:
			var x := side * (STAGE_W * 0.5 - 0.15)
			var w: Vector3 = root.transform * Vector3(x, 0.0, z)
			var foot := minf(map.ground_y(w.x, w.z), sea) - sea
			var ph := deck_y - foot + 0.4
			_cyl(root, 0.16, ph, Vector3(x, foot + ph * 0.5 - 0.2, z), _mats.pile)
			_box(root, Vector3(0.06, 0.06, PILE_EVERY), Vector3(side * STAGE_W * 0.5, deck_y + 1.0, z - PILE_EVERY * 0.5), _mats.timber)
			_box(root, Vector3(0.08, 1.0, 0.08), Vector3(side * STAGE_W * 0.5, deck_y + 0.5, z), _mats.timber)
		z -= PILE_EVERY
	# The T-head: along the shore, its face to the sea, fendered piles.
	var hl := Fleet.HEAD_LEN
	_box(root, Vector3(hl, 0.24, 4.0), Vector3(0.0, deck_y, -len - 1.0), _mats.deck)
	var x2 := -hl * 0.5
	while x2 <= hl * 0.5 + 0.01:
		for zz: float in [-len + 0.8, -len - 2.8]:
			var w2: Vector3 = root.transform * Vector3(x2, 0.0, zz)
			var foot2 := minf(map.ground_y(w2.x, w2.z), sea) - sea
			var ph2 := deck_y - foot2 + 0.5
			_cyl(root, 0.2, ph2, Vector3(x2, foot2 + ph2 * 0.5 - 0.2, zz), _mats.pile)
		x2 += 2.6
	for bx: float in [-hl * 0.4, 0.0, hl * 0.4]:
		_cyl(root, 0.18, 0.5, Vector3(bx, deck_y + 0.35, -len - 2.6), _mats.iron)
	# A lamp on the head.
	_cyl(root, 0.06, 3.6, Vector3(hl * 0.5 - 0.6, deck_y + 1.8, -len - 0.2), _mats.iron)
	_box(root, Vector3(0.36, 0.5, 0.36), Vector3(hl * 0.5 - 0.6, deck_y + 3.8, -len - 0.2), _mats.glass)
	# The office on the shore: stucco, a hipped tile roof, green shutters,
	# and a striped awning over the waiting bench toward the stage.
	var off := Node3D.new()
	off.name = "Office"
	off.top_level = true
	var gy: float = maxf(map.ground_y(office.x, office.z), sea)
	off.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(office.x, gy, office.z))
	_box(off, Vector3(4.6, 3.4, 3.6), Vector3(0.0, 1.7, 0.0), _mats.stucco)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(5.2, 1.3, 4.2)
	roof.mesh = pm
	roof.material_override = _mats.roof
	roof.position = Vector3(0.0, 4.05, 0.0)
	off.add_child(roof)
	for sx: float in [-1.2, 1.2]:
		_box(off, Vector3(0.8, 1.3, 0.08), Vector3(sx, 1.9, -1.82), _mats.shutter)
	_box(off, Vector3(1.0, 2.2, 0.08), Vector3(0.0, 1.1, -1.82), _mats.timber)
	_box(off, Vector3(1.6, 0.4, 0.06), Vector3(0.0, 2.95, -1.84), _mats.iron)
	# The awning on iron posts, striped.
	for i in 5:
		_box(off, Vector3(1.0, 0.05, 2.4), Vector3(-2.0 + i * 1.0, 3.0 - 0.15, -3.0), _mats.stripe if i % 2 == 0 else _mats.awning)
	for sx2: float in [-2.3, 2.3]:
		_cyl(off, 0.05, 2.9, Vector3(sx2, 1.45, -4.1), _mats.iron)
	_box(off, Vector3(3.6, 0.12, 0.5), Vector3(0.0, 0.5, -3.2), _mats.timber)
	root.add_child(off)
	return root
