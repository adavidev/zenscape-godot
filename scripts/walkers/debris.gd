extends MultiMeshInstance3D
## Flying and fallen rubble: the chunks a building sheds when a walker shoulders
## into it or a shell bursts on it (scripts/walkers/walkers.gd asks
## scripts/city/city_view.gd which pieces of the building were knocked out,
## and throws them here). One MultiMesh of boxes, each with its own colour (the
## piece's plaster, roof tile or stone); a chunk flies, tumbles, bounces on the
## ground and settles, lies as rubble for a while, then sinks away. Slots are
## reused oldest first past CAP.

const CAP := 900
const GRAVITY := 11.0
## Seconds a settled chunk lies before it sinks away (and how long that takes).
const LIE := 150.0
const SINK := 6.0

var map: RefCounted
var _mm: MultiMesh
var _chunks: Array = []   # per slot: Dictionary, or null when free
var _flying: Array[int] = []
var _resting: Array[int] = []
var _head := 0
var _clock := 0.0
var _rest_t := 0.0

func setup(m: RefCounted) -> void:
	map = m
	top_level = true
	global_transform = Transform3D()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	box.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = CAP
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))
	for i in CAP: _mm.set_instance_transform(i, gone)
	multimesh = _mm
	custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 3000, 10000))
	_chunks.resize(CAP)

## How many chunks are flying or lying now.
func count() -> int:
	return _flying.size() + _resting.size()

## Throws one chunk of `size` (m) and colour `col` from `at` at `vel`.
func throw(at: Vector3, vel: Vector3, col: Color, size: Vector3) -> void:
	var i := _head
	_head = (_head + 1) % CAP
	if _chunks[i] != null:
		_flying.erase(i)
		_resting.erase(i)
	var axis := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	if axis.length() < 0.01: axis = Vector3.UP
	_chunks[i] = {"pos": at, "vel": vel, "size": size, "axis": axis.normalized(), "ang": randf() * TAU,
		"spin": randf_range(3.0, 11.0) * (1.0 if randf() < 0.5 else -1.0), "until": 0.0, "bounces": 0}
	_mm.set_instance_color(i, col)
	_flying.append(i)
	_place(i)

## A burst of `n` chunks out of a knocked piece of building at `at`, thrown
## along `push` (the walker's way, or out from a shell's burst) and upward.
func shatter(at: Vector3, push: Vector3, col: Color, n: int, piece := 1.0) -> void:
	for k in n:
		var s := randf_range(0.35, 1.0) * piece
		var size := Vector3(s * randf_range(0.8, 1.6), s * randf_range(0.4, 0.9), s * randf_range(0.7, 1.3))
		var spread := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 3.5
		var vel := push * randf_range(0.6, 1.2) + spread + Vector3.UP * randf_range(2.0, 6.5)
		var off := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)) * 1.2 * piece
		throw(at + off, vel, col.darkened(randf_range(-0.08, 0.18)), size)

func _place(i: int) -> void:
	var c: Dictionary = _chunks[i]
	var b := Basis(c.axis as Vector3, float(c.ang)).scaled(c.size)
	_mm.set_instance_transform(i, Transform3D(b, c.pos))

func _process(delta: float) -> void:
	if map == null: return
	delta = minf(delta, 0.05)
	_clock += delta
	for k in range(_flying.size() - 1, -1, -1):
		var i: int = _flying[k]
		var c: Dictionary = _chunks[i]
		var v: Vector3 = c.vel
		v.y -= GRAVITY * delta
		var p: Vector3 = c.pos + v * delta
		c.ang = float(c.ang) + float(c.spin) * delta
		var half := (c.size as Vector3).y * 0.5
		var gy := float(map.ground_y(p.x, p.z))
		if gy < float(map.sea_y) - 0.5:
			# Into the sea: gone with a splash nobody needs to see.
			_free(i)
			_flying.remove_at(k)
			continue
		if p.y - half < gy:
			p.y = gy + half
			v.y = -v.y * 0.28
			v.x *= 0.55
			v.z *= 0.55
			c.spin = float(c.spin) * 0.5
			c.bounces = int(c.bounces) + 1
			if v.length() < 1.6 or int(c.bounces) > 3:
				# Settled: lie flat-ish, a little sunk into the ground.
				c.vel = Vector3.ZERO
				c.pos = Vector3(p.x, gy + half * 0.6, p.z)
				c.axis = Vector3(randf_range(-0.15, 0.15), 1.0, randf_range(-0.15, 0.15)).normalized()
				c.until = _clock + LIE * randf_range(0.8, 1.2)
				_place(i)
				_flying.remove_at(k)
				_resting.append(i)
				continue
		c.vel = v
		c.pos = p
		_place(i)
	# The rubble that has lain its time sinks away (looked at twice a second).
	_rest_t -= delta
	var sinking := _rest_t <= 0.0
	if sinking: _rest_t = 0.5
	for k in range(_resting.size() - 1, -1, -1):
		var i: int = _resting[k]
		var c: Dictionary = _chunks[i]
		if _clock < float(c.until): continue
		var t := (_clock - float(c.until)) / SINK
		if t >= 1.0:
			_free(i)
			_resting.remove_at(k)
			continue
		if not sinking and t > 0.02: continue
		var p: Vector3 = c.pos
		_mm.set_instance_transform(i, Transform3D(Basis(c.axis as Vector3, float(c.ang)).scaled(c.size), p - Vector3.UP * (c.size as Vector3).y * t))

func _free(i: int) -> void:
	_chunks[i] = null
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0)))
