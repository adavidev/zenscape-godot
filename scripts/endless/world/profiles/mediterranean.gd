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
	# Tall grass gone gold in the summer (the Amberlands' straw carpet,
	# scripts/endless/world/amberlands/look.gd), flowing in the wind, over the
	# open ground between the olives, pines and fields (scripts/city/
	# island_flora.gd draws those; med_island.gd keeps the grass off the
	# paths, quays, sand, cliffs and whatever the city builds).
	flora["grass"] = 0.8
	flora["grass_tall"] = 1.4
	# The tufts near the eye only (the far ring ends 140 m out, thinning away
	# over its last stretch; the painted carpet's straw past it), for the
	# frame rate on a laptop.
	# 140 m (was 110), so David's textured blades and wild oats reach the
	# city camera's usual view; --grass-range=110 for the old frame rate.
	flora["grass_range"] = 140.0
	flora["flowers"] = true
	# More of the meadow's wildflower drifts and patches (EndlessGrass
	# `drifts`, 1 elsewhere): spring flowers through the straw.
	flora["flower_drifts"] = 1.6
	# A bright Aegean afternoon.
	paint["mood"] = "ocean_light"
	paint["hour"] = 15.5
	(paint.sea as Dictionary).merge({"tint_shallow":Color(0.30,0.78,0.78)},true)
	# Warm limestone on the bare faces in place of the alpine grey, and the
	# carpet gone to straw: gold on top, an olive undertone at the root.
	# The turf up the island's slopes: the paint's tundra (and the grass's
	# alpine thinning, EndlessPatch.alpine_lift) moved up past the hills, bare
	# stone only on the highest peaks, no snow.
	paint["alpine_lift"] = 130.0
	(paint.ground as Dictionary).merge({"alpine_lift":130.0,"turf_high":Vector2(150.0,200.0),
		"alpine_stone":Vector2(150.0,230.0),"summit_snow":Vector2(400.0,500.0)},true)
	(paint.ground as Dictionary).merge({"rock_tint":Vector3(1.18,1.06,0.88),
		"carpet_tone_top":Vector3(1.04,0.89,0.86),"carpet_tone_low":Vector3(1.02,0.87,0.86),
		"carpet_under_tone":Vector3(1.0,0.88,0.84),"carpet_hue":Vector3(0.98,0.84,0.40),
		"grass_swell":GrassSheen.swell()},true)
	var far: Dictionary = paint.get("far",{})
	far.merge({"root_colour":Vector3(0.15,0.16,0.11),"tip_colour":Vector3(0.52,0.46,0.26),"grass_swell":GrassSheen.swell()},true)
	paint["far"] = far
	# The wind's pale straw undersides, and the long slow swells across it.
	paint["silver_colour"] = Vector3(0.70,0.64,0.48)
	paint["sheen_pace"] = GrassSheen.pace()
	var globals: Dictionary = paint.get("globals",{})
	globals.merge({"zs_grass_lean":GrassSheen.swell().x*GrassSheen.swell().y,"zs_autumn":0.0,
		"zs_season":Vector4(0.0,0.0,0.9,0.5),"zs_palette_grass":Vector3(0.97,1.0,0.86)},true)
	paint["globals"] = globals
	layers = {"trees":false,"grass":true,"birds":true,"fish":true,"tunnels":0.0,"arches":0.0,"splits":0.0,"stacks":0.0,
		"halls":0.0,"balloons":false,"whale":false,"peak":false,"traffic":0}
	# The start: off the harbour side, 70 m up, looking at the island.
	spawn = {"at":Vector2(0.0,ISLAND_HALF+500.0),"alt":70.0,"heading":0.0}
