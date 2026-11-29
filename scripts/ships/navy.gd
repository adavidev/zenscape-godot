extends Node3D
## The fleet at sea: warships on buoyant bodies (warship.gd) stepped at the
## physics rate against the sea and the sea bed, each drawn by its model
## (battleship_model.gd) and leaving a wake (ship_wake.gd). Reusable: give it
## a sea and a bed as Callables (`setup_sea`), or an IslandMap and the engine's
## look (`setup`), and `spawn_squadron` near a point.
##
## Orders (ship.order):
##   {kind: "patrol", centre, radius, dir}   steam round a circle of deep water,
##       in line ahead with the rest of her squadron.
##   {kind: "helm"}                          the player has her (ship_helm.gd):
##       telegraph and rudder are left alone.
##   {kind: "stop"}                          engines stopped, rudder amidships.
## Captains look ahead for shoal water and turn away from it.
##
## Ships push each other apart where their hulls (a chain of circles) touch,
## through the bodies, so a collision rolls and swings them.

const Warship = preload("res://scripts/ships/warship.gd")
const HullForm = preload("res://scripts/ships/hull_form.gd")
const Model = preload("res://scripts/ships/battleship_model.gd")
const Wake = preload("res://scripts/ships/ship_wake.gd")

const NAMES := [["Sovereign", 0], ["Hydra", 1], ["Corsair", 2], ["Thetis", 3]]
const SHOAL := 14.0              ## m of water a captain wants under her
const CONTACT_K := 6.0e6
const CONTACT_C := 4.0e6

var water := Callable()
var ground := Callable()
var sea_y := -40.0
var look: Node3D
var ships: Array[Dictionary] = []
## The camera to judge the nearest ship from (the sea's own wake goes to her).
var eye: Node3D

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

func setup_sea(sea: Callable, bed: Callable, rest_y := 0.0) -> void:
	water = sea
	ground = bed
	sea_y = rest_y

func depth_at(x: float, z: float) -> float:
	return sea_y - float(ground.call(x, z))

## A circle of open water near `near` (centre, radius), or {} if none.
func anchorage(near: Vector3) -> Dictionary:
	for r0 in range(0, 1800, 90):
		var n := 1 if r0 == 0 else 18
		for k in n:
			var a := TAU * k / n
			var c := near + Vector3(cos(a), 0.0, sin(a)) * r0
			for radius: float in [380.0, 300.0, 230.0]:
				if _clear_circle(c, radius): return {"centre": Vector3(c.x, sea_y, c.z), "radius": radius}
	return {}

func _clear_circle(c: Vector3, radius: float) -> bool:
	for k in 28:
		var a := TAU * k / 28.0
		for rr: float in [radius - 70.0, radius, radius + 70.0]:
			var p := c + Vector3(cos(a), 0.0, sin(a)) * rr
			if depth_at(p.x, p.z) < SHOAL + 2.0: return false
	return true

## `count` battleships in line ahead on a patrol circle near `near`.
func spawn_squadron(near: Vector3, count := 3) -> bool:
	var spot := anchorage(near)
	if spot.is_empty(): return false
	var c: Vector3 = spot.centre
	var radius: float = spot.radius
	var lead := atan2(near.z - c.z, near.x - c.x)
	for i in count:
		var a := lead + i * (170.0 / radius)
		var p := c + Vector3(cos(a), 0.0, sin(a)) * radius
		# Going round anticlockwise seen from above (-a direction of travel).
		var tangent := Vector3(sin(a), 0.0, -cos(a))
		add_ship(p, atan2(-tangent.x, -tangent.z), i, {"kind": "patrol", "centre": c, "radius": radius, "dir": -1.0})
	return true

func add_ship(at: Vector3, heading: float, index: int, order: Dictionary) -> Dictionary:
	var body := Warship.new(HullForm.new())
	var nm: Array = NAMES[index % NAMES.size()]
	body.name = "HMS " + String(nm[0])
	body.place(Vector3(at.x, sea_y, at.z), heading)
	body.ring(2)
	body.water_budget = 3
	body.throttle = 0.5
	body.vel = -body.basis().z * 5.5
	var model := Model.new()
	model.name = String(nm[0])
	model.build(body.hull, {"bands": int(nm[1]), "band": Color(0.92, 0.92, 0.9)})
	add_child(model)
	var wake := Wake.new()
	wake.name = String(nm[0]) + "Wake"
	wake.water = water
	wake.beam = body.hull.beam
	add_child(wake)
	var s := {"body": body, "model": model, "wake": wake, "order": order, "id": ships.size(),
		"prev": body.transform(), "cur": body.transform()}
	model.transform = s.cur
	ships.append(s)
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

func _physics_process(dt: float) -> void:
	if not water.is_valid(): return
	_contacts()
	for s in ships:
		var b: RefCounted = s.body
		_captain(s, dt)
		s.prev = s.cur
		b.steer(dt, water, ground)
		s.cur = b.transform()

func _process(delta: float) -> void:
	var t := Engine.get_physics_interpolation_fraction()
	var near := {}
	var nd := INF
	for s in ships:
		var a: Transform3D = s.prev
		var c: Transform3D = s.cur
		var xf := Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(c.basis.get_rotation_quaternion(), t)), a.origin.lerp(c.origin, t))
		var model: Node3D = s.model
		model.transform = xf
		var b: RefCounted = s.body
		model.set_steam(absf(b.throttle))
		var bow := xf * Vector3(0.0, 0.0, -b.hull.half_length_fwd(0.0))
		var stern := xf * Vector3(0.0, 0.0, b.hull.half_length_aft(0.0) - 3.0)
		(s.wake as Node).track(delta, bow, stern, xf.basis.x, b.speed_ahead())
		if eye != null:
			var d := eye.global_position.distance_to(xf.origin)
			if d < nd:
				nd = d
				near = s
	_sea_wake(near)

## The sea's own V (EndlessSea.other_track) under the ship nearest the eye.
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

## A captain's orders for one step: his course to steer and the telegraph.
func _captain(s: Dictionary, _dt: float) -> void:
	var o: Dictionary = s.order
	var b: RefCounted = s.body
	match String(o.get("kind", "stop")):
		"helm": return
		"stop":
			b.ring(0)
			b.rudder_order = 0.0
			return
		"patrol":
			var c: Vector3 = o.centre
			var p: Vector3 = b.pos
			var a := atan2(p.z - c.z, p.x - c.x)
			var dir: float = o.dir
			var ahead := a + dir * (0.32 + 120.0 / float(o.radius))
			var target := c + Vector3(cos(ahead), 0.0, sin(ahead)) * float(o.radius)
			var want := atan2(-(target.x - p.x), -(target.z - p.z))
			want = _clear_course(b, want)
			_steer_to(b, want)
			b.ring(_keep_station(s))

func _steer_to(b: RefCounted, want: float) -> void:
	var err := wrapf(want - b.yaw(), -PI, PI)
	b.rudder_order = clampf(-1.8 * err + 14.0 * (b.ang as Vector3).y, -Warship.RUDDER_MAX, Warship.RUDDER_MAX)

## Turns a course away from shoal water ahead: probes along it and either side.
func _clear_course(b: RefCounted, want: float) -> float:
	var p: Vector3 = b.pos
	for dist: float in [140.0, 280.0]:
		var q := p + Vector3(-sin(want), 0.0, -cos(want)) * dist
		if depth_at(q.x, q.z) < SHOAL:
			var best := want
			var deepest := -INF
			for turn: float in [-0.9, -0.5, 0.5, 0.9]:
				var w := want + turn
				var r := p + Vector3(-sin(w), 0.0, -cos(w)) * dist
				var dd := depth_at(r.x, r.z)
				if dd > deepest:
					deepest = dd
					best = w
			return best
	return want

## Half ahead, easing to slow when close astern of the next ship in line.
func _keep_station(s: Dictionary) -> int:
	var b: RefCounted = s.body
	var fwd := -(b.basis() as Basis).z
	var order := 2
	for o in ships:
		if o == s: continue
		var d: Vector3 = (o.body.pos as Vector3) - (b.pos as Vector3)
		var ahead := d.dot(fwd)
		if ahead > 0.0 and ahead < 260.0 and absf(d.dot((b.basis() as Basis).x)) < 60.0:
			order = 1 if ahead > 170.0 else 0
	return order

const RINGS := [-46.0, -23.0, 0.0, 23.0, 46.0]
func _contacts() -> void:
	for i in ships.size():
		for j in range(i + 1, ships.size()):
			var a: RefCounted = ships[i].body
			var b: RefCounted = ships[j].body
			if (a.pos as Vector3).distance_to(b.pos) > 140.0: continue
			for fa: float in RINGS:
				var pa: Vector3 = a.to_world(Vector3(0.0, 0.0, -fa))
				var ra: float = a.hull.half_breadth(fa / 60.0, 0.0) + 0.5
				for fb: float in RINGS:
					var pb: Vector3 = b.to_world(Vector3(0.0, 0.0, -fb))
					var rb: float = b.hull.half_breadth(fb / 60.0, 0.0) + 0.5
					var d := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
					var gap := d.length() - ra - rb
					if gap >= 0.0 or d.length() < 1e-3: continue
					var n := d / d.length()
					var at := pa + n * ra
					var rel: float = ((b.point_velocity(at) as Vector3) - (a.point_velocity(at) as Vector3)).dot(n)
					var f := n * maxf(-gap * CONTACT_K - rel * CONTACT_C, 0.0)
					a.add_force_at(-f, at)
					b.add_force_at(f, at)
