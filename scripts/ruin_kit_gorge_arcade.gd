extends RefCounted
## The gorge's arcade (docs/design/isle-kit/spec-isle-sets.md, round 4 lane
## `gorge-arcade`): one bay of a great arcade bridge, in three tiers that
## stack, each bay repeating sideways, so three tiers of three bays make a
## three-storey bridge across a gorge 40 to 60 m wide. The ruin kit's stone,
## wear and growth (scripts/ruin_kit.gd), its pointed arches and coursed
## walling (the aqueduct's, scripts/ruin_kit_aqueduct.gd, at gorge scale).
## Baked into the isle kit as arcade_<tier>[_broken][_r]_a and
## arcade_<tier>_end_a (python tools/isle_kit.py arcade_low ...).
##
## Built in kit units, placed grown by G (isle_ruin's GROW, 1.6); every size
## below is in metres grown, and divided by G where it is built.
##
## A bay's frame: X along the bridge, its two piers' axes at x = -+BAY/2,
## the arch between them centred on x 0; Y up from the tier's base; Z across
## (the faces at -+Z). Bays set BAY apart along X make a run: the run's first
## bay stands both piers (`arcade_<tier>`), the rest only their right one
## (`arcade_<tier>_r`), as the aqueduct's `_r` spans do.
## Tiers stack: the middle tier's origin is the bottom tier's at y TIER.low,
## the top's at TIER.low + TIER.mid. Each lower tier ends in a ledge course
## whose top is the tier's height: the next tier's piers stand on it over
## the piers below (same BAY), a little narrower (a set-back).
## - low: the piers' feet buried FOOT under the origin (the river bank,
##   uneven), cutwaters on them; the opening OPEN.low clear.
## - mid: on the low tier's ledge; the opening OPEN.mid clear.
## - top: on the mid tier's ledge; a deck and a broken parapet on it.
## - *_broken: the same bay ruined. low and top: the arch gone, the walling
##   over both piers standing ragged and torn down in a V between (both piers
##   stand to the tier's top, so a tier can still stand on them). mid: one
##   pier and half an arch: the left pier, the arch's left half and its
##   walling standing to the ledge, falling away past the crown, the right
##   pier standing only a little over its springing (nothing can stand on
##   it: put it at a run's end, or under nothing).
## - <tier>_end: the masonry that carries a run's end pier on into the
##   cliff: from the end pier's outer face, END m on out (-X), the tier's
##   full height, its foot as the tier's; its origin is the end pier's axis
##   (the bay's x -BAY/2 for the run's first bay). The run's other end: the
##   same turned 180 degrees about Y, its origin on the last pier's axis.
##
## Collision: each block its own convex hull (snug); none in the openings.

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Aqueduct = preload("res://scripts/ruin_kit_aqueduct.gd")
const Build = RuinKit.Build

## What the pieces are placed grown by (isle_ruin GROW).
const G := 1.6
## Pier axis to pier axis (m).
const BAY := 18.0
## Each tier: its height (base to its top: the ledge's top, or the top
## tier's parapet), its piers' width along X and depth across, the springing
## over its base, the arch's radius as a share of its clear span (a drop
## arch under 1, pointed over 0.5).
const TIER := {"low":30.0,"mid":22.0,"top":16.5}
const PIER := {"low":Vector2(3.0,6.0),"mid":Vector2(2.8,5.2),"top":Vector2(2.6,4.4)}
const SPRING := {"low":19.2,"mid":9.4,"top":4.1}
const PITCH := {"low":0.62,"mid":0.62,"top":0.58}
## The clear opening each must leave (width, height over the tier's base),
## centred on x 0: the bay's flown rectangle.
const OPEN := {"low":Vector2(14.0,20.0),"mid":Vector2(12.0,14.0),"top":Vector2(12.0,9.0)}
## The low piers' feet under the origin, their cutwaters' height over it.
const FOOT := 3.0
const CUTWATER := 4.5
## The ledge course ending the low and mid tiers (thickness), the top's deck
## slab, its parapet (height, thickness).
const LEDGE := 0.75
const DECK := 0.75
const PARAPET := Vector2(1.0,0.55)
## How far the spandrel walling stands back from the piers' faces (m).
const SET_BACK := 0.35
## The arch rings' stones grown over the kit's (two orders and a hood: about
## 1.6 m deep), so they read at a gorge's scale.
const RING := 1.5
## The stones' size over the kit's (Build `course`).
const COURSE := 1.8
## How far an end pier runs on into the cliff (m).
const END := 4.0
## Its ivy: strands at most a bay, how much more its tops ask.
const IVY := 44
const IVY_GAIN := 1.7

const TIERS := ["low","mid","top"]
## The ids (tools/isle_kit.py, tools/isle_kit/export.gd): piece names are the
## baked ids without their variant.
const PIECES := ["arcade_low","arcade_low_r","arcade_low_broken","arcade_low_broken_r",
	"arcade_mid","arcade_mid_r","arcade_mid_broken","arcade_mid_broken_r",
	"arcade_top","arcade_top_r","arcade_top_broken","arcade_top_broken_r",
	"arcade_low_end","arcade_mid_end","arcade_top_end"]

static func build(piece: String, seed_value: int, weathered: float) -> Node3D:
	var parts := piece.trim_prefix("arcade_").split("_")
	var tier: String = parts[0]
	if not tier in TIERS:
		push_error("ruin_kit_gorge_arcade: no piece %s" % piece)
		return null
	if "end" in parts: return end_pier(tier,seed_value,weathered)
	return bay(tier,seed_value,weathered,"broken" in parts,0 if "r" in parts else 1)

static func _k(m: float) -> float:
	return m/G

## The clear half span of a tier's arch (kit units).
static func half_clear(tier: String) -> float:
	return _k(BAY-(PIER[tier] as Vector2).x)*0.5

## The arch's crown over the tier's base (m, grown).
static func crown(tier: String) -> float:
	var h := half_clear(tier)
	return SPRING[tier]+RuinKit._rise(h,h*2.0*float(PITCH[tier]))*G

## How high the intrados stands over the tier's base at `x` (m from the
## bay's middle, grown): the opening's outline (under the springing, the
## piers' faces bound it).
static func intrados(tier: String, x: float) -> float:
	var h := half_clear(tier)
	var r := h*2.0*float(PITCH[tier])
	var u := _k(absf(x))
	if u > h: return -INF
	var c := h-r
	return SPRING[tier]+sqrt(maxf(0.0,r*r-(u-c)*(u-c)))*G

static func _build(seed_value: int, weathered: float, label: String) -> Build:
	var b := Build.new(seed_value,weathered,label)
	b.course = COURSE
	b.settle = 0.35
	b.ivy_cap = IVY
	b.ivy_gain = IVY_GAIN
	return b

## One bay of `tier`; `left` 1: it stands its left pier too (a run's first),
## 0: only its right; `broken`: ruined (see the header).
static func bay(tier: String, seed_value: int, weathered: float, broken: bool, left: int) -> Node3D:
	var b := _build(seed_value,weathered,"Arcade_%s" % tier)
	var hb := _k(BAY)*0.5
	var p: Vector2 = PIER[tier]
	var hx := _k(p.x)*0.5
	var hz := _k(p.y)*0.5
	var d := hz-_k(SET_BACK)
	var h := half_clear(tier)
	var radius := h*2.0*float(PITCH[tier])
	var spring := _k(SPRING[tier])
	var height := _k(TIER[tier])
	var is_top := tier == "top"
	# Where the walling stands to: the ledge's foot, or the deck's.
	var wall_top := height-_k(LEDGE) if not is_top else height-_k(PARAPET.x)-_k(DECK)
	var y0 := -_k(FOOT) if tier == "low" else 0.0
	# The ruin line (x -> height the walling stands to).
	var line := _line(b,tier,broken,hb,hx,h,spring,wall_top)
	# Keep the opening clear of hanging growth, through both faces.
	var open_top := _k(crown(tier))
	b.clear.append(AABB(Vector3(-h,0.0,-hz-3.0),Vector3(h*2.0,open_top,hz*2.0+6.0)))
	# The piers.
	var cut := _k(CUTWATER+FOOT) if tier == "low" else 0.0
	var right_top: float = line.call(hb-hx)
	for side: float in [-1.0,1.0]:
		if side < 0.0 and left == 0: continue
		var px := side*hb
		var stands: float = line.call(px-side*hx*0.5)
		var snap := INF if stands >= spring else stands
		Aqueduct._pier(b,px,y0,spring,0.0,Vector2(hx*2.0,hz*2.0),cut,snap)
		if snap == INF: _strips(b,px,spring,minf(stands,wall_top),hx,d,hz)
	# The arch ring, grown RING (its pose scaled), its stones over the line gone.
	var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*RING),Vector3.ZERO)
	var top_local := func(xl: float) -> float: return float(line.call(xl*RING))/RING
	RuinKit._arch_ring(b,pose,0.0,spring/RING,h/RING,radius/RING,d/RING,true,0,1.0,top_local)
	# The spandrels: coursed walling from the springing to the line, the
	# arch's hole (its extrados and hood) left open.
	var outer := radius+(RuinKit.ORDER*2.0+RuinKit.HOOD.x+0.04)*RING
	var hole := func(y: float) -> Vector2:
		if y < spring: return Vector2(0.0,99.0)
		return Vector2(0.0,RuinKit._arc_half(h,radius,outer-radius,y-spring))
	RuinKit._courses(b,Transform3D.IDENTITY,-hb,hb,spring,line,d-0.04,hole,0.55*b.course)
	# The ledge (low, mid) or the deck and parapets (top), where the walling
	# stands to its foot.
	if is_top:
		_slabs(b,-hb,hb,wall_top,_k(DECK),d+_k(0.25),line,wall_top-0.05,true)
		for s: float in [-1.0,1.0]:
			_parapet(b,-hb,hb,wall_top+_k(DECK),s*(d+_k(0.25)-_k(PARAPET.y)*0.5),line,wall_top-0.05)
	else:
		_slabs(b,-hb,hb,wall_top,_k(LEDGE),hz+_k(0.25),line,wall_top-0.05,false)
		_corbels(b,-hb,hb,wall_top,d,line,hb-hx)
	# Ivy: curtains off the ledge or deck down both faces, over the piers and
	# spandrels (none into the opening: `clear`).
	if weathered > 0.0:
		for i in range(int(6+weathered*10.0)):
			var x := b.rng.randf_range(-hb+0.3,hb-0.3)
			var s := -1.0 if b.rng.randf() < 0.5 else 1.0
			var under := minf(float(line.call(x)),wall_top)
			if under < spring+0.5: continue
			b.hang(Vector3(x,0.0,s*(d+0.2)),b.rng.randf_range(1.5,4.5)*(0.4+weathered),true,under)
		# A heavier hang over each standing pier.
		for side: float in [-1.0,1.0]:
			if side < 0.0 and left == 0: continue
			var px := side*hb
			b.hang(Vector3(px,0.0,(-1.0 if b.rng.randf() < 0.5 else 1.0)*(hz+0.15)),b.rng.randf_range(3.0,6.0)*(0.4+weathered),true,minf(float(line.call(px)),wall_top)-0.2)
	# Low: fallen stones heaped against the piers' feet, out of the opening.
	if tier == "low" and weathered > 0.0:
		for side: float in [-1.0,1.0]:
			if side < 0.0 and left == 0: continue
			RuinKit._drift(b,Vector3(side*hb+b.rng.randf_range(-0.3,0.3),0.0,(-1.0 if b.rng.randf() < 0.5 else 1.0)*(hz+_k(CUTWATER-1.5))),1.2,int(3+weathered*(8.0 if broken else 4.0)))
	# Broken: tufts on the torn walling's heads.
	if broken:
		for i in range(4):
			var x := b.rng.randf_range(-hb,hb)
			var y := float(line.call(x))
			if y > spring: b.tuft(Vector3(x,y,b.rng.randf_range(-d,d)*0.6),0.4,5)
	var node := b.finish()
	node.set_meta("arcade",{"tier":tier,"bay":BAY,"height":TIER[tier],"broken":broken,"left":left,
		"spring":SPRING[tier],"crown":crown(tier),"right_top":right_top*G})
	return node

## The line the walling stands to (x -> y, kit units), for `broken` ruined.
static func _line(b: Build, tier: String, broken: bool, hb: float, hx: float, h: float, spring: float, full: float) -> Callable:
	if not broken:
		return func(_x: float) -> float: return full
	var noise := RuinKit._ruin_line(b,-hb,hb,0.0,1.0,1.0)
	var amp := _k(1.6)
	if tier == "mid":
		# One pier and half an arch: full to past the left half's crown side,
		# falling away ragged; the right pier a little over its springing.
		var keep := b.rng.randf_range(-0.2,0.15)*h
		var low_right := spring+_k(b.rng.randf_range(1.5,3.5))
		var fall := b.rng.randf_range(1.6,2.4)
		return func(x: float) -> float:
			var y := full if x < keep else full-(x-keep)*fall
			if x > hb-hx-0.8: y = maxf(y,low_right)
			var torn := float(noise.call(x))*amp if x > keep-0.5 else 0.0
			return minf(full,y-torn)
	# Arch gone: full over both piers (a tier may stand on them), torn down in
	# a V between, its bottom off the middle, its sides uneven.
	var fall_l := b.rng.randf_range(1.4,2.6)
	var fall_r := b.rng.randf_range(1.4,2.6)
	var hold_l := -hb+hx+b.rng.randf_range(0.2,1.4)
	var hold_r := hb-hx-b.rng.randf_range(0.2,1.4)
	var bottom := spring-_k(3.0)
	return func(x: float) -> float:
		var y := full
		if x > hold_l and x < hold_r:
			y = maxf(bottom,minf(full-(x-hold_l)*fall_l,full-(hold_r-x)*fall_r))
		if x > hold_l-0.6 and x < hold_r+0.6: y -= float(noise.call(x))*amp
		return minf(full,y)

## The buttress strips up a pier's two faces over its springing (from
## `y0` to `y1`), proud of the spandrel walling (`d`) to the pier's face.
static func _strips(b: Build, x: float, y0: float, y1: float, hx: float, d: float, hz: float) -> void:
	for s: float in [-1.0,1.0]:
		var y := y0
		while y < y1-0.05:
			var ya := minf(y1,y+b.rng.randf_range(0.5,0.7)*b.course)
			if y1-ya < 0.3: ya = y1
			var half := Vector3(hx*0.82-0.005,(ya-y)*0.5-0.005,(hz-d)*0.5+0.02)
			b.solid(RuinKit._box(b,half),RuinKit._settle(b,Vector3(x,(y+ya)*0.5,s*(d+(hz-d)*0.5-0.02)),0.4),RuinKit._stone(b,0.97))
			y = ya

## Slabs from `x0` to `x1`, their foot at `foot`, `thick`, `half` deep (z),
## standing out past the walling, chamfered under; only where `line` stands
## to `need`; a slab at a torn end snapped ragged.
static func _slabs(b: Build, x0: float, x1: float, foot: float, thick: float, half: float, line: Callable, need: float, deck: bool) -> void:
	var x := x0
	while x < x1-0.05:
		var xb := minf(x+b.rng.randf_range(0.9,1.5)*b.course,x1)
		if x1-xb < 0.5: xb = x1
		var stands_a := float(line.call(x+0.05)) >= need
		var stands_b := float(line.call(xb-0.05)) >= need
		if stands_a or stands_b:
			# Two stones across, the joint off the middle.
			var cuts: Array[float] = [-half,b.rng.randf_range(-0.3,0.3)*half,half]
			for c in range(2):
				var hs := Vector3((xb-x)*0.5-0.008,thick*0.5,(cuts[c+1]-cuts[c])*0.5-0.008)
				var planes := RuinKit._box(b,hs)
				var outer := cuts[c] if c == 0 else cuts[c+1]
				var s := signf(outer)
				var n := Vector3(0.0,-1.0,s*0.8).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,-hs.y,s*(hs.z-0.14)))))
				var extra: Array[Plane] = []
				if not (stands_a and stands_b): extra = Aqueduct._snap_cut(b,hs) if stands_a else _snap_cut_left(b,hs)
				b.solid(planes,RuinKit._settle(b,Vector3((x+xb)*0.5,foot+thick*0.5,(cuts[c]+cuts[c+1])*0.5),0.4),RuinKit._stone(b,1.04 if deck else 1.0),true,true,extra,-1,0.8)
		x = xb

static func _snap_cut_left(b: Build, half: Vector3) -> Array[Plane]:
	var out: Array[Plane] = []
	for i in range(2):
		var m := Vector3(-1.0,b.rng.randf_range(-0.6,0.6),b.rng.randf_range(-0.9,0.9)).normalized()
		out.append(Plane(m,m.dot(Vector3(-half.x*b.rng.randf_range(-0.1,0.5),0.0,b.rng.randf_range(-0.4,0.4)*half.z))))
	return out

## A parapet along X at `z` on the deck (`foot`): stones, gaps in runs,
## some lower, tipped; only where `line` stands to `need`.
static func _parapet(b: Build, x0: float, x1: float, foot: float, z: float, line: Callable, need: float) -> void:
	var x := x0
	var gone := 0
	var high := _k(PARAPET.x)
	var thick := _k(PARAPET.y)
	while x < x1-0.1:
		var xb := minf(x+b.rng.randf_range(0.8,1.3)*b.course,x1)
		if x1-xb < 0.35: xb = x1
		var mid := (x+xb)*0.5
		if gone > 0: gone -= 1
		elif b.rng.randf() < 0.3*b.weathered: gone = b.rng.randi_range(0,int(1+2.5*b.weathered))
		if gone == 0 and float(line.call(mid)) >= need:
			var hh := high*(b.rng.randf_range(0.45,1.0) if b.rng.randf() < b.weathered*0.6 else 1.0)
			var half := Vector3((xb-x)*0.5-0.01,hh*0.5,thick*0.5)
			var planes := RuinKit._box(b,half)
			for s: float in [-1.0,1.0]:
				var n := Vector3(0.0,1.0,s*1.1).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,half.y,s*(half.z-0.08)))))
			var tip := b.rng.randf_range(0.04,0.15)*signf(z) if b.rng.randf() < 0.25*b.weathered else 0.0
			b.solid(planes,RuinKit._jiggle(b,Transform3D(Basis(Vector3.RIGHT,tip),Vector3(mid,foot+half.y,z)),0.7),RuinKit._stone(b,1.06))
		x = xb

## The corbel table under a ledge along both faces, over the spandrels
## (not the piers' strips), where the walling stands.
static func _corbels(b: Build, x0: float, x1: float, ledge: float, d: float, line: Callable, pier_face: float) -> void:
	for s: float in [-1.0,1.0]:
		var x := x0+0.5
		while x < x1-0.4:
			if absf(x) < pier_face-0.3 and float(line.call(x)) >= ledge-0.05 and b.rng.randf() > 0.3*b.weathered:
				var planes := RuinKit._box(b,Vector3(0.16*b.course,0.2,0.16),0.02)
				var n := Vector3(0.0,-0.9,s).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,-0.2,0.0))))
				b.solid(planes,RuinKit._settle(b,Vector3(x,ledge-0.2,s*(d+0.12)),0.5),RuinKit._stone(b,1.04),false,true)
			x += 0.75*b.course

## The end of a run: a mass of coursed masonry from the end pier's outer
## face (x -hx) END m on out (-X), the tier's full height, its head the
## tier's ledge (or deck and parapet); ragged at its outer end, where it
## runs into the cliff.
static func end_pier(tier: String, seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"ArcadeEnd_%s" % tier)
	var p: Vector2 = PIER[tier]
	var hx := _k(p.x)*0.5
	var hz := _k(p.y)*0.5
	var height := _k(TIER[tier])
	var is_top := tier == "top"
	var wall_top := height-_k(LEDGE) if not is_top else height-_k(PARAPET.x)-_k(DECK)
	var y0 := -_k(FOOT) if tier == "low" else 0.0
	var x1 := -hx
	var x0 := -hx-_k(END)
	var full := func(_x: float) -> float: return wall_top
	# The body: coursed walling the pier's depth, from the foot.
	RuinKit._courses(b,Transform3D.IDENTITY,x0,x1,y0,full,hz-0.02,Callable(),0.55*b.course)
	# A buttress strip on each face at its inner end, as the piers'.
	_strips(b,x1-_k(1.2),y0+_k(2.0),wall_top,_k(1.0),hz-0.02,hz+_k(0.3))
	var none := func(_x: float) -> float: return wall_top+1.0
	if is_top:
		_slabs(b,x0,x1,wall_top,_k(DECK),hz-_k(SET_BACK)+_k(0.25),none,0.0,true)
		for s: float in [-1.0,1.0]:
			_parapet(b,x0,x1,wall_top+_k(DECK),s*(hz-_k(SET_BACK)+_k(0.25)-_k(PARAPET.y)*0.5),none,0.0)
	else:
		_slabs(b,x0,x1,wall_top,_k(LEDGE),hz+_k(0.25),none,0.0,false)
	if weathered > 0.0:
		for i in range(int(2+weathered*4.0)):
			b.hang(Vector3(b.rng.randf_range(x0+0.3,x1-0.3),0.0,(-1.0 if b.rng.randf() < 0.5 else 1.0)*(hz+0.15)),b.rng.randf_range(2.0,5.0)*(0.4+weathered),true,wall_top-0.1)
	var node := b.finish()
	node.set_meta("arcade",{"tier":tier,"end":END,"height":TIER[tier]})
	return node
