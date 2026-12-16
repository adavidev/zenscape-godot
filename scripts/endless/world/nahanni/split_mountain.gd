extends RefCounted
## Twin fins follow the slope of the valley. A straight central lane
## stays clear even as the walls pinch in at the shoulders.
static func reach() -> Rect2:
	return Rect2(-290,-380,580,760)

static func rise(x: float, z: float) -> float:
	var side := signf(x)
	var along := z-side*62.0
	var radial := Vector2((absf(x)-65.0)/210.0,along/300.0).length()
	if radial >= 1.0: return 0.0
	var fault := absf(x)-13.0-10.0*smoothstep(28.0,220.0,absf(z))-5.0*sin(z*0.045+side)
	var wall := smoothstep(0.0,46.0,fault)
	var spur := 1.0-smoothstep(0.03,1.0,radial)
	var folds := sin(0.071*x+0.023*z)+0.44*sin(0.11*z-0.092*x)+0.28*sin(0.21*x+0.057*z)
	var face := 0.76+0.24*smoothstep(0.3,0.39,spur)
	return wall*spur*face*(323.0+48.0*side+26.0*folds)
