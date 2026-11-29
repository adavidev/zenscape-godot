extends Node3D
## Draws the fleet (airships.gd): each ship a little code-built airship (a
## canvas envelope, a wooden gondola, tail fins and a turning propeller), a
## hull on the stocks as its ribs and gondola, and a mooring mast on every
## dock. Ships are few, so each is its own node; masts are one MultiMesh.

const SHIP_LEN := 24.0

var fleet: RefCounted
var _ships: Dictionary = {}     # ship id -> Node3D
var _masts: MultiMeshInstance3D
var _mats: Dictionary = {}
var _t := 0.0

func setup(airships: RefCounted) -> void:
	fleet = airships
	_mats.canvas = _mat(Color(0.93, 0.88, 0.76), 0.85)
	_mats.stripe = _mat(Color(0.72, 0.28, 0.22), 0.8)
	_mats.wood = _mat(Color(0.45, 0.30, 0.19), 0.9)
	_mats.rib = _mat(Color(0.62, 0.47, 0.30), 0.9)
	_mats.brass = _mat(Color(0.78, 0.64, 0.32), 0.4)
	_masts = MultiMeshInstance3D.new()
	_masts.name = "Masts"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.6
	cyl.height = 1.0
	mm.mesh = cyl
	_masts.multimesh = mm
	_masts.material_override = _mats.wood
	add_child(_masts)

func _process(delta: float) -> void:
	if fleet == null: return
	_t += delta
	var seen := {}
	for s: Dictionary in fleet.ships:
		var id := int(s.id)
		seen[id] = true
		var n: Node3D = _ships.get(id)
		if n == null:
			n = _make_ship()
			n.name = "Airship%d" % id
			add_child(n)
			_ships[id] = n
		_pose(n, s, delta)
	for id: int in _ships.keys():
		if not seen.has(id):
			(_ships[id] as Node3D).queue_free()
			_ships.erase(id)
	_draw_masts()

func _pose(n: Node3D, s: Dictionary, delta: float) -> void:
	var p: Vector3 = s.pos
	var hull := String(s.state) == "hull"
	var bob := 0.0
	if s.state == "moored" or hull: bob = sin(_t * 1.3 + float(s.id)) * 0.5
	n.position = p + Vector3.UP * bob
	n.basis = Basis(Vector3.UP, float(s.heading))
	var build := float(s.build) if hull else 1.0
	(n.get_node("Envelope") as Node3D).visible = not hull
	var ribs: Node3D = n.get_node("Ribs")
	ribs.visible = hull
	if hull:
		var k := 0
		for r: Node3D in ribs.get_children():
			r.visible = float(k) / ribs.get_child_count() < build
			k += 1
	# The propeller turns while it flies.
	var spin := 14.0 if s.state != "moored" and not hull else 0.8
	var prop: Node3D = n.get_node("Prop")
	prop.rotate_object_local(Vector3.BACK, spin * delta)

func _make_ship() -> Node3D:
	var root := Node3D.new()
	var env := Node3D.new()
	env.name = "Envelope"
	root.add_child(env)
	var body := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 20
	sph.rings = 10
	body.mesh = sph
	body.scale = Vector3(4.6, 4.6, SHIP_LEN * 0.5)
	body.material_override = _mats.canvas
	env.add_child(body)
	var band := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 4.45
	tor.outer_radius = 4.85
	band.mesh = tor
	band.rotation_degrees = Vector3(90, 0, 0)
	band.position.z = -2.0
	band.material_override = _mats.stripe
	env.add_child(band)
	# Tail fins: two upright, two flat.
	for k in 4:
		var fin := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.25, 3.4, 4.2)
		fin.mesh = b
		fin.material_override = _mats.stripe
		fin.position = Vector3(0, 0, SHIP_LEN * 0.4)
		fin.rotation.z = PI * 0.5 * k
		fin.translate_object_local(Vector3(0, 3.6, 0))
		env.add_child(fin)
	# Ribs, shown while it's a hull on the stocks.
	var ribs := Node3D.new()
	ribs.name = "Ribs"
	root.add_child(ribs)
	for k in 8:
		var r := MeshInstance3D.new()
		var t := TorusMesh.new()
		var z := -SHIP_LEN * 0.42 + k * SHIP_LEN * 0.12
		var rad := 4.6 * sqrt(maxf(1.0 - pow(z / (SHIP_LEN * 0.5), 2.0), 0.05))
		t.inner_radius = rad - 0.2
		t.outer_radius = rad
		r.mesh = t
		r.rotation_degrees = Vector3(90, 0, 0)
		r.position.z = z
		r.material_override = _mats.rib
		ribs.add_child(r)
	var keel := MeshInstance3D.new()
	var kb := BoxMesh.new()
	kb.size = Vector3(0.4, 0.4, SHIP_LEN * 0.9)
	keel.mesh = kb
	keel.position.y = 4.4
	keel.material_override = _mats.rib
	ribs.add_child(keel)
	# The gondola under it, on struts.
	var gon := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(2.6, 1.8, 7.5)
	gon.mesh = gb
	gon.position = Vector3(0, -6.2, -1.0)
	gon.material_override = _mats.wood
	root.add_child(gon)
	for z in [-4.0, 2.0]:
		for x in [-1.0, 1.0]:
			var st := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.12, 2.2, 0.12)
			st.mesh = sb
			st.position = Vector3(x, -4.4, z)
			st.material_override = _mats.wood
			root.add_child(st)
	var prop := Node3D.new()
	prop.name = "Prop"
	prop.position = Vector3(0, -6.2, 3.3)
	root.add_child(prop)
	for k in 2:
		var blade := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.3, 2.6, 0.12)
		blade.mesh = bb
		blade.rotation.z = PI * 0.5 * k
		blade.material_override = _mats.brass
		prop.add_child(blade)
	return root

func _draw_masts() -> void:
	var d: Array[int] = fleet.docks()
	var mm := _masts.multimesh
	if mm.instance_count != d.size(): mm.instance_count = d.size()
	for k in d.size():
		var top: Vector3 = fleet.moor_pos(d[k])
		# A tower from the dock up to the moored gondola's keel.
		var h: float = fleet.MOOR_LIFT - 7.1
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1, h, 1)), top + Vector3(0, -fleet.MOOR_LIFT + h * 0.5, 0)))

static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m
