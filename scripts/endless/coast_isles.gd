extends RefCounted
## Three islands in the sea south of the start (seed 1, wilderness only;
## docs/design/endless-flight/spec-wilderness-demo.md, lane coast): a stamp over
## the land field like the Peak's massif, so the ground, its paint, grass,
## collision, the horizon and the landing all come with it. LandField calls it
## last; `apply` only ever raises the land, and only inside each isle's circle
## (where the isle stands above the sea bed), so all land outside the
## footprints is the field's own.
##
## The GDScript is the only copy: the C++ kernels never see the isles
## (LandField `native_impl_in` is null where they meet a box, as for the Peak),
## and a chunk pays this pass only inside the three circles.
##
##   coast/long    Long Isle: turf, beach, a bluff at its east end, the strip.
##   coast/light   Light Rock: a cliffed table, the lighthouse, a dare of a flat.
##   coast/horn    The Horn: a broken ring of crag round a lagoon, the boat.
##
## Each isle's handle moves it (LayoutOverrides `xform`): origin its centre,
## basis its yaw, +x (`u`) its long axis. `--isles=0` takes them off.

const LayoutOverrides = preload("res://scripts/layout_overrides.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const MedIsland = preload("res://scripts/endless/med_island.gd")

## LandField.SEA_Y (land_field.gd preloads this file).
const SEA_Y := -40.0
const LONG := 0
const LIGHT := 1
const HORN := 2
const SOUND := 3
const MEADOW := 4
const DRUMS := 5
const PARK_DRUMS := ["coast/drums",DRUMS,950.0,1300.0,0.0,192.0]
const PARK_BOX := Rect2(480,300,4050,7110)
var _ridge: RefCounted
var _strand: RefCounted
const DRUMS_SITE := ["coast/drums",DRUMS,2450.0,7350.0,0.0,192.0]
const MEADOW_SITE := ["coast/meadow",MEADOW,2070.0,6505.0,0.0,685.0]
# West and south from the meadow start. The face drops to a tidal inlet.
const FALL_U := 156.0
const FALL_S := 417.0
const FALL_HEIGHT := 69.0
const MEADOW_REEFS := [
	Vector4(-119,304,30,11),Vector4(-85,319,16,6),
	Vector4(36,404,19,8),Vector4(17,387,10,4),
	Vector4(-60,609,56,16),Vector4(0,604,22,7),
]

# --split-coast: the narrow sound looking north towards Light Rock.
const SOUND_SITE := ["coast/sound",SOUND,1460.0,4140.0,0.0,635.0]
# East, north, basal radius, height above water.
const SKERRIES := [
	Vector4(142,216,14,24), Vector4(155,251,11,15),
	Vector4(169,308,21,26), Vector4(209,342,10,12),
	Vector4(268,397,23,39), Vector4(217,433,12,21),
	Vector4(261,514,30,48),
]

## [handle, kind, x, z, yaw degrees (about up), reach m].
const SPOTS := [
	["coast/long",LONG,500.0,3500.0,12.0,860.0],
	["coast/light",LIGHT,2150.0,3250.0,-28.0,560.0],
	["coast/horn",HORN,3250.0,3800.0,200.0,800.0],
]

## Long Isle's strip, in its frame: from u0 to u1, half-width, height over sea.
const STRIP_LONG := [-340.0,250.0,30.0,8.0]
## Light Rock's flat on top (same fields).
const STRIP_LIGHT := [-190.0,70.0,26.0,58.0]
## Where the light stands on Light Rock, in its frame, its level pad's radius
## and the pad's height over the sea (m).
const LIGHT_AT := Vector2(165.0,0.0)
const LIGHT_PAD := 30.0
const LIGHT_TOP := 64.0
## Where the boat lies in the Horn's lagoon, in its frame, and the way her
## bow points (radians about up from +u).
const BOAT_AT := Vector2(70.0,0.0)

var _terraces := false
var _name: PackedStringArray = []
var _kind := PackedInt32Array()
var _cx := PackedFloat64Array()
var _cz := PackedFloat64Array()
var _ca := PackedFloat64Array()
var _sa := PackedFloat64Array()
var _r := PackedFloat64Array()

## What the last `apply` moved: the rise over the land it was on.
var last_lift := 0.0

## The isles for this land, or null: seed 1's wilderness, no `--isles=0`.
## The mediterranean world's one baked island (med_island.gd) takes their
## place there, through the same members.
static func make(land_seed: int, world_id: String) -> RefCounted:
	if world_id == "mediterranean": return MedIsland.make(land_seed)
	if world_id != "stunt_park" and (land_seed != 1 or not world_id in ["wilderness","doors"]): return null
	if "--isles=0" in LaunchArgs.user_args(): return null
	if world_id == "stunt_park": return new(true,true)
	return new(world_id == "wilderness" and "--split-coast" in LaunchArgs.user_args())

func _init(sound := false, park := false) -> void:
	_terraces = sound and "--coast-shelves" in LaunchArgs.user_args()
	var spots := SPOTS + [SOUND_SITE] if sound else SPOTS
	if sound and "--last-meadow" in LaunchArgs.user_args(): spots.append(MEADOW_SITE)
	if sound and "--drums" in LaunchArgs.user_args(): spots.append(DRUMS_SITE)
	if park:
		spots = [SOUND_SITE,MEADOW_SITE,PARK_DRUMS]
		_ridge = preload("res://scripts/endless/world/stunt_park/western_isles.gd").new()
		_strand = preload("res://scripts/endless/world/stunt_park/strand.gd").new()
	for s: Array in spots:
		var a := deg_to_rad(float(s[4]))
		var coded := Transform3D(Basis(Vector3.UP,a),Vector3(float(s[2]),0.0,float(s[3])))
		if LayoutOverrides.deleted(String(s[0])): continue
		var t: Transform3D = LayoutOverrides.xform(String(s[0]),coded)
		var u := t.basis.x.normalized()
		_name.append(String(s[0]))
		_kind.append(int(s[1]))
		_cx.append(t.origin.x)
		_cz.append(t.origin.z)
		_ca.append(u.x)
		_sa.append(u.z)
		_r.append(float(s[5]))

## An isle's centre by handle, Vector2.INF if deleted.
func centre(handle: String) -> Vector2:
	var i := _name.find(handle)
	return Vector2.INF if i < 0 else Vector2(_cx[i],_cz[i])

## The world XZ of (u, v) in the frame of the isle `handle`.
func world(handle: String, u: float, v := 0.0) -> Vector2:
	var i := _name.find(handle)
	if i < 0: return Vector2.INF
	return Vector2(_cx[i]+u*_ca[i]-v*_sa[i],_cz[i]+u*_sa[i]+v*_ca[i])

## The yaw of the isle's +u about up (Basis(Vector3.UP, this) x is +u).
func yaw(handle: String) -> float:
	var i := _name.find(handle)
	return 0.0 if i < 0 else atan2(-_sa[i],_ca[i])

## Whether (x, z) lies inside any isle's circle.
func reaches(x: float, z: float) -> bool:
	if _ridge != null: return PARK_BOX.has_point(Vector2(x,z))
	for i in _r.size():
		var dx := x-_cx[i]
		var dz := z-_cz[i]
		if dx*dx+dz*dz < _r[i]*_r[i]: return true
	return false

## Whether a site of reach `r` at (x, z) keeps clear of every isle.
func clear(x: float, z: float, r := 0.0) -> bool:
	if _ridge != null and PARK_BOX.grow(r).has_point(Vector2(x,z)): return false
	for i in _r.size():
		var dx := x-_cx[i]
		var dz := z-_cz[i]
		var far := _r[i]+r
		if dx*dx+dz*dz < far*far: return false
	return true

## Whether the box (x0, z0)..(x1, z1) meets any isle's circle.
func meets(x0: float, z0: float, x1: float, z1: float) -> bool:
	if _ridge != null: return PARK_BOX.intersects(Rect2(x0,z0,x1-x0,z1-z0),true)
	for i in _r.size():
		var dx := _cx[i]-clampf(_cx[i],x0,x1)
		var dz := _cz[i]-clampf(_cz[i],z0,z1)
		if dx*dx+dz*dz < _r[i]*_r[i]: return true
	return false

## Vector2(world height, meadow) `got` with the isles on it at (x, z).
func apply(got: Vector2, x: float, z: float) -> Vector2:
	last_lift = 0.0
	if _ridge != null and PARK_BOX.has_point(Vector2(x,z)):
		var h: Vector2 = _ridge.surface(x,z)
		if x > 2890.0 and z > 3000.0 and z < 5600.0:
			var beach: Vector2 = _strand.surface(x,z)
			if beach.x > h.x: h = beach
		if h.x+SEA_Y > got.x:
			last_lift = h.x+SEA_Y-got.x
			got = Vector2(h.x+SEA_Y,h.y)
	for i in _r.size():
		var dx := x-_cx[i]
		var dz := z-_cz[i]
		if dx*dx+dz*dz >= _r[i]*_r[i]: continue
		var u := dx*_ca[i]+dz*_sa[i]
		var v := dz*_ca[i]-dx*_sa[i]
		# Off the shore the stamp is a sea bed under the land's own: known
		# without the noise, which is most of a chunk's cost out here.
		if _below(_kind[i],u,v,got.x): continue
		var p: Vector2
		match _kind[i]:
			SOUND:
				p = _sound(u,-v,x,z)
				if _terraces and u > 8.0 and u < 170.0 and v < -130.0 and v > -288.0:
					p = _benches(p,u,-v,x,z)
			MEADOW: p = _last_meadow(-u,v+285.0,x,z)
			LONG: p = _long(u,v,x,z)
			LIGHT: p = _light(u,v,x,z)
			_: p = _horn(u,v,x,z)
		var y := p.x+SEA_Y
		if y > got.x:
			last_lift = y-got.x
			got = Vector2(y,p.y)
	return got

## Whether the isle of `kind` at (u, v) can't rise over `land` (world y): past
## the furthest its noise can push the shore, using the shelf at that shore.
static func _below(kind: int, u: float, v: float, land: float) -> bool:
	var d: float
	match kind:
		DRUMS: return true  # Entirely freestanding, streamed in land_rocks.
		SOUND, MEADOW: return false
		LONG:
			var du := maxf(absf(u)-560.0,0.0)
			d = 251.0-sqrt(du*du+v*v)
		LIGHT:
			d = (240.5-sqrt(u*u/1.7+v*v))*2.2
		_:
			d = (184.5-maxf(absf(sqrt(u*u+v*v)-370.0)-25.8,0.0))*1.6
	if d >= 0.0: return false
	return (d*0.2 if d > -30.0 else -6.0+(d+30.0)*0.65)+SEA_Y <= land

# --- The isles: (height over the sea, meadow) in each one's frame -----------------

# South from the takeoff shelf. The inside of the hook slopes gently to a
# shell beach while the outer edge drops almost vertically into the sea.
func _last_meadow(u: float, s: float, x: float, z: float) -> Vector2:
	var base := 1.0-Vector2((u-8.0)/240.0,(s+76.0)/164.0).length()
	var beach := Vector2(u+107.0,(s-285.0)*0.88).length()-230.0
	var roll := _n(x*0.013,z*0.013)-0.5
	var grit := _n(x*0.052,z*0.052)-0.5
	var inside := beach+roll*5.0+grit*1.4
	# A narrow spine with two grassy shoulders. The outer wall follows
	# its bends, leaving a broad foot on the sheltered side.
	var axis := 226.0+38.0*sin((s-154.0)*0.026)
	var offset := absf(u-axis)
	var outer := lerpf(296.0+17.0*sin(s*0.035),axis+58.0,smoothstep(86.0,201.0,s))-u
	var point := (1.0-Vector2((u-229.0)/82.0,(s-505.0)/108.0).length())*82.0
	var end := 464.0-s+0.31*(u-98.0)+17.0*sin(u*0.057)
	# Clip the far side of the beach ellipse so it opens out to sea.
	var hook := minf(minf(inside,outer),minf(minf(end,s+12.0),u-21.0))
	var weather := (roll*32.0+grit*12.0)*smoothstep(8.0,58.0,inside)
	var d := maxf(maxf(base*164.0,hook),point)+weather
	var cut := absf(s-FALL_S)-17.0-maxf(0.0,FALL_U-u)*0.19
	var alcove := maxf(u-FALL_U+5.0,cut+grit*4.0)
	d = minf(d,alcove)
	var sheltered := (1.0-smoothstep(95.0,186.0,u))*smoothstep(78.0,164.0,s)*(1.0-smoothstep(422.0,519.0,s))
	# Low detached skerries around the outer lip of the cove.
	# Include the outlying pair south of the cape and the 130 m
	# falloff of the surrounding shelf.
	if u < 200.0 and s > 90.0 and s < 800.0 and u > -315.0:
		for r: Vector4 in MEADOW_REEFS:
			var rock_edge := r.z-Vector2(u-r.x,(s-r.y)*1.34).length()+roll*8.0+grit*3.0
			if rock_edge > 0.0 and d <= 0.0:
				return Vector2(r.w*smoothstep(0.0,r.z*0.84,rock_edge),0.6*smoothstep(6.0,r.z,rock_edge))
			d = lerpf(d,maxf(d,rock_edge),smoothstep(-130.0,-68.0,rock_edge))
	if d <= 0.0:
		var lagoon := smoothstep(-195.0,-90.0,d)*sheltered
		# Sweep a deeper tongue into the sandy shelf, keeping the
		# shoreline at zero depth around every reef.
		var channel := smoothstep(0.0,70.0,-d)*(1.0-smoothstep(22.0,94.0,absf(s-268.0-0.4*u+roll*34.0)))
		return Vector2(_shelf(d*lerpf(1.65,0.34+roll*0.16+grit*0.07,lagoon))-channel*3.4,0)
	var crown := 59.0-0.09*u+roll*14.0+grit*2.0
	var lip := smoothstep(-7.0,59.0,s)
	var slope := 10.0+0.036*s+roll*5.0+grit*0.85
	var climb := smoothstep(143.0,512.0,s)
	slope += 49.0*climb*smoothstep(95.0,210.0,u)
	var crest := 1.0-smoothstep(12.0,65.0,offset)
	slope += crest*(19.0+13.0*climb)*smoothstep(74.0,172.0,s)
	var top := lerpf(crown,slope,lip)
	var pad := 1.0-smoothstep(23.0,104.0,Vector2(u-229.0,s-505.0).length())
	top = lerpf(top,111.0,pad)
	# A tilted lawn falling away after the takeoff run.
	var strip := 1.0-smoothstep(0.0,15.0,maxf(absf(s-u*0.27)-4.5,absf(u)-37.0))
	top = lerpf(top,60.0-0.008*u-0.115*s,strip)
	var wall := 17.0+9.0*roll+8.0*grit
	var throat := (1.0-smoothstep(7.0,26.0,absf(s-FALL_S)))*(1.0-smoothstep(5.0,30.0,absf(u-FALL_U)))
	top = lerpf(top,FALL_HEIGHT-0.6+0.11*(u-FALL_U),throat)
	wall = lerpf(wall,5.0,throat)
	var cap := smoothstep(wall*0.61,wall,d)
	var rock := lerpf(_strata(top*clampf(d/wall,0.0,1.0),9.0,0.58,x,z),top,cap)
	var sand := minf(d*0.061,3.2)
	var dunes := smoothstep(28.0,128.0,d)
	var bay := smoothstep(39.0,125.0,s)*(1.0-smoothstep(385.0,485.0,s))*(1.0-smoothstep(182.0,259.0,u))
	bay *= smoothstep(0.0,22.0,cut)
	# Lower the inside shoulder towards the beach on the near bend.
	var fold := 1.0-smoothstep(0.0,57.0,absf(s-308.0+grit*24.0))
	bay *= smoothstep(11.0,49.0,offset+roll*18.0+fold*11.0)
	return Vector2(lerpf(rock,lerpf(sand,top,dunes),bay),lerpf(cap,smoothstep(20.0,55.0,d),bay))

# Two sloping turf caps. The inshore faces share a straight fault,
# with a longer run of slumped rock around the exposed eastern point.
func _sound(u: float, s: float, x: float, z: float) -> Vector2:
	var d: float
	var top: float
	var wall: float
	if u < 5.0:
		var cape := 1.0-Vector2((u+168.0)/215.0,(s-105.0)/317.0).length()
		var recess := 13.0*smoothstep(16.0,97.0,s)+10.0*smoothstep(97.0,134.0,s)
		recess *= 1.0-smoothstep(155.0,316.0,s)
		d = minf(cape*215.0,-u-6.0-3.2*sin(s*0.038)-recess)
		top = 81.0+0.046*s-0.054*u+9.0*smoothstep(216.0,353.0,s)
		top += 23.0*smoothstep(49.0,154.0,-u)*(1.0-smoothstep(119.0,249.0,s))
		wall = 12.0
		if _ridge != null:
			# The outer face runs along the fault, breaking west in a
			# pair of stepped points. Retain the arch and slit to the east.
			var seaward := smoothstep(140.0,284.0,-u)
			var rake := s-0.47*u
			var joint := sin(rake*0.033)+0.43*sin(rake*0.068+1.3)
			d += seaward*(joint*29.0+(_n(x*0.021,z*0.021)-0.5)*29.0)
			top += seaward*(9.0*joint+15.0*sin(rake*0.014))
			wall += seaward*(14.0+8.0*joint)
	else:
		var outer := 129.0-0.12*(s-224.0)-0.0017*(s-275.0)*(s-275.0)
		var fault := 14.0+2.0*sin(s*0.072)+14.0*(1.0-smoothstep(217.0,312.0,s))
		var point := 212.0-0.47*(u-60.0)+0.18*absf(u-68.0)
		d = minf(minf(u-fault,outer-u),minf(s-point,398.0-s))
		top = 84.0+0.18*(s-220.0)-0.21*(u-24.0)
		wall = 14.0+17.0*smoothstep(34.0,88.0,u)+34.0*(1.0-smoothstep(200.0,279.0,s))
		if u > 100.0:
			for rock: Vector4 in SKERRIES:
				if absf(u-rock.x)>rock.z+42.0 or absf(s-rock.y)>rock.z+42.0: continue
				var r := rock.z-Vector2(u-rock.x,(s-rock.y)*0.80).length()
				if r <= d: continue
				d = r
				top = rock.w
				wall = rock.z*0.94
	if d < -62.0: return Vector2(-INF,0)
	var warp := (_n(x*0.049,z*0.049)-0.5)*9.0+(_n(x*0.14,z*0.14)-0.5)*4.0
	d += warp+(_n(x*0.014,z*0.014)-0.5)*minf(23.0,absf(u)*0.24)
	if d <= 0.0: return Vector2(_shelf(d*3.6),0)
	top += (_n(x*0.013,z*0.013)-0.5)*9.0+(_n(x*0.036,z*0.036)-0.5)*2.3
	if u > 5.0 and u < 117.0 and s < 325.0:
		var ridge := 1.0-absf(2.0*_n(x*0.052,z*0.028)-1.0)
		d += (ridge-0.5)*minf(d*0.85,13.0)*(1.0-smoothstep(90.0,117.0,u))*(1.0-smoothstep(290.0,325.0,s))
	var lip := smoothstep(wall*0.78,wall+3.0,d)
	var y := _strata(top*pow(clampf(d/wall,0.0,1.0),1.18),10.0,0.64,x,z)
	if u > 5.0 and u < 116.0 and s < 285.0:
		var apron := (1.0-smoothstep(203.0,285.0,s))*smoothstep(5.0,28.0,u)*(1.0-smoothstep(90.0,116.0,u))
		y = lerpf(y,_strata(y,22.0,0.78,x,z),apron)
	var result := Vector2(lerpf(y,top,lip),lip*0.97)
	if _ridge != null and u < -185.0:
		var shelf := smoothstep(185.0,294.0,-u)*(0.5+0.5*sin(s*0.037+u*0.014))
		var shoulder := 0.47*clampf(d/17.0,0.0,1.0)+0.53*smoothstep(43.0,68.0,d)
		var cut := _strata(top*shoulder,8.0,0.62,x,z)
		var flat := smoothstep(15.0,21.0,d)*(1.0-smoothstep(39.0,47.0,d))
		result = result.lerp(Vector2(cut,maxf(flat,smoothstep(60.0,72.0,d))*0.97),shelf)
	return result

# Beds breaking south from the point. Depth is positive inside a bed and
# negative out at sea. Preserve the underwater slope to either side.
func _bench(land: Vector2, depth: float, cap: float, wall: float, x: float, z: float) -> Vector2:
	if depth <= -12.0: return land
	if depth <= 0.0:
		var bed := _shelf(depth*3.6)
		if bed <= land.x: return land
		return Vector2(lerpf(maxf(land.x,-100.0),bed,smoothstep(-12.0,-7.0,depth)),0.0)
	if land.x >= cap: return land
	var rise := cap*clampf(depth/wall,0.0,1.0)
	# Roll the lip over several terrain samples so individual triangles
	# do not carry points of grass down an otherwise sheer wall.
	var turf := smoothstep(wall-7.0,wall,depth)
	var h := lerpf(_strata(rise,8.0,0.50,x,z),cap,turf)
	return Vector2(h,turf) if h > land.x else land

func _benches(land: Vector2, u: float, s: float, x: float, z: float) -> Vector2:
	var fold := _n(x*0.024,z*0.034)-0.5
	var edge := 9.0*fold+2.3*(_n(x*0.098,z*0.098)-0.5)
	# The low spur falls away to the skerries. Cut two bays out of its toe.
	var toe := Vector2(u-clampf(u,79.0,111.0),s-196.0+0.44*(u-90.0))
	var low := 25.0-toe.length()+edge
	low -= 9.0*(1.0-smoothstep(0.0,14.0,absf(u-97.0)))
	low -= 13.0*smoothstep(110.0,134.0,u)
	land = _bench(land,low,23.0-0.32*(u-90.0)+0.20*(s-177.0)+5.0*fold,10.0,x,z)
	# The middle bed has a shallow crossfall. Steepen its two shoulders
	# outside the wheel track and taper the west tip back into the fault.
	var front := 174.0+0.39*maxf(65.0-u,0.0)+0.36*maxf(u-102.0,0.0)
	front += 8.0*(1.0-smoothstep(0.0,17.0,absf(u-80.0)))
	var west := 29.0+0.74*maxf(211.0-s,0.0)
	var east := 131.0-0.39*absf(215.0-s)
	var mid := minf(minf(u-west,east-u),minf(s-front,249.0-s))+edge
	var shoulder := smoothstep(4.0,18.0,absf(s-201.0))
	var crown := 48.0-0.036*(u-76.0)+0.025*(s-201.0)
	crown += shoulder*(4.0*fold+0.19*(s-201.0)-0.13*(u-75.0))
	land = _bench(land,mid,crown,11.0,x,z)
	# High tongue tapers toward the channel and exposes the eastern wall.
	var tongue := Vector2(u-clampf(u,49.0,73.0),s-237.0+0.24*(u-62.0))
	var high := 23.0-tongue.length()+edge-0.30*maxf(60.0-u,0.0)
	return _bench(land,high,66.0-0.23*(u-47.0)+0.10*(s-222.0)+3.7*fold,10.0,x,z)

## Long Isle: beach, a low turf back, the strip down it, a bluff at the east.
func _long(u: float, v: float, x: float, z: float) -> Vector2:
	var l := 560.0
	var taper := 0.72+0.28*cos(clampf(u/l,-1.0,1.0)*PI*0.5)
	var warp := (_n(x*0.006,z*0.006)-0.5)*120.0+(_n(x*0.021,z*0.021)-0.5)*42.0
	var du := maxf(absf(u)-l,0.0)
	var d := 170.0*taper+warp-sqrt(du*du+v*v)
	var y := _shelf(d)
	if d > 0.0:
		y = lerpf(d*0.075,9.0+(_n(x*0.011,z*0.011)-0.5)*7.0,smoothstep(38.0,110.0,d))
		# The bluff: the land heaps up to a cliffed east end.
		var bluff := smoothstep(290.0,470.0,u)*smoothstep(8.0,44.0,d)
		y += bluff*(30.0+18.0*_n(x*0.014,z*0.014))
	var m := smoothstep(34.0,84.0,d)*(1.0-0.45*smoothstep(330.0,430.0,u))
	var s := _strip(u,v,STRIP_LONG)
	return Vector2(lerpf(y,float(STRIP_LONG[3]),s),maxf(m,s))

## Light Rock: sheer sides, a turf cap sloping up to the light.
func _light(u: float, v: float, x: float, z: float) -> Vector2:
	var warp := (_n(x*0.012,z*0.012)-0.5)*72.0+(_n(x*0.043,z*0.043)-0.5)*26.0
	# Buttresses and gullies down the cliff, so it is broken rock, not a lump.
	warp += (1.0-absf(2.0*_n(x*0.075,z*0.075)-1.0))*11.0+(_n(x*0.19,z*0.19)-0.5)*5.0
	var e := sqrt(u*u/1.7+v*v)
	var d := 178.0+warp-e
	var y := _shelf(d*2.2)
	if d > 0.0:
		var top := 58.0+6.0*smoothstep(70.0,160.0,u)+(_n(x*0.017,z*0.017)-0.5)*5.0
		y = _strata(top*smoothstep(0.0,17.0,d),6.5,0.55,x,z)
		y = maxf(y,top*smoothstep(14.0,20.0,d))
	var m := smoothstep(20.0,44.0,d)*0.8
	var s := _strip(u,v,STRIP_LIGHT)*smoothstep(14.0,30.0,d)
	y = lerpf(y,float(STRIP_LIGHT[3]),s)
	m = maxf(m,s)
	# The light's pad: level, bare of trees.
	var off := Vector2(u,v).distance_to(LIGHT_AT)
	var pad := 1.0-smoothstep(LIGHT_PAD,LIGHT_PAD+24.0,off)
	return Vector2(lerpf(y,LIGHT_TOP,pad),m*smoothstep(LIGHT_PAD,LIGHT_PAD+30.0,off))

## The Horn: a broken ring of crag open along +u, its tall end at -u.
func _horn(u: float, v: float, x: float, z: float) -> Vector2:
	var r := sqrt(u*u+v*v)
	var a := absf(atan2(v,u))
	var warp := (_n(x*0.009,z*0.009)-0.5)*95.0+(_n(x*0.031,z*0.031)-0.5)*34.0
	var big := smoothstep(1.2,2.9,a)
	var wall := 62.0+58.0*big
	var d := wall+warp-absf(r-(370.0+warp*0.4))
	# The mouth, the wall's ends thinning to horns.
	d = minf(d,(a-0.62)*r*0.8+warp*0.45)
	if d <= 0.0: return Vector2(_shelf(d*1.6),0.0)
	var crest := 1.0-absf(2.0*_n(x*0.0085,z*0.0085)-1.0)
	var h := (46.0+105.0*big)*(0.62+0.62*crest)
	var y := h*pow(clampf(d/(wall*0.62),0.0,1.0),0.8)
	y += (_n(x*0.05,z*0.05)-0.5)*7.0*smoothstep(0.0,18.0,d)
	return Vector2(_strata(y,8.0,0.6,x,z),0.0)

## Whether (x, z) lies on or by an isle's strip, kept open of trees.
func open_at(x: float, z: float) -> bool:
	if _ridge != null and PARK_BOX.has_point(Vector2(x,z)): return true
	for i in _r.size():
		if _kind[i] == HORN: continue
		var dx := x-_cx[i]
		var dz := z-_cz[i]
		if dx*dx+dz*dz >= _r[i]*_r[i]: continue
		if _kind[i] in [SOUND, MEADOW, DRUMS]: return true
		var f: Array = STRIP_LONG if _kind[i] == LONG else STRIP_LIGHT
		if _strip(dx*_ca[i]+dz*_sa[i],dz*_ca[i]-dx*_sa[i],f) > 0.0: return true
	return false

## The sea bed's shelf off a shore `d` m inland (negative out to sea).
static func _shelf(d: float) -> float:
	return d*0.2 if d > -30.0 else -6.0+(d+30.0)*0.65

## How much of the strip `f` covers (u, v): 1 on it, easing to 0 round it.
static func _strip(u: float, v: float, f: Array) -> float:
	var along := 1.0-smoothstep(0.0,60.0,maxf(float(f[0])-u,u-float(f[1])))
	return along*(1.0-smoothstep(float(f[2]),float(f[2])+32.0,absf(v)))

## `y` stepped into beds of `bed` m, `k` of the way, the beds tilted a little.
func _strata(y: float, bed: float, k: float, x: float, z: float) -> float:
	var t := y+(x*0.018+z*0.011)+(_n(x*0.008,z*0.008)-0.5)*5.0
	var f := t/bed
	var flat := (floorf(f)+smoothstep(0.65,1.0,f-floorf(f)))*bed
	return lerpf(y,flat-(t-y),k)

## Value noise 0..1, deterministic (integer hash, no float maths of the libm).
static func _n(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x-ix
	var fz := z-iz
	var ux := fx*fx*(3.0-2.0*fx)
	var uz := fz*fz*(3.0-2.0*fz)
	# `_h` four times over, written out: this is the isles' hottest line.
	var k0 := ix*374761393+iz*668265263
	var k1 := k0+374761393
	var k2 := k0+668265263
	var k3 := k2+374761393
	k0 = (((k0&0xFFFFFFFF)^((k0&0xFFFFFFFF)>>13))*1274126177)&0xFFFFFFFF
	k1 = (((k1&0xFFFFFFFF)^((k1&0xFFFFFFFF)>>13))*1274126177)&0xFFFFFFFF
	k2 = (((k2&0xFFFFFFFF)^((k2&0xFFFFFFFF)>>13))*1274126177)&0xFFFFFFFF
	k3 = (((k3&0xFFFFFFFF)^((k3&0xFFFFFFFF)>>13))*1274126177)&0xFFFFFFFF
	var a := float((k0^(k0>>16))&0xFFFF)
	var b := float((k2^(k2>>16))&0xFFFF)
	a += (float((k1^(k1>>16))&0xFFFF)-a)*ux
	b += (float((k3^(k3>>16))&0xFFFF)-b)*ux
	return (a+(b-a)*uz)/65535.0

static func _h(ix: int, iz: int) -> float:
	var k := (ix*374761393+iz*668265263) & 0xFFFFFFFF
	k = ((k^(k>>13))*1274126177) & 0xFFFFFFFF
	return float((k^(k>>16)) & 0xFFFF)/65535.0

# --- The land's arrays ------------------------------------------------------------

## The isles' pass over a chunk's arrays (LandField.build_chunk's): heights,
## then the normals and colours round what moved, the skirt's copies.
func apply_chunk(field: Object, impl: Object, made: Dictionary, x0: float, z0: float, step: float, cells: int, skirt_drop: float) -> void:
	var n := cells+1
	var w := n+2
	var heights: PackedFloat32Array = made.heights
	var hs := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var mv := PackedByteArray()
	hs.resize(w*w)
	ms.resize(w*w)
	mv.resize(w*w)
	var any := false
	for j in w:
		for i in w:
			var x := x0+(i-1)*step
			var z := z0+(j-1)*step
			var k := j*w+i
			var inner := i >= 1 and i <= n and j >= 1 and j <= n
			if not reaches(x,z):
				hs[k] = heights[(j-1)*n+i-1] if inner else float(impl.height(x,z))
				continue
			var base := heights[(j-1)*n+i-1] if inner else float(impl.height(x,z))
			var got := apply(Vector2(base,0.0),x,z)
			hs[k] = got.x
			ms[k] = got.y
			if last_lift > 0.0:
				mv[k] = 1
				any = any or inner
	if not any: return
	var verts: PackedVector3Array = made.verts
	var normals: PackedVector3Array = made.normals
	var colours: PackedColorArray = made.colours
	var carved: PackedByteArray = made.carved
	var river: PackedFloat32Array = made.river
	# The vertices the paint is asked for: all that moved or touch one that did.
	var xs := PackedFloat64Array()
	var zs := PackedFloat64Array()
	var ys := PackedFloat32Array()
	var ups := PackedFloat32Array()
	var mds := PackedFloat32Array()
	var ids := PackedInt32Array()
	for j in n:
		for i in n:
			var k := (j+1)*w+i+1
			if mv[k]+mv[k-1]+mv[k+1]+mv[k-w]+mv[k+w] == 0: continue
			var v := j*n+i
			var y := hs[k]
			var nrm := Vector3(hs[k-1]-hs[k+1],2.0*step,hs[k-w]-hs[k+w]).normalized()
			normals[v] = nrm
			if mv[k] == 0:
				continue
			heights[v] = y
			verts[v] = Vector3(i*step,y,j*step)
			xs.append(x0+i*step)
			zs.append(z0+j*step)
			ys.append(y)
			ups.append(nrm.y)
			mds.append(ms[k])
			ids.append(v)
			# No river; the rock's groove and crest from the slope.
			river[v*3] = 1000.0
			river[v*3+1] = 0.0
			river[v*3+2] = SEA_Y-100.0
			var rough := _n((x0+i*step)*0.07,(z0+j*step)*0.07)
			carved[v*4] = int(clampf(rough*1.4-0.2,0.0,1.0)*255.0)
			carved[v*4+1] = int(clampf(1.2-rough*1.4,0.0,1.0)*255.0)
	if not ids.is_empty():
		var cs: PackedColorArray = field.colours(xs,zs,ys,ups,mds)
		for q in ids.size():
			var c := _weather(cs[q],ups[q],xs[q],ys[q],zs[q])
			c.a = mds[q]
			colours[ids[q]] = c
	for e in 4:
		for t in n:
			var from: int = t if e == 0 else (t*n+cells if e == 1 else (cells*n+t if e == 2 else t*n))
			var k := ((from/n)+1)*w+(from%n)+1
			if mv[k]+mv[k-1]+mv[k+1]+mv[k-w]+mv[k+w] == 0: continue
			var sv := n*n+e*n+t
			verts[sv] = verts[from]-Vector3(0.0,skirt_drop,0.0)
			normals[sv] = normals[from]
			colours[sv] = colours[from]
			for q in 4: carved[sv*4+q] = carved[from*4+q]
			river[sv*3] = river[from*3]
			river[sv*3+1] = -river[from*3+1]
			river[sv*3+2] = river[from*3+2]
	made.heights = heights
	made.verts = verts
	made.normals = normals
	made.colours = colours
	made.carved = carved
	made.river = river

## The field's colour `c` on bare stone: cold grey-black beds with pale salt
## streaks, away from the field's warm rock, which on sheer cliffs reads soft.
func _weather(c: Color, up: float, x: float, y: float, z: float) -> Color:
	var bare := 1.0-smoothstep(0.55,0.85,up)
	if bare <= 0.0: return c
	var bed := 0.5+0.5*sin((y+(x*0.018+z*0.011))*1.9+_n(x*0.02,z*0.02)*5.0)
	var streak := pow(_n(x*0.11,z*0.11),3.0)*smoothstep(-2.0,10.0,y-SEA_Y)
	var stone := Color(0.20,0.21,0.23).lerp(Color(0.36,0.35,0.34),bed)
	stone = stone.lerp(Color(0.62,0.60,0.56),streak*0.8)
	# The tide's black band at the foot.
	stone = stone.lerp(Color(0.07,0.075,0.07),1.0-smoothstep(1.0,4.5,y-SEA_Y))
	return c.lerp(stone,0.85*bare)

## The isles' pass over LandField.grid's arrays (the grass's, the horizon's).
func apply_grid(got: Dictionary, x0: float, z0: float, step: float, nx: int, nz: int, pad: int) -> void:
	var hs: PackedFloat32Array = got.heights
	var ms: PackedFloat32Array = got.get("meadows",PackedFloat32Array())
	var rs: PackedFloat32Array = got.get("river",PackedFloat32Array())
	for j in nz:
		for i in nx:
			var x := x0+(i-pad)*step
			var z := z0+(j-pad)*step
			if not reaches(x,z): continue
			var k := j*nx+i
			var y := apply(Vector2(hs[k],ms[k] if not ms.is_empty() else 0.0),x,z)
			if last_lift <= 0.0: continue
			hs[k] = y.x
			if not ms.is_empty(): ms[k] = y.y
			if not rs.is_empty(): rs[k] = 1000.0
	got.heights = hs
	if not ms.is_empty(): got.meadows = ms
	if not rs.is_empty(): got.river = rs
