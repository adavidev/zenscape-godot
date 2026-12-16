extends "res://scripts/endless/world/profiles/regions.gd"
## --world=three_regions. Nahanni keeps its survey coordinates. Start in
## Wilderness looking toward the head of the valley, or face south with
## --heading=180 for Amberlands.
const ThreeMap = preload("res://scripts/endless/world/three_region_map.gd")

func _init() -> void:
	super("three_regions",true)
	title = "Three Regions"
	layers["peak"] = false
	# Patchwork already omits the standalone coast terrain. Drop the same
	# boundaries from the flight fence so neither crossing turns us back.
	land.erase("coast_half")
	for region: RefCounted in regions:
		region.land.erase("coast_half")
		# Native fields apply the rim independently, even without a coast.
		region.land.erase("rim_tall")
		# The field supplies only the home snow line. Blend the local one
		# with the other ground uniforms as the plane crosses the pass.
		region.paint.ground["snow_line"] = float(region.land.snow)

func _region_list() -> Array:
	return [{"id":"wilderness","share":1.0,"start":true},
		{"id":"nahanni","share":1.0},{"id":"amberlands","share":1.0}]

func _make_map(_size: float, band: float, layout_seed: int, _shares: PackedFloat32Array) -> RefCounted:
	if "--pieces=0" in LaunchArgs.user_args(): return ThreeMap.new(band)
	# Extend the Wilderness carpet up to the benches below the snow.
	regions[0].paint["alpine_lift"] = 60.0
	regions[0].paint.ground["alpine_lift"] = 60.0
	# Opposing shelves leave the low north-south flight path open.
	var meadow := preload("res://scripts/endless/world/wilderness/high_meadow.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed
	pieces = [
		{"piece":meadow,"at":Vector2(-835,7600),"heading":rng.randf_range(-10,6),
		 "level":rng.randf_range(64,72),"along":rng.randf_range(1.0,1.2)},
		{"piece":meadow,"at":Vector2(-290,7570),"heading":rng.randf_range(157,175),
		 "level":rng.randf_range(15,26),"across":0.56,"along":0.63,"tall":0.47}]
	pieces.append(preload("res://scripts/endless/world/wilderness/hidden_lake.gd").row(layout_seed))
	pieces.append_array(preload("res://scripts/endless/world/north_places.gd").rows(layout_seed))
	pieces.append_array(preload("res://scripts/endless/world/south_places.gd").rows(layout_seed))
	pieces.append({"piece":preload("res://scripts/endless/world/wilderness/banked_bend.gd"),
		"at":Vector2(-537,7010),"level":-8.0})
	return ThreeMap.new(band)

func _place_start() -> void:
	start_region = 0
	spawn = {"at":ThreeMap.HOME,"alt":125.0,"heading":0.0}
