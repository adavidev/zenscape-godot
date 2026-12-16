extends RefCounted
## A sheltered bench running north-south, with a higher spine on its
## west flank. The eastern scarp breaks into ledges above the valley.
static func reach() -> Rect2:
	return Rect2(-360,-440,720,880)

static func terrace(x: float, z: float) -> Vector2:
	var bend := 26.0*sin(z*0.014)+11.0*sin(z*0.042+0.6)
	var u := (x-bend)/231.0
	var v := z/366.0
	var r := sqrt(u*u+v*v)
	if r >= 1.2: return Vector2.ZERO
	var folds := sin(x*0.061+z*0.033)+0.45*sin(z*0.13-x*0.087)+0.2*sin(x*0.23+z*0.21)
	r += folds*0.036*smoothstep(0.38,0.76,r)
	var slope := smoothstep(0.58,0.78,r)*0.50+smoothstep(0.81,1.13,r)*0.50
	var spine := smoothstep(0.14,0.66,-u)*smoothstep(0.0,0.6,0.9-absf(v))
	var crest := 104.0+42.0*sin(z*0.023)+17.0*folds
	var turf := 1.3*sin(x*0.025+z*0.009)+0.85*sin(z*0.024)
	return Vector2(1.0-slope,turf+spine*crest+folds*8.0*slope)
