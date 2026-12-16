extends Node3D
## Pollen off the flower drifts ahead (cosmetic): now and then a gust lifts a
## thin wisp of tiny bright specks off a drift (EndlessPatch `bloom`) in the
## view ahead, and the wind carries it downwind, a little up, spreading as it
## goes. A sign of flowers coming and of the wind; nothing over plain grass,
## nothing the plane throws up (EndlessMotes' kick is that).
##
## Drawn as one fixed MultiMesh of WISPS wisps of SPECKS specks each
## (shaders/flower_pollen.gdshader). Every speck's whole flight is worked out
## in the vertex shader from what it was born with (where, when, the wind's
## carry, its rise and spread, its life), so the CPU only writes a wisp's
## SPECKS instances when one is born (a ring of slots, the oldest reused) and
## sets the clock once a frame. A dead slot draws nothing.
##
## Where a wisp is born: a spot drawn in a corridor ahead of the camera, as
## far as the eye travels in AHEAD seconds (AHEAD_M at least and most), within
## the view; kept if a drift lies there (its weight over BLOOM_MIN), a gust is
## passing (bands of gusts rolling downwind, as the meadow's own: so patches
## go off in turns, not all at once), the ground is turf and the eye can see
## it (no knoll between). RATE wisps a second at most, more in a stronger
## wind. The specks start over the grass's tops (FROM: the endless grass
## stands several metres tall and hides anything lower farther out).
##
## Flags: --flower-pollen=0 none; --flower-pollen=X the wisps' rate (and pool)
## times X (1).

const LaunchArgs = preload("res://scripts/launch_args.gd")
const Patch = preload("res://scripts/endless/endless_patch.gd")
const Gusts = preload("res://scripts/shared/gust_fronts.gd")
const SHADER = preload("res://shaders/flower_pollen.gdshader")

## Wisps alive at most (a ring of slots), the specks in each.
const WISPS := 40
const SPECKS := 22
## Wisps born a second at most (at the reference air AIR m/s), and spots tried
## a frame for them.
const RATE := 2.2
const AIR := 5.0
const TRIES := 6
## The corridor ahead (m, along the camera's level forward): its near and far
## ends are the eye's travel over AHEAD s, held within AHEAD_M; its half-width
## a share of the view's at that distance.
const AHEAD := Vector2(1.2,6.5)
const AHEAD_M := Vector2(35.0,380.0)
const SIDE := 0.8
## A drift's weight a spot needs, and the gusts' share a spot needs.
const BLOOM_MIN := 0.35
const GUST_MIN := 0.3
## The sight test: how high over a drift the wisp is looked for (m), and
## the land samples along the sight.
const SEEN_OVER := 6.0
const SEEN_STEPS := 14
## None from this high over the ground (m): thinning from x, none from y.
const HIGH := Vector2(60.0,140.0)
## A wisp: its patch (m across), where its specks start (m over the ground:
## over the tall grass's tops), how long the gust takes to lift them all (s).
const PATCH := Vector2(0.8,2.0)
const FROM := Vector2(4.0,5.5)
const LIFT_TIME := 1.8
## A speck: its size (m), life (s), how high it rises (m), its spread across
## the wind (m/s^0.5), the share of the air's speed it rides at, and the
## least carry (m/s) so a calm still drifts.
const SIZE := Vector2(0.045,0.08)
const LIFE := Vector2(3.2,6.0)
const RISE := Vector2(1.5,5.0)
const SPREAD := Vector2(0.2,0.55)
const CARRY := Vector2(0.7,1.1)
const CARRY_MIN := 0.9
## A speck's opacity and colour (linear): warm pollen gold, a little of the
## drift's own wash (TINT of it).
const OPACITY := 1.0
const COLOUR := Color(1.0,0.78,0.34)
const TINT := 0.2

var amount := 1.0
## For the numbers: wisps born, the last frame's corridor (near, far).
var stats := {"wisps": 0, "near": 0.0, "far": 0.0}
## The last wisps born: [where, when] (for checks).
var recent: Array = []

var _rng := RandomNumberGenerator.new()
var _look: Object
var _camera: Camera3D
var _grass: Callable
## The land field (its colour, to keep to turf), or null.
var _field: RefCounted
var _mm: MultiMesh
var _mat: ShaderMaterial
var _slot := 0
var _slots := WISPS
var _clock := 0.0
var _owed := 0.0
var _travel := NAN
var _air_travel := 0.0
var _air := Vector2.ZERO
var _last_eye := Vector3.INF
var _speed := 0.0

## The amount asked (--flower-pollen=X), 0 for none.
static func asked() -> float:
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--flower-pollen="): return maxf(float(a.get_slice("=",1)),0.0)
		if a == "--no-flower-pollen": return 0.0
	return 1.0

static func wanted() -> bool:
	return asked() > 0.0

## `look` EndlessLook (wind_direction, plant_drift), `camera` the drawing
## camera, `grass` Callable(x, z) -> the ground's height where grass grows,
## else NAN.
func setup(land_seed: int, look: Object, camera: Camera3D, grass: Callable) -> void:
	name = "FlowerPollen"
	_rng.seed = land_seed*7919+13
	_look = look
	_camera = camera
	_grass = grass
	var f: Variant = get_parent().get("field") if get_parent() != null else null
	if f is RefCounted: _field = f
	amount = asked()
	_slots = clampi(roundi(WISPS*maxf(amount,1.0)),1,WISPS*4)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = _slots*SPECKS
	# Every slot starts dead (born far in the past).
	for i in _mm.instance_count:
		_mm.set_instance_transform(i,Transform3D(Basis(Vector3(SIZE.x,LIFE.x,0.0),Vector3.ZERO,Vector3.ZERO),Vector3.ZERO))
		_mm.set_instance_custom_data(i,Color(-1.0e6,0.0,0.0,0.0))
		_mm.set_instance_color(i,Color(0.0,0.0,0.0,0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Wisps"
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	mmi.custom_aabb = AABB(Vector3.ONE*-1.0e5,Vector3.ONE*2.0e5)
	add_child(mmi)

func _process(delta: float) -> void:
	# The drawing camera (the chase camera, or whichever the view now uses).
	var drawn := get_viewport().get_camera_3d()
	if drawn != null: _camera = drawn
	if delta <= 0.0 or _camera == null or not is_instance_valid(_camera): return
	var t0 := Time.get_ticks_usec()
	_clock += delta
	_mat.set_shader_parameter("now",_clock)
	var vp := get_viewport()
	_mat.set_shader_parameter("screen_h",vp.get_visible_rect().size.y*vp.scaling_3d_scale)
	var eye := _camera.global_position
	if _last_eye != Vector3.INF:
		var v := (eye-_last_eye)/delta
		if v.length() < 200.0: _speed = lerpf(_speed,Vector2(v.x,v.z).length(),clampf(delta*3.0,0.0,1.0))
	_last_eye = eye
	# The air's speed from the look's plant drift (as EndlessMotes reads it).
	var travel: float = _look.plant_drift
	var air := 0.0
	if not is_nan(_travel): air = clampf((travel-_travel)/delta,0.0,20.0)
	_travel = travel
	_air_travel = travel
	var wind: Vector2 = _look.wind_direction
	_air = _air.lerp(wind.normalized()*air,clampf(delta*2.0,0.0,1.0))
	_spawn(delta,eye)
	FrameLog.add(&"flower_pollen",float(Time.get_ticks_usec()-t0)/1000.0)

func _spawn(delta: float, eye: Vector3) -> void:
	var under := float(_grass.call(eye.x,eye.z))
	# Over water (no grass under the eye) as if low: a shore's drifts ahead.
	var height := 0.0 if is_nan(under) else eye.y-under
	var low := 1.0-smoothstep(HIGH.x,HIGH.y,height)
	if low <= 0.0:
		_owed = 0.0
		return
	var air := _air.length()
	var breeze := clampf(0.35+0.65*air/AIR,0.35,2.0)
	_owed = minf(_owed+RATE*amount*breeze*low*delta,2.0)
	if _owed < 1.0: return
	var fwd3 := -_camera.global_basis.z
	var fwd := Vector2(fwd3.x,fwd3.z)
	if fwd.length() < 1.0e-3: return
	fwd = fwd.normalized()
	var side := Vector2(-fwd.y,fwd.x)
	var near := clampf(_speed*AHEAD.x,AHEAD_M.x,AHEAD_M.y*0.5)
	var far := clampf(_speed*AHEAD.y,near+60.0,AHEAD_M.y)
	stats.near = near
	stats.far = far
	var half := tan(deg_to_rad(_camera.fov)*0.5)*float(get_viewport().get_visible_rect().size.aspect())
	var way := _air/air if air > 1.0e-3 else Vector2.RIGHT
	for i in TRIES:
		# Even over the corridor's area: farther spots drawn more often.
		var d := sqrt(lerpf(near*near,far*far,_rng.randf()))
		var at := Vector2(eye.x,eye.z)+fwd*d+side*d*half*SIDE*_rng.randf_range(-1.0,1.0)
		var bloom := Patch.bloom(at.x,at.y)
		if bloom.x < BLOOM_MIN: continue
		var gust := _gusty(at,way)
		if gust < GUST_MIN or _rng.randf() > bloom.x*gust: continue
		var ground := float(_grass.call(at.x,at.y))
		if is_nan(ground): continue
		var top := Vector3(at.x,ground+SEEN_OVER,at.y)
		if not _camera.is_position_in_frustum(top) or not _grassy(at) or not _seen(eye,top): continue
		_wisp(Vector3(at.x,ground,at.y),int(bloom.y),gust,way,air)
		_owed -= 1.0
		if _owed < 1.0: return

## Whether the eye sees a wisp born at `p` (SEEN_OVER m over the drift):
## the land (`grass`, the ground's height) along the sight, SEEN_STEPS
## samples, below the line. A drift behind a knoll gives off none, so the
## wisps go to the drifts the player can see coming.
func _seen(eye: Vector3, p: Vector3) -> bool:
	for k in range(1,SEEN_STEPS):
		var q := eye.lerp(p,float(k)/SEEN_STEPS)
		var h := float(_grass.call(q.x,q.z))
		if not is_nan(h) and h > q.y: return false
	return true

## Whether the ground at `at` is turf (the balloons' test: the land's own
## colour there green), so no wisp lifts off a bare slope the drift mask
## crosses.
func _grassy(at: Vector2) -> bool:
	if _field == null: return true
	var s: Vector2 = _field.sample(at.x,at.y)
	var e := 4.0
	var up := Vector3(_field.height(at.x-e,at.y)-_field.height(at.x+e,at.y),2.0*e,_field.height(at.x,at.y-e)-_field.height(at.x,at.y+e)).normalized().y
	var c: Color = _field.colour(at.x,at.y,s.x,up,clampf(s.y,0.0,1.0))
	return c.g > c.r*1.02 and c.g > c.b*1.15 and c.v < 0.75

## Bands of gusts rolling downwind (EndlessMotes `_gusty`'s shape, wider):
## 0 calm .. 1 in a gust's heart.
func _gusty(at: Vector2, way: Vector2) -> float:
	var q := at-way*_air_travel
	var along := q.dot(way)
	var side := q.dot(Vector2(-way.y,way.x))
	var band := smoothstep(0.4,0.75,Gusts.noise(Vector2(along*0.025+31.7,side*0.04-6.3)))
	var fine := Gusts.noise(Vector2(along*0.09+2.9,side*0.15-11.4))
	return band*(0.5+0.5*fine)

func _wisp(at: Vector3, kind: int, gust: float, way: Vector2, air: float) -> void:
	var tint := COLOUR
	if kind >= 0 and kind < Patch.KINDS.size():
		var w: Vector3 = Patch.KINDS[kind][2]
		tint = tint.lerp(Color(w.x,w.y,w.z),TINT)
	var r := _rng.randf_range(PATCH.x,PATCH.y)
	var ride := maxf(air,CARRY_MIN)
	var first := _slot*SPECKS
	_slot = (_slot+1)%_slots
	stats.wisps += 1
	recent.append([at,_clock])
	if recent.size() > 16: recent.pop_front()
	var count := roundi(SPECKS*lerpf(0.6,1.0,gust))
	for k in SPECKS:
		var i := first+k
		if k >= count:
			_mm.set_instance_custom_data(i,Color(-1.0e6,0.0,0.0,0.0))
			continue
		var off := Vector2.from_angle(_rng.randf()*TAU)*r*sqrt(_rng.randf())
		# Stretched a little along the wind: the gust runs through the drift.
		off += way*off.dot(way)*2.5
		var p := at+Vector3(off.x,_rng.randf_range(FROM.x,FROM.y),off.y)
		var carry := ride*_rng.randf_range(CARRY.x,CARRY.y)
		var vel := Vector3(way.x*carry,0.0,way.y*carry)
		var basis := Basis(Vector3(_rng.randf_range(SIZE.x,SIZE.y),_rng.randf_range(LIFE.x,LIFE.y),_rng.randf()*TAU),
			vel,Vector3(_rng.randf_range(RISE.x,RISE.y)*lerpf(0.7,1.2,gust),_rng.randf_range(SPREAD.x,SPREAD.y),0.0))
		_mm.set_instance_transform(i,Transform3D(basis,p))
		_mm.set_instance_custom_data(i,Color(_clock+_rng.randf()*LIFT_TIME,_rng.randf()*TAU,0.0,0.0))
		_mm.set_instance_color(i,Color(tint.r,tint.g,tint.b,OPACITY*_rng.randf_range(0.6,1.0)))
