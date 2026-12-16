extends RefCounted
## Roofless coastal keep. Local X follows the causeway through both gates.
const Kit = preload("res://scripts/ruin_kit.gd")
const Growth = preload("res://scripts/gothic_growth.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const SPRING := 10.5
const HALF_SPAN := 11.0
const DRUM := Vector2(29,47)

static func build(site: Dictionary) -> Node3D:
	if site.field.isles() == null: return null
	var b := Kit.Build.new(1814,0.48,"TidalKeep")
	b.level = 0.54
	b.settle = 0.24
	b.course = 4.5
	b.drop_floating = true
	b.stone = Color("dec59c")
	var mat := Growth.lifted(Color(1.53,1.35,1.15),13.0,0.15)
	# Bring the baked masonry closer to the scale of the blocks.
	mat.set_shader_parameter("stone_tile_size",4.2)
	mat.set_shader_parameter("stone_tile_ao",0.54)
	mat.set_shader_parameter("stone_tile_mortar",0.27)
	mat.set_shader_parameter("stone_weather",0.53)
	mat.set_shader_parameter("stone_knee",0.46)
	mat.set_shader_parameter("stone_cap",0.68)
	mat.set_shader_parameter("shade_lift",10.5)
	# Moss collects on ledges and the lower courses. The windward
	# ashlar stays pale between the dark joints.
	mat.set_shader_parameter("moss",0.47)
	mat.set_shader_parameter("moss_tongue",0.67)
	mat.set_shader_parameter("moss_low",2.1)
	mat.set_shader_parameter("moss_olive",Color("56593a"))
	mat.set_shader_parameter("moss_grey",Color("57584e"))
	mat.set_shader_parameter("moss_ochre",Color("817553"))
	mat.set_shader_parameter("moss_deep",Color("383c2b"))
	b.stone_look = mat
	for side: float in [-1.0,1.0]:
		_portal(b,side)
		_hall(b,side)
	_drum(b)
	_bailey(b)
	var root := b.finish()
	# Keep the kit's convex ray shapes. Flight needs vertical stretches
	# including the underside of both arch rings.
	var boxes := []
	for hull: PackedVector3Array in b.hulls:
		var box := AABB(hull[0],Vector3.ZERO)
		for v in hull: box = box.expand(v)
		boxes.append(box)
	root.set_meta("solid",{"g":BoxSolid.build(boxes),"reach":93.0})
	var mesh := root.get_node("Mesh") as MeshInstance3D
	mesh.visibility_range_end = 4200.0
	return root

static func _block(b: Kit.Build,pose: Transform3D,at: Vector3,half: Vector3,tone:=1.0) -> void:
	b.solid(Kit._box(b,half,0.16),pose.translated_local(at),Kit._stone(b,tone))

static func _portal(b: Kit.Build,side: float) -> void:
	var pose := Transform3D(Basis(Vector3.UP,side*PI/2),Vector3(side*19,0,0))
	var top := func(x: float) -> float:
		var peak := smoothstep(8.0,17.5,absf(x))
		var bite := 1.0-smoothstep(0.0,7.0,absf(x-8.0))
		return 49+peak*(11.0 if x<0 else 7.0)-9.0*bite+1.7*sin(x*0.65+side)+cos(x*1.57)
	var hole := func(y: float) -> Vector2:
		if y>30.0: return _light(0.0,y-30.0,2.95,8.5)
		return _light(0.0,y,HALF_SPAN+2.14,SPRING)
	Kit._courses(b,pose,-22,22,-1.3,top,3.0,hole,2.55)
	# Chamfered gate with a projecting archivolt and two impost blocks.
	for s: float in [-1.0,1.0]:
		for j in 6:
			_block(b,pose,Vector3(s*12.12,SPRING-0.9-1.8*j,0),Vector3(1.13,0.92,3.58 if j==0 else 3.32),1.05)
		for j in 7:
			_block(b,pose,Vector3(s*18.9,j*2.55,3.0),Vector3(2.72-j*0.12,1.3,2.38-j*0.25),0.97)
	Kit._ring_order(b,pose,0,SPRING,HALF_SPAN,HALF_SPAN,0,1.63,3.46,10,99,1,Kit._stone(b,1.16),0,Callable(),true)
	Kit._ring_order(b,pose,0,SPRING,HALF_SPAN,HALF_SPAN,1.63,0.61,3.27,12,99,1,Kit._stone(b,0.95))
	_block(b,pose,Vector3(0,22.88,0),Vector3(1.15,1.49,3.74),1.17)
	_surround(b,pose,0,30,2.95,8.5)
	_string(b,pose,22,3.0)
	# The west corner still carries the projecting watch platform.
	if side<0:
		for x: float in [-19,-15,-11]:
			_block(b,pose,Vector3(x,42.5,3.55),Vector3(0.86,1.77,1.28),0.94)
		for j in 6:
			_block(b,pose,Vector3(-15.0,45.05+j*1.42,4.65),Vector3(6.0,0.74,1.91),1.12 if j==0 else 1.0)
		for x: float in [-19,-11]:
			_block(b,pose,Vector3(x,54.0,4.65),Vector3(1.65,1.31,1.91))

static func _light(x: float,y: float,r: float,spring: float) -> Vector2:
	var dy := maxf(0,y-spring)
	return Vector2(x,sqrt(r*r-dy*dy) if dy<r else -1.0)

static func _surround(b: Kit.Build,pose: Transform3D,x: float,y: float,r: float,h: float) -> void:
	var trim := 0.74
	Kit._ring_order(b,pose,x,y+h,r-trim,r-trim,0,trim,3.24,4,99,1,Kit._stone(b,1.14))
	for s: float in [-1.0,1.0]:
		for i in 3:
			_block(b,pose,Vector3(x+s*(r-0.34),y+h*(i+0.5)/3.0,0),Vector3(0.39,h/6+0.02,3.22),1.11)
	_block(b,pose,Vector3(x,y-0.35,0),Vector3(r+0.65,0.46,3.37),1.17)

static func _string(b: Kit.Build,pose: Transform3D,half: float,d: float) -> void:
	for i in 8:
		_block(b,pose,Vector3(half*((i+0.5)*0.25-1.0),26.5,d),Vector3(half*0.125,0.45,0.54),1.1)

static func _hall(b: Kit.Build,side: float) -> void:
	var pose := Transform3D(Basis(Vector3.UP,0 if side>0 else PI),Vector3(0,0,19*side))
	var top := func(x: float) -> float:
		var bite := 1.0-smoothstep(0,8,absf(x+(1.0 if side>0 else -1.0)))
		return 51-13*bite+5*smoothstep(11,16,absf(x))+1.84*sin(x*1.2)+1.6*cos(x*0.57)
	for s: float in [-1.0,1.0]:
		var cx := s*8.1
		var hole := func(y: float) -> Vector2:
			if y>30: return _light(cx,y-30,2.53,7.8)
			if y<11: return Vector2(cx,-1)
			return _light(cx,y-11,1.32,5.5)
		Kit._courses(b,pose,minf(0,16.12*s),maxf(0,16.12*s),-1.3,top,3.0,hole,2.45)
		_surround(b,pose,cx,30,2.53,7.8)
	_string(b,pose,16.0,3.0)

# Sixteen angled faces, tapered foot, empty slit windows, broken parapet.
static func _drum(b: Kit.Build) -> void:
	var pose := Transform3D(Basis.IDENTITY,Vector3(DRUM.x,0,DRUM.y))
	for i in 16:
		var a := i*TAU/16
		var n := Vector3(cos(a),0,sin(a))
		var along := Vector3(-sin(a),0,cos(a))
		var l := Vector3(cos(a-PI/16),0,sin(a-PI/16))
		var r := Vector3(cos(a+PI/16),0,sin(a+PI/16))
		var rows := 9 if i in [13,14] else 12
		for j in rows:
			if j==11 and (i%2==0 or i==11): continue
			var radius := 10.5+maxf(0,3-j)*0.54
			if j==9: radius += 0.52
			var y := j*2.29-0.85-(0.28 if j==11 else 0.0)
			var planes: Array[Plane] = [Plane(n,radius),Plane(-n,-6.47),Plane(Vector3.DOWN,-y),Plane(Vector3.UP,y+2.32),
				Plane(-l.cross(Vector3.UP),0.02),Plane(r.cross(Vector3.UP),0.02)]
			if i%4==1 and j in [5,6,7]:
				for s: float in [-1.0,1.0]:
					b.solid(planes,pose,Kit._stone(b),true,true,[Plane(along*s,-0.59)])
			else: b.solid(planes,pose,Kit._stone(b,1.09 if j==9 else 1.0))

static func _bailey(b: Kit.Build) -> void:
	var runs := [
		[Vector2(-68,15),Vector2(-57,43),11.0,0.0],
		[Vector2(-57,43),Vector2(20,46.6),13.2,0.34],
		[Vector2(37.5,43.4),Vector2(62,33),12.7,1.0],
		[Vector2(62,33),Vector2(67,19),9.0,1.0],
		[Vector2(-68,-17),Vector2(-52,-48),10.5,0.0],
		[Vector2(-52,-48),Vector2(32,-50),14.7,0.75],
		[Vector2(32,-50),Vector2(60,-34),12.4,0.0],
		[Vector2(60,-34),Vector2(62,-16),7.0,1.0],
	]
	for run: Array in runs:
		var a: Vector2 = run[0]
		var d: Vector2 = run[1]-a
		var length := d.length()
		var full: float = run[2]
		var notch: float = run[3]
		var pose := Transform3D(Basis(Vector3.UP,-d.angle()),Vector3(a.x,0,a.y))
		var top := func(x: float) -> float:
			var t := x/length
			return full*(0.09+0.91*smoothstep(0.0,0.23,absf(t-notch)))+0.52*sin(x*0.97)
		Kit._courses(b,pose,-0.72,length+0.72,-0.88,top,1.87,Callable(),2.08)
		var count := maxi(1,roundi(length/6.2))
		for i in count:
			var x := length*(i+0.5)/count
			if top.call(x)<full-0.63 or b.rng.randf()<0.16: continue
			_block(b,pose,Vector3(x,full+0.79,0),Vector3(1.71,1.27,1.89),1.04)
		# Fallen blocks at the two feet of each break.
		for i in 7:
			var x := clampf(notch*length+b.rng.randfn()*4.0,0.0,length)
			var pos := pose*Vector3(x,0,b.rng.randf_range(-3.8,3.8))
			if absf(pos.z)<14.5: continue
			var turn := Basis(Vector3.UP,b.rng.randf()*TAU)*Basis(Vector3.FORWARD,b.rng.randf_range(-0.6,0.6))
			var size := b.rng.randf_range(0.56,1.28)
			_block(b,Transform3D(turn,pos),Vector3.ZERO,Vector3(1.66,1.02,1.14)*size,0.91)
