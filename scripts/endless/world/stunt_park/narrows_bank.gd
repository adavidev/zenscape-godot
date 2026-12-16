extends RefCounted
## The west-facing run into the Long Narrows. Distance across the gravel
## bar is measured from the warped waterline, positive inland on river left.
const Detail = preload("res://scripts/endless/bank_details.gd")
const Birch = preload("res://scripts/endless/world/stunt_park/narrows_birch.gd")
const Wood = preload("res://shaders/layered_tree_wood.gdshader")
const BEGIN := 7220
const END := 7440
const CHUNK := 44

static func build(parent: Node3D, field: RefCounted) -> void:
	var root := Node3D.new()
	root.name = "NarrowsBank"
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 76317
	var stone: Mesh = Detail.new().meshes[Detail.STONE]
	(stone.surface_get_material(0) as ShaderMaterial).set_shader_parameter("detail_fade",Vector2(155,215))
	for x in range(BEGIN,END,CHUNK):
		_bar(root,field,stone,x,rng)
	_snags(root,field,rng)
	_spruce(root,field,rng)
	_birches(root,field,rng)

# Solve for the bank by walking the field's signed distance. The survey
# gives a starting point inside the channel even above the bend.
static func _edge(field: RefCounted, x: float) -> float:
	var z := 4700.0-0.14*(x-7250.0)-maxf(0.0,x-7350.0)*0.25
	for i in 4:
		field.sample(x,z)
		z += field.last_river
	return z

static func _ground(field: RefCounted, x: float, inland: float) -> Vector3:
	var z := _edge(field,x)-inland
	return Vector3(x,field.height(x,z),z)

static func _batch(parent: Node3D, label: String, mesh: Mesh, poses: Array[Transform3D], colors: Array[Color], reach: float) -> void:
	if poses.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = poses.size()
	var origin := poses[0].origin
	for i in poses.size():
		var xf := poses[i]
		xf.origin -= origin
		mm.set_instance_transform(i,xf)
		mm.set_instance_color(i,colors[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.position = origin
	batch.multimesh = mm
	batch.visibility_range_end = reach
	parent.add_child(batch)

static func _bar(parent: Node3D, field: RefCounted, stone: Mesh, start: int, rng: RandomNumberGenerator) -> void:
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	var pale := Color("e6d6bf").srgb_to_linear()
	var dark := Color("736e69").srgb_to_linear()
	var slate := Color("637079").srgb_to_linear()
	# Overlapping bands of sorted gravel. Let the gravel nose out into
	# the water on the inside turn, with sparse larger rocks in the wash.
	for i in range(start,start+CHUNK):
		var z := _edge(field,i)
		var next := _edge(field,i+1)
		var taper := smoothstep(BEGIN,BEGIN+25,i)*(1.0-smoothstep(END-54,END,i))
		var width := 7.3+1.18*sin(i*0.19)+0.62*cos(i*0.77)
		var toe := -0.35-3.9*pow(maxf(0.0,cos((i-7347)*0.049)),3.0)
		var vein := 0.5+0.5*sin(i*0.28)
		for k in range(floori(toe),ceili(width)):
			var count := 3 if i<7360 else 2
			var patch := 0.5+0.5*sin(i*0.45+k*1.4)
			for j in count:
				var d := k+rng.randf()
				if d>width or d<toe or rng.randf()>taper*(0.63+0.36*patch): continue
				var fx := rng.randf()
				var p := Vector3(i+fx,0,lerpf(z,next,fx)-d)
				p.y = field.height(p.x,p.z)
				var r := rng.randf_range(0.24,0.55)*(0.81+0.4*vein)
				var color := dark.lerp(pale,rng.randf_range(0.19,1.0))
				if d<0.2 or rng.randf()<0.035:
					r *= rng.randf_range(1.25,2.4)
					color = color.lerp(slate,rng.randf_range(0.32,0.78))
				var slope := 0.42*(1.0-smoothstep(0.0,4.2,absf(d-4.2)))
				var turn := Basis(Vector3.RIGHT,slope+rng.randf_range(-0.15,0.15))*Basis(Vector3.UP,rng.randf()*TAU)
				var axes := Vector3(r,r*rng.randf_range(0.63,1.05),r*rng.randf_range(0.64,1.22))
				poses.append(Transform3D(turn.scaled_local(axes),p))
				colors.append(color.lightened(0.27))
	_batch(parent,"Shingle%d"%start,stone,poses,colors,260.0)

# Endpoints of washed-up trunks in (x, distance from shore).
const LOGS := [
	Vector4(7242,4,7249,6), Vector4(7290,5,7301,3.3),
	Vector4(7296,3.2,7304,6.6), Vector4(7300,2.9,7305,3.4),
	Vector4(7331,1.4,7338,2.7), Vector4(7399,6,7409,4.7),
]

static func _snags(parent: Node3D, field: RefCounted, rng: RandomNumberGenerator) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.bottom_radius = 1.0
	mesh.top_radius = 0.52
	mesh.height = 1.0
	var mat := ShaderMaterial.new()
	mat.shader = Wood
	mat.set_shader_parameter("flat_faces",true)
	mesh.material = mat
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	for log_pair: Vector4 in LOGS:
		var a := _ground(field,log_pair.x,log_pair.y)+Vector3.UP*0.21
		var b := _ground(field,log_pair.z,log_pair.w)+Vector3.UP*0.24
		var r := (b-a).length()*0.033
		for j in 5:
			var p := a
			var v := b-a
			var radius := r
			if j > 0:
				p = a.lerp(b,rng.randf_range(0.07,0.86))
				v = Vector3(rng.randf_range(-0.6,0.8),rng.randf_range(0.1,1.1),rng.randf_range(-1.0,1.0))*r*4.0
				radius *= 0.34
			var turn := Basis(Quaternion(Vector3.UP,v.normalized()))
			poses.append(Transform3D(turn.scaled_local(Vector3(radius,v.length(),radius)),p+v*0.5))
			colors.append(Color("886851").lerp(Color("dec4a1"),rng.randf()).srgb_to_linear())
	_batch(parent,"Snags",mesh,poses,colors,370.0)

# (x, distance inland, height). Keep low windows between groups.
const SPRUCE := [
	Vector3(7236,23,16),Vector3(7244,18,12),Vector3(7282,26,24),
	Vector3(7288,20,19),Vector3(7294,31,26),Vector3(7308,16,21),
	Vector3(7316,21,14),Vector3(7321,29,22),Vector3(7340,29,17),
	Vector3(7346,18,20),Vector3(7353,21,14),Vector3(7357,33,18),
	Vector3(7375,19,12),Vector3(7380,26,16),Vector3(7403,20,20),
	Vector3(7414,26,13),Vector3(7420,31,23),Vector3(7431,17,13),
]
const BIRCH := [
	Vector3(7258,18,9),Vector3(7294,14,13),Vector3(7298,17,15),
	Vector3(7301,14,9),Vector3(7330,20,11),Vector3(7334,16,13),
	Vector3(7337,21,9),Vector3(7389,16,13),Vector3(7394,21,10),
]

static func _birches(parent: Node3D, field: RefCounted, rng: RandomNumberGenerator) -> void:
	for v in 2:
		var parts := Birch.new().grow(v)
		var poses: Array[Transform3D] = []
		var tones: Array[Color] = []
		var bark: Array[Color] = []
		for i in range(v,BIRCH.size(),2):
			var q: Vector3 = BIRCH[i]
			var p := _ground(field,q.x,q.y)-Vector3.UP*0.45
			var k := q.z/parts[1].get_aabb().end.y
			var turn := Basis(Vector3.UP,rng.randf()*TAU)
			turn = turn.rotated(Vector3.FORWARD,rng.randf_range(-0.09,0.09))
			var width := k*rng.randf_range(0.87,1.08)
			poses.append(Transform3D(turn.scaled_local(Vector3(width,k,width)),p))
			tones.append(Color(1.0,rng.randf_range(0.93,1.0),0.9))
			bark.append(Color.WHITE)
		_batch(parent,"BirchBark%d"%v,parts[0],poses,bark,680.0)
		_batch(parent,"BirchCrown%d"%v,parts[1],poses,tones,680.0)

static func _spruce(parent: Node3D, field: RefCounted, rng: RandomNumberGenerator) -> void:
	var sky_islets: GDScript = load("res://scripts/sky_islets.gd")
	var parts: Array = sky_islets.call("_tree_parts",0)
	var bark: Mesh = parts[0]
	var leaves: Mesh = parts[1]
	var height := leaves.get_aabb().end.y
	var poses: Array[Transform3D] = []
	var crowns: Array[Color] = []
	var trunks: Array[Color] = []
	for q: Vector3 in SPRUCE:
		var k := q.z/height
		var breadth := k*rng.randf_range(0.94,1.25)
		var turn := Basis(Vector3.UP,rng.randf()*TAU)
		var p := _ground(field,q.x,q.y)-Vector3.UP*0.45
		poses.append(Transform3D(turn.scaled_local(Vector3(breadth,k,breadth)),p))
		trunks.append(Color("7b5c49").srgb_to_linear())
		var needle: Color = sky_islets.get("_canopy_tint")
		crowns.append(needle*rng.randf_range(0.8,1.13))
	_batch(parent,"SpruceBark",bark,poses,trunks,1000.0)
	_batch(parent,"SpruceCrown",leaves,poses,crowns,1000.0)
