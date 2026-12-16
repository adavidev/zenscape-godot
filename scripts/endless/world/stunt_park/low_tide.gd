extends RefCounted
## South of Last Meadow. Heights here are metres over the fixed Atlantic
## level. The sand, the floods between the bars and the turf all use the
## same surface in the chart, the grass grower and the plane's wheels.
const CENTRE := Vector2(2600,6960)
const HEAD := Vector2(2080,6282)
const TOE := Vector2(2448,6960)
const RUN := TOE-HEAD

# The long, tilted reefs straddle the two tidal channels. X, Z, radius,
# height. Small stones at their feet are part of the placed shore.
const REEFS := [
	Vector4(2014,6673,24,7),Vector4(2045,6660,13,4),Vector4(2078,6649,10,3),
	Vector4(2171,6748,17,6),Vector4(2153,6758,9,3),Vector4(2189,6728,10,2),
	Vector4(2307,6851,15,4),Vector4(2286,6859,8,2),
	Vector4(2374,6512,18,5),Vector4(2400,6504,11,4),
	Vector4(2473,6666,34,13),Vector4(2520,6652,18,6),Vector4(2546,6639,9,3),
	Vector4(2684,6791,16,6),Vector4(2723,6779,27,11),Vector4(2752,6765,9,2),
	Vector4(2760,6880,30,17),Vector4(2797,6870,15,8),Vector4(2831,6865,11,4),
	Vector4(2664,7100,20,8),Vector4(2696,7081,13,6),Vector4(2719,7071,8,3),
	Vector4(2465,7083,29,10),Vector4(2436,7100,12,4),
	Vector4(2231,7039,27,9),Vector4(2195,7051,19,6),Vector4(2160,7062,11,4)]

# Cross-track displacement of the walk from the beach to the west gate.
static func bend(t: float) -> float:
	return 130.0*sin(t*TAU)-17.0*sin(t*TAU*2.0)

static func walk(t: float) -> Vector2:
	return HEAD+t*RUN+Vector2(RUN.y,-RUN.x).normalized()*bend(t)

static func surface(x: float,z: float,noise: FastNoiseLite) -> Vector2:
	var p := Vector2(x,z)
	var broad := noise.get_noise_2d(x*0.008,z*0.007)
	var fold := noise.get_noise_2d(x*0.027+z*0.013,z*0.041)
	var fine := noise.get_noise_2d(x*0.088,z*0.105)
	var q := p-CENTRE
	var t := clampf((p-HEAD).dot(RUN)/RUN.length_squared(),0,1)
	var across := p.distance_to(walk(t))
	var width := 18.0+8.0*sin(22*t+0.2)+6.0*cos(13*t)+broad*10.0
	width += 9.0*smoothstep(0.60,0.77,t)*(1.0-smoothstep(0.77,0.91,t))
	width += 31.0*(1.0-smoothstep(0.07,0.32,t))
	var sand := maxf(width,10.8)-across+fold*2.8+fine*0.87
	# Shallow aprons at both ends. A darker channel loops between the
	# central spit and the broken sandbanks closer to the meadow.
	var shoal := Vector2((x-2350)*0.87,z-6710).length()
	var deep := maxf(0.0,shoal-340.0+broad*68.0)
	var shelf := broad*3.9+fold*0.93+0.25*fine
	var bed := -11.5+shelf-0.086*deep
	# Tidal scour between the banks. Keep the blue channels deep
	# beyond the pale fans at the mouths of the tide pools.
	var channel := absf(x-2450.0-79.0*sin((z-6340)*0.016)+broad*36.0)
	bed -= (11.0+4.0*fold)*(1.0-smoothstep(18.0,151.0,channel))
	bed -= 7.0*smoothstep(6740,7080,z)
	var h := minf(1.55+fold*0.22+fine*0.08,0.156*sand)
	h = maxf(h,bed)
	# Keep the open pool beneath the meadow. Only the broken tip of
	# the sandbank clears the water, farther out towards the walk.
	var back := Vector2(x-2161.0-0.24*(z-6490),z-6490)
	var bar := 25.0-Vector2(back.x+20.0*sin(back.y*0.028),back.y*0.22).length()+broad*15.0+fold*3.2
	h = maxf(h,minf(1.17+0.32*broad,bar*0.088))
	var gut := absf(back.x-74.0-29.0*sin(back.y*0.026))
	h -= 2.25*(1.0-smoothstep(0,42,gut))*(1.0-smoothstep(97,230,absf(back.y)))*smoothstep(25,80,across)
	# Taper the shelf down to deep water before the edge of the stamp.
	var limit := minf(minf(x-1800.0,3110.0-x),minf(z-6070.0,7310.0-z))
	h -= 0.018*pow(maxf(0.0,134.0-limit+25.0*broad),2.0)
	var grass := 0.0
	for reef: Vector4 in REEFS:
		var dx := x-reef.x
		var dz := z-reef.y
		if absf(dx)>reef.z*1.7+24.0 or absf(dz)>reef.z+16.0: continue
		var edge := reef.z-Vector2(dx*0.76,(dz+0.33*dx)*1.27).length()+fold*3.3+fine*1.8
		var crown := clampf(edge/(reef.z*0.59),0,1)
		var rock := minf(edge*0.50,0)+reef.w*crown*(1.0+0.23*broad+0.09*fine)
		if rock>h:
			h = rock
			grass = smoothstep(0.78,1.0,crown)*0.76
	if absf(q.x)>252 or absf(q.y)>198: return Vector2(h,grass)
	# A steep seaward scarp, cut with rough ledges. A lower grass ramp
	# runs up the west side. Keep the high court level under all four walls.
	var r := Vector2(q.x,q.y*1.25).length()
	var out := smoothstep(90,134,r)
	var wind := smoothstep(-102.0,30.0,q.x+0.4*q.y)
	var edge := 152.0-Vector2(q.x+0.18*q.y,q.y*1.27).length()
	edge += 16.0*broad+6.0*fold+3.2*fine+7.0*sin(q.y*0.091)
	var bench := 0.42*smoothstep(-1,17,edge)+0.58*smoothstep(26,55,edge)
	var bank := lerpf(smoothstep(0,58,edge),bench,wind)
	var height := 39.0+out*(3.8*broad+1.3*fold+0.45*fine)
	height = lerpf(39.0,height*bank+minf(edge*0.45,0),smoothstep(90,116,r))
	var track_z := absf(q.y+6.0*sin((q.x+90.0)*0.066))
	var ramp := 1.0-smoothstep(8.0,57.0,track_z)
	if q.x < -90.0:
		var grade := 1.47+37.53*smoothstep(-188.0,-90.0,q.x)
		height = lerpf(height,grade,ramp*smoothstep(-221,-172,q.x))
	if height>h:
		h = height
		grass = smoothstep(3.4,7.0,h)*(1.0-0.42*out*(1.0-bank))
	return Vector2(h,grass)

# Let the wet strand and worn track show through the grass.
static func grass_off(grid: Dictionary,x0: float,z0: float,n: int,pad: int) -> void:
	if z0+n<6280 or z0>7220 or x0+n<1980 or x0>2920: return
	var bare: PackedFloat32Array = grid.river
	var heights: PackedFloat32Array = grid.heights
	for i in n:
		var dx := x0-pad+i-CENTRE.x
		var line := 6.0*sin(minf(dx+90.0,0.0)*0.066)
		for j in n:
			var k := j*n+i
			if heights[k]<-36.55 or (dx>-202 and dx<67 and absf(z0-pad+j-CENTRE.y+line)<2.4):
				bare[k] = -1.0
	grid.river = bare
