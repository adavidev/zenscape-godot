extends Node3D
## A small raft of mallards, anchored to open water by --ducks=x,z.
const SPOTS := [Vector2(0.42,0.25),Vector2(-0.45,0.62),Vector2(1.12,-0.83),Vector2(-1.35,-0.70)]
const DELAYS := [0.0,0.19,0.10,0.43]
const RUN := 0.79
const BEAT := 0.15

class Duck:
	var model: Node3D
	var anim: AnimationPlayer
	var home: Vector2
	var heading: Vector2
	var phase := 0.0
	var state := &"drift"
	var age := 0.0
	var kick := 0
	var turn := 0.0
	var speed := 0.0

	func play(clip: StringName, blend: float) -> void:
		age = 0.0
		state = clip
		anim.play(clip,blend)

var flock: Array[Duck] = []
var _up: Vector2
var _center: Vector3
var _alarm := -1.0
var _rings: MultiMesh
var _spray: MultiMesh
var _ripples: Array[Dictionary] = []
var _drops: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func setup(field: RefCounted, at: Vector2, count := 4) -> bool:
	var y: float = field.river_y(at.x,at.y)
	if not is_finite(y): return false
	_center = Vector3(at.x,y,at.y)
	_up = -field.last_river_flow.normalized()
	if _up.is_zero_approx(): _up = Vector2.RIGHT
	_rng.seed = hash(at)
	var feathers := ShaderMaterial.new()
	feathers.shader = preload("res://shaders/elk_coat.gdshader")
	for i in mini(count,SPOTS.size()):
		var d := Duck.new()
		d.home = at+_up*SPOTS[i].x+_up.orthogonal()*SPOTS[i].y
		# Leave room to paddle and run on the water before lifting clear.
		for j in 9:
			var p := d.home+_up*(j*0.5-0.5)
			if not is_finite(field.river_y(p.x,p.y)) or field.last_river > -0.65: return false
		d.phase = i*1.77
		d.heading = _up
		d.model = load("res://assets/models/wildlife/%s.glb" % ("drake" if i%2 == 0 else "hen")).instantiate()
		d.anim = d.model.find_child("AnimationPlayer",true,false)
		for clip in [&"drift",&"alert",&"launch",&"flight"]:
			d.anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		for mesh in d.model.find_children("*","MeshInstance3D",true,false):
			mesh.material_override = feathers
		add_child(d.model)
		d.play(&"drift",0.0)
		d.anim.seek(fmod(d.phase,4.0),true)
		d.model.position = Vector3(d.home.x,field.river_y(d.home.x,d.home.y),d.home.y)
		d.model.rotation.y = -_up.angle()
		flock.append(d)
	_rings = _batch(true,64)
	_spray = _batch(false,256)
	return true

func step(dt: float, world: Node) -> void:
	var camera := get_viewport().get_camera_3d()
	var offset: Vector3 = _center-world.plane.position
	var near_water := offset.length() < 175.0 or (camera != null and camera.global_position.distance_to(_center) < 175.0)
	if _alarm < 0.0:
		if visible != near_water:
			visible = near_water
			for d in flock: d.anim.active = visible
		if not visible: return
		var v: Vector3 = world.plane.velocity
		var t := clampf(offset.dot(v)/maxf(v.length_squared(),0.01),0.0,1.4)
		var miss := offset-v*t
		if v.length() > 2.0 and miss.length() < 12.0 and (t>0.0 or offset.length()<7.0):
			_alarm = 0.0
			# Positive rotation follows the sign of the 2D cross product.
			var side := -1.0 if _up.cross(Vector2(miss.x,miss.z)) < 0.0 else 1.0
			for i in flock.size():
				flock[i].turn = side*0.44-SPOTS[i].y*0.16
	else:
		_alarm += dt
		# Return to the pool only after both the pool and the flock are out of view.
		if _alarm > 10.0 and not near_water:
			var seen := false
			for d in flock:
				if camera and camera.global_position.distance_to(d.model.position)<170.0: seen = true
			if not seen:
				for d in flock:
					d.play(&"drift",0.0)
					d.anim.seek(fmod(d.phase,4.0),true)
					d.heading = _up
					d.kick = 0
				_alarm = -1.0
	for i in flock.size():
		var d := flock[i]
		d.age += dt
		if d.state == &"drift" and _alarm >= DELAYS[i]: d.play(&"alert",0.12)
		if d.state == &"alert" and d.age >= 0.38:
			d.play(&"launch",0.08)
			world.sound.shot("duck-splash",0.25,1.18,d.model.position,world.sound.SFX,false,65,9)
			if i%2 == 0: world.sound.shot("bird-wings",0.33,0.85,d.model.position,world.sound.SFX,false,90,12)
		if d.state == &"launch" and d.age >= RUN: d.play(&"flight",0.12)
		match d.state:
			&"drift", &"alert": _paddle(d,world.field,dt)
			&"launch": _run(d,world.field,dt)
			&"flight": _fly(d,world,dt)
		d.model.rotation.y = -d.heading.angle()
	_effects(dt)

func _paddle(d: Duck, field: RefCounted, dt: float) -> void:
	d.phase += dt
	var a := d.phase
	var p := d.home+_up*(0.27*sin(a*0.85))+_up.orthogonal()*(0.12*sin(a*0.63))
	var y: float = field.river_y(p.x,p.y)
	if not is_finite(y): return
	d.model.position = Vector3(p.x,y+0.007*sin(4.1*a),p.y)
	d.model.rotation.x = 0.036*sin(3.5*a)
	var yaw := 0.32*sin(a*0.82) if d.state == &"drift" else 0.0
	d.heading = Vector2.from_angle(rotate_toward(d.heading.angle(),_up.angle()+yaw,dt*2.1))
	if fmod(a,0.72)<dt: _ring(field,p-d.heading*0.09,false)

func _run(d: Duck, field: RefCounted, dt: float) -> void:
	var p := Vector2(d.model.position.x,d.model.position.z)
	d.heading = _up
	d.speed = 0.6+7.0*d.age/RUN
	p += d.heading*d.speed*dt
	var y: float = field.river_y(p.x,p.y)
	if not is_finite(y):
		d.play(&"flight",0.1)
		return
	d.model.rotation.x = 0.0
	d.model.position = Vector3(p.x,y+0.3*pow(maxf(0.0,(d.age-0.5)/(RUN-0.5)),2.0),p.y)
	if d.kick < 5 and d.age >= 0.06+d.kick*BEAT:
		var side := 1.0 if d.kick%2 == 0 else -1.0
		var foot := p-_up*0.10+_up.orthogonal()*0.055*side
		_ring(field,foot,true)
		for j in 10:
			var vel := -_up*_rng.randf_range(0.25,1.6)+_up.orthogonal()*_rng.randf_range(-0.6,0.6)
			_drops.append({"p":Vector3(foot.x,y+0.02,foot.y),"v":Vector3(vel.x,_rng.randf_range(0.65,2.2),vel.y),
				"age":0.0,"size":_rng.randf_range(0.006,0.021)})
		d.kick += 1

func _fly(d: Duck, world: Node, dt: float) -> void:
	var turn := smoothstep(0.0,1.25,d.age)
	d.heading = _up.rotated(d.turn*turn)
	d.model.rotation.x = -d.turn*0.68*sin(PI*turn)
	d.speed = move_toward(d.speed,14.0,dt*5.2)
	var p := d.model.position+Vector3(d.heading.x,0,d.heading.y)*d.speed*dt
	var ahead := p+Vector3(d.heading.x,0,d.heading.y)*6.0
	var floor_y: float = world.eye_floor(ahead)
	var clearance := lerpf(0.4,8.0,smoothstep(0.0,2.75,d.age))
	var climb := clampf((floor_y+clearance-p.y)*2.0,-1.5,5.0)
	p.y += dt*maxf(climb,lerpf(3.6,-1.5,smoothstep(0.5,3.0,d.age)))
	d.model.position = p

func _batch(ring: bool, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	if ring: quad.orientation = PlaneMesh.FACE_Y
	mm.mesh = quad
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/endless_splash.gdshader")
	mat.set_shader_parameter("ring",ring)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return mm

func _ring(field: RefCounted, p: Vector2, kick: bool) -> void:
	var y: float = field.river_y(p.x,p.y)
	if not is_finite(y): return
	var forward := Vector3(_up.x,0,_up.y)
	var h: float = field.river_y(p.x+_up.x*0.4,p.y+_up.y*0.4)
	if is_finite(h): forward.y = (h-y)/0.4
	var side := forward.cross(Vector3.UP).normalized()
	var basis := Basis(forward.normalized(),side.cross(forward).normalized(),side)
	_ripples.append({"p":Vector3(p.x,y+0.012,p.y),"basis":basis,"age":0.0,"kick":kick})

func _effects(dt: float) -> void:
	var i := 0
	while i < _ripples.size():
		var r := _ripples[i]
		r.age += dt
		var k: float = r.age/(0.85 if r.kick else 1.45)
		if k>=1.0:
			_ripples.remove_at(i)
			continue
		var radius := lerpf(0.07,0.43,k) if r.kick else lerpf(0.21,0.55,k)
		var shape: Basis = r.basis*Basis.from_scale(Vector3(radius,1,radius*(0.92 if r.kick else 0.71)))
		_rings.set_instance_transform(i,Transform3D(shape,r.p))
		_rings.set_instance_custom_data(i,Color((0.68 if r.kick else 0.22)*(1.0-k),0.10,0.55,k))
		i += 1
	_rings.visible_instance_count = i
	i = 0
	while i < _drops.size():
		var drop := _drops[i]
		drop.age += dt
		var a: float = drop.age
		if a*4.905 > drop.v.y:
			_drops.remove_at(i)
			continue
		var at: Vector3 = drop.p+drop.v*a-Vector3.UP*4.905*a*a
		_spray.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*drop.size),at))
		_spray.set_instance_custom_data(i,Color(0.85,0.52,0,0))
		i += 1
	_spray.visible_instance_count = i
