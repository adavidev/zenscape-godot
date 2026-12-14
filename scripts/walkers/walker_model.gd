extends Node3D
## A steam walking ironclad, code-built: a riveted casemate on four jointed
## legs, a turret with one gun, a funnel. In the spirit of the "land
## ironclads" of 1903, painted in a navy's livery of the 1890s (black hull,
## white upperworks, buff funnel) or a rival's grey with a red band.
##
## The model only draws. walkers.gd moves `global_position`/`yaw` and calls
## `step(delta, ground)` each frame, which plants the feet on the ground,
## walks them (diagonal pairs, a step when a foot falls behind), sets the knees
## by two-bone IK and bobs and tilts the body over the feet.
## Forward is -z. Sizes are metres.

const PLATES := preload("res://shaders/ship_plates.gdshader")

const UPPER := 3.8      # hip to knee
const LOWER := 4.6      # knee to foot
const STAND := 3.6      # hull bottom above the ground under the feet
const STEP_TIME := 0.42
const LIFT := 0.9
## Hips (body frame) and where each foot rests (body frame, on the ground).
const HIPS := [Vector3(-2.1, 0.7, -2.6), Vector3(2.1, 0.7, -2.6), Vector3(-2.1, 0.7, 2.6), Vector3(2.1, 0.7, 2.6)]
const FEET := [Vector3(-5.0, 0.0, -4.3), Vector3(5.0, 0.0, -4.3), Vector3(-5.0, 0.0, 4.3), Vector3(5.0, 0.0, 4.3)]
## Diagonal pairs step together: front-left with back-right.
const PAIR := [0, 1, 1, 0]
const STRIDE := 2.6

const LIVERIES := {
	"navy": {"hull": Color(0.07, 0.07, 0.075), "upper": Color(0.93, 0.92, 0.87), "funnel": Color(0.92, 0.74, 0.47), "band": Color(0.07, 0.07, 0.075), "leg": Color(0.11, 0.11, 0.115)},
	"rival": {"hull": Color(0.36, 0.38, 0.35), "upper": Color(0.47, 0.49, 0.45), "funnel": Color(0.3, 0.31, 0.29), "band": Color(0.62, 0.12, 0.08), "leg": Color(0.22, 0.23, 0.21)},
}

var livery := "navy"
## Where the unit stands (the ground under its middle) and which way it faces.
var yaw := 0.0
## Turret's aim relative to the hull (radians) and gun elevation.
var turret_yaw := 0.0
var gun_pitch := 0.0
var wrecked := false

var body: Node3D
var turret: Node3D
var gun: Node3D
var muzzle: Node3D
var smoke: CPUParticles3D
var _flash: OmniLight3D
var _flash_t := 0.0
var _legs: Array = []          # {upper: MeshInstance3D, lower: MeshInstance3D, foot: Vector3 world, from, to, t (-1 resting)}
var _bob := 0.0
var _tilt := Basis()
var _recoil := 0.0
var _ready_feet := false

static var _cache := {}

func build(kind := "navy") -> void:
	livery = kind
	var parts: Dictionary = _parts(kind)
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var hull := MeshInstance3D.new()
	hull.mesh = parts.hull
	body.add_child(hull)
	turret = Node3D.new()
	turret.position = Vector3(0.0, 2.75, -0.6)
	body.add_child(turret)
	var tm := MeshInstance3D.new()
	tm.mesh = parts.turret
	turret.add_child(tm)
	gun = Node3D.new()
	gun.position = Vector3(0.0, 0.75, -1.1)
	turret.add_child(gun)
	var gm := MeshInstance3D.new()
	gm.mesh = parts.gun
	gun.add_child(gm)
	muzzle = Node3D.new()
	muzzle.position = Vector3(0.0, 0.0, -4.0)
	gun.add_child(muzzle)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.omni_range = 14.0
	_flash.light_energy = 0.0
	_flash.visible = false
	muzzle.add_child(_flash)
	for i in 4:
		var u := MeshInstance3D.new()
		u.mesh = parts.upper
		add_child(u)
		var l := MeshInstance3D.new()
		l.mesh = parts.lower
		add_child(l)
		_legs.append({"upper": u, "lower": l, "foot": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3.ZERO, "t": -1.0})
	smoke = _smoke()
	body.add_child(smoke)

## Places the feet at rest round the current position (after a teleport).
func settle(ground: Callable) -> void:
	for i in 4:
		var f := _rest(i, Vector3.ZERO)
		f.y = float(ground.call(f.x, f.z))
		_legs[i].foot = f
		_legs[i].t = -1.0
	_ready_feet = true

## A foot's resting place in the world, led by `lead` (where the body is going).
func _rest(i: int, lead: Vector3) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	return global_position + b * (FEET[i] as Vector3) + lead

## One frame: `vel` the body's ground velocity (m/s), `ground` Callable(x, z) -> y.
func step(delta: float, vel: Vector3, ground: Callable) -> void:
	if not _ready_feet: settle(ground)
	var stepping := -1
	for i in 4:
		if _legs[i].t >= 0.0: stepping = PAIR[i]
	# Feet: lift the pair that has fallen furthest behind.
	if stepping < 0 and not wrecked:
		var worst := 0.0
		var pair := -1
		for i in 4:
			var want := _rest(i, Vector3.ZERO)
			var d := Vector2(want.x - _legs[i].foot.x, want.z - _legs[i].foot.z).length()
			if d > worst:
				worst = d
				pair = PAIR[i]
		if worst > STRIDE * 0.5 or (worst > 0.35 and vel.length() < 0.2):
			for i in 4:
				if PAIR[i] != pair: continue
				var to := _rest(i, vel * STEP_TIME * 1.1)
				to.y = float(ground.call(to.x, to.z))
				_legs[i].from = _legs[i].foot
				_legs[i].to = to
				_legs[i].t = 0.0
	var lifting := 0.0
	for i in 4:
		var g: Dictionary = _legs[i]
		if g.t < 0.0: continue
		g.t = minf(g.t + delta / STEP_TIME, 1.0)
		var s: float = g.t * g.t * (3.0 - 2.0 * g.t)
		var p: Vector3 = (g.from as Vector3).lerp(g.to, s)
		p.y += sin(g.t * PI) * LIFT
		g.foot = p
		lifting = maxf(lifting, sin(g.t * PI))
		if g.t >= 1.0: g.t = -1.0
	# The body: over the mean of the feet, tilted to the ground under them.
	var fy := 0.0
	for g: Dictionary in _legs: fy += (g.foot as Vector3).y
	fy /= 4.0
	var fl: Vector3 = _legs[0].foot
	var fr: Vector3 = _legs[1].foot
	var bl: Vector3 = _legs[2].foot
	var br: Vector3 = _legs[3].foot
	var pitch := atan2(((bl.y + br.y) - (fl.y + fr.y)) * 0.5, 8.6) * 0.8
	var roll := atan2(((fr.y + br.y) - (fl.y + bl.y)) * 0.5, 10.0) * 0.8
	var want_tilt := Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, roll)
	_tilt = _tilt.slerp(want_tilt, clampf(delta * 4.0, 0.0, 1.0))
	_bob = lerpf(_bob, -lifting * 0.22, clampf(delta * 10.0, 0.0, 1.0))
	var sink := -2.4 if wrecked else 0.0
	global_basis = Basis(Vector3.UP, yaw)
	body.position = Vector3(0.0, fy - global_position.y + STAND + _bob + sink, 0.0)
	body.basis = _tilt * (Basis(Vector3.BACK, 0.18) * Basis(Vector3.RIGHT, 0.12) if wrecked else Basis())
	# Turret, gun, recoil, flash.
	turret.rotation.y = turret_yaw
	gun.rotation.x = gun_pitch
	_recoil = maxf(_recoil - delta * 2.5, 0.0)
	gun.position.z = -1.1 + _recoil * 0.6
	if _flash_t > 0.0:
		_flash_t -= delta
		_flash.light_energy = maxf(_flash_t, 0.0) * 40.0
		_flash.visible = _flash_t > 0.0
	# The legs, hip to knee to foot.
	for i in 4:
		var hip: Vector3 = body.global_transform * (HIPS[i] as Vector3)
		var foot: Vector3 = _legs[i].foot
		var out := (Basis(Vector3.UP, yaw) * Vector3(signf((HIPS[i] as Vector3).x), 0.0, 0.0))
		var knee := _knee(hip, foot, out + Vector3.UP * 1.4)
		_place(_legs[i].upper, hip, knee)
		_place(_legs[i].lower, knee, foot)

func fire() -> void:
	_recoil = 1.0
	_flash_t = 0.12

## Two-bone IK: the knee between hip and foot, bent towards `pole`.
static func _knee(hip: Vector3, foot: Vector3, pole: Vector3) -> Vector3:
	var d := foot - hip
	var c := clampf(d.length(), 0.5, (UPPER + LOWER) * 0.999)
	var n := d.normalized()
	var ca := clampf((UPPER * UPPER + c * c - LOWER * LOWER) / (2.0 * UPPER * c), -1.0, 1.0)
	var side := (pole - n * pole.dot(n))
	if side.length() < 0.01: side = Vector3.UP
	side = side.normalized()
	return hip + n * UPPER * ca + side * UPPER * sqrt(1.0 - ca * ca)

## Points a segment mesh (built along +y from 0 to its length) from a to b.
static func _place(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	m.global_transform = Transform3D(Basis(x, y, x.cross(y)), a)

# --- meshes (built once per livery, shared by every walker) ------------------

static func _parts(kind: String) -> Dictionary:
	if _cache.has(kind): return _cache[kind]
	var lv: Dictionary = LIVERIES.get(kind, LIVERIES.navy)
	var mats := {
		"hull": _plates(lv.hull),
		"upper": _std(lv.upper, 0.65),
		"funnel": _std(lv.funnel, 0.7),
		"band": _std(lv.band, 0.6),
		"black": _std(Color(0.05, 0.05, 0.055), 0.6, 0.2),
		"gun": _std(Color(0.16, 0.17, 0.18), 0.4, 0.6),
		"brass": _std(Color(0.72, 0.58, 0.28), 0.35, 0.8),
		"leg": _plates(lv.leg),
		"wood": _std(Color(0.5, 0.36, 0.22), 0.85),
	}
	var out := {}
	# Hull: a casemate with sloped glacis plates fore and aft, a deck house, a funnel.
	var h := _Builder.new(mats)
	h.box(Vector3(4.4, 1.6, 7.0), Vector3(0.0, 0.8, 0.0), "hull")
	h.box(Vector3(4.4, 1.2, 2.0), Vector3(0.0, 1.3, -4.0), "hull", Basis(Vector3.RIGHT, -0.62))
	h.box(Vector3(4.4, 1.2, 1.6), Vector3(0.0, 1.2, 3.8), "hull", Basis(Vector3.RIGHT, 0.55))
	h.box(Vector3(3.9, 1.0, 6.4), Vector3(0.0, 2.1, 0.2), "hull")
	h.box(Vector3(4.5, 0.18, 7.2), Vector3(0.0, 1.62, 0.0), "band")          # the band at the knuckle
	h.box(Vector3(3.6, 0.12, 5.6), Vector3(0.0, 2.64, 0.4), "wood")          # deck planking
	h.box(Vector3(1.8, 0.9, 1.6), Vector3(0.0, 3.1, 2.4), "upper")           # the engine house
	h.cyl(0.42, 0.46, 2.6, Vector3(0.0, 3.2, 2.5), "funnel")
	h.cyl(0.43, 0.43, 0.35, Vector3(0.0, 5.45, 2.5), "black")
	h.cyl(0.55, 0.55, 0.8, Vector3(0.0, 2.6, -2.3), "upper")                 # the conning tower
	h.cyl(0.6, 0.6, 0.12, Vector3(0.0, 3.4, -2.3), "black")
	h.cyl(0.18, 0.22, 0.3, Vector3(0.9, 3.55, 2.0), "brass")                 # the searchlight
	for x: float in [-2.25, 2.25]:
		h.cyl(0.08, 0.08, 1.0, Vector3(x * 0.9, 2.64, -1.4), "brass")        # ventilator cowls
		for z: float in [-2.6, 2.6]:
			h.sphere(0.55, Vector3(x * 0.93, 0.7, z), "leg")                  # hip housings
	for z: float in [-2.8, -1.0, 0.8, 2.6]:
		for x: float in [-2.22, 2.22]:
			h.cyl(0.13, 0.13, 0.08, Vector3(x, 1.05, z), "brass", Basis(Vector3.BACK, PI * 0.5))   # scuttles
	out.hull = h.commit()
	var t := _Builder.new(mats)
	t.cyl(1.35, 1.45, 1.3, Vector3(0.0, 0.0, 0.0), "upper")
	t.cyl(1.0, 1.35, 0.35, Vector3(0.0, 1.3, 0.0), "upper")
	t.box(Vector3(1.1, 1.0, 0.5), Vector3(0.0, 0.75, -1.3), "upper")         # the mantlet
	t.cyl(0.2, 0.2, 0.2, Vector3(0.6, 1.7, 0.3), "brass")                    # the sighting hood
	out.turret = t.commit()
	var g := _Builder.new(mats)
	var along := Basis(Vector3.RIGHT, -PI * 0.5)   # cylinder's +y to -z
	g.cyl(0.16, 0.22, 3.8, Vector3(0.0, 0.0, -0.2), "gun", along)
	g.cyl(0.2, 0.2, 0.25, Vector3(0.0, 0.0, -3.9), "gun", along)
	out.gun = g.commit()
	# Thigh: a riveted box girder with a brass knee; shin: a ram cylinder and a pad.
	var u := _Builder.new(mats)
	u.box(Vector3(0.55, UPPER, 0.7), Vector3(0.0, UPPER * 0.5, 0.0), "leg")
	u.sphere(0.42, Vector3(0.0, UPPER, 0.0), "brass")
	out.upper = u.commit()
	var l := _Builder.new(mats)
	l.cyl(0.26, 0.3, LOWER * 0.55, Vector3(0.0, 0.0, 0.0), "leg")
	l.cyl(0.17, 0.2, LOWER * 0.47, Vector3(0.0, LOWER * 0.53, 0.0), "gun")
	l.cyl(0.75, 0.6, 0.3, Vector3(0.0, LOWER - 0.3, 0.0), "black")
	out.lower = l.commit()
	_cache[kind] = out
	return out

static func _plates(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PLATES
	m.set_shader_parameter("paint", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("scuttle_on", 0.0)
	m.set_shader_parameter("plate", Vector2(1.8, 0.6))
	m.set_shader_parameter("roughness_v", 0.6)
	return m

static func _std(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 4.0
	p.local_coords = false
	p.position = Vector3(0.0, 5.8, 2.5)
	p.direction = Vector3.UP
	p.spread = 10.0
	p.gravity = Vector3(0.6, 0.5, 0.2)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.5
	p.scale_amount_min = 0.9
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(1.0, 3.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.14, 0.13, 0.12, 0.7))
	ramp.set_color(1, Color(0.5, 0.5, 0.5, 0.0))
	p.color_ramp = ramp
	p.mesh = puff_mesh()
	return p

static var _puff_mesh: QuadMesh
static func puff_mesh() -> QuadMesh:
	if _puff_mesh != null: return _puff_mesh
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	_puff_mesh = q
	return q

## Leaves the walker a wreck: down on its belly, legs splayed, black smoke.
func wreck() -> void:
	wrecked = true
	for i in 4:
		var f := _rest(i, Vector3.ZERO) + (Basis(Vector3.UP, yaw) * Vector3(signf((FEET[i] as Vector3).x) * 1.2, 0.0, 0.0))
		_legs[i].foot = Vector3(f.x, _legs[i].foot.y, f.z)
		_legs[i].t = -1.0
	smoke.amount = 40
	smoke.lifetime = 9.0
	smoke.scale_amount_min = 2.0
	smoke.scale_amount_max = 3.2
	smoke.position = Vector3(0.0, 3.0, 0.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.05, 0.05, 0.05, 0.85))
	ramp.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
	smoke.color_ramp = ramp

class _Builder:
	var mats: Dictionary
	var st := {}
	func _init(m: Dictionary) -> void: mats = m
	func _s(key: String) -> SurfaceTool:
		if not st.has(key):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			st[key] = s
		return st[key]
	func box(size: Vector3, at: Vector3, key: String, b := Basis()) -> void:
		var m := BoxMesh.new()
		m.size = size
		_s(key).append_from(m, 0, Transform3D(b, at))
	func cyl(rt: float, rb: float, hgt: float, at: Vector3, key: String, b := Basis()) -> void:
		var m := CylinderMesh.new()
		m.top_radius = rt
		m.bottom_radius = rb
		m.height = hgt
		m.radial_segments = 14
		m.rings = 1
		_s(key).append_from(m, 0, Transform3D(b, at + b.y * hgt * 0.5))
	func sphere(r: float, at: Vector3, key: String) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 12
		m.rings = 6
		_s(key).append_from(m, 0, Transform3D(Basis(), at))
	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for key: String in st:
			(st[key] as SurfaceTool).generate_normals()
			(st[key] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mats[key])
		return mesh
