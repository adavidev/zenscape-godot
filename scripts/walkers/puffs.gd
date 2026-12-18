extends MultiMeshInstance3D
## The battles' puffs of smoke and flame (gun smoke, bursts, sparks, the ammo
## popping in a cook-off), all in one MultiMesh that the GPU animates
## (shaders/walker_puff.gdshader): a puff costs a few slot writes when it is
## made and nothing after, where a CPUParticles3D node apiece cost a node, its
## own simulation and a draw call. Slots are reused round a ring (CAP).

const SHADER := preload("res://shaders/walker_puff.gdshader")
const CAP := 2048

var _mat: ShaderMaterial
var _head := 0
var _clock := 0.0
var _made := []   # start times of the slots, to count the live ones

func _ready() -> void:
	top_level = true
	global_transform = Transform3D()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = CAP
	# Every slot starts long dead.
	var dead := Transform3D(Basis(Vector3(0.0, 0.0, -1000.0), Vector3(0.0, 1.0, 0.0), Vector3(0.01, 0.0, 0.0)), Vector3.ZERO)
	for i in CAP: mm.set_instance_transform(i, dead)
	multimesh = mm
	custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 3000, 10000))
	_made.resize(CAP)
	_made.fill(-1000.0)

func _process(delta: float) -> void:
	_clock += delta
	_mat.set_shader_parameter("now", _clock)

## `amount` puffs at `at`, thrown up and out (a 60 degree cone) at a speed
## and grown to a size set by `size`, `col` fading out over `life` s.
func puff(at: Vector3, size: float, col: Color, life := 2.2, amount := 10) -> void:
	var mm := multimesh
	# Fewer, slightly larger puffs than asked for: the smoke's cost on the
	# Air is the overdraw of its quads, and a few big ones read the same.
	var n := maxi(int(ceil(amount * 0.55)), 1)
	size *= 1.12
	for k in n:
		var th := randf() * TAU
		var ph := randf() * deg_to_rad(60.0)
		var v := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th)) * randf_range(2.0, 5.0) * size
		var s := randf_range(1.5, 2.6) * size
		var t0 := _clock - randf() * 0.04
		# The launch packed as puffs' shader reads it (columns of the basis).
		var b := Basis(Vector3(s, v.y, t0), Vector3(v.x, 1.0, 0.0), Vector3(life, v.z, 0.0))
		mm.set_instance_transform(_head, Transform3D(b, at))
		mm.set_instance_color(_head, col)
		_made[_head] = _clock + life
		_head = (_head + 1) % CAP

## The puffs alive now.
func live() -> int:
	var n := 0
	for e: float in _made:
		if e > _clock: n += 1
	return n
