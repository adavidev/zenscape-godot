extends RefCounted
## The ruin kit's gorge curtain wall (scripts/ruin_kit.gd, the same stone,
## wear and growth; docs/design/isle-kit/spec-isle-sets.md, round 4 lane
## `gorge-wall`): modules on one grid that tile into a wall face across a
## gorge, river to near the rim, and stand as a fin jutting from one cliff.
## Baked into the isle kit as gwall_<piece>_a (python tools/isle_kit.py
## <piece>, tools/isle_kit/export.gd).
##
## Built in kit units, placed grown by G (isle_ruin's GROW, 1.6). The grid:
## a module is MODULE.x m wide by MODULE.y m tall (grown), the wall WALL m
## thick. Each piece's frame: its module's bottom left corner at the origin
## on the wall's middle plane, X along the wall, Y up, the faces at z +-WALL/2
## (the wall reads the same from both faces). A piece `rows` modules tall
## runs from y 0 to rows*MODULE.y; the next module up sits at its top.
##
## Kinds (rows): plain (1), portal (2: one great pointed opening), window (1:
## a tall lancet), river (1: a low wide arch whose feet reach FOOT m under the
## origin, the river through it), edge (1: a plain module broken off toward
## +X, a fin's free end). Suffix letters, any of:
##   t  its top a ragged broken line, no string course (a wall's top row);
##      window_t is torn down through the lancet's head as well.
##   r  the wall runs on RUN m past x 0 toward -X, to bury in uneven rock (a
##      wall's end at a cliff; for the far cliff, place it turned 180 about Y
##      with its origin at the seam's x + MODULE.x).
##   f  its foot reaches FOOT m under the origin (a bottom row's module on a
##      river bank).
##
## Seams: every module carries half a pilaster buttress at each edge it
## shares (x 0 and x MODULE.x; not on an `r` piece's run-on end nor an edge
## piece's broken end), laid from one fixed course table, so two neighbours'
## halves meet as one pilaster of paired stones over the joint. A string
## course (BAND) caps each module's row but a ragged top's; the pilasters a
## weathered cap at each.
##
## Collision: each block its own convex hull (snug), so the openings stay
## open.

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Build = RuinKit.Build

## What the pieces are placed grown by (isle_ruin GROW).
const G := 1.6
## A module, m grown: width, height. The wall's thickness (m).
const MODULE := Vector2(20.0,18.0)
const WALL := 4.5
## An `r` piece's run-on past x 0, a foot's depth under the origin (m).
const RUN := 6.0
const FOOT := 3.0
## The pilaster: half width, how proud of each face (m).
const PILASTER := Vector2(1.3,1.2)
## The string course: height, how proud of the face (m).
const BAND := Vector2(0.75,0.4)
## Stones over the kit's (Build `course`): big enough to read at speed.
const COURSE := 1.5
## An edge piece's broken end: its mean x as a share of the module, how far
## it wanders either way (m).
const EDGE := Vector2(0.78,1.6)
## Ivy: strands at most, how much more its tops ask.
const IVY_CAP := 40
const IVY_GAIN := 2.6

## The openings (m, grown, x about the module's middle): clear half width,
## sill (the hole's foot), springing, the arch's radius over its clear span.
const OPENINGS := {
	"portal": {"half":7.0,"sill":0.0,"spring":14.0,"pitch":0.8},
	"window": {"half":7.0,"sill":1.0,"spring":5.8,"pitch":0.8},
	"river": {"half":7.5,"sill":-FOOT,"spring":4.0,"pitch":0.65},
}
## The cut's margin past each opening's stated clear way (m): rough stones
## poke a few cm in, so the cut is this much wider and lower, and the stated
## half, sill and spring stay clear of every hull.
const OPEN_PAD := 0.15

## The ids (tools/isle_kit.py, tools/isle_kit/export.gd), gwall_<piece>_a.
const PIECES := ["plain","plain_t","plain_r","plain_rt","plain_rf","plain_f","portal","window","window_t","river",
	"edge","edge_t","edge_r","edge_rt","edge_rf","edge_f"]

static func build(piece: String, seed_value: int, weathered: float) -> Node3D:
	var parts := piece.split("_")
	var kind := parts[0]
	var flags := parts[1] if parts.size() > 1 else ""
	if not kind in ["plain","portal","window","river","edge"]:
		push_error("ruin_kit_gorge_wall: no piece %s" % piece)
		return null
	return wall(seed_value,weathered,kind,"r" in flags,"t" in flags,"f" in flags)

## A pointed arch's clear half width at `dy` (m) over its springing, for an
## opening of `open` (OPENINGS): the proof's measure, -1 over its crown.
static func clear_half(open: Dictionary, dy: float) -> float:
	var h: float = open.half
	var radius := h*2.0*float(open.pitch)
	if dy < 0.0: return h
	return RuinKit._arc_half(h,radius,0.0,dy)

## An opening's crown over its springing (m).
static func crown(open: Dictionary) -> float:
	var h: float = open.half
	return float(open.spring)+RuinKit._rise(h,h*2.0*float(open.pitch))

## One module (or the portal's two): `kind`, run on past x 0 (`run_on`),
## its top ragged (`ragged`), its foot down FOOT (`foot`; a river piece's
## always).
static func wall(seed_value: int, weathered: float, kind: String, run_on: bool, ragged: bool, foot: bool) -> Node3D:
	var b := Build.new(seed_value,weathered,"GorgeWall")
	b.course = COURSE
	b.settle = 0.35
	# It stands over a gorge: no ground under it to stop a strand.
	b.terrain = func(_x: float, _z: float) -> float: return -40.0
	b.ivy_cap = IVY_CAP
	b.ivy_gain = IVY_GAIN
	var w := MODULE.x/G
	var hh := MODULE.y/G
	var d := WALL/G*0.5
	var rows := 2 if kind == "portal" else 1
	var x0 := -RUN/G if run_on else 0.0
	var x1 := w
	var y_foot := -FOOT/G if foot or kind == "river" else 0.0
	var edge := kind == "edge"
	var head := rows*hh
	var band_h := BAND.x/G
	var ring := RuinKit.ORDER*2.0
	var cx := w*0.5
	# The opening, kit units.
	var open: Dictionary = OPENINGS.get(kind,{})
	var oh := 0.0
	var radius := 0.0
	var sill := 0.0
	var spring := 0.0
	var crown_y := 0.0
	if not open.is_empty():
		oh = (float(open.half)+OPEN_PAD)/G
		radius = oh*2.0*float(open.pitch)
		sill = (float(open.sill)-(OPEN_PAD if float(open.sill) > 0.0 else 0.0))/G
		spring = float(open.spring)/G
		crown_y = spring+RuinKit._rise(oh,radius)
	var hole_at := func(y: float, off: float) -> Vector2:
		if open.is_empty() or y < sill: return Vector2(cx,-1.0)
		if y < spring: return Vector2(cx,oh)
		return Vector2(cx,RuinKit._arc_half(oh,radius,off,y-spring))
	# The broken end (edge): its x by height, stepping course by course.
	var steps := PackedFloat32Array()
	var step := 0.85
	if edge:
		var y := y_foot
		while y < head+step:
			steps.append(w*EDGE.x+b.rng.randf_range(-1.0,1.0)*EDGE.y/G)
			y += step
	var edge_at := func(y: float) -> float:
		if not edge: return INF
		return steps[clampi(int((y-y_foot)/step),0,steps.size()-1)]
	var hole := func(y: float) -> Vector2:
		if edge: return Vector2(float(edge_at.call(y))+60.0,60.0)
		return hole_at.call(y,ring+0.04)
	# The top: flat under the string course, or a ragged broken line.
	var top_line := Callable()
	if ragged:
		var line := RuinKit._ruin_line(b,x0,x1,head-hh*0.62,head-0.1,1.0,true)
		var notch_x := cx+(1.0 if b.rng.randf() < 0.5 else -1.0)*oh*b.rng.randf_range(0.15,0.4)
		top_line = func(x: float) -> float:
			var y := float(line.call(x))
			# An edge's top falls away toward its broken end.
			if edge: y -= hh*0.35*clampf((x-w*0.3)/(w*0.5),0.0,1.0)
			# The window's head torn down through, off its middle.
			if kind == "window": y = minf(y,crown_y-0.9+absf(x-notch_x)*1.1)
			return y
	# Rows: walling, then its string course, a pilaster half at each shared edge.
	for k in range(rows):
		var ya := y_foot if k == 0 else k*hh
		var row_top := (k+1)*hh
		var last := k == rows-1
		var torn := ragged and last
		var flat := row_top-band_h
		var top: Callable = top_line if torn else func(_x: float) -> float: return flat
		RuinKit._courses(b,Transform3D.IDENTITY,x0,x1,ya,top,d,hole,0.55*b.course)
		var halves: Array = []
		if not run_on: halves.append(0.0)
		if not edge: halves.append(1.0)
		for side: float in halves:
			_pilaster(b,w*side,-1.0 if side > 0.5 else 1.0,ya,row_top,d,top if torn else Callable(),k)
		if not torn:
			var bx0 := x0 if run_on else PILASTER.x/G
			var bx1 := w-PILASTER.x/G
			if edge: bx1 = minf(float(edge_at.call(flat)),float(edge_at.call(row_top-0.01)))-0.15
			var cut := Vector2(cx,-1.0)
			for y: float in [flat,row_top]:
				var c: Vector2 = hole_at.call(y,ring+RuinKit.HOOD.x+0.08)
				if c.y > cut.y: cut = c
			_band(b,bx0,bx1,flat,row_top,d,cut)
	if not open.is_empty():
		var lost := 0
		RuinKit._arch_ring(b,Transform3D.IDENTITY,cx,spring,oh,radius,d,true,lost,1.0,top_line if ragged else Callable())
		# Its clear way kept free of hanging growth.
		b.clear.append(AABB(Vector3(cx-oh,sill-2.0,-d-4.0),Vector3(oh*2.0,crown_y-sill+2.0,d*2.0+8.0)))
	# Curtains under the string courses and at the broken end.
	_curtains(b,x0,x1,rows,hh,d,ragged,cx,oh if not open.is_empty() else 0.0,edge_at if edge else Callable())
	var node := b.finish()
	var meta := {"kind":kind,"rows":rows,"module":MODULE,"wall":WALL,"run_on":RUN if run_on else 0.0,"foot":FOOT if y_foot < 0.0 else 0.0,"ragged":ragged}
	if not open.is_empty():
		meta["opening"] = {"centre_x":MODULE.x*0.5,"half":open.half,"sill":open.sill,"spring":open.spring,"crown":crown_y*G}
	if edge:
		meta["edge"] = {"mean":w*EDGE.x*G,"least":Array(steps).min()*G,"most":Array(steps).max()*G}
	node.set_meta("gorge_wall",meta)
	return node

## Half a pilaster buttress at x `at`, toward +X (`toward` 1) or -X (-1),
## on both faces, from `ya` up to the string course of the row whose top is
## `row_top` (and its weathered cap), or to `top` (ragged; no cap). Laid
## from the row's fixed course table, so a neighbour's half matches it.
static func _pilaster(b: Build, at: float, toward: float, ya: float, row_top: float, d: float, top: Callable, row: int) -> void:
	var pw := PILASTER.x/G
	var proud := PILASTER.y/G
	var band_h := BAND.x/G
	var cap_h := band_h+0.2
	var keep := b.rng.state
	var keep_seed := b.rng.seed
	b.rng.seed = 7919+row*31+int(ya < 0.0)*5
	var xa := at if toward > 0.0 else at-pw
	var xb := at+pw if toward > 0.0 else at
	var ptop: Callable = top if top.is_valid() else func(_x: float) -> float: return row_top-cap_h
	for s: float in [-1.0,1.0]:
		# Its back runs a little into the wall (hidden), its face `proud`.
		var pose := Transform3D(Basis.IDENTITY,Vector3(0.0,0.0,s*(d+proud*0.5-0.1)))
		RuinKit._courses(b,pose,xa,xb,ya,ptop,proud*0.5+0.1,Callable(),0.42*b.course)
	if not top.is_valid():
		# The cap: through the wall, its faces weathered back in a slope.
		var half := Vector3(pw*0.5-0.005,cap_h*0.5,d+proud+0.12)
		var planes := RuinKit._box(b,half)
		for s: float in [-1.0,1.0]:
			var n := Vector3(0.0,1.0,s*1.1).normalized()
			planes.append(Plane(n,n.dot(Vector3(0.0,half.y,s*(half.z-0.3)))))
		b.solid(planes,RuinKit._settle(b,Vector3((xa+xb)*0.5,row_top-cap_h*0.5,0.0),0.3),RuinKit._stone(b,1.06))
	b.rng.seed = keep_seed
	b.rng.state = keep

## The string course from `x0` to `x1` between `y0` and `y1`, through the
## wall and BAND proud of each face, its top weathered back; split round
## the opening `cut` (centre x, half width; none under 0).
static func _band(b: Build, x0: float, x1: float, y0: float, y1: float, d: float, cut: Vector2) -> void:
	var runs: Array = [[x0,x1]]
	if cut.y >= 0.0: runs = [[x0,minf(x1,cut.x-cut.y)],[maxf(x0,cut.x+cut.y),x1]]
	var proud := BAND.y/G
	for r: Array in runs:
		var x: float = r[0]
		var end: float = r[1]
		while x < end-0.1:
			var l := minf(b.rng.randf_range(1.0,2.0)*b.course*0.7,end-x)
			if end-(x+l) < 0.5: l = end-x
			# Weathered, a stone of it worn back to the faces now and then (not
			# gone: a gap there would be a slot through the wall).
			var worn := b.rng.randf() < 0.1*b.weathered and l < end-x
			var half := Vector3(l*0.5-0.01,(y1-y0)*0.5,d-0.04 if worn else d+proud)
			if worn:
				b.solid(RuinKit._box(b,half),RuinKit._settle(b,Vector3(x+l*0.5,(y0+y1)*0.5,0.0),0.15),RuinKit._stone(b,0.97))
				x += l
				continue
			var planes := RuinKit._box(b,half)
			for s: float in [-1.0,1.0]:
				var n := Vector3(0.0,1.0,s*0.8).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,half.y,s*(half.z-proud*0.7)))))
			b.solid(planes,RuinKit._settle(b,Vector3(x+l*0.5,(y0+y1)*0.5,0.0),0.3),RuinKit._stone(b,1.05))
			x += l

## Free curtains of ivy: under each string course on both faces (not over
## the opening), from a ragged top, and down a broken end.
static func _curtains(b: Build, x0: float, x1: float, rows: int, hh: float, d: float, ragged: bool, cx: float, oh: float, edge_at: Callable) -> void:
	var proud := BAND.y/G
	var reach := 0.4+b.weathered
	for k in range(rows):
		if ragged and k == rows-1: continue
		var under := (k+1)*hh-BAND.x/G
		for s: float in [-1.0,1.0]:
			# A clump or two per face, not a fringe under every course: the
			# clumps fall at their own seeded x, so stacked modules differ.
			var clumps: Array = []
			for i in b.rng.randi_range(0,2):
				clumps.append(Vector2(b.rng.randf_range(x0,x1),b.rng.randf_range(1.5,3.5)))
			var x := x0+b.rng.randf_range(0.3,1.2)
			while x < x1-0.3:
				if oh <= 0.0 or absf(x-cx) > oh+1.2:
					if edge_at.is_valid() and x > float(edge_at.call(under))-0.5: break
					var near := 0.0
					for c: Vector2 in clumps: near = maxf(near,1.0-absf(x-c.x)/c.y)
					if b.rng.randf() < 0.06+0.85*near: b.hang(Vector3(x,0.0,s*(d+proud*0.6)),b.rng.randf_range(1.5,4.5)*reach*(0.6+0.6*near),true,under)
				x += b.rng.randf_range(0.6,1.4)
	if edge_at.is_valid():
		# Down the broken end, from its ledges.
		var y := hh*rows-0.5
		while y > 0.5:
			var ex := float(edge_at.call(y))
			for s: float in [-1.0,1.0]:
				if b.rng.randf() < 0.5: b.hang(Vector3(ex-0.4,0.0,s*b.rng.randf_range(0.2,d-0.2)),b.rng.randf_range(1.0,3.0)*reach,true,y)
			y -= b.rng.randf_range(1.5,3.0)
