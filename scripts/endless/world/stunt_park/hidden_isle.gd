extends RefCounted
## Hidden Lake's spruce island, seen from the high south meadow.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const Detail = preload("res://scripts/endless/bank_details.gd")
const CENTRE := Vector2(9930,4350)
const RADII := Vector2(72,53)
const WATER := 460.0

# East, south, height. Two tall groups divided by an opening facing the
# outlet, then a few younger trees descending the east shoulder.
const SPRUCE := [
	Vector3(-53,-8,12),Vector3(-47,4,18),Vector3(-42,-9,27),
	Vector3(-37,11,15),Vector3(-29,-14,21),Vector3(-25,1,31),
	Vector3(-20,12,16),Vector3(-18,-23,13),Vector3(-10,6,26),
	Vector3(-7,-10,35),Vector3(-4,17,12),Vector3(1,-23,20),
	Vector3(3,0,23),Vector3(10,-12,26),Vector3(12,13,17),
	Vector3(17,2,36),Vector3(19,-22,12),Vector3(24,16,24),
	Vector3(25,-10,29),Vector3(31,5,18),Vector3(36,-15,15),
	Vector3(40,-3,25),Vector3(42,11,10),Vector3(51,-8,14),
	Vector3(-34,-24,12),Vector3(-43,21,10),
]

static func build(parent: Node3D, field: RefCounted, ground: ShaderMaterial) -> void:
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var parts: Array = sky.call("_tree_parts",0)
	var pine: Mesh = parts[1]
	var tint: Color = sky.get("_canopy_tint")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4350
	var trees: Array[Transform3D] = []
	var bark: Array[Color] = []
	var mirror := PackedVector4Array()
	var crowns: Array[Color] = []
	for row: Vector3 in SPRUCE:
		var p := CENTRE+Vector2(row.x,row.y)
		var y: float = field.height(p.x,p.y)
		if y < WATER+0.7: continue
		mirror.append(Vector4(p.x,p.y,y-WATER-0.6,row.z))
		var k := row.z/pine.get_aabb().end.y
		var w := k*rng.randf_range(1.47,1.97)
		var turn := Basis(Vector3.UP,rng.randf()*TAU)
		trees.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),Vector3(p.x,y-0.6,p.y)))
		bark.append(Color("684e39").srgb_to_linear())
		var cool := Color(0.60,0.78,0.82).lerp(Color(1.04,1.02,0.77),rng.randf())
		crowns.append(tint*cool*rng.randf_range(0.71,1.04))
	Bank._batch(parent,"HiddenIsleBark",parts[0],trees,bark,2300.0)
	Bank._batch(parent,"HiddenIsleCrown",pine,trees,crowns,2300.0)
	if ground != null:
		ground.set_shader_parameter("hidden_count",mirror.size())
		mirror.resize(26)
		ground.set_shader_parameter("hidden_spruce",mirror)
	_shore(parent,field,rng)

# Follow the actual waterline, leaving grassy coves between the outcrops.
static func _shore(parent: Node3D, field: RefCounted, rng: RandomNumberGenerator) -> void:
	var stone: Mesh = Detail.new().meshes[Detail.STONE]
	(stone.surface_get_material(0) as ShaderMaterial).set_shader_parameter("detail_fade",Vector2(960,1220))
	var rocks: Array[Transform3D] = []
	var tones: Array[Color] = []
	# Bearing from east, number of stones, largest radius.
	for group: Vector3 in [Vector3(4,6,3.1),Vector3(31,5,2.6),Vector3(55,9,4.1),
			Vector3(96,4,2.4),Vector3(123,7,3.2),Vector3(154,10,4.5),
			Vector3(202,5,2.6),Vector3(243,7,3.3),Vector3(313,6,3.9)]:
		var angle := deg_to_rad(group.x)
		for j in int(group.y):
			var r := group.z*rng.randf_range(0.36,1.0)
			var ray := Vector2.from_angle(angle)*RADII
			var inside := 0.77
			var outside := 1.23
			for step in 5:
				var mid := 0.5*(inside+outside)
				var q := CENTRE+mid*ray
				if field.height(q.x,q.y)>WATER: inside = mid
				else: outside = mid
			var p := CENTRE+inside*ray-ray.normalized()*r*rng.randf_range(-0.12,0.52)
			var y: float = field.height(p.x,p.y)
			var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-0.5,0.5))
			var axes := Vector3(r,r*rng.randf_range(0.48,0.95),r*1.18)
			rocks.append(Transform3D(turn.scaled_local(axes),Vector3(p.x,y,p.y)))
			tones.append(Color("504f50").lerp(Color("98846a"),rng.randf()).srgb_to_linear())
			angle += r*rng.randf_range(1.13,1.69)/ray.length()
	Bank._batch(parent,"HiddenIsleShore",stone,rocks,tones,1250.0)
