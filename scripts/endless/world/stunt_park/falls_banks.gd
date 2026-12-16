extends RefCounted
## Stepped limestone enclosing the two chutes, in the spire's frame.
const F = preload("res://scripts/endless/world/stunt_park/great_falls.gd")
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")

# Local x, downstream, absolute crest, radii, toe shift and strike.
const LEDGES := [
	[-79,-4,233,18,19,4,9,12],[-97,10,249,20,24,6,5,-7],
	[-115,21,258,20,22,-1,10,6],[-88,26,231,15,13,8,10,-9],
	[-107,49,246,19,17,8,8,13],[-86,54,211,12,17,5,5,9],
	[-104,81,226,17,21,5,10,14],[-88,93,194,13,19,6,2,-4],
	[-107,114,201,16,23,1,4,16],[-93,128,177,14,16,2,2,-10],
	[78,-3,232,19,15,-3,9,-12],[99,-2,245,20,24,-4,7,7],
	[122,4,253,21,23,-6,11,14],[84,21,217,17,17,-7,6,-10],
	[105,32,235,19,21,-9,4,6],[91,52,207,17,20,-7,10,-14],
	[118,60,246,25,30,-6,11,-8],[92,84,197,16,21,-4,8,-5],
	[110,95,224,29,28,-3,10,13],[115,131,203,28,23,-9,7,2],
	[100,124,181,13,18,-8,6,-15],
]
const TEETH := [
	[-68,10,229,8,14,5,9,9],[-77,29,214,9,12,6,10,-5],
	[-69,43,189,8,13,6,10,7],[-82,63,207,8,18,3,9,16],
	[-73,86,177,7,18,6,1,10],[-69,98,165,8,12,5,2,-8],
	[65,7,227,8,12,-3,7,6],[70,24,212,7,15,-4,7,5],
	[73,42,189,11,13,-4,7,-11],[70,61,179,6,11,-5,7,5],
	[82,80,198,8,16,-6,3,3],[82,107,171,9,16,-2,4,6],
]

static func pitch(bed: Array) -> Vector2:
	return Vector2(signf(bed[0])*0.18,-0.12+0.07*sin(bed[1]))

static func dress(parent: Node3D, field: RefCounted) -> void:
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var parts: Array = sky.call("_tree_parts",0)
	var foliage: Mesh = parts[1]
	var tint: Color = sky.get("_canopy_tint")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7135
	var trees: Array[Vector4] = []
	for bed: Array in LEDGES:
		for j in rng.randi_range(6,13):
			var d := Vector2(rng.randf_range(-0.60,0.60)*bed[3],rng.randf_range(-0.51,0.51)*bed[4])
			var y := float(bed[2])+pitch(bed).dot(d)-0.78
			trees.append(Vector4(bed[0]+d.x,y,bed[1]+d.y,rng.randf_range(5.0,13.5)))
	# The skyline behind the lip and loose groups at the water's edge.
	for side in [-1,1]:
		for i in 58:
			var x: float = rng.randf_range(82.0,113.0)*side
			var z := rng.randf_range(-166.0,-28.0)
			var at := F.pos(x,0,z)
			var h: float = field.height(at.x,at.z)
			if h<232 or h>262: continue
			trees.append(Vector4(x,h-0.55,z,rng.randf_range(6.0,14.0)))
	for q: Vector3 in [Vector3(-70,145,15),Vector3(-75,156,23),Vector3(-69,164,10),
			Vector3(-69,175,19),Vector3(-72,181,9),Vector3(-80,197,17),
			Vector3(90,144,9),Vector3(96,150,15),Vector3(99,153,11)]:
		var p := F.pos(q.x,0,q.y)
		trees.append(Vector4(q.x,field.height(p.x,p.z)-0.55,q.y,q.z))
	var poses: Array[Transform3D] = []
	var bark: Array[Color] = []
	var crowns: Array[Color] = []
	for v in trees:
		var k := v.w/foliage.get_aabb().end.y
		var w := k*rng.randf_range(1.22,1.67)
		var turn := Basis(Vector3.UP,rng.randf()*TAU)
		poses.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),F.pos(v.x,v.y,v.z)))
		bark.append(Color("795b48").srgb_to_linear())
		crowns.append(tint*rng.randf_range(0.66,0.98))
	Bank._batch(parent,"FallsBankBark",parts[0],poses,bark,1350.0)
	Bank._batch(parent,"FallsBankCrown",foliage,poses,crowns,1350.0)
	_outwash(parent,field,rng)

# A broken line of river-worn stones follows the outside of the meadow.
static func _outwash(parent: Node3D, field: RefCounted, rng: RandomNumberGenerator) -> void:
	const Detail = preload("res://scripts/endless/bank_details.gd")
	var stone: Mesh = Detail.new().meshes[Detail.STONE]
	(stone.surface_get_material(0) as ShaderMaterial).set_shader_parameter("detail_fade",Vector2(120,165))
	var poses: Array[Transform3D] = []
	var tones: Array[Color] = []
	for row: Vector3 in [Vector3(-67,171,3.6),Vector3(-61,179,2.2),Vector3(-67,185,3.1),
			Vector3(-65,196,1.8),Vector3(-60,203,2.6),Vector3(-58,208,1.4),
			Vector3(-59,214,0.8),Vector3(-53,228,2.5),Vector3(-49,246,2.9)]:
		for j in 12:
			var radius := row.z if j==0 else row.z*rng.randf_range(0.06,0.50)
			var p := F.pos(row.x,0,row.y)
			if j!=0:
				p += F.pos(rng.randf_range(-1.0,1.0)*row.z,0,rng.randf_range(-2.1,2.1)*row.z)-F.pos(0,0,0)
			p.y = field.height(p.x,p.z)
			var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.38,0.38))
			var axes := Vector3(radius,radius*0.74,radius*1.25)
			poses.append(Transform3D(turn.scaled_local(axes),p))
			tones.append(Color("4e4e54").lerp(Color("83796e"),rng.randf()).srgb_to_linear())
	Bank._batch(parent,"FallsOutwash",stone,poses,tones,185.0)
