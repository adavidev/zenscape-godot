extends "res://scripts/endless/world/profiles/wilderness.gd"
## Mediterranean (--world=mediterranean): the city builder's test island.
## Open sea everywhere, and one baked island stamped on it
## (scripts/endless/med_island.gd, through the coast isles' seam): a
## Santorini caldera rim, Cinque Terre terraces, a Procida harbour cove, mule
## paths and building plots, from the generator in tools/islandgen/
## (--island=<dir> another bake under assets/islands/: test_island, long_island, twin_peaks, caldera). Small on purpose: the
## whole island is in view from the strategy camera, a test bed for how much
## town the engine holds at frame rate.
##
## It starts from wilderness's tables (its paint, wind and look) with the
## land sunk: no continents, ranges, valleys, rivers or ponds, so the field
## is a sea bed and the island is the only land. No spruce woods (the island's
## own olive, cypress and pine layer comes with the town dressing).

const ISLAND_HALF := 768.0

func _init() -> void:
	super()
	id = "mediterranean"
	title = "Mediterranean"
	land.merge({
		# A sea bed 70-90 m down everywhere: the continents sunk and flattened.
		"continent_lift":-80.0,"continent_swing":5.0,"hill_tall":2.0,
		"mountains":0.0,"peaks":0.0,"valleys":0.0,"rivers":0.0,"ponds":0.0,
		"carve":0.0,"snow":2000.0,
		# No world edge of its own: the island's grid is the edge to fly home to.
		"coast_half":0.0},true)
	flora["forest"] = 0.0
	flora["forest_meadows"] = 0.0
	flora["grass"] = 0.6
	flora["flowers"] = true
	# A bright Aegean afternoon.
	paint["mood"] = "ocean_light"
	paint["hour"] = 15.5
	(paint.sea as Dictionary).merge({"tint_shallow":Color(0.30,0.78,0.78)},true)
	# Warm limestone on the bare faces in place of the alpine grey.
	(paint.ground as Dictionary).merge({"rock_tint":Vector3(1.18,1.06,0.88)},true)
	layers = {"trees":false,"grass":true,"birds":true,"fish":true,"tunnels":0.0,"arches":0.0,"splits":0.0,"stacks":0.0,
		"halls":0.0,"balloons":false,"whale":false,"peak":false,"traffic":0}
	# The start: off the harbour side, 70 m up, looking at the island.
	spawn = {"at":Vector2(0.0,ISLAND_HALF+500.0),"alt":70.0,"heading":0.0}
