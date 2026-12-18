extends RefCounted
## The Drums, in metres east, up from the water, south. The faults cut
## the grassy slope into beds. The flight solid follows the high plane
## of each bed, with the visible sod rolled down over its edges.

const Build = preload("res://scripts/endless/rocks/rock_build.gd")
const Kit = preload("res://scripts/endless/rocks/coast_kit.gd")
const Bank = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const RockShape = preload("res://scripts/endless/rock_shape.gd")
const Sculpt = preload("res://scripts/endless/rocks/drums_sculpt.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const Profile = preload("res://scripts/endless/world/world_profile.gd")
const SEA := -40.0

# Centre X,Z, roof height there, radii X,Z, rake of the foot X,Z, yaw.
const BEDS := [
	[-66,-21,76,23,16,-17,2,-7], [-41,-16,81,15,17,-21,1,8],
	[-73,-4,65,18,16,-17,4,-11], [-48,-1,72,21,14,-20,3,-5],
	[-72,13,58,15,13,-16,6,-8], [-53,14,63,18,13,-14,4,-11],
	[-63,26,54,14,10,-14,6,-4], [-45,19,63,8,10,-10,4,-5],
	[52,-17,50,16,14,-5,3,9], [77,-15,41,21,17,9,3,8],
	[57,0,42,17,15,-7,6,3], [83,1,33,16,14,7,5,-3],
	[61,16,35,13,13,-7,4,5], [80,17,28,14,13,6,4,7],
	[69,26,28,12,10,-5,6,9],
]

# Slumped columns, the lower ledges breaking into the tide. Heights over sea.
const TALUS := [
	[-91,-12,51,12,17,-13,2,-12],[-101,1,37,11,18,-14,0,12],
	[-108,13,28,12,13,-8,4,2],[-118,7,17,12,12,-8,3,-7],
	[-102,26,22,13,12,-9,4,-18],[-97,21,36,11,11,-8,8,-12],
	[-85,24,46,11,12,-16,6,-8],[-79,31,36,12,10,-17,6,2],
	[-74,36,31,8,9,-9,5,9],[-67,35,40,7,9,-12,4,-13],
	[-58,31,49,8,9,-9,4,3],[-52,31,38,7,8,-7,5,-7],
	[-43,26,31,7,11,-7,4,12],[-37,17,54,6,10,-10,3,3],
	[-39,6,38,6,9,-8,3,1],[-35,-10,61,5,9,-9,0,13],
	[-35,-24,31,7,10,-2,0,-2],[-48,-32,46,10,11,-6,-6,-11],
	[-78,-36,32,12,14,-7,-4,16],[-93,-28,20,14,13,-7,-4,-2],
	[-75,42,22,13,10,2,3,-20],[-61,44,16,14,9,2,4,-18],
	[-54,42,10,12,8,4,2,-6],[-89,39,12,10,10,-8,2,5],
	[-119,20,10,11,8,-5,2,4],[-130,13,6,9,11,-3,1,-12],
	[39,-9,32,7,12,0,3,6],[41,5,24,8,12,-2,6,-8],
	[46,17,23,9,12,-2,6,9],[47,33,14,10,8,-4,3,14],
	[58,34,12,10,12,-2,1,-1],[79,31,23,12,11,6,5,9],
	[88,29,21,10,12,8,3,6],[97,26,15,9,12,6,6,-5],
	[90,13,26,11,14,11,6,-11],[102,10,14,12,13,4,6,17],
	[97,-8,20,12,14,9,3,4],[97,-25,12,14,14,5,-4,-7],
	[72,-30,28,13,12,4,-4,5],[67,40,6,11,8,2,2,-1],
	[103,36,6,9,9,4,4,11],[112,18,5,8,10,3,3,12],
]

# The exposed points of one diagonal reef. Leave deep cuts between them.
const TEETH := [
	[-84,150,4,8,5,3,2,-7],[-78,140,2,6,5,3,1,21],
	[-68,128,2,6,5,2,1,9],[-58,115,6,10,7,4,2,30],
	[-50,103,2,6,5,2,0,-19],[-44,90,4,8,6,3,2,6],
	[-35,77,1,5,4,2,1,-16],[-26,62,4,9,6,4,2,28],
	[-19,51,2,5,4,2,1,-4],[-12,40,3,6,5,2,0,8],
]

# Short runs of stone cropping through the turf along the same fractures.
const OUTCROPS := [
	[-51,-19,2.2,6,3,2,1,-12],[-45,-20,1.5,4,2,1,0,-9],
	[-41,-21,0.9,2,2,1,1,-12],
	[-72,7,1.4,4,3,1,0,6],[-67,8,1.8,5,3,2,0,6],[-61,9,1.0,3,2,1,1,8],
	[52,-10,1.0,3,2,1,1,12],[56,-9,1.6,5,3,2,0,13],[61,-7,1.3,4,2,1,0,12],
	[72,16,1.4,4,3,1,0,18],[77,18,0.9,3,2,1,0,17],
]

static func banks(isles: RefCounted, origin: Vector2) -> Array:
	var yaw: float = isles.yaw("coast/drums")
	var across := Vector2.RIGHT.rotated(-yaw)
	var along := Vector2.DOWN.rotated(-yaw)
	var stacks := {"name":"coast/drums_stacks","kind":"boulders","yaw":yaw,
		"pos":Vector3(origin.x,SEA,origin.y),"mesher":new().get_script()}
	if "--drums-sculpt" in LaunchArgs.user_args() and Profile.wanted_id() == "stunt_park":
		stacks["sculpt"] = true
		return [stacks,{"name":"coast/drums_feet","kind":"boulders","yaw":yaw,
			"pos":stacks.pos,"mesher":Sculpt,"bare":true,"foot":[]}]
	var rows := []
	for bed: Array in TALUS:
		var row := bed.duplicate()
		row[2] += SEA
		rows.append(row)
	var feet := Bank.bank(origin,across,along,rows,SEA,452,"coast/drums_feet")
	feet["mesher"] = Kit
	# The templates end at a single point. Keep the flight envelope
	# around the shoulders of each ledge as the section shrinks rapidly
	# over the last two slices. The wheels still meet the exact triangles.
	var args := LaunchArgs.user_args()
	var d := Profile.wanted_id() == "stunt_park" and "--crag-d" in args
	var pieces := Kit.pieces(d and "--drums-cut" in args, d and "--drums-transfer" in args)
	for piece: Dictionary in pieces.values():
		var slices: Array = piece.slices
		slices[-1] = slices[-2]
		slices[-2] = slices[-3]
	feet["pieces"] = pieces
	return [stacks,feet]

# Keep meadow paint on the high sloping caps even at the height of the snowline.
static func turf(ground: ShaderMaterial) -> ShaderMaterial:
	var mat := ground.duplicate() as ShaderMaterial
	mat.set_shader_parameter("summit_mode",0.0)
	mat.set_shader_parameter("alpine_lift",94.0)
	mat.set_shader_parameter("vertex_hue",0.90)
	mat.set_shader_parameter("rock_up",0.70)
	mat.set_shader_parameter("thin_up",0.81)
	mat.set_shader_parameter("sod_mask",true)
	mat.set_shader_parameter("beach",-12.0)
	mat.set_shader_parameter("bloom_amount",0.0)
	mat.set_shader_parameter("velvet",0.78)
	mat.set_shader_parameter("rock_tint",Vector3(0.76,0.78,0.84))
	return mat

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var rng := RandomNumberGenerator.new()

static func build(spec: Dictionary) -> Dictionary:
	if spec.get("sculpt",false): return Sculpt.build(spec)
	var bank := new()
	bank.rng.seed = 6346
	var solid := []
	var faces := []
	for row: Array in BEDS:
		var first := bank.verts.size()
		solid.append(bank._bed(row,spec.yaw))
		faces.append(bank.verts.slice(first))
	for row: Array in TEETH + OUTCROPS:
		var first := bank.verts.size()
		var base := 0.0
		if row in OUTCROPS:
			var q := Vector2(row[0],row[1])
			for bed: Array in BEDS:
				var d := q-Vector2(bed[0],bed[1])
				var local := d.rotated(-deg_to_rad(bed[7]))
				if absf(local.x) < bed[3] and absf(local.y) < bed[4]:
					base = maxf(base,bed[2]+_grade(bed).dot(d))
		solid.append(bank._wedge(row,spec.yaw,base))
		faces.append(bank.verts.slice(first))
	var idx := PackedInt32Array()
	idx.resize(bank.verts.size())
	for i in idx.size(): idx[i] = i
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = bank.verts
	arrays[Mesh.ARRAY_NORMAL] = bank.normals
	arrays[Mesh.ARRAY_COLOR] = bank.colors
	arrays[Mesh.ARRAY_INDEX] = idx
	RockShape.bake(arrays)
	return {"spec":spec,"arrays":arrays,"lods":{},"faces":faces,"solid":solid,"tris":[idx.size()/3]}

# Chipped corners and broad faces with narrow incised cracks. Keep the
# fluting from bottom to top through slight shifts at each horizontal joint.
const CUT := [
	Vector2(1,-0.63),Vector2(1,0.24),Vector2(0.91,0.31),Vector2(1,0.43),
	Vector2(0.95,0.81),Vector2(0.63,1),Vector2(0.04,1),Vector2(-0.04,0.91),
	Vector2(-0.12,1),Vector2(-0.78,0.97),Vector2(-1,0.69),Vector2(-0.98,-0.22),
	Vector2(-1,-0.82),Vector2(-0.66,-1),Vector2(0.26,-0.98),Vector2(0.77,-0.95)
]

static func _grade(row: Array) -> Vector2:
	return Vector2(0.31,-0.49) if row[0] < 0 else Vector2(-0.34,-0.38)

func _bed(row: Array, yaw: float, pitch := Vector2.INF) -> Dictionary:
	var lip := Vector2(row[0],row[1]).rotated(-yaw)
	var size := Vector2(row[3],row[4])
	var foot := Vector2(row[5],row[6]).rotated(-yaw)
	var grade := (_grade(row) if pitch == Vector2.INF else pitch).rotated(-yaw)
	var outline := PackedVector2Array()
	var low := INF
	var high := -INF
	for pt: Vector2 in CUT:
		var d := (pt*size*rng.randf_range(0.89,1.08)).rotated(deg_to_rad(row[7])-yaw)
		outline.append(d)
		low = minf(low,row[2]+grade.dot(d))
		high = maxf(high,row[2]+grade.dot(d))

	const BASE := -8.0
	var y1 := low-2.6
	var count := ceili((y1-BASE)/7.0)+1
	var centres := PackedVector2Array()
	var radii := PackedFloat32Array()
	radii.resize(count*Build.SECTORS)
	var mid := lip+foot*0.5
	var reach := 0.0
	var prev := PackedVector3Array()
	for k in count:
		var t := float(k)/(count-1)
		var y := lerpf(BASE,y1,t)
		var c := lip+foot*(1.0-t)
		centres.append(c)
		var ring := PackedVector2Array()
		var curr := PackedVector3Array()
		var scale := 1.0+0.14*(1.0-t)+rng.randf_range(-0.04,0.04)
		for delta in outline:
			var d := delta if k == count-1 else delta*scale*rng.randf_range(0.91,1.06)
			ring.append(d)
			curr.append(Vector3(c.x+d.x,y,c.y+d.y))
		Build._sectors(ring,radii,k*Build.SECTORS)
		for j in Build.SECTORS:
			reach = maxf(reach,mid.distance_to(c)+radii[k*Build.SECTORS+j])
		if k > 0: _join(prev,curr)
		prev = curr
	var roof := prev.duplicate()
	var hub := Vector3(lip.x,row[2],lip.y)
	# The inner turf follows the pitch. Sink the perimeter below the next
	# bed's grass so overlaps become low folds instead of straight steps.
	var crown := roof.duplicate()
	for j in roof.size():
		roof[j].y = hub.y+grade.dot(outline[j])
		crown[j] = hub.lerp(roof[j],rng.randf_range(0.54,0.78))
		crown[j].y -= rng.randf_range(0.0,0.5)
		roof[j].y -= rng.randf_range(0.8,2.3)
	_join(prev,roof)
	const SOD := Color(0.79,0.92,0.19,1.0)
	for j in roof.size():
		var n := (j+1)%roof.size()
		_tri(hub,crown[j],crown[n],SOD)
		_tri(crown[j],roof[j],roof[n],SOD)
		_tri(crown[j],roof[n],crown[n],SOD)
	return {"c":centres,"r":radii,"y0":BASE,"dy":(y1-BASE)/(count-1),
		"rings":count,"top":high,"mid":mid,"reach":reach,"size":minf(size.x,size.y),
		"base":BASE,"pitch":Vector3(grade.x,hub.y-y1-grade.dot(lip),grade.y)}

const STONE := Color(0.31,0.32,0.34,0.0)

# Long drowned bevel on the right, short steep fracture to the left.
# The last ring narrows to a chisel edge displaced from the foot.
func _wedge(row: Array, yaw: float, base: float) -> Dictionary:
	var peak := Vector2(row[0],row[1]).rotated(-yaw)
	var foot := Vector2(row[5],row[6]).rotated(-yaw)
	var size := Vector2(row[3],row[4])
	var angle := deg_to_rad(row[7])-yaw
	var bottom := base-4.0
	var top: float = base+row[2]
	const CUTS := [
		Vector2(1,-0.32),Vector2(0.85,0.62),Vector2(0.28,1),
		Vector2(-0.2,0.81),Vector2(-0.47,0.93),Vector2(-0.92,0.25),
		Vector2(-0.74,-0.6),Vector2(-0.35,-0.96),Vector2(0.63,-0.8)]
	var centres := PackedVector2Array()
	var radii := PackedFloat32Array()
	const RINGS := 5
	radii.resize(RINGS*Build.SECTORS)
	var prev := PackedVector3Array()
	var mid := peak+foot*0.5
	var reach := 0.0
	for k in RINGS:
		var t := float(k)/(RINGS-1)
		var c := peak+foot*(1.0-t)
		centres.append(c)
		var ring := PackedVector2Array()
		var curr := PackedVector3Array()
		var scale := Vector2(1.16,1.12).lerp(Vector2(0.19,0.32),t*t)
		for point: Vector2 in CUTS:
			var d := (point*size*scale*rng.randf_range(0.69,1.21)).rotated(angle)
			ring.append(d)
			reach = maxf(reach,mid.distance_to(c)+d.length())
			curr.append(Vector3(c.x+d.x,lerpf(bottom,top,t),c.y+d.y))
		Build._sectors(ring,radii,k*Build.SECTORS)
		if k > 0: _join(prev,curr)
		prev = curr
	for j in prev.size():
		_tri(Vector3(peak.x,top,peak.y),prev[j],prev[(j+1)%prev.size()],STONE)
	return {"c":centres,"r":radii,"y0":bottom,"dy":(top-bottom)/(RINGS-1),
		"rings":RINGS,"top":top,"mid":mid,"reach":reach,"size":minf(size.x,size.y),"base":bottom}

func _join(a: PackedVector3Array, b: PackedVector3Array) -> void:
	for i in a.size():
		var j := (i+1)%a.size()
		_tri(a[i],a[j],b[i],STONE)
		_tri(b[i],a[j],b[j],STONE)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	for v: Vector3 in [a,b,c]:
		verts.append(v)
		normals.append(n)
		colors.append(color)
