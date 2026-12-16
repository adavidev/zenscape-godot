extends RefCounted
## The colonnade recipe (scripts/endless/eruptions/recipes.gd has the interface):
## two rows of temple columns down the ruin's z axis, 60 to 120 m, with an
## aisle between them to fly down. The rows keep lintels on some bays (the
## standard 18.5 m kit bay, crossable sideways under the lintel), open wider
## bays between (to slalom or cross), and lose columns to broken shafts,
## stumps and columns fallen outward in drums. Fallen columns and rubble lie
## outside the rows, clear of the lintel bays' sideways lines. Every piece
## sits on the ground under itself; the ruin rises as a wave from -z.
##
## Openings carry two keys past the interface: axis (&"z" flown down z, the
## default; &"x" crossed sideways, so size.x is its width along z) and length
## (its depth along the axis it is flown, m).

## The kit's bay: column centre to centre under one lintel, m (scale 1).
const BAY := 18.5
## A column's half width at its cap (the widest part), m (scale 1).
const CAP := 2.6
## A column's height to the lintel's underside, m (scale 1).
const HIGH := 30.5
## Metres of z per rise step: about the plane's travel in one STAGGER at cruise,
## so the wave keeps a little ahead of it.
const WAVE := 14.0
## An opening's margin to stone, m, on every side.
const MARGIN := 2.0

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var s := rng.randf_range(0.95,1.15)
	var clear := rng.randf_range(21.0,26.0)
	var x_row := clear*0.5+CAP*s
	var want := rng.randf_range(60.0,120.0)
	# The slots down the run, shared by both rows: lintel groups of one or two
	# kit bays between wider open bays, so the rhythm reads from above.
	var zs: Array[float] = [0.0]
	var lintel_bay: Array[bool] = []
	var z := 0.0
	while true:
		var grouped := rng.randf() < 0.7
		var n := rng.randi_range(1,3) if grouped else 1
		var step := BAY*s if grouped else rng.randf_range(20.0,25.0)*s
		if z+step*n > want and z >= 60.0-2.0*CAP*s: break
		if z+step*n > 120.0-2.0*CAP*s: break
		for k in n:
			z += step
			zs.append(z)
			lintel_bay.append(grouped)
	var half_len := z*0.5
	for i in zs.size(): zs[i] -= half_len
	var variant := 0 if z < 85.0 else 1
	var pieces: Array = []
	var openings: Array = []
	var top := HIGH*s
	# The aisle: from over the columns' bases to their tops, the run's length.
	var lo := 1.2*s+MARGIN+1.0
	openings.append({"at":Vector3(0.0,(lo+top)*0.5,0.0),"size":Vector2(clear-2.0*MARGIN,top-lo),
		"axis":&"z","length":z+2.0*CAP*s})
	var col_b := Basis.from_scale(Vector3.ONE*s)
	var trimmed := false
	for side: float in [-1.0,1.0]:
		var x := side*x_row
		# Which bays keep their lintel on this row; their columns stand whole.
		var keep: Array[bool] = []
		var whole: Array[bool] = []
		whole.resize(zs.size())
		whole.fill(false)
		for i in lintel_bay.size():
			var k := lintel_bay[i] and rng.randf() < 0.85
			keep.append(k)
			if k:
				whole[i] = true
				whole[i+1] = true
		# One row may end short at the far end (a ragged end), the run still 60 m.
		var last := zs.size()-1
		if not trimmed and rng.randf() < 0.4 and not whole[last] and zs[last-1]-zs[0]+2.0*CAP*s >= 61.0:
			last -= 1
			trimmed = true
		# Lanes outward that must stay clear (crossing a lintel bay sideways).
		var lanes: Array = []
		for i in keep.size():
			if not keep[i]: continue
			var zm := (zs[i]+zs[i+1])*0.5
			var w := BAY*s-2.0*CAP*s-2.0*MARGIN-0.6
			var lo_x := 1.2*s+MARGIN
			var hi_x := top-MARGIN-0.5
			pieces.append({"id":&"lintel","xf":Transform3D(Basis(Vector3.UP,PI*0.5).scaled(Vector3.ONE*s),Vector3(x,0.0,zm)),
				"order":_order(maxf(zs[i],zs[i+1]),zs[0])+0.8,"ground":true})
			# The sideways line: from the aisle through the row and 15 m out.
			var run := 2.0*CAP*s+MARGIN+15.0
			openings.append({"at":Vector3(side*(x_row-CAP*s-MARGIN+run*0.5),(lo_x+hi_x)*0.5,zm),"size":Vector2(w,hi_x-lo_x),
				"axis":&"x","length":run})
			lanes.append([zm-w*0.5-MARGIN,zm+w*0.5+MARGIN])
		for i in last+1:
			var zi := zs[i]
			var order := _order(zi,zs[0])
			var turn := Basis(Vector3.UP,PI*0.5*rng.randi_range(0,3))
			if whole[i]:
				pieces.append({"id":&"column","xf":Transform3D(turn*col_b,Vector3(x,0.0,zi)),"order":order,"ground":true})
				continue
			var r := rng.randf()
			# The ends wear more than the middle.
			if i == 0 or i >= last: r = r*0.7+0.3
			if r < 0.5:
				pieces.append({"id":&"column","xf":Transform3D(turn*col_b,Vector3(x,0.0,zi)),"order":order,"ground":true})
			elif r < 0.72:
				pieces.append({"id":&"column_broken","xf":Transform3D(turn*col_b,Vector3(x,0.0,zi)),"order":order,"ground":true})
			elif r < 0.86:
				pieces.append({"id":&"street_stump","xf":Transform3D(turn*col_b,Vector3(x,0.0,zi)),"order":order,"ground":true})
			else:
				# Fallen outward: its stump stands, its drums lie away from the aisle.
				pieces.append({"id":&"street_stump","xf":Transform3D(turn*col_b,Vector3(x,0.0,zi)),"order":order,"ground":true})
				var yaw := (0.0 if side > 0.0 else PI)+rng.randf_range(-0.3,0.3)
				var drums := {"id":&"column_drums","xf":Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*s),Vector3(x,0.0,zi)),"order":order+0.4,"ground":true}
				if _clear_of_lanes(drums,lanes): pieces.append(drums)
		# Fallen stones beside the row: a lying shaft or a heap, outside the
		# drums' reach and off the lintel bays' sideways lines.
		var extras := rng.randi_range(1,2)
		for k in extras:
			for attempt in 6:
				var ez := rng.randf_range(zs[0],zs.back())
				var p: Dictionary
				if rng.randf() < 0.6:
					var b := Basis(Vector3.UP,rng.randf_range(-0.6,0.6))*Basis(Vector3.RIGHT,PI*0.5)
					p = {"id":&"column_broken","xf":Transform3D(b.scaled(Vector3.ONE*s),Vector3(side*(x_row+rng.randf_range(8.0,14.0)*s),1.9*s,ez)),"ground":true}
				else:
					p = {"id":&"aqueduct_rubble","xf":Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s*0.8),Vector3(side*(x_row+rng.randf_range(14.0,18.0)*s),0.0,ez)),"ground":true}
				p.order = _order(ez,zs[0])+0.3
				if not _clear_of_lanes(p,lanes) or _hits(p,pieces): continue
				pieces.append(p)
				break
	return {"pieces":pieces,"openings":openings,"variant":variant}

static func _order(z: float, z0: float) -> float:
	return (z-z0)/WAVE

## The piece's solids, in the ruin's frame.
static func _solids(p: Dictionary) -> Array[AABB]:
	var out: Array[AABB] = []
	for b: AABB in preload("res://scripts/temple_kit.gd").boxes(p.id): out.append((p.xf as Transform3D)*b)
	return out

## True when no solid of `p` crosses a lane's z span (lanes: [z_lo, z_hi]).
static func _clear_of_lanes(p: Dictionary, lanes: Array) -> bool:
	for w: AABB in _solids(p):
		for l: Array in lanes:
			if w.end.z > float(l[0]) and w.position.z < float(l[1]): return false
	return true

## True when `p` comes within half a metre of a piece already placed.
static func _hits(p: Dictionary, pieces: Array) -> bool:
	for w: AABB in _solids(p):
		for q: Dictionary in pieces:
			for v: AABB in _solids(q):
				if w.grow(0.5).intersects(v): return true
	return false
