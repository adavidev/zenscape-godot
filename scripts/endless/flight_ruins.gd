extends Node3D
## Small groups of baked isle ruins. Local -Z is the approach, Y=0 the turf.
const Kit = preload("res://scripts/isle_kit.gd")
# Pier pitch of the baked span, independent of the current plane scale.
const PITCH := 11.1
const SPAN_SCALE := 2.15

func setup(kind: String) -> void:
	match kind:
		"hairpin":
			# The second span shares the first one's right pier.
			_place(&"aqueduct_span_a", Vector3(0,-3,0), Vector3.ONE*SPAN_SCALE)
			_place(&"aqueduct_span_r_b", Vector3(PITCH*SPAN_SCALE,-3,0), Vector3.ONE*SPAN_SCALE)
		"lean":
			_pier(Vector3(-17.5,0,1), 3, "b", 8, -33)
			_pier(Vector3(17.5,0,-2), 3, "c", -9, 32)
			_pier(Vector3(-21,0,3), 1, "a", -22, 19)
		"weave":
			_pier(Vector3(-9,0,35), 1, "b", 12)
			_pier(Vector3(9,0,0), 3, "a", -4, -13)
			_pier(Vector3(-9,0,-35), 2, "c", -9, 16)
		"elbow":
			_pier(Vector3(14,0,30), 2, "b", 15, -77)
			_place(&"gothic_arch_b", Vector3(-1.5,-4,32), Vector3(3.05,2.6,2.6), -18)
			_place(&"gothic_arch_c", Vector3(1.5,-4,-32), Vector3(3.05,2.6,2.6), 18)
		"piers":
			_pier(Vector3(-12,0,0), 3, "a", 0)
			_pier(Vector3(12,0,0), 3, "b", 0)

# Stack the cutwater shafts under a broken, ivy-covered crown.
func _pier(at: Vector3, courses: int, variant: String, yaw: float, lean := 0.0) -> void:
	# Rotate the whole stack around its foot so the courses stay joined.
	var stack := Node3D.new()
	add_child(stack)
	stack.position = at
	stack.rotation_degrees.z = lean
	var size := Vector3(2.15,1.85,1.45)
	var top := -4.0
	for i in courses:
		top += Kit.EXT*size.y
		_place(&"aqueduct_pier_ext_" + ["b","c","a"][i], Vector3.UP*top, size, yaw, stack)
	_place(&"aqueduct_stump_pier_" + variant, Vector3.UP*top, size, yaw, stack)

func _place(id: StringName, at: Vector3, size: Vector3, yaw := 0.0, parent: Node3D = self) -> void:
	var piece := Kit.piece(id)
	piece.position = at
	piece.rotation_degrees.y = yaw
	piece.scale = size
	parent.add_child(piece)
