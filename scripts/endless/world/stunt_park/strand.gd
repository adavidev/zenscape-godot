extends RefCounted
## The Strand, eastern face of the Western Isles. Distances and heights
## are metres. The sea is zero here, as for the other CoastIsles stamps.

# Exposed rocks along two submerged ribs. Each row gives X, Z, the
# cross-rib radius and the height of the grassy crown.
const NORTH := [
	Vector4(3796,4023,18,5), Vector4(3845,4007,32,10),
	Vector4(3910,3984,58,27), Vector4(3992,3947,80,41),
	Vector4(4071,3909,38,15), Vector4(4160,3886,17,7),
	Vector4(4186,4082,47,22), Vector4(4248,4069,30,11),
	Vector4(4317,4025,14,4)]
const SOUTH := [
	Vector4(3749,4510,15,4), Vector4(3791,4528,38,10),
	Vector4(3847,4544,21,6), Vector4(3971,4592,35,14),
	Vector4(4022,4604,21,7), Vector4(4136,4708,13,4)]
const CROFTS := [
	Vector3(3422,12,4220), Vector3(3391,15,4176),
	Vector3(3414,13,4148), Vector3(3455,9,4228)]

var _wind := FastNoiseLite.new()

func _init() -> void:
	_wind.seed = 3107
	_wind.frequency = 1.0
	_wind.fractal_type = FastNoiseLite.FRACTAL_NONE

func surface(x: float, z: float) -> Vector2:
	if x < 2940.0 or z < 3120.0 or z > 5390.0: return Vector2(-INF,0)
	var broad := _wind.get_noise_2d(x*0.005,z*0.005)
	var fold := _wind.get_noise_2d(x*0.018,z*0.018)
	var rough := _wind.get_noise_2d(x*0.079,z*0.079)
	var s := z-4230.0
	# Cut a bay through the flank. Two unequal scoops leave a little
	# tongue of pale sand near the middle of the landing run.
	var bay := Vector2(x-4420.0,s*1.08).length()-821.0
	bay += 41.0*exp(-s*s/5400.0)+broad*24.0+fold*7.0+rough*1.5
	var edge := 918.0-Vector2(x-3270.0,s*0.97).length()
	edge += broad*85.0+fold*18.0+rough*5.0
	var west := (x-2990.0)*1.8+broad*52.0+fold*18.0
	var d := minf(bay,minf(edge,west))
	# Low machair on the sheltered side, rising to broken bluffs on the
	# exposed coast. The west shoulder overlaps the neighbouring ridge.
	var bluff := smoothstep(382.0,612.0,absf(s)+broad*36.0)
	bluff *= 1.0-smoothstep(-10.0,109.0,edge-bay)
	if d <= 0.0:
		return _shallows(x,z,d,bluff,broad,fold,rough)

	var north := 1.0-smoothstep(44.0,416.0,Vector2(x-3630.0,(z-3525.0)*1.37).length()+fold*19.0)
	var south := 1.0-smoothstep(34.0,340.0,Vector2(x-3420.0,(z-4950.0)*1.32).length()+fold*26.0)
	var rise := smoothstep(0.0,396.0,3540.0-x)
	var turf := 10.0+rise*35.0+maxf(north*82.0,south*44.0)
	turf += (broad*12.0+fold*3.1+rough*0.52)*(0.44+rise+bluff*0.42)
	var cliff := smoothstep(0.0,29.0+fold*11.0,d)
	var lip := turf*cliff
	lip += 1.4*sin(lip*0.57+broad*4.0)*(1.0-cliff)

	# Oblique swales interrupt the dune crest and open small sandy paths.
	var wave := sin(d*0.15+s*0.036+broad*3.0)
	var dune := d+fold*13.0+broad*17.0+wave*4.5
	var lawn := smoothstep(94.0,164.0,dune)
	var sand := minf(3.1,d*(0.024+fold*0.003))
	var crest := (1.0-smoothstep(0.0,43.0,absf(dune-126.0)))
	var y := lerpf(sand,turf,lawn)+crest*(1.7+wave*1.2+fold)
	y = lerpf(y,lip,bluff)
	var grass := lerpf(lawn,cliff,bluff)

	# The hard sand has a shallow fall towards the water. Ease into the
	# adjoining dune rather than cutting a straight edge along the beach.
	var strip := maxf(absf(x-3550.0)-24.0,absf(s)-262.0)
	var free := smoothstep(0.0,34.0,strip)
	y = lerpf(2.12-0.009*(x-3550.0),y,free)
	# Shallow tongues of water reach inland between the runway and
	# the surf. Taper to zero depth where the land meets the sea.
	if x > 3574.0 and absf(s) < 440.0:
		var tongue := absf(d-14.0-broad*9.0-5.0*sin(s*0.047))
		var wet := smoothstep(3574.0,3596.0,x)*smoothstep(0.0,8.0,d)
		wet *= 1.0-smoothstep(300.0,440.0,absf(s))
		y -= wet*(0.47+0.28*fold)*(1.0-smoothstep(0.0,18.0,tongue))
	grass *= free
	# Ease the entire hillside down to a single pasture. Individual
	# foundations follow the grade instead of cutting holes in the dune.
	var home := Vector2(x-3420.0,(z-4192.0)*0.64)
	var pasture := 1.0-smoothstep(47.0,100.0,home.length())
	if pasture > 0.0:
		var grade := 12.1-0.093*home.x+0.37*fold+0.11*rough
		y = lerpf(y,grade,pasture)
		grass = lerpf(grass,1.0,pasture)
		for c: Vector3 in CROFTS:
			var pad := 1.0-smoothstep(9.0,24.0,Vector2(x-c.x,z-c.z).length())
			y = lerpf(y,c.y,pad)
			grass = maxf(grass,pad)
	return Vector2(y,grass)

# Both growers use this grid for bare ground. Keep shell sand clear
# of tall grass, including where the landing run sits above high tide.
static func grass_off(grid: Dictionary, x0: float, z0: float, n: int, pad: int) -> void:
	if x0+n < 3200 or x0 > 4400 or z0+n < 3300 or z0 > 5200: return
	var bare: PackedFloat32Array = grid.river
	var h: PackedFloat32Array = grid.heights
	for j in n:
		var z := z0-pad+j
		for i in n:
			var x := x0-pad+i
			var k := j*n+i
			if h[k]+40.0 < 3.45:
				bare[k] = -1.0
			elif x > 3375.0 and x < 3465.0 and z > 4130.0 and z < 4240.0:
				for c: Vector3 in CROFTS:
					if Vector2(x-c.x,z-c.z).length_squared() < 40.0:
						bare[k] = -1.0
						break
	grid.river = bare

# A winding tidal runnel divides the dry beach from two curling spits.
# The shelf deepens between the rocks and falls away into the sound.
func _shallows(x: float, z: float, d: float, bluff: float, broad: float, fold: float, rough: float) -> Vector2:
	var deep := -d
	var y := -deep*(0.020+bluff*0.46)
	var grass := 0.0
	if x > 3510.0 and z > 3640.0 and z < 4900.0:
		# Work in metres along the bay. Distance to the nearest shore
		# folds over in the middle of the sound and would fork the bars.
		var s := z-4280.0
		var runnel := absf(deep-87.0-fold*10.0-broad*19.0)
		y -= (2.8+1.9*broad)*(1.0-smoothstep(0.0,65.0,runnel))*smoothstep(0.0,35.0,deep)
		var u := x-3770.0-57.0*sin((s+105.0)*0.012)-0.18*s
		var v := x-4050.0+66.0*sin((s-64.0)*0.009)+0.14*s
		var inner := Vector2(u+broad*17.0+fold*5.0,s*0.16).length()
		var outer := Vector2(v+broad*24.0+fold*8.0,(s-30.0)*0.21).length()
		var bar := minf(inner,outer+9.0)
		if bar < 102.0:
			var top := 1.27+fold*0.26-6.4*smoothstep(10.0,102.0,bar)
			var taper := smoothstep(0.0,39.0,deep)*(1.0-smoothstep(74.0,102.0,bar))
			y = lerpf(y,maxf(y,top),taper)
		# Long axes all follow the bedding of each rib. The shallower,
		# sloping ends of the rocks turn into separate topographic reefs.
		var rocks: Array = NORTH if z < 4300.0 else SOUTH
		var rake := -0.45 if z < 4300.0 else 0.35
		for p: Vector4 in rocks:
			var dx := x-p.x
			if absf(dx) > p.z*1.5+75.0: continue
			var ledge := p.z-Vector2(dx*0.86,(z-p.y-dx*rake)*1.18).length()
			ledge += broad*7.0+fold*6.4+rough*2.7
			if ledge <= 0.0:
				y = maxf(y,ledge*0.23)
				continue
			var cap := smoothstep(0.0,p.z*0.58,ledge)
			var h := p.w*(0.86+0.14*broad+0.09*fold-0.15*dx/p.z)
			if h*cap > y:
				y = h*cap
				grass = smoothstep(0.52,1.0,cap)
	# Deepen beyond the skerries along the scalloped shelf break.
	var drop := minf(minf(x-2940.0,4530.0-x),minf(z-3120.0,5390.0-z))
	var reach := broad*105.0+fold*28.0-0.00026*(z-4230.0)*(z-4230.0)
	drop += reach*smoothstep(4130.0,4480.0,x)
	y -= 115.0*(1.0-smoothstep(0.0,150.0,drop))
	return Vector2(y,grass)
