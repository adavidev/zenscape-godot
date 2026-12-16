extends "res://scripts/endless/world/profiles/wilderness.gd"
## The Western Isles rise from an open seabed.
func _init() -> void:
	super()
	id = "stunt_park"
	if "--old-isles-grass" not in LaunchArgs.user_args():
		paint.ground["isles_sward"] = true
		paint.ground["isles_strokes"] = load("res://assets/textures/isles_sward.png")
	if "--old-meadow-rocks" not in LaunchArgs.user_args():
		paint.ground["tidal_rocks"] = Vector3(1920,6590,260)
	var basalt := "--crag-d" in LaunchArgs.user_args()
	if basalt or "--crag-b" in LaunchArgs.user_args() or "--crag-c" in LaunchArgs.user_args():
		paint.ground["crag_basalt"] = basalt
		paint.ground["crag_weathering"] = true
		paint.ground["crag_tex"] = load("res://assets/textures/crag.png")
	title = "Stunt Park"
	paint.sea["isles_blue"] = "--no-isles-blue" not in LaunchArgs.user_args()
	paint.sea["shell_bay"] = Vector3(2365,6730,633)
	paint.ground["shell_bay"] = paint.sea.shell_bay
	paint.ground["keep_track"] = Vector2(2600.0,6960.0)
	paint.sea["skylight"] = Vector2(1500,1400)
	paint.sea["strand_bay"] = Vector3(3840,4270,850)
	paint.ground["strand_bay"] = paint.sea.strand_bay
	paint.ground["fort_track"] = Vector2(1650.0,1230.0)
	paint["alpine_lift"] = 180.0
	(paint.ground as Dictionary).merge({"alpine_lift":180.0,"turf_high":Vector2(215,245),
		"alpine_stone":Vector2(240,285),"summit_snow":Vector2(255,290)},true)
	flora["grass_tall"] = 3.2
	flora["grass"] = 1.25
	flora["grass_silver"] = 0.6
	paint["meadow_tint"] = Vector3(0.98,0.16,0.85)
	# XZ centre and reciprocal reach in metres. Use the same washes
	# at every grass distance.
	flora["turf_washes"] = {
		"isles_green":"--no-isles-green" not in LaunchArgs.user_args(),
		"dune_wash":Vector4(3570,4260,1.0/650.0,1.0/1110.0),
		"glen_wash":Vector4(2410,2230,1.0/1240.0,1.0/1130.0),
		"meadow_wash":Vector4(1940,6290,1.0/940.0,1.0/910.0),
	}
	var flowers: Array = flora.get("flower_fields",[])
	# The native grower and the turf shader share 16 spans. The Split
	# and the Meadow use seven, leaving three for each planting below.
	flowers.append_array([
		# Strand. A pink seam in the lee of the dunes, white near the sand.
		{"kind":"pink","heart":1.12,"feather":7.0,"keep":0.54,"spine":[Vector3(3372,4343,10),Vector3(3418,4292,8)]},
		{"kind":"daisy","heart":1.16,"feather":6.0,"keep":0.56,"spine":[Vector3(3418,4253,10),Vector3(3446,4259,7)]},
		{"kind":"lupine","heart":1.10,"feather":6.0,"keep":0.46,"spine":[Vector3(3390,4221,9),Vector3(3411,4193,8)]},
		# Fold. Long bands crossing the flanks of the trough.
		{"kind":"buttercup","heart":1.18,"feather":10.0,"keep":0.54,"spine":[Vector3(2400,2610,14),Vector3(2530,2490,19)]},
		{"kind":"pink","heart":1.10,"feather":9.0,"keep":0.49,"spine":[Vector3(2600,2570,17),Vector3(2660,2360,11)]},
		{"kind":"lupine","heart":1.05,"feather":8.0,"keep":0.45,"spine":[Vector3(1941,2683,10),Vector3(2002,2668,13)]},
		# Last Meadow. Follow the brow of the landing strip toward the bay.
		{"kind":"daisy","heart":1.15,"feather":6.0,"keep":0.62,"spine":[Vector3(2050,6252,9),Vector3(2090,6233,7)]},
		{"kind":"buttercup","heart":1.22,"feather":7.0,"keep":0.65,"spine":[Vector3(2041,6280,9),Vector3(2072,6254,12)]},
		{"kind":"lupine","heart":1.08,"feather":5.0,"keep":0.49,"spine":[Vector3(2070,6231,6),Vector3(2094,6216,8)]},
	])
	flora["flower_fields"] = flowers
	# Keep the flight boundary independent of the authored coast.
	land.merge({"coast_x":2350.0,"coast_z":3850.0,"coast_half":5200.0,
		"coast_depth":0.0,"continent_lift":-240.0,"continent_swing":0.0,
		"hill_tall":0.0,"mountains":0.0,"peaks":0.0,"valleys":0.0,
		"outer_edge":Vector4(2350,3850,5200,1600),"ponds":0.0,"rivers":0.0},true)
	layers.merge({"peak":false,"splits":0.0,"arches":0.0,"tunnels":0.0,"stacks":0.0},true)
	spawn = {"at":Vector2(1466,4360),"alt":35.0,"heading":0.0}
