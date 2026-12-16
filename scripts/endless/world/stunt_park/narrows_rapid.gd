extends RefCounted
## Two rock sills, with open water under the overhang between them.
## Rock coordinates are in metres across each sill and downstream from
## its high end. Positive across points toward the gravel bank.
const Rapid = preload("res://scripts/endless/world/nahanni/rapid.gd")

const LOWER := [
	Vector4(5.4,16,1.25,0.56), Vector4(4.4,19,0.86,0.35),
	Vector4(8.1,27,1.94,1.34), Vector4(6.8,27.9,1.05,0.43),
	Vector4(-3.2,34,1.49,0.67), Vector4(-1.7,35.1,0.84,0.31),
	Vector4(4.0,37,1.32,0.74), Vector4(6.8,40.4,1.01,0.53),
	Vector4(0.2,47,2.85,1.86), Vector4(3.6,48.2,1.13,0.76),
	Vector4(-3.6,50.6,1.33,0.81), Vector4(6.6,56.4,1.60,0.58),
]
const UPPER := [
	Vector4(-8.1,11,2.36,1.25), Vector4(-5.4,13,1.21,0.66),
	Vector4(5.2,21,1.98,0.94), Vector4(8.0,21.6,1.41,0.75),
	Vector4(14.1,27,1.53,0.62), Vector4(10.6,29.2,2.54,1.32),
	Vector4(-4.7,36,1.67,0.72), Vector4(-9.1,38.2,1.41,0.66),
	Vector4(-15.8,41.5,2.8,1.8), Vector4(-13.2,42.1,1.54,0.81),
	Vector4(8.9,52,2.2,1.47), Vector4(6.7,53.6,1.3,0.54),
]

static func build(parent: Node3D, field: RefCounted, grain: Texture2D) -> void:
	if grain == null: return
	var near_sill := Rapid.new()
	near_sill.limestone = true
	near_sill.name = "NarrowsGravelRapid"
	parent.add_child(near_sill)
	near_sill.setup_reach(field,grain,Vector2(7317,4679),Vector2(-1,0.135),LOWER,15,4,0.56)
	var far_sill := Rapid.new()
	far_sill.limestone = true
	far_sill.name = "NarrowsBendRapid"
	parent.add_child(far_sill)
	far_sill.setup_reach(field,grain,Vector2(7506,4624),Vector2(-1,0.431),UPPER,23,4,0.93)
