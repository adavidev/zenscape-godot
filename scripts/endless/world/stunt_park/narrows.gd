extends RefCounted
## The Long Narrows, first upstream bend. The profile's inner edge rolls
## back at the waterline, leaving an open flight path under the bedding.
## Use RockBuild's rings for both the visible surface and the flight solid.
const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const CENTRE := Vector2(7360,4680)
const BASE := 62.0

# X, river centre Z, along-stream half-length, distance from centreline
# to projecting bed, height of the shoulder above water, strike (degrees).
const SECTIONS := [
	[7245,4700,21,56,64,-4], [7270,4698,18,54,78,-9],
	[7290,4696,16,38,68,-4], [7306,4693,13,21,84,-13],
	[7320,4691,16,10,86,-8], [7337,4688,17,-3,98,-12],
	[7356,4684,16,-6,114,-14], [7372,4679,12,-4,102,-16],
	[7385,4674,15,1,116,-19], [7401,4668,17,6,105,-21],
	[7421,4659,15,12,87,-17], [7438,4653,16,16,72,-25],
	[7456,4646,18,30,68,-19], [7476,4638,21,40,53,-24],
	[7502,4625,22,54,64,-26],
]

static func banks(field: RefCounted) -> Array:
	var ribs := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 78157
	for row: Array in SECTIONS:
		var x := float(row[0])
		var z := float(row[1])
		var along := float(row[2])
		var lip := float(row[3])
		var height := float(row[4])
		var yaw := deg_to_rad(row[5])
		var right := Vector2(-sin(yaw),cos(yaw))
		var y: float = field.river_y(x,z)-BASE
		var foot := maxf(lip+4.0,22.0+rng.randf_range(-2.0,2.0))
		var lip_y := 25.0+sin(x*0.044)*1.6
		var seam := lip_y+8.0+0.9*cos(x*0.11)
		var profile := []
		# Inner face and rear are independent. Bury the rear in the
		# terrain, even where the ceiling projects beyond the toe.
		for s: Array in [
				[-13.0,foot-4.0],[0.0,foot],[6.0,foot+3.0],[11.0,foot+1.0],
				[16.0,lerpf(foot,lip,0.18)],[20.0,lerpf(foot,lip,0.44)],
				[lip_y-1.0,lip+2.0],[lip_y+1.0,lip],[lip_y+6.0,lip+0.3],
				[seam,lip+5.2],[seam+1.35,lip+1.8],[seam+9.5,lip+3.4],
				[seam+11.4,lip+9.0],[seam+13.0,lip+6.5],
				[height-5.0,lip+16.0],[height,lip+23.0]]:
			var near := float(s[1])
			var far := maxf(101.0,near+26.0)
			var offset := right*((near+far)*0.5-52.0)
			profile.append([y+s[0],along,(far-near)*0.5,offset.x,offset.y])
		var pos := Vector2(x,z)+right*52.0-CENTRE
		ribs.append({"at":Vector3(pos.x,0,pos.y),"profile":profile,
			"yaw":yaw,"square":0.20,"segments":32,"ring_every":1.65,"dome":0.8,
			"lump":22.0,"lumps":0.015,"grain":0.008,"ledges":0.005,"bed":8.0,
			"flutes":0.010,"seed":rng.randi()})
	var roof := {"name":"narrows/undercut","kind":"boulders",
		"pos":Vector3(CENTRE.x,BASE,CENTRE.y),"reach":270.0,
		"pillars":ribs,"bare":true,"foot":[]}

	# Exposed steps on the sunny bank. Leave the bar and tree line clear.
	var ledges := []
	for row: Array in SECTIONS:
		var x := float(row[0])
		var z := float(row[1])
		var y: float = field.river_y(x,z)
		var p := Vector2(x,z)-CENTRE
		for tier in 3:
			if tier == 0 and (int(x)%3 == 0 or x < 7280): continue
			var depth := 5.2+tier*4.0
			var top: float = [10.5,22.0,63.0][tier]
			var inset: float = [56.0,80.0,96.0][tier]
			ledges.append([p.x,p.y-inset+rng.randf_range(-4,4),y+top*rng.randf_range(0.72,1.3),
				rng.randf_range(7,15)+tier*4.0,depth,0,3.0+tier*2.0,row[5]+rng.randf_range(-9,9)])
	var steps := Cliff.bank(CENTRE,Vector2.RIGHT,Vector2.DOWN,ledges,BASE,317,"narrows/terraces")
	return [roof,steps]
