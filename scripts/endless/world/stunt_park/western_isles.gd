extends RefCounted
## Western Isles, north to south. Each cross-section gives Z, the X of
## the two shores, then the altitude of the Atlantic rim above the sea.
## Narrower promontories, faults and the sea loch cut into this spine.
const PROFILES := [
	Vector4(480,2050,1920,27), Vector4(620,1730,2290,44),
	Vector4(760,1690,2670,65), Vector4(925,1450,2600,87),
	Vector4(1070,1500,2860,106), Vector4(1250,1290,3030,134),
	Vector4(1450,1350,2810,116), Vector4(1640,1580,3140,122),
	Vector4(1820,1810,3360,69), Vector4(2050,1520,3300,98),
	Vector4(2250,1390,3480,82), Vector4(2480,1570,3280,70),
	Vector4(2740,1340,3500,46), Vector4(2950,1480,3290,69),
	Vector4(3140,1260,3010,94), Vector4(3250,1370,3280,81),
	Vector4(3450,1710,3230,77), Vector4(3650,1620,3300,45),
	Vector4(3800,1545,3270,61), Vector4(3910,1542,3290,57),
	Vector4(4080,1650,3240,71), Vector4(4260,1580,3260,100),
	Vector4(4460,1730,3290,73), Vector4(4700,1540,3240,99),
	Vector4(4850,1610,3280,122), Vector4(5020,1920,3260,83),
	Vector4(5220,1730,3040,62), Vector4(5370,1520,2760,72),
	Vector4(5540,1640,2860,46), Vector4(5690,1540,2590,35),
	Vector4(5890,1730,2640,67), Vector4(6050,1770,2340,53),
	Vector4(6150,1970,2270,42), Vector4(6230,2160,2010,17)
]

# Shared immutable samples at four-metre intervals let chunks, grass and
# flight resolve the same edge without searching the sections per vertex.
static var _shore := _sections()
static var _noise := _make_noise()

# Worn turf across the meadow and out the breach. Keep the blades
# between tracks where the grade allows. See endless_ground.gdshader.
static func clear_track(grid: Dictionary,x0: float,z0: float,n: int,pad: int) -> void:
	if x0-pad+n < 1510 or x0-pad > 1936 or z0-pad+n < 1218 or z0-pad > 1278: return
	var bare: PackedFloat32Array = grid.river
	for i in n:
		var t := (x0-pad+i-1554.0)/196.0
		if t < -0.15 or t > 1.80: continue
		var bend := 1230.0+7.0*sin(t*TAU)+34.0*smoothstep(0.94,1.99,t)
		var middle := bend-z0+pad
		for j in range(maxi(0,floori(middle)-2),mini(n,ceili(middle)+3)):
			if absf(absf(j-middle)-1.18) < 0.83: bare[j*n+i] = -1.0
	grid.river = bare

static func _sections() -> PackedVector3Array:
	var rows := PackedVector3Array()
	var i := 0
	for z in range(480,6231,4):
		while z > PROFILES[i+1].x: i += 1
		var a: Vector4 = PROFILES[i]
		var b: Vector4 = PROFILES[i+1]
		var pre: Vector4 = PROFILES[maxi(0,i-1)]
		var post: Vector4 = PROFILES[mini(PROFILES.size()-1,i+2)]
		var q := a.cubic_interpolate(b,pre,post,(z-a.x)/(b.x-a.x))
		rows.append(Vector3(q.y,q.z,q.w))
	return rows

static func _make_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = 34779
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	return noise

func surface(x: float, z: float) -> Vector2:
	if x < 650.0 or x > 3890.0 or z < 390.0 or z > 7320.0: return Vector2(-INF,0)
	var at := clampf((z-480.0)*0.25,0.0,_shore.size()-1.001)
	var edges := _shore[int(at)].lerp(_shore[int(at)+1],at-floorf(at))
	var west := x-edges.x
	var east := edges.y-x
	var raw := minf(minf(west,east),minf(z-500.0,6180.0-z))
	if z > 6070.0 and z < 7310.0 and x > 1800.0 and x < 3110.0:
		var tide := preload("res://scripts/endless/world/stunt_park/low_tide.gd").surface(x,z,_noise)
		if raw < -180.0: return tide
		var land := _spine(x,z,west,east,raw,edges.z)
		return tide if tide.x > land.x else land
	if raw < -180.0: return _outliers(x,z)
	return _spine(x,z,west,east,raw,edges.z)

func _spine(x: float,z: float,west: float,east: float,raw: float,altitude: float) -> Vector2:
	# The larger ravines turn obliquely across the coast. Small fractures
	# wander independently, leaving short vertical faces between shelves.
	var broad := _noise.get_noise_2d(x*0.0028+(z-3000.0)*0.0014,z*0.0036)
	var fold := _noise.get_noise_2d(x*0.007+z*0.004,z*0.009)
	var fine := _noise.get_noise_2d(x*0.043,z*0.043)
	var edge := broad*48.0+fold*23.0+fine*5.0
	# Keep a continuous seam on the inshore flank of the Split and
	# leave room for the other side of the Strand to descend to sand.
	var split := 1.0-smoothstep(95.0,290.0,absf(z-3860.0))
	var strand := smoothstep(3230.0,3550.0,z)*(1.0-smoothstep(4930.0,5280.0,z))
	var d := raw+edge*(1.0-0.77*(split if west < east else strand))
	# Keep the seabed continuous through all three mouths. The placed
	# rock shell supplies the daylight opening and the overhanging land.
	var cleft := 0.0
	if x < 1740.0 and z > 1010.0 and z < 1710.0:
		var v := z-1400.0
		var u := x-1500.0
		var pool := Vector2(u+0.17*v,v*1.16).length()-124.0
		var through := absf(u+60.0+5.0*sin(v*0.046))-lerpf(53.0,42.0,smoothstep(-136,60,v))
		var west_gate := maxf(u,absf(v-26.0+4.0*sin(u*0.05))-43.0)
		var cut := minf(pool,minf(through,west_gate))+fold*6.0+fine*2.0
		cleft = (1.0-smoothstep(18.0,60.0,cut))*smoothstep(-390.0,-339.0,v)*(1.0-smoothstep(250.0,307.0,v))
		d = lerpf(d,minf(d,cut),cleft)
	# A short sound exposes the end of the eastern shelf. Two skewed
	# ribs break the water off its foot.
	if x>2700.0 and z>1810.0 and z<2920.0:
		var inlet := smoothstep(1810,2310,z)*(1.0-smoothstep(2620,2920,z))
		var front := 3000.0-126.0*smoothstep(2310,2600,z)+33.0*sin(z*0.023)
		var coast := front-x+42.0*broad+17.0*fold+4.0*fine
		d = lerpf(d,minf(d,coast),inlet)
		var u := x-3090.0+(z-2410.0)*0.49
		var rib := 55.0-Vector2(u,(z-2410.0)*0.63).length()
		var tip := 32.0-Vector2(u-62.0,(z-2230.0)*0.78).length()
		var islet := maxf(rib,tip)+5.0*fold+3.0*fine
		if islet>0.0 and d<0.0:
			var cap := clampf(islet*0.046,0,1)
			return Vector2((24.0+0.18*islet+6.0*broad+1.1*fine)*cap*smoothstep(0.0,18.0,-d),0.9*cap)
		d = maxf(d,minf(0.0,islet))
	var hollow := 0.0
	if z > 2650.0 and z < 3650.0 and x > 2050.0:
		# A brackish basin in the saddle immediately north of the Strand.
		var c := Vector2(x-2650.0,z-3120.0)
		var inlet := Vector2(c.x+0.42*c.y,c.y*1.56).length()-296.0+edge*0.85
		var throat := absf(c.y-9.0*sin(c.x*0.013))-100.0+fold*13.0
		inlet = minf(inlet,maxf(throat,30.0-c.x))
		var stack := 27.0-Vector2(c.x-38.0,(c.y-27.0)*1.45).length()+fine*4.5
		if stack > 0.0: return Vector2(14.0*smoothstep(0.0,23.0,stack),0.4)
		inlet = maxf(inlet,stack*1.7)
		hollow = (1.0-smoothstep(0.0,216.0,inlet))*(1.0-smoothstep(3150.0,3290.0,x))
		d = minf(d,inlet)
	# The west cleft opens into the tidal basin. Flare both approaches,
	# leaving two opposing noses of rock in the middle of the turn.
	var gorge := INF
	if z > 2730.0 and z < 3510.0 and x < 2630.0:
		var bend := 82.0*sin((x-1300.0)*TAU/1080.0)
		var mouth := 1.0-smoothstep(1260.0,1570.0,x)
		var pool := smoothstep(2140.0,2540.0,x)
		var axis := 3120.0+bend*(1.0-pool)
		var width := 61.0+64.0*mouth+45.0*pool+9.0*cos((x-1810.0)*0.012)
		gorge = absf(z-axis)-width+fold*10.0+fine*4.5
		d = minf(d,gorge)

	# A broad sound at the southern saddle. Unequal capes shelter the
	# meadow, with a low notch beyond the freestanding arch.
	var sound := INF
	if z > 5100.0 and z < 6070.0:
		var cape := sin((x-1800.0)*0.009)
		var north := 5410.0+57.0*cape+edge*0.7-80.0*smoothstep(2390.0,2810.0,x)
		var south := 5910.0+42.0*sin(x*0.013)+edge*0.5
		sound = maxf(north-z,z-south)
		d = minf(d,sound)
	if d <= 0.0:
		return Vector2(0.19*d+0.43*minf(0.0,d+30.0),0.0)

	var across := smoothstep(0.0,1.0,west/maxf(1.0,west+east))
	var low := lerpf(25.0,39.0,strand)
	var base := lerpf(altitude,low,across)
	var furrow := absf(broad+fold*0.27)
	var h := base+21.0*broad+7.5*fold+0.87*fine+furrow*11.0
	var along := x+0.43*z+37.0*fold
	if z < 3080.0:
		# Broken Crown on the sea rim, stepping down to a grassy pass.
		var crown := Vector2(x-1650.0,(z-1230.0)*1.08).length()
		var rim_noise := fold*15.0+broad*18.0+fine*3.0
		var shoulder := 1.0-smoothstep(110.0,369.0,crown+rim_noise)
		h += 24.0*shoulder
		# An almost level landing lawn inside the ring, rolling out
		# into the windward slope beyond its collapsed eastern gate.
		var rough := smoothstep(24.0,80.0,absf(z-1230.0))
		var lawn := 164.0+rough*(0.30*broad+0.21*fold+0.10*fine)
		h = lerpf(lawn,h,smoothstep(114.0,258.0,crown+rim_noise*0.4))
		if x > 1750.0:
			var run := smoothstep(1750.0,1880.0,x)*(1.0-smoothstep(1930.0,2160.0,x))
			var lane := 1.0-smoothstep(25.0,112.0,absf(z-1230.0))
			h = lerpf(h,150.0+3.0*broad+1.5*fold,run*lane)
		if z > 1400.0:
			h = _fold(x,z,h,broad,fold,fine)
		# A tilted ridge south of the collapsed roof. The approach is
		# sheltered on one side and open to the Atlantic on the other.
		var bank := Vector2(x-1860.0+0.53*(z-1490.0),(z-1490.0)*1.32)
		var outcrop := 1.0-smoothstep(0.0,214.0,bank.length())
		h = lerpf(h,187.0+8.0*broad+4.0*fold+fine,outcrop)
	else:
		# Three offset scarps, their ends lowered into rolling saddles.
		var prom := 1.0-smoothstep(100.0,540.0,absf(z-3990.0))
		var spur := 1.0-smoothstep(0.0,380.0,absf(along-3840.0))
		h += prom*spur*(62.0+26.0*smoothstep(0.65,0.77,spur))
		var crest := 1.0-smoothstep(25.0,384.0,absf(along-4140.0))
		h += crest*(48.0+45.0*smoothstep(0.69,0.88,crest))*(1.0-smoothstep(160.0,650.0,absf(z-4810.0)))
		var south := 1.0-smoothstep(22.0,300.0,absf(x-2250.0-(z-5630.0)*0.57+fold*32.0))
		h += 51.0*south*(1.0-smoothstep(140.0,490.0,absf(z-5440.0)))
		# A low grassy shoulder disappears into the existing takeoff lawn.
		h = lerpf(h,39.0+7.0*broad+2.0*fold,smoothstep(5860.0,6060.0,z))
		h = lerpf(h,29.0+0.018*(3250.0-x)+6.0*fold+2.0*broad,strand*smoothstep(2820.0,3210.0,x))
	h = lerpf(h,6.0+fold*3.0,hollow)
	# Tuck the remaining land on the western gate shoulders under the
	# vault so narrow slivers of the old cliff cannot pierce its turf.
	var toe := Vector2((x-1360.0)*1.52,z-1380.0).length()
	if toe < 152.0:
		h = lerpf(minf(h,87.0+fold*7.0),h,smoothstep(85.0,152.0,toe))
	var wall := lerpf(31.0,98.0,across)+15.0*broad+10.0*fold
	wall = lerpf(wall,46.0+fold*8.0,split*(1.0-across))
	wall = lerpf(wall,31.0,strand*across)
	wall = lerpf(wall,28.0+4.0*fold,cleft)
	if gorge < 165.0:
		var bluff := (1.0-smoothstep(32.0,165.0,gorge))*(1.0-smoothstep(2080.0,2410.0,x))
		h += bluff*(25.0+14.0*broad+9.0*fold)
		wall = lerpf(wall,16.0+4.0*fold,bluff)
	if sound < 250.0:
		var notch := (1.0-smoothstep(20.0,150.0,absf(x-2130.0+18.0*fold)))
		notch *= 1.0-smoothstep(55.0,250.0,sound)
		h = lerpf(h,9.0+fold*3.0+0.15*sound,notch)
		wall = lerpf(wall,82.0,notch)
	var rim := clampf(d/wall,0.0,1.0)
	var meadow := smoothstep(0.58,1.0,rim)
	# Successive slips expose shelves under the western cliff. Their
	# inshore scarps run out gradually before the cut through the Split.
	if west < 196.0 and z < 5990.0 and west < east:
		var reach := smoothstep(0.1,0.68,sin(z*0.0107+x*0.0041)+0.62*broad)
		reach *= smoothstep(290.0,640.0,absf(z-3860.0))*(1.0-smoothstep(5800.0,5990.0,z))
		reach *= smoothstep(80.0,220.0,east-west)*(1.0-cleft)
		var ledge := maxf(28.0,65.0+fold*19.0+broad*27.0)
		var slip := 0.44+0.08*broad
		# A second set of staggered terraces catches the light on the
		# long south-facing sweep. Leave coves between the shelves.
		if z > 4490.0 and z < 5780.0:
			var band := smoothstep(4490.0,4630.0,z)*(1.0-smoothstep(5620.0,5780.0,z))
			var bench := smoothstep(-0.45,0.48,cos(z*0.031+2.1*broad)+fold)
			reach = maxf(reach,band*bench)
			ledge += band*(23.0*bench+12.0*fine)
			slip += band*(0.13*sin(z*0.043)+0.09*fold)
		var lower := clampf(d/20.0,0.0,1.0)
		var high := clampf((d-ledge)/22.0,0.0,1.0)
		rim = lerpf(rim,slip*lower+(1.0-slip)*high,reach)
		meadow = lerpf(meadow,smoothstep(0.75,1.0,lower),reach)
	var height := maxf(h,5.0)*rim
	if rim < 1.0:
		height += 1.5*sin(height*0.58+x*0.023+z*0.015)*sin(PI*rim)
	return Vector2(height,meadow*0.96)

# Looking north: the stone teeth rise on the left of the green trough.
# The opposite fault has a long, level turf cap with a north-south run.
static func _fold(x: float,z: float,h: float,broad: float,fold: float,fine: float) -> float:
	var envelope := smoothstep(1400.0,1900.0,z)*(1.0-smoothstep(2620.0,3030.0,z))
	var axis := 2460.0+66.0*sin((z-1990.0)*0.007)+35.0*sin((z-2410.0)*0.014)
	var bank := absf(x-axis+15.0*fold)
	var slope := 1.0-smoothstep(10.0,340.0,bank)
	var floor_y := 46.0+(2550.0-z)*0.019+5.0*broad+1.6*fold+0.42*fine
	var y := lerpf(h,floor_y,slope)
	y += 13.0*smoothstep(34.0,142.0,bank)*slope
	# Tilted beds step down from the western ridge into the valley.
	var slip := absf(x-1910.0+(z-2180.0)*0.21+31.0*fold+22.0*broad)
	var shoulder := 1.0-smoothstep(0.0,410.0,slip)
	y += shoulder*86.0
	y += 56.0*(1.0-smoothstep(131.0,160.0,slip+fine*5.3))
	y += 34.0*(1.0-smoothstep(227.0,251.0,slip+fine*6.3-broad*27.0))
	# Low promontories turn the eye into the run. Leave the centre clear.
	var knoll := Vector2(x-2120.0+(z-2690.0)*0.26,(z-2690.0)*1.27).length()+31.0*fold
	y += 51.0*(1.0-smoothstep(52.0,320.0,knoll))
	y += 23.0*(1.0-smoothstep(156.0,181.0,knoll+fine*4.0))
	var spur := Vector2(x-2290.0,(z-2080.0)*0.74).length()
	if spur < 230.0:
		y += 23.0*(1.0-smoothstep(30.0,224.0,spur))
		# The talus is one ridge. The narrow exposed blades above it
		# rise in steps, with a saddle between them.
		var u := x-2270.0+(z-2100.0)*0.37+fine*2.0+fold*4.0
		var v := z-2100.0+fine*1.8
		var bed := Vector2(u-22.0,v*0.39).length()
		y += 28.0*(1.0-smoothstep(7.0,97.0,bed))
		var stone := _fin(u,v,15.0,23.0,131.0)
		stone = maxf(stone,_fin(u+11.0,v-15.0,14.0,22.0,79.0))
		stone = maxf(stone,_fin(u-42.0,v+56.0,12.0,20.0,101.0))
		stone = maxf(stone,_fin(u-9.0,v-26.0,13.0,21.0,50.0))
		# Broken wedges against the feet leave both silhouettes visible
		# on the approach and carry their bedding down to the scree.
		stone = maxf(stone,_fin(u+16.0,v+21.0,12.0,19.0,54.0))
		stone = maxf(stone,_fin(u-58.0,v+37.0,10.0,17.0,49.0))
		stone = maxf(stone,_fin(u-24.0,v-14.0,11.0,17.0,39.0))
		y += stone
	# The southern rim breaks along several short steps, with grass
	# between the cliff bands. Keep a level strip on the crest.
	var cap := Vector2(x-2850.0+0.31*(z-2190.0),(z-2190.0)*0.63)
	var rim := 0.56*cap.length()+0.44*maxf(absf(cap.x),absf(cap.y))
	var r := rim+fold*15.0+fine*4.0+broad*24.0+0.11*cap.y
	var turf := 191.0+0.007*(z-2190.0)+1.85*fold+0.55*fine
	turf = lerpf(191.0,turf,smoothstep(70.0,141.0,cap.length()))
	y += 29.0*(1.0-smoothstep(175.0,334.0,r))
	y += (28.0+14.0*broad)*(1.0-smoothstep(239.0,262.0,r+fold*16.0))
	y += 24.0*(1.0-smoothstep(198.0,217.0,r+7.2*fine-17.0*broad))
	y = lerpf(y,turf,1.0-smoothstep(166.0,190.0,r))
	return lerpf(h,y,envelope)

static func _fin(u: float,v: float,w: float,l: float,height: float) -> float:
	var d := maxf(absf(u)/w,absf(v+u*0.41)/l)
	if d >= 1.0: return 0.0
	var face := 0.44*(1.0-d)+0.56*(1.0-smoothstep(0.48,1.0,d))
	return height*face*(1.0+0.29*u/w+0.15*v/l)

# Small separate remnants of the same folded strata.
const SKERRIES := [
	Vector4(1810,438,37,16), Vector4(1130,1850,52,34),
	Vector4(998,2130,69,54), Vector4(1100,2040,29,24),
	Vector4(952,2760,43,39), Vector4(898,2830,21,17),
	Vector4(1090,4570,27,47),Vector4(1210,4890,47,53),
	Vector4(1120,5090,31,17),Vector4(1150,5740,52,31),
	Vector4(1310,6950,97,26),Vector4(1560,7100,39,13),
	Vector4(3280,990,101,49),Vector4(3470,1120,32,27),
]

static func _outliers(x: float,z: float) -> Vector2:
	if x > 1600.0 and x < 3100.0 and z > 600.0 and z < 6550.0: return Vector2(-INF,0)
	for rock: Vector4 in SKERRIES:
		var dx := x-rock.x
		var dz := z-rock.y
		if absf(dz) > rock.z+38.0 or absf(dx) > rock.z*1.5+38.0: continue
		var p := Vector2((dx+dz*0.39)*0.87,dz*1.34)
		var facet := _noise.get_noise_2d(x*0.038,z*0.042)
		var d := rock.z-p.length()+facet*9.0
		if d < -26.0: continue
		var rim := clampf(d*1.7/rock.z,0.0,1.0)
		var top := rock.w*(1.0+0.27*dx/rock.z)+facet*2.3
		return Vector2(rim*top+minf(0.0,d)*0.34,rim*0.67)
	return Vector2(-INF,0)
