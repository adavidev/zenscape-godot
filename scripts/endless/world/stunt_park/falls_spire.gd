extends RefCounted
## The stepped divide in the Great Falls. Read the beds upstream to
## downstream. Each new shoulder leaves a little more sky over its turf.
const Falls = preload("res://scripts/endless/world/stunt_park/great_falls.gd")
const Drums = preload("res://scripts/endless/rocks/drums.gd")
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const Margins = preload("res://scripts/endless/world/stunt_park/falls_banks.gd")
const CENTRE := Falls.CENTRE
# Put the Drums' axis on the right bank so the blades share the same
# uphill pitch toward river right. The foot starts below the plunge pool.
const AXIS := 31.0
const BASE := 153.0

# Crest X, Z, absolute elevation, half widths, toe offsets, yaw in degrees.
const BEDS := [
	[13.7,-5.2,266.8,5.3,6.2,-10.0,6.0,19],
	[8.7,-3.6,261.5,3.5,4.4,-7.0,4.0,7],
	[16.6,1.0,251.4,3.6,6.1,-0.8,2.1,22],
	[6.2,7.4,242.5,8.3,6.6,-5.6,2.8,12],
	[3.0,1.8,238.4,3.7,5.7,-3.9,-1.5,21],
	[13.6,10.8,244.9,3.1,4.5,-1.9,5.1,31],
	[15.6,16.2,226.6,4.7,5.8,-2.9,4.6,18],
	[17.6,24.0,194.7,6.0,4.9,-1.5,3.2,16],
	[21.4,8.6,206.0,2.4,4.0,0.8,4.5,-7],
	[4.0,14.0,223.0,7.0,8.2,-3.0,4.0,12],
]
# Broken faces between the ledges, ending in short teeth at the toe.
const SPLINTERS := [
	[10,-15,245,6,8,-3,1,20],[18,-8,236,4,6,-3,1,7],
	[1,-7,232,5,9,-5,1,16],[6,12,236,4,6,-1,1,14],
	[18,12,241,3,6,-0.5,3,28],[10,18,224,5,6,-1,4,12],
	[20,18,217,3,5,1.5,3,22],[4,19,222,6,7,-6,4,24],
	[6,16,227,5.1,5.2,-2.0,8.1,16],
	[8,25,205,8,6,-4,3,17],[24,22,189,3,4,1.5,1,19],
	[13,30,181,6,5,0,2,13],[25,29,172,5,5,4,0,12],
	[-2,19,190,5,6,-1,6,-8],[22,32,168,4,6,1,2,27],
]

static func banks(_field: RefCounted) -> Array:
	return [{"name":"falls/spire","kind":"boulders","pos":Falls.pos(AXIS,BASE,0),
		"mesher":new().get_script(),"drums_turf":true,"reach":55.0,"foot":[]},
		{"name":"falls/walls","kind":"boulders","pos":Falls.pos(AXIS,BASE,0),
		"mesher":new().get_script(),"drums_turf":true,"reach":265.0,"foot":[],
		"beds":Margins.LEDGES,"teeth":Margins.TEETH}]

static func _local(row: Array) -> Array:
	var q := row.duplicate()
	q[0] -= AXIS
	q[2] -= BASE
	return q

# Use the same broken outline, pitched flight solid and chipped edge as
# the Drums. Mesh and collider come from the same triangle list.
static func build(spec: Dictionary) -> Dictionary:
	var stone := Drums.new()
	stone.rng.seed = 91417
	var yaw := -Falls.RIGHT.angle()
	var solid := []
	var faces := []
	for row: Array in spec.get("beds",BEDS):
		var start := stone.verts.size()
		solid.append(stone._bed(_local(row),yaw,Margins.pitch(row) if spec.has("beds") else Vector2.INF))
		faces.append(stone.verts.slice(start))
	for row: Array in spec.get("teeth",SPLINTERS):
		var start := stone.verts.size()
		solid.append(stone._wedge(_local(row),yaw,0.0))
		faces.append(stone.verts.slice(start))
	var indices := PackedInt32Array()
	indices.resize(stone.verts.size())
	for i in indices.size(): indices[i] = i
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = stone.verts
	arrays[Mesh.ARRAY_NORMAL] = stone.normals
	arrays[Mesh.ARRAY_COLOR] = stone.colors
	arrays[Mesh.ARRAY_INDEX] = indices
	Drums.RockShape.bake(arrays)
	return {"spec":spec,"arrays":arrays,"lods":{},"faces":faces,"solid":solid,"tris":[indices.size()/3]}

# Bed number, offsets from the hub along X and Z, height.
const SPRUCE := [
	[0,-1.7,0.6,7.0],[0,0.6,-1.2,8.4],[0,2.4,0.7,4.4],
	[1,-1.4,-0.65,4.2],[2,-0.8,1.7,5.4],[2,1.4,-0.2,7.2],[2,1.65,1.5,3.6],
	[3,-3.1,0.4,7.8],[3,-1.7,-0.4,4.4],[3,0.8,2.1,5.4],
	[3,-3.3,2.0,5.1],[3,-1.1,2.0,6.8],[5,0.5,1.6,3.8],
	[6,-1.2,1.2,7.4],[6,0.5,-0.6,4.2],[6,2.2,0.4,5.8],
	[7,-2.45,1.7,4.9],[7,-1.0,1.6,8.3],[7,1.3,1.2,6.2],[7,2.7,0.1,4.0],
	[8,0.7,0.0,3.7],
]

static func dress(parent: Node3D, _field: RefCounted) -> void:
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var parts: Array = sky.call("_tree_parts",0)
	var foliage: Mesh = parts[1]
	var tint: Color = sky.get("_canopy_tint")
	var rng := RandomNumberGenerator.new()
	rng.seed = 31086
	var poses: Array[Transform3D] = []
	var bark: Array[Color] = []
	var crowns: Array[Color] = []
	for tree: Array in SPRUCE:
		var bed: Array = BEDS[tree[0]]
		var d := Vector2(tree[1],tree[2])
		# The turf rolls under toward its rim. Bury the stem there.
		var y := float(bed[2])+Drums._grade(_local(bed)).dot(d)-0.74
		var at := Falls.pos(bed[0]+d.x,y,bed[1]+d.y)
		var k := float(tree[3])/foliage.get_aabb().end.y
		var w := k*rng.randf_range(0.92,1.24)
		var turn := Basis(Vector3.UP,rng.randf()*TAU)
		poses.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),at))
		bark.append(Color("75584a").srgb_to_linear())
		crowns.append(tint*rng.randf_range(0.82,1.09))
	Bank._batch(parent,"FallsSpireBark",parts[0],poses,bark,1450.0)
	Bank._batch(parent,"FallsSpireCrown",foliage,poses,crowns,1450.0)
