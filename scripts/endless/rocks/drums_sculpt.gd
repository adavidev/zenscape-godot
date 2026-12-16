extends RefCounted
## Local metres from the centre of the gap. Each group owns both its
## visible planes and the matching collision sections.

const Build = preload("res://scripts/endless/rocks/rock_build.gd")
const RockShape = preload("res://scripts/endless/rock_shape.gd")
const SOD := Color(0.79,0.92,0.19,1.0)
const STONE := Color(0.31,0.32,0.34,0.0)

# X, Z, height above sea at the lip, radii, rake of the foot, yaw, X/Z pitch.
# The left pinnacle projects over the sound. Successive grassy benches
# break short of its edge, exposing the narrow spine to the morning sun.
const CRESTS := [
	[-46,-17,88,20,17,-18,3,-6,0.29,-0.30],
	[-75,-13,78,20,19,-17,3,6,0.28,-0.31],
	[-60,1,79,23,13,-22,6,-7,0.25,-0.27],
	[-82,8,69,15,12,-16,6,-13,0.31,-0.30],
	[-50,10,76,17,11,-14,2,-11,0.18,-0.38],
	[-68,20,67,16,12,-18,3,-11,0.38,-0.37],
	[-49,23,68,10,9,-14,3,-5,0.15,-0.29],
	# Opposite dip on the eastern stack. Leave sky between the horns.
	[50,-14,56,14,17,-11,5,-7,-0.34,-0.28],
	[74,-11,47,19,17,-12,4,6,-0.33,-0.29],
	[57,2,48,15,12,-11,5,9,-0.21,-0.40],
	[81,5,39,13,12,3,6,5,-0.33,-0.23],
	[66,15,40,16,11,-9,4,14,-0.41,-0.21],
	[77,24,31,10,8,-8,4,4,-0.18,-0.35],
]

# Splinters crossing the sod. Their bases are buried in the pitched beds.
const CHIPS := [
	[-52,-20,88,5,3,1,0,-11,0.55,-0.27],
	[-44,-21,91,6,3,1,0,-5,0.48,-0.17],
	[-36,-19,92,3,2,0,1,7,0.11,-0.25],
	[-71,16,67,4,2,1,0,-14,0.29,-0.43],
	[47,-12,58,3,2,1,0,20,-0.22,-0.28],
	[53,-11,55,2,2,1,1,9,-0.42,-0.34],
	[76,20,36,3,2,0,0,9,-0.29,-0.42],
]

# Long buttresses skip a ledge or two, then fractured aprons slump into
# the water. Each slope has its own pitch independent of the turf above.
const APRON := [
	[-34,-12,76,7,15,-13,5,8,0.35,-0.2],
	[-38,6,62,6,10,-8,8,-9,0.13,-0.43],
	[-43,20,49,7,8,-9,4,5,0.27,-0.37],
	[-53,31,42,6,8,-12,6,-13,0.24,-0.34],
	[-64,32,27,8,8,-11,6,-5,0.17,-0.33],
	[-75,30,53,11,10,-14,4,5,0.24,-0.53],
	[-91,16,59,10,16,-17,4,-9,0.37,-0.38],
	[-98,-8,52,10,17,-18,7,2,0.36,-0.27],
	[-87,-27,49,12,13,-15,-5,-10,0.35,0.22],
	[-57,-34,35,21,10,-13,-8,-5,0.25,0.29],
	[-104,9,36,11,15,-14,6,-9,0.47,-0.37],
	[-110,21,22,10,15,-15,4,-11,0.32,-0.36],
	[-122,8,13,10,11,-11,5,-9,0.31,-0.27],
	[-97,31,25,9,12,-15,3,-8,0.29,-0.57],
	[-84,39,22,10,8,-12,5,11,0.13,-0.52],
	[-72,44,14,11,6,6,2,16,-0.48,-0.38],
	[-57,43,10,8,5,7,4,19,-0.36,-0.43],
	[-50,41,5,6,5,4,3,-12,-0.23,-0.17],
	[-90,51,7,6,6,-5,6,6,0.23,-0.28],
	[39,-8,43,7,12,-8,3,3,-0.25,-0.17],
	[43,9,32,8,11,-10,4,6,-0.16,-0.38],
	[52,21,27,10,10,-9,7,10,-0.25,-0.21],
	[45,33,12,8,8,-9,4,12,-0.28,-0.32],
	[61,30,20,7,10,-7,5,4,-0.26,-0.27],
	[74,33,16,10,7,-7,4,5,-0.22,-0.29],
	[91,25,25,9,11,6,5,8,-0.26,-0.23],
	[97,9,31,8,13,7,5,-4,-0.34,-0.28],
	[95,-13,26,9,13,7,3,2,-0.36,-0.09],
	[73,-29,20,15,8,-6,-5,-7,-0.22,0.25],
	[45,-26,28,10,10,-7,-7,11,-0.24,0.27],
	[106,22,13,8,9,6,3,15,-0.34,-0.38],
	[84,38,9,9,6,4,4,10,-0.24,-0.39],
	[48,44,6,6,5,-4,3,7,-0.28,-0.31],
]

# The pointed foreground reef. Keep the gap open on its eastern side.
const REEF := [
	[-87,150,4,8,6,4,2,-7,-0.36,-0.13],
	[-78,140,3,6,5,3,1,21,-0.23,-0.22],
	[-68,128,3,7,5,3,1,9,-0.20,-0.24],
	[-58,115,6,10,6,5,2,30,-0.38,-0.27],
	[-50,103,2,5,4,-1,0,-19,-0.23,-0.29],
	[-44,90,5,9,8,3,2,6,-0.26,-0.27],
	[-35,77,2,5,4,3,1,-16,-0.23,-0.17],
	[-26,62,3,8,6,4,2,28,-0.36,-0.18],
	[-19,51,2,5,4,2,1,-4,-0.23,-0.28],
	[-12,40,4,5,5,2,0,8,-0.30,-0.16],
]

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var far := PackedInt32Array()
var faces := []
var solids := []
var rng := RandomNumberGenerator.new()

static func build(spec: Dictionary) -> Dictionary:
	var bank := new()
	bank.rng.seed = 7046
	if spec.get("bare",false):
		for bed: Array in APRON: bank._slab(bed,spec.yaw,4)
	else:
		for bed: Array in CRESTS: bank._slab(bed,spec.yaw,6,true)
		for bed: Array in REEF: bank._slab(bed,spec.yaw,3)
		for bed: Array in CHIPS: bank._slab(bed,spec.yaw,2,false,bed[2]-7.0)
	var idx := PackedInt32Array()
	idx.resize(bank.vertices.size())
	for i in idx.size(): idx[i] = i
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = bank.vertices
	arrays[Mesh.ARRAY_NORMAL] = bank.normals
	arrays[Mesh.ARRAY_COLOR] = bank.colors
	arrays[Mesh.ARRAY_INDEX] = idx
	RockShape.bake(arrays)
	return {"spec":spec,"arrays":arrays,"lods":{0.58:bank.far},"faces":bank.faces,
		"solid":bank.solids,"tris":[idx.size()/3,bank.far.size()/3]}

func _tri(a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for v: Vector3 in [a,b,c]:
		vertices.append(v)
		normals.append(normal)
		colors.append(colour)

# Two broad flanks, chipped corners, and a joint on the seaward face.
# The joint opens over part of the height and closes up again at the lip.
const OUTLINE := [
	Vector2(1,-0.62),Vector2(0.96,0.48),Vector2(0.72,0.88),
	Vector2(0.12,1),Vector2(0,1),Vector2(-0.10,1),
	Vector2(-0.73,0.93),Vector2(-1,0.62),Vector2(-0.96,-0.48),
	Vector2(-0.69,-0.90),Vector2(0.22,-1),Vector2(0.83,-0.9)
]

func _slab(row: Array, yaw: float, steps: int, sod := false, bottom := -7.0) -> void:
	var start := vertices.size()
	var lip := Vector2(row[0],row[1]).rotated(-yaw)
	var size := Vector2(row[3],row[4])
	var rake := Vector2(row[5],row[6]).rotated(-yaw)
	var slope := Vector2(row[8],row[9]).rotated(-yaw)
	var angle := deg_to_rad(row[7])-yaw
	var height := float(row[2])
	var pointed := steps <= 3
	var seam := rng.randf_range(-0.36,0.36)
	var depth := rng.randf_range(0.15,0.41)
	var apex := rng.randf_range(0.24,0.8)
	var plan := PackedVector2Array()
	var shoulder := height
	var top := height
	for i in OUTLINE.size():
		var q: Vector2 = OUTLINE[i]
		if i in [3,4,5]:
			q.x += seam
		else:
			q *= rng.randf_range(0.91,1.06)
		plan.append(q)
		var off := (q*size).rotated(angle)
		shoulder = minf(shoulder,height+slope.dot(off))
		top = maxf(top,height+slope.dot(off))
	shoulder -= minf(1.4,0.1*(height-bottom))
	var centres := PackedVector2Array()
	var radii := PackedFloat32Array()
	radii.resize(steps*Build.SECTORS)
	var mid := lip+rake*0.5
	var reach := 0.0
	var previous := PackedVector3Array()
	var toe_scale := 1.75 if pointed else rng.randf_range(1.09,1.24)
	# Taper the surf rocks to narrow, sloping tips. Keep the last vertical
	# strip shallow so the pitched cap meets the flanks close to the apex.
	var crown_scale := lerpf(0.10,0.28,apex) if pointed else 1.0
	if pointed:
		shoulder = lerpf(height,shoulder,crown_scale)
		top = lerpf(height,top,crown_scale)
	var rim := PackedVector3Array()
	for k in steps:
		var t := float(k)/(steps-1)
		var centre := lip+rake*(1.0-t)
		centres.append(centre)
		var ring := PackedVector2Array()
		var band := PackedVector3Array()
		var scale := lerpf(toe_scale,crown_scale,t)
		if pointed and k == 1 and steps == 3:
			scale *= 1.0 + seam * 0.6
		for j in plan.size():
			var p := plan[j]
			if j == 4:
				p.y -= depth*maxf(0.06,1.0-absf(t-apex)*1.65)
			if j in [3,4,5]: p.x += (t-0.5)*seam*0.52
			# Broad faces stay planar. Small bites follow the corners only.
			if k > 0 and k < steps-1 and j in [2,7,9,11]:
				p *= rng.randf_range(0.82,1.03)
			var off := (p*size*scale).rotated(angle)
			ring.append(off)
			var coord := centre+off
			reach = maxf(reach,coord.distance_to(mid))
			band.append(Vector3(coord.x,lerpf(bottom,shoulder,t),coord.y))
			if k == steps-1:
				var y := height+slope.dot(off)
				rim.append(Vector3(coord.x,y,coord.y))
				top = maxf(y,top)
		Build._sectors(ring,radii,k*Build.SECTORS)
		if k > 0: _strip(previous,band)
		previous = band
	_strip(previous,rim)
	var hub := Vector3(lip.x,height,lip.y)
	for j in rim.size():
		var a := rim[j]
		var b := rim[(j+1)%rim.size()]
		var idx := vertices.size()
		if sod:
			var u := hub.lerp(a,0.84)
			var v := hub.lerp(b,0.84)
			u.y += 0.26
			v.y += 0.26
			_tri(hub,u,v,SOD)
			_tri(u,a,b,SOD)
			_tri(u,b,v,SOD)
			far.append_array(PackedInt32Array([idx,idx+4,idx+5]))
		else:
			_tri(hub,a,b,STONE)
			far.append_array(PackedInt32Array([idx,idx+1,idx+2]))
	faces.append(vertices.slice(start))
	solids.append({"c":centres,"r":radii,"rings":steps,"y0":bottom,"dy":(shoulder-bottom)/(steps-1),
		"top":top,"mid":mid,"reach":reach,"size":minf(size.x,size.y),"base":bottom,
		"pitch":Vector3(slope.x,height-shoulder-slope.dot(lip),slope.y)})
	# Strip vertices are split by face. Link the far mesh directly to
	# the same roof and foot corners, keeping one joint on tall slabs.
	var stride := rim.size()*6
	for j in rim.size():
		var lo := start+j*6
		for k: int in ([steps/2,steps] if sod else [steps]):
			var hi := start+(k-1)*stride+j*6
			far.append_array(PackedInt32Array([lo,lo+1,hi+2,hi+2,lo+1,hi+5]))
			lo = hi+stride

func _strip(a: PackedVector3Array, b: PackedVector3Array) -> void:
	for i in a.size():
		var j := (i+1)%a.size()
		_tri(a[i],a[j],b[i],STONE)
		_tri(b[i],a[j],b[j],STONE)
