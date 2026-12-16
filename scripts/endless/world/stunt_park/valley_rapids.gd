extends RefCounted
## The first broken water above the Braids. A broad sill across the approach,
## then offset rock tongues alternating with pools through the big bend.
const Rapid = preload("res://scripts/endless/world/nahanni/rapid.gd")

# Origin, downstream vector, half width, wave energy. The two wide reaches
# are crossed almost head-on. Keep their middle open for a low pass.
const REACHES := [
	[Vector2(7596,6150),Vector2(-0.73,0.68),36,1.03],
	[Vector2(7732,6100),Vector2(-0.95,0.31),23,0.76],
	[Vector2(7885,5990),Vector2(-0.82,0.57),24,0.86],
	[Vector2(7971,5894),Vector2(-0.52,0.85),38,1.06],
	[Vector2(8040,5742),Vector2(-0.065,1),19,0.74],
	[Vector2(7970,5612),Vector2(0.42,0.91),21,0.88],
]
# Across as a fraction of the active channel, metres downstream, radius,
# height. Stagger the smaller stones into the lee of the exposed outcrops.
const BEDS := [
	[Vector4(-0.31,9,2.4,1.3),Vector4(0.65,14,3.6,2.0),
	 Vector4(-0.29,14,1.7,0.7),Vector4(0.47,18,1.65,0.82),
	 Vector4(-0.69,22,4.3,2.15),Vector4(-0.53,24,2.1,0.95),
	 Vector4(0.27,28,1.9,0.72),Vector4(0.81,34,2.9,1.38),
	 Vector4(-0.43,39,2.75,1.4),Vector4(0.58,45,4.0,2.1),
	 Vector4(0.35,48,1.65,0.65),Vector4(-0.73,54,3.9,2.35)],
	[Vector4(0.11,10,1.85,0.98),Vector4(0.48,13,2.3,1.5),
	 Vector4(0.14,15,1.14,0.53),Vector4(-0.73,20,2.84,1.7),
	 Vector4(-0.44,24,1.66,0.65),Vector4(0.64,30,2.35,1.24),
	 Vector4(0.52,34,1.35,0.83),Vector4(-0.14,37,2.15,1.2),
	 Vector4(-0.26,40,1.58,0.74),Vector4(-0.68,44,2.88,1.4),
	 Vector4(-0.42,49,1.9,0.76),Vector4(0.69,54,2.4,1.45)],
]

static func build(parent: Node3D, field: RefCounted, grain: Texture2D) -> void:
	if grain == null: return
	for i in REACHES.size():
		var reach: Array = REACHES[i]
		var wide := i == 0 or i == 3
		var layout := []
		for rock: Vector4 in BEDS[0 if wide else 1]:
			rock.x *= float(reach[2]) * (-1.0 if i%2 else 1.0)
			layout.append(rock)
		var water := Rapid.new()
		water.name = "ValleyRapid%d"%i
		water.limestone = true
		water.shoal = not wide
		water.valley = true
		parent.add_child(water)
		water.setup_reach(field,grain,reach[0],reach[1],layout,reach[2],2,reach[3])
