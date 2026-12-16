extends RefCounted
## The east meadow sits between the wooded ridge and the Wilderness coast.
## The pass opens northward into Nahanni above the river's east bank.
static func rows(layout_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed ^ 0x3ba741
	return [
		{"piece":preload("res://scripts/endless/world/wilderness/grass_bowls.gd"),
		 "at":Vector2(775,7480),"level":rng.randf_range(-9,-4),
		 "across":rng.randf_range(0.94,1.08),"tall":rng.randf_range(0.92,1.12)},
		{"piece":preload("res://scripts/endless/world/nahanni/split_mountain.gd"),
		 "at":Vector2(800,1430),"across":rng.randf_range(0.96,1.22),
		 "along":rng.randf_range(0.9,1.08),"tall":rng.randf_range(0.98,1.12)}]
