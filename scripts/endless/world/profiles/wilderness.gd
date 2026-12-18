extends "res://scripts/endless/world/world_profile.gd"
## Wilderness: the endless world as tagged world-wilderness-v1 (hills,
## ranges, meadows, valleys, rivers, ponds and coast; spruce woods and a
## flowered carpet; the alpine morning). The default world, and the template
## to copy for a new one (docs/design/endless-flight/world-profiles-handoff.md).
## Every value here is the engine's stock value, past the coast: change one
## and the world changes.

const Field = preload("res://scripts/endless/land_field.gd")
const WindField = preload("res://scripts/endless/wind_field.gd")
const GrassSheen = preload("res://scripts/endless/grass_sheen.gd")

func _init() -> void:
	id = "wilderness"
	title = "Wilderness"
	# The land: LandField's recipe constants (continents, hills, ranges,
	# peaks, meadows, valleys, snow) and the flags' knobs at 1.
	land = Field.recipe_defaults()
	land.merge({"mountains":1.0,"peaks":1.0,"valleys":1.0,"carve":1.0,"carve_blocks":1.0,"carve_ledges":1.0,"carve_gullies":1.0,
		"rivers":1.0,"river_width":1.0,"river_drop":1.0,"river_cut":1.0,"river_fill":1.0,"river_mouth":1.0,"river_flare":1.0,"ponds":1.0})
	# The edge: land sinks into open sea round a 17 km rounded square centred on
	# the placed content (--no-coast takes it off, --coast-half=m sizes it).
	land.merge({"coast_x":-1000.0,"coast_z":600.0,"coast_half":8500.0,"coast_corner":3000.0,"coast_ramp":1400.0,"coast_depth":240.0,"coast_wobble":500.0})
	# The flora: the spruce woods at their share, HeroTrees.SPRUCE's own
	# variant weights (empty), the carpet's tufts and its flowers.
	flora = {"forest":1.0,"forest_meadows":1.0,"tree_weights":PackedFloat32Array(),"grass":1.0,"flowers":true}
	# The paint: the alpine morning at 8.6 (EndlessLook MOOD, HOUR), the
	# ground and sea shaders' own defaults (the watercolour meadows, the high
	# paint, the sea's tints), no shader globals past the season reset (but
	# the swell's lean below); the wind by place and hour (scripts/endless/wind_field.gd; absent: the
	# mood's one wind everywhere).
	paint = {"mood":"alpine_morning","hour":8.6,"ground":{},"sea":{},"globals":{},"wind":"field"}
	if "--split-coast" in LaunchArgs.user_args():
		# Keep the elevated sea cliffs below the alpine grass and snow lines.
		flora["flower_fields"] = [
			{"kind":"pink","heart":1.18,"feather":5.0,"keep":0.54,"spine":[Vector3(1412,4131,8),Vector3(1440,4122,5)]},
			{"kind":"lupine","heart":1.1,"feather":6.0,"keep":0.52,"spine":[Vector3(1414,4107,8),Vector3(1439,4112,6)]},
			{"kind":"buttercup","heart":1.22,"feather":9.0,"keep":0.54,"spine":[Vector3(1395,4084,14),Vector3(1430,4097,12)]},
			{"kind":"pink","heart":1.0,"feather":10.0,"spine":[Vector3(1340,4044,18),Vector3(1418,4060,9)]},
			{"kind":"buttercup","heart":1.14,"feather":17.0,"spine":[Vector3(1312,3972,28),Vector3(1420,4015,15)]},
		]
		if "--last-meadow" in LaunchArgs.user_args():
			paint.sea["shell_bay"] = Vector3(2060.0,6495.0,255.0)
			flora["flower_fields"].append_array([
				{"kind":"pink","heart":1.0,"keep":0.55,"feather":5.0,"spine":[Vector3(2095,6222,5),Vector3(2040,6226,6)]},
				{"kind":"buttercup","heart":1.14,"keep":0.58,"feather":6.0,"spine":[Vector3(2071,6215,4),Vector3(2036,6217,7)]},
			])
		land["snow"] = 260.0
		paint["alpine_lift"] = 120.0
		(paint.ground as Dictionary).merge({"alpine_lift":120.0,"turf_high":Vector2(156,178),
			"alpine_stone":Vector2(190,250),"summit_snow":Vector2(190,220)},true)
	# Its grass blows as one where the field blows hard (the Amberlands'
	# swell, GrassSheen; shaders/wind_field.gdshaderinc scales it by the wind
	# at each spot): its own colours, the swell's motion and sheen. Not with
	# the old single wind (--wind=off).
	if WindField.wanted_mode(LaunchArgs.user_args()) != "off":
		var swell := GrassSheen.swell()
		paint.ground["grass_swell"] = swell
		paint["far"] = {"grass_swell":swell}
		paint["sheen_pace"] = GrassSheen.pace()
		paint.globals["zs_grass_lean"] = swell.x*swell.y
	# The Nahanni look (the default; --look=old without): its mood, hour, water and rock over these.
	preload("res://scripts/endless/look_nahanni.gd").paint_over(paint)
	# Every dressing layer. The rock shapes: sea stacks along the coasts
	# (--no-rocks turns them off). No hoodoos (taken out 2026-10-27: they
	# read as clay; --hoodoos=2.5 brings back the pockets they had). The
	# tunnels: the fixed sunk caves only (the massif bores with halls are out,
	# 2026-11-14; --tunnel-halls=1 brings them back).
	layers = {"trees":true,"grass":true,"birds":true,"fish":true,"tunnels":1.0,"arches":1.0,"splits":1.0,"split_kinds":{"slot":0.7,"winding":1.0,"gorge":1.8,"grand":2.5},
		"stacks":1.5,"traffic":-1}
	# The start: over the origin, 45 m up (endless_flight START_ALT), north.
	spawn = {"at":Vector2.ZERO,"alt":45.0,"heading":0.0}
