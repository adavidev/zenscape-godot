extends RefCounted
## Short runs of broken basalt below the west rim. The first blocks
## key into the actual cliff. Smaller ones fan out towards open water.
const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const Kit = preload("res://scripts/endless/rocks/coast_kit.gd")
const West = preload("res://scripts/endless/world/stunt_park/western_isles.gd")

const SITES := [Vector2(1620,4725),Vector2(1880,5020),Vector2(1580,5370),Vector2(1390,3040)]

static func bank(site: Vector2) -> Dictionary:
	var land := West.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(site.y)
	var rows := []
	for i in range(-9,10):
		var dz := i*13.0+rng.randf_range(-4,4)
		var z := site.y+dz
		var strength := (1.0-smoothstep(58.0,140.0,absf(dz)))*(0.74+0.26*sin(z*0.095))
		if strength < 0.19 or rng.randf() < 0.16: continue
		var x := site.x-240.0
		while x < site.x+300.0 and land.surface(x,z).x < 3.0: x += 5.0
		var peak := land.surface(x+34.0,z).x
		if peak < 10.0: continue
		var lift := minf(peak*0.82,peak*strength*rng.randf_range(0.55,1.05))
		var rib := rng.randf_range(-0.54,0.14)
		for j in (3 if strength>0.6 else 2):
			var length := 16.0*j*strength
			var radius := rng.randf_range(8.0,17.0)*(1.0-j*0.18)
			var h := maxf(1.6,lift*(1.0-j*0.43))
			rows.append([x-site.x+6.0-length,dz+rib*length,h-40.0,
				radius,radius*0.82,-radius*0.77,rib*radius,rng.randf_range(-21,14)])
	var result := Cliff.bank(site,Vector2.RIGHT,Vector2.DOWN,rows,-40.0,rng.randi(),"coast/west_%d"%int(site.y))
	result["pieces"] = Kit.pieces()
	result["mesher"] = Kit
	return result
