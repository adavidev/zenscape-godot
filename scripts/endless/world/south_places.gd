extends RefCounted
## Opposite sides of the Amberlands crossing. Keep the two upper landing
## spots fixed across layouts and vary the heights and lateral spread.
static func rows(layout_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed ^ 0x5ea7
	return [
		{"piece":preload("res://scripts/endless/world/amberlands/knife_ridge.gd"),
		 "at":Vector2(-860,9550),"level":rng.randf_range(59,67),
		 "across":rng.randf_range(0.93,1.12),"tall":rng.randf_range(0.8,1.2)},
		{"piece":preload("res://scripts/endless/world/amberlands/staircase.gd"),
		 "at":Vector2(590,9440),"level":rng.randf_range(112,126),
		 "across":rng.randf_range(0.92,1.08),"tall":rng.randf_range(0.92,1.02)}]
