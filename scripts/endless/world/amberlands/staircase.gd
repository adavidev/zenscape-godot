extends RefCounted
## Four broad landings descending north, with a staggered rim and angled
## lips so approaching off the centre line changes the available rollout.
static func reach() -> Rect2:
	return Rect2(-280,-490,560,980)

static func terrace(x: float, z: float) -> Vector2:
	var d := 310.0-z
	var spine := 42.0*sin(d*0.015)-19.0*sin(d*0.031)
	var flutes := sin(z*0.061-x*0.048)+0.52*sin(x*0.16+z*0.108)+0.21*cos(z*0.215)
	var side := absf(x-spine)-80.0-25.0*cos(d*0.023)-7.0*flutes
	var wall := smoothstep(0.0,38.0,side)*0.73+smoothstep(38.0,87.0,side)*0.27
	var end := smoothstep(363.0,459.0,absf(z)+0.25*absf(x)+flutes*6.0)
	var path := d+12.0*sin(x*0.053)+flutes*2.0
	var drop := 35.0*smoothstep(83.0,95.0,path+x*0.21)
	drop += 43.0*smoothstep(260.0,273.0,path-x*0.27)
	drop += 28.0*smoothstep(474.0,485.0,path+x*0.31)
	var turf := 0.95*cos(z*0.027)+0.84*sin(x*0.04)
	return Vector2((1.0-wall)*(1.0-end),turf-drop+wall*flutes*5.0)
