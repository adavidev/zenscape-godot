extends RefCounted
## Blender coastal rock banks batched with the existing streamed colliders.
const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const Kit = preload("res://scripts/endless/rocks/coast_kit.gd")
const Tide = preload("res://scripts/endless/world/stunt_park/low_tide.gd")

static func banks() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1608
	var rim := []
	# Fractured shelves beneath the curtain, with the west slope left open.
	for i in 58:
		var a := TAU*i/58.0
		if absf(a-PI)<0.36: continue
		var d := Vector2.from_angle(a)
		var dir := Vector2(d.x-0.15*d.y,d.y*0.78)
		var h := 17.0+10.0*sin(a*5)+rng.randf_range(-4,6)
		for j in (3 if i%3 else 2):
			var p := dir*(131.0+15.0*j+rng.randf_range(-6,9))
			var size := rng.randf_range(8,15)*(1.0-j*0.21)
			var lift := maxf(2.0,h*(1-j*0.41))*rng.randf_range(0.85,1.1)
			var lean := d*size*rng.randf_range(0.43,1.22)
			rim.append([p.x,p.y,lift-40.0,size,size*0.72,lean.x,lean.y,rng.randf_range(-34,26)])
	var bars := []
	for reef: Vector4 in Tide.REEFS:
		var centre := Vector2(reef.x,reef.y)-Tide.CENTRE
		for j in 8:
			var d := Vector2.from_angle(j*TAU/8+rng.randf_range(-0.32,0.32))
			var p := centre+Vector2(d.x*1.14,d.y*0.7-d.x*0.38)*reef.z
			var size := rng.randf_range(0.23,0.62)*reef.z
			var lift := rng.randf_range(0.26,0.77)*reef.w
			bars.append([p.x,p.y,lift-40.0,size,size*0.6,d.x*size*0.6,d.y*size*0.6,rng.randf_range(-39,11)])
	# Scattered masonry from the old causeway, in broken runs on
	# either side of a clear strip. Keep the bends clear too.
	for i in range(37,235):
		var t := i/246.0
		var q := Tide.walk(t)
		var side := (Tide.walk(t+0.002)-q).normalized().orthogonal()
		if cos(t*53.0)+sin(t*89.0)<-0.68: continue
		var p := q-Tide.CENTRE+side*rng.randf_range(5.6,9.8)*(1 if rng.randf()<0.54 else -1)
		var r := rng.randf_range(1.0,2.72)
		bars.append([p.x,p.y,-38.0+rng.randf_range(-0.38,0.86),r,r*0.74,0,0,rad_to_deg(side.angle())])
	var pieces := Kit.pieces()
	var banks := []
	for rows: Array in [rim,bars]:
		var name := "coast/keep_rocks" if banks.is_empty() else "coast/low_tide"
		var bank := Cliff.bank(Tide.CENTRE,Vector2.RIGHT,Vector2.DOWN,rows,-40.0,rng.randi(),name)
		bank["pieces"] = pieces
		bank["mesher"] = Kit
		banks.append(bank)
	return banks
