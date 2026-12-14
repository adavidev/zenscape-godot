extends Node3D
## The battlefield's scars: a shell crater where a shell lands (churned earth
## round a dark hole, its rim thrown up), a scorch round it, and a big burnt
## patch where a walker cooked off. They build up where the fighting is and
## stay (the oldest go first past CAP). Drawn as two MultiMeshes of ground
## decals laid flat on the ground's slope; the plants and grass under a
## crater are cleared (the `opened` signal, as trenches.gd's).

const CAP := 500

signal opened(cells: Array[Vector2i])

var map: RefCounted
var _craters: MultiMesh
var _scorch: MultiMesh
var _nc := 0
var _ns := 0
var _opened: Array[Vector2i] = []
var _open_t := 0.0

func setup(m: RefCounted) -> void:
	map = m
	_craters = _layer("Craters", _crater_texture(), 0.12)
	_scorch = _layer("Scorch", _scorch_texture(), 0.06)

func _layer(nm: String, tex: Texture2D, lift: float) -> MultiMesh:
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	# Hashed alpha: drawn in the opaque pass (no blending, no sorting, the
	# depth prepass culls what's hidden), which on the Air costs far less
	# than hundreds of blended, lit decals; the dither softens the edges.
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	mat.roughness = 1.0
	mat.render_priority = 1 if lift > 0.1 else 0
	q.material = mat
	var st := SurfaceTool.new()
	st.append_from(q, 0, Transform3D(Basis(), Vector3.UP * lift))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	mm.mesh = mesh
	mm.instance_count = CAP
	mm.visible_instance_count = 0
	mi.multimesh = mm
	add_child(mi)
	return mm

## A shell's mark at `at`: a crater `size` m across and a scorch round it.
func shell(at: Vector3, size := 3.5) -> void:
	_put(_craters, _nc, at, size * randf_range(0.85, 1.2))
	_nc += 1
	_craters.visible_instance_count = mini(_nc, CAP)
	_put(_scorch, _ns, at, size * randf_range(2.0, 2.8))
	_ns += 1
	_scorch.visible_instance_count = mini(_ns, CAP)
	var c: Vector2i = map.cell_at(at)
	for j in range(-1, 2):
		for i in range(-1, 2):
			_opened.append(c + Vector2i(i, j))

## A burnt patch (a cook-off, a wreck's fire).
func burn(at: Vector3, size := 16.0) -> void:
	_put(_scorch, _ns, at, size)
	_ns += 1
	_scorch.visible_instance_count = mini(_ns, CAP)

func _put(mm: MultiMesh, i: int, at: Vector3, size: float) -> void:
	# Laid on the ground's slope, turned at random.
	var e := 1.5
	var hx := float(map.ground_y(at.x + e, at.z)) - float(map.ground_y(at.x - e, at.z))
	var hz := float(map.ground_y(at.x, at.z + e)) - float(map.ground_y(at.x, at.z - e))
	var up := Vector3(-hx, 2.0 * e, -hz).normalized()
	var x := up.cross(Vector3.BACK).normalized()
	var z := x.cross(up).normalized()
	var b := Basis(x, up, z) * Basis(Vector3.UP, randf() * TAU)
	var p := Vector3(at.x, float(map.ground_y(at.x, at.z)), at.z)
	mm.set_instance_transform(i % CAP, Transform3D(b.scaled(Vector3(size, 1.0, size)), p))

func _process(delta: float) -> void:
	_open_t -= delta
	if _open_t <= 0.0 and not _opened.is_empty():
		_open_t = 3.0
		opened.emit(_opened.duplicate())
		_opened.clear()

func count() -> int:
	return mini(_nc, CAP)

static func _crater_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bumps: Array[float] = []
	for k in 12: bumps.append(rng.randf())
	for y in n:
		for x in n:
			var v := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var ang := atan2(v.y, v.x)
			var ragged := 1.0 + 0.12 * sin(ang * 5.0 + bumps[0] * 6.0) + 0.07 * sin(ang * 11.0 + bumps[1] * 6.0)
			var r := v.length() / ragged
			var grain := rng.randf() * 0.12
			var c: Color
			var a := 1.0
			if r < 0.42:
				# The hole: dark, wet earth.
				var k := r / 0.42
				c = Color(0.12, 0.09, 0.07).lerp(Color(0.24, 0.18, 0.13), k)
			elif r < 0.62:
				# The rim thrown up: lighter, sunlit spoil.
				c = Color(0.46, 0.36, 0.26)
			elif r < 1.0:
				# Clods and churned earth thinning out.
				var k := (r - 0.62) / 0.38
				c = Color(0.36, 0.28, 0.2)
				a = (1.0 - k) * (0.55 + 0.45 * float(rng.randf() < 1.0 - k))
			else:
				a = 0.0
				c = Color(0.3, 0.24, 0.18)
			c = c.darkened(grain)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _scorch_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in n:
		for x in n:
			var v := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var ang := atan2(v.y, v.x)
			var r := v.length() / (1.0 + 0.18 * sin(ang * 4.0 + 1.3) + 0.1 * sin(ang * 9.0))
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = a * a * (0.55 + rng.randf() * 0.25)
			img.set_pixel(x, y, Color(0.1, 0.085, 0.07, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
