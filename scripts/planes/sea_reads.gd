extends RefCounted
## A budget for reading the sea (EndlessSea.height_at costs ~0.3 ms a call in
## GDScript): every seaplane on the water shares PER_STEP reads a physics
## step, and rides on its buoyant body's extrapolated samples in between
## (scripts/ships/buoyant_body.gd). Static, so the liner's planes and the
## city's seaplanes draw on the one budget.

const PER_STEP := 2

static var _frame := -1
static var _used := 0

## Whether a read may be spent now.
static func take() -> bool:
	var f := Engine.get_physics_frames()
	if f != _frame:
		_frame = f
		_used = 0
	if _used >= PER_STEP: return false
	_used += 1
	return true
