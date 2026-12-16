extends RefCounted
## The Far Side. Leave the long axis free for the landing run.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const CAIRN := Vector2(8561.2,-306.5)

static func plant(fields: Array) -> void:
	# Windrows fold across the lip, with islands of short turf in between.
	for band in [
		["buttercup",Vector3(8494,-310,7),Vector3(8536,-286,5),Vector3(8561,-279,2),Vector3(8590,-266,5)],
		["lupine",Vector3(8512,-263,7),Vector3(8543,-274,2),Vector3(8558,-271,2),Vector3(8571,-257,3)],
		["pink",Vector3(8505,-273,6),Vector3(8538,-285,3),Vector3(8569,-286,1.5)],
		["pink",Vector3(8561,-291,1.2),Vector3(8568,-296,2)],
		["lupine",Vector3(8541,-291,2),Vector3(8552,-289,1.4),Vector3(8559,-292,1.6)],
		["daisy",Vector3(8561,-307,3),Vector3(8576,-291,2),Vector3(8610,-277,7)],
		["buttercup",Vector3(8512,-325,7),Vector3(8545,-310,4),Vector3(8555,-308,2)],
		["lupine",Vector3(8575,-308,3),Vector3(8587,-290,3),Vector3(8612,-302,6)],
		["pink",Vector3(8554,-258,3),Vector3(8576,-240,5),Vector3(8603,-245,7)],
		["buttercup",Vector3(8583,-229,7),Vector3(8585,-166,11),Vector3(8640,-106,15)],
		["lupine",Vector3(8529,-240,4),Vector3(8507,-205,10),Vector3(8518,-123,6)],
		["pink",Vector3(8506,-154,5),Vector3(8526,-84,9),Vector3(8499,-28,12)],
		["daisy",Vector3(8577,-168,8),Vector3(8590,-58,9),Vector3(8574,19,6)],
	]:
		fields.append({"kind":band[0],"heart":1.32,"keep":0.75,"paint":0.75,"feather":3.0,"spine":band.slice(1)})

static func build(parent: Node3D,field: RefCounted,clouds: Object) -> void:
	var root := Node3D.new()
	root.name = "FarSide"
	parent.add_child(root)
	_cairn(root,field)
	_alpine(root,field)
	# Hold a low bank of the same volumetric cloud used by the sky.
	if clouds != null:
		# The first two rolls meet below the lip. A lower saddle between
		# two long arms keeps the distant bends of the inlet in view.
		# Each row is an offset from the bank centre, radii and top over sea.
		clouds.set_collar(Vector2(8550,-1530),1240.0,203.0,527.0,0.0,1040.0,[
			[Vector2(-163,688),Vector2(464,349),491.0],
			[Vector2(232,397),Vector2(481,406),506.0],
			[Vector2(-117,187),Vector2(396,346),475.0],
			[Vector2(-473,-237),Vector2(456,442),390.0],
			[Vector2(429,-76),Vector2(410,487),412.0],
			[Vector2(617,-576),Vector2(460,334),362.0],
		])

# The grass cells paint whole fields. Smaller pockets along the lip
# need their own stems to stand just above the wind-scoured turf.
static func _alpine(root: Node3D, field: RefCounted) -> void:
	const Flower = preload("res://scripts/meadow_flower_mesh.gd")
	var args := preload("res://scripts/launch_args.gd").user_args()
	if "--no-grass" in args or "--no-flowers" in args: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 8157
	for kind: String in ["cosmos","buttercup"]:
		var poses: Array[Transform3D] = []
		var colors: Array[Color] = []
		var gold := kind == "buttercup"
		for i in 55:
			var x := rng.randf_range(8545,8573)
			var z := -308.0 + (i%3)*4.0 + 0.14*(x-8554) + sin(x*0.84)*0.54
			z += (1.84 if gold else 0.0) + rng.randfn()*0.45
			for j in rng.randi_range(5,14):
				var p := Vector2(x+rng.randfn()*0.57,z+rng.randfn()*0.27)
				var d := p.distance_to(Vector2(8554,-302))
				if d < 2.75 or p.distance_squared_to(CAIRN) < 0.6: continue
				var height := rng.randf_range(0.49,0.78)*lerpf(0.39,1.0,smoothstep(2.0,7.5,d))
				var at := Vector3(p.x,field.height(p.x,p.y)-0.015,p.y)
				var size := height/float(Flower.SPEC[kind].height)
				var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size*0.84,size,size*0.84))
				poses.append(Transform3D(basis,at))
				colors.append(Color.WHITE)
		var mesh := Flower.build(kind)
		var mat := Flower.material(kind)
		mat.set_shader_parameter("flower_end",Vector2(80,0.08))
		if not gold:
			mat.set_shader_parameter("flower_variants",PackedVector3Array([
				Vector3(0.39,0.14,0.87),Vector3(0.72,0.29,0.77),Vector3(0.60,0.26,0.96),Vector3(0.94,0.5,0.71)]))
		mesh.surface_set_material(0,mat)
		Bank._batch(root,"Rim"+kind,mesh,poses,colors,90.0)

# Broken slate, flat enough to balance. Keep the cut faces planar and
# darken the narrow underside where two stones meet.
static func _slate() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/layered_tree_wood.gdshader")
	mat.set_shader_parameter("wet_ground",true)
	mat.set_shader_parameter("detail_fade",Vector2(530,745))
	st.set_material(mat)
	var rim := PackedVector2Array([
		Vector2(0.97,0.14),Vector2(0.69,0.62),Vector2(0.41,0.69),
		Vector2(-0.14,0.64),Vector2(-0.83,0.48),Vector2(-1.0,0.10),
		Vector2(-0.88,-0.41),Vector2(-0.41,-0.73),Vector2(0.55,-0.60),Vector2(0.9,-0.33)])
	var prev := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 371
	for step: Vector2 in [Vector2(0,-0.5),Vector2(0.74,-0.47),Vector2(1,-0.18),Vector2(0.95,0.2),Vector2(0.69,0.44),Vector2(0,0.5)]:
		var row := PackedVector3Array()
		for pt in rim:
			var r := step.x * rng.randf_range(0.9,1.06)
			var y := step.y + r*(pt.x*0.09 + rng.randf_range(-0.075,0.075))
			row.append(Vector3(pt.x*r + 0.18*y,y,pt.y*r))
		if not prev.is_empty():
			for j in rim.size():
				var k := (j+1)%rim.size()
				if prev[j] != prev[k]: _facet(st,prev[j],prev[k],row[j])
				if row[j] != row[k]: _facet(st,row[j],prev[k],row[k])
		prev = row
	return st.commit()

static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for v: Vector3 in [a,b,c]:
		st.set_color(Color.WHITE * lerpf(0.4,1.0,smoothstep(-0.5,0.22,v.y)))
		st.set_normal(normal)
		st.add_vertex(v)

static func _cairn(root: Node3D,field: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78115
	var mesh := _slate()
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	var foot := Vector3(CAIRN.x,field.height(CAIRN.x,CAIRN.y),CAIRN.y)
	# Centre above the foot, radius, height, yaw and mineral colour.
	for row in [
		[0.0,0.10,0.99,0.62,0.33,"858b9a"],
		[-0.07,0.56,0.49,0.37,-0.48,"636983"],
		[0.03,0.87,0.62,0.31,0.22,"9a9fb3"],
		[-0.05,1.14,0.36,0.29,-0.22,"565b77"],
		[0.02,1.39,0.21,0.25,0.91,"b0aeb4"],
		[-0.78,0.12,0.32,0.36,-0.37,"61677f"],
		[0.82,0.08,0.45,0.26,0.11,"646778"],
	]:
		var basis := Basis(Vector3.UP,row[4]).scaled_local(Vector3(row[2],row[3],row[2]))
		poses.append(Transform3D(basis,foot+Vector3(row[0],row[1],0)))
		colors.append(Color(row[5]).srgb_to_linear())
	for cluster in [Vector2(8581,-299),Vector2(8587,-283),Vector2(8524,-289),Vector2(8510,-225),Vector2(8601,-140),Vector2(8490,-96)]:
		for j in 21:
			var p: Vector2 = cluster+Vector2(rng.randfn()*3.0,rng.randfn()*2.3)
			if absf(p.x-8550)<13 or p.distance_squared_to(CAIRN)<1.4: continue
			var r := rng.randf_range(0.26,1.22)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(r,r*rng.randf_range(0.68,1.46),r))
			poses.append(Transform3D(basis,Vector3(p.x,field.height(p.x,p.y),p.y)))
			colors.append(Color("60585a").lerp(Color("a59176"),rng.randf()).srgb_to_linear())
	Bank._batch(root,"Cairn",mesh,poses,colors,825)
