extends RefCounted
## The gorge's tall piers and cliff abutments (loop isle-sets, lane
## gorge-piers; docs/design/isle-kit/spec-isle-sets.md "Round 4 lanes"), in
## the baked isle kit's look: rough coursed blockwork, ragged broken heads,
## ivy hung in curtains. Baked as gorge_<piece>_<variant> (tools/isle_kit.py).
##
## A pier is stacked from sections, each one's origin at the middle of its
## base (kit units; world = kit x 1.6 x the item's scale):
##   pier_footing  -FOOT_DEEP (buried) to FOOT_H, three stages widening down,
##                 cutwaters on its +-Z faces; the shaft stands at FOOT_H.
##   pier_shaft    0 to SHAFT_H, plan SHAFT (x along the run, z across);
##                 stack as many as the height wants, SHAFT_H apart.
##   pier_cap      0 to CAP_H, corbelled out to a bed BED wide; what it
##                 carries stands on y CAP_H (an aqueduct span's origin
##                 there, span_bridge's abutment block on it).
##   pier_top      a ragged broken head, 0 to 3..9, for a pier that carries
##                 nothing now.
## Each section's foot is a string course (STRING tall, STRING_OUT proud of
## the shaft) that hides the joint on the section under it; the top course
## of a section that something stands on grows nothing (no ivy at a joint).
##
## An abutment roots an arch's or a wall's end in a rock face: the face is
## the plane x 0, the masonry stands ABUT_OUT out of it (+X) and runs
## ABUT_IN back into the rock (-X), ABUT_HALF either side in z; its origin is
## its bed (the top, at the face, y 0), its foot corbelled back into the
## rock, set-offs stepping its face in as it rises.
##   abutment12    ABUT12 tall (12 m world at scale 1)
##   abutment25    ABUT25 tall (25 m)
##
## Collision: the blocks have none; one box hull a stage (b.hulls).

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Build = RuinKit.Build

const PIECES := ["pier_footing","pier_shaft","pier_cap","pier_top","abutment12","abutment25"]

const SHAFT := Vector2(3.5,4.0)
const SHAFT_H := 12.5
const FOOT_DEEP := 1.875
const FOOT_H := 3.75
## The footing's stages: [top, half x, half z], from the bottom.
const FOOT_STAGES := [[0.6,2.65,2.9],[2.2,2.35,2.6],[3.75,2.05,2.3]]
const CUTWATER := 1.2
const CAP_H := 2.5
const BED := Vector2(4.5,5.0)
const TOP := Vector2(3.0,9.0)
const STRING := 0.3
const STRING_OUT := 0.14
## Course height (about) and a stone's face length (about).
const COURSE := 0.72
const STONE := 1.35

const ABUT_OUT := 2.6
const ABUT_IN := 4.5
const ABUT_HALF := 2.5
const ABUT12 := 7.5
const ABUT25 := 15.6

const IVY_CAP := 40
const IVY_GAIN := 3.2

static func build(piece: String, seed_value: int, weathered: float) -> Node3D:
	match piece:
		"pier_footing": return footing(seed_value,weathered)
		"pier_shaft": return shaft(seed_value,weathered)
		"pier_cap": return cap(seed_value,weathered)
		"pier_top": return top(seed_value,weathered)
		"abutment12": return abutment(seed_value,weathered,ABUT12)
		"abutment25": return abutment(seed_value,weathered,ABUT25)
	push_error("ruin_kit_gorge_pier: no piece %s" % piece)
	return null

static func _build(seed_value: int, weathered: float, label: String) -> Build:
	var b := Build.new(seed_value,weathered,label)
	b.settle = 0.3
	b.course = 1.0
	# Over a gorge: room under it for the curtains, nothing taken for buried.
	b.terrain = func(_x: float, _z: float) -> float: return -60.0
	b.ivy_cap = IVY_CAP
	b.ivy_gain = IVY_GAIN
	return b

# --- Courses ------------------------------------------------------------------

## Course joints from `y0` to `y1`, about COURSE apart and uneven, ending
## exactly at `y1`.
static func _joints(b: Build, y0: float, y1: float, course := COURSE) -> PackedFloat32Array:
	var n := maxi(1,int(round((y1-y0)/course)))
	var hs := PackedFloat32Array()
	var sum := 0.0
	for i in range(n):
		var roll := b.rng.randf()
		var h := 0.6 if roll < 0.12 else (1.35 if roll > 0.88 else b.rng.randf_range(0.85,1.15))
		hs.append(h)
		sum += h
	var out := PackedFloat32Array([y0])
	var y := y0
	for h in hs:
		y += h/sum*(y1-y0)
		out.append(y)
	out[out.size()-1] = y1
	return out

## Cuts across `-half`..`half` into stones about STONE long, staggered by
## `shift`.
static func _cuts(b: Build, half: float, shift: float) -> PackedFloat32Array:
	var n := maxi(1,int(round(half*2.0/STONE)))
	var out := PackedFloat32Array([-half])
	for i in range(1,n):
		var t := -half+half*2.0*i/n+shift+b.rng.randf_range(-0.12,0.12)
		out.append(clampf(t,-half+0.35,half-0.35))
	out.append(half)
	return out

## One stone, x0..x1 by y0..y1 by z0..z1 (the piece's frame), a little out of
## true, its outer faces standing a little proud or sunk.
static func _stone(b: Build, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, tone := 1.0, growable := true, extra: Array[Plane] = [], loose := 0.3) -> void:
	var j := 0.006
	var half := Vector3((x1-x0)*0.5-j,(y1-y0)*0.5-j,(z1-z0)*0.5-j)
	half.x += b.rng.randf_range(-0.04,0.03)
	half.z += b.rng.randf_range(-0.04,0.03)
	var centre := Vector3((x0+x1)*0.5,(y0+y1)*0.5,(z0+z1)*0.5)
	b.solid(RuinKit._box(b,half),RuinKit._settle(b,centre,loose),RuinKit._stone(b,tone),false,true,extra,-1,1.0,growable)

## A coursed block of masonry, plan `hx` x `hz` (half) about (cx, cz), from
## `y0` to `y1`; each course a grid of stones, the joints staggered course to
## course. `head` (x, z -> y) a ragged head: a stone stands only where its
## course is under it, the highest cut slanting; `top_grows` off, nothing
## grows on the top course (something stands on it).
static func _mass(b: Build, cx: float, cz: float, hx: float, hz: float, y0: float, y1: float, top_grows := true, head := Callable(), course := COURSE) -> void:
	var ys := _joints(b,y0,y1,course)
	for k in range(ys.size()-1):
		var ya := ys[k]
		var yb := ys[k+1]
		var last := k == ys.size()-2
		var sx := (0.35 if k%2 == 0 else -0.35)
		var xs := _cuts(b,hx,sx)
		var zs := _cuts(b,hz,-sx)
		var tone := 1.0 if k%2 == 0 else 0.95
		for i in range(xs.size()-1):
			for j in range(zs.size()-1):
				var x0 := cx+xs[i]
				var x1 := cx+xs[i+1]
				var z0 := cz+zs[j]
				var z1 := cz+zs[j+1]
				var extra: Array[Plane] = []
				if head.is_valid():
					var h := float(head.call((x0+x1)*0.5,(z0+z1)*0.5))
					if ya+(yb-ya)*0.35 >= h: continue
					if yb > h:
						# The broken head: a slanting break through it.
						var m := Vector3(b.rng.randf_range(-0.8,0.8),1.0,b.rng.randf_range(-0.8,0.8)).normalized()
						extra.append(Plane(m,m.dot(Vector3(0.0,clampf(h-(ya+yb)*0.5,-(yb-ya)*0.3,(yb-ya)*0.5),0.0))))
				_stone(b,x0,x1,ya,yb,z0,z1,tone,top_grows or not last,extra,0.25+0.25*float(head.is_valid() and k > ys.size()-5))

## The string course at a section's foot: a band STRING tall, STRING_OUT
## proud of the shaft all round, in long stones.
static func _string(b: Build, y: float, hx: float, hz: float) -> void:
	var ox := hx+STRING_OUT
	var oz := hz+STRING_OUT
	var t := STRING_OUT+0.3
	# The two long faces whole, the ends between them.
	for s: float in [-1.0,1.0]:
		var xs := _cuts(b,ox,b.rng.randf_range(-0.3,0.3))
		for i in range(xs.size()-1):
			_stone(b,xs[i],xs[i+1],y,y+STRING,s*oz-(t if s > 0.0 else 0.0),s*oz+(t if s < 0.0 else 0.0),1.06,true,[],0.15)
		var zs := _cuts(b,oz-t,b.rng.randf_range(-0.3,0.3))
		for i in range(zs.size()-1):
			_stone(b,s*ox-(t if s > 0.0 else 0.0),s*ox+(t if s < 0.0 else 0.0),y,y+STRING,zs[i],zs[i+1],1.06,true,[],0.15)

## Curtains of ivy hung from the undersides at height `y` round a plan
## `hx` x `hz` (half; `out` beyond the face, under what stands proud there).
static func _curtains_round(b: Build, y: float, hx: float, hz: float, out: float, every: float, long: Vector2) -> void:
	for s: float in [-1.0,1.0]:
		var x := -hx+b.rng.randf_range(0.2,every)
		while x < hx-0.2:
			if b.rng.randf() < 0.75: b.hang(Vector3(x,0.0,s*(hz+out)),b.rng.randf_range(long.x,long.y)*(0.4+b.weathered),true,y)
			x += b.rng.randf_range(every*0.6,every*1.3)
		var z := -hz+b.rng.randf_range(0.2,every)
		while z < hz-0.2:
			if b.rng.randf() < 0.75: b.hang(Vector3(s*(hx+out),0.0,z),b.rng.randf_range(long.x,long.y)*(0.4+b.weathered),true,y)
			z += b.rng.randf_range(every*0.6,every*1.3)

## Curtains along an abutment's face (x `x`, the underside at `y`).
static func _curtains_front(b: Build, y: float, x: float, hz: float, every: float, long: Vector2) -> void:
	var z := -hz+b.rng.randf_range(0.1,every)
	while z < hz-0.1:
		if b.rng.randf() < 0.85: b.hang(Vector3(x,0.0,z),b.rng.randf_range(long.x,long.y)*(0.4+b.weathered),true,y)
		z += b.rng.randf_range(every*0.6,every*1.2)

static func _hull(b: Build, lo: Vector3, hi: Vector3) -> void:
	var pts := PackedVector3Array()
	for i in range(8):
		pts.append(Vector3(hi.x if i&1 else lo.x,hi.y if i&2 else lo.y,hi.z if i&4 else lo.z))
	b.hulls.append(b.frame*pts)

# --- The pier ------------------------------------------------------------------

## The footing: three stages stepping in as they rise, the lowest sunk
## FOOT_DEEP in the ground, cutwaters on the +-Z faces of the lower two.
static func footing(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"GorgePierFooting")
	# Stands on the land: what grows on it hangs to y 0 at most.
	b.terrain = func(_x: float, _z: float) -> float: return 0.0
	var y := -FOOT_DEEP
	for si in range(FOOT_STAGES.size()):
		var st: Array = FOOT_STAGES[si]
		var y1: float = st[0]
		var hx: float = st[1]
		var hz: float = st[2]
		_mass(b,0.0,0.0,hx,hz,y,y1,si < FOOT_STAGES.size()-1,Callable(),COURSE*1.1)
		_hull(b,Vector3(-hx,y,-hz),Vector3(hx,y1,hz))
		if si < 2: _cutwaters(b,hx,hz,y,y1)
		y = y1
	# The set-offs' ivy: curtains down off the stages' lips.
	_curtains_round(b,FOOT_STAGES[1][0]-0.02,FOOT_STAGES[1][1],FOOT_STAGES[1][2],-0.05,1.4,Vector2(1.0,2.0))
	return _done(b,"pier_footing",0.0,FOOT_H)

## The cutwaters on a stage's +-Z faces: a pointed nose CUTWATER out, in
## courses, a sloped cap.
static func _cutwaters(b: Build, hx: float, hz: float, y0: float, y1: float) -> void:
	var nose := CUTWATER
	var half := hx*0.8
	for s: float in [-1.0,1.0]:
		var ys := _joints(b,y0,y1-0.35,COURSE*0.9)
		for k in range(ys.size()-1):
			var planes: Array[Plane] = [Plane(Vector3(0.0,0.0,-s),-(hz-0.1)),Plane(Vector3.DOWN,-ys[k]),Plane(Vector3.UP,ys[k+1]-0.006)]
			for e: float in [-1.0,1.0]:
				var n := Vector3(e*nose,0.0,s*half).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,0.0,s*(hz+nose)))))
			b.solid(planes,RuinKit._settle(b,Vector3.ZERO,0.25),RuinKit._stone(b,0.97),false)
		var top := y1-0.35
		var planes: Array[Plane] = [Plane(Vector3(0.0,0.0,-s),-(hz-0.1)),Plane(Vector3.DOWN,-top)]
		for e: float in [-1.0,1.0]:
			var n := Vector3(e*nose,0.0,s*half).normalized()
			planes.append(Plane(n,n.dot(Vector3(0.0,0.0,s*(hz+nose+0.06)))))
		var slope := Vector3(0.0,1.0,s*1.0).normalized()
		planes.append(Plane(slope,slope.dot(Vector3(0.0,top+0.12,s*(hz+nose+0.06)))))
		planes.append(Plane(Vector3.UP,y1+0.3))
		b.solid(planes,RuinKit._settle(b,Vector3.ZERO,0.3),RuinKit._stone(b,1.05))
		_hull(b,Vector3(-half,y0,s*hz-(nose if s < 0.0 else 0.0)),Vector3(half,y1,s*hz+(nose if s > 0.0 else 0.0)))

## A length of shaft, SHAFT_H tall: its string course at the foot, coursed
## to the top, which grows nothing (the next section stands on it). Variant
## by seed: now and then a stone lost from a face, a pilaster up the
## +-Z faces (pilaster).
static func shaft(seed_value: int, weathered: float, pilaster := false) -> Node3D:
	var b := _build(seed_value,weathered,"GorgePierShaft")
	var hx := SHAFT.x*0.5
	var hz := SHAFT.y*0.5
	_string(b,0.0,hx,hz)
	_mass(b,0.0,0.0,hx,hz,STRING,SHAFT_H,false)
	if pilaster:
		for s: float in [-1.0,1.0]:
			var ys := _joints(b,STRING,SHAFT_H,COURSE*1.3)
			for k in range(ys.size()-1):
				_stone(b,-0.8,0.8,ys[k],ys[k+1],s*hz-(0.0 if s > 0.0 else 0.3),s*hz+(0.3 if s > 0.0 else 0.0),1.02,k < ys.size()-2)
	_hull(b,Vector3(-hx-STRING_OUT,0.0,-hz-STRING_OUT),Vector3(hx+STRING_OUT,SHAFT_H,hz+STRING_OUT))
	# Ivy hung from the string course over the joint under it, and from the
	# next section's string course down this one.
	_curtains_round(b,-0.01,hx,hz,STRING_OUT*0.5,1.5,Vector2(1.5,3.0))
	_curtains_round(b,SHAFT_H+0.02,hx,hz,0.06,1.6,Vector2(2.2,4.5))
	return _done(b,"pier_shaft",0.0,SHAFT_H)

## The cap: the shaft's last courses, then corbel courses stepping out to the
## bed (BED), which grows nothing.
static func cap(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"GorgePierCap")
	var hx := SHAFT.x*0.5
	var hz := SHAFT.y*0.5
	_string(b,0.0,hx,hz)
	_mass(b,0.0,0.0,hx,hz,STRING,0.9)
	var steps := [[0.9,1.45,0.2],[1.45,1.95,0.4],[1.95,CAP_H,0.5]]
	for si in range(steps.size()):
		var st: Array = steps[si]
		var out: float = st[2]
		var ex := hx+out if si < 2 else BED.x*0.5
		var ez := hz+out if si < 2 else BED.y*0.5
		_mass(b,0.0,0.0,ex,ez,st[0],st[1],si < 2,Callable(),st[1]-st[0])
		_hull(b,Vector3(-ex,st[0],-ez),Vector3(ex,st[1],ez))
	_hull(b,Vector3(-hx-STRING_OUT,0.0,-hz-STRING_OUT),Vector3(hx+STRING_OUT,0.9,hz+STRING_OUT))
	# Heavy curtains under the corbels.
	_curtains_round(b,1.94,hx+0.2,hz+0.2,0.1,1.2,Vector2(2.0,4.0))
	_curtains_round(b,1.44,hx,hz,0.1,1.6,Vector2(1.5,3.0))
	_curtains_round(b,-0.01,hx,hz,STRING_OUT*0.5,1.8,Vector2(1.2,2.4))
	return _done(b,"pier_cap",0.0,CAP_H)

## A ragged broken head: courses to a line 3 to 9 high, lower on one side,
## the highest stones cut slanting; thick ivy on what stands.
static func top(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"GorgePierTop")
	var hx := SHAFT.x*0.5
	var hz := SHAFT.y*0.5
	var corners: Array[float] = []
	for i in range(4): corners.append(b.rng.randf_range(TOP.x,TOP.y))
	# One corner always high, one low: it reads broken, not cut level.
	corners[b.rng.randi_range(0,3)] = TOP.y
	corners[b.rng.randi_range(0,3)] = TOP.x
	var noise := b.noise
	var head := func(x: float, z: float) -> float:
		var u := clampf((x+hx)/(hx*2.0),0.0,1.0)
		var v := clampf((z+hz)/(hz*2.0),0.0,1.0)
		var h := lerpf(lerpf(corners[0],corners[1],u),lerpf(corners[2],corners[3],u),v)
		# Stepped and notched, a stone's height or two at a time.
		var n := noise.get_noise_2d(x*37.0,z*37.0)*2.6+noise.get_noise_2d(x*90.0+13.0,z*90.0)*1.4
		return snappedf(h+n,COURSE*0.5)
	_string(b,0.0,hx,hz)
	var high := 0.0
	for c in corners: high = maxf(high,c)
	_mass(b,0.0,0.0,hx,hz,STRING,high+1.0,true,head)
	_hull(b,Vector3(-hx,0.0,-hz),Vector3(hx,minf(corners[0],minf(corners[1],minf(corners[2],corners[3]))),hz))
	_curtains_round(b,-0.01,hx,hz,STRING_OUT*0.5,1.6,Vector2(1.2,2.4))
	return _done(b,"pier_top",0.0,high)

# --- The abutment --------------------------------------------------------------

## An abutment `height` tall rooting an arch's or wall's end in a rock face
## (x 0): out ABUT_OUT, in ABUT_IN, its bed the top (y 0), its foot
## corbelled back into the rock, its face stepping in at set-offs as it
## rises.
static func abutment(seed_value: int, weathered: float, height: float) -> Node3D:
	var b := _build(seed_value,weathered,"GorgeAbutment")
	var y0 := -height
	# The corbelled foot: the face from flush with the rock out to full in
	# three courses.
	var foot_h := minf(2.4,height*0.25)
	var ys := _joints(b,y0,y0+foot_h,0.8)
	for k in range(ys.size()-1):
		var front := ABUT_OUT*float(k+1)/float(ys.size()-1)*0.85
		var c := (front-ABUT_IN)*0.5
		_mass(b,c,0.0,(front+ABUT_IN)*0.5,ABUT_HALF-0.1,ys[k],ys[k+1],true,Callable(),ys[k+1]-ys[k])
		_hull(b,Vector3(-ABUT_IN,ys[k],-ABUT_HALF),Vector3(front,ys[k+1],ABUT_HALF))
		_curtains_round(b,ys[k+1]-0.02,front,ABUT_HALF-0.1,0.05,1.6,Vector2(1.0,2.0))
	# The rising face: set-offs every 4 or so, each stepping the face in.
	var y := y0+foot_h
	var front := ABUT_OUT
	var stages := maxi(1,int(round((-y)/4.2)))
	for si in range(stages):
		var y1 := y+(-y0-foot_h)/stages if si < stages-1 else 0.0
		y1 = minf(y1,0.0)
		var half_z := ABUT_HALF+0.12*float(stages-1-si)
		var c := (front-ABUT_IN)*0.5
		_mass(b,c,0.0,(front+ABUT_IN)*0.5,half_z,y,y1,si < stages-1)
		_hull(b,Vector3(-ABUT_IN,y,-half_z),Vector3(front,y1,half_z))
		if si < stages-1:
			# A drip band along the face at the set-off: proud, the curtains
			# hang from under it.
			var zs := _cuts(b,half_z+0.1,b.rng.randf_range(-0.3,0.3))
			for i in range(zs.size()-1):
				_stone(b,front-0.4,front+0.22,y1-0.32,y1,zs[i],zs[i+1],1.06,true,[],0.15)
			_curtains_front(b,y1-0.34,front+0.1,half_z,1.0,Vector2(2.0,4.0))
		y = y1
		front -= 0.28
	# A drip band under the bed's lip, and curtains from it.
	var zs := _cuts(b,ABUT_HALF+0.1,0.2)
	for i in range(zs.size()-1):
		_stone(b,front+0.28-0.4,front+0.28+0.25,-0.75,-0.4,zs[i],zs[i+1],1.06,true,[],0.15)
	_curtains_front(b,-0.77,front+0.4,ABUT_HALF,0.9,Vector2(2.5,5.0))
	return _done(b,"abutment%d" % int(round(height*1.6)),y0,0.0)

static func _done(b: Build, piece: String, foot: float, head: float) -> Node3D:
	var node := b.finish()
	node.set_meta("gorge",{"piece":piece,"foot":foot,"head":head})
	return node
