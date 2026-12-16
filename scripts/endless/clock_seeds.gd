extends Node3D
## Seeds off the seed clocks (cosmetic): where the plane's wash comes down low
## over the near carpet's seed clocks, each clock it reaches lets a few seeds
## go, thin parachutes thrown back with the wash, then carried downwind, up a
## little and slowly down again, fading; and the clock stands bare a while
## (reference_surface `clock_blown`, on the clocks' own material, EndlessGrass
## clock_material).
##
## Where the clocks are: the records the native grower placed them by
## (EndlessGrass clocks_near; which flowers come up as clocks is EndlessPatch
## weed_kind, the grower's rule), read on the CPU as each cell stood: nothing
## is read back from the GPU. Only while the wash reaches the grass at BLOW_K
## of its strength or more (GrassReact wash_spot: the plane a few metres up),
## so nothing goes at height.
##
## Drawn as one fixed MultiMesh of SLOTS seeds (shaders/clock_seed.gdshader),
## a ring of slots, the oldest reused. Every seed's flight is worked out in the
## vertex shader from what it was born with, so the CPU writes a seed once,
## when a clock lets it go, and sets the clock once a frame.
##
## Flags: --clock-seeds=0 (none; the clocks never go bare).

const LaunchArgs = preload("res://scripts/launch_args.gd")
const SHADER = preload("res://shaders/clock_seed.gdshader")

## Seeds alive at most (the ring), and the most clocks the shader keeps bare
## (its `clock_blown` array).
const SLOTS := 480
const BLOWN := 96
## The wash's strength over the grass a clock needs to go (GrassReact
## wash_strength: about 0.4 at 4 m up at full throttle, 0.2 at 5.5 m, none
## from about 8 m), and the share of its reach that takes clocks.
const BLOW_K := 0.12
const BLOW_REACH := 1.0
## Seeds a clock lets go, and over how long (s; its head thins in the same
## time, reference_surface `clock_blow_times.x`).
const PER_CLOCK := Vector2i(5,8)
const LET_GO := 0.4
## A blown clock stands bare this long (s), then its seeds come back over
## REGROW s (clock_blow_times .y, .z).
const BARE := 40.0
const REGROW := 6.0
## A seed: its size (m across), life (s), how high it rises (m), its spread
## across the wind (m/s^0.5), the wash's throw (m/s back along the wash, up),
## the share of the air's speed it rides at and the least carry (m/s).
const SIZE := Vector2(0.07,0.1)
const LIFE := Vector2(4.0,7.5)
const RISE := Vector2(1.2,3.5)
const SPREAD := Vector2(0.15,0.45)
const THROW := Vector2(1.5,4.5)
const THROW_UP := Vector2(0.6,1.8)
const CARRY := Vector2(0.75,1.05)
const CARRY_MIN := 0.6
## The seed's hairs (linear) and its opacity.
const COLOUR := Color(0.93,0.92,0.87)
const OPACITY := Vector2(0.7,1.0)

var amount := 1.0
## For the numbers: clocks blown, seeds let go.
var stats := {"clocks": 0, "seeds": 0}
## The last clocks blown: [where (head), when] (for checks).
var recent: Array = []

var _rng := RandomNumberGenerator.new()
var _look: Object
var _grass: Node
var _mm: MultiMesh
var _mat: ShaderMaterial
var _slot := 0
var _clock := 0.0
var _travel := NAN
var _air := Vector2.ZERO
var _air_travel := 0.0
## The clocks blown (root xz, when): the shader's ring, and a lookup so one
## isn't blown twice while bare.
var _blown := PackedVector4Array()
var _blown_at := 0
var _bare := {}
var _blow_mat: ShaderMaterial

static func asked() -> float:
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--clock-seeds="): return maxf(float(a.get_slice("=",1)),0.0)
		if a == "--no-clock-seeds": return 0.0
	return 1.0

static func wanted() -> bool:
	return asked() > 0.0

## `look` EndlessLook (wind_direction, plant_drift), `grass` EndlessGrass
## (clocks_near, clock_material).
func setup(land_seed: int, look: Object, grass: Node) -> void:
	name = "ClockSeeds"
	_rng.seed = land_seed*4801+29
	_look = look
	_grass = grass
	amount = asked()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = SLOTS
	for i in SLOTS:
		_mm.set_instance_transform(i,Transform3D(Basis(Vector3(SIZE.x,LIFE.x,0.0),Vector3.ZERO,Vector3.ZERO),Vector3.ZERO))
		_mm.set_instance_custom_data(i,Color(-1.0e6,0.0,0.0,0.0))
		_mm.set_instance_color(i,Color(0.0,0.0,0.0,0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Seeds"
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	mmi.custom_aabb = AABB(Vector3.ONE*-1.0e5,Vector3.ONE*2.0e5)
	add_child(mmi)
	_blown.resize(BLOWN)
	_blow_mat = grass.clock_material() if grass != null and grass.has_method("clock_material") else null
	if _blow_mat != null:
		_blow_mat.set_shader_parameter("clock_blow_times",Vector3(LET_GO,BARE,REGROW))
		_blow_mat.set_shader_parameter("clock_blow_count",0)

## One frame: `wash` GrassReact wash_spot (at, reach, k, back; empty while it
## doesn't reach the grass).
func step(delta: float, wash: Dictionary) -> void:
	if delta <= 0.0: return
	var t0 := Time.get_ticks_usec()
	_clock += delta
	_mat.set_shader_parameter("now",_clock)
	var vp := get_viewport()
	_mat.set_shader_parameter("screen_h",vp.get_visible_rect().size.y*vp.scaling_3d_scale)
	if _blow_mat != null: _blow_mat.set_shader_parameter("clock_blow_now",_clock)
	# The air's speed from the look's plant drift (as the pollen reads it).
	var travel: float = _look.plant_drift
	var air := 0.0
	if not is_nan(_travel): air = clampf((travel-_travel)/delta,0.0,20.0)
	_travel = travel
	_air_travel = travel
	var wind: Vector2 = _look.wind_direction
	_air = _air.lerp(wind.normalized()*air,clampf(delta*2.0,0.0,1.0))
	if not wash.is_empty() and float(wash.k) >= BLOW_K and _grass != null:
		_blow(wash)
	FrameLog.add(&"clock_seeds",float(Time.get_ticks_usec()-t0)/1000.0)

func _blow(wash: Dictionary) -> void:
	var at: Vector2 = wash.at
	var reach := float(wash.reach)*BLOW_REACH
	var back: Vector2 = wash.get("back",Vector2.ZERO)
	var k := float(wash.k)
	var heads: PackedFloat32Array = _grass.clocks_near(at,reach)
	var changed := false
	for i in range(0,heads.size(),4):
		var key := Vector2i(roundi(heads[i]*20.0),roundi(heads[i+2]*20.0))
		if _bare.has(key) and _clock-float(_bare[key]) < BARE+REGROW: continue
		_bare[key] = _clock
		_blown[_blown_at] = Vector4(heads[i],heads[i+2],_clock,0.0)
		_blown_at = (_blown_at+1)%BLOWN
		changed = true
		_let_go(Vector3(heads[i],heads[i+1],heads[i+2]),heads[i+3],back,k)
	if changed and _blow_mat != null:
		_blow_mat.set_shader_parameter("clock_blown",_blown)
		_blow_mat.set_shader_parameter("clock_blow_count",mini(int(stats.clocks),BLOWN))
	# Forget the long bare (the shader's ring has let them go too).
	if _bare.size() > BLOWN*2:
		for key: Vector2i in _bare.keys():
			if _clock-float(_bare[key]) > BARE+REGROW: _bare.erase(key)

## A clock's seeds let go: its head at `head`, the plant's size `size`, the
## wash blowing along `back` at strength `k`.
func _let_go(head: Vector3, size: float, back: Vector2, k: float) -> void:
	stats.clocks += 1
	recent.append([head,_clock])
	if recent.size() > 16: recent.pop_front()
	var ride := maxf(_air.length(),CARRY_MIN)
	var way := _air.normalized() if _air.length() > 1.0e-3 else (back if back != Vector2.ZERO else Vector2.RIGHT)
	# The clock's halo (MeadowFlowerMesh dandelion_clock: 0.052 m, its head
	# drawn 1.2 times, grown by the grass's flower_head).
	var r := 0.052*1.2*float(_grass.get("flower_head"))*size
	var count := roundi(_rng.randi_range(PER_CLOCK.x,PER_CLOCK.y)*amount)
	for n in count:
		var i := _slot
		_slot = (_slot+1)%SLOTS
		stats.seeds += 1
		var dir := Vector3(_rng.randf_range(-1.0,1.0),_rng.randf_range(-0.2,1.0),_rng.randf_range(-1.0,1.0)).normalized()
		var p := head+dir*r
		var carry := ride*_rng.randf_range(CARRY.x,CARRY.y)
		var vel := Vector3(way.x*carry,0.0,way.y*carry)
		var throw := back*_rng.randf_range(THROW.x,THROW.y)*clampf(k*2.0,0.4,1.0)+Vector2(dir.x,dir.z)*0.8
		var basis := Basis(Vector3(_rng.randf_range(SIZE.x,SIZE.y),_rng.randf_range(LIFE.x,LIFE.y),_rng.randf()*TAU),
			vel,Vector3(_rng.randf_range(RISE.x,RISE.y),_rng.randf_range(SPREAD.x,SPREAD.y),_rng.randf_range(THROW_UP.x,THROW_UP.y)))
		_mm.set_instance_transform(i,Transform3D(basis,p))
		_mm.set_instance_custom_data(i,Color(_clock+_rng.randf()*LET_GO,_rng.randf()*TAU,throw.x,throw.y))
		_mm.set_instance_color(i,Color(COLOUR.r,COLOUR.g,COLOUR.b,_rng.randf_range(OPACITY.x,OPACITY.y)))
