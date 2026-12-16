extends RefCounted
## A grassy S on the approach to the crossing. The outside bank
## rises at each turn and the two ends taper into the valley floor.
static func reach() -> Rect2:
	return Rect2(-190,-270,380,540)

static func terrace(x: float, z: float) -> Vector2:
	var t := z/240.0
	var bend := sin(PI*t)
	var side := x-52.0*bend
	var bank := smoothstep(12.0,77.0,absf(side))
	var height := 2.5*cos(t*PI*2.0)+bank*(15.0+12.0*bend*signf(side))
	var width := 85.0+9.0*sin(z*0.04)
	var weight := (1.0-smoothstep(width,width+42.0,absf(side)))*(1.0-smoothstep(0.7,1.1,absf(t)))
	return Vector2(weight,height)
