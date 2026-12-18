extends MeshInstance3D
## A ship's wake on the sea: the churned water behind the screws and the two
## arms of the Kelvin wedge spreading from the bow at 19.5 degrees, laid as
## foam strips that ride the swell and fade with age. Points are dropped every
## EVERY s from the bow and stern as the ship goes (`track`), so the wake lies
## where she was, not where she is; the arms spread at her speed then, which
## is what makes the wedge.
##
## Drawn in world space (top_level); one ImmediateMesh per ship.

const SHADER := preload("res://shaders/ship_foam.gdshader")
const EVERY := 0.35
const LIFE := 24.0
const ARM_LIFE := 22.0
const KELVIN := 0.3536     ## tan(19.47 deg)
const LIFT := 0.45
## m/s ahead under which no wake is laid (about 2 knots).
const MIN_SPEED := 1.0
const REDRAW := 3

var water: Callable
var beam := 22.0
## The sea's own material (EndlessSea), whose FFT heave, harbour lee and
## heave reach the foam's vertices follow on the GPU (`sea_rest` its level).
var sea_material: ShaderMaterial
var sea_rest := 0.0
## Points whose swell height is read afresh a redraw (round the wake in turn,
## so the foam keeps riding the swell as it runs on under her), while the
## eye is near (`refresh`, set by the navy). A sea read can cost ~0.3 ms
## where the swell has no native kernel, so only a couple.
const REFRESH := 2
var refresh := false
var _rr := 0
const SEA_KEYS := ["sea_fft", "fft_maps", "fft_sizes", "fft_strength", "fft_heave", "fft_patch", "body_reach", "lee_map", "lee_at", "sea_body"]
var _pts: Array[Dictionary] = []   # {bow, stern, side, t, speed, h_bow, h_stern}
var _now := 0.0
var _since := 0.0
var _im := ImmediateMesh.new()
var _frame := 0
var _head_h := NAN
var _drawn := false

func _ready() -> void:
	top_level = true
	mesh = _im
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 4000.0

## Each frame: where the bow and stern are, her beam axis, her speed ahead.
func track(delta: float, bow: Vector3, stern: Vector3, side: Vector3, speed: float) -> void:
	_now += delta
	_since += delta
	var laid := false
	# A hull swinging at her anchor or warping along a quay lays no wake.
	if _since >= EVERY and speed > MIN_SPEED:
		_since = 0.0
		side.y = 0.0
		_pts.push_front({"bow": Vector2(bow.x, bow.z), "stern": Vector2(stern.x, stern.z), "side": Vector2(side.x, side.z).normalized(), "t": _now, "speed": speed})
		laid = true
	while not _pts.is_empty() and _now - float(_pts[-1].t) > LIFE:
		_pts.pop_back()
		laid = true
	_frame += 1
	# The strips are built in GDScript and sent to the GPU whole, so they're
	# redrawn every REDRAW frames (or when a point comes or goes), not every frame;
	# nothing at all once the wake has faded.
	if _pts.is_empty():
		if _drawn:
			_im.clear_surfaces()
			_drawn = false
		return
	if laid or _frame % REDRAW == 0:
		_draw(bow, stern, side, speed)
		_drawn = true

func _h(p: Vector2) -> float:
	return float(water.call(p.x, p.y)) + LIFT if water.is_valid() else LIFT

func _draw(bow: Vector3, stern: Vector3, side: Vector3, speed: float) -> void:
	_im.clear_surfaces()
	if _pts.size() < 2: return
	# Each point's height is read once, when it is laid (the sea's height_at
	# is ~0.3 ms a call in GDScript; the foam rides LIFT over it), and the
	# head's every eighth frame.
	if sea_material != null and (_frame % 120 == 0 or not _drawn):
		var m := material_override as ShaderMaterial
		for k: String in SEA_KEYS: m.set_shader_parameter(k, sea_material.get_shader_parameter(k))
		m.set_shader_parameter("sea_rest", sea_rest)
		m.set_shader_parameter("lift", LIFT)
	for p: Dictionary in _pts:
		if not p.has("hs"):
			p.hs = _h(p.stern)
	# The swell runs on under the laid foam: a few points read afresh a
	# redraw (their arm heights are dropped, to be read where the arms now lie).
	for k in (mini(REFRESH, _pts.size()) if refresh else 0):
		_rr = (_rr + 1) % _pts.size()
		var q: Dictionary = _pts[_rr]
		q.hs = _h(q.stern)
		q.erase("ha-1")
		q.erase("ha1")
	if _frame % 8 == 0 or is_nan(_head_h): _head_h = _h(Vector2(stern.x, stern.z))
	# The churned water behind her.
	var strip: Array = []
	var head := [{"stern": Vector2(stern.x, stern.z), "side": Vector2(side.x, side.z).normalized(), "t": _now, "speed": speed, "hs": _head_h}]
	var run: Array = head + _pts
	var dist := 0.0
	for i in run.size():
		var p: Dictionary = run[i]
		var age := _now - float(p.t)
		var w := beam * 0.3 + age * (0.25 + 0.05 * float(p.speed))
		var a := clampf(1.0 - age / LIFE, 0.0, 1.0) * clampf(float(p.speed) / 6.0, 0.0, 1.0) * 0.7
		if i > 0: dist += (run[i].stern as Vector2).distance_to(run[i - 1].stern)
		var c: Vector2 = p.stern
		var s: Vector2 = p.side
		var y: float = p.hs
		var col := Color(1.0, age / LIFE, 0.0, a * a)
		strip.append([col, Vector2(dist * 0.05, 0.0), Vector3(c.x - s.x * w, y, c.y - s.y * w)])
		strip.append([col, Vector2(dist * 0.05, 1.0), Vector3(c.x + s.x * w, y, c.y + s.y * w)])
	_emit(strip)
	# The Kelvin arms from the bow: each point's bow pushed out by its speed
	# times its age times tan(19.5 deg).
	for sgn: float in [-1.0, 1.0]:
		var strip_a: Array = []
		var d := 0.0
		var prev := Vector2.INF
		var arm := [{"bow": Vector2(bow.x, bow.z), "side": Vector2(side.x, side.z).normalized(), "t": _now, "speed": speed, "ha-1": _head_h, "ha1": _head_h}] + _pts
		for p: Dictionary in arm:
			var age := _now - float(p.t)
			if age > ARM_LIFE: break
			var off := beam * 0.5 + float(p.speed) * age * KELVIN
			var c: Vector2 = (p.bow as Vector2) + (p.side as Vector2) * sgn * off
			if prev.is_finite(): d += c.distance_to(prev)
			prev = c
			var w := 0.9 + age * 0.12
			var a := clampf(1.0 - age / ARM_LIFE, 0.0, 1.0) * clampf(float(p.speed) / 5.0, 0.0, 1.0) * 0.5
			var s: Vector2 = p.side
			var y := _h(c) if not p.has("ha%d" % int(sgn)) else float(p["ha%d" % int(sgn)])
			p["ha%d" % int(sgn)] = y
			var col := Color(0.0, age / ARM_LIFE, 1.0, a)
			strip_a.append([col, Vector2(d * 0.08, 0.0), Vector3(c.x - s.x * w, y, c.y - s.y * w)])
			strip_a.append([col, Vector2(d * 0.08, 1.0), Vector3(c.x + s.x * w, y, c.y + s.y * w)])
		_emit(strip_a)

func _emit(strip: Array) -> void:
	if strip.size() < 4: return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for v: Array in strip:
		_im.surface_set_color(v[0])
		_im.surface_set_uv(v[1])
		_im.surface_add_vertex(v[2])
	_im.surface_end()
