extends RefCounted
## The ruin kit's spans (scripts/ruin_kit.gd, the same stone, wear and
## growth; docs/design/isle-kit/spec-isle-sets.md lane `pieces-span`): pieces
## that cross a gap between two cliff faces, for ruins threaded through a
## slot canyon. Baked into the isle kit as span_<piece>_a
## (python tools/isle_kit.py <piece>, tools/isle_kit/export.gd).
##
## Built in kit units, meant to be placed grown by G (isle_ruin's GROW, 1.6),
## so every size below is the world size over G. Each piece's frame:
##
## - col<L>[_snap|_snapt][_tilt]: a clustered column, the kit's pier (drums,
##   a moulded base, a stiff-leaf capital) at K x its girth (4.5 m across
##   grown), lying along +X from its base's end face at the origin (axis at
##   y 0) to its capital's at L m (grown) along X. `_snap`: snapped in two
##   with SNAP_GAP m clear between the stubs (`_snapt`: SNAP_TIGHT); the base
##   stub from the origin, the capital stub to the far end. `_tilt`: the same
##   built pitched TILT degrees up about +Z (its far end high), so its ivy
##   hangs truly down: its axis runs from the origin to L*(cos, sin, 0).
## - bridge, bridge_broken, bridge_brokent: a narrow bridge on one pointed
##   arch, BRIDGE_CLEAR m clear between its abutments (the cliff faces at
##   x = +-CLEAR/2), deck BRIDGE_WIDTH m wide along X, its walking top at
##   y 0, x 0 mid-span; the abutments run ABUT m on into each cliff (bury
##   them). Broken: its middle gone, BREAK_WIDE (BREAK_TIGHT) m clear
##   between the two stubs at every height.
## - seat: a corbel that takes a column's end at a cliff: the cliff face is
##   x 0 (the rock behind at -x, bury the back), the column's axis end at the
##   origin, its base plinth resting on the cradle (a capital's abacus is
##   0.2 kit wider: drop the seat 0.2 kit under a capital end).
## - stub: a broken arch springing from a cliff: the face x 0, the springing
##   at the origin, the springer and a few voussoirs and their walling
##   jutting out along +X, ragged.
## - lintel: a long low beam of monoliths, LINTEL_LENGTH m along X centred on
##   x 0, its soffit at y 0, LINTEL_DEPTH m thick: to lie just over a river.
##
## Collision: each block its own convex hull (snug to the stone); the
## columns' drums one 12-sided hull each, inside the clustered shafts.

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Build = RuinKit.Build

## What the pieces are placed grown by (isle_ruin GROW).
const G := 1.6
## The column's girth over the kit's pier (outer shafts 0.56 kit: 4.5 m
## across grown).
const K := 2.5
## Its stones' size over the kit's (Build `course`): big enough to read at
## speed.
const COURSE := 1.5
## The column's drums' length (local, the pier's: x K x G m), the open
## joint between them, how much the base and capital stand proud of the
## kit's (their scale).
const DRUM := Vector2(0.8,1.1)
const JOINT := 0.07
const PROUD := 1.3
## Its ivy: strands at most (Build `ivy_cap`), and how much more its tops
## ask (`ivy_gain`; its tops are the shafts' narrow crowns).
const COL_IVY := 36
const COL_IVY_GAIN := 3.0
const TILT_IVY_GAIN := 1.6
## A snapped column's clear gap between its stubs (m, grown): wide, tight.
const SNAP_GAP := 14.0
const SNAP_TIGHT := 9.5
## A tilted column's pitch (degrees).
const TILT := 25.0
## The bridge: clear span, deck width, how far the abutments run on into
## the cliffs, the arch's radius as a share of its clear span (a drop arch,
## under 1), the broken bridges' gaps (m, grown).
const BRIDGE_CLEAR := 30.0
const BRIDGE_WIDTH := 5.0
const ABUT := 5.0
const BRIDGE_PITCH := 0.8
const BREAK_WIDE := 16.0
const BREAK_TIGHT := 10.0
## The arch stub: its notional arch's clear span, how far it juts (m).
const STUB_CLEAR := 22.0
const STUB_REACH := 7.5
## The lintel: length, thickness, width (m).
const LINTEL_LENGTH := 26.0
const LINTEL_DEPTH := 2.5
const LINTEL_WIDTH := 3.0

## The ids (tools/isle_kit.py, tools/isle_kit/export.gd).
const PIECES := ["col25","col35","col50","col25_snap","col35_snap","col50_snap","col25_snapt","col35_snapt","col50_snapt",
	"col25_tilt","col35_tilt","col50_tilt","col25_snap_tilt","col35_snap_tilt","col50_snap_tilt","col25_snapt_tilt","col35_snapt_tilt","col50_snapt_tilt",
	"bridge","bridge_broken","bridge_brokent","seat","stub","lintel"]

static func build(piece: String, seed_value: int, weathered: float) -> Node3D:
	if piece.begins_with("col"):
		var parts := piece.split("_")
		var length := float(parts[0].trim_prefix("col"))
		var gap := 0.0
		if "snap" in parts: gap = SNAP_GAP
		if "snapt" in parts: gap = SNAP_TIGHT
		return column(seed_value,weathered,length,TILT if "tilt" in parts else 0.0,gap)
	match piece:
		"bridge": return bridge(seed_value,weathered,0.0)
		"bridge_broken": return bridge(seed_value,weathered,BREAK_WIDE)
		"bridge_brokent": return bridge(seed_value,weathered,BREAK_TIGHT)
		"seat": return seat(seed_value,weathered)
		"stub": return arch_stub(seed_value,weathered)
		"lintel": return lintel(seed_value,weathered)
	push_error("ruin_kit_span: no piece %s" % piece)
	return null

static func _build(seed_value: int, weathered: float, label: String) -> Build:
	var b := Build.new(seed_value,weathered,label)
	b.course = COURSE
	b.settle = 0.35
	return b

# --- The column ----------------------------------------------------------------

## A column `length` m (grown) lying along +X from the origin, pitched
## `pitch` degrees up; `gap` > 0 snapped with that clear gap (m) between its
## stubs, a little off its middle.
static func column(seed_value: int, weathered: float, length: float, pitch := 0.0, gap := 0.0) -> Node3D:
	var b := _build(seed_value,weathered,"SpanColumn")
	b.frame = Transform3D(Basis(Vector3.BACK,deg_to_rad(pitch)),Vector3.ZERO)
	# It lies over a void (a gorge): room under it for the curtains, and no
	# face taken for buried.
	b.terrain = func(_x: float, _z: float) -> float: return -40.0
	b.ivy_cap = COL_IVY
	# Pitched, its high tops' strands would hang as long as the gain lets
	# them (to y 0, 14 m): the aqueducts' gain there, a curtain's length.
	b.ivy_gain = COL_IVY_GAIN if pitch == 0.0 else TILT_IVY_GAIN
	var total := length/G/K
	var lie := Transform3D(Basis(Vector3.BACK,-PI*0.5).scaled(Vector3.ONE*K),Vector3.ZERO)
	var spans: Array = []
	if gap <= 0.0:
		_shaft(b,lie,total,0.0,INF)
		spans.append(Vector2(0.0,total))
	else:
		var g := gap/G/K
		var mid := total*0.5+b.rng.randf_range(-0.08,0.08)*total
		_shaft(b,lie,total,0.0,mid-g*0.5)
		_shaft(b,lie,total,mid+g*0.5,INF)
		spans.append(Vector2(0.0,mid-g*0.5))
		spans.append(Vector2(mid+g*0.5,total))
	_curtains(b,lie,spans)
	var node := b.finish()
	node.set_meta("span",{"length":length/G,"pitch":pitch,"gap":gap/G})
	return node

## The free curtains under a lying column (Build `hang`): rows along its
## underside and down its flanks, over the stretches `spans` (local x0..x1
## along it) that stand, thickest toward the broken ends.
static func _curtains(b: Build, pose: Transform3D, spans: Array) -> void:
	for s: Vector2 in spans:
		var t := s.x+b.rng.randf_range(0.1,0.5)
		while t < s.y-0.2:
			var axis := b.frame*(pose*Vector3(0.0,t,0.0))
			var side := b.rng.randf_range(-0.85,0.85)*0.56*K
			var long := b.rng.randf_range(1.0,2.6)*(0.4+b.weathered)
			var under := axis.y-sqrt(maxf(0.0,pow(0.56*K,2.0)-side*side))
			if b.rng.randf() < 0.85: b.hang(Vector3(axis.x,0.0,axis.z+side),long,true,under)
			t += b.rng.randf_range(0.35,0.7)
		# The broken ends (and the capital and base) a heavier hang.
		for end: float in [s.x+0.25,s.y-0.25]:
			var axis := b.frame*(pose*Vector3(0.0,end,0.0))
			b.hang(Vector3(axis.x,0.0,axis.z+b.rng.randf_range(-0.6,0.6)),b.rng.randf_range(2.0,3.0)*(0.4+b.weathered),true,axis.y-0.56*K)

## A clustered shaft at `pose` (local units, the kit pier's, +Y along it),
## `total` long from its base's foot to its abacus: only the stones between
## `from` and `to` (local), the drums cut there broken; the base if `from`
## is 0, the capital if `to` reaches the end. The base and capital are the
## kit's grown PROUD over the shafts, so they stand out of the line; the
## drums are long, with open joints between them; a drum or two slipped.
static func _shaft(b: Build, pose: Transform3D, total: float, from: float, to: float) -> void:
	var y := 0.0
	if from <= 0.0:
		var sub := RuinKit.SUB_BASE
		var bp := pose*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*PROUD),Vector3.ZERO)
		b.solid(RuinKit._box(b,Vector3(sub.y*0.5,sub.x*0.5,sub.y*0.5)),bp*RuinKit._settle(b,Vector3(0.0,sub.x*0.5,0.0),0.3),RuinKit._stone(b,0.9))
		b.solid(RuinKit._prism(8,0.66,0.6,0.0,0.24,PI/8.0),bp*RuinKit._settle(b,Vector3(0.0,sub.x,0.0),0.4),RuinKit._stone(b,0.96))
		b.solid(RuinKit._prism(16,0.6,0.52,0.0,0.13),bp*RuinKit._settle(b,Vector3(0.0,sub.x+0.24,0.0),0.4),RuinKit._stone(b,1.02))
	y = (RuinKit.SUB_BASE.x+0.37)*PROUD
	var shaft_top := total-0.62*PROUD
	var rings := [lerpf(y,shaft_top,0.5)]
	var slipped := 0
	while y < shaft_top-0.05:
		var length := minf(b.rng.randf_range(DRUM.x,DRUM.y),shaft_top-y)
		if shaft_top-(y+length) < 0.4: length = shaft_top-y
		var y1 := y+length
		var roll := Basis(Vector3.UP,b.rng.randf_range(-0.03,0.03)+b.rng.randf_range(-0.12,0.12)*b.weathered)
		var slip := Vector3(b.rng.randf_range(-1,1),0.0,b.rng.randf_range(-1,1))*(0.006+0.025*b.weathered)
		# One or two drums slipped well out of line, cocked.
		if slipped < 2 and y > 1.5 and y1 < shaft_top-0.8 and y1 <= to and y >= from and b.rng.randf() < 0.22:
			slipped += 1
			var a := b.rng.randf()*TAU
			slip = Vector3(cos(a),0.0,sin(a))*b.rng.randf_range(0.07,0.11)
			roll = roll*Basis(Vector3(sin(a),0.0,-cos(a)),b.rng.randf_range(0.03,0.06))
		var depth := 0.3+0.35*b.weathered
		if y1 <= from or y >= to:
			pass
		elif y1 > to:
			# Snapped at its head: the stub's free end.
			var l := maxf(0.3,to-y)
			_drum(b,pose*Transform3D(roll,Vector3(0.0,y,0.0)+slip*2.0),l,RuinKit._break(b,l,0.55,depth,0.0))
			_drum_hull(b,pose*Transform3D(roll,Vector3(0.0,y,0.0)+slip*2.0),l*(1.0-depth*0.6))
			return
		elif y < from:
			# Snapped at its foot: built from its head down, so the break is
			# the drum's head.
			var l := maxf(0.3,y1-from)
			var flip := pose*Transform3D(Basis(Vector3.RIGHT,PI)*roll,Vector3(0.0,y1,0.0)+slip*2.0)
			_drum(b,flip,l,RuinKit._break(b,l,0.55,depth,0.0))
			_drum_hull(b,flip,l*(1.0-depth*0.6))
		else:
			_drum(b,pose*Transform3D(roll,Vector3(0.0,y,0.0)+slip),length,[])
			_drum_hull(b,pose*Transform3D(roll,Vector3(0.0,y,0.0)+slip),length)
		y = y1
		for r: float in rings:
			if y >= r and y-length < r and y > from and y < minf(to,shaft_top)-0.2:
				b.solid(RuinKit._prism(16,0.53,0.53,0.0,0.09),pose*Transform3D(Basis.IDENTITY,Vector3(0.0,y,0.0)),RuinKit._stone(b,1.05),false)
				y += 0.09
	if to >= total:
		RuinKit._capital(b,pose*RuinKit._jiggle(b,Transform3D(Basis.IDENTITY,Vector3(0.0,shaft_top,0.0)),0.6)*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*PROUD),Vector3.ZERO))

## One drum (RuinKit `_drum_cluster`, drawn only: its hull is `_drum_hull`):
## its shafts stop JOINT short of its head, so the joint to the next reads
## as an open groove down to the core; broken (`extra`), each shaft snaps
## at its own length, ragged.
static func _drum(b: Build, pose: Transform3D, length: float, extra: Array[Plane]) -> void:
	var tone := RuinKit._stone(b)
	var broken := not extra.is_empty()
	b.solid(RuinKit._prism(8,RuinKit.PIER_CORE,RuinKit.PIER_CORE,0.0,length,PI/8.0),pose,tone,false,true,extra)
	for k in range(8):
		var a := TAU*k/8.0
		var main := k%2 == 0
		var s: Vector2 = RuinKit.SHAFT_MAIN if main else RuinKit.SHAFT_LESSER
		var at := Vector3(cos(a),0.0,sin(a))*s.y
		var cut: Array[Plane] = []
		for p in extra: cut.append(Plane(p.normal,p.d-p.normal.dot(at)))
		var l := length*b.rng.randf_range(0.45,1.0) if broken else length-JOINT
		b.solid(RuinKit._prism(8 if main else 6,s.x,s.x,0.0,l),pose*Transform3D(Basis.IDENTITY,at),tone*(1.0+b.rng.randf_range(-0.04,0.04)),false,true,cut,-1,0.8)

## A drum's hull: twelve-sided, just inside the shafts' crowns (0.56).
static func _drum_hull(b: Build, pose: Transform3D, length: float) -> void:
	var pts := Geometry3D.compute_convex_mesh_points(RuinKit._prism(12,0.53,0.53,0.0,length,PI/12.0))
	b.hulls.append((b.frame*pose)*pts)

# --- The bridge ----------------------------------------------------------------

## A narrow bridge on one pointed arch; `gap` > 0 broken, that clear gap (m)
## between its two stubs, a little off the middle.
static func bridge(seed_value: int, weathered: float, gap := 0.0) -> Node3D:
	var b := _build(seed_value,weathered,"SpanBridge")
	var h := BRIDGE_CLEAR/G*0.5
	var abut := ABUT/G
	var d := BRIDGE_WIDTH/G*0.5-0.06
	var radius := h*2.0*BRIDGE_PITCH
	var rise := RuinKit._rise(h,radius)
	var slab := 0.5
	var deck_foot := -slab
	var spring := deck_foot-0.9-RuinKit.ORDER*2.0-rise
	var x0 := -h-abut
	var x1 := h+abut
	# Where the stubs end (deck level), INF/-INF whole.
	var gl := INF
	var gr := -INF
	if gap > 0.0:
		var c := b.rng.randf_range(-0.12,0.12)*h
		gl = c-gap/G*0.5
		gr = c+gap/G*0.5
	var ragged := RuinKit._ruin_line(b,x0,x1,0.0,1.0,1.0)
	var top := func(x: float) -> float:
		if x <= gl-0.4: return deck_foot
		if x >= gr+0.4: return deck_foot
		# The walling falls away into the gap, steeply, ragged; never past it.
		var into := minf(x-(gl-0.4),(gr+0.4)-x)
		return deck_foot-into*3.0-float(ragged.call(x))*0.8
	var stands := func(x: float) -> float:
		return 99.0 if x < gl-0.5 or x > gr+0.5 else -99.0
	RuinKit._arch_ring(b,Transform3D.IDENTITY,0.0,spring,h,radius,d,true,0,1.0,stands if gap > 0.0 else Callable())
	var outer := radius+RuinKit.ORDER*2.0+0.04
	var hole := func(y: float) -> Vector2:
		if y < spring: return Vector2(0.0,h)
		return Vector2(0.0,RuinKit._arc_half(h,radius,outer-radius,y-spring))
	# The spandrels and the abutments: coursed walling from under the
	# springing up to the deck, the arch's hole left open.
	var foot := spring-3.2
	if gap > 0.0:
		RuinKit._courses(b,Transform3D.IDENTITY,x0,gl,foot,top,d-0.04,hole,0.55*b.course)
		RuinKit._courses(b,Transform3D.IDENTITY,gr,x1,foot,top,d-0.04,hole,0.55*b.course)
	else:
		RuinKit._courses(b,Transform3D.IDENTITY,x0,x1,foot,top,d-0.04,hole,0.55*b.course)
	# The deck: slabs across, low parapets either side.
	_deck(b,x0,minf(x1,gl-0.25),slab,d+0.12,gap > 0.0,1.0)
	if gap > 0.0: _deck(b,gr+0.25,x1,slab,d+0.12,true,-1.0)
	var node := b.finish()
	node.set_meta("span",{"clear":h*2.0,"gap":gap/G,"spring":spring,"crown":spring+rise})
	return node

## Deck slabs from `a` to `b1` (x), `slab` thick under y 0, `half` wide; the
## parapets on them; `snapped`: the end toward `toward` (1 the +x end, -1
## the -x) ragged.
static func _deck(b: Build, a: float, b1: float, slab: float, half: float, snapped: bool, toward: float) -> void:
	var x := a
	while x < b1-0.05:
		var l := minf(b.rng.randf_range(0.9,1.4)*b.course,b1-x)
		if b1-(x+l) < 0.4: l = b1-x
		var last := snapped and ((toward > 0.0 and x+l >= b1-0.01) or (toward < 0.0 and x <= a+0.01))
		var hz := half
		var cuts: Array[float] = [-hz,b.rng.randf_range(-0.3,0.3)*hz,hz]
		for c in range(2):
			var z0 := cuts[c]
			var z1 := cuts[c+1]
			var lx := l
			if last: lx = l*b.rng.randf_range(0.45,1.0)
			var cx := x+lx*0.5 if toward > 0.0 or not last else x+l-lx*0.5
			b.solid(RuinKit._box(b,Vector3(lx*0.5-0.01,slab*0.5,(z1-z0)*0.5-0.01)),RuinKit._settle(b,Vector3(cx,-slab*0.5,(z0+z1)*0.5),0.4 if not last else 1.5),RuinKit._stone(b,1.0))
		x += l
	# The parapets: low, gapped.
	var high := 0.55
	var thick := 0.4
	for s: float in [-1.0,1.0]:
		x = a
		while x < b1-0.3:
			var l := minf(b.rng.randf_range(0.7,1.2)*b.course,b1-x)
			if b.rng.randf() < 0.18+0.3*b.weathered:
				x += l
				continue
			var hh := high*b.rng.randf_range(0.6,1.0) if b.rng.randf() < b.weathered else high
			b.solid(RuinKit._box(b,Vector3(l*0.5-0.02,hh*0.5,thick*0.5)),RuinKit._settle(b,Vector3(x+l*0.5,hh*0.5,s*(half-thick*0.5)),0.8),RuinKit._stone(b,1.04))
			x += l

# --- The seat, the stub, the lintel ----------------------------------------------

## A corbel seat at a cliff face (x 0, rock at -x) taking a column's end: a
## cradle bed under the base plinth (the column's axis at y 0), cheeks
## either side, corbel courses stepping back down into the rock under it.
static func seat(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"SpanSeat")
	var plinth := RuinKit.SUB_BASE.y*0.5*K
	var ro := 0.56*K
	var back := -2.2
	var half := plinth+0.7
	var y := -plinth
	var reach := [2.7,2.1,1.4,0.7]
	var deep := [0.75,0.7,0.65,0.6]
	for i in range(reach.size()):
		var y0: float = y-float(deep[i])
		var cuts: Array[float] = [-half]
		var z := -half
		while z < half-0.9:
			z += b.rng.randf_range(0.9,1.5)
			if z < half-0.5: cuts.append(z)
		cuts.append(half)
		for c in range(cuts.size()-1):
			var x1: float = reach[i]*b.rng.randf_range(0.92,1.04)
			var hx := (x1-back)*0.5
			b.solid(RuinKit._box(b,Vector3(hx-0.01,(y-y0)*0.5-0.01,(cuts[c+1]-cuts[c])*0.5-0.01)),RuinKit._settle(b,Vector3(back+hx,(y+y0)*0.5,(cuts[c]+cuts[c+1])*0.5),0.4),RuinKit._stone(b,1.0 if i%2 == 0 else 0.95))
		y = y0
		half *= 0.9
	# The cheeks, either side of the plinth, a block or two each.
	for s: float in [-1.0,1.0]:
		var z0 := ro*0.95+0.05
		var x := 0.15
		while x < 2.5:
			var l := minf(b.rng.randf_range(0.9,1.3),2.6-x)
			var top := -plinth*b.rng.randf_range(0.15,0.45)
			if x > 1.6 and b.rng.randf() < weathered*0.6: top = -plinth*0.75
			b.solid(RuinKit._box(b,Vector3(l*0.5-0.02,(top+plinth)*0.5,0.35)),RuinKit._settle(b,Vector3(x+l*0.5,(top-plinth)*0.5,s*(z0+0.35)),0.6),RuinKit._stone(b,1.03))
			x += l
	var node := b.finish()
	node.set_meta("span",{"bed":-plinth,"reach":reach[0]})
	return node

## A broken arch springing from a cliff face: the springer and a few
## voussoirs of a pointed arch STUB_CLEAR wide, the walling over them ragged,
## a coursed foot running back into the rock.
static func arch_stub(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"SpanArchStub")
	var h := STUB_CLEAR/G*0.5
	var radius := h*2.0*BRIDGE_PITCH
	var rise := RuinKit._rise(h,radius)
	var d := BRIDGE_WIDTH/G*0.5-0.06
	var reach := STUB_REACH/G
	var back := -2.0
	var ragged := RuinKit._ruin_line(b,back,reach,0.0,1.0,1.0)
	var top := func(x: float) -> float:
		var hgt := rise*0.85-maxf(0.0,x)*rise*0.55/reach
		return hgt-float(ragged.call(x))*0.9
	var stands := func(x: float) -> float:
		var u := x+h
		return 99.0 if u < reach-0.2 else -99.0
	RuinKit._arch_ring(b,Transform3D(Basis.IDENTITY,Vector3(h,0.0,0.0)),0.0,0.0,h,radius,d,true,0,1.0,func(x: float) -> float: return stands.call(x))
	var outer := radius+RuinKit.ORDER*2.0+0.04
	var hole := func(y: float) -> Vector2:
		if y < 0.0: return Vector2(h,h)
		return Vector2(h,RuinKit._arc_half(h,radius,outer-radius,y))
	RuinKit._courses(b,Transform3D.IDENTITY,back,reach-0.6,-2.4,top,d-0.04,hole,0.55*b.course)
	var node := b.finish()
	node.set_meta("span",{"reach":reach,"rise":rise})
	return node

## A long low beam: monoliths end to end, LINTEL_DEPTH thick with a coping
## course over them, one joint opened and slipped.
static func lintel(seed_value: int, weathered: float) -> Node3D:
	var b := _build(seed_value,weathered,"SpanLintel")
	var half_l := LINTEL_LENGTH/G*0.5
	var depth := LINTEL_DEPTH/G
	var hz := LINTEL_WIDTH/G*0.5
	var main := depth*0.72
	var slipped := b.rng.randi_range(1,3)
	var x := -half_l
	var k := 0
	while x < half_l-0.05:
		var l := minf(b.rng.randf_range(2.6,3.6),half_l-x)
		if half_l-(x+l) < 1.2: l = half_l-x
		var drop := 0.0
		var tilt := Basis.IDENTITY
		if k == slipped:
			drop = b.rng.randf_range(0.06,0.14)
			tilt = Basis(Vector3.BACK,b.rng.randf_range(-0.03,0.03))
		b.solid(RuinKit._box(b,Vector3(l*0.5-0.03,main*0.5,hz)),Transform3D(tilt,Vector3(x+l*0.5,main*0.5-drop,0.0))*RuinKit._settle(b,Vector3.ZERO,0.3),RuinKit._stone(b,1.0 if k%2 == 0 else 0.95))
		x += l
		k += 1
	# The coping: shorter stones, a hand's breadth proud of the faces, some gone.
	x = -half_l
	while x < half_l-0.05:
		var l := minf(b.rng.randf_range(1.2,2.0),half_l-x)
		if b.rng.randf() > 0.12+0.25*weathered or absf(x) > half_l-3.0:
			b.solid(RuinKit._box(b,Vector3(l*0.5-0.02,(depth-main)*0.5,hz+0.12)),RuinKit._settle(b,Vector3(x+l*0.5,main+(depth-main)*0.5,0.0),0.7),RuinKit._stone(b,1.05))
		x += l
	var node := b.finish()
	node.set_meta("span",{"length":half_l*2.0,"depth":depth})
	return node
