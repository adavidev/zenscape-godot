extends RefCounted
## A bank of intersecting, square-section rock masses. Each row locates
## the lip in a shore frame (across, along, elevation), gives its two
## radii, the foot's horizontal offset from the lip and a yaw in degrees.
## The toe can slump far out without moving the skyline.
static func bank(origin: Vector2, across: Vector2, along: Vector2, rows: Array,
		sea: float, seed_value: int, handle: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pillars := []
	var middle := Vector2.ZERO
	for r: Array in rows:
		middle += across*r[0]+along*r[1]
	middle /= rows.size()
	var reach := 0.0
	for r: Array in rows:
		var lip: Vector2 = across*r[0]+along*r[1]-middle
		var toe: Vector2 = across*r[5]+along*r[6]
		var h := float(r[2])-sea
		var rx := float(r[3])
		var rz := float(r[4])
		var width := minf(rx,rz)
		# The upper bed breaks back at a different level on each block.
		var split := h*rng.randf_range(0.28,0.76)
		var step := rng.randf_range(0.74,1.09)
		var shift := toe*(1.0-split/h)
		var cap := rng.randf_range(0.76,0.96)
		var profile := [
			[-7.0,rx*1.15,rz*1.18,toe.x,toe.y],
			[split-2.0,rx,rz,shift.x,shift.y],
			[split,rx*step,rz*step,shift.x,shift.y],
			[h-minf(width*0.6,h*0.15),rx,rz,0.0,0.0],
			[h,rx*cap,rz*cap,0.0,0.0]]
		pillars.append({"at":Vector3(lip.x,0.0,lip.y),"profile":profile,
			"yaw":across.angle()+deg_to_rad(r[7]),"square":0.24,"segments":20,
			"dome":width*0.11,"ring_every":3.0,"lump":width*1.35,
			"lumps":0.075,"grain":0.027,"ledges":0.023,"bed":8.0,"flutes":0.14,
			"seed":rng.randi()})
		reach = maxf(reach,maxf(lip.length(),(lip+toe).length())+Vector2(rx,rz).length()*1.7)
	var at := origin+middle
	return {"name":handle,"kind":"boulders","pos":Vector3(at.x,sea,at.y),
		"reach":reach,"pillars":pillars,"bare":true,"foot":[]}

static func sound(isles: RefCounted, origin: Vector2) -> Dictionary:
	var across: Vector2 = isles.world("coast/sound",1.0,0.0)-origin
	var along: Vector2 = isles.world("coast/sound",0.0,-1.0)-origin
	return bank(origin,across,along,[
		# Meadow rim, with broken shoulders below the lip.
		[-24,54,39,5,8,4,-3,-14],[-29,67,42,7,8,5,1,31],
		[-23,77,32,4,5,4,0,16],[-28,88,41,6,11,5,0,-8],
		[-24,97,29,6,6,6,-3,28],[-29,108,40,6,9,8,0,17],
		[-32,120,43,8,7,7,3,-24],[-34,139,39,9,14,7,3,22],
		[-36,157,47,9,10,9,1,-6],[-35,165,21,10,7,11,3,9],
		[-39,179,48,10,13,9,1,-19],[-37,200,54,9,9,7,-4,25],
		[-34,213,43,8,8,9,-1,-15],[-35,225,56,10,9,9,-4,-14],
		[-27,239,54,8,12,7,-3,-26],[-23,250,30,7,8,7,-6,-21],
		[-22,258,57,7,10,6,-2,-27],[-16,269,51,6,7,3,-3,-15],
		# East headland, down the front in broad, staggered steps.
		[35,263,47,9,12,-6,-16,12],[45,249,32,10,8,-8,-16,-23],
		[57,247,39,8,10,-3,-14,22],[71,251,28,11,8,4,-15,-22],
		[86,253,24,10,8,10,-17,34],[101,250,17,9,10,13,-18,-14],
		[35,237,-1,9,7,-4,-10,21],[58,226,-20,18,7,3,-11,24],
		[78,226,-15,10,7,6,-9,-17],[92,221,-18,12,9,5,-12,13],
		[102,220,-13,10,8,9,-11,17],[117,216,-23,8,8,6,-7,11],
		# Inside the sound, draw back at the narrow crossing.
		[31,279,50,7,10,-5,-4,10],[26,294,44,7,8,-4,-1,25],
		[25,309,59,6,11,-3,1,4],[26,329,56,7,10,-4,0,-11],
		[28,347,62,9,12,-5,2,-8],[26,367,65,8,14,-4,0,13],
		[26,382,70,7,9,-3,5,19]
	],-40.0,517,"coast/sound_cliffs")
