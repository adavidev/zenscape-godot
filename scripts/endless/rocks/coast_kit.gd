extends RefCounted
## Blender templates (art/blender/coast/rock_kit.py). Assemble in the rock
## worker so each whole bank is one surface with the shared stone shader.
const LaunchArgs = preload("res://scripts/launch_args.gd")
const WorldProfile = preload("res://scripts/endless/world/world_profile.gd")
const Build = preload("res://scripts/endless/rocks/rock_build.gd")
const Field = preload("res://scripts/endless/land_field.gd")
const RockShape = preload("res://scripts/endless/rock_shape.gd")
const BANK = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const CRAGS = ["Rake", "Cleft", "Ledge"]
const TALUS = ["ScreeWedge", "ScreeShard", "Scree", "ScreeWedge", "ScreeShard"]
const PIECES = ["Fin", "Bed", "Spur", "Bed"]

## Low broken toes and skerries against the two headlands. Leave a gap
## beneath the approach to the terrace and the entire channel centre.
static func shore(isles: RefCounted, origin: Vector2, terraces: bool) -> Dictionary:
	var across: Vector2 = isles.world("coast/sound",1.0,0.0)-origin
	var along: Vector2 = isles.world("coast/sound",0.0,-1.0)-origin
	var rows := [
		[-16,75,-31,5,8,2,-2,-31],[-11,68,-37,4,4,1,0,13],
		[-18,121,-23,6,6,3,-6,24],[-14,111,-33,4,5,2,-3,-17],
		[-9,106,-37,3,4,1,-1,8],[-17,195,-29,5,10,1,-4,8],
		[22,229,-25,6,8,-3,-5,13],[18,222,-32,4,6,-1,-3,-25],
		[38,213,-22,7,10,-5,-5,26],[32,202,-31,6,7,-4,-2,4],
		[27,194,-36,4,4,-2,-3,20],[43,205,-34,4,5,3,-3,5],
		[77,169,-22,9,7,4,-6,-18],[86,163,-31,7,6,4,-4,26],
		[91,155,-37,4,6,3,-4,14],[110,176,-26,7,10,2,-7,-5],
		[118,168,-33,6,7,2,-4,11],[130,193,-15,10,9,6,-7,18],
		[139,187,-26,7,8,6,-5,27],[141,175,-34,5,6,3,-3,-24],
		[151,223,-26,8,8,7,-6,-13],[165,218,-36,6,4,3,-1,2]
	]
	if terraces:
		# Follow the terrace edges below the landing line. Lean the
		# outer toes seaward into the low reef, clear of the channel.
		rows.append_array([
			[35,212,5,5,10,-4,-7,24],[39,201,-9,5,6,-7,-6,31],
			[46,194,8,4,8,-7,-12,-28],[49,186,5,7,5,-6,-10,21],
			[59,184,7,6,4,-2,-12,30],[68,179,-11,4,6,-1,-6,-15],
			[79,187,3,5,4,4,-9,-27],[93,183,-4,8,5,6,-8,18],
			[103,183,-11,5,4,9,-8,-13],[115,191,0,6,8,6,-9,26],
			[122,207,-8,4,10,8,-4,17],[125,220,3,7,6,7,-4,-22],
			# Low shards tucked into the reef, with gaps for the turf above.
			[74,172,-26,5,4,-8,-8,-6],[87,168,-31,4,6,3,-8,28],
			[103,164,-29,7,4,5,-9,24],[112,160,-35,4,3,6,-5,-10],
			[116,174,-24,4,6,8,-6,19],[125,168,-36,4,3,3,-6,-12],
			[54,182,4,3,5,-4,-10,14],[63,184,5,3,4,-2,-9,-13],
			[48,173,-32,6,3,-3,-2,24],[42,166,-37,3,2,-2,-1,37],
			[117,151,-37,5,3,3,-4,21],[101,155,-35,3,5,2,-4,-32]
		])
	return BANK.bank(origin,across,along,rows,-40.0,618,"coast/sound_skerries")

## Keep the original placements and lean. The template supplies its own
## contour and split normals between the buried foot and upper lip.
static func _fit(p: Dictionary) -> Transform3D:
	var foot: Array = p.profile.front()
	var lip: Array = p.profile.back()
	var height := float(lip[0])-float(foot[0])+float(p.dome)
	var turn := Basis(Vector3.UP,-float(p.yaw))
	var radii: Array = p.profile[1]
	var axes := Basis(turn.x*float(radii[1]),
		Vector3(float(lip[3])-float(foot[3]),height,float(lip[4])-float(foot[4])),
		turn.z*float(radii[2]))
	return Transform3D(axes,p.at+Vector3(foot[3],foot[0],foot[4]))

## Use the same transform on horizontal sections of the actual mesh.
static func _solid(xf: Transform3D, slices: Array) -> Dictionary:
	var centres := PackedVector2Array()
	var rad := PackedFloat32Array()
	rad.resize(slices.size()*Build.SECTORS)
	var mid := Vector2.ZERO
	for k in slices.size():
		var row: Array = slices[k]
		var y := float(k)/(slices.size()-1)
		var ring := PackedVector2Array()
		var centre := Vector2.ZERO
		for j in range(0,row.size(),2):
			var q := xf*Vector3(row[j],y,row[j+1])
			ring.append(Vector2(q.x,q.z))
			centre += ring[-1]
		centre /= ring.size()
		centres.append(centre)
		mid += centre
		for j in ring.size(): ring[j] -= centre
		Build._sectors(ring,rad,k*Build.SECTORS)
	mid /= slices.size()
	var reach := 0.0
	for k in slices.size():
		for i in Build.SECTORS:
			reach = maxf(reach,centres[k].distance_to(mid)+rad[k*Build.SECTORS+i])
	return {"c":centres,"r":rad,"y0":xf.origin.y,"dy":xf.basis.y.y/(slices.size()-1),
		"rings":slices.size(),"top":xf.origin.y+xf.basis.y.y,"mid":mid,"reach":reach,
		"size":minf(xf.basis.x.length(),xf.basis.z.length()),"base":xf.origin.y}

static func _crag_kit() -> bool:
	var args := LaunchArgs.user_args()
	return ("--crag-a" in args or "--crag-c" in args or "--crag-d" in args) and WorldProfile.wanted_id() == "stunt_park"

static func pieces(cut := false, transfer := false) -> Dictionary:
	var path := "res://assets/models/coast_rocks.json"
	if _crag_kit():
		cut = cut or "--crag-cut" in LaunchArgs.user_args()
		if cut and transfer: path = "res://assets/models/crag_coast_lite.json"
		elif cut: path = "res://assets/models/crag_coast_cut.json"
		elif transfer: path = "res://assets/models/crag_coast_transfer.json"
		else: path = "res://assets/models/crag_coast.json"
	elif "--rock-light-b" in LaunchArgs.user_args(): path = "res://assets/models/fault_coast.json"
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func crag_pieces() -> Dictionary:
	var path := "res://assets/models/meadow_crags.json"
	if _crag_kit():
		path = "res://assets/models/crag_meadow_cut.json" if "--crag-cut" in LaunchArgs.user_args() else "res://assets/models/crag_meadow.json"
	elif "--rock-light-b" in LaunchArgs.user_args(): path = "res://assets/models/fault_crags.json"
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func build(spec: Dictionary) -> Dictionary:
	var kit: Dictionary = spec.pieces
	spec.erase("pieces")
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var far := PackedInt32Array()
	var variants := CRAGS if kit.has("Rake") else PIECES
	var colors := PackedColorArray()
	var baked: bool = kit[variants[0]].has("ao")
	var faces := []
	var solid := []
	for p: Dictionary in spec.pillars:
		var xf := _fit(p)
		var key: String = variants[int(p.seed)%variants.size()]
		if p.get("fallen", false):
			key = TALUS[int(p.seed)%TALUS.size()]
		elif xf.basis.y.y < 9.0:
			key = "Scree"
		var piece: Dictionary = kit[key]
		var normal_matrix := xf.basis.inverse().transposed()
		var first := vertices.size()
		var v: Array = piece.vertices
		var n: Array = piece.normals
		for i in range(0,v.size(),3):
			vertices.append(xf*Vector3(v[i],v[i+1],v[i+2]))
			normals.append((normal_matrix*Vector3(n[i],n[i+1],n[i+2])).normalized())
		if baked:
			# On bare stones the existing colour stream can carry linear
			# visibility, leaving the three world-scale shape channels intact.
			var visibility: Array = piece.ao
			for value: float in visibility:
				colors.append(Color(value,value,value,0.0))
		var collider := PackedVector3Array()
		for i: int in piece.indices:
			indices.append(first+i)
			collider.append(vertices[first+i])
		for i: int in piece.get("far",[]): far.append(first+i)
		faces.append(collider)
		solid.append(_solid(xf,piece.slices))
	if baked:
		spec["crag_vertex_ao"] = true
	else:
		colors.resize(vertices.size())
		colors.fill(Color(Field.ROCK.r*0.82,Field.ROCK.g*0.82,Field.ROCK.b*0.8,0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	RockShape.bake(arrays)
	var lods := {}
	var tris := [indices.size()/3]
	if not far.is_empty():
		lods[0.58] = far
		tris.append(far.size()/3)
	return {"spec":spec,"arrays":arrays,"lods":lods,"faces":faces,"solid":solid,"tris":tris}

## A broken reef across the sheltered side, then thicker beds on the cape.
static func meadow(isles: RefCounted, origin: Vector2, crags := false) -> Dictionary:
	var across: Vector2 = isles.world("coast/meadow",-1.0,0.0)-origin
	var along: Vector2 = isles.world("coast/meadow",0.0,1.0)-origin
	var rows := [
		[-140,18,-32,8,5,-5,-1,38],[-103,29,-35,6,4,4,-2,-14],
		[19,105,-33,4,5,-4,1,19],[33,117,-28,8,6,-3,-8,-17],
		[26,120,-36,4,6,-6,-7,-6],[56,132,-34,6,3,-5,-3,18],
		[112,162,-8,14,13,-11,-4,24],[125,180,2,10,19,-7,-3,-18],
		[134,204,4,12,14,-13,0,-33],[142,220,14,12,8,-9,-6,18],
		[155,227,17,11,13,-10,1,26],[166,235,18,10,11,-6,3,-13],
		[158,254,14,10,14,-4,6,-17],[133,239,-9,12,11,-14,-3,15],
		[118,218,-23,9,8,-13,-4,23],[124,229,-29,5,7,-9,3,-36],
		[110,235,-36,7,8,-4,1,19],[98,228,-34,8,4,-7,1,-8],
		[150,150,-7,10,14,-11,-7,-22],[155,165,-1,12,13,-9,-5,23],
		[168,182,25,9,14,-12,-4,19],[172,197,34,12,8,-17,0,-19],
		[167,216,42,8,11,-13,5,15],[169,233,38,10,16,-15,7,-17],
		[184,249,51,10,14,-13,6,29],[195,264,48,13,16,-12,8,-13],
		[181,271,11,9,10,-10,5,18],[173,277,-15,9,7,-15,7,-24],
		# Spring in the split bed above the inlet. Keep the fall clear
		# between the two flanking fins all the way down to the pool.
		[170,132,37,11,15,-3,0,-17] if crags else [166,132,37,13,15,-4,0,-17],
		[157,143,37,8,6,-7,2,16],
		[158,121,35,9,8,-8,-4,-24],[154,112,18,8,10,-9,-3,9],
		[146,149,-21,7,8,-7,5,-12],[148,116,-33,6,4,-4,2,4],
		# Broken ribs taper down from the first bend into the sand.
		[163,46,13,9,13,-8,-7,12],[159,34,5,7,9,-6,2,-29],
		[155,53,-7,6,9,-9,-3,22],[147,45,-21,5,6,-4,4,-14],
		[166,74,3,11,12,-10,-5,-17],[158,82,-13,6,9,-5,1,19],
		[174,142,46,10,14,-6,3,27],[177,125,42,9,10,-7,-3,-24],
		[168,118,39,9,7,-8,-4,15],[162,20,-8,10,12,-11,-3,-19],
		[151,29,-24,7,8,-6,-5,18],[148,25,-34,6,5,-10,-5,12]
	]
	var first_crag := rows.size()
	if crags:
		rows.append_array([
			# The brow behind the spring, below the chapel pad.
			[206,172,59,15,16,-16,-9,-25],[194,182,63,12,19,-21,-8,21],
			[179,191,58,11,14,-19,-13,-15],[173,206,55,12,13,-15,-8,19],
			[185,225,62,14,17,-25,2,-8],[171,237,50,10,10,-15,-2,28],
			[172,255,57,13,16,-18,5,-27],[179,273,59,12,12,-17,8,19],
			[172,284,37,9,11,-17,11,-21],[160,268,19,7,11,-16,5,-9],
			[155,196,24,9,9,-12,-6,24],[144,185,10,7,12,-16,-8,-23],
			# Folded wall beneath the first bend. Stagger the buttresses
			# to keep deep slots between the broad faces.
			[191,93,34,12,15,-12,-11,18],[182,80,22,11,12,-13,-9,-27],
			[178,60,25,13,14,-16,-6,12],[175,43,18,11,16,-11,-7,-24],
			[183,22,15,13,13,-17,-9,-32],[191,7,10,12,14,-16,-10,15],
			[199,-13,2,14,18,-17,-14,-26],[208,-38,-5,15,18,-24,-16,14],
			[204,-57,-18,13,19,-14,-14,28],[195,-74,-28,9,14,-14,-9,-14],
			[168,3,-7,10,16,-11,-9,16],[168,-16,-19,7,11,-10,-6,-31],
			[155,14,-24,9,9,-5,-3,26],[149,8,-31,6,8,-7,-3,19],
			[162,68,6,8,8,-16,-4,11],[155,62,-12,7,8,-15,-5,-31],
			[142,52,-27,6,10,-7,-6,18],[137,44,-32,5,6,-3,-4,-17],
			[139,65,-33,5,8,-5,-2,23],[149,80,-28,6,6,-4,2,-28],
			[144,88,-35,5,5,-2,3,12],[141,29,-33,4,5,-6,-4,14],
			[154,-8,-24,9,13,-8,-9,28],[153,-19,-33,6,9,-9,-3,7],
			[174,-34,-21,11,14,-11,-3,-23],[163,-39,-32,8,9,-9,-9,17],
			[187,-49,-24,9,12,-12,-6,31],[174,-59,-30,8,11,-10,-8,18],
			# Fallen beds break into two fans with an open stretch of sand between.
			[136,57,-30,10,5,-5,-2,23],[126,53,-36,6,3,-2,1,8],
			[131,66,-35,4,3,-1,0,-32],[143,75,-34,4,8,-4,0,20],
			[135,78,-36,5,2,-2,-1,-12],[134,16,-35,8,3,-2,-3,32],
			[143,11,-31,11,5,-8,4,-38],[136,4,-35,6,3,-2,-1,26],
			[150,-14,-34,6,3,-4,1,24],[149,-24,-35,7,4,-3,-1,-15],
			# Splinters of the same beds run out to the wet sand.
			[122,57,-38,3,2,-1,0,23],[124,60,-37,2,3,-1,0,-36],
			[127,64,-38,2,1,0,0,34],[132,72,-37,4,2,-1,0,-18],
			[136,70,-36,2,2,0,-1,40],[139,40,-36,5,2,-2,0,18],
			[135,43,-37,2,1,-1,0,26],[131,47,-38,2,2,-1,0,53],
			[132,10,-36,3,5,-1,0,8],[128,15,-37,4,1,-1,0,31],
			[131,6,-37,3,2,-1,0,12],[141,1,-36,4,2,-2,1,-24],
			[143,-4,-37,2,1,0,0,45],[146,-18,-36,3,3,-1,0,26],
			[129,9,-38,2,2,0,0,-23],[133,2,-37,4,2,-1,0,26],
			[138,-3,-36,6,3,-2,0,-20],[137,-8,-37,2,3,-1,0,11]
		])
	var bank := BANK.bank(origin,across,along,rows,-40.0,769,"coast/meadow_rocks")
	# Classify the fallen beds by their exposed lip. The foot is buried
	# seven metres below the waterline, even on the smallest chips.
	for i in range(first_crag, rows.size()):
		if rows[i][2] <= -28:
			bank.pillars[i]["fallen"] = true
	bank["pieces"] = crag_pieces() if crags else pieces()
	return bank
