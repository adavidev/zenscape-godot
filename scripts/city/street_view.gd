extends Node3D
## Draws the street net (street_net.gd): one mesh per street (a paved ribbon
## on the ground, stone steps where it is stairs), lamps as two MultiMeshes
## (posts, and heads that glow when lit) with a small pool of real lights on
## the lit lamps nearest the camera. Also draws the street being drawn.
## Each street is paved in its island style's way (street_styles.gd): flags,
## kalderimi, rissëu or basalt setts, stone by stone.

const Net = preload("res://scripts/city/street_net.gd")
const Styles = preload("res://scripts/city/street_styles.gd")
const PAVE := Color(0.80, 0.76, 0.68)
const STEP := Color(0.86, 0.83, 0.76)
const LIGHTS := 12

var net: RefCounted
var _streets: Dictionary = {}   # id -> MeshInstance3D
var _posts: MultiMeshInstance3D
var _heads_lit: MultiMeshInstance3D
var _heads_dark: MultiMeshInstance3D
var _lights: Array[OmniLight3D] = []
var _preview: MeshInstance3D
var _pave_mat: StandardMaterial3D
var _preview_mat: StandardMaterial3D
var _dirty := true

func setup(street_net: RefCounted) -> void:
	net = street_net
	net.changed.connect(func() -> void: _dirty = true)
	net.sim.lamps_changed.connect(func() -> void: _dirty = true)
	_pave_mat = StandardMaterial3D.new()
	_pave_mat.vertex_color_use_as_albedo = true
	_pave_mat.roughness = 0.95
	_preview_mat = StandardMaterial3D.new()
	_preview_mat.vertex_color_use_as_albedo = true
	_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_mat.no_depth_test = true
	var post := CylinderMesh.new()
	post.top_radius = 0.06
	post.bottom_radius = 0.09
	post.height = 3.2
	_posts = _multi("LampPosts", post, _flat(Color(0.18, 0.17, 0.16)))
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	var lit := _flat(Color(1.0, 0.85, 0.55))
	lit.emission_enabled = true
	lit.emission = Color(1.0, 0.75, 0.4)
	lit.emission_energy_multiplier = 4.0
	_heads_lit = _multi("LampsLit", head, lit)
	_heads_dark = _multi("LampsDark", head, _flat(Color(0.35, 0.33, 0.30)))
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.5)
		l.light_energy = 1.6
		l.omni_range = 11.0
		l.visible = false
		add_child(l)
		_lights.append(l)
	_preview = MeshInstance3D.new()
	_preview.name = "StreetPreview"
	_preview.material_override = _preview_mat
	add_child(_preview)

func _process(_delta: float) -> void:
	if _dirty: rebuild()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null: _place_lights(cam.global_position)

func rebuild() -> void:
	_dirty = false
	for id: int in _streets.keys():
		if not net.streets.has(id):
			(_streets[id] as Node).queue_free()
			_streets.erase(id)
	for id: int in net.streets:
		if _streets.has(id): continue
		var s: Dictionary = net.streets[id]
		var mi := MeshInstance3D.new()
		mi.name = "Street%d" % id
		mi.mesh = paved_mesh(s.path, s.stairs, String(s.get("style", Styles.DEFAULT)), int(id))
		mi.material_override = _pave_mat
		add_child(mi)
		_streets[id] = mi
	var all: Array = net.sim.lamps
	var lit_n := 0
	for l: Dictionary in all:
		if l.lit: lit_n += 1
	_posts.multimesh.instance_count = all.size()
	_heads_lit.multimesh.instance_count = lit_n
	_heads_dark.multimesh.instance_count = all.size() - lit_n
	var li := 0
	var di := 0
	for n in all.size():
		var at: Vector3 = all[n].pos
		_posts.multimesh.set_instance_transform(n, Transform3D(Basis(), at + Vector3.UP * 1.6))
		var head := Transform3D(Basis(), at + Vector3.UP * 3.3)
		if all[n].lit:
			_heads_lit.multimesh.set_instance_transform(li, head)
			li += 1
		else:
			_heads_dark.multimesh.set_instance_transform(di, head)
			di += 1

## The street being drawn: green when it can be built, red when not.
func show_preview(path: PackedVector3Array, stairs: PackedByteArray, ok: bool) -> void:
	if path.size() < 2:
		_preview.mesh = null
		return
	var c := Color(0.3, 0.9, 0.4, 0.55) if ok else Color(0.95, 0.25, 0.2, 0.55)
	_preview.mesh = street_mesh(path, stairs, c, c.lightened(0.2), 0.12)

func hide_preview() -> void:
	_preview.mesh = null

## A ribbon along `path`, WIDTH wide, lifted `lift` m; stair segments become
## steps of STEP_RISE with a riser at each.
static func street_mesh(path: PackedVector3Array, stairs: PackedByteArray, pave: Color, step: Color, lift := 0.06) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := Net.WIDTH * 0.5
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
		if dir.length() < 0.001: continue
		dir = dir.normalized()
		var across := Vector3(-dir.z, 0.0, dir.x) * half
		if stairs[i] == 0:
			# Widen the join a little so turns don't open gaps.
			var a2 := a - dir * 0.1
			_quad(st, a2 - across + Vector3.UP * lift, a2 + across + Vector3.UP * lift, b + across + Vector3.UP * lift, b - across + Vector3.UP * lift, pave)
		else:
			_steps(st, a, b, across, lift, step)
	st.generate_normals()
	return st.commit()

## A street paved stone by stone in `style` (street_styles.gd): a joint bed,
## stones inset over it in courses (staggered as laid), kerbs on the edges, and
## on stairs treads with their own nosing and risers.
static func paved_mesh(path: PackedVector3Array, stairs: PackedByteArray, style: String, seed: int, lift := 0.06) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sty: Dictionary = Styles.of(style)
	var half := Net.WIDTH * 0.5
	var tile: Vector2 = sty.tile
	var joint: float = sty.joint
	var kerb: float = sty.kerb
	var inner := half - kerb
	var cols := maxi(1, roundi(inner * 2.0 / tile.y))
	var cw := inner * 2.0 / cols
	var u := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var run := dir.length()
		if run < 0.001: continue
		dir /= run
		var side := Vector3(-dir.z, 0.0, dir.x)
		var across := side * half
		if stairs[i] != 0:
			_steps(st, a, b, across, lift, sty.tread, sty.riser, sty.nose)
			u += run
			continue
		var a2 := a - (b - a) * (0.1 / run)
		var up := Vector3.UP * lift
		_quad(st, a2 - across + up, a2 + across + up, b + across + up, b - across + up, sty.bed)
		if kerb > 0.0:
			var k_up := Vector3.UP * (lift + 0.03)
			var kin := side * inner
			_quad(st, a2 - across + k_up, a2 - kin + k_up, b - kin + k_up, b - across + k_up, sty.kerb_col)
			_quad(st, a2 + kin + k_up, a2 + across + k_up, b + across + k_up, b + kin + k_up, sty.kerb_col)
		# The stones of this stretch, course by course.
		var s_up := Vector3.UP * (lift + 0.015)
		var u0 := u - 0.1
		var u1 := u + run
		for j in cols:
			var va := -inner + j * cw
			var vb := va + cw
			var shift := Styles._hash(j, 0, seed) * tile.x * float(sty.jitter) + (tile.x * 0.5 if j % 2 == 1 else 0.0)
			var n0 := floori((u0 - shift) / tile.x)
			var n1 := floori((u1 - shift) / tile.x)
			for n in range(n0, n1 + 1):
				var ta := n * tile.x + shift
				var tb := ta + tile.x
				var ca := maxf(ta + joint * 0.5, u0)
				var cb := minf(tb - joint * 0.5, u1)
				if cb <= ca: continue
				var col := Styles.stone(sty, n, j, cols, seed)
				# Along the slope, not level from `a`, or the stones sink under the bed.
				var pa := a + (b - a) * ((ca - u) / run)
				var pb := a + (b - a) * ((cb - u) / run)
				var sa := side * (va + joint * 0.5)
				var sb := side * (vb - joint * 0.5)
				_quad(st, pa + sa + s_up, pa + sb + s_up, pb + sb + s_up, pb + sa + s_up, col)
		u += run
	st.generate_normals()
	return st.commit()

static func _steps(st: SurfaceTool, a: Vector3, b: Vector3, across: Vector3, lift: float, col: Color, riser := Color(0, 0, 0, 0), nose := Color(0, 0, 0, 0)) -> void:
	var rise := b.y - a.y
	var n := maxi(1, roundi(absf(rise) / Net.STEP_RISE))
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var down := col.darkened(0.25) if riser.a == 0.0 else riser
	var edge_col := col if nose.a == 0.0 else nose
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		# Each tread sits at the higher of its two ends, so the climb reads as steps.
		var y := a.y + rise * (t1 if rise > 0.0 else t0) + lift
		var p0 := Vector3(a.x, y, a.z) + flat * t0
		var p1 := Vector3(a.x, y, a.z) + flat * t1
		_quad(st, p0 - across, p0 + across, p1 + across, p1 - across, col)
		# The tread's nosing: a strip along its front edge in its own stone.
		if edge_col != col:
			var front := p1 if rise > 0.0 else p0
			var back := p0 if rise > 0.0 else p1
			var f2 := front.lerp(back, minf(0.12 / maxf(front.distance_to(back), 0.01), 0.5)) + Vector3.UP * 0.005
			var f1 := front + Vector3.UP * 0.005
			if rise > 0.0: _quad(st, f2 - across, f2 + across, f1 + across, f1 - across, edge_col)
			else: _quad(st, f1 - across, f1 + across, f2 + across, f2 - across, edge_col)
		# The riser down to the step below (or up from it, going down).
		var below := y - absf(rise) / n
		var edge := p0 if rise > 0.0 else p1
		var e_lo := Vector3(edge.x, below, edge.z)
		if rise > 0.0: _quad(st, e_lo - across, e_lo + across, edge + across, edge - across, down)
		else: _quad(st, edge - across, edge + across, e_lo + across, e_lo - across, down)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)

func _place_lights(eye: Vector3) -> void:
	var lit: Array = []
	for l: Dictionary in net.sim.lamps:
		if l.lit: lit.append(l)
	lit.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x.pos as Vector3).distance_squared_to(eye) < (y.pos as Vector3).distance_squared_to(eye))
	for i in _lights.size():
		var on := i < lit.size()
		_lights[i].visible = on
		if on: _lights[i].global_position = (lit[i].pos as Vector3) + Vector3.UP * 3.1

func _multi(n: String, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi

static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m
