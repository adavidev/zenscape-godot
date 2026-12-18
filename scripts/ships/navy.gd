extends Node3D
## The harbour's shipping: every vessel of ship_types.gd on a buoyant body
## (warship.gd) stepped against the sea and the sea bed, each drawn by its
## model (battleship_model.gd, or vessel_model.gd for the rest) and leaving a
## wake (ship_wake.gd). Reusable: give it a sea and a bed as Callables
## (`setup_sea`), or an IslandMap and the engine's look (`setup`), and
## `spawn_fleet` near a point.
##
## Most of the time a ship lies at anchor on her chain in the roads, swinging
## head to wind; now and then her master has an errand by her role:
##   navy      a patrol round the deep-water circle, or a spell alongside.
##   merchant  steamers go alongside a quay and then off past the islands;
##             sailing traders put to sea and come back.
##   yacht     a cruise round the bay.
##   fishing   out to the grounds, drift there with the nets, home again.
## and comes back to her own berth in the roads and lets go again.
##
## Orders (ship.order):
##   {kind: "anchor"}                       lying to her anchor (ship.anchor).
##   {kind: "go", to, then}                 make for a point under steam or
##       sail (tacking inside the no-go angle), then "anchor" (round up at
##       her place in the roads and let go), "fish", or "home".
##   {kind: "fish", until}                  drifting on the grounds.
##   {kind: "patrol", centre, radius, dir, until}  steam round a deep circle.
##   {kind: "berth", slot, phase}           come alongside a quay (approach,
##       run in, moored on lines, then back out astern).
##   {kind: "helm"}                         the player has her (ship_helm.gd).
##   {kind: "stop"}                         engines stopped, sails furled.
## Captains look ahead for shoal water and harbour works and turn away.
##
## The frame budget: the sea's height_at is costly, so the fleet reads it
## SAMPLE_BUDGET times a step in all (each hull runs its four samples on by
## their rate between reads), and hulls far from the eye step less often
## (every 2nd, 4th or, lying at anchor, 6th physics step, with the longer dt).

const Warship = preload("res://scripts/ships/warship.gd")
const HullForm = preload("res://scripts/ships/hull_form.gd")
const Types = preload("res://scripts/ships/ship_types.gd")
const Model = preload("res://scripts/ships/battleship_model.gd")
const Sailors = preload("res://scripts/ships/sailors.gd")
const VesselModel = preload("res://scripts/ships/vessel_model.gd")
const Wake = preload("res://scripts/ships/ship_wake.gd")
const Gunnery = preload("res://scripts/ships/gunnery.gd")
const LinerAir = preload("res://scripts/ships/liner_air.gd")

const SHOAL := 14.0              ## m of water a battleship wants under her
const BERTH_EVERY := 8.0
## The run-in: how far out along the berth's line she lines up (m).
const RUN_IN := 330.0
## Most ships alongside the quays at once.
const QUAY_SHIPS := 8
## And 4 more for each harbour past the first, as the town builds more.
const QUAY_PER_HARBOUR := 4
const QUAY_SHIPS_MAX := 16
## Sea reads a physics step for the whole fleet.
const SAMPLE_BUDGET := 10
## ...and at most this long (µs) a step: a read of the swing is ~0.5 ms on
## the Mac, and ten a step were 5 ms of every physics step.
const SAMPLE_USEC := 900
## The breeze (m/s) when the look gives only its direction.
const WIND_SPEED := 6.5
## How deep each role likes to lie (m of water, at most).
const ROADS_DEPTH := {"navy": 70.0, "merchant": 45.0, "yacht": 30.0, "fishing": 16.0}

var water := Callable()
var ground := Callable()
var sea_y := -40.0
var look: Node3D
var ships: Array[Dictionary] = []
## The camera to judge distance from (the sea's own wake goes to the nearest).
var eye: Node3D
## The city's harbours (berths, blocks, calm_at), or null.
var harbours: RefCounted
## The wind (world velocity, m/s): from the look's direction when there is one.
var wind := Vector3(-WIND_SPEED, 0.0, 0.0)
var clock := 0.0
var rng := RandomNumberGenerator.new()
var _berth_t := 0.0
var _near_cursor := 0
var _tick := 0
var _cursor := 0
## The patrol circle (centre, radius) found at spawn, and the roads' middle.
var _patrol := {}
var _roads := Vector3.ZERO
var _names := {}
var _slot_cache := {}
var sailors: Node3D             # the men-of-war's working parties (sailors.gd)
var rescued := 0                 # ships refloated by _rescue (stranded, capsized)

func setup(island_map: RefCounted, engine_look: Node3D = null) -> void:
	look = engine_look
	sea_y = island_map.sea_y
	var map := island_map
	var sea: RefCounted = look.get("water") if look != null else null
	if sea != null:
		water = func(x: float, z: float) -> float: return map.sea_y + sea.height_at(x, z)
	else:
		water = func(_x: float, _z: float) -> float: return map.sea_y
	ground = func(x: float, z: float) -> float: return map.ground_y(x, z)
	_wind(true)

func setup_sea(sea: Callable, bed: Callable, rest_y := 0.0) -> void:
	water = sea
	ground = bed
	sea_y = rest_y

func depth_at(x: float, z: float) -> float:
	return sea_y - float(ground.call(x, z))

## Whether a ship may pass over (x, z): `need` m of water and no harbour works.
func passable(x: float, z: float, need: float) -> bool:
	if depth_at(x, z) < need: return false
	return harbours == null or not harbours.blocks(x, z)

## The water a hull wants under her keel when under way.
static func need_of(hull: RefCounted) -> float:
	return hull.draught * 1.3 + 3.0

# --- spawning -----------------------------------------------------------------

## A circle of open water near `near` (centre, radius), or {} if none.
func anchorage(near: Vector3) -> Dictionary:
	for r0 in range(0, 1800, 90):
		var n := 1 if r0 == 0 else 18
		for k in n:
			var a := TAU * k / n
			var c := near + Vector3(cos(a), 0.0, sin(a)) * r0
			for radius: float in [380.0, 300.0, 230.0]:
				if _clear_circle(c, radius, SHOAL + 2.0, 28): return {"centre": Vector3(c.x, sea_y, c.z), "radius": radius}
	return {}

func _clear_circle(c: Vector3, radius: float, need: float, n := 28) -> bool:
	for k in n:
		var a := TAU * k / n
		# Inside too: a pier head well within her swing is as bad as one on it.
		for rr: float in [radius * 0.25, radius * 0.5, radius - minf(70.0, radius * 0.3), radius, radius + minf(70.0, radius * 0.3)]:
			var p := c + Vector3(cos(a), 0.0, sin(a)) * rr
			if not passable(p.x, p.z, need): return false
	return true

## The fleet (ship_types.gd FLEET: [[kind, count], ..]) at anchor in the
## roads nearest `near`, the big ships first in the deep water. Returns how
## many it placed.
func spawn_fleet(near: Vector3, fleet: Array = Types.FLEET, seed_v := 1890) -> int:
	rng.seed = seed_v
	_roads = near
	_patrol = anchorage(near)
	var spots: Array = []     # [pos, swing radius]
	var placed := 0
	for entry: Array in fleet:
		var kind := String(entry[0])
		var sp: Dictionary = Types.spec(kind)
		var hull := _hull_of(sp)
		for i in int(entry[1]):
			var spot := _roads_spot(near, hull, String(sp.role), spots)
			# No room in the shallows her role likes: anywhere deep enough.
			if spot.is_empty(): spot = _roads_spot(near, hull, "navy", spots)
			if spot.is_empty(): continue
			spots.append([spot.pos, spot.swing])
			var s := add_vessel(kind, spot.pos, _upwind() + rng.randf_range(-0.3, 0.3))
			s.home = spot.pos
			s.swing = spot.swing
			_let_go(s)
			s.t_next = rng.randf_range(0.2, 1.0) * _wait(String(sp.role))
			placed += 1
	fill_quays(true)
	if sailors == null:
		sailors = Sailors.new()
		sailors.name = "Sailors"
		add_child(sailors)
		sailors.setup(self)
	return placed

## The first battleships' squadron as before (tests, studies): `count` in
## line ahead on a patrol circle near `near`.
func spawn_squadron(near: Vector3, count := 3) -> bool:
	var spot := anchorage(near)
	if spot.is_empty(): return false
	_patrol = spot
	var c: Vector3 = spot.centre
	var radius: float = spot.radius
	var lead := atan2(near.z - c.z, near.x - c.x)
	for i in count:
		var a := lead + i * (170.0 / radius)
		var p := c + Vector3(cos(a), 0.0, sin(a)) * radius
		var tangent := Vector3(sin(a), 0.0, -cos(a))
		var s := add_vessel("battleship", p, atan2(-tangent.x, -tangent.z))
		s.home = p
		s.order = {"kind": "patrol", "centre": c, "radius": radius, "dir": -1.0, "until": INF}
		var b: RefCounted = s.body
		b.ring(2)
		b.throttle = 0.5
		b.vel = -b.basis().z * 5.5
	return true

func _hull_of(sp: Dictionary) -> RefCounted:
	return HullForm.make(sp.hull) if sp.has("hull") else HullForm.new()

## A place in the roads for a hull: deep enough, not too deep for her role,
## clear all round her swing, apart from the others' swings, calm if it can be.
func _roads_spot(near: Vector3, hull: RefCounted, role: String, spots: Array) -> Dictionary:
	var need := need_of(hull)
	var most: float = maxf(ROADS_DEPTH.get(role, 40.0), need + 6.0)
	var best := {}
	var best_score := -INF
	for r0 in range(120, 3000, 60):
		var n := 10 + r0 / 40
		var off := rng.randf() * TAU
		for k in n:
			var a := off + TAU * k / n
			var c := near + Vector3(cos(a), 0.0, sin(a)) * r0
			c.y = sea_y     # `near` is the camera's pivot, up on the land: spots compare flat
			var d := depth_at(c.x, c.z)
			if d < need or d > most: continue
			if harbours != null and harbours.blocks(c.x, c.z): continue
			var swing: float = hull.length * 0.55 + d * 3.0 + 10.0
			var apart := true
			for o: Array in spots:
				if (o[0] as Vector3).distance_to(c) < (swing + float(o[1])) * 0.75: apart = false
			if not apart: continue
			if not _clear_circle(c, swing, hull.draught + 1.0, 12): continue
			var calm := float(harbours.calm_at(c.x, c.z)) if harbours != null else 0.0
			var score := calm * 300.0 - float(r0)
			if score > best_score:
				best_score = score
				best = {"pos": Vector3(c.x, sea_y, c.z), "swing": swing}
		if not best.is_empty() and r0 > float(best_score) * -1.0 + 240.0: break
	return best

## A vessel of a ship_types.gd kind on the water at `at`, heading `heading`.
func add_vessel(kind: String, at: Vector3, heading: float, paint := {}) -> Dictionary:
	var sp: Dictionary = Types.spec(kind)
	var hull := _hull_of(sp)
	var body := Warship.new(hull, sp)
	body.auto_sample = false
	var n := int(_names.get(kind, 0))
	_names[kind] = n + 1
	var names: Array = sp.get("names", ["Vessel"])
	body.name = String(names[n % names.size()])
	body.place(Vector3(at.x, sea_y, at.z), heading)
	body.wind = wind
	var model: Node3D
	if kind == "battleship":
		model = Model.new()
		model.build(hull, {"bands": n % 4, "band": Color(0.92, 0.92, 0.9)})
	else:
		model = VesselModel.new()
		var lv: Array = sp.get("liveries", [{}])
		model.build_vessel(hull, sp, paint if not paint.is_empty() else lv[n % lv.size()])
	model.name = body.name.replace(" ", "").replace("'", "")
	add_child(model)
	var wake := Wake.new()
	wake.name = model.name + "Wake"
	wake.water = water
	wake.beam = hull.beam
	wake.sea_rest = sea_y
	var sea_obj: Variant = look.get("water") if look != null else null
	if sea_obj != null and sea_obj.get("material") is ShaderMaterial: wake.sea_material = sea_obj.material
	add_child(wake)
	var s := {"body": body, "model": model, "wake": wake, "order": {"kind": "stop"}, "id": ships.size(),
		"kind": kind, "role": String(sp.get("role", "navy")), "home": at, "t_next": 60.0,
		"prev": body.transform(), "cur": body.transform(), "every": 1, "stepped": 0, "sk": 0, "spec": sp}
	model.transform = s.cur
	ships.append(s)
	if sp.has("planes"):
		# Her seaplanes and the derrick that works them (liner_air.gd).
		var air := LinerAir.new()
		air.name = model.name + "Air"
		add_child(air)
		air.setup(self, s)
		s.air = air
	return s

## Takes a vessel out of the world (a Rival ship gone or sunk).
func remove_vessel(s: Dictionary) -> void:
	ships.erase(s)
	for k in ["model", "wake", "air"]:
		if s.has(k) and s[k] is Node and is_instance_valid(s[k]): (s[k] as Node).queue_free()

## Ships join the land battles (gunnery.gd) of `walkers` (walkers.gd).
var gunnery: Node3D
func join_battles(walkers: Node3D) -> void:
	gunnery = Gunnery.new()
	gunnery.name = "Gunnery"
	add_child(gunnery)
	gunnery.setup(self, walkers)

## Back-compatible: a battleship (index picks her name and bands).
func add_ship(at: Vector3, heading: float, _index: int, order: Dictionary) -> Dictionary:
	var s := add_vessel("battleship", at, heading)
	s.order = order
	return s

func nearest(to: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for s in ships:
		var d := (s.body.pos as Vector3).distance_to(to)
		if d < bd:
			bd = d
			best = s
	return best

## Let go of her (the helm): she makes for her place in the roads.
func release(s: Dictionary) -> void:
	s.erase("anchor")
	s.order = {"kind": "go", "to": s.home, "then": "anchor", "since": clock, "best": INF}

# --- the step -------------------------------------------------------------------

var phys_usec := 0            ## time in the fleet's physics, for the log
func _physics_process(step_dt: float) -> void:
	if not water.is_valid(): return
	var t_phys := Time.get_ticks_usec()
	_physics(step_dt)
	phys_usec += Time.get_ticks_usec() - t_phys

func _physics(step_dt: float) -> void:
	_tick += 1
	var dt := _paced(step_dt)
	clock += dt
	_wind()
	_berth_tick(dt)
	_war_tick(dt)
	if _tick % 30 == 0: _lod()
	_sample()
	var due: Array[Dictionary] = []
	for s in ships:
		if (_tick + int(s.id)) % int(s.every) == 0: due.append(s)
	_contacts(due)
	for s in due:
		var b: RefCounted = s.body
		var sdt := dt * float(s.every)
		_captain(s, sdt)
		_chain(s)
		b.wind = wind
		s.prev = s.cur
		b.steer(sdt, water, ground)
		# Bad numbers or flung clear of the sea: refloated at once (the
		# rest of _stranded is checked on her berth tick).
		var o2: Vector3 = b.pos
		if not (is_finite(o2.y) and absf(o2.y - sea_y) < 30.0) and not s.get("sinking", false): _rescue(s)
		s.cur = b.transform()
		s.stepped = _tick

## The step's length, kept up with the sea's own clock: the swell runs on
## the look's time (frame time), and when a slow frame runs fewer physics
## steps than it is owed (max_physics_steps_per_frame) the fleet would fall
## behind a sea that has moved on, so its hulls meet a sea running fast, and
## their samples' rates (read against the fleet's clock) come out too steep.
## The time owed is made up a little each step (at most one step's worth).
var _look_t := -1.0
var _owed := 0.0
func _paced(dt: float) -> float:
	if look == null: return dt
	var lt = look.get("_time")
	if not (lt is float): return dt
	if _look_t >= 0.0: _owed = clampf(_owed + (float(lt) - _look_t) - dt, -0.5, 2.0)
	_look_t = float(lt)
	var extra := clampf(_owed, 0.0, dt)
	_owed -= extra
	return dt + extra

## The sea's reads for this step: one for each hull stepped every step (the
## near ones), the rest of the budget round the whole fleet.
func _sample() -> void:
	if ships.is_empty(): return
	var t0 := Time.get_ticks_usec()
	var done := 0
	# Near hulls first (one read each, from where the last step left off),
	# then round the fleet, until the budget's reads or time are spent; at
	# least two reads a step. Hulls extrapolate between reads (0.6 s at most).
	var n := ships.size()
	for k in n:
		if done >= SAMPLE_BUDGET / 2 or (done >= 2 and Time.get_ticks_usec() - t0 > SAMPLE_USEC / 2): break
		_near_cursor = (_near_cursor + 1) % n
		var s: Dictionary = ships[_near_cursor]
		if int(s.every) != 1: continue
		(s.body as RefCounted).refresh(int(s.sk), water)
		s.sk = (int(s.sk) + 1) % 4
		done += 1
	var m := n * 4
	while done < SAMPLE_BUDGET and (done < 2 or Time.get_ticks_usec() - t0 < SAMPLE_USEC):
		_cursor = (_cursor + 1) % m
		var b: RefCounted = ships[_cursor / 4].body
		b.refresh(_cursor % 4, water)
		done += 1

## How often each hull is stepped, by her distance from the eye.
func _lod() -> void:
	if eye == null: return
	var e := _eye_at()
	for s in ships:
		var d := (s.body.pos as Vector3).distance_to(e)
		var k := String(s.order.get("kind", ""))
		var ev := 1
		# A hull lying still (anchored, alongside) is stepped every third step
		# unless the eye is right over her: the whole roads sit within 900 m of
		# the city camera, and 19 hulls every step cost ~5 ms.
		var still := k == "anchor" or k == "fish" or (k == "berth" and String(s.order.get("phase", "")) == "moored")
		if k == "helm" or d < 350.0: ev = 1
		elif still: ev = 3 if d < 2200.0 else 6
		elif s.has("war_home") and k == "go": ev = 2 if d < 2200.0 else 4   # keeping clear of a fight: a slow passage, coarser steps
		elif d < 900.0: ev = 1
		elif d < 2200.0: ev = 2
		else: ev = 4
		s.every = ev

## The breeze over the roads follows the look's wind slowly (half a degree a
## second): the look's own direction swings with where the camera is, and a
## fleet at anchor swinging with every camera move drags round its anchors.
func _wind(now := false) -> void:
	if look == null or (not now and _tick % 60 != 1): return
	var wd = look.get("wind_direction")
	if not (wd is Vector2) or (wd as Vector2).length() < 0.1: return
	var want := atan2((wd as Vector2).y, (wd as Vector2).x)
	var cur := atan2(wind.z, wind.x)
	var a := want if now else rotate_toward(cur, want, deg_to_rad(0.5))
	wind = Vector3(cos(a), 0.0, sin(a)) * WIND_SPEED

func _eye_at() -> Vector3:
	if eye == null: return Vector3.ZERO
	return eye.global_position if eye.is_inside_tree() else eye.position

## The heading straight into the wind.
func _upwind() -> float:
	return atan2(wind.x, wind.z)

var _frame_n := 0
func _process(delta: float) -> void:
	_frame_n += 1
	var t := Engine.get_physics_interpolation_fraction()
	var near := {}
	var nd := INF
	var e := _eye_at()
	for s in ships:
		var a: Transform3D = s.prev
		var c: Transform3D = s.cur
		var u := clampf((float(_tick - int(s.stepped)) + t) / float(s.every), 0.0, 1.0)
		var xf := Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(c.basis.get_rotation_quaternion(), u)), a.origin.lerp(c.origin, u))
		var model: Node3D = s.model
		model.transform = xf
		var b: RefCounted = s.body
		var d := e.distance_to(xf.origin) if eye != null else 0.0
		# Smoke, sails and bunting: every frame close to, every third frame
		# (each ship on her own) past 600 m, and the flags not at all past
		# 2.5 km, where they are a pixel.
		if d < 600.0 or (_frame_n + int(s.id)) % 3 == 0:
			model.set_steam(absf(b.throttle))
			if model.has_method("set_rig"): model.set_rig(b.sail_set, wind, b.rudder)
			if d < 2500.0: model.set_flags(stance_of(s), wind - (b.vel as Vector3))
		if d < 5000.0 or eye == null:
			var bow := xf * Vector3(0.0, 0.0, -b.hull.half_length_fwd(0.0))
			var stern := xf * Vector3(0.0, 0.0, b.hull.half_length_aft(0.0) - minf(3.0, b.hull.length * 0.05))
			s.wake.refresh = d < 1200.0
			(s.wake as Node).track(delta, bow, stern, xf.basis.x, b.speed_ahead())
		if eye != null and d < nd and absf(b.speed_ahead()) > 0.5:
			nd = d
			near = s
	_sea_wake(near)
	if sailors != null: sailors.step(delta)

## What her flags show: "battle" (a man-of-war on patrol, or cleared for
## action at the helm), "moored" (at anchor, alongside, or lying stopped),
## else "neutral" (under way).
func stance_of(s: Dictionary) -> String:
	var k := String(s.order.get("kind", ""))
	var navy_role := String(s.get("role", "")) == "navy"
	if navy_role and (k == "patrol" or bool(s.get("battle", false))): return "battle"
	if k == "anchor" or k == "stop" or (k == "berth" and String(s.order.get("phase", "")) == "moored"): return "moored"
	if k == "helm" and absf(float(s.body.speed_ahead())) < 0.3 and s.has("anchor"): return "moored"
	return "neutral"

## The sea's own V (EndlessSea.other_track) under the nearest ship under way.
func _sea_wake(s: Dictionary) -> void:
	var sea: RefCounted = look.get("water") if look != null else null
	if sea == null or not sea.has_method("other_track"): return
	if s.is_empty():
		sea.other_track([] as Array[Vector4], Vector2.ZERO)
		return
	var pts: Array[Vector4] = []
	var w: Node = s.wake
	for p: Dictionary in w._pts:
		var age: float = w._now - float(p.t)
		if pts.size() >= 40: break
		pts.append(Vector4((p.stern as Vector2).x, (p.stern as Vector2).y, age, clampf(float(p.speed) / 6.0, 0.0, 1.0)))
	var st: Vector3 = (s.model as Node3D).global_position
	sea.other_track(pts, Vector2(st.x, st.z))

# --- anchors ----------------------------------------------------------------------

func _hawse(b: RefCounted) -> Vector3:
	return b.to_world(Vector3(0.0, b.hull.freeboard * 0.6, -b.hull.half_length_fwd(0.0) * 0.93))

## Lets go her anchor under the bow, with chain of about four times the depth.
func _let_go(s: Dictionary) -> void:
	var b: RefCounted = s.body
	var h := _hawse(b)
	var bed := float(ground.call(h.x, h.z))
	var depth := maxf(h.y - bed, 2.0)
	var scope: float = depth * 4.0 + b.hull.length * 0.1
	# She drops back on it: the anchor lies a little ahead of the bow.
	var fwd: Vector3 = -(b.basis() as Basis).z
	fwd.y = 0.0
	var a := h + fwd.normalized() * sqrt(maxf(scope * scope - depth * depth, 0.0)) * 0.55
	a.y = float(ground.call(a.x, a.z))
	s.anchor = a
	s.scope = scope
	s.order = {"kind": "anchor"}
	b.ring(0)
	b.sail_order = 0.0
	b.rudder_order = 0.0

## The chain: slack on the bed until she drops back far enough to lift it,
## then a pull that stiffens as it comes taut; past the anchor's holding she
## drags it.
func _chain(s: Dictionary) -> void:
	if not s.has("anchor"): return
	var b: RefCounted = s.body
	var h := _hawse(b)
	var a: Vector3 = s.anchor
	var depth := maxf(h.y - a.y, 1.0)
	var scope: float = s.scope
	var reach := sqrt(maxf(scope * scope - depth * depth, 1.0))
	var d := Vector3(a.x - h.x, 0.0, a.z - h.z)
	var len := d.length()
	var rest := reach * 0.6
	if len <= rest or len < 1e-3: return
	var dir := d / len
	var t := mass_t(b)
	var x := len - rest
	var stretch: float = -(b.point_velocity(h) as Vector3).dot(dir)
	var f := maxf(t * (4.0 * x + 4.0 * x * x / maxf(reach - rest, 1.0)) - t * 50.0 * stretch, 0.0)
	var hold: float = b.mass * Warship.G * 0.03
	if f > hold:
		# Dragging: the anchor ploughs toward her.
		s.anchor = a + Vector3(-dir.x, 0.0, -dir.z) * minf((f - hold) / maxf(t * 4.0, 1.0), 0.5) * 0.02
		f = hold
	b.add_force_at((dir + Vector3.DOWN * depth / scope * 0.5) * f, h)

static func mass_t(b: RefCounted) -> float:
	return float(b.mass) / 1000.0

# --- captains -----------------------------------------------------------------

func _wait(role: String) -> float:
	match role:
		"navy": return rng.randf_range(300.0, 720.0)
		"merchant": return rng.randf_range(300.0, 720.0)
		"yacht": return rng.randf_range(240.0, 600.0)
		"fishing": return rng.randf_range(150.0, 420.0)
	return 300.0

## A captain's orders for one step: the course, the telegraph and the sails.
func _captain(s: Dictionary, dt: float) -> void:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	match String(o.get("kind", "stop")):
		"helm": return
		"stop":
			b.ring(0)
			b.sail_order = 0.0
			b.rudder_order = 0.0
		"anchor":
			b.ring(0)
			b.sail_order = 0.0
			b.rudder_order = 0.0
			s.t_next = float(s.t_next) - dt
			# A ship with a working party ashore waits for it before sailing.
			if float(s.t_next) <= 0.0 and not bool(s.get("working", false)): _errand(s)
		"go":
			_go_step(s, dt)
		"fish":
			b.sail_order = 0.0
			b.rudder_order = 0.0
			if clock > float(o.until): _home(s)
		"patrol":
			var c: Vector3 = o.centre
			var p: Vector3 = b.pos
			var a := atan2(p.z - c.z, p.x - c.x)
			var dir: float = o.dir
			var ahead := a + dir * (0.32 + 120.0 / float(o.radius))
			var target := c + Vector3(cos(ahead), 0.0, sin(ahead)) * float(o.radius)
			var want := atan2(-(target.x - p.x), -(target.z - p.z))
			_steer_to(b, _clear_course(b, want))
			b.ring(_keep_station(s))
			if clock > float(o.get("until", INF)): _home(s)
		"berth":
			_berth_step(s, dt)

## Her next errand, by her role, when her time at anchor is up.
func _errand(s: Dictionary) -> void:
	var b: RefCounted = s.body
	var role := String(s.role)
	var held: Vector3 = s.anchor
	# The roads stay mostly at anchor: no more than a quarter of them out at once.
	var away := 0
	for o in ships:
		var ok := String(o.order.get("kind", ""))
		if ok != "anchor" and ok != "berth": away += 1
	if away >= maxi(ships.size() / 4, 1):
		s.t_next = rng.randf_range(30.0, 90.0)
		return
	s.erase("anchor")
	match role:
		"navy":
			var out := 0
			for o in ships:
				if String(o.role) == "navy" and String(o.order.get("kind", "")) != "anchor": out += 1
			if out > 0 or (_patrol.is_empty() and harbours == null):
				s.anchor = held
				s.order = {"kind": "anchor"}
				s.t_next = _wait(role)
				return
			var slot := _free_slot_for(s) if rng.randf() < 0.4 else {}
			if not slot.is_empty():
				s.order = {"kind": "berth", "slot": slot, "phase": "approach", "until": clock + rng.randf_range(180.0, 420.0)}
			elif not _patrol.is_empty():
				s.order = {"kind": "patrol", "centre": _patrol.centre, "radius": _patrol.radius, "dir": -1.0, "until": clock + rng.randf_range(240.0, 480.0)}
			else:
				s.anchor = held
				s.order = {"kind": "anchor"}
				s.t_next = _wait(role)
		"merchant":
			var slot := _free_slot_for(s) if b.has_engine() and rng.randf() < 0.6 else {}
			if not slot.is_empty():
				s.order = {"kind": "berth", "slot": slot, "phase": "approach", "until": clock + rng.randf_range(150.0, 360.0)}
			else:
				_go(s, _open_point(s.home, rng.randf_range(1200.0, 2000.0), need_of(b.hull) + 6.0, need_of(b.hull)), "home")
		"yacht":
			_go(s, _open_point(s.home, rng.randf_range(500.0, 1100.0), need_of(b.hull) + 3.0, need_of(b.hull)), "home")
		"fishing":
			_go(s, _open_point(s.home, rng.randf_range(500.0, 1200.0), 12.0, need_of(b.hull)), "fish")
	if String(s.order.get("kind", "")) == "go" and (s.order.to as Vector3) == s.home:
		# Nowhere to go from here: she stays as she lies (the anchor never moved).
		s.anchor = held
		s.order = {"kind": "anchor"}
		s.t_next = _wait(role)

func _go(s: Dictionary, to: Vector3, then: String, routed := false) -> void:
	s.order = {"kind": "go", "to": to, "then": then, "since": clock, "best": INF, "routed": routed}

func _home(s: Dictionary) -> void:
	_go(s, s.home, "anchor")

## A point `dist` m from `from` that a hull can reach in a straight line
## (`lane` m of water all the way) with `need` m there, the deepest of a dozen
## bearings; `from` if none.
func _open_point(from: Vector3, dist: float, need: float, lane := 0.0) -> Vector3:
	var best := from
	var bd := -INF
	var off := rng.randf() * TAU
	for k in 12:
		var a := off + TAU * k / 12.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var ok := true
		var step := 60.0
		var t := step
		while t <= dist:
			var p := from + dir * t
			if not passable(p.x, p.z, minf(lane, need) if lane > 0.0 else need):
				ok = false
				break
			t += step
		if not ok: continue
		var q := from + dir * dist
		if depth_at(q.x, q.z) < need: continue
		var d := depth_at(q.x, q.z) + rng.randf() * 10.0
		if d > bd:
			bd = d
			best = Vector3(q.x, sea_y, q.z)
	return best

## Making for o.to: steer for it (round shoals; tacking if it is to windward),
## steam or sail at a speed for how far is left, and at the end do o.then.
func _go_step(s: Dictionary, dt := 0.0) -> void:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	var p: Vector3 = b.pos
	var to: Vector3 = o.to
	var rel := Vector3(to.x - p.x, 0.0, to.z - p.z)
	var left := rel.length()
	var L: float = b.hull.length
	# A routed passage (a steamer sent round islands): the water route's
	# corners first, counting each one rounded as headway.
	if bool(o.get("routed", false)) and b.has_engine() and left > L * 4.0:
		var n := (o.get("route", PackedVector3Array()) as PackedVector3Array).size()
		if _follow_route(s, to, dt):
			if (o.route as PackedVector3Array).size() < n or b.speed_ahead() > 1.5: o.since = clock
			return
	var anchoring := String(o.then) == "anchor"
	# Giving up: no nearer in two minutes (or hard aground) and she stops here.
	if left < float(o.best) - 25.0:
		o.best = left
		o.since = clock
	if clock - float(o.since) > 150.0 or (b.grounded > 0.15 and clock - float(o.since) > 30.0):
		if anchoring or String(o.then) == "home":
			s.home = Vector3(p.x, sea_y, p.z) if depth_at(p.x, p.z) > b.hull.draught + 1.0 else s.home
			_let_go(s)
			s.t_next = _wait(String(s.role))
		else:
			_home(s)
		return
	var arrive := maxf(L * 1.2, 40.0) if anchoring else maxf(L * 2.0, 80.0)
	var want := atan2(-rel.x, -rel.z)
	if anchoring and left < L * 3.0 and not b.has_engine():
		want = _upwind()                 # round up head to wind and lose way
	elif not b.has_engine():
		want = _sail_course(s, want)
	want = _clear_course(b, want)
	_steer_to(b, want)
	var v: float = b.speed_ahead()
	if b.has_engine():
		var tel := 2
		if left < L * 4.0: tel = 1
		if anchoring and left < arrive: tel = -1 if v > 1.0 else 0
		b.ring(tel)
		b.sail_order = 0.0
	else:
		b.sail_order = 1.0 if left > L * 6.0 else (0.45 if left > L * 3.0 else (0.0 if anchoring else 0.3))
	if left < arrive:
		if anchoring:
			# (In action she lets go with way still on her: the cable checks her.)
			if absf(v) < 0.7 or bool(s.get("battle", false)): _arrived(s)
		else:
			_arrived(s)

func _arrived(s: Dictionary) -> void:
	var o: Dictionary = s.order
	match String(o.then):
		"anchor":
			_let_go(s)
			s.t_next = 1.0e9 if bool(s.get("battle", false)) else _wait(String(s.role))
		"fish":
			s.order = {"kind": "fish", "until": clock + rng.randf_range(120.0, 300.0)}
		_:
			_home(s)

## A sailing ship's course for `want`: straight if she can lay it, else close
## hauled on the tack nearer it, going about when the other tack lays it better.
func _sail_course(s: Dictionary, want: float) -> float:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	var square := false
	for sl: Dictionary in b.sails:
		if bool(sl.get("square", false)): square = true
	var nogo := deg_to_rad(68.0 if square else 50.0)
	var up := _upwind()
	var d := wrapf(want - up, -PI, PI)
	if absf(d) >= nogo:
		o.tack = signf(d)
		return want
	if not o.has("tack"):
		o.tack = signf(d) if absf(d) > 0.01 else 1.0
		o.tack_t = clock
	if float(o.tack) * d < -nogo * 0.35 and clock - float(o.get("tack_t", 0.0)) > 25.0:
		o.tack = -float(o.tack)
		o.tack_t = clock
	return up + float(o.tack) * (nogo + 0.08)

func _steer_to(b: RefCounted, want: float) -> void:
	var err := wrapf(want - b.yaw(), -PI, PI)
	# Damping on the swing by her size: a boat swings fast, a battleship slow.
	var damp := clampf(b.hull.length * 0.12, 2.0, 14.0)
	b.rudder_order = clampf(-1.8 * err + damp * (b.ang as Vector3).y, -Warship.RUDDER_MAX, Warship.RUDDER_MAX)

## Turns a course away from shoal water ahead: probes along it and either side.
func _clear_course(b: RefCounted, want: float) -> float:
	var p: Vector3 = b.pos
	var need := need_of(b.hull)
	var L: float = b.hull.length
	for dist: float in [L + 30.0, L * 2.0 + 60.0]:
		var q := p + Vector3(-sin(want), 0.0, -cos(want)) * dist
		if not passable(q.x, q.z, need):
			var best := want
			var deepest := -INF
			for turn: float in [-0.9, -0.5, 0.5, 0.9]:
				var w := want + turn
				var r := p + Vector3(-sin(w), 0.0, -cos(w)) * dist
				var dd := depth_at(r.x, r.z) if passable(r.x, r.z, need) else -1.0
				if dd > deepest:
					deepest = dd
					best = w
			return best
	return want

## A way through the water from `from` to `to` for a hull, round shoals,
## land and the works: waypoints on a 16 m grid (A*), the straight line if
## it is clear, empty if there is no way.
const ROUTE_CELL := 16.0
func water_route(from: Vector3, to: Vector3, hull: RefCounted, me: Dictionary = {}, margin := 400.0, cell := ROUTE_CELL) -> PackedVector3Array:
	var need: float = float(hull.draught) + 1.0
	if _line_clear(from, to, need): return PackedVector3Array([to])
	var lo := Vector2(minf(from.x, to.x), minf(from.z, to.z)) - Vector2.ONE * margin
	var hi := Vector2(maxf(from.x, to.x), maxf(from.z, to.z)) + Vector2.ONE * margin
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, ceili((hi.x - lo.x) / cell), ceili((hi.y - lo.y) / cell))
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var a := Vector2i(roundi((from.x - lo.x) / cell), roundi((from.z - lo.y) / cell))
	var z := Vector2i(roundi((to.x - lo.x) / cell), roundi((to.z - lo.y) / cell))
	for x in g.region.size.x:
		for y in g.region.size.y:
			var c := Vector2i(x, y)
			if (c - a).length_squared() <= 2 or (c - z).length_squared() <= 2: continue
			var wx := lo.x + x * cell
			var wz := lo.y + y * cell
			# Shoal water is a long way round, not a wall: a harbour's
			# basin may be shallow all the way out.
			var dw := depth_at(wx, wz)
			if dw < float(hull.draught) + 0.2 or (harbours != null and harbours.blocks(wx, wz)): g.set_point_solid(c)
			elif dw < need: g.set_point_weight_scale(c, 12.0)
			elif dw < need + 1.5: g.set_point_weight_scale(c, 3.0)
	# Ships lying at anchor or alongside are kept clear of too.
	for o in ships:
		if o == me or not String(o.order.get("kind", "")) in ["anchor", "berth"]: continue
		var op: Vector3 = o.body.pos
		var rr: float = float(o.body.hull.length) * 0.5 + 12.0
		var oc := Vector2i(roundi((op.x - lo.x) / cell), roundi((op.z - lo.y) / cell))
		var k := ceili(rr / cell)
		for dx in range(-k, k + 1):
			for dy in range(-k, k + 1):
				var c := oc + Vector2i(dx, dy)
				if not g.is_in_boundsv(c) or (c - a).length_squared() <= 9 or (c - z).length_squared() <= 9: continue
				if Vector2(dx, dy).length() * cell <= rr: g.set_point_solid(c)
	var cells := g.get_id_path(a, z)
	if cells.is_empty() and not me.is_empty(): return water_route(from, to, hull)
	if cells.is_empty(): return PackedVector3Array()
	var pts := PackedVector3Array()
	for c in cells: pts.append(Vector3(lo.x + c.x * cell, sea_y, lo.y + c.y * cell))
	pts[pts.size() - 1] = to
	# Corners only: drop each point the line from the last kept one clears.
	var out := PackedVector3Array()
	var from_p := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _line_clear(from_p, pts[j], need): j -= 1
		out.append(pts[j])
		from_p = pts[j]
		i = j + 1
	return out

func _line_clear(a: Vector3, b: Vector3, need: float) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := maxi(ceili(d.length() / 8.0), 1)
	for k in range(1, n + 1):
		var t := float(k) / n
		if not passable(a.x + d.x * t, a.z + d.y * t, need): return false
	return true

## Follows o.route toward its last point: true while there are corners
## left to round (and she was steered for the next), false on the last leg.
func _follow_route(s: Dictionary, goal: Vector3, dt: float) -> bool:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	var p: Vector3 = b.pos
	# A fresh route at first, when the goal has moved, or when she has sat
	# stuck a while, on the ground or against another ship (from where she
	# now lies).
	var stuck: bool = absf(b.speed_ahead()) < 0.3
	o.stuck_t = float(o.get("stuck_t", 0.0)) + dt if stuck else 0.0
	var old: Vector3 = o.get("route_goal", Vector3.INF)
	if not o.has("route") or old.distance_to(goal) > 30.0 or float(o.stuck_t) > 15.0:
		var r0 := water_route(p, goal, b.hull, s)
		# Round the far side of an island: a wider, coarser look.
		if r0.is_empty(): r0 = water_route(p, goal, b.hull, s, 1600.0, 32.0)
		o.route = r0
		o.route_goal = goal
		o.stuck_t = 0.0
		if r0.is_empty():
			# No way in by water from where she lies: she gives it up and
			# isn't sent again for a while.
			s.no_quay_until = clock + 900.0
			_home(s)
			return true
	var r: PackedVector3Array = o.route
	while r.size() > 1 and Vector2(r[0].x - p.x, r[0].z - p.z).length() < maxf(float(b.hull.length), 30.0):
		r.remove_at(0)
	o.route = r
	if r.size() <= 1: return false
	var to := Vector3(r[0].x - p.x, 0.0, r[0].z - p.z)
	_steer_to(s.body, _clear_course(b, atan2(-to.x, -to.z)))
	_drive(b, 2)
	return true

## Half ahead, easing to slow when close astern of the next ship on patrol.
func _keep_station(s: Dictionary) -> int:
	var b: RefCounted = s.body
	var fwd := -(b.basis() as Basis).z
	var order := 2
	for o in ships:
		if o == s or String(o.order.get("kind", "")) != "patrol": continue
		var d: Vector3 = (o.body.pos as Vector3) - (b.pos as Vector3)
		var ahead := d.dot(fwd)
		if ahead > 0.0 and ahead < 260.0 and absf(d.dot((b.basis() as Basis).x)) < 60.0:
			order = 1 if ahead > 170.0 else 0
	return order

## Hulls (each a chain of five circles along her) push apart where they touch.
func _contacts(due: Array[Dictionary]) -> void:
	for i in due.size():
		for j in range(i + 1, due.size()):
			var a: RefCounted = due[i].body
			var b: RefCounted = due[j].body
			if (a.pos as Vector3).distance_to(b.pos) > (a.hull.length + b.hull.length) * 0.5 + 10.0: continue
			var mu: float = 1.0 / (1.0 / a.mass + 1.0 / b.mass)
			for ka in 5:
				var fa: float = (ka - 2) * a.hull.length * 0.19
				var pa: Vector3 = a.to_world(Vector3(0.0, 0.0, -fa))
				var ra: float = a.hull.half_breadth(fa / (a.hull.length * 0.5), 0.0) + 0.5
				for kb in 5:
					var fb: float = (kb - 2) * b.hull.length * 0.19
					var pb: Vector3 = b.to_world(Vector3(0.0, 0.0, -fb))
					var rb: float = b.hull.half_breadth(fb / (b.hull.length * 0.5), 0.0) + 0.5
					var d := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
					var gap := d.length() - ra - rb
					if gap >= 0.0 or d.length() < 1e-3: continue
					var n := d / d.length()
					var at := pa + n * ra
					var rel: float = ((b.point_velocity(at) as Vector3) - (a.point_velocity(at) as Vector3)).dot(n)
					var f := n * maxf(-gap * mu * 0.4 - rel * mu * 0.25, 0.0)
					a.add_force_at(-f, at)
					b.add_force_at(f, at)

# --- berths -------------------------------------------------------------------

## Free quay faces that fit a hull, as slots {centre, along, face, key}: `along`
## the way she heads when alongside (she runs in along it), `face` out to sea.
func berth_slots(hull: RefCounted) -> Array:
	var out: Array = []
	if harbours == null: return out
	_rubble_memo.clear()
	for bt: Dictionary in harbours.berths(hull.draught + 2.0):
		_berth_slot(bt, hull, out)
	return out

## The slot (if any) a hull takes at one quay face `bt`, added to `out`.
func _berth_slot(bt: Dictionary, hull: RefCounted, out: Array) -> void:
	if true:
		var face: Vector3 = bt.face
		var base: Vector3 = (bt.pos as Vector3) + face * (hull.beam * 0.5 + 1.2)
		base.y = sea_y
		# She lies along the face, her middle anywhere off this cell's length
		# of it or half her own length past: a slip in a crowded basin is a
		# little longer than a boat, not centred on any one quay stone.
		var t := Vector3(-face.z, 0.0, face.x)
		var found := false
		var reach := minf(hull.length * 0.5, 12.0)
		var shift := 0.0
		while shift <= reach and not found:
			for sh: float in ([0.0] if shift == 0.0 else [shift, -shift]):
				if found: break
				var centre := base + t * sh
				for along: Vector3 in [t, -t]:
					var sl := {"centre": centre, "along": along, "face": face, "key": "%d,%d" % [(bt.cell as Vector2i).x, (bt.cell as Vector2i).y], "length": hull.length, "beam": hull.beam, "run": run_in(hull)}
					if _clashes(sl, out): continue
					if _quay_share(centre, along, face, hull) < 0.6: continue
					if _fits(centre, along, hull):
						out.append(sl)
						found = true
						break
			shift += 1.5
		# A ship (over 25 m) lies alongside or not at all.
		if found or hull.length > 25.0: return
		# Else bows-to, Mediterranean fashion: her stem 2.5 m off the
		# quay (a plank ashore), square to it, the run-in straight out to sea. The stepped
		# quays of a crowded harbour have faces a cell or two long, too short
		# to lie along but wide enough for a beam.
		var bow: Vector3 = (bt.pos as Vector3) + face * (hull.length * 0.5 + 2.5)
		bow.y = sea_y
		for sh: float in [0.0, 1.5, -1.5]:
			var centre := bow + t * sh
			var sl := {"centre": centre, "along": -face, "face": face, "key": "%d,%d" % [(bt.cell as Vector2i).x, (bt.cell as Vector2i).y], "length": hull.length, "beam": hull.beam, "run": run_in(hull), "bows": true}
			if _clashes(sl, out): continue
			if _fits(centre, -face, hull, 1.5):
				out.append(sl)
				break

## How much of her length alongside has a quay face beside her (works a
## couple of metres off her side, toward `-face`), not a beach or open water:
## a hull shifted along the face must not end up lying along the shore.
func _quay_share(c: Vector3, along: Vector3, face: Vector3, hull: RefCounted) -> float:
	var n := 0
	var hit := 0
	var f: float = -hull.length * 0.5 + 1.0
	while f <= hull.length * 0.5 - 1.0:
		var p: Vector3 = c + along * f - face * (float(hull.beam) * 0.5 + 2.0)
		n += 1
		if harbours.blocks(p.x, p.z): hit += 1
		f += 2.0
	return float(hit) / maxf(n, 1)

## Whether slot `a` would put her within 1.5 m of a hull in any of `others`
## (their berths as rectangles, her length along `along`, her beam across).
func _clashes(a: Dictionary, others: Array) -> bool:
	for b: Dictionary in others:
		if _overlap(a, b, 1.5): return true
	return false

## The water a slot's run-in crosses, as a slot-shaped rectangle.
static func _lane(a: Dictionary) -> Dictionary:
	var run := float(a.get("run", 30.0))
	return {"centre": (a.centre as Vector3) - (a.along as Vector3) * (float(a.length) * 0.5 + run * 0.5), "along": a.along, "length": run, "beam": a.get("beam", float(a.length) * 0.2)}

static func _overlap(a: Dictionary, b: Dictionary, gap: float) -> bool:
	var ca := Vector2((a.centre as Vector3).x, (a.centre as Vector3).z)
	var cb := Vector2((b.centre as Vector3).x, (b.centre as Vector3).z)
	var ua := Vector2((a.along as Vector3).x, (a.along as Vector3).z).normalized()
	var ub := Vector2((b.along as Vector3).x, (b.along as Vector3).z).normalized()
	var ha := Vector2(float(a.length) * 0.5 + gap * 0.5, float(a.get("beam", a.length * 0.2)) * 0.5 + gap * 0.5)
	var hb := Vector2(float(b.length) * 0.5 + gap * 0.5, float(b.get("beam", b.length * 0.2)) * 0.5 + gap * 0.5)
	var d := cb - ca
	for ax: Vector2 in [ua, ua.orthogonal(), ub, ub.orthogonal()]:
		var ra := ha.x * absf(ax.dot(ua)) + ha.y * absf(ax.dot(ua.orthogonal()))
		var rb := hb.x * absf(ax.dot(ub)) + hb.y * absf(ax.dot(ub.orthogonal()))
		if absf(d.dot(ax)) > ra + rb: return false
	return true

## The hull fits alongside at `c` heading `along`, and the run-in to it is
## clear: probed every 2 m along her and a metre past her sides (a pier is
## one 3 m cell wide, so a coarser probe could lay her across one).
func _fits(c: Vector3, along: Vector3, hull: RefCounted, ahead := 4.0) -> bool:
	var n := Vector3(-along.z, 0.0, along.x)
	var need: float = hull.draught + 1.0
	# 4 m clear past her stem and stern: a mole head's rubble spills past its
	# cell. Bows-to, her stem lies `ahead` m off the quay.
	var half: float = hull.length * 0.5 + 4.0
	var top: float = hull.length * 0.5 + ahead
	var w: float = hull.beam * 0.5 + 1.2      # fenders, and a quay wall's coping
	var f := -half
	while f <= top:
		for x: float in [-w, 0.0, w]:
			var p := c + along * f + n * x
			if not passable(p.x, p.z, need) or _rubble_near(p.x, p.z): return false
		# Two metres off either side is still her depth: not lying along a beach.
		for x: float in [-w - 1.7, w + 1.7]:
			var p := c + along * f + n * x
			if depth_at(p.x, p.z) < maxf(float(hull.draught), 1.0): return false
		f += 2.0
	var d := half
	var run := run_in(hull)
	while d <= run:
		for x: float in [-w, w]:
			var p := c - along * d + n * x
			if not passable(p.x, p.z, need + 0.5): return false
		d += 3.0
	return true

## Within ~7 m of a breakwater (mole or head): its armour blocks and rubble
## slope spill two cells past the piece's own cell, and a head carries the
## lighthouse. No berth lies against one.
const RUBBLE_PROBE := [Vector2.ZERO, Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5),
	Vector2(7, 0), Vector2(-7, 0), Vector2(0, 7), Vector2(0, -7), Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5), Vector2(-5, -5)]
var _rubble_memo := {}       # cell -> near rubble, per berth survey
func _rubble_near(x: float, z: float) -> bool:
	if harbours == null: return false
	var cell: Vector2i = harbours.map.cell_at(Vector3(x, 0.0, z))
	if _rubble_memo.has(cell): return _rubble_memo[cell]
	var c: Vector3 = harbours.map.world_at(cell)
	var near := false
	for o: Vector2 in RUBBLE_PROBE:
		var k: int = harbours.kind_at(harbours.map.cell_at(Vector3(c.x + o.x, 0.0, c.z + o.y)))
		if k == harbours.K.MOLE or k == harbours.K.HEAD:
			near = true
			break
	_rubble_memo[cell] = near
	return near

## How far out along a berth's line a hull lines up for it (m).
## A boat (under 25 m) is warped and swept in and turns in her length, so
## her straight run is only 1.6 lengths (12 m at least): a basin crowded with
## piers has no 30 m of clear water off most of its quays.
static func run_in(hull: RefCounted) -> float:
	var L := float(hull.length)
	if L < 25.0: return maxf(L * 1.6, 12.0)
	return clampf(L * 2.5, 30.0, RUN_IN)

## berth_slots for a kind, kept for BERTH_EVERY s (the quays change slowly).
## Out of date, a survey is queued and the old slots serve till it is done;
## none yet, she waits for it (`now`: worked out on the spot, at load).
func _slots_of(s: Dictionary, now := false) -> Array:
	var k := String(s.kind)
	var c: Array = _slot_cache.get(k, [])
	if now and (c.is_empty() or clock - float(c[0]) > BERTH_EVERY):
		c = [clock, berth_slots(s.body.hull)]
		_slot_cache[k] = c
	elif c.is_empty() or clock - float(c[0]) > BERTH_EVERY:
		if not _queued.has(k): _queued[k] = s.body.hull
	return c[1] if not c.is_empty() else []

## Berth surveys under way, a few quay faces a step (SURVEY_USEC).
const SURVEY_USEC := 700
var _queued := {}          # kind -> hull, waiting for a survey
var _survey := {}          # {kind, hull, list, i, out}
func _survey_step() -> void:
	if _survey.is_empty():
		if _queued.is_empty(): return
		var k: String = _queued.keys()[0]
		var hull: RefCounted = _queued[k]
		_queued.erase(k)
		_rubble_memo.clear()
		_survey = {"kind": k, "hull": hull, "list": harbours.berths(float(hull.draught) + 2.0), "i": 0, "out": []}
	var t0 := Time.get_ticks_usec()
	var list: Array = _survey.list
	while int(_survey.i) < list.size():
		_berth_slot(list[int(_survey.i)], _survey.hull, _survey.out)
		_survey.i = int(_survey.i) + 1
		if Time.get_ticks_usec() - t0 > SURVEY_USEC: return
	_slot_cache[String(_survey.kind)] = [clock, _survey.out]
	_survey = {}

## A free slot for a ship nearest the roads, not near one another ship holds.
func _free_slot_for(s: Dictionary, now := false) -> Dictionary:
	var slots := _slots_of(s, now)
	if slots.is_empty(): return {}
	return _free_slot(s.body.hull, slots)

func _free_slot(hull: RefCounted, slots: Array = []) -> Dictionary:
	var best := {}
	var bd := INF
	if slots.is_empty(): slots = berth_slots(hull)
	for sl: Dictionary in slots:
		var taken := false
		for s in ships:
			if String(s.order.get("kind", "")) != "berth": continue
			var other: Dictionary = s.order.slot
			# Her berth clear of the other's, and neither one's way in
			# across the other's berth.
			if _overlap(sl, other, 1.5) or _overlap(_lane(sl), other, 0.5) or _overlap(_lane(other), sl, 0.5): taken = true
		if taken: continue
		var d := (sl.centre as Vector3).distance_to(_roads)
		if d < bd:
			bd = d
			best = sl
	return best

## Ships berthing at a quay that has gone (rebuilt, or works planned) go home.
##
## Spread over the steps, so no one step pays for the harbour: each ship's
## berth or anchorage is re-checked once every BERTH_EVERY s on a step of
## her own, berth surveys run under a time budget a step (_survey_step), and
## the quays are filled once a period from the surveys at hand.
func _berth_tick(dt: float) -> void:
	if harbours == null: return
	_survey_step()
	var period := maxi(int(BERTH_EVERY * Engine.physics_ticks_per_second), 1)
	for i in ships.size():
		if (_tick + i * 37) % period != 0: continue
		var s: Dictionary = ships[i]
		var o: Dictionary = s.order
		var k := String(o.get("kind", ""))
		if _stranded(s) != "":
			_rescue(s)
			continue
		if k == "berth":
			if String(o.phase) != "unmoor" and not _berth_holds(s): _home(s)
		else:
			_recheck_roads(false, i)
	_berth_t -= dt
	if _berth_t <= 0.0:
		_berth_t = BERTH_EVERY
		fill_quays(false)
		_quay_log()

## A line a minute while no boat lies alongside: the slots each kind has
## found, and what is still being surveyed (grep "quays:").
var _quay_log_t := 60.0
func _quay_log() -> void:
	_quay_log_t -= BERTH_EVERY
	if _quay_log_t > 0.0 or count_order("berth") > 0: return
	_quay_log_t = 60.0
	var found := {}
	for k: String in _slot_cache: found[k] = (_slot_cache[k][1] as Array).size()
	var waiting := 0
	for s in ships:
		if String(s.role) != "navy" and String(s.order.get("kind", "")) == "anchor": waiting += 1
	print("quays: none alongside at %.0f s; slots by kind %s; surveying %s, queued %s; %d faces at 3 m; %d craft at anchor" % [clock, str(found),
		String(_survey.get("kind", "-")), str(_queued.keys()), harbours.berths(3.0).size(), waiting])

## Why she can't carry on as she is ("" if she can): driven up on the land
## or onto the works, over on her beam ends, or lost to bad numbers.
func _stranded(s: Dictionary) -> String:
	if String(s.order.get("kind", "")) == "helm" or s.get("sinking", false): return ""
	var b: RefCounted = s.body
	var p: Vector3 = b.origin()
	if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)) or not (b.vel as Vector3).is_finite(): return "lost"
	if absf(p.y - sea_y) > 12.0: return "out of the water"
	if (b.basis() as Basis).y.y < 0.5: return "capsized"
	if depth_at(p.x, p.z) < float(b.hull.draught) * 0.5: return "aground"
	if harbours != null and harbours.blocks(p.x, p.z): return "on the works"
	return ""

## A stranded ship is refloated at her anchorage (a fresh one if that has
## gone), upright and still, and lets go there.
func _rescue(s: Dictionary) -> void:
	var b: RefCounted = s.body
	var hull: RefCounted = b.hull
	var h: Vector3 = s.home
	if not passable(h.x, h.z, hull.draught + 1.0):
		var spot := _roads_spot(_roads, hull, String(s.role), [])
		if spot.is_empty(): spot = _roads_spot(_roads, hull, "navy", [])
		if not spot.is_empty():
			s.home = spot.pos
			s.swing = spot.swing
	b.place(s.home, _upwind() + rng.randf_range(-0.3, 0.3))
	s.prev = b.transform()
	s.cur = s.prev
	s.erase("anchor")
	_let_go(s)
	s.t_next = rng.randf_range(0.2, 1.0) * _wait(String(s.role))
	rescued += 1

# --- war zones (scripts/city/danger.gd) -------------------------------------------

## The war zones (danger.gd), set by the city; null keeps the shipping as it was.
var danger: Object = null
const WAR_EVERY := 2.0        ## s between looks at the war zones
const WAR_MARGIN := 120.0     ## m of sea the shipping keeps off them
var war_fled := 0             ## for checks
var war_back := 0
var _war_t := 0.0
var war_usec := 0
## m round her anchorage that must be quiet before she goes back to it.
const WAR_BACK_CLEAR := 900.0

## Merchantmen, yachts, fishing boats and the liner: not the men-of-war, not
## a ship at the helm, not one in a fight or going down.
func _civil(s: Dictionary) -> bool:
	if String(s.role) == "navy" or s.get("rival", false) or s.get("battle", false) or s.get("sinking", false): return false
	return String(s.order.get("kind", "")) != "helm"

## A civilian ship in a war zone, or bound into one, puts out to quiet water
## away from it; once it has been quiet by her own anchorage and where she
## lies, she goes back to it.
func _war_tick(dt: float) -> void:
	if danger == null: return
	_war_t -= dt
	if _war_t > 0.0: return
	_war_t = WAR_EVERY
	var t0 := Time.get_ticks_usec()
	_war_scan()
	war_usec += Time.get_ticks_usec() - t0

func _war_scan() -> void:
	var hot_now: bool = danger.any()
	for s in ships:
		if not hot_now and not s.has("war_home"): continue
		if not _civil(s): continue
		var b: RefCounted = s.body
		var p: Vector3 = b.pos
		var o: Dictionary = s.order
		var k := String(o.get("kind", ""))
		if s.has("war_home"):
			var h: Vector3 = s.war_home
			# Back only once her anchorage is well clear (not to sail back in
			# through the fighting and straight out again).
			if not hot_now or (not danger.hot(h, WAR_BACK_CLEAR) and not danger.hot(p, WAR_MARGIN)):
				s.home = h
				s.erase("war_home")
				war_back += 1
				s.erase("anchor")
				_go(s, h, "anchor", b.has_engine())
			elif danger.hot(p, WAR_MARGIN * 0.5) and (k == "anchor" or k == "fish"):
				_war_flee(s)
			elif k == "go" and not danger.hot(p, WAR_MARGIN * 1.5) and depth_at(p.x, p.z) > float(b.hull.draught) + 2.0:
				# Well clear already: she lets go here (a ship under way costs
				# the fleet's physics several times one at anchor).
				s.home = Vector3(p.x, sea_y, p.z)
				_let_go(s)
				s.t_next = 1.0e9
			continue
		var dest: Variant = null
		if k == "go": dest = o.to
		elif k == "berth": dest = (o.slot as Dictionary).get("centre", null)
		if danger.hot(p, WAR_MARGIN) or (dest != null and danger.hot(dest, WAR_MARGIN)):
			_war_flee(s)

func _war_flee(s: Dictionary) -> void:
	var b: RefCounted = s.body
	var p: Vector3 = b.pos
	if not s.has("war_home"):
		s.war_home = s.home
		war_fled += 1
	var to := _war_refuge(s)
	s.home = to
	s.erase("anchor")
	# A straight run where there is one (no water routing: that's dear).
	_go(s, to, "anchor", b.has_engine() and not _line_clear(p, to, float(b.hull.draught) + 3.0))

## Quiet water for `s`: away from the nearest war zone, past its edge, deep
## enough and reachable in a straight run where that can be had (a steamer
## is routed round the islands anyway).
func _war_refuge(s: Dictionary) -> Vector3:
	var b: RefCounted = s.body
	var p: Vector3 = b.pos
	var need: float = float(b.hull.draught) + 3.0
	var c: Variant = danger.nearest(p)
	var away := Vector3(p.x - c.x, 0.0, p.z - c.z) if c != null else Vector3(1, 0, 0)
	if away.length() < 1.0: away = Vector3(1, 0, 0)
	var base := atan2(away.z, away.x)
	var fallback := Vector3.INF
	# Only as far as clears it: a ship under way costs the fleet's physics
	# several times one at anchor, so the sooner she lets go again the better.
	var r := 0.0
	if c != null:
		for sp: Dictionary in danger.spots:
			if (sp.p as Vector3).distance_to(c) < 1.0: r = float(sp.r)
	var out := maxf(r + WAR_MARGIN * 2.0 - away.length(), 0.0) + 150.0
	for dist: float in [out, out + 250.0, out + 600.0, out + 1100.0]:
		for k in 9:
			var a := base + (k - 4) * 0.3 * (1.0 if k % 2 == 0 else -1.0)
			var q := p + Vector3(cos(a), 0.0, sin(a)) * dist
			q.y = sea_y
			if depth_at(q.x, q.z) < need or danger.hot(q, WAR_MARGIN * 2.0): continue
			if _line_clear(p, q, need): return q
			if fallback == Vector3.INF: fallback = q
	if fallback != Vector3.INF: return fallback
	return _open_point(p, 1200.0, need, need)

## Every held berth re-checked at once (at load, after the opening days).
func _check_berths() -> void:
	if harbours == null: return
	for s in ships:
		var o: Dictionary = s.order
		if String(o.get("kind", "")) != "berth" or String(o.phase) == "unmoor": continue
		if not _berth_holds(s): _home(s)
	fill_quays(false)

## Anchorages the harbour has grown over (a pier, mole or planned works in
## a ship's swing, or her spot itself): she takes a fresh spot in the roads,
## at once (`now`, at load) or under way.
func _recheck_roads(now: bool, only := -1) -> void:
	var spots: Array = []
	for s in ships:
		if s.has("swing"): spots.append([s.home, float(s.swing)])
	for i in ships.size():
		var s: Dictionary = ships[i]
		if not s.has("swing"): continue
		if only >= 0 and i != only: continue
		var k := String(s.order.get("kind", ""))
		if k == "berth" or k == "helm": continue
		var h: Vector3 = s.home
		var hull: RefCounted = s.body.hull
		if passable(h.x, h.z, hull.draught + 1.0) and _clear_circle(h, float(s.swing), hull.draught + 1.0, 12): continue
		var others: Array = []
		for o: Array in spots:
			if (o[0] as Vector3) != h: others.append(o)
		var spot := _roads_spot(_roads, hull, String(s.role), others)
		if spot.is_empty(): spot = _roads_spot(_roads, hull, "navy", others)
		if spot.is_empty(): continue
		for o: Array in spots:
			if (o[0] as Vector3) == h:
				o[0] = spot.pos
				o[1] = spot.swing
		s.home = spot.pos
		s.swing = spot.swing
		if now and k == "anchor":
			var b: RefCounted = s.body
			b.place(spot.pos, _upwind() + rng.randf_range(-0.3, 0.3))
			s.prev = b.transform()
			s.cur = s.prev
			s.erase("anchor")
			_let_go(s)
		elif k == "anchor":
			s.erase("anchor")
			_home(s)

## Her berth is still there and still clear. The harbour grows: a pier
## planned over her berth, or across the run in to it, sends her off before
## it is built (the slot's own key may well still be listed). Checked by the
## same probe that chose it.
func _berth_holds(s: Dictionary) -> bool:
	var o: Dictionary = s.order
	if not _fits(o.slot.centre, o.slot.along, s.body.hull, 1.5 if o.slot.get("bows", false) else 4.0): return false
	return _berth_keys().has(String(o.slot.key))

## The quay faces standing now, by key (any depth: a berth's water does not
## shoal), worked out at most once a second.
var _keys := {}
var _keys_at := -INF
func _berth_keys() -> Dictionary:
	if clock - _keys_at > 1.0 or _keys_at > clock:
		_keys.clear()
		for bt: Dictionary in harbours.berths(0.0):
			_keys["%d,%d" % [(bt.cell as Vector2i).x, (bt.cell as Vector2i).y]] = true
		_keys_at = clock
	return _keys

## Boats put alongside at spawn, before the city's opening days were run,
## whose berths those days built over (or that now lie across another's):
## back to their anchorage at once, as if they had never come in.
func _recheck_quays() -> void:
	_recheck_roads(true)
	var kept: Array = []
	for s in ships:
		if String(s.order.get("kind", "")) != "berth": continue
		var sl: Dictionary = s.order.slot
		var ok := _berth_holds(s)
		for k: Dictionary in kept:
			if ok and (_overlap(sl, k, 1.5) or _overlap(_lane(sl), k, 0.5) or _overlap(_lane(k), sl, 0.5)): ok = false
		if ok:
			kept.append(sl)
			continue
		var b: RefCounted = s.body
		b.place(s.home, _upwind() + rng.randf_range(-0.3, 0.3))
		s.prev = b.transform()
		s.cur = s.prev
		s.erase("anchor")
		_let_go(s)
		s.t_next = rng.randf_range(0.2, 1.0) * _wait(String(s.role))

## The harbour's own boats and small traders lie alongside its quays: each
## check one anchored ship (fishing boats first, then the small craft) is sent
## in to a free berth that fits her, up to quay_ships() alongside at once.
## `now` puts her there at once, made fast (at spawn).
## How many may lie alongside at once: more as the town builds harbours.
func quay_ships() -> int:
	var n: int = harbours.harbours.size() if harbours != null else 1
	return mini(QUAY_SHIPS + QUAY_PER_HARBOUR * maxi(n - 1, 0), QUAY_SHIPS_MAX)

func fill_quays(now: bool) -> int:
	if harbours == null: return 0
	if now:
		_slot_cache.clear()
		_recheck_quays()
	var at_quay := count_order("berth")
	var order := ["fishing", "merchant", "yacht", "navy"]
	var looks := 0
	var placed := 0
	for role: String in order:
		for s in ships:
			if at_quay >= quay_ships(): return placed
			if String(s.role) != role or String(s.order.get("kind", "")) != "anchor": continue
			if role == "navy" or (role != "fishing" and float(s.body.hull.length) > 40.0 and not s.body.has_engine()): continue
			if not now and float(s.t_next) < 45.0: continue
			if clock < float(s.get("no_quay_until", -1.0)): continue
			# The slots are worked out per kind: a few kinds a check, not all.
			looks += 1
			if not now and looks > 2: return placed
			var slot := _free_slot_for(s, now)
			if slot.is_empty(): continue
			s.erase("anchor")
			var stay := rng.randf_range(600.0, 1500.0) if role == "fishing" else rng.randf_range(300.0, 700.0)
			s.order = {"kind": "berth", "slot": slot, "phase": "approach", "until": clock + stay}
			at_quay += 1
			placed += 1
			# Out of the eye's sight, at her anchorage and at the quay, she
			# is simply there: the long sail in is for the one who watches.
			if now or (_unseen(s.body.pos) and _unseen(slot.centre)):
				var b: RefCounted = s.body
				var t: Vector3 = slot.along
				b.place(slot.centre, atan2(-t.x, -t.z))
				s.prev = b.transform()
				s.cur = s.prev
				s.order.phase = "moored"
				if not now: return placed
			else:
				return placed
	return placed

## Whether the eye can't see `p`: out of its view, or a long way off.
func _unseen(p: Vector3) -> bool:
	if eye == null: return false
	if _eye_at().distance_to(p) > 1200.0: return true
	var cam := eye as Camera3D
	if cam == null or not cam.is_inside_tree(): return false
	return not cam.is_position_in_frustum(p + Vector3.UP * 4.0)

## One step of coming alongside (approach, run in, moored), and leaving. A
## ship with no engine is swept or towed in (a push ahead, `_drive`).
func _berth_step(s: Dictionary, _dt: float) -> void:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	var c: Vector3 = o.slot.centre
	var t: Vector3 = o.slot.along
	var run: float = float(o.slot.get("run", RUN_IN))
	var L: float = b.hull.length
	var p: Vector3 = b.pos
	var rel := Vector3(p.x - c.x, 0.0, p.z - c.z)
	var along := rel.dot(t)               # negative: short of the berth
	var off := (rel - t * along).length()
	b.sail_order = 0.0
	match String(o.phase):
		"approach" when L < 40.0:
			# A boat turns short: make for the run-in's start (round the
			# shoals), then run in.
			var start := c - t * run
			if not o.has("since"): o.since = clock
			if _follow_route(s, start, _dt):
				if clock - float(o.since) > 600.0: _home(s)
				return
			var to := Vector3(start.x - p.x, 0.0, start.z - p.z)
			_steer_to(b, _clear_course(b, atan2(-to.x, -to.z)))
			_drive(b, 2 if to.length() > run * 2.0 else 1)
			if to.length() < maxf(L * 1.5, 25.0): o.phase = "run_in"
			if not o.has("since"): o.since = clock
			if clock - float(o.since) > 600.0: _home(s)     # cannot get in
		"approach" when _follow_route(s, c - t * (run + 60.0), _dt):
			# Out of sight of her berth's line: round the shoals to it first.
			if not o.has("since"): o.since = clock
			if clock - float(o.since) > 420.0: _home(s)
		"approach":
			# Get onto the berth's line well out, heading in along it: follow
			# the line from behind; if she is past the run-in's start facing
			# the wrong way, stand out to sea first and come round.
			var fwd: Vector3 = -(b.basis() as Basis).z
			var aligned := Vector2(fwd.x, fwd.z).normalized().dot(Vector2(t.x, t.z)) > cos(deg_to_rad(35.0))
			var aim: Vector3
			if along < -run - 60.0 or aligned:
				aim = c + t * minf(along + run * 0.8, -run * 0.5)
			else:
				aim = c - t * (run * 1.9) + (o.slot.face as Vector3) * run * 1.4
			var to := Vector3(aim.x - p.x, 0.0, aim.z - p.z)
			_steer_to(b, _clear_course(b, atan2(-to.x, -to.z)))
			_drive(b, 2 if along < -run * 1.9 else 1)
			if aligned and off < maxf(L * 0.5, 20.0) and along > -run - 40.0: o.phase = "run_in"
			if not o.has("since"): o.since = clock
			if clock - float(o.since) > 420.0: _home(s)     # cannot get in
		"run_in":
			var aim := c + t * minf(along + minf(140.0, run * 0.45), 0.0)
			var to := Vector3(aim.x - p.x, 0.0, aim.z - p.z)
			var want := atan2(-t.x, -t.z) if to.length() < maxf(L * 0.2, 6.0) else atan2(-to.x, -to.z)
			_steer_to(b, want)
			var left := -along
			var v_want := clampf(left * 0.022, 0.0, 4.0)
			var v: float = b.speed_ahead()
			if L < 40.0:
				_warp(b, c + t * minf(along + 10.0, 0.0), clampf(left * 0.05, 0.4, 1.6))
			elif b.grounded > 0.0: _drive(b, -1)              # touched: back off
			elif v > v_want + 0.6: _drive(b, -1 if v > v_want + 1.5 else 0)
			elif v < v_want - 0.5: _drive(b, 1)
			else: _drive(b, 0)
			if clock - float(o.get("since", clock)) > 900.0: _home(s)
			# Made fast once she is in: a boat right at her berth, a ship
			# within a fifth of her length (her lines haul her the rest).
			if left < (2.5 if L < 40.0 else maxf(L * 0.2, 6.0)) and absf(v) < (1.0 if L < 40.0 else 1.6):
				o.phase = "moored"
				o.until = clock + float(o.get("stay", 240.0)) if not o.has("until") else maxf(float(o.until), clock + 120.0)
			elif off > maxf(L * 1.2, 40.0) or along > maxf(L * 0.5, 20.0): o.phase = "approach"
		"moored":
			_drive(b, 0)
			b.rudder_order = 0.0
			_hold(b, c, atan2(-t.x, -t.z), _dt)
			if clock > float(o.get("until", INF)): o.phase = "unmoor"
		"unmoor":
			# Back out astern along the line she came in by, then home.
			var want := atan2(-t.x, -t.z)
			var err := wrapf(want - b.yaw(), -PI, PI)
			b.rudder_order = clampf(1.2 * err, -Warship.RUDDER_MAX, Warship.RUDDER_MAX)
			_drive(b, -1)
			if along < -L * 1.6 - 10.0: _home(s)

## Made fast alongside: her lines and fenders hold her to the quay, so over
## the water she only creeps back to her berth and heading (a few cm a
## second); she still heaves, rolls and pitches on the sea. Spring lines on
## a sim hull swinging in a swell let her surge ~10 m, and a fender is not
## modelled, so the hold is on her velocity, not a force.
func _hold(b: RefCounted, at: Vector3, heading: float, dt: float) -> void:
	var p: Vector3 = b.origin()       # her hull's middle, not her centre of mass
	var want := Vector3((at.x - p.x) * 0.25, 0.0, (at.z - p.z) * 0.25).limit_length(0.6)
	var k := clampf(dt * 4.0, 0.0, 1.0)
	var v: Vector3 = b.vel
	b.vel = Vector3(lerpf(v.x, want.x, k), v.y, lerpf(v.z, want.z, k))
	var err := wrapf(heading - b.yaw(), -PI, PI)
	var w: Vector3 = b.ang
	b.ang = Vector3(w.x, lerpf(w.y, clampf(err * 0.3, -0.08, 0.08), k), w.z)

## A boat warped in along the quay: hauled toward `to` at `speed` m/s by
## lines and sweeps (a pull on her that closes on that velocity).
func _warp(b: RefCounted, to: Vector3, speed: float) -> void:
	b.sail_order = 0.0
	var d := Vector3(to.x - b.pos.x, 0.0, to.z - b.pos.z)
	var want := d.normalized() * minf(speed, d.length() * 0.3)
	var v: Vector3 = b.vel
	var dv := want - Vector3(v.x, 0.0, v.z)
	b.add_force_at(dv.limit_length(1.0) * b.mass * 0.25, b.pos)

## Way on her for the berthing: the telegraph on a steamer; a sailer furls
## and is swept or towed (a push along her keel as the telegraph would give).
func _drive(b: RefCounted, tel: int) -> void:
	if b.has_engine():
		b.ring(tel)
		return
	b.sail_order = 0.0
	var share: float = Warship.THROTTLE[clampi(tel, -2, 4) + 2]
	if absf(share) < 0.01: return
	var fwd: Vector3 = -(b.basis() as Basis).z
	fwd.y = 0.0
	b.add_force_at(fwd.normalized() * b.mass * 0.2 * share, b.pos)

## Ships by what they are doing, for the HUD.
func count_order(kind: String) -> int:
	var n := 0
	for s in ships:
		if String(s.order.get("kind", "")) == kind: n += 1
	return n

func summary() -> String:
	var at := count_order("anchor")
	var side := 0
	for s in ships:
		if String(s.order.get("kind", "")) == "berth" and String(s.order.get("phase", "")) == "moored": side += 1
	var fish := count_order("fish")
	var air := ""
	for sh in ships:
		if sh.has("air"): air += "\n%s's seaplanes: %s   L launches or recalls them" % [String(sh.body.name), (sh.air as Node).status()]
	return "Ships %d: %d at anchor, %d at the quays, %d under way%s%s" % [ships.size(), at, side,
		ships.size() - at - side - fish, (", %d fishing" % fish) if fish > 0 else "", air]

## The ship with seaplanes aboard (liner_air.gd) nearest `to`, {} none.
func nearest_flight(to: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for s in ships:
		if not s.has("air"): continue
		var d := (s.body.pos as Vector3).distance_to(to)
		if d < bd:
			bd = d
			best = s
	return best
