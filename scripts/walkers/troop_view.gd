extends Node3D
## Infantry drawn as MultiMeshes, one per side and kind: riflemen in 1890s
## field kit (ours: navy-blue tunic, white sun helmet; the rival's: grey
## with a dark spiked helmet), sappers with a spade instead of a rifle.
## Field graves (a wooden cross where one fell, after FactoriRTS) in one more.

const GRAVES := 240

var _mm := {}     # "side:kind" -> MultiMesh
var _graves: MultiMesh
var _grave_n := 0

## Each side's tunic when a war names one (an island nation's colour), else null.
var _tunics: Array = [null, null]

## A war's tunics (walkers.gd start_war): null keeps the side's own.
func set_tunics(a: Variant, b: Variant) -> void:
	if a == _tunics[0] and b == _tunics[1]: return
	_tunics = [a, b]
	for side in 2:
		for kind: String in ["rifle", "sapper"]:
			var mm: MultiMesh = _mm.get("%d:%s" % [side, kind])
			if mm != null: mm.mesh = _soldier(side, kind, _tunics[side])

func _ready() -> void:
	for side in 2:
		for kind: String in ["rifle", "sapper"]:
			var mi := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _soldier(side, kind, _tunics[side])
			mi.multimesh = mm
			add_child(mi)
			_mm["%d:%s" % [side, kind]] = mm
	var gi := MultiMeshInstance3D.new()
	_graves = MultiMesh.new()
	_graves.transform_format = MultiMesh.TRANSFORM_3D
	_graves.mesh = _cross()
	_graves.instance_count = GRAVES
	_graves.visible_instance_count = 0
	gi.multimesh = _graves
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)

## Draws every living soldier: `units` the army's list; `t` a clock for the step.
func draw(units: Array, t: float) -> void:
	var lists := {}
	for k: String in _mm: lists[k] = []
	for u: Dictionary in units:
		if u.kind == "walker" or u.dead: continue
		var key := "%d:%s" % [int(u.side), u.kind]
		var b := Basis(Vector3.UP, float(u.yaw))
		var p: Vector3 = u.pos
		var phase := float(u.id) * 1.7
		if (u.vel as Vector3).length() > 0.3:
			p.y += absf(sin(t * 9.0 + phase)) * 0.12
		if u.get("digging", false):
			b = b * Basis(Vector3.RIGHT, -0.35 - 0.35 * absf(sin(t * 5.0 + phase)))
		if u.get("cover", false): p.y -= 1.05
		lists[key].append(Transform3D(b, p))
	for k: String in lists:
		var mm: MultiMesh = _mm[k]
		var list: Array = lists[k]
		if mm.instance_count < list.size():
			mm.instance_count = maxi(list.size() + 16, mm.instance_count * 2)
		mm.visible_instance_count = list.size()
		for i in list.size(): mm.set_instance_transform(i, list[i])

func grave(at: Vector3, yaw: float) -> void:
	var i := _grave_n % GRAVES
	_grave_n += 1
	var lean := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, randf_range(-0.2, 0.2))
	_graves.set_instance_transform(i, Transform3D(lean, at))
	_graves.visible_instance_count = mini(_grave_n, GRAVES)

static func _soldier(side: int, kind: String, tint: Variant = null) -> ArrayMesh:
	var tunic: Color = tint if tint is Color else (Color(0.2, 0.23, 0.36) if side == 0 else Color(0.42, 0.43, 0.4))
	var trousers := Color(0.1, 0.1, 0.12) if side == 0 else Color(0.3, 0.3, 0.3)
	var helmet := Color(0.92, 0.9, 0.82) if side == 0 else Color(0.12, 0.12, 0.12)
	var skin := Color(0.78, 0.6, 0.47)
	var wood := Color(0.42, 0.28, 0.16)
	var steel := Color(0.25, 0.25, 0.27)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.36, 0.85, 0.24), Vector3(0.0, 0.43, 0.0), trousers)
	_box(st, Vector3(0.48, 0.62, 0.3), Vector3(0.0, 1.16, 0.0), tunic)
	_box(st, Vector3(0.5, 0.08, 0.32), Vector3(0.0, 0.88, 0.0), Color(0.85, 0.82, 0.72) if side == 0 else Color(0.2, 0.2, 0.18))   # belt
	_sphere(st, 0.13, Vector3(0.0, 1.6, 0.0), skin)
	if side == 0:
		_cyl(st, 0.13, 0.22, 0.2, Vector3(0.0, 1.66, 0.0), helmet)       # the sun helmet
		_cyl(st, 0.24, 0.24, 0.03, Vector3(0.0, 1.66, 0.0), helmet)
	else:
		_cyl(st, 0.12, 0.15, 0.16, Vector3(0.0, 1.66, 0.0), helmet)
		_cyl(st, 0.0, 0.03, 0.14, Vector3(0.0, 1.82, 0.0), Color(0.7, 0.6, 0.3))   # the spike
	if kind == "rifle":
		var b := Basis(Vector3.RIGHT, -0.5)
		_box(st, Vector3(0.05, 1.15, 0.06), Vector3(0.2, 1.15, -0.1), wood, b)
		_box(st, Vector3(0.03, 0.5, 0.03), Vector3(0.2, 1.6, -0.38), steel, b)
	else:
		var b := Basis(Vector3.RIGHT, 0.4)
		_box(st, Vector3(0.05, 1.0, 0.05), Vector3(-0.22, 1.0, 0.1), wood, b)
		_box(st, Vector3(0.2, 0.28, 0.03), Vector3(-0.22, 0.5, -0.1), steel, b)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, painted())
	return mesh

## The walkers' painted look on vertex colours.
static func painted() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/walker_paint.gdshader")
	m.set_shader_parameter("use_vcol", 1.0)
	m.set_shader_parameter("grime", 0.2)
	return m

static func _cross() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color(0.45, 0.34, 0.22)
	_box(st, Vector3(0.08, 1.0, 0.08), Vector3(0.0, 0.5, 0.0), wood)
	_box(st, Vector3(0.5, 0.08, 0.08), Vector3(0.0, 0.75, 0.0), wood)
	_box(st, Vector3(0.6, 0.12, 1.1), Vector3(0.0, 0.03, 0.2), Color(0.38, 0.29, 0.2))   # the mound
	st.generate_normals()
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	mesh.surface_set_material(0, m)
	return mesh

static func _box(st: SurfaceTool, size: Vector3, at: Vector3, c: Color, b := Basis()) -> void:
	var m := BoxMesh.new()
	m.size = size
	_append(st, m, Transform3D(b, at), c)

static func _sphere(st: SurfaceTool, r: float, at: Vector3, c: Color) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	_append(st, m, Transform3D(Basis(), at), c)

static func _cyl(st: SurfaceTool, rt: float, rb: float, h: float, at: Vector3, c: Color) -> void:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	_append(st, m, Transform3D(Basis(), at + Vector3.UP * h * 0.5), c)

static func _append(st: SurfaceTool, m: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
	var a := m.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_color(c)
		st.add_vertex(xf * v[i])
