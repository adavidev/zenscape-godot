extends Node3D
## The water a seaplane throws about: her wake (the ships' foam strips,
## scripts/ships/ship_wake.gd, from her floats' or hull's bow and stern) and
## the spray off her floats' chines on the take-off and landing runs, thrown
## out and up either side and left hanging in the air behind her, heaviest
## as she ploughs before she is up on the step, and a sheet of it where she
## puts down.
##
## `track(delta, xf, speed, wet)` each frame with her drawn transform, her
## speed ahead (m/s) and whether she is on the water. The spray is two
## GPUParticles3D in world space (they stay where they were thrown); nothing
## is emitted, and the wake lays no points, while she lies still or flies.

const Wake = preload("res://scripts/ships/ship_wake.gd")

## Spray starts as she gathers way (m/s), is heaviest ploughing, and the sheet
## at the touch-down lasts SPLASH_S.
const SPRAY_FROM := 4.0
const SPLASH_S := 0.9

var kind := "floatplane"
var wake: MeshInstance3D
var _sides: Array[GPUParticles3D] = []
var _was_wet := true
var _splash := 0.0
## Body-frame points: each side's spray source, the wake's bow and stern.
var _src: Array[Vector3] = []
var _bow := Vector3.ZERO
var _stern := Vector3.ZERO

static var _mat: StandardMaterial3D
static var _mesh: QuadMesh

func setup(plane_kind: String, water: Callable, sea_rest: float, sea_material: ShaderMaterial = null) -> void:
	kind = plane_kind
	top_level = true
	if kind == "flying_boat":
		_src = [Vector3(-0.62, -0.05, -1.4), Vector3(0.62, -0.05, -1.4)]
		_bow = Vector3(0.0, 0.0, -3.6)
		_stern = Vector3(0.0, 0.0, 3.0)
	else:
		_src = [Vector3(-1.85, -0.05, -1.2), Vector3(1.85, -0.05, -1.2)]
		_bow = Vector3(0.0, 0.0, -3.4)
		_stern = Vector3(0.0, 0.0, 2.6)
	wake = Wake.new()
	wake.name = "Wake"
	wake.water = water
	wake.beam = 4.0 if kind == "floatplane" else 2.6
	wake.sea_rest = sea_rest
	if sea_material != null: wake.sea_material = sea_material
	add_child(wake)
	for i in 2:
		var p := GPUParticles3D.new()
		p.name = "Spray%d" % i
		p.amount = 72
		p.lifetime = 1.5
		p.local_coords = false
		p.emitting = false
		p.draw_pass_1 = _quad()
		p.process_material = _process_mat(-1.0 if i == 0 else 1.0)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
		p.top_level = true
		add_child(p)
		_sides.append(p)

static func _quad() -> QuadMesh:
	if _mesh != null: return _mesh
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 1.0
	m.disable_receive_shadows = true
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	m.albedo_texture = t
	_mat = m
	_mesh.material = m
	return _mesh

## Out to the side `sgn`, up and a little aft; falling back under gravity,
## growing into mist as it goes and fading.
static func _process_mat(sgn: float) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(sgn, 0.75, 0.35).normalized()
	pm.spread = 16.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.6
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.1, 0.05, 1.2)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(0.4, 1.2))
	sc.add_point(Vector2(1.0, 2.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(0.97, 0.98, 1.0, 0.85))
	g.set_color(1, Color(0.92, 0.95, 0.97, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	return pm

## How hard the spray flies at `v` m/s: from SPRAY_FROM, heaviest ploughing
## (around 9-14 m/s), less once she is up on the step.
static func spray_at(v: float) -> float:
	if v < SPRAY_FROM: return 0.0
	var rise := clampf((v - SPRAY_FROM) / 5.0, 0.0, 1.0)
	var hump := exp(-pow((v - 11.0) / 6.0, 2.0))
	return rise * (0.45 + 0.55 * hump)

func track(delta: float, xf: Transform3D, speed: float, wet: bool) -> void:
	if wet and not _was_wet and speed > 8.0: _splash = SPLASH_S
	_was_wet = wet
	_splash = maxf(_splash - delta, 0.0)
	var v := absf(speed) if wet else 0.0
	var s := spray_at(v)
	if _splash > 0.0: s = maxf(s, _splash / SPLASH_S)
	for i in _sides.size():
		var p: GPUParticles3D = _sides[i]
		var on := s > 0.03
		if on:
			p.global_transform = Transform3D(xf.basis.orthonormalized(), xf * _src[i])
			p.amount_ratio = clampf(s, 0.0, 1.0)
			var pm := p.process_material as ParticleProcessMaterial
			pm.initial_velocity_max = 3.5 + 4.0 * s + 3.0 * (_splash / SPLASH_S)
		if p.emitting != on: p.emitting = on
	var side := xf.basis.x
	wake.track(delta, xf * _bow, xf * _stern, side, v)
