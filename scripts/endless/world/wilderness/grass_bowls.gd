extends RefCounted
## Two joined scoops. Let the turf roll continuously up their banks
## and leave a low notch facing the coast.
static func reach() -> Rect2:
	return Rect2(-340,-250,680,500)

static func terrace(x: float, z: float) -> Vector2:
	var west := Vector2((x+114.0)/163.0,(z-18.0)/158.0).length()
	var east := Vector2((x-112.0)/136.0,(z+16.0)/132.0).length()
	# A rounded saddle rather than a crease where the rims meet.
	var blend := maxf(0.0,0.38-absf(west-east))
	var d := minf(west,east)-blend*blend/(4.0*0.38)
	if d >= 1.35: return Vector2.ZERO
	var swell := 5.0*sin(0.037*x+z*0.021)+3.0*sin(z*0.048-x*0.024)
	var gate := smoothstep(165.0,240.0,x)*(1.0-smoothstep(10.0,64.0,absf(z+24.0)))
	var bank := smoothstep(0.22,1.04,d)*(36.0+swell-27.0*gate)
	return Vector2(1.0-smoothstep(1.02,1.35,d),bank)
