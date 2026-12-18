extends Node3D
## A breaker split by the feet of the Drums. The squeeze throws water up
## the inside walls, with smaller deflections around the outer toes.
const SPRAY := preload("res://shaders/drums_impact.gdshader")
const THRESHOLD := 1.0
const COOLDOWN := 4.5
const LIFE := 8.0
const ACROSS := 24
const ALONG := 12

# x, z of the strike, launch velocity, width of the lip, delay.
const FANS := [
	[-14,  8, Vector3(-9, 31, -4), 13, 0.12],
	[-21,  3, Vector3(-3, 24,  3),  9, 0.38],
	[ -7, 12, Vector3(-6, 24, -5), 13, 0.24],
	[ -3,  3, Vector3( 1, 21, -6), 14, 0.42],
	[  3,  9, Vector3(-5, 20,  4), 14, 0.03],
	[ 10,  8, Vector3( 8, 21, -3), 10, 0.22],
	[ 19,  5, Vector3( 6, 27, -1),  9, 0.35],
	[ 22, 16, Vector3( 6, 15,  5), 10, 0.08],
	[-29, 18, Vector3(-5, 14,  4), 13, 0.03],
	[-45, 27, Vector3(-7, 13,  4), 14, 0.00],
	[-80, 35, Vector3(-4, 11,  5), 22, 0.21],
	[ 46, 29, Vector3( 6, 12,  4), 16, 0.04],
	[ 79, 34, Vector3( 6, 10,  4), 22, 0.16],
]

var _previous := -INF
var _age := LIFE
var _active := 0
var _plumes: Array[MeshInstance3D] = []

func setup(centre: Vector3) -> void:
	global_position = centre
	var noise := FastNoiseLite.new()
	noise.frequency = 0.048
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	var mesh := _build()
	# Let the fine mist from the last strike stay up through the next one.
	for i in 2:
		var plume := MeshInstance3D.new()
		plume.mesh = mesh
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.custom_aabb = AABB(Vector3(-150, -8, -85), Vector3(300, 80, 175))
		var material := ShaderMaterial.new()
		material.shader = SPRAY
		material.render_priority = 8
		material.set_shader_parameter("froth", texture)
		plume.material_override = material
		plume.visible = false
		add_child(plume)
		_plumes.append(plume)

func step(delta: float, crest: float) -> void:
	_age += delta
	for plume in _plumes:
		if plume.visible:
			var material := plume.material_override as ShaderMaterial
			var age: float = material.get_shader_parameter("age") + delta
			plume.visible = age < LIFE
			material.set_shader_parameter("age", age)
	if _age >= COOLDOWN and _previous < THRESHOLD and crest >= THRESHOLD:
		var rise := (crest - _previous) / maxf(0.001, delta)
		burst(clampf(0.42 + rise * 0.12, 0.42, 1.0))
	_previous = crest

func burst(strength: float) -> void:
	_age = 0.0
	_active = 1 - _active
	var plume := _plumes[_active]
	var material := plume.material_override as ShaderMaterial
	material.set_shader_parameter("age", 0.0)
	material.set_shader_parameter("strength", clampf(strength, 0.0, 1.0))
	plume.visible = true

# The mesh stores one strike in launch space. Each vertex knows its
# origin, launch velocity and release time. Only the clock changes in play.
class SprayMesh:
	var points := PackedVector3Array()
	var impulses := PackedFloat32Array()
	var uv := PackedVector2Array()
	var kinds := PackedVector2Array()
	var indices := PackedInt32Array()

	func point(at: Vector3, v: Vector3, delay: float, at_uv: Vector2, kind: Vector2) -> void:
		points.append(at)
		impulses.append(v.x)
		impulses.append(v.y)
		impulses.append(v.z)
		impulses.append(delay)
		uv.append(at_uv)
		kinds.append(kind)

	func quad(i: int, stride: int) -> void:
		indices.append_array(PackedInt32Array([i, i+1, i+stride, i+1, i+1+stride, i+stride]))

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_CUSTOM0] = impulses
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = kinds
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [],
			{}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return mesh

func _build() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7361
	var mesh := SprayMesh.new()
	for fan: Array in FANS:
		var at := Vector3(fan[0], 0.4, fan[1])
		var speed: Vector3 = fan[2]
		var width: float = fan[3]
		var delay: float = fan[4]
		# Successive folds peel off at different angles. The leading edge
		# travels fastest, carrying a scalloped rim above the white body.
		for i in (4 if speed.y > 16.0 else 2):
			var angle := rng.randf_range(-1.0, 1.0)
			var across := Vector3(cos(angle), 0, sin(angle))
			var origin := at + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-4, 4))
			var v := speed * (1.0 - 0.09 * i)
			v.z += rng.randf_range(-4, 4)
			var seed_value := rng.randf()
			for x in ACROSS + 1:
				var u := float(x) / ACROSS
				var side := u - 0.5
				var rim := 0.94 - 0.62 * side * side + 0.06 * sin(u * 22 + seed_value * 10)
				rim += rng.randf_range(-0.055, 0.055)
				var lip := origin + across * side * width
				lip.z += 3.0 * side * side + rng.randf_range(-0.22, 0.22)
				for y in ALONG + 1:
					var h := float(y) / ALONG
					var velocity := v * lerpf(0.46, rim, h) + across * side * 4
					velocity.z += sin(h * 6.0 + u * 9.0) * 1.2
					if x < ACROSS and y < ALONG:
						mesh.quad(mesh.points.size(), ALONG + 1)
					mesh.point(lip, velocity, delay + i * 0.18 + (1 - h) * 2.2,
						Vector2(u, h), Vector2(0, seed_value))
		# Mist and droplets emerge from the same footprint as the sheets.
		for i in (640 if speed.y > 16.0 else 190):
			var mist := i < 14
			var origin := at + Vector3(rng.randf_range(-0.5, 0.5) * width, 0, rng.randf_range(-5, 5))
			var v := speed * rng.randf_range(0.54, 1.08)
			v += Vector3(rng.randfn(0, 2.8), rng.randfn(0, 1.2), rng.randfn(0, 3.0))
			v.y = minf(30.5, v.y)
			var birth := delay + rng.randf_range(0, 1.65 if mist else 1.15)
			var kind := Vector2(1 if mist else 2, rng.randf())
			mesh.quad(mesh.points.size(), 2)
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
				mesh.point(origin, v, birth, corner, kind)
	return mesh.finish()
