extends Node3D
## One bull on a chosen patch of meadow. Enabled by --elk=x,z.
const MODEL := "res://assets/models/wildlife/bull.glb"
const WALK := 1.2
const RUN := 9.0
const PROBES := [0.0, 0.48, -0.48, 0.96, -0.96, 1.55, -1.55, 2.35, -2.35, PI]
var state := &""
var _time := 0.0
var _duration := 0.0
var _speed := 0.0
var _way := Vector2(0.83,-0.55).normalized()
var _goal := _way
var _route_in := 0.0
var _alarm := 0.0
var _quiet := 0.0
var _home: Vector2
var _rng := RandomNumberGenerator.new()
var _anim: AnimationPlayer
var _herd := []
var _notice := 0.0
var _vigilance := 1.0
var _hoof := 0.0
var _stamp := 0.0

func join_herd(group: Array, facing: Vector2, size: float) -> void:
	_herd = group
	_way = facing
	_goal = facing
	rotation.y = -facing.angle()
	scale = Vector3.ONE*size
	_duration = _rng.randf_range(2.0,9.0)
	_vigilance = _rng.randf_range(0.78,1.05)
	_anim.seek(_rng.randf_range(0.0,5.9),true)

func _startle(direction: Vector2) -> void:
	if state == &"bolt" or _quiet > 0.0 or _notice > 0.0: return
	_notice = _rng.randf_range(0.1,0.36)
	_goal = direction.rotated(_rng.randf_range(-0.22,0.22))

func setup(world: Node, at: Vector2) -> bool:
	var h: float = world.floor_at(at)
	if is_nan(h) or world._blocked(Vector3(at.x,h+0.9,at.y)):
		push_warning("Elk needs open land at %s" % at)
		return false
	_home = at
	_rng.seed = hash(at)
	position = Vector3(at.x,h,at.y)
	var model: Node3D = load(MODEL).instantiate()
	_anim = model.find_child("AnimationPlayer",true,false)
	for clip in [&"idle",&"graze",&"stroll",&"alert",&"bolt"]:
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://shaders/elk_coat.gdshader")
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = coat
	add_child(model)
	_face(world,1.0)
	_change(&"graze",6.0,0.0)
	return true

func _change(next: StringName, duration: float, blend: float) -> void:
	state = next
	_time = 0.0
	_duration = duration
	_anim.play(next,blend)
	_route_in = 0.0

func step(dt: float, world: Node) -> void:
	var plane = world.plane
	var offset: Vector3 = position + Vector3.UP - plane.position
	var camera := get_viewport().get_camera_3d()
	var nearby := offset.length() < 300.0 or (camera != null and position.distance_to(camera.global_position) < 300.0)
	visible = nearby
	_anim.active = nearby
	if not nearby: return
	_time += dt
	_alarm -= dt
	_quiet -= dt
	var here := Vector2(position.x,position.z)
	# Predict the miss in 3D. A low pass beside him can get a look without a sprint.
	var velocity: Vector3 = plane.velocity
	var t := clampf(offset.dot(velocity)/maxf(velocity.length_squared(),0.01),0.0,1.7*_vigilance)
	var miss := offset - velocity*t
	var close := velocity.length_squared() > 1.0 and miss.length() < 27.0 and (t > 0.0 or offset.length() < 20.0)
	if state != &"bolt" and _quiet <= 0.0 and close:
		if state != &"alert":
			_change(&"alert",2.4,0.32)
		if miss.length() < 14.0 and t < 0.82*_vigilance:
			_alarm = 0.65
			var escape := Vector2(miss.x,miss.z)
			if escape.length() < 1.0: escape = _way
			_goal = (escape.normalized()+_way*0.34).normalized()
	if _notice > 0.0:
		_notice -= dt
		if _notice <= 0.0:
			if state != &"alert": _change(&"alert",2.4,0.24)
			_alarm = 0.65
	if state == &"alert" and _alarm > 0.0 and _time >= 0.38:
		_notice = 0.0
		for neighbor in _herd:
			if neighbor != self and position.distance_to(neighbor.position)<18.0:
				neighbor._startle(_goal)
		_change(&"bolt",_rng.randf_range(3.2,4.4),0.14)
		if world.react != null: world.react.shake(here,2.3,0.72)
	elif _time >= _duration:
		match state:
			&"graze": _change(&"idle",_rng.randf_range(2.5,4.5),0.75)
			&"idle":
				_goal = _way.rotated(_rng.randf_range(-0.75,0.75))
				if here.distance_to(_home) > 14.0: _goal = here.direction_to(_home)
				_change(&"stroll",_rng.randf_range(3.8,6.2),0.38)
			&"bolt":
				_quiet = 5.0
				_change(&"stroll",2.2,0.36)
			&"stroll": _change(&"graze",_rng.randf_range(5.2,9.0),0.74)
			&"alert":
				if not close: _change(&"idle",3.0,0.55)
	if state in [&"bolt",&"stroll"]:
		_move(dt,world,here)
	else:
		_speed = 0.0
		_anim.speed_scale = 1.0
	_hoof -= dt
	if _speed>0.5 and _hoof<=0.0:
		var run := state == &"bolt"
		_hoof = 0.25 if run else 0.6
		if camera and camera.global_position.distance_to(position)<55.0:
			world.sound.shot("hoof",0.32 if run else 0.11,0.8,position,world.sound.SFX,false,55,8)
	# GrassReact.walker tracks one last position. Gate each animal separately.
	_stamp -= dt
	if world.react != null and _stamp<=0.0:
		_stamp = minf(0.15,0.25/maxf(_speed,0.1))
		world.react.walker(position,Vector3(_way.x,0.0,_way.y)*_speed)

func _clear(world: Node, here: Vector2, dir: Vector2, distance: float) -> bool:
	var prev := position.y
	for i in range(1,ceili(distance)+1):
		var q := here+dir*i
		var h: float = world.floor_at(q)
		if is_nan(h) or absf(h-prev) > 0.48 or world._blocked(Vector3(q.x,h+0.85,q.y)):
			return false
		prev = h
	return true

func _move(dt: float, world: Node, here: Vector2) -> void:
	var run := state == &"bolt"
	var cruise := (RUN if run else WALK)*scale.x
	_route_in -= dt
	if _route_in <= 0:
		_route_in = 0.17
		var found := false
		for angle: float in PROBES:
			var candidate := _goal.rotated(angle)
			if _clear(world,here,candidate,6.0 if run else 3.0):
				_goal = candidate
				found = true
				break
		if not found:
			_change(&"idle",2.0,0.25)
			return
	_way = Vector2.from_angle(rotate_toward(_way.angle(),_goal.angle(),dt*(5.5 if run else 1.7)))
	_speed = move_toward(_speed,cruise,dt*(32.0 if run else 20.0))
	_anim.speed_scale = clampf(_speed/cruise,0.52,1.25)
	# Turn in place for sharp reversals. Check the actual curved path as well.
	var step_to := here+_way*_speed*dt*maxf(0.0,_way.dot(_goal))
	for neighbor in _herd:
		if neighbor == self: continue
		var away := here-Vector2(neighbor.position.x,neighbor.position.z)
		if away.length_squared()<6.25 and away.dot(step_to-here)<0:
			_goal = (_way+away.normalized()*1.5).normalized()
			_route_in = 0.0
			if away.length_squared()<3.24:
				_face(world,0.15)
				return
	var h: float = world.floor_at(step_to)
	if is_finite(h) and absf(h-position.y) < 0.38 and not world._blocked(Vector3(step_to.x,h+0.85,step_to.y)):
		position = Vector3(step_to.x,h,step_to.y)
	else:
		_route_in = 0.0
	_face(world,clampf(dt*12.0,0.0,1.0))

func _face(world: Node, weight: float) -> void:
	var here := Vector2(position.x,position.z)
	var front: float = world.floor_at(here+_way*0.75)
	var rear: float = world.floor_at(here-_way*0.75)
	rotation.y = -_way.angle()
	if is_finite(front) and is_finite(rear):
		rotation.z = lerpf(rotation.z,clampf(atan2(front-rear,1.5),-0.36,0.36),weight)
