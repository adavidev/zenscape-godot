extends RefCounted
## Great Falls on the connected Stunt Park river. Local X goes right when
## flying upstream, local Z follows the current. Heights are world metres.
const CENTRE := Vector2(8385.928,3156.951)
const RIGHT := Vector2(0.952197,-0.305486)
const DOWN := Vector2(0.305486,0.952197)

static func pos(x: float, y: float, z: float) -> Vector3:
	var p := CENTRE+RIGHT*x+DOWN*z
	return Vector3(p.x,y,p.y)

static func basis() -> Basis:
	return Basis(Vector3(RIGHT.x,0,RIGHT.y),Vector3.UP,Vector3(DOWN.x,0,DOWN.y))
