extends RefCounted
## The crown starts broad at the southern end, then winds between two
## fluted cliff faces. The inner width is independent of the talus below.
static func reach() -> Rect2:
	return Rect2(-240,-480,480,960)

static func terrace(x: float, z: float) -> Vector2:
	var d := 310.0-z
	var line := 48.0*sin(d*0.011)*sin(d*0.005)
	var across := absf(x-line)
	var cap := 11.0+5.0*cos(d*0.031)+18.0*(1.0-smoothstep(22.0,165.0,d))
	var flutes := sin(z*0.064+x*0.017)+0.54*sin(z*0.123-x*0.056)+0.23*sin(z*0.31)
	var lip := across-cap-1.6*flutes
	var skirt := 101.0+18.0*flutes+14.0*sin(z*0.022)
	var wall := smoothstep(0.0,29.0,lip)*0.58+smoothstep(32.0,skirt,lip)*0.42
	var end := smoothstep(343.0,452.0,absf(z)+across*0.23+flutes*6.0)
	var turf := 3.0*sin(z*0.017)+1.6*cos(z*0.035)+0.4*sin(x*0.091)
	return Vector2((1.0-wall)*(1.0-end),turf+wall*flutes*6.0)
