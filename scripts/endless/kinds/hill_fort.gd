extends RefCounted
## Broken Crown. The breach and the arch lie on one east-west flight line.
## Use the ruin kit's cut stone for both the curtain and the vaulted gate.
const Kit = preload("res://scripts/ruin_kit.gd")
const Growth = preload("res://scripts/gothic_growth.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const RING := Vector2(98.0,88.0)
const GATE_X := -96.0
const SPRING := 10.0
const RADIUS := 11.5
const COURSE := 1.88

static func build(site: Dictionary) -> Node3D:
	if site.field.isles() == null: return null
	var b := Kit.Build.new(709,0.56,"BrokenCrown")
	b.level = 0.65
	b.settle = 0.32
	b.stone = Color("b3ab9c")
	var mat := Growth.lifted(Color(1.13,1.075,1.04),11.0,0.14)
	mat.set_shader_parameter("moss_tongue",0.68)
	mat.set_shader_parameter("moss_low",3.0)
	mat.set_shader_parameter("moss_olive",Color("595b27"))
	mat.set_shader_parameter("moss_grey",Color("46502a"))
	mat.set_shader_parameter("moss_ochre",Color("837035"))
	mat.set_shader_parameter("moss_deep",Color("343a1f"))
	b.stone_look = mat
	b.course = 2.85
	_gate(b)
	_curtain(b)
	_rampart(b)
	_talus(b)
	_scatter(b,site)
	var root := b.finish()
	# Flight needs a grid of vertical intervals, including the underside
	# of the arch. The kit keeps the matching convex shapes for wing rays.
	var boxes: Array = []
	for hull: PackedVector3Array in b.hulls:
		var box := AABB(hull[0],Vector3.ZERO)
		for p in hull: box = box.expand(p)
		boxes.append(box)
	root.set_meta("solid",{"g":BoxSolid.build(boxes),"reach":145.0})
	var mesh := root.get_node("Mesh") as MeshInstance3D
	mesh.visibility_range_end = 3400.0
	var args := preload("res://scripts/launch_args.gd").user_args()
	if not "--no-flowers" in args and not "--no-grass" in args:
		_bloom(root,site)
	return root

static func _gate(b: Kit.Build) -> void:
	var pose := Transform3D(Basis(Vector3.UP,PI*0.5),Vector3(GATE_X,0,0))
	var top := func(x: float) -> float:
		var shoulder := smoothstep(9.0,19.0,absf(x))
		return 27.5+shoulder*(6.8 if x < 0 else 5.4)+sin(x*0.62)*0.88+1.03*cos(x*0.24)
	var hole := func(y: float) -> Vector2:
		var dy := maxf(0.0,y-SPRING)
		var r := RADIUS+2.45
		return Vector2(0,sqrt(r*r-dy*dy) if dy < r else -1.0)
	Kit._courses(b,pose,-23.0,23.0,-1.6,top,4.1,hole,1.58)
	# Two recessed orders of wedge stones and the uprights they bear on.
	for side: float in [-1.0,1.0]:
		for i in 6:
			var p := pose*Transform3D(Basis.IDENTITY,Vector3(side*(RADIUS+1.24),SPRING-(i+0.5)*1.87,0))
			_block(b,p,Vector3(1.26,0.95,4.47),1.08)
		var foot := side*20.2
		for i in 9:
			var base := pose*Transform3D(Basis.IDENTITY,Vector3(foot,i*2.04,0))
			_block(b,base,Vector3(2.82-i*0.09,1.05,6.55-i*0.24),0.94)
	Kit._ring_order(b,pose,0,SPRING,RADIUS,RADIUS,0,1.95,4.54,11,99,1,Kit._stone(b,1.13),0,Callable(),true)
	Kit._ring_order(b,pose,0,SPRING,RADIUS,RADIUS,1.95,0.58,4.29,14,99,1,Kit._stone(b,0.97))
	_block(b,pose*Transform3D(Basis.IDENTITY,Vector3(0,23.36,0)),Vector3(1.52,1.94,4.82),1.12)

static func _block(b: Kit.Build,pose: Transform3D,half: Vector3,tone: float) -> void:
	b.solid(Kit._box(b,half,0.21),pose,Kit._stone(b,tone))

# Height along the two surviving sweeps of the defences. The east gate
# has fallen. The southern wall has a second breach over the sea cut.
static func _height(a: float) -> float:
	var u := absf(a)
	var h := 10.35+2.0*sin(4.0*a)+1.4*sin(9.0*a+0.4)+0.8*cos(15.0*a)
	h += 3.6*smoothstep(2.42,2.91,u)
	h *= smoothstep(0.18,0.58,u)
	h *= smoothstep(0.12,0.43,absf(a-1.32))
	h *= 0.36+0.64*smoothstep(0.0,0.31,absf(a+2.02))
	return h

static func _curtain(b: Kit.Build) -> void:
	var rng := b.rng
	for row in 9:
		var a := -2.903
		var y := row*COURSE-0.45
		while a < 2.90:
			var end := minf(a+rng.randf_range(0.023,0.047),2.903)
			var angle := (a+end)*0.5
			var height := _height(angle)
			var run := end-a
			a = end
			if absf(angle)<0.205 or height < y+rng.randf_range(0.15,1.68): continue
			var normal := Vector2.from_angle(angle)
			var radial := normal/RING
			var point := normal*RING+radial.normalized()*(1.2*sin(5.0*angle)+0.62*sin(angle*12.0))
			var depth := 3.25-0.14*row+rng.randf_range(-0.25,0.25)
			var width := run*Vector2(RING.x*normal.y,RING.y*normal.x).length()*0.5
			var turn := Basis(Vector3.UP,-radial.angle()+PI*0.5+rng.randf_range(-0.035,0.035))
			turn = turn*Basis(Vector3.FORWARD,rng.randf_range(-0.036,0.036))
			var centre := Vector3(point.x,y+0.32*sin(6.0*angle)+0.17*sin(17.0*angle),point.y)
			var cap := height < y+2.5
			_block(b,Transform3D(turn,centre),Vector3(width+0.16,1.03,depth),1.06 if cap else 0.96)

# A second, lower retaining wall survives in two arcs. Stones at the
# ends have tumbled out onto the grass on either side of the breach.
static func _rampart(b: Kit.Build) -> void:
	for arc: Vector2 in [Vector2(-2.58,-0.32),Vector2(1.94,2.79)]:
		for course in 4:
			var a := arc.x
			while a < arc.y:
				var step := b.rng.randf_range(0.022,0.043)
				var mid := a+0.5*step
				a += step
				var height := _height(mid)*0.56-0.9+1.3*sin(mid*12.0)
				if course*1.52 > height: continue
				var n := Vector2.from_angle(mid)
				var p := n*(RING+Vector2.ONE*(6.3+1.2*sin(5.0*mid)))
				var turn := Basis(Vector3.UP,PI*0.5-(n/RING).angle())
				var pose := Transform3D(turn,Vector3(p.x,course*1.52+0.17,p.y))
				_block(b,pose,Vector3(step*51.0,0.86,1.75),0.94)
	for a in [-2.65,-1.61,-0.65,0.53,1.79,2.44]:
		var n := Vector2.from_angle(a)
		var p := n*(RING+Vector2.ONE*(2.6+1.2*sin(5.0*a)))
		for i in int((_height(a)+2.0)/1.84):
			var turn := Basis(Vector3.UP,PI*0.5-(n/RING).angle())
			var pose := Transform3D(turn,Vector3(p.x,0.32+i*1.84,p.y))
			_block(b,pose,Vector3(2.7-i*0.11,0.99,3.0-i*0.15),1.0)

static func _talus(b: Kit.Build) -> void:
	var rng := b.rng
	for broken in [-2.24,-1.92,-0.39,0.34,1.15,1.54,2.72,-2.7]:
		for i in 31:
			var dir := Vector2.from_angle(broken+rng.randf_range(-0.115,0.115))
			var p := (RING+Vector2.ONE*rng.randf_range(-13.0,11.0))*dir
			if absf(p.y)<17.0: continue
			var size := rng.randf_range(0.50,2.13)
			var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.71,0.71))
			var pose := Transform3D(turn,Vector3(p.x,size*0.38,p.y))
			_block(b,pose,Vector3(1.47,0.86,1.0)*size,rng.randf_range(0.8,1.04))

# Heights in the fort's frame. Only the rubble on the slopes needs
# the land query. On the court the foundation lies at local zero.
static func _foot(site: Dictionary,offset: Vector2) -> Vector3:
	var p := Vector3(offset.x,0,offset.y)
	var t: Transform3D = site.xform
	var w := t*p
	p.y = site.field.height(w.x,w.z)-t.origin.y
	return p

static func _scatter(b: Kit.Build,site: Dictionary) -> void:
	for group: Vector2 in [Vector2(130,94),Vector2(154,122),Vector2(178,134),
		Vector2(95,62),Vector2(52,83),Vector2(-87,28),Vector2(-76,-39),
		Vector2(-119,-24),Vector2(42,-69),Vector2(113,-73),Vector2(-22,90)]:
		for i in 10:
			var p := group+Vector2(b.rng.randfn()*5.2,b.rng.randfn()*2.6)
			var size := 2.2/(1.0+i*0.29)
			var turn := Basis(Vector3.UP,b.rng.randf_range(0.25,1.1))*Basis(Vector3.FORWARD,b.rng.randf_range(-0.61,0.61))
			var half := Vector3(1.45,0.77,1.01)*size
			b.solid(Kit._box(b,half,size*0.56),Transform3D(turn,_foot(site,p)),Kit._stone(b,0.84))

# Local pockets at the foot of the rubble and along the sheltered brow.
# Cull the detailed spikes per patch and swap individual stems at staggered distances.
static func _bloom(root: Node3D,site: Dictionary) -> void:
	const Flower = preload("res://scripts/meadow_flower_mesh.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7328
	var meshes := [Flower.mesh("lupine"), Flower.far_mesh("lupine")]
	var materials: Array[ShaderMaterial] = []
	for lod in 2:
		var flowers := Flower.material("lupine")
		flowers.set_shader_parameter("flower_head_grow",1.16)
		flowers.set_shader_parameter("flower_far",Vector4(65.0,300.0,0.65,0.42))
		flowers.set_shader_parameter("flower_swap",Vector3(48.0,16.0,1.0 if lod==0 else -1.0))
		materials.append(flowers)
	for group: Vector3 in [
		Vector3(-88,20,10),Vector3(-85,-22,9),Vector3(-74,-37,8),
		Vector3(-55,64,13),Vector3(-38,76,12),Vector3(20,90,9),
		Vector3(74,-55,11),Vector3(89,-31,10),Vector3(83,38,8),
		Vector3(116,91,14),Vector3(141,103,11),Vector3(159,117,15),
		Vector3(184,141,14),Vector3(168,157,13),Vector3(113,-67,10)]:
		var transforms: Array[Transform3D] = []
		for i in 21:
			var c := Vector2(group.x+group.z*rng.randf_range(-1,1),group.y+rng.randfn()*2.6)
			var height := rng.randf_range(1.44,2.09)
			for j in rng.randi_range(4,13):
				var p := c+Vector2(rng.randfn()*1.14,rng.randfn()*0.86)
				if absf(p.y)<15.0: continue
				var h := height*rng.randf_range(0.77,1.19)
				var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.16,0.16))
				turn = turn.scaled(Vector3(2.15,h,2.15))
				transforms.append(Transform3D(turn,_foot(site,p)-Vector3.UP*0.06))
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[lod]
			mm.instance_count = transforms.size()
			for i in transforms.size(): mm.set_instance_transform(i,transforms[i])
			var spikes := MultiMeshInstance3D.new()
			spikes.multimesh = mm
			spikes.material_override = materials[lod]
			spikes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 0:
				spikes.visibility_range_end = 105.0
			else:
				spikes.visibility_range_end = 680.0
				spikes.visibility_range_end_margin = 120.0
				spikes.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(spikes)
