extends RefCounted
## The open bend above the Braids. Stands follow the old flood channels,
## leaving the broad meadow inside the arc open to the river.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const Woods = preload("res://scripts/endless/world/stunt_park/river_woods.gd")
const Detail = preload("res://scripts/endless/bank_details.gd")

# Endpoints, spread, candidates, mature height. Keep the low stands split
# into fingers and the tall trees well back from the water. The final flag
# picks out the four stands along the low passes for detailed crowns.
const STANDS := [
	[6930,6210,7280,6070,72,420,28],
	[6950,6420,7290,6270,58,352,23],
	[6990,6730,7370,6510,62,395,27],
	[7160,6370,7440,6160,31,182,17],
	[7100,5940,7480,6070,61,409,24],
	[7390,6010,7645,6030,25,98,15,true],
	[7300,6600,7740,6260,89,562,32],
	[7595,6295,7870,6160,34,119,17,true],
	[7735,6490,8110,6190,82,455,29],
	[7935,6104,8200,5900,32,212,20],
	[8126,5950,8110,5710,42,172,25,true],
	[8101,5730,8021,5500,26,144,19],
	[8224,5900,8178,5680,13,115,19],
	[8166,5640,8123,5450,13,116,17],
	[8170,5600,7950,5345,54,298,23],
	[8390,5680,8050,5230,85,509,32],
	[8000,5320,7620,5160,57,455,30],
	[7720,5362,7390,5140,32,196,21],
	[7620,5230,7300,4990,91,585,34],
	[7450,5230,7840,4970,106,760,32],
	[7260,5300,7590,5130,60,375,26],
	[7640,5150,8000,5250,68,468,32],
	[7960,5260,8170,5410,42,226,26],
	[7140,5850,7560,5680,87,574,29],
	[7080,5580,7420,5450,49,375,26],
	[7210,5465,7620,5400,36,268,20],
	[7470,5500,7820,5480,35,230,21],
	[7640,5630,7890,5550,43,206,17],
	[7650,5800,7920,5650,36,182,20],
	[7790,5920,7930,5810,17,77,15,true],
	[7610,5960,7850,5930,25,138,16],
]
# Short asymmetric deposits. Start in the channel, walk the bank normal
# to the nearest shore, then follow its curvature in both directions.
# Centre in the channel, direction towards shore, length, width.
const BARS := [
	[7470,6286,1,1,142,7],
	[7520,6232,-1,-1,123,9],
	[7590,6156,0.6,1,105,10],
	[7660,6112,-0.36,-1,143,13],
	[7760,6079,0.32,1,155,10],
	[7890,6002,-0.68,-0.74,116,11],
	[7926,5970,0.76,0.65,180,14],
	[7990,5855,-0.97,-0.4,166,12],
	[7998,5850,0.96,0.34,134,9],
	[8024,5730,1,0,140,9],
	[8004,5640,-0.96,0.3,148,10],
	[7938,5532,0.72,-0.7,129,8],
]

static func build(parent: Node3D, field: RefCounted) -> void:
	var root := Node3D.new()
	root.name = "NahanniValley"
	parent.add_child(root)
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var spruce: Array = sky.call("_tree_parts",0)
	Woods.build(root,field,spruce,sky.get("_canopy_tint"),STANDS,7107)
	var stone: Mesh = Detail.new().meshes[Detail.STONE]
	(stone.surface_get_material(0) as ShaderMaterial).set_shader_parameter("detail_fade",Vector2(370,570))
	for i in BARS.size():
		_gravel(root,field,stone,i)

static func _gravel(root: Node3D, field: RefCounted, stone: Mesh, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5278+index
	var row: Array = BARS[index]
	var centre := Vector2(row[0],row[1])
	var normal := Vector2(row[2],row[3]).normalized()
	var length := int(row[4])
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	var sand := Color("dacab9").srgb_to_linear()
	var shale := Color("655f61").srgb_to_linear()
	for m in length:
		var t := float(m)/length
		var p := centre+normal.orthogonal()*(m-0.5*length)
		for step in 4:
			field.sample(p.x,p.y)
			p -= normal*float(field.last_river)
		var width := float(row[5])*sin(t*PI)*(0.83+0.18*cos(19*t)+0.12*sin(0.48*m))
		if width < 0.8: continue
		for j in ceili(width*1.42):
			var d := rng.randf_range(-1.9,width)
			var q := p+normal*d+normal.orthogonal()*rng.randf()
			var y: float = field.sample(q.x,q.y).x
			if field.last_river < -2.2 or field.last_river > width+1.5: continue
			var r := rng.randf_range(0.33,0.82)
			var tone := shale.lerp(sand,rng.randf_range(0.18,1.0))
			if d < 0.4 or rng.randf() < 0.046:
				r *= rng.randf_range(1.3,2.35)
				tone = tone.lerp(shale,0.45)
			var axes := Vector3(r,r*rng.randf_range(0.52,0.93),r*rng.randf_range(0.71,1.17))
			var turn := Basis(Vector3.UP,rng.randf()*TAU)
			poses.append(Transform3D(turn.scaled_local(axes),Vector3(q.x,y-r*0.08,q.y)))
			colors.append(tone.lightened(0.1))
	Bank._batch(root,"Shingle%d"%index,stone,poses,colors,740)
