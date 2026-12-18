extends RefCounted
## Gravel islands on the lower Nahanni. The tree groups follow the long
## axis of each island, thinning to willow scrub on the downstream tips.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const Hero = preload("res://scripts/hero_trees.gd")
const Detail = preload("res://scripts/endless/bank_details.gd")

# XZ endpoints, spread across, number of candidates, mature spruce height.
const GROVES := [
	[5810,6742,5918,6668,12,40,11],
	[5850,6604,5950,6544,15,32,9],
	[5620,6890,5720,6840,12,22,12],
	[5440,6720,5390,6800,14,33,14],
	[5545,6690,5670,6510,32,96,25],
	[5625,6670,5680,6596,13,36,12],
	[5940,6390,6170,6258,24,86,21],
	[6180,6350,6350,6275,17,65,19],
	[6130,6578,6220,6490,24,61,17],
	[5945,6804,6080,6735,34,76,26],
	[5786,6887,5862,6802,19,53,17],
	[5520,7028,5700,6919,16,45,12],
	[5360,6450,5650,6310,54,125,29],
	[5750,6270,6030,6100,68,137,28],
	[6300,6770,6470,6460,56,151,29],
	[6480,6140,6730,6250,51,113,29],
	[5660,7140,5800,7080,32,51,22],
	[6030,7000,6280,6890,44,86,27],
	[5505,6722,5568,6597,14,64,16],
	[5650,6724,5722,6595,14,47,14],
	[5974,6834,6037,6739,12,38,10],
	[5579,6512,5695,6490,11,48,12],
	[6040,6356,6160,6260,16,51,15],
	[6304,6290,6396,6252,14,38,13],
]

static func plant(flowers: Array) -> void:
	for q: Array in [
		["buttercup",5576,6621,5630,6548],["lupine",5571,6644,5648,6535],
		["pink",5873,6890,5975,6848],["buttercup",5860,6850,6000,6794],
		["daisy",6334,6680,6408,6550],["lupine",6350,6670,6400,6590],
	]:
		flowers.append({"kind":q[0],"heart":1.27,"feather":4.0,"keep":0.63,"paint":1.6,
			"spine":[Vector3(q[1],q[2],6),Vector3(q[3],q[4],12)]})

static func build(parent: Node3D, field: RefCounted) -> void:
	var root := Node3D.new()
	root.name = "Braids"
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 60406258
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var close: Array = sky.call("_tree_parts",0)
	var spruce := close.duplicate()
	# The channel groves span a kilometre. Keep the existing hero trunks,
	# but use the light crown built for groups at flight distances.
	if Hero.enabled() and Hero.spruce_has_far():
		spruce[1] = Hero.spruce_mid_mesh(0,spruce[1].surface_get_material(0))
	var green: Color = sky.get("_canopy_tint")
	_groves(root,field,rng,spruce,close,green)
	preload("res://scripts/endless/world/stunt_park/river_woods.gd").build(root,field,spruce,green,WOODS,84601,true)
	_stones(root,field,rng)
	_mist(root,field,rng)

static func _groves(root: Node3D,field: RefCounted,rng: RandomNumberGenerator,spruce: Array,close: Array,green: Color) -> void:
	var silver := preload("res://scripts/endless/world/stunt_park/narrows_birch.gd").new().grow(1)
	var birch := [Hero.species_mesh("birch-trunk"),Hero.species_mesh("birch-canopies")]
	var willow := [Hero.species_mesh("willow-trunk"),Hero.species_mesh("willow-canopies")]
	for kind in 3:
		for index in GROVES.size():
			var q: Array = GROVES[index]
			# Only the two small stands flanking the strip get the close models.
			var near_bar := index < 2
			var parts: Array = [close,silver,willow][kind] if near_bar else [spruce,birch,willow][kind]
			var top: float = parts[1].get_aabb().end.y
			var poses: Array[Transform3D] = []
			var bark: Array[Color] = []
			var tones: Array[Color] = []
			var a := Vector2(q[0],q[1])
			var b := Vector2(q[2],q[3])
			var side := (b-a).normalized().orthogonal()
			var count := int(q[5]*[1.0,0.18,0.17][kind])
			if kind==2 and q[6] <= 20: count *= 3
			var phase := rng.randf()*TAU
			for i in count:
				var u := rng.randf()
				var spread := rng.randf_range(-1,1)
				var breadth: float = q[4]*(0.33+0.68*sin(u*PI))
				# Low willow clumps grow together along the fringes.
				if kind==2:
					spread = (0.83+0.42*spread)*(1.0 if sin(phase+u*13.0)>0 else -1.0)
				var p := a.lerp(b,u)+side*breadth*(spread+0.31*sin(phase+u*10.0))
				if absf(p.x-5920)<198 and absf(p.y-6630+0.68*(p.x-5900))<44: continue
				var y: float = field.sample(p.x,p.y).x
				if y < -38.5 or field.last_river < [24.0,19.0,9.0][kind]: continue
				var h: float = q[6]*(0.45+0.55*sin(u*PI))*rng.randf_range(0.62,1.23)
				var tint := green*rng.randf_range(0.56,1.08)
				if kind == 1:
					h = rng.randf_range(7.4,14.0)
					tint = Color("fca52b").lerp(Color("ffe359"),rng.randf()).srgb_to_linear()*1.32
					if near_bar: tint = Color.WHITE
				elif kind == 2:
					h = rng.randf_range(1.85,4.35)
					tint = Color("818838").lerp(Color("ce952b"),rng.randf()).srgb_to_linear()
				var k := h/top
				var w := k*rng.randf_range(1.34,1.91)
				if near_bar and kind==1: w *= 0.76
				if kind==2: w *= 0.69
				var turn := Basis(Vector3.UP,rng.randf()*TAU)
				var place := Vector3(p.x,y-minf(0.5,h*0.06),p.y)
				poses.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),place))
				bark.append(Color("674936").srgb_to_linear() if kind==0 else Color.WHITE)
				tones.append(tint)
			var reach: float = [2020,980,620][kind] if not near_bar else 1150.0
			var key := "%d_%d"%[kind,index]
			Bank._batch(root,"IslandTrunks"+key,parts[0],poses,bark,reach)
			Bank._batch(root,"IslandCrowns"+key,parts[1],poses,tones,reach)

# Low, wind-shaped stands run along the dry spine of a bar. Farther
# up the valley the wider stands leave meadows between the shoulders.
# Same rows as GROVES, independent of the seed for the landing details.
const WOODS := [
	# Downstream spits and the narrow bar between the two west channels.
	[5394,6824,5432,6731,22,90,18],
	[5552,6709,5558,6629,14,68,16],
	[5555,6622,5653,6505,25,132,20],
	[5568,7030,5716,6930,20,89,16],
	[5797,6883,5871,6806,14,72,14],
	[5965,6773,6010,6757,12,37,11],
	# Inner arcs. Gaps at the ends let the gravel points run out.
	[5880,6411,6008,6338,18,80,16],
	[6006,6345,6130,6252,22,134,21],
	[6204,6377,6289,6293,15,66,15],
	[6315,6353,6416,6313,14,69,14],
	[6084,6599,6210,6475,25,139,18],
	[5806,6746,5932,6664,15,60,11],
	[5832,6615,5998,6493,12,74,11],
	# Spruce extending to the uphill flanks, with breaks across the grade.
	[5190,6600,5480,6250,68,475,28],
	[5330,6465,5540,6314,49,309,25],
	[5530,6318,5830,6274,74,478,25],
	[5650,6135,6090,6010,85,608,30],
	[5810,6307,5985,6169,44,274,22],
	[6040,6127,6428,6080,61,497,24],
	[6300,5940,6704,6148,84,563,31],
	[6446,6170,6775,6360,52,423,26],
	[6040,6838,6240,6717,44,354,25],
	[6184,6809,6456,6477,60,472,29],
	[6420,6605,6689,6505,68,451,27],
	[6530,6940,6920,6670,92,621,32],
	[6058,7090,6500,6771,75,627,32],
	[5740,7138,6075,6932,53,480,27],
	[5528,7330,5908,7210,68,475,32],
	[6800,6038,7082,6237,68,472,29],
	[6916,6836,7225,6559,72,480,28],
	[6110,5740,6550,5910,64,461,27],
	[6490,5770,6800,5995,75,406,26],
	[6700,6360,7050,6423,52,327,24],
	[6250,7230,6760,7040,79,502,26],
]

static func _stones(root: Node3D,field: RefCounted,rng: RandomNumberGenerator) -> void:
	var stone: Mesh = Detail.new().meshes[Detail.STONE]
	(stone.surface_get_material(0) as ShaderMaterial).set_shader_parameter("detail_fade",Vector2(180,245))
	# Broken windrows on the upper bar. Keep bigger stones off the wheel line.
	var pale := Color("dfd3bd").srgb_to_linear()
	var slate := Color("676472").srgb_to_linear()
	for section in 6:
		var poses: Array[Transform3D] = []
		var tones: Array[Color] = []
		for side in [-1,1]:
			for i in 23:
				var x := 5775.0+section*51.0+rng.randf()*51.0
				var z := 6630.0-0.68*(x-5900.0)+float(side)*rng.randf_range(20,64)
				field.sample(x,z)
				var outside: float = field.last_river
				if outside < -3 or outside > 39: continue
				for j in 22:
					var a := x+rng.randf_range(-8,8)
					var b := z-(a-x)*0.68+rng.randf_range(-2.6,2.6)
					var y: float = field.sample(a,b).x
					if field.last_river < -2.8: continue
					var r := rng.randf_range(0.22,0.75)
					if j==0 or field.last_river < 1.2: r *= rng.randf_range(1.3,2.6)
					var rot := Basis(Vector3.UP,rng.randf()*TAU)
					var scale := Vector3(r,r*rng.randf_range(0.5,0.9),r*rng.randf_range(0.61,1.18))
					poses.append(Transform3D(rot.scaled_local(scale),Vector3(a,y,b)))
					tones.append(slate.lerp(pale,rng.randf()).lightened(0.16))
		Bank._batch(root,"Gravel%d"%section,stone,poses,tones,310)
	_cobbles(root,field,stone)

# Exposed stone runs on gravel points. The fine shingle above fades near the
# plane. These wider, half-buried clusters carry the silhouette from the air.
static func _cobbles(root: Node3D, field: RefCounted, stone: Mesh) -> void:
	var mesh: Mesh = stone.duplicate()
	var material: ShaderMaterial = stone.surface_get_material(0).duplicate()
	material.set_shader_parameter("detail_fade",Vector2(610,880))
	mesh.surface_set_material(0,material)
	var rng := RandomNumberGenerator.new()
	var slate := Color("575667").srgb_to_linear()
	var chalk := Color("cfc4ae").srgb_to_linear()
	# Keep batches local. Trace short deposits tangent to the live channel
	# rather than drawing a continuous ring around each bar.
	for iz in 4:
		for ix in 5:
			var tile := ix+5*iz
			rng.seed = 69831+tile
			var poses: Array[Transform3D] = []
			var tones: Array[Color] = []
			var origin := Vector2(5360+ix*240,6150+iz*222)
			for i in 37:
				var p := origin+Vector2(rng.randf()*240,rng.randf()*222)
				field.sample(p.x,p.y)
				var d: float = field.last_river
				if d < -0.8 or d > 22.0: continue
				field.sample(p.x+1,p.y)
				var dx: float = field.last_river-d
				field.sample(p.x,p.y+1)
				var normal := Vector2(dx,field.last_river-d).normalized()
				if normal.is_zero_approx(): continue
				var along := normal.orthogonal()
				var size := rng.randf_range(0.64,1.68)
				var length := rng.randf_range(4,18)
				var tone := rng.randf_range(0.16,0.84)
				for j in rng.randi_range(10,26):
					var t := rng.randf_range(-1,1)
					var q := p+along*(length*t)+normal*(2.8*t*t+rng.randfn()*size*1.7)
					if absf(q.x-5920)<178 and absf(q.y-6630+0.68*(q.x-5900))<25: continue
					var y: float = field.sample(q.x,q.y).x
					if y < -39.8 or field.last_river < -1.7 or field.last_river > 24.0: continue
					var r := size*lerpf(1.0,0.46,absf(t))*rng.randf_range(0.36,1.07)
					var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.36,0.36))
					var axes := Vector3(r,r*rng.randf_range(0.46,0.95),r*rng.randf_range(0.73,1.36))
					poses.append(Transform3D(turn.scaled_local(axes),Vector3(q.x,y-0.07*r,q.y)))
					tones.append(slate.lerp(chalk,clampf(tone+rng.randfn()*0.27,0.0,1.0)))
			Bank._batch(root,"Cobbles%d"%tile,mesh,poses,tones,1190)

static func _mist(root: Node3D,field: RefCounted,rng: RandomNumberGenerator) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = 36
	var origin := Vector3(5900,-30,6600)
	var count := 0
	for point: Vector2 in [Vector2(5600,6460),Vector2(6010,6270),Vector2(6260,6200),
			Vector2(6390,6370),Vector2(6160,6640),Vector2(5760,6870)]:
		for i in 6:
			var p := point+Vector2(rng.randf_range(-72,72),rng.randf_range(-35,35))
			var y: float = field.river_y(p.x,p.y)
			if not is_finite(y): continue
			var at := Vector3(p.x,y+rng.randf_range(1.8,6.8),p.y)-origin
			var axes := Basis(Vector3.RIGHT*rng.randf_range(41,106),Vector3.UP*rng.randf_range(4,9),Vector3.BACK)
			mm.set_instance_transform(count,Transform3D(axes,at))
			mm.set_instance_custom_data(count,Color(rng.randf_range(0.075,0.205),rng.randf(),0,0))
			count += 1
	mm.visible_instance_count = count
	var mist := MultiMeshInstance3D.new()
	mist.name = "RiverMist"
	mist.position = origin
	mist.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sky_mist_wisp.gdshader")
	mat.set_shader_parameter("soft_depth",6.0)
	mist.material_override = mat
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.custom_aabb = AABB(Vector3(-550,-90,-620),Vector3(1320,200,1200))
	mist.visibility_range_end = 2500.0
	root.add_child(mist)
